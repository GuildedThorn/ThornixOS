# Minecraft dev server on minebox: tracks the floating 0.1.0-SNAPSHOT plugins
# CI publishes to reposilite on green (jobset green == snapshot published).
#
# The reposilite password below is the `s` user's read password (same value as
# the workstation netrc). The repo is LAN-only and the config repo is private,
# so this is acceptable for v1; move it into hosts/shared/minecraft-secrets.yaml
# once an age identity can edit sops unattended (see modules/services/mc-dev.nix).
{ ... }:
{
  thorn.mc-dev = {
    enable = true;
    environment = "dev";
    # 1G heap: minebox runs ~9.3G of prod load with only ~2.3G available;
    # 1G (+1G overhead limit) keeps the dev pod comfortably schedulable.
    heapGb = 1;
    reposilitePassword = "sOBcWCXP+EW4qW90zsrzVLc7P/gArWZeqXYDinuigOV0+2eabbh0yA4JswmUp4N0";
  };
}
