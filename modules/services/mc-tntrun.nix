{
  nixos.modules.mc-tntrun =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.thorn.mc-tntrun;
      k3s = config.thorn.mc-cluster.k3s;
      clusterEnabled = config.thorn.mc-cluster.enable or false;

      # Same pool-cfg pattern as mc-hcf: reuse the lobby-pool config and
      # entrypoint builders so the TNT Run image carries the same Paper setup
      # as prod lobbies, with `bukkit.yml` added to bind the default world to
      # the Aethralis-TntRun void chunk generator. `environment`/`identity`/
      # values differ.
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

      shortHash = s: builtins.substring 0 12 (builtins.hashString "sha256" s);

      # Prod plugin pin: the TNT Run jar CI published to reposilite, baked into
      # the image at /data/plugins. Empty pin (dev) bakes nothing.
      reposilite = import ../../lib/mc/reposilite.nix {
        inherit pkgs;
        reposiliteUrl = cfg.reposiliteUrl;
        reposiliteUser = cfg.reposiliteUser;
        reposilitePassword = cfg.reposilitePassword;
        snapshotVersion = cfg.snapshotVersion;
      };

      tntrunPin = cfg.pluginPins."aethralis-tntrun" or null;
      tntrunJar =
        if tntrunPin == null then
          null
        else
          reposilite.mkPlugin "aethralis-tntrun" tntrunPin.value tntrunPin.sha256;
      pinHash = if tntrunPin == null then "" else tntrunPin.value + tntrunPin.sha256;

      # URL-pinned jars (e.g. the Via stack) baked next to the reposilite pin.
      extraPlugins = import ../../lib/mc/extraPlugins.nix {
        inherit pkgs;
        extraPluginPins = cfg.extraPluginPins or { };
      };

      tntrunTag = "${cfg.environment}-${
        shortHash (
          configs.playerProperties
          + configs.paperGlobal
          + configs.whitelistJson
          + configs.opsJson
          + configs.tntrunBukkitYml
          + toString entrypoints.tntrunEntrypoint
          + toString pkgs.coreutils
          + pkgs.jdk25.version
          + pkgs.papermc.version
          + pinHash
          + extraPlugins.hash
        )
      }";

      tntrunImage = pkgs.dockerTools.buildLayeredImage {
        name = "localhost/guildedthorn/${cfg.identity}";
        tag = tntrunTag;
        contents = [
          pkgs.coreutils
          pkgs.jdk25
          pkgs.gnused
          (pkgs.runCommand "mc-tntrun-server-jar" { } ''
            mkdir -p $out
            cp ${pkgs.papermc}/share/papermc/papermc.jar $out/tntrun.jar
          '')
          entrypoints.tntrunEntrypoint
        ]
        ++ (
          if tntrunJar == null then
            [ ]
          else
            [
              (pkgs.runCommand "mc-tntrun-plugin" { } ''
                mkdir -p $out/data/plugins
                cp ${tntrunJar} $out/data/plugins/aethralis-tntrun.jar
              '')
            ]
        )
        ++ extraPlugins.contents;
        extraCommands = ''
          mkdir -p ./opt ./data
          printf '%s' '${configs.playerProperties}' > ./opt/server.properties.tmpl
          printf '%s' '${configs.paperGlobal}' > ./opt/paper-global.yml.tmpl
          printf '%s' '${configs.whitelistJson}' > ./opt/whitelist.json
          printf '%s' '${configs.opsJson}' > ./opt/ops.json
          printf '%s' '${configs.tntrunBukkitYml}' > ./opt/bukkit.yml
        '';
        config = {
          WorkingDir = "/data";
          Entrypoint = [ "/entrypoint.sh" ];
        };
      };

    in
    {
      options.thorn.mc-tntrun = {
        enable = lib.mkEnableOption "Minecraft TNT Run game server (static backend)";

        environment = lib.mkOption {
          type = lib.types.enum [
            "dev"
            "prod"
          ];
          default = "dev";
          description = "Image tag prefix; keeps the dev stack off prod tags.";
        };

        namespace = lib.mkOption {
          type = lib.types.str;
          default = "mc";
        };

        identity = lib.mkOption {
          type = lib.types.str;
          default = "mc-tntrun";
        };

        networkName = lib.mkOption {
          type = lib.types.str;
          default = "Aethralis";
        };

        domainSuffix = lib.mkOption {
          type = lib.types.str;
          default = "mc.theroux.local";
        };

        maxPlayersPerLobby = lib.mkOption {
          type = lib.types.int;
          default = 24;
          description = "Max players rendered into server.properties (arena capacity).";
        };

        gamePort = lib.mkOption {
          type = lib.types.port;
          default = 25565;
        };

        rconPort = lib.mkOption {
          type = lib.types.port;
          default = 25575;
        };

        heapGb = lib.mkOption {
          type = lib.types.int;
          default = 2;
        };

        whitelist = lib.mkOption {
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
          description = "Read password for the reposilite user (store netrc; sops later).";
        };

        pluginPins = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                value = lib.mkOption { type = lib.types.str; };
                sha256 = lib.mkOption { type = lib.types.str; };
              };
            }
          );
          default = { };
          description = ''
            Prod plugin pins baked into the image: artifact name -> pinned
            reposilite snapshot. Recognised key: aethralis-tntrun.
          '';
        };

        extraPluginPins = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                url = lib.mkOption { type = lib.types.str; };
                sha256 = lib.mkOption { type = lib.types.str; };
              };
            }
          );
          default = { };
          description = ''
            URL-pinned jars baked into the image (lib/mc/extraPlugins.nix),
            e.g. the Via stack bridging older clients through Velocity.
          '';
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = clusterEnabled;
            message = "mc-tntrun requires mc-cluster (k3s + Agones). Enable thorn.mc-cluster first.";
          }
        ];

        # Same secrets the lobby pool uses (velocity forwarding + RCON), so the
        # rendered server config matches; duplicate sops declarations merge.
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

        # Image import + tag publication only: the Deployment, Service, and
        # all runtime config live in the aethralis-mc Gitops repo, applied
        # by mc-lobby-install's gitops apply and kept fresh by the
        # mc-gitops-sync timer. This unit runs BEFORE mc-lobby-install (which
        # orders after it) so TNTRUN_TAG is published before the gitops apply
        # rewrites image tags into the manifests.
        systemd.services.mc-tntrun-install = lib.mkIf (k3s.role == "server") {
          description = "Import the TNT Run game server image and publish its tag";
          after = [ "k3s.service" ];
          path = [ pkgs.k3s ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            TimeoutStartSec = "15m";
            # Self-heal: a failed import would otherwise wedge in failed state
            # (switch-to-configuration does not re-run a failed oneshot), so a
            # fix commit would deploy yet leave the server stale. Retry every 30s.
            Restart = "on-failure";
            RestartSec = "30s";
          };
          script = ''
            set -euo pipefail

            k3s ctr -n k8s.io images import ${tntrunImage}

            # Content-addressed tag for the gitops overlay: mc-lobby-install
            # orders after this unit, so TNTRUN_TAG exists before its gitops
            # apply rewrites it into the aethralis-mc manifests.
            mkdir -p /etc/mc-image-tags
            printf 'TNTRUN_TAG=%s\n' ${tntrunTag} > /etc/mc-image-tags/tntrun.env
          '';
        };
      };
    };
}
