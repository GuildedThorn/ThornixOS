{ config, inputs, ... }:
let
  adminSshKeys = import ../../hosts/ephemeris/admin-ssh-keys.nix;
in
{
  flake.nixosConfigurations.ephemeris = inputs.nixpkgs.lib.nixosSystem {
    modules = [
      { nixpkgs.hostPlatform = (import ../../hosts/inventory.nix).ephemeris.system; }

      config.nixos.modules.profile-qemu-server

      config.nixos.modules.services-canary
      config.nixos.modules.services-thorncloud-acme
      config.nixos.modules.services-ephemeris
      ../../hosts/ephemeris/disko.nix
      ../../hosts/ephemeris/networking.nix
      ../../hosts/ephemeris/secrets.nix

      {
        thorn.ephemeris = {
          enable = true;
          vault.gitUrl = "https://github.com/GuildedThorn/knowledge-base.git";
        };
        users.users.root.openssh.authorizedKeys.keys = adminSshKeys;
      }
    ];
  };
}
