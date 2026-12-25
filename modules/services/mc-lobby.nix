{
  nixos.modules.mc-lobby =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.thorn.mc-lobby;
      k3s = config.thorn.mc-cluster.k3s;
      clusterEnabled = config.thorn.mc-cluster.enable or false;
      # mc-hcf-install (image import + HCF_TAG publication) runs BEFORE this
      # unit so the gitops apply always sees a complete tag set; guarded so
      # hosts without mc-hcf still order cleanly. Same for mc-tntrun-install.
      mcHcfEnabled = config.thorn.mc-hcf.enable or false;
      mcTntrunEnabled = config.thorn.mc-tntrun.enable or false;

      # Pure builders live under lib/mc/ (outside modules/, which import-tree
      # would otherwise load as flake-parts modules). Each takes explicit
      # arguments so the module body stays options + wiring only.
      configs = import ../../lib/mc/configs.nix { inherit lib cfg; };
      entrypoints = import ../../lib/mc/entrypoints.nix { inherit pkgs cfg; };
      images = import ../../lib/mc/images.nix {
        inherit
          pkgs
          cfg
          configs
          entrypoints
          ;
      };
      manifests = import ../../lib/mc/manifests.nix { inherit pkgs cfg; };
      # When the dev server is enabled, its floating-snapshot plugin sync is
      # embedded in the shared apply script (the dev overlay branch runs it
      # before kustomize build). The same attrset shape is built in mc-dev.nix
      # so both modules evaluate the same derivation.
      mcDevEnabled = config.thorn.mc-dev.enable;
      devSync =
        if mcDevEnabled then
          {
            inherit (config.thorn.mc-dev)
              plugins
              snapshotVersion
              reposiliteUrl
              reposiliteUser
              reposilitePassword
              identity
              namespace
              ;
            stateDir = "/var/lib/mc-dev";
          }
        else
          null;
      gitops = import ../../lib/mc/gitops.nix {
        inherit
          pkgs
          lib
          devSync
          ;
        repoUrl = config.thorn.mc-cluster.gitops.repo;
        branch = config.thorn.mc-cluster.gitops.branch;
      };

      forwardingSecret = config.sops.secrets."minecraft/forwarding-secret".path;
      rconSecret = config.sops.secrets."minecraft/rcon-password".path;
    in
    {
      options.thorn.mc-lobby = {
        enable = lib.mkEnableOption "Minecraft lobby pool: Velocity proxy + Agones-managed Paper lobby fleet";

        networkName = lib.mkOption {
          description = "Network name shown in the proxy and lobby MOTDs.";
          type = lib.types.str;
          default = "Aethralis";
        };

        environment = lib.mkOption {
          type = lib.types.enum [
            "dev"
            "prod"
          ];
          default = "dev";
        };

        domainSuffix = lib.mkOption {
          type = lib.types.str;
          default = "mc.theroux.local";
        };

        velocityOnlineMode = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Whether the Velocity proxy authenticates players with Mojang.
            Set false for LAN/offline testing (offline-mode clients then rely
            on backend whitelist name matching); flip back on for real players.
          '';
        };

        maxPlayersPerLobby = lib.mkOption {
          type = lib.types.int;
          default = 40;
        };

        maxLobbies = lib.mkOption {
          type = lib.types.int;
          default = 4;
        };

        lobbyPort = lib.mkOption {
          type = lib.types.port;
          default = 25565;
        };

        rconPort = lib.mkOption {
          type = lib.types.port;
          default = 25575;
        };

        identity = lib.mkOption {
          type = lib.types.str;
          default = "mc-lobby";
        };

        namespace = lib.mkOption {
          type = lib.types.str;
          default = "mc";
        };

        whitelist = lib.mkOption {
          description = ''
            Players allowed to join. Each entry needs the account name and its
            Mojang UUID (resolved online by the Velocity proxy). An empty list
            disables the whitelist.
          '';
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
          description = ''
            Operators (level 4), each with the account name and its Mojang UUID.
          '';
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

        lobbyHeapGb = lib.mkOption {
          type = lib.types.int;
          default = 2;
        };

        proxyHeapGb = lib.mkOption {
          type = lib.types.int;
          default = 1;
        };

        autoscalerInterval = lib.mkOption {
          type = lib.types.int;
          default = 30;
          description = "Seconds between FleetAutoscaler sync ticks.";
        };

        snapshotVersion = lib.mkOption {
          type = lib.types.str;
          default = "0.1.0-SNAPSHOT";
          description = "Reposilite version the plugin pins resolve against.";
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
            Read password for the reposilite user, materialised into a netrc
            in the store for the image build. v1 keeps it in the host config
            (LAN-only, read-only); move to sops once an age identity can edit
            minecraft-secrets.yaml unattended.
          '';
        };

        pluginPins = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                value = lib.mkOption {
                  type = lib.types.str;
                  description = "Timestamped snapshot value (maven-metadata.xml <value> of the jar extension).";
                };
                sha256 = lib.mkOption {
                  type = lib.types.str;
                  description = "sha256 of the pinned jar.";
                };
              };
            }
          );
          default = { };
          description = ''
            Prod plugin pins baked into the images: artifact name -> pinned
            reposilite snapshot. Keys recognised by lib/mc/images.nix:
            aethralis-lobby (lobby image) and aethralis-velocity (proxy
            image). Bump value+sha256 after CI publishes a new snapshot; the
            content-addressed tags change, so pods roll on apply.
          '';
        };

        extraPluginPins = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                url = lib.mkOption {
                  type = lib.types.str;
                  description = "Direct jar download URL.";
                };
                sha256 = lib.mkOption {
                  type = lib.types.str;
                  description = "sha256 of the jar.";
                };
              };
            }
          );
          default = { };
          description = ''
            URL-pinned jars baked into the lobby backend image (lib/mc/
            extraPlugins.nix). Used for third-party jars that never touch
            reposilite — e.g. ViaVersion + ViaBackwards, which let older
            clients join: Velocity forwards the client's protocol version to
            the Paper backend, so the backend must bridge it.
          '';
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = clusterEnabled;
            message = "mc-lobby requires mc-cluster (k3s + Agones). Enable thorn.mc-cluster first.";
          }
        ];

        networking.firewall.allowedTCPPorts = [ cfg.lobbyPort ];

        # Velocity forwarding secret + RCON password, decrypted to
        # /run/secrets/minecraft/* by sops-nix. Keys are upper-case so the
        # resulting k8s Secret can be projected via envFrom without renaming.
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

        systemd.services.mc-lobby-install = lib.mkIf (k3s.role == "server") {
          description = "Apply Minecraft lobby pool to the k3s cluster";
          after = [
            "mc-agones-install.service"
          ]
          ++ lib.optionals mcHcfEnabled [ "mc-hcf-install.service" ]
          ++ lib.optionals mcTntrunEnabled [ "mc-tntrun-install.service" ];
          requires = [
            "mc-agones-install.service"
          ]
          ++ lib.optionals mcHcfEnabled [ "mc-hcf-install.service" ]
          ++ lib.optionals mcTntrunEnabled [ "mc-tntrun-install.service" ];
          path = [
            pkgs.kubectl
            pkgs.k3s
            pkgs.git
          ];
          environment.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            TimeoutStartSec = "15m";
            # Self-heal: a failed apply (e.g. an invalid FleetAutoscaler) would
            # otherwise sit in failed state, and switch-to-configuration does not
            # re-run a failed oneshot on the next activation — so a fix commit
            # would deploy "successfully" yet leave prod stale. Retrying every
            # 30s means the next good config converges without a manual
            # reset-failed, and a bad commit can no longer wedge the pool.
            Restart = "on-failure";
            RestartSec = "30s";
          };
          script = ''
            set -euo pipefail

            k3s ctr -n k8s.io images import ${images.lobbyImage}
            k3s ctr -n k8s.io images import ${images.proxyImage}

            # Content-addressed tags for the gitops overlay: the apply script
            # rewrites them into the manifests, so a pin bump rolls the pods
            # without touching the aethralis-mc repo.
            mkdir -p /etc/mc-image-tags
            printf 'LOBBY_TAG=%s\nPROXY_TAG=%s\n' \
              ${images.lobbyTag} ${images.proxyTag} > /etc/mc-image-tags/lobby.env

            # Namespace + RBAC first: the injected SDK sidecar needs the
            # per-namespace agones-sdk SA, and the proxy needs its allocation
            # Role. The repo apply is idempotent over these.
            kubectl apply -f ${manifests.namespace}
            kubectl apply -f ${manifests.rbac}

            kubectl create secret generic mc-secrets \
              -n ${cfg.namespace} \
              --from-file=FORWARDING_SECRET=${forwardingSecret} \
              --from-file=RCON_PASSWORD=${rconSecret} \
              --dry-run=client -o yaml | kubectl apply -f -

            # Fleet, autoscaler, services, deployments, and all runtime config
            # are owned by the aethralis-mc repo (Gitops); the mc-gitops-sync
            # timer keeps them applied.
            ${gitops}/bin/mc-gitops-apply

            kubectl rollout status --timeout=600s deployment/mc-velocity -n ${cfg.namespace}

            # Wait for the first lobby GameServer to reach Ready. With
            # health.disabled the lobby plugin marks it via the SDK after the
            # MC server loads; anything else means a real problem.
            deadline=$((SECONDS + 600))
            while :; do
              state=$(kubectl get gameservers.agones.dev -n ${cfg.namespace} \
                -l app=${cfg.identity} -o jsonpath='{.items[0].status.state}' 2>/dev/null || true)
              if [ "$state" = "Ready" ]; then
                break
              fi
              if [ "$SECONDS" -ge "$deadline" ]; then
                echo "mc-lobby-install: timed out waiting for a Ready lobby (last state: '$state')" >&2
                exit 1
              fi
              sleep 5
            done
          '';
        };

        # Gitops timer: pull the manifests repo and re-apply every 60s. Tuning
        # commits to aethralis-mc deploy through this path — no Nix commit, no
        # system switch. ConfigMap hash changes roll the Deployments (and, via
        # the apply script's Fleet ref rewrite + strategy Recreate, the
        # GameServers) automatically. With the dev server enabled, the dev
        # overlay (including its reposilite plugin refresh) is re-applied too.
        systemd.services.mc-gitops-sync = lib.mkIf (k3s.role == "server") {
          description = "Apply the aethralis-mc Gitops manifests to the k3s cluster";
          after = [ "mc-lobby-install.service" ] ++ lib.optionals mcDevEnabled [ "mc-dev-install.service" ];
          path = [
            pkgs.git
            pkgs.kubectl
            pkgs.curl
            pkgs.gawk
          ];
          environment.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
          serviceConfig.Type = "oneshot";
          script = ''
            set -euo pipefail
            ${gitops}/bin/mc-gitops-apply prod
            ${lib.optionalString mcDevEnabled "\n${gitops}/bin/mc-gitops-apply dev"}
          '';
        };

        systemd.timers.mc-gitops-sync = lib.mkIf (k3s.role == "server") {
          wantedBy = [ "timers.target" ];
          partOf = [ "mc-gitops-sync.service" ];
          timerConfig = {
            OnBootSec = "2m";
            OnUnitActiveSec = "60s";
            RandomizedDelaySec = "15s";
          };
        };
      };
    };
}
