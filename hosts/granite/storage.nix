{
  lib,
  pkgs,
  inputs,
  ...
}:
let
  kernel72 = import ../../lib/kernel72.nix {
    inherit inputs;
    system = pkgs.stdenv.hostPlatform.system;
  };
in
{
  # SSH is the recovery path during and immediately after cutover. The shared
  # headless profile keeps SSH closed by default, so explicitly admit it here.
  services.openssh.openFirewall = lib.mkForce true;

  # `platter` is the existing eight-disk, four-mirror data pool. Import it by
  # name at boot, but never let boot-time recovery force an import.
  boot.supportedFilesystems = [ "zfs" ];
  # zfs 2.4.4 does not support linux 7.3 yet, so stay on 7.2 until it does.
  # 7.2 is EOL upstream and removed from current nixpkgs, so take the kernel
  # from the dedicated nixpkgs-kernel72 input (see lib/kernel72.nix).
  boot.kernelPackages = lib.mkForce kernel72.linuxPackages_7_2;
  boot.zfs.extraPools = [ "platter" ];
  boot.zfs.forceImportRoot = false;

  # Only the boot-pool is recreated by disko. These explicit boot settings
  # make the storage boundary visible during review.
  boot.loader.grub = {
    enable = true;
    efiSupport = true;
    device = "nodev";
    efiInstallAsRemovable = true;
  };

  services.zfs.autoScrub = {
    enable = true;
    pools = [ "platter" ];
  };
}
