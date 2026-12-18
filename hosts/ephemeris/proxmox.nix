{
  vmid = 121;
  address = "172.16.25.69";
  isoLabel = "THORNIX_EPHEMERIS";
  diskSerial = "THORNIX_EPH_121";
  adminSshKeys = import ../identity/admin-ssh-keys.nix;

  resources = {
    cores = 2;
    memoryMiB = 4096;
    # The .NET service and its working set are modest; the disk is sized for a
    # NixOS closure plus one rollback generation and headroom for future vault
    # content and SQLite growth.
    minimumMemoryMiB = 2048;
    diskGiB = 40;
  };

  readiness = {
    displayName = "Ephemeris";
    label = "Ephemeris project memory and planning engine";
    timeoutSeconds = 1200;
    units = [
      "ephemeris.service"
      "nginx.service"
    ];
    httpChecks = [
      {
        url = "https://ephemeris.guildedthorn.arpa/health";
        caCertificate = ../../certs/ThornCloud_CA.crt;
        resolve = "ephemeris.guildedthorn.arpa:443:172.16.25.69";
      }
    ];
    readyLines = [
      "Ephemeris: https://ephemeris.guildedthorn.arpa/"
      "Add a firewall host override for ephemeris.guildedthorn.arpa -> 172.16.25.69."
      "Create the first privileged account through the web UI after first boot."
      "The MCP integration descriptor is generated at /var/lib/ephemeris/integration.json."
    ];
  };
}
