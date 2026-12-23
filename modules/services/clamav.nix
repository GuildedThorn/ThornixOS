{
  nixos.modules.services-clamav =
    {
      lib,
      pkgs,
      ...
    }:
    {

      environment.systemPackages = [
        pkgs.clamav
      ];

      services.clamav.daemon.enable = true;
      services.clamav.updater.enable = true;

      # Start clamd only on demand via clamav-daemon.socket (e.g. `clamdscan`),
      # instead of keeping the ~1 GiB signature database resident at boot.
      systemd.services.clamav-daemon.wantedBy = lib.mkForce [ ];

    };
}
