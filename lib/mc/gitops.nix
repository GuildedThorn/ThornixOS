# Gitops apply script for the Aethralis Minecraft network. Pulls the
# aethralis-mc manifests repo and applies one overlay with kustomize:
#
#   mc-gitops-apply prod   (default)  lobby Fleet + autoscaler + velocity + hcf + tntrun
#   mc-gitops-apply dev               dev server (+ reposilite plugin sync)
#
# Runtime tuning (velocity/bukkit config, whitelists, Fleet/FAS sizing,
# manifests) deploys without a Nix commit — the ThornixOS side owns only the
# host base and the container images.
#
# Image tags stay Nix-authoritative: the install oneshots write the current
# content-addressed tags to /etc/mc-image-tags/*.env and this script rewrites
# the image lines accordingly (kustomize `images:` does not propagate from a
# nested kustomization, so sed on one line per workload).
#
# Kustomize rewrites configMap references in Deployments but NOT inside the
# Fleet's nested template (prod only), so the built output is post-processed
# to point the Fleet at the hashed generated configMap name; a config edit
# then changes the Fleet spec and strategy: Recreate rolls the GameServers.
#
# devSync (optional attrset: plugins, snapshotVersion, reposiliteUrl,
# reposiliteUser, reposilitePassword, stateDir, identity, namespace) embeds
# the floating-snapshot plugin refresh for the dev overlay. Reposilite is
# private, so the sync stays Nix-side (credentials); it runs before the dev
# apply so a first-boot pod starts with plugins in place, and restarts the
# deployment only when a jar actually changed.
{
  lib,
  pkgs,
  repoUrl,
  branch,
  devSync ? null,
}:
let
  pluginSync = lib.optionalString (devSync != null) ''
    # Dev overlay plugin refresh (see the mc-dev-sync unit this replaced).
    # Pull the newest published snapshot of every configured plugin from
    # reposilite into the hostPath plugin dir, then restart the dev server
    # when any jar changed. Reposilite keeps only the latest snapshot per
    # version, so each fetch is cheap and always current. Snapshot jars are
    # timestamped (aethralis-x-0.1.0-<ts>-<n>.jar); the version dir's
    # maven-metadata.xml names the current one.
    PLUGIN_DIR=${lib.escapeShellArg devSync.stateDir}/plugins
    mkdir -p "$PLUGIN_DIR"
    cd "$PLUGIN_DIR"

    auth=${lib.escapeShellArg "${devSync.reposiliteUser}:${devSync.reposilitePassword}"}

    for artifact in ${lib.concatStringsSep " " devSync.plugins}; do
      base="${lib.escapeShellArg devSync.reposiliteUrl}/net/aethralis/$artifact/${lib.escapeShellArg devSync.snapshotVersion}"
      meta=$(curl -sf --max-time 30 -u "$auth" "$base/maven-metadata.xml")
      value=$(printf '%s\n' "$meta" | awk '
        /<extension>jar<\/extension>/ { f = 1; next }
        f && /<value>/ { sub(/.*<value>/, ""); sub(/<\/value>.*/, ""); print; exit }
      ')
      if [ -z "$value" ]; then
        echo "mc-gitops-apply: no jar snapshot published for $artifact" >&2
        exit 1
      fi
      jar="$artifact-$value.jar"
      curl -sf --max-time 120 -u "$auth" -o "$jar.tmp" "$base/$jar"
      mv -f "$jar.tmp" "$jar"
      # Drop every other version of this artifact. Reposilite keeps only
      # the latest snapshot, so older timestamped jars can never come back;
      # leaving them around makes Paper log "Ambiguous plugin name" for the
      # same-version duplicates (and pick an arbitrary one, possibly stale).
      for stale in "$artifact"-*.jar; do
        [ "$stale" = "$jar" ] || rm -f -- "$stale"
      done
      echo "mc-gitops-apply: $artifact -> $value"
    done

    # Drop jars whose artifact is no longer configured.
    for stale in *.jar; do
      keep=no
      for artifact in ${lib.concatStringsSep " " devSync.plugins}; do
        case "$stale" in
          "$artifact"-*) keep=yes ;;
        esac
      done
      [ "$keep" = yes ] || rm -f -- "$stale"
    done

    new=$(sha256sum ./*.jar | sha256sum | awk '{ print $1 }')
    old=$(cat ${lib.escapeShellArg devSync.stateDir}/last.sha256 2>/dev/null || echo "")
    if [ "$new" != "$old" ]; then
      printf '%s\n' "$new" > ${lib.escapeShellArg devSync.stateDir}/last.sha256
      # Restart only once the deployment exists (first boot: the dev apply
      # below creates it; later ticks find it and restart on jar changes).
      if kubectl get deployment ${devSync.identity} \
        -n ${devSync.namespace} >/dev/null 2>&1; then
        kubectl rollout restart deployment/${devSync.identity} -n ${devSync.namespace}
        echo "mc-gitops-apply: plugin set changed; restarted ${devSync.identity}"
      fi
    fi
  '';
in
pkgs.writeShellScriptBin "mc-gitops-apply" ''
  set -euo pipefail
  export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

  # One shared working tree and rendered.yaml: serialize concurrent applies.
  # During a system switch the install oneshots run prod and dev in parallel;
  # interleaving let one overlay's `git reset --hard` revert the other's image
  # sed (the dev deployment briefly came up on `:latest`), and the shared
  # rendered.yaml let prod's prune loop read dev's output and delete the live
  # prod ConfigMaps out from under initializing pods.
  exec 9>/var/lib/mc-gitops.lock
  ${pkgs.util-linux}/bin/flock 9

  DIR=/var/lib/mc-gitops
  if [ ! -d "$DIR/.git" ]; then
    git clone --depth 1 --branch ${lib.escapeShellArg branch} ${lib.escapeShellArg repoUrl} "$DIR"
  fi
  git -C "$DIR" fetch --depth 1 origin ${lib.escapeShellArg branch}
  git -C "$DIR" reset --hard FETCH_HEAD

  # Content-addressed image tags written by the Nix install oneshots.
  LOBBY_TAG=latest
  PROXY_TAG=latest
  HCF_TAG=latest
  TNTRUN_TAG=latest
  DEV_TAG=latest
  for f in /etc/mc-image-tags/*.env; do
    if [ -f "$f" ]; then
      . "$f"
    fi
  done

  OVERLAY=''${1:-prod}
  case "$OVERLAY" in
    prod)
      sed -i "s|image: localhost/guildedthorn/mc-lobby:.*|image: localhost/guildedthorn/mc-lobby:$LOBBY_TAG|" "$DIR/prod/lobby-fleet.yaml"
      sed -i "s|image: localhost/guildedthorn/mc-velocity:.*|image: localhost/guildedthorn/mc-velocity:$PROXY_TAG|" "$DIR/prod/velocity-deployment.yaml"
      sed -i "s|image: localhost/guildedthorn/mc-hcf:.*|image: localhost/guildedthorn/mc-hcf:$HCF_TAG|" "$DIR/prod/hcf-deployment.yaml"
      sed -i "s|image: localhost/guildedthorn/mc-tntrun:.*|image: localhost/guildedthorn/mc-tntrun:$TNTRUN_TAG|" "$DIR/prod/tntrun-deployment.yaml"

      ${pkgs.kustomize}/bin/kustomize build "$DIR/prod" > "$DIR/rendered.yaml"

      # Point the Fleet's configMap ref at the hashed generated name. The `$`
      # anchor matches only the bare reference (the generated resource carries
      # the -<hash> suffix and does not match). No Fleet in the dev overlay,
      # so the dev branch skips this entirely.
      GEN=$(grep -oE 'name: mc-lobby-config-[a-z0-9]+' "$DIR/rendered.yaml" | head -1 | cut -d' ' -f2)
      if [ -n "$GEN" ]; then
        sed -i -E "s/^([[:space:]]*)name: mc-lobby-config\$/\1name: $GEN/" "$DIR/rendered.yaml"
      fi

      kubectl apply -f "$DIR/rendered.yaml"

      # Prune stale generated ConfigMaps: each config edit adds a new hash
      # suffix and the old one lingers. Delete any <name>-<hash> ConfigMap
      # that is not referenced by the current rendered output.
      for prefix in mc-lobby-config mc-hcf-config mc-tntrun-config mc-velocity-config; do
        for cm in $(kubectl get cm -n mc -o name | sed 's|.*\/||' | grep "^''${prefix}-"); do
          if ! grep -q "name: ''${cm}$" "$DIR/rendered.yaml"; then
            kubectl delete cm -n mc "$cm"
          fi
        done
      done
      ;;
    dev)
      sed -i "s|image: localhost/guildedthorn/mc-lobby:.*|image: localhost/guildedthorn/mc-lobby:$DEV_TAG|" "$DIR/dev/dev-deployment.yaml"

      ${pluginSync}

      ${pkgs.kustomize}/bin/kustomize build "$DIR/dev" > "$DIR/rendered.yaml"

      kubectl apply -f "$DIR/rendered.yaml"

      # Prune stale generated ConfigMaps (same rule as prod, dev namespace).
      for cm in $(kubectl get cm -n mc-dev -o name | sed 's|.*\/||' | grep "^mc-dev-config-"); do
        if ! grep -q "name: ''${cm}$" "$DIR/rendered.yaml"; then
          kubectl delete cm -n mc-dev "$cm"
        fi
      done
      ;;
    *)
      echo "usage: mc-gitops-apply [prod|dev]" >&2
      exit 2
      ;;
  esac
''
