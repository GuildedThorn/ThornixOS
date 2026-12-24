{
  nixos.modules.mc-hcf =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.thorn.mc-hcf;
      k3s = config.thorn.mc-cluster.k3s;
      clusterEnabled = config.thorn.mc-cluster.enable or false;

      # Same pool-cfg pattern as mc-dev: reuse the lobby-pool config and
      # entrypoint builders so the HCF image carries the same Paper setup as
      # prod lobbies, with `bukkit.yml` added to bind the default world to the
      # Aethralis-HCF chunk generator. `environment`/`identity`/values differ.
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

      # Prod plugin pin: the HCF jar CI published to reposilite, baked into the
      # image at /data/plugins. Empty pin (dev) bakes nothing.
      reposilite = import ../../lib/mc/reposilite.nix {
        inherit pkgs;
        reposiliteUrl = cfg.reposiliteUrl;
        reposiliteUser = cfg.reposiliteUser;
        reposilitePassword = cfg.reposilitePassword;
        snapshotVersion = cfg.snapshotVersion;
      };

      hcfPin = cfg.pluginPins."aethralis-hcf" or null;
      hcfJar =
        if hcfPin == null then null else reposilite.mkPlugin "aethralis-hcf" hcfPin.value hcfPin.sha256;
      pinHash = if hcfPin == null then "" else hcfPin.value + hcfPin.sha256;

      # URL-pinned jars (e.g. the Via stack) baked next to the reposilite pin.
      extraPlugins = import ../../lib/mc/extraPlugins.nix {
        inherit pkgs;
        extraPluginPins = cfg.extraPluginPins or { };
      };

      hcfTag = "${cfg.environment}-${
        shortHash (
          configs.playerProperties
          + configs.paperGlobal
          + configs.whitelistJson
          + configs.opsJson
          + configs.bukkitYml
          + toString entrypoints.hcfEntrypoint
          + toString pkgs.coreutils
          + pkgs.jdk25.version
          + pkgs.papermc.version
          + pinHash
          + extraPlugins.hash
        )
      }";

      namespaceManifest = pkgs.writeText "mc-hcf-namespace.yaml" ''
        apiVersion: v1
        kind: Namespace
        metadata:
          name: ${cfg.namespace}
          labels:
            app: thornix-mc
      '';

      hcfImage = pkgs.dockerTools.buildLayeredImage {
        name = "localhost/guildedthorn/${cfg.identity}";
        tag = hcfTag;
        contents = [
          pkgs.coreutils
          pkgs.jdk25
          pkgs.gnused
          (pkgs.runCommand "mc-hcf-server-jar" { } ''
            mkdir -p $out
            cp ${pkgs.papermc}/share/papermc/papermc.jar $out/hcf.jar
          '')
          entrypoints.hcfEntrypoint
        ]
        ++ (
          if hcfJar == null then
            [ ]
          else
            [
              (pkgs.runCommand "mc-hcf-plugin" { } ''
                mkdir -p $out/data/plugins
                cp ${hcfJar} $out/data/plugins/aethralis-hcf.jar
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
          printf '%s' '${configs.bukkitYml}' > ./opt/bukkit.yml
        '';
        config = {
          WorkingDir = "/data";
          Entrypoint = [ "/entrypoint.sh" ];
        };
      };

      # Static game server: one replica behind a ClusterIP Service. The lobby
      # selector and HCF's /lobby command reach it by name (Velocity registers
      # `hcf` from the static upstream in velocity.toml). Recreate strategy:
      # one replica, and the world regenerates from the plugin's generator on
      # start, so a surge pod buys nothing.
      hcfManifest = pkgs.writeText "mc-hcf.yaml" ''
        apiVersion: apps/v1
        kind: Deployment
        metadata:
          name: ${cfg.identity}
          namespace: ${cfg.namespace}
          labels:
            app: ${cfg.identity}
        spec:
          replicas: 1
          selector:
            matchLabels:
              app: ${cfg.identity}
          strategy:
            type: Recreate
          template:
            metadata:
              labels:
                app: ${cfg.identity}
            spec:
              containers:
                - name: hcf
                  image: localhost/guildedthorn/${cfg.identity}:${hcfTag}
                  imagePullPolicy: IfNotPresent
                  envFrom:
                    - secretRef:
                        name: mc-secrets
                  ports:
                    - name: game
                      containerPort: ${toString cfg.gamePort}
                    - name: rcon
                      containerPort: ${toString cfg.rconPort}
                  readinessProbe:
                    tcpSocket:
                      port: ${toString cfg.gamePort}
                    initialDelaySeconds: 15
                    periodSeconds: 10
      '';

      hcfService = pkgs.writeText "mc-hcf-service.yaml" ''
        apiVersion: v1
        kind: Service
        metadata:
          name: mc-hcf
          namespace: ${cfg.namespace}
        spec:
          selector:
            app: ${cfg.identity}
          ports:
            - name: game
              port: ${toString cfg.gamePort}
              targetPort: ${toString cfg.gamePort}
            - name: rcon
              port: ${toString cfg.rconPort}
              targetPort: ${toString cfg.rconPort}
      '';

      forwardingSecret = config.sops.secrets."minecraft/forwarding-secret".path;
      rconSecret = config.sops.secrets."minecraft/rcon-password".path;
    in
    {
      options.thorn.mc-hcf = {
        enable = lib.mkEnableOption "Minecraft HCF game server (static backend)";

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
          default = "mc-hcf";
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
          default = 40;
          description = "Max players rendered into server.properties (capacity headroom).";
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
            reposilite snapshot. Recognised key: aethralis-hcf.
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
            message = "mc-hcf requires mc-cluster (k3s + Agones). Enable thorn.mc-cluster first.";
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

        systemd.services.mc-hcf-install = lib.mkIf (k3s.role == "server") {
          description = "Apply the HCF game server to the k3s cluster";
          after = [
            "k3s.service"
            "mc-lobby-install.service"
          ];
          path = [
            pkgs.kubectl
            pkgs.k3s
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

            k3s ctr -n k8s.io images import ${hcfImage}

            # Idempotent: mc-lobby normally created these already.
            kubectl apply -f ${namespaceManifest}
            kubectl create secret generic mc-secrets \
              -n ${cfg.namespace} \
              --from-file=FORWARDING_SECRET=${forwardingSecret} \
              --from-file=RCON_PASSWORD=${rconSecret} \
              --dry-run=client -o yaml | kubectl apply -f -

            kubectl apply -f ${hcfManifest}
            kubectl apply -f ${hcfService}

            kubectl rollout status --timeout=600s deployment/${cfg.identity} -n ${cfg.namespace}
          '';
        };
      };
    };
}
