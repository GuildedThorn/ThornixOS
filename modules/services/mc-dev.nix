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

      # Dev workload manifests + runtime config now live in the aethralis-mc
      # Gitops repo (dev/ overlay). This module keeps the host-side pieces:
      # the image build, the reposilite plugin sync (credentials stay Nix-side;
      # the repo is public), namespace/secret bootstrap, and the apply.
      gitops = import ../../lib/mc/gitops.nix {
        inherit pkgs lib;
        repoUrl = config.thorn.mc-cluster.gitops.repo;
        branch = config.thorn.mc-cluster.gitops.branch;
        devSync = {
          inherit (cfg)
            plugins
            snapshotVersion
            reposiliteUrl
            reposiliteUser
            reposilitePassword
            identity
            namespace
            ;
          stateDir = stateDir;
        };
      };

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
            "aethralis-tntrun"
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
            minecraft-secrets.yaml unattended. It is baked into the gitops
            apply script, which refreshes the dev plugins on every tick.
          '';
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
            pkgs.git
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

            # Content-addressed tag for the gitops overlay: mc-gitops-apply
            # dev rewrites it into the dev deployment manifest.
            mkdir -p /etc/mc-image-tags
            printf 'DEV_TAG=%s\n' ${images.lobbyTag} > /etc/mc-image-tags/dev.env

            # Namespace + secret first; the repo apply is idempotent over
            # these. Plugin sync runs inside the dev apply (before the
            # kustomize build), so the first pod boots with plugins in place.
            kubectl apply -f ${namespaceManifest}
            kubectl create secret generic mc-secrets \
              -n ${cfg.namespace} \
              --from-file=FORWARDING_SECRET=${forwardingSecret} \
              --from-file=RCON_PASSWORD=${rconSecret} \
              --dry-run=client -o yaml | kubectl apply -f -

            ${gitops}/bin/mc-gitops-apply dev

            kubectl rollout status --timeout=600s deployment/${cfg.identity} -n ${cfg.namespace}
          '';
        };
      };
    };
}
