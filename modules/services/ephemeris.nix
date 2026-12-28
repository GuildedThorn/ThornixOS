{ inputs, ... }:
{
  nixos.modules.services-ephemeris =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.thorn.ephemeris;
      hostname = cfg.hostname;
      tlsCertificate = "${inputs.self}/certs/${hostname}.crt";
      # A synced Git checkout lives inside the service's state directory so
      # both the sync oneshot and the sandboxed app can access it.
      vaultRoot =
        if cfg.vault.root != null then
          cfg.vault.root
        else if cfg.vault.gitUrl != null then
          "${cfg.dataDirectory}/vault"
        else
          null;
      vaultSyncScript = pkgs.writeShellScript "ephemeris-vault-sync" ''
        set -euo pipefail
        VAULT=${lib.escapeShellArg vaultRoot}
        GIT=${lib.getExe pkgs.git}
        BRANCH=${lib.escapeShellArg cfg.vault.branch}
        if [ -d "$VAULT/.git" ]; then
          "$GIT" -C "$VAULT" fetch --depth 1 --prune origin "$BRANCH"
          "$GIT" -C "$VAULT" reset --hard FETCH_HEAD
          "$GIT" -C "$VAULT" clean -fdx
        else
          "$GIT" clone --depth 1 --branch "$BRANCH" ${lib.escapeShellArg cfg.vault.gitUrl} "$VAULT"
        fi
      '';
    in
    {
      options.thorn.ephemeris = {
        enable = lib.mkEnableOption "Ephemeris project memory and planning engine";

        hostname = lib.mkOption {
          type = lib.types.str;
          default = "ephemeris.guildedthorn.arpa";
          description = "FQDN for the Ephemeris web UI";
        };

        port = lib.mkOption {
          type = lib.types.port;
          default = 5232;
          description = "Loopback port the .NET service binds";
        };

        dataDirectory = lib.mkOption {
          type = lib.types.path;
          default = "/var/lib/ephemeris";
          description = "Persistent state directory (SQLite, secrets, integration descriptor)";
        };

        vault = {
          root = lib.mkOption {
            type = lib.types.nullOr lib.types.path;
            default = null;
            description = "Path to an Obsidian vault to index";
          };

          gitUrl = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Git repository to sync into the vault on a timer";
          };

          branch = lib.mkOption {
            type = lib.types.str;
            default = "main";
            description = "Branch of vault.gitUrl to track";
          };

          syncInterval = lib.mkOption {
            type = lib.types.str;
            default = "5m";
            description = "How often to refresh the vault from vault.gitUrl";
          };

          projectsFolder = lib.mkOption {
            type = lib.types.str;
            default = "07 Projects";
            description = "Folder containing project notes within the vault";
          };

          improvementsFolder = lib.mkOption {
            type = lib.types.str;
            default = "08 Improvements";
            description = "Folder containing improvement notes within the vault";
          };
        };

        llm = {
          provider = lib.mkOption {
            type = lib.types.enum [
              "disabled"
              "ollama"
              "claude"
              "codex"
            ];
            default = "disabled";
            description = "LLM provider for intelligence operations";
          };

          endpoint = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Endpoint URL for the LLM provider (required for ollama)";
          };

          model = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Model identifier for the LLM provider";
          };
        };

        writeBack = {
          enabled = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Allow model-authored Markdown to be accepted into the vault";
          };

          allowedRoots = lib.mkOption {
            type = lib.types.listOf lib.types.path;
            default = [ ];
            description = "Roots where write-back is permitted";
          };
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = cfg.llm.provider != "ollama" || cfg.llm.endpoint != null;
            message = "thorn.ephemeris.llm.endpoint is required when provider is ollama";
          }
          {
            assertion = cfg.llm.provider == "disabled" || cfg.llm.model != null;
            message = "thorn.ephemeris.llm.model is required when provider is not disabled";
          }
          {
            assertion = cfg.vault.gitUrl == null || !cfg.writeBack.enabled;
            message = "thorn.ephemeris.writeBack.enabled cannot be combined with vault.gitUrl (sync resets the checkout)";
          }
        ];

        # All state lives under /var/lib/ephemeris with mode 0700. The
        # application generates its JWT signing key and integration token on
        # first boot.
        systemd.services.ephemeris = {
          description = "Ephemeris project memory and planning engine";
          after = [
            "network-online.target"
          ]
          ++ lib.optional (cfg.vault.gitUrl != null) "ephemeris-vault-sync.service";
          wants = [
            "network-online.target"
          ]
          ++ lib.optional (cfg.vault.gitUrl != null) "ephemeris-vault-sync.service";
          wantedBy = [ "multi-user.target" ];
          serviceConfig = {
            Type = "exec";
            ExecStart = "${lib.getExe pkgs.ephemeris} --contentRoot ${pkgs.ephemeris}/lib/ephemeris";
            User = "ephemeris";
            Group = "ephemeris";
            StateDirectory = "ephemeris";
            WorkingDirectory = cfg.dataDirectory;
            Restart = "on-failure";
            RestartSec = 5;
            ProtectSystem = "strict";
            ProtectHome = true;
            PrivateTmp = true;
            NoNewPrivileges = true;
            CapabilityBoundingSet = "";
            SystemCallFilter = [
              "@system-service"
              "~@privileged"
            ];
            ReadWritePaths = [ cfg.dataDirectory ];
          };
          environment = {
            # Kestrel otherwise defaults to http://localhost:5000 while nginx
            # proxies to cfg.port.
            ASPNETCORE_URLS = "http://127.0.0.1:${toString cfg.port}";
            Ephemeris__DataDirectory = cfg.dataDirectory;
            LocalApi__BaseUrl = "https://${hostname}";
            Cors__Origins__0 = "https://${hostname}";
            Fido2__ServerDomain = hostname;
            Fido2__Origins__0 = "https://${hostname}";
          }
          // lib.optionalAttrs (cfg.llm.provider != "disabled") {
            Llm__Provider = cfg.llm.provider;
            Llm__Model = cfg.llm.model;
          }
          // lib.optionalAttrs (cfg.llm.endpoint != null) {
            Llm__Endpoint = cfg.llm.endpoint;
          }
          // lib.optionalAttrs cfg.writeBack.enabled {
            WriteBack__Enabled = "true";
            WriteBack__AllowedRoots__0 = builtins.head cfg.writeBack.allowedRoots;
          }
          // lib.optionalAttrs (vaultRoot != null) {
            Sources__Vault__Root = vaultRoot;
            Sources__Vault__ProjectsFolder = cfg.vault.projectsFolder;
            Sources__Vault__ImprovementsFolder = cfg.vault.improvementsFolder;
            Sources__Vault__Watch = "true";
          };
        };

        users.users.ephemeris = {
          isSystemUser = true;
          group = "ephemeris";
          home = cfg.dataDirectory;
          description = "Ephemeris service user";
        };

        users.groups.ephemeris = { };

        systemd.tmpfiles.rules = [
          "d ${cfg.dataDirectory} 0700 ephemeris ephemeris - -"
        ];

        # Sync the production vault from GitHub. Ephemeris watches the checkout
        # for *.md changes and reindexes automatically after each refresh.
        systemd.services.ephemeris-vault-sync = lib.mkIf (cfg.vault.gitUrl != null) {
          description = "Sync Ephemeris knowledge vault from ${cfg.vault.gitUrl}";
          after = [ "network-online.target" ];
          wants = [ "network-online.target" ];
          wantedBy = [ "multi-user.target" ];
          serviceConfig = {
            Type = "oneshot";
            User = "ephemeris";
            Group = "ephemeris";
            StateDirectory = "ephemeris";
            WorkingDirectory = cfg.dataDirectory;
            ExecStart = vaultSyncScript;
            TimeoutStartSec = "2m";
            Restart = "on-failure";
            RestartSec = 30;
            ProtectSystem = "strict";
            ProtectHome = true;
            PrivateTmp = true;
            NoNewPrivileges = true;
            CapabilityBoundingSet = "";
            SystemCallFilter = [
              "@system-service"
              "~@privileged"
            ];
            ReadWritePaths = [ cfg.dataDirectory ];
          };
        };

        systemd.timers.ephemeris-vault-sync = lib.mkIf (cfg.vault.gitUrl != null) {
          description = "Refresh Ephemeris knowledge vault from Git";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnUnitInactiveSec = cfg.vault.syncInterval;
            AccuracySec = "1m";
            Unit = "ephemeris-vault-sync.service";
          };
        };

        # The service binds only to loopback; nginx terminates TLS.
        systemd.services.nginx = {
          after = [ "ephemeris.service" ];
          wants = [ "ephemeris.service" ];
        };

        thorn.acme = {
          enable = true;
          domain = hostname;
          group = config.services.nginx.group;
          reloadServices = [ "nginx.service" ];
        };

        services.nginx = {
          enable = true;
          recommendedGzipSettings = true;
          recommendedTlsSettings = true;
          virtualHosts.${hostname} = {
            serverName = hostname;
            forceSSL = true;
            useACMEHost = hostname;
            extraConfig = ''
              add_header X-Content-Type-Options "nosniff" always;
              add_header Referrer-Policy "same-origin" always;
              add_header Permissions-Policy "camera=(), microphone=(), geolocation=()" always;
            '';
            locations."/" = {
              proxyPass = "http://127.0.0.1:${toString cfg.port}";
              proxyWebsockets = true;
            };
          };
        };

        # The .NET package comes from the Ephemeris flake input.
        nixpkgs.overlays = [
          (final: prev: {
            ephemeris = inputs.ephemeris.packages.${final.system}.default;
          })
        ];
      };
    };
}
