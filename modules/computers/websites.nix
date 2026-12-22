{
  config,
  inputs,
  ...
}:
{
  flake.nixosConfigurations.websites = inputs.nixpkgs.lib.nixosSystem {
    modules = [
      { nixpkgs.hostPlatform = (import ../../hosts/inventory.nix).websites.system; }

      config.nixos.modules.profile-qemu-server

      config.nixos.modules.services-canary
      config.nixos.modules.services-clamav
      config.nixos.modules.services-crowdsec
      config.nixos.modules.services-suricata
      config.nixos.modules.services-thorncloud-acme

      inputs.guildedthorn-com.nixosModules.default

      ../../hosts/websites/disko.nix
      ../../hosts/websites/networking.nix
      ../../hosts/websites/secrets.nix

      (
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          icecastConfig = config.sops.templates."icecast.xml".path;
        in
        {
          # Workstation key — without at least one authorized key this
          # headless host has no login path at all (no console passwords,
          # password auth off).
          users.users.root.openssh.authorizedKeys.keys = [
            "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIO+iFLtqnhkscz2qLK45nJVmGZIbQvIeIuW8tenAjX2p thorn@workstation"
          ];

          services.guildedthorn = {
            enable = true;
            port = 8080;
            environmentFile = config.sops.secrets.guildedthorn_env.path;
          };

          # The managed .NET heap can otherwise grow for days until this
          # small public VM starts swapping, even though the normal working
          # set after a restart is well below 256 MiB. Ask the kernel to
          # reclaim at 3 GiB and bound a genuine leak at 3.5 GiB; the
          # upstream unit already restarts on failure, so an exhausted cgroup
          # recovers without taking the rest of the host with it.
          systemd.services.guildedthorn.serviceConfig = {
            MemoryHigh = "3G";
            MemoryMax = "3500M";
            MemorySwapMax = "512M";
          };

          # Public traffic arrives through the Cloudflare tunnel, so on
          # eth0 it's just TLS to Cloudflare — the readable HTTP is on
          # loopback between cloudflared and the app. Watch both.
          thorn.suricata.interfaces = [
            "lo"
            "eth0"
          ];

          # A web host is attacked over IP; the switch's L2 chatter (STP
          # BPDUs every 2s reaching the VM bridge) is not this sensor's
          # problem and was 99% of its alert volume.
          thorn.suricata.bpfFilter = "ip or ip6 or arp";

          services.owncast = {
            enable = true;
            openFirewall = true;
            # Bind to all interfaces so RTMP is accessible from LAN,
            # and nginx/CF tunnel can still reach the web GUI locally.
            listen = "0.0.0.0";
            port = 8090;
            rtmp-port = 1935;
          };

          # Icecast is a separate stream server from GuildedThorn.com's
          # in-process SOURCE listener, which still owns loopback port 8000.
          # Keep Icecast on 8001 and let nginx publish it over HTTPS.
          users.users.icecast = {
            isSystemUser = true;
            group = "icecast";
            description = "Icecast streaming server";
          };
          users.groups.icecast = { };

          systemd.tmpfiles.rules = [
            "d /var/lib/icecast 0750 icecast icecast -"
          ];

          services.icecast = {
            enable = true;
            hostname = "icecast.guildedthorn.arpa";
            listen.address = "127.0.0.1";
            listen.port = 8001;
            admin.user = "admin";
            # The NixOS module still requires a password option; the unit is
            # pointed at the rendered sops template below, so this value is
            # never used for a real connection.
            admin.password = config.sops.placeholder.icecast_admin_password;
            extraConfig = ''
              <mount>
                <mount-name>/stream.mp3</mount-name>
                <password>${config.sops.placeholder.icecast_source_password}</password>
                <public>0</public>
              </mount>
            '';
          };

          # The module now defaults to a dynamic user, which cannot own the
          # sops-rendered config. Pin it back to a real system user so the
          # secret file stays readable only by Icecast. The module still
          # writes its own XML from the options above; replace ExecStart so
          # Icecast reads the rendered file, the only copy with credentials.
          systemd.services.icecast.serviceConfig = {
            DynamicUser = lib.mkForce false;
            User = "icecast";
            Group = "icecast";
            ExecStart = lib.mkForce "${pkgs.icecast}/bin/icecast -c ${icecastConfig}";
          };

          thorn.acme = {
            enable = true;
            domain = "owncast.guildedthorn.arpa";
            # One internal certificate covers both streaming frontends.
            extraDomainNames = [ "icecast.guildedthorn.arpa" ];
            group = config.services.nginx.group;
            reloadServices = [ "nginx.service" ];
          };

          services.nginx = {
            enable = true;
            recommendedGzipSettings = true;
            recommendedProxySettings = true;
            recommendedTlsSettings = true;
            virtualHosts."owncast.guildedthorn.arpa" = {
              serverName = "owncast.guildedthorn.arpa";
              forceSSL = true;
              useACMEHost = "owncast.guildedthorn.arpa";
              extraConfig = ''
                add_header Strict-Transport-Security "max-age=31536000" always;
                add_header X-Content-Type-Options "nosniff" always;
                add_header X-Frame-Options "SAMEORIGIN" always;
                add_header Referrer-Policy "same-origin" always;
                client_max_body_size 20m;
              '';
              locations."/" = {
                proxyPass = "http://127.0.0.1:8090";
                proxyWebsockets = true;
                extraConfig = ''
                  proxy_buffering off;
                  proxy_request_buffering off;
                  proxy_read_timeout 300s;
                '';
              };
            };
            virtualHosts."icecast.guildedthorn.arpa" = {
              serverName = "icecast.guildedthorn.arpa";
              forceSSL = true;
              useACMEHost = "owncast.guildedthorn.arpa";
              extraConfig = ''
                add_header Strict-Transport-Security "max-age=31536000" always;
                add_header X-Content-Type-Options "nosniff" always;
                add_header X-Frame-Options "SAMEORIGIN" always;
                add_header Referrer-Policy "same-origin" always;
                # SOURCE/PUT bodies are a continuous stream, not a bounded upload.
                client_max_body_size 0;
              '';
              locations."/" = {
                proxyPass = "http://127.0.0.1:8001";
                extraConfig = ''
                  proxy_buffering off;
                  proxy_request_buffering off;
                  proxy_read_timeout 300s;
                '';
              };
            };
          };

          systemd.services.nginx = {
            wants = [
              "owncast.service"
              "icecast.service"
            ];
            after = [
              "owncast.service"
              "icecast.service"
            ];
          };

          thorn.backup = {
            enable = true;
            schedule = "*-*-* 04:50:00";
            paths = [ "/var/lib/owncast" ];
            quiesceServices = [ "owncast.service" ];
            restorePaths = [ "/var/lib/owncast/data/owncast.db" ];
            restoreValidationCommand = ''
              ${pkgs.sqlite}/bin/sqlite3 \
                "$RESTORE_ROOT/var/lib/owncast/data/owncast.db" \
                'PRAGMA integrity_check;' \
                | ${pkgs.gnugrep}/bin/grep --fixed-strings --line-regexp ok >/dev/null
            '';
          };

          services.rabbitmq.enable = true;
          # epmd listens on IPv6 by default, which is disabled on this host.
          # It must cover 127.0.0.2 too: RabbitMQ's node is rabbit@websites,
          # and NixOS maps the bare hostname to 127.0.0.2, so epmd pinned to
          # 127.0.0.1 alone leaves rabbit unable to register (epmd_error
          # address crash loop). 4369 stays LAN-invisible — it's not in
          # firewall.allowedTCPPorts.
          services.epmd.listenStream = "0.0.0.0:4369";

          systemd.services.cloudflared = {
            description = "Cloudflare Tunnel";
            wantedBy = [ "multi-user.target" ];
            wants = [ "network-online.target" ];
            after = [ "network-online.target" ];
            serviceConfig = {
              ExecStart = "${pkgs.cloudflared}/bin/cloudflared tunnel --no-autoupdate --loglevel info run";
              EnvironmentFile = config.sops.templates."cloudflared.env".path;
              Restart = "on-failure";
              RestartSec = 5;
              DynamicUser = true;
            };
          };

        }
      )
    ];
  };
}
