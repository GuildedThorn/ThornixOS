# Gitops apply script for the Aethralis Minecraft network. Pulls the
# aethralis-mc manifests repo and applies the prod overlay with kustomize,
# so runtime tuning (velocity/bukkit config, whitelists, Fleet/FAS sizing,
# manifests) deploys without a Nix commit — the ThornixOS side owns only the
# host base and the container images.
#
# Image tags stay Nix-authoritative: the install oneshots write the current
# content-addressed tags to /etc/mc-image-tags/*.env and this script rewrites
# the image lines accordingly (kustomize `images:` does not propagate from a
# nested kustomization, so sed on one line per workload).
#
# Kustomize rewrites configMap references in Deployments but NOT inside the
# Fleet's nested template, so the built output is post-processed to point the
# Fleet at the hashed generated configMap name; a config edit then changes the
# Fleet spec and strategy: Recreate rolls the GameServers.
{
  lib,
  pkgs,
  repoUrl,
  branch,
}:
pkgs.writeShellScriptBin "mc-gitops-apply" ''
  set -euo pipefail
  export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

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
  for f in /etc/mc-image-tags/*.env; do
    if [ -f "$f" ]; then
      . "$f"
    fi
  done

  sed -i "s|image: localhost/guildedthorn/mc-lobby:.*|image: localhost/guildedthorn/mc-lobby:$LOBBY_TAG|" "$DIR/prod/lobby-fleet.yaml"
  sed -i "s|image: localhost/guildedthorn/mc-velocity:.*|image: localhost/guildedthorn/mc-velocity:$PROXY_TAG|" "$DIR/prod/velocity-deployment.yaml"
  sed -i "s|image: localhost/guildedthorn/mc-hcf:.*|image: localhost/guildedthorn/mc-hcf:$HCF_TAG|" "$DIR/prod/hcf-deployment.yaml"

  ${pkgs.kustomize}/bin/kustomize build "$DIR/prod" > "$DIR/rendered.yaml"

  # Point the Fleet's configMap ref at the hashed generated name. The `$`
  # anchor matches only the bare reference (the generated resource carries
  # the -<hash> suffix and does not match).
  GEN=$(grep -oE 'name: mc-lobby-config-[a-z0-9]+' "$DIR/rendered.yaml" | head -1 | cut -d' ' -f2)
  sed -i -E "s/^([[:space:]]*)name: mc-lobby-config\$/\1name: $GEN/" "$DIR/rendered.yaml"

  kubectl apply -f "$DIR/rendered.yaml"

  # Prune stale generated ConfigMaps: each config edit adds a new hash suffix
  # and the old one lingers. Delete any <name>-<hash> ConfigMap that is not
  # referenced by the current rendered output.
  for prefix in mc-lobby-config mc-hcf-config mc-velocity-config; do
    for cm in $(kubectl get cm -n mc -o name | sed 's|.*\/||' | grep "^''${prefix}-"); do
      if ! grep -q "name: ''${cm}$" "$DIR/rendered.yaml"; then
        kubectl delete cm -n mc "$cm"
      fi
    done
  done
''
