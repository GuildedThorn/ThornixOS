{
  nixos.modules.mc-dev =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.thorn.mc-dev;
      k3s = config.thorn.mc-cluster.k3s;
      clusterEnabled = config.thorn.mc-cluster.enable or false;

      stateDir = "/var/lib/mc-dev";
      pluginDir = "${stateDir}/plugins";

      # Reuse the lobby-pool builders with a synthetic pool cfg so the dev
      # server image carries exactly the same Paper config + entrypoint code
      # as prod lobbies; only `environment` (the tag prefix) and the values
      # differ. Nix laziness means the proxy image is never evaluated.
      poolCfg = {
        inherit (cfg)
          networkName
          environment
          domainSuffix
          maxPlayersPerLobby
          whitelist
          ops
          ;
        maxLobbies = 1;
        lobbyPort = cfg.gamePort;
        rconPort = cfg.rconPort;
        identity = cfg.identity;
        namespace = cfg.namespace;
        lobbyHeapGb = cfg.heapGb;
        proxyHeapGb = 1;
        autoscalerInterval = 30;
      };

      configs = import ../../lib/mc/configs.nix {
        inherit lib;
        cfg = poolCfg;
      };
      entrypoints = import ../../lib/mc/entrypoints.nix {
        inherit pkgs;
        cfg = poolCfg;
      };
      images = import ../../lib/mc/images.nix {
        inherit pkgs configs entrypoints;
        # images.nix reads only cfg.environment; poolCfg carries it.
        cfg = poolCfg;
      };

      namespaceManifest = pkgs.writeText "mc-dev-namespace.yaml" ''
        apiVersion: v1
        kind: Namespace
        metadata:
          name: ${cfg.namespace}
          labels:
            app: thornix-mc
      '';

      # Dev deployment: the same lobby image as prod, but plugins arrive via a
      # hostPath kept fresh by mc-dev-sync (floating snapshots) instead of
      # being baked into the image, and the game port is exposed with a
      # hostPort so the server is directly joinable on the LAN. Recreate
      # strategy: the hostPort pins one pod at a time, so a RollingUpdate
      # surge pod could not bind the port until the old pod dies.
      devManifest = pkgs.writeText "mc-dev-deployment.yaml" ''
        apiVersion: apps/v1
        kind: Deployment
        metadata:
          name: ${cfg.identity}
          namespace: ${cfg.namespace}
          labels:
            app: ${cfg.identity}
        spec:
          replicas: 1
          strategy:
            type: Recreate
          selector:
            matchLabels:
              app: ${cfg.identity}
          template:
            metadata:
              labels:
                app: ${cfg.identity}
            spec:
              containers:
                - name: lobby
                  image: localhost/guildedthorn/mc-lobby:${images.lobbyTag}
                  imagePullPolicy: IfNotPresent
                  envFrom:
                    - secretRef:
                        name: mc-secrets
                  ports:
                    - name: game
                      containerPort: ${toString cfg.gamePort}
                      hostPort: ${toString cfg.externalPort}
                    - name: rcon
                      containerPort: ${toString cfg.rconPort}
                  volumeMounts:
                    - name: plugins
                      mountPath: /data/plugins
                      # Writable: Paper creates each plugin's data folder
                      # (plugins/<Name>/) and plugins save configs there; a
                      # read-only mount breaks saveConfig. Sync replaces jars
                      # by atomic rename, which is safe against open FDs.
                  readinessProbe:
                    tcpSocket:
                      port: ${toString cfg.gamePort}
                    initialDelaySeconds: 15
                    periodSeconds: 10
                  resources:
                    requests:
                      memory: "${toString (cfg.heapGb * 1024)}Mi"
                    limits:
                      memory: "${toString ((cfg.heapGb + 1) * 1024)}Mi"
              volumes:
                - name: plugins
                  hostPath:
                    path: ${pluginDir}
                    type: DirectoryOrCreate
      '';

      # Pull the newest published snapshot of every configured plugin from
      # reposilite into the hostPath plugin dir, then restart the dev server
      # when any jar changed. Reposilite keeps only the latest snapshot per
      # version, so each fetch is cheap and always current. Snapshot jars are
      # timestamped (aethralis-x-0.1.0-<ts>-<n>.jar); the version dir's
      # maven-metadata.xml names the current one. A plain string body: the
      # sync service assigns it to `script` (string type) and the install
      # oneshot inlines it as a command. Runs as a oneshot: the timer keeps
      # it fresh, and `systemctl start mc-dev-sync` forces a check after a
      # manual publish.
      syncBody = ''
        set -euo pipefail
        export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
        mkdir -p ${pluginDir}
        cd ${pluginDir}

        auth=${lib.escapeShellArg "${cfg.reposiliteUser}:${cfg.reposilitePassword}"}

        for artifact in ${lib.concatStringsSep " " cfg.plugins}; do
          base="${cfg.reposiliteUrl}/net/aethralis/$artifact/${cfg.snapshotVersion}"
          meta=$(curl -sf --max-time 30 -u "$auth" "$base/maven-metadata.xml")
          value=$(printf '%s\n' "$meta" | awk '
            /<extension>jar<\/extension>/ { f = 1; next }
            f && /<value>/ { sub(/.*<value>/, ""); sub(/<\/value>.*/, ""); print; exit }
          ')
          if [ -z "$value" ]; then
            echo "mc-dev-sync: no jar snapshot published for $artifact" >&2
            exit 1
          fi
          jar="$artifact-$value.jar"
          curl -sf --max-time 120 -u "$auth" -o "$jar.tmp" "$base/$jar"
          mv -f "$jar.tmp" "$jar"
          echo "mc-dev-sync: $artifact -> $value"
        done

        # Drop jars whose artifact is no longer configured.
        for stale in *.jar; do
          keep=no
          for artifact in ${lib.concatStringsSep " " cfg.plugins}; do
            case "$stale" in
              "$artifact"-*) keep=yes ;;
            esac
          done
          [ "$keep" = yes ] || rm -f -- "$stale"
        done

        new=$(sha256sum ./*.jar | sha256sum | awk '{ print $1 }')
        old=$(cat ${stateDir}/last.sha256 2>/dev/null || echo "")
        if [ "$new" != "$old" ]; then
          printf '%s\n' "$new" > ${stateDir}/last.sha256
          # Restart only once the deployment exists (first boot: install
          # applies manifests, then runs this script itself).
          if ${pkgs.kubectl}/bin/kubectl get deployment ${cfg.identity} \
            -n ${cfg.namespace} >/dev/null 2>&1; then
            ${pkgs.kubectl}/bin/kubectl rollout restart \
              deployment/${cfg.identity} -n ${cfg.namespace}
            echo "mc-dev-sync: plugin set changed; restarted ${cfg.identity}"
          fi
        fi
      '';

      forwardingSecret = config.sops.secrets."minecraft/forwarding-secret".path;
      rconSecret = config.sops.secrets."minecraft/rcon-password".path;
    in
    {
      options.thorn.mc-dev = {
        enable = lib.mkEnableOption "Minecraft dev server tracking floating reposilite snapshots";

        environment = lib.mkOption {
          type = lib.types.enum [
            "dev"
            "prod"
          ];
          default = "dev";
          description = "Image tag prefix; dev keeps the dev stack off prod tags.";
        };

        namespace = lib.mkOption {
          type = lib.types.str;
          default = "mc-dev";
        };

        identity = lib.mkOption {
          type = lib.types.str;
          default = "mc-dev";
        };

        networkName = lib.mkOption {
          type = lib.types.str;
          default = "Aethralis Dev";
        };

        domainSuffix = lib.mkOption {
          type = lib.types.str;
          default = "mc.theroux.local";
        };

        maxPlayersPerLobby = lib.mkOption {
          type = lib.types.int;
          default = 40;
        };

        gamePort = lib.mkOption {
          type = lib.types.port;
          default = 25565;
          description = "Port the Paper server binds inside the pod.";
        };

        rconPort = lib.mkOption {
          type = lib.types.port;
          default = 25575;
        };

        externalPort = lib.mkOption {
          type = lib.types.port;
          default = 25566;
          description = ''
            hostPort exposed on the node IP for LAN joins. Must not collide
            with the prod Velocity LoadBalancer (25565 on every node).
          '';
        };

        heapGb = lib.mkOption {
          type = lib.types.int;
          default = 2;
        };

        whitelist = lib.mkOption {
          description = "Players allowed to join; empty list disables the whitelist (open dev server).";
          type = lib.types.listOf (
            lib.types.submodule {
              options = {
                name = lib.mkOption { type = lib.types.str; };
                uuid = lib.mkOption { type = lib.types.str; };
              };
            }
          );
          default = [ ];
        };

        ops = lib.mkOption {
          type = lib.types.listOf (
            lib.types.submodule {
              options = {
                name = lib.mkOption { type = lib.types.str; };
                uuid = lib.mkOption { type = lib.types.str; };
              };
            }
          );
          default = [ ];
        };

        plugins = lib.mkOption {
          description = ''
            Reposilite artifact names (repo names under net.aethralis) pulled
            as floating snapshots at startup and kept fresh by the sync timer.
          '';
          type = lib.types.listOf lib.types.str;
          default = [
            "aethralis-hcf"
            "aethralis-lobby"
          ];
        };

        snapshotVersion = lib.mkOption {
          type = lib.types.str;
          default = "0.1.0-SNAPSHOT";
        };

        reposiliteUrl = lib.mkOption {
          type = lib.types.str;
          default = "https://reposilite.guildedthorn.arpa/private";
        };

        reposiliteUser = lib.mkOption {
          type = lib.types.str;
          default = "s";
        };

        reposilitePassword = lib.mkOption {
          type = lib.types.str;
          default = "";
          description = ''
            Read password for the reposilite user. v1 keeps it in the (private)
            host config; move to sops once an age identity can edit
            minecraft-secrets.yaml unattended.
          '';
        };

        syncInterval = lib.mkOption {
          type = lib.types.int;
          default = 300;
          description = "Seconds between snapshot checks (oneshot mc-dev-sync).";
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = clusterEnabled;
            message = "mc-dev requires mc-cluster (k3s). Enable thorn.mc-cluster first.";
          }
        ];

        networking.firewall.allowedTCPPorts = [ cfg.externalPort ];

        # Same secrets the lobby pool uses (velocity forwarding + RCON), so the
        # dev server config renders identically. Duplicate sops declarations
        # across mc-lobby/mc-dev merge cleanly.
        sops.secrets."minecraft/forwarding-secret" = {
          sopsFile = ../../hosts/shared/minecraft-secrets.yaml;
          key = "forwarding_secret";
          mode = "0400";
        };
        sops.secrets."minecraft/rcon-password" = {
          sopsFile = ../../hosts/shared/minecraft-secrets.yaml;
          key = "rcon_password";
          mode = "0400";
        };

        systemd.tmpfiles.rules = [
          "d ${stateDir} 0755 root root -"
          "d ${pluginDir} 0755 root root -"
        ];

        systemd.services.mc-dev-install = lib.mkIf (k3s.role == "server") {
          description = "Apply the Minecraft dev server to the k3s cluster";
          after = [ "k3s.service" ];
          requires = [ "k3s.service" ];
          wantedBy = [ "multi-user.target" ];
          path = [
            pkgs.kubectl
            pkgs.k3s
            pkgs.curl
            pkgs.gawk
          ];
          environment.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            TimeoutStartSec = "15m";
            # Self-heal: a failed apply would otherwise wedge in failed state
            # (switch-to-configuration does not re-run a failed oneshot), so a
            # fix commit would deploy yet leave the server stale. Retry every 30s.
            Restart = "on-failure";
            RestartSec = "30s";
          };
          script = ''
            set -euo pipefail

            k3s ctr -n k8s.io images import ${images.lobbyImage}

            kubectl apply -f ${namespaceManifest}
            kubectl create secret generic mc-secrets \
              -n ${cfg.namespace} \
              --from-file=FORWARDING_SECRET=${forwardingSecret} \
              --from-file=RCON_PASSWORD=${rconSecret} \
              --dry-run=client -o yaml | kubectl apply -f -
            kubectl apply -f ${devManifest}

            # Best-effort first plugin fetch; the timer retries on failure.
            # Subshell isolates syncBody's `set -euo pipefail` and its exits.
            set +e
            ( ${syncBody} )
            sync_rc=$?
            set -e
            if [ "$sync_rc" -ne 0 ]; then
              echo "mc-dev-sync: initial sync failed; timer will retry"
            fi

            kubectl rollout status --timeout=600s deployment/${cfg.identity} -n ${cfg.namespace}
          '';
        };

        systemd.services.mc-dev-sync = lib.mkIf (k3s.role == "server") {
          description = "Refresh dev server plugins from reposilite floating snapshots";
          after = [ "mc-dev-install.service" ];
          path = [
            pkgs.kubectl
            pkgs.curl
            pkgs.gawk
          ];
          environment.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
          serviceConfig = {
            Type = "oneshot";
            TimeoutStartSec = "10min";
          };
          script = syncBody;
        };

        systemd.timers.mc-dev-sync = lib.mkIf (k3s.role == "server") {
          description = "Periodic reposilite snapshot check for the dev server";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "5min";
            OnUnitActiveSec = "${toString cfg.syncInterval}s";
            RandomizedDelaySec = "30s";
          };
        };
      };
    };
}
