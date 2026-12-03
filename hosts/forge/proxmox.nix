{
  vmid = 113;
  address = "172.16.25.61";
  isoLabel = "THORNIX_FORGE";
  diskSerial = "THORNIX_FORGE_113";
  adminSshKeys = import ./admin-ssh-keys.nix;

  # Hydra's boot-smoke test boots QEMU inside this guest. Pass the host CPU
  # model through so the guest can load kvm-intel and expose nested VMX;
  # the default named model x86-64-v2-AES intentionally omits vmx.
  # VM 113 predates this option, so after deploying run on mac:
  #   qm shutdown 113 && qm set 113 --cpu host && qm start 113
  cpuType = "host";

  resources = {
    cores = 8;
    memoryMiB = 16384;
    # Two retained fleet evaluations plus one in-progress build need more
    # than the original 200 GiB disk even with bounded Hydra GC roots.
    diskGiB = 250;
  };

  readiness = {
    displayName = "Forge";
    label = "Forge Hydra continuous-integration service";
    timeoutSeconds = 1800;
    units = [
      "hydra-evaluator.service"
      "hydra-queue-runner.service"
      "hydra-server.service"
      "nginx.service"
      "postgresql.service"
    ];
    httpChecks = [
      {
        url = "https://forge.guildedthorn.arpa/";
        caCertificate = ../../certs/ThornCloud_CA.crt;
        resolve = "forge.guildedthorn.arpa:443:172.16.25.61";
      }
    ];
    readyLines = [
      "Forge: https://forge.guildedthorn.arpa/"
      "Create the first Hydra administrator with:"
      "  ssh -t root@172.16.25.61 'sudo -u hydra hydra-create-user thorn --full-name Thorn --email-address admin@guildedthorn.com --password-prompt --role admin'"
      "Then create the ThornixOS project and main flake jobset as documented in README.md."
    ];
  };
}
