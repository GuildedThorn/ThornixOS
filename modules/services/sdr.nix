{
  nixos.modules.services-sdr =
    {
      pkgs,
      ...
    }:

    let
      # Not packaged in the locked nixpkgs; see docs/upstream-workarounds.md.
      op25 = pkgs.callPackage ../../packages/op25.nix { };
    in

    {

      environment.systemPackages = [
        pkgs.hackrf
        op25
      ];

      hardware.rtl-sdr.enable = true;

      hardware.hackrf.enable = true;

    };
}
