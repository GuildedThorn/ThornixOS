{ config, ... }:
{
  sops.defaultSopsFile = ./secrets.yaml;
  sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  thorn.telemetry.enable = true;

  # The Ephemeris service uses a deterministic DynamicUser; the application
  # generates its JWT signing key and integration token on first boot and
  # stores them under /var/lib/ephemeris. No SOPS secrets are required for
  # the application itself.
}
