{
  config,
  inputs,
  lib,
  ...
}:
let
  adminSshKeys = import ../../hosts/resolver/admin-ssh-keys.nix;
  backupReady = builtins.pathExists "${inputs.self}/hosts/resolver/backup-secrets.yaml";
  technitiumState = "/var/lib/private/technitium-dns-server";
in
{
  flake.nixosConfigurations.resolver = inputs.nixpkgs.lib.nixosSystem {
    modules = [
      { nixpkgs.hostPlatform = (import ../../hosts/inventory.nix).resolver.system; }

      config.nixos.modules.profile-qemu-server
      config.nixos.modules.services-thorncloud-acme

      ../../hosts/resolver/disko.nix
      ../../hosts/resolver/networking.nix
      ../../hosts/shared/technitium-config.nix

      {
        services.technitium-dns-server = {
          enable = true;
          openFirewall = false;
        };

        thorn.acme = {
          enable = true;
          domain = "resolver.guildedthorn.arpa";
        };

        services.nginx = {
          enable = true;
          recommendedProxySettings = true;
          recommendedTlsSettings = true;
          virtualHosts."resolver.guildedthorn.arpa" = {
            serverName = "resolver.guildedthorn.arpa";
            forceSSL = true;
            useACMEHost = "resolver.guildedthorn.arpa";
            locations."/" = {
              proxyPass = "http://127.0.0.1:5380";
              proxyWebsockets = true;
              extraConfig = ''
                allow 172.16.25.3;
                allow 172.16.25.51;
                allow 192.168.1.6;
                allow 10.10.10.4;
                deny all;
              '';
            };
            locations."= /dns-query" = {
              proxyPass = "http://127.0.0.1:8053/dns-query";
              extraConfig = ''
                proxy_set_header X-Real-IP $remote_addr;
                allow 172.16.25.0/24;
                allow 192.168.1.0/24;
                allow 10.10.10.0/24;
                deny all;
              '';
            };
          };
        };

        users.users.root.openssh.authorizedKeys.keys = adminSshKeys;
      }

      {
        thorn.backup = lib.mkIf backupReady {
          enable = true;
          schedule = "*-*-* 03:55:00";
          paths = [
            technitiumState
            "/root/technitium-admin-password"
          ];
          exclude = [
            "${technitiumState}/cache.bin"
            "${technitiumState}/stats"
          ];
          quiesceServices = [ "technitium-dns-server.service" ];
          restorePaths = [
            "${technitiumState}/zones/guildedthorn.arpa.zone"
            "/root/technitium-admin-password"
          ];
        };
      }
    ];
  };
}
