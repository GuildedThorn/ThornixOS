# Boot contract for the shared headless platform.
#
# Hydra proves that every host closure *builds*; this proves that the base it
# is built on actually comes up, reaches multi-user, reboots, and still has a
# clean unit state. It intentionally uses the same profile-qemu-server module
# every production VM imports, plus the detection canary, so a broken kernel,
# audit rule, or systemd unit fails here before comin can activate it fleet-wide.
#
# It is not an application test: stateful services (databases, containers,
# secrets) are host-specific and belong in their own tests.
{
  pkgs,
  lib,
  modules,
}:
(pkgs.testers.nixosTest or pkgs.nixosTest) {
  name = "thornixos-boot-smoke";

  nodes.machine = {
    imports = [
      modules.profile-qemu-server
      modules.services-canary
    ];

    # thorn-system asserts that every hostname exists in the inventory. Use a
    # real, non-deployed entry so comin stays disabled and no production
    # branch is polled from the test VM.
    networking.hostName = "proxmox-guest";

    # The VM has no age key for the fleet's encrypted host secrets.
    thorn.telemetry.enable = false;

    # nixosTest injects its own pkgs instance; base.nix's allowUnfree would
    # otherwise trip the "externally created instance" assertion. The VM uses
    # virtio devices, so host firmware blobs (including unfree Broadcom
    # firmware) are not part of this boot contract.
    nixpkgs.config = lib.mkForce { };
    hardware.enableAllFirmware = lib.mkForce false;
    hardware.enableRedistributableFirmware = lib.mkForce false;

    # The test disk is a plain ext4 filesystem, not a partitioned Proxmox
    # disk. growpart cannot grow it and would show up as a failed unit.
    boot.growPartition = lib.mkForce false;

    # eBPF auditors need a tracing-capable kernel and are not part of the
    # boot contract; leaving them enabled would turn test-host limitations
    # into false regressions.
    systemd.services.ipc-auditor.enable = false;
    systemd.services.rpc-auditor.enable = false;
    systemd.services.session-auditor.enable = false;
  };

  testScript = ''
    # The default start_all() adds -no-reboot, so the reboot check below would
    # power the VM off instead of restarting it. Start the single node with
    # reboot support explicitly.
    machine.start(allow_reboot=True)

    machine.wait_for_unit("multi-user.target")
    machine.wait_for_unit("sshd.service")
    machine.wait_for_unit("auditd.service")
    machine.wait_for_unit("siem-canary.timer")

    # Run the canary once and prove its execve record reaches the journal.
    # This is the first hop of the audit -> journal -> Alloy -> Loki path
    # every headless host depends on.
    machine.succeed("systemctl start siem-canary.service")
    machine.wait_until_succeeds(
      "journalctl -b --no-pager -o cat | grep -q 'EXECVE.*siem-canary-probe'",
      timeout=120,
    )

    # A change that survives boot but not a reboot is still a fleet outage.
    machine.reboot()
    machine.wait_for_unit("multi-user.target")

    machine.succeed("test -d /run/current-system")
    machine.succeed("ip route show default | grep -q default")
    machine.fail("systemctl --failed --no-legend --plain | grep -q .")
  '';
}
