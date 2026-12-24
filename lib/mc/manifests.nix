# Bootstrap manifests for the lobby pool: namespace + RBAC only. The full
# workload (Fleet, FleetAutoscaler, Services, Deployments) and all runtime
# config now live in the aethralis-mc Gitops repo (applied by lib/mc/
# gitops.nix); these two stay so the install oneshot can create the
# mc-secrets Secret and wire the SDK/allocation ServiceAccounts before the
# repo apply runs. The repo apply is idempotent over both.
{
  pkgs,
  cfg,
}:
{
  namespace = pkgs.writeText "mc-namespace.yaml" ''
    apiVersion: v1
    kind: Namespace
    metadata:
      name: ${cfg.namespace}
      labels:
        app: thornix-mc
  '';

  # Per-namespace Agones RBAC. The Agones chart only wires the agones-sdk
  # service account into the `default` namespace; every namespace running
  # GameServers needs its own SA + RoleBinding against the shared ClusterRole
  # (events + gameservers patch), which the injected SDK sidecar uses to report
  # state, readiness, and list values. The velocity SA lets the proxy plugin
  # POST/DELETE GameServerAllocations (the controller resolves them itself).
  rbac = pkgs.writeText "mc-rbac.yaml" ''
    apiVersion: v1
    kind: ServiceAccount
    metadata:
      name: agones-sdk
      namespace: ${cfg.namespace}
    ---
    apiVersion: rbac.authorization.k8s.io/v1
    kind: RoleBinding
    metadata:
      name: agones-sdk-access
      namespace: ${cfg.namespace}
    roleRef:
      apiGroup: rbac.authorization.k8s.io
      kind: ClusterRole
      name: agones-sdk
    subjects:
      - kind: ServiceAccount
        name: agones-sdk
        namespace: ${cfg.namespace}
    ---
    apiVersion: v1
    kind: ServiceAccount
    metadata:
      name: mc-velocity
      namespace: ${cfg.namespace}
    ---
    apiVersion: rbac.authorization.k8s.io/v1
    kind: Role
    metadata:
      name: mc-velocity-allocations
      namespace: ${cfg.namespace}
    rules:
      - apiGroups: ["allocation.agones.dev"]
        resources: ["gameserverallocations"]
        verbs: ["create", "delete"]
    ---
    apiVersion: rbac.authorization.k8s.io/v1
    kind: RoleBinding
    metadata:
      name: mc-velocity-allocations
      namespace: ${cfg.namespace}
    roleRef:
      apiGroup: rbac.authorization.k8s.io
      kind: Role
      name: mc-velocity-allocations
    subjects:
      - kind: ServiceAccount
        name: mc-velocity
        namespace: ${cfg.namespace}
  '';
}
