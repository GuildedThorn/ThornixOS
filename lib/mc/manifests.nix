# Kubernetes manifests for the lobby fleet, its autoscaler, RBAC, and the
# Velocity proxy. Rendered from the option values plus the content-addressed
# image tags produced by lib/mc/images.nix.
{
  pkgs,
  cfg,
  lobbyTag,
  proxyTag,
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

  # Agones Fleet: the warm pool of Ready lobbies. The Agones controller injects
  # the SDK sidecar and hands the pod the agones-sdk service account; the lobby
  # plugin talks to the sidecar over localhost HTTP (no RCON, no kube API from
  # the game container).
  #
  # v1.61 FleetSpec has NO spec.selector field — the controller matches
  # GameServers via template.metadata.labels (ownerRefs for the ones it
  # creates), so the app label lives only on the template.
  #
  # health.disabled + TCP readiness probe: the plugin marks the GameServer
  # Ready via POST /ready once the MC server has loaded — Agones only advances
  # Scheduled -> Ready on an SDK Ready call, so that call is what makes the
  # lobby allocatable.
  #
  # The `players` list (capacity = one lobby) is the autoscaling signal: the
  # lobby plugin is its sole writer, the FleetAutoscaler scales from it, and
  # the Velocity plugin's GameServerAllocation backfills Allocated lobbies via
  # minAvailable before promoting Ready ones. `scheduling: Packed` bins players
  # into as few lobbies as possible.
  lobby = pkgs.writeText "mc-lobby.yaml" ''
    apiVersion: agones.dev/v1
    kind: Fleet
    metadata:
      name: ${cfg.identity}
      namespace: ${cfg.namespace}
      labels:
        app: ${cfg.identity}
    spec:
      replicas: 1
      scheduling: Packed
      template:
        metadata:
          labels:
            app: ${cfg.identity}
        spec:
          ports:
            - name: game
              containerPort: ${toString cfg.lobbyPort}
              protocol: TCP
              portPolicy: Dynamic
          health:
            disabled: true
          lists:
            players:
              capacity: ${toString cfg.maxPlayersPerLobby}
          template:
            spec:
              containers:
                - name: lobby
                  image: localhost/guildedthorn/mc-lobby:${lobbyTag}
                  imagePullPolicy: IfNotPresent
                  envFrom:
                    - secretRef:
                        name: mc-secrets
                  readinessProbe:
                    tcpSocket:
                      port: ${toString cfg.lobbyPort}
                    initialDelaySeconds: 15
                    periodSeconds: 10
  '';

  # List-policy autoscaling over the `players` list. The buffer is TWO lobbies
  # worth of free capacity: the fleet keeps a pair of warm empty lobbies and
  # scales out as players consume them, never below minCapacity or above
  # maxCapacity lobbies. Two-lobby buffer (not one) because the burst case is
  # measured: a 45-bot wave fills lobby 1 (40) within ~16s, faster than the
  # 30s autoscaler sync can react; with one-lobby buffer the 41st+ players
  # wait for a fresh boot (30-60s) and get kicked by the proxy read timeout.
  # Two-lobby buffer means overflow always finds a Ready lobby to backfill.
  # minCapacity tracks bufferSize (Agones rejects minCapacity < bufferSize);
  # both two lobbies, so the idle fleet is a warm pair.
  lobbyAutoscaler = pkgs.writeText "mc-lobby-autoscaler.yaml" ''
    apiVersion: autoscaling.agones.dev/v1
    kind: FleetAutoscaler
    metadata:
      name: ${cfg.identity}-autoscaler
      namespace: ${cfg.namespace}
      labels:
        app: ${cfg.identity}
    spec:
      fleetName: ${cfg.identity}
      policy:
        type: List
        list:
          key: players
          bufferSize: ${toString (2 * cfg.maxPlayersPerLobby)}
          minCapacity: ${toString (2 * cfg.maxPlayersPerLobby)}
          maxCapacity: ${toString (cfg.maxLobbies * cfg.maxPlayersPerLobby)}
      sync:
        type: FixedInterval
        fixedInterval:
          seconds: ${toString cfg.autoscalerInterval}
  '';

  # Static fallback service: used when the Velocity plugin finds no cluster
  # (dev). In prod the plugin registers dynamic `lobby-<gs>` backends from
  # allocation results instead. Selector matches Agones pod labels: every
  # fleet pod carries `agones.dev/gameserver: <gs-name>` and
  # `agones.dev/role: gameserver`; there is NO `agones.dev/fleet` label on
  # pods (it is stamped on GameServerSet/GameServer resources only), and the
  # fleet template's metadata.labels label the GameServer resource, NOT the
  # pod, so neither can be selected on. `agones.dev/role` is unique to
  # gameserver pods (HCF pods carry only `app` labels).
  lobbyService = pkgs.writeText "mc-lobby-service.yaml" ''
    apiVersion: v1
    kind: Service
    metadata:
      name: ${cfg.identity}
      namespace: ${cfg.namespace}
    spec:
      selector:
        agones.dev/role: gameserver
      ports:
        - name: game
          port: ${toString cfg.lobbyPort}
          targetPort: ${toString cfg.lobbyPort}
        - name: rcon
          port: ${toString cfg.rconPort}
          targetPort: ${toString cfg.rconPort}
  '';

  velocity = pkgs.writeText "mc-velocity.yaml" ''
    apiVersion: apps/v1
    kind: Deployment
    metadata:
      name: mc-velocity
      namespace: ${cfg.namespace}
      labels:
        app: mc-velocity
    spec:
      replicas: 1
      selector:
        matchLabels:
          app: mc-velocity
      template:
        metadata:
          labels:
            app: mc-velocity
        spec:
          serviceAccountName: mc-velocity
          containers:
            - name: velocity
              image: localhost/guildedthorn/mc-velocity:${proxyTag}
              imagePullPolicy: IfNotPresent
              envFrom:
                - secretRef:
                    name: mc-secrets
              ports:
                - name: proxy
                  containerPort: ${toString cfg.lobbyPort}
              readinessProbe:
                tcpSocket:
                  port: ${toString cfg.lobbyPort}
                initialDelaySeconds: 15
                periodSeconds: 5
  '';

  velocityService = pkgs.writeText "mc-velocity-service.yaml" ''
    apiVersion: v1
    kind: Service
    metadata:
      name: mc-velocity
      namespace: ${cfg.namespace}
    spec:
      type: LoadBalancer
      selector:
        app: mc-velocity
      ports:
        - name: proxy
          port: ${toString cfg.lobbyPort}
          targetPort: ${toString cfg.lobbyPort}
  '';
}
