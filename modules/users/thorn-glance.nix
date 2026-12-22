{
  nixos.modules.thorn-glance =
    { pkgs, lib, ... }:
    let
      lab = import ../../lib/glance-lab.nix { inherit pkgs lib; };
    in
    {
      services.glance = {
        enable = true;

        settings = {
          server = {
            host = "0.0.0.0";
            port = 8080;
            assets-path = toString lab.assets;
          };

          # Force over Stylix's glance target, which also sets theme colors.
          theme = lib.mkForce lab.theme;
          inherit (lab) branding pages;
        };
      };

      environment.systemPackages = [ pkgs.glance ];
    };
}
