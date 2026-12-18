{ inputs, ... }:
{
  nixos.modules.services-audit-stack = {
    # Observe-only host audit stack pinned as a flake input.
    imports = [
      "${inputs.audit-stack}/rpc-auditor.nix"
      "${inputs.audit-stack}/ipc-auditor.nix"
      "${inputs.audit-stack}/session-auditor.nix"
    ];
  };
}
