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
        ];

        # The service uses a deterministic DynamicUser; all state lives under
        # /var/lib/ephemeris with mode 0700. The application generates its JWT
        # signing key and integration token on first boot.
        systemd.services.ephemeris = {
          description = "Ephemeris project memory and planning engine";
          after = [ "network-online.target" ];
          wants = [ "network-online.target" ];
          wantedBy = [ "multi-user.target" ];
          serviceConfig = {
            Type = "exec";
            ExecStart = "${lib.getExe pkgs.ephemeris}";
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
          // lib.optionalAttrs (cfg.vault.root != null) {
            Sources__Vault__Root = cfg.vault.root;
            Sources__Vault__ProjectsFolder = cfg.vault.projectsFolder;
            Sources__Vault__ImprovementsFolder = cfg.vault.improvementsFolder;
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
