# Pure config renderers for the Minecraft lobby pool. Each binding returns the
# text of a file the container entrypoints materialise at start (the *.tmpl
# templates) or a generated JSON document (whitelist/ops). Keeping these apart
# from the image builder lets the content-addressed tag hash cover exactly the
# rendered bytes.
{ lib, cfg }:
{
  # server.properties template. Secrets are left as placeholders and filled in
  # by the entrypoint so they never enter the store or the image.
  playerProperties = ''
    eula=true
    level-type=flat
    motd=${cfg.networkName}
    server-port=${toString cfg.lobbyPort}
    max-players=${toString (cfg.maxPlayersPerLobby * 2)}
    view-distance=6
    online-mode=false
    enable-rcon=true
    rcon.port=${toString cfg.rconPort}
    rcon.password=__RCON_PASSWORD__
    broadcast-rcon-to-ops=false
    white-list=${lib.boolToString (cfg.whitelist != [ ])}
    enforce-whitelist=${lib.boolToString (cfg.whitelist != [ ])}
  '';

  # Modern Paper (1.19+) reads Velocity forwarding from paper-global.yml, not
  # server.properties. `_version` must accompany a partial override.
  paperGlobal = ''
    _version: 31
    proxies:
      velocity:
        enabled: true
        online-mode: ${lib.boolToString (cfg.velocityOnlineMode or true)}
        secret: __FORWARDING_SECRET__
  '';

  # Velocity 4.x config-version 2.9: player forwarding is a top-level mode plus
  # a separate forwarding.secret file (no [forwarding] section). The static
  # `lobby` entry is the fallback path when the Velocity plugin finds no
  # cluster (dev); in prod the plugin registers dynamic `lobby-<gs>` backends
  # from Agones allocations instead. `hcf` and `tntrun` are the static
  # game-server upstreams the lobby selector and the games' /lobby commands
  # route through.
  velocity = ''
    config-version = "2.9"
    bind = "0.0.0.0:${toString cfg.lobbyPort}"
    motd = "<#09add3>${cfg.networkName}"
    online-mode = ${lib.boolToString (cfg.velocityOnlineMode or true)}
    player-info-forwarding-mode = "modern"
    forwarding-secret-file = "forwarding.secret"
    # Default 30s: a connection with no inbound packet for 30s is dropped with
    # "An internal error occurred in your connection". Players waiting on a
    # lobby allocation (scale-out boot takes 30-60s) idle through login and
    # get kicked at 30s (measured: 2 of 45 bots). 90s covers the allocator
    # retry window (~48s, see AgonesAllocator.MAX_ATTEMPTS) plus a full boot.
    read-timeout = 90000

    [servers]
    lobby = "mc-lobby.${cfg.namespace}.svc.cluster.local:${toString cfg.lobbyPort}"
    hcf = "mc-hcf.${cfg.namespace}.svc.cluster.local:${toString cfg.lobbyPort}"
    tntrun = "mc-tntrun.${cfg.namespace}.svc.cluster.local:${toString cfg.lobbyPort}"

    try = ["lobby"]

    [forced-hosts]
    "lobby.${cfg.domainSuffix}" = ["lobby"]

    [query]
    enabled = false

    # Default 3000ms: a given address may not re-login inside 3s. Behind the
    # proxy all players arrive on the same proxy address, so the default
    # serialises joins network-wide (measured: a 45-bot burst fit ~6 players,
    # kicked "You are logging in too fast"). Zero disables it.
    # NOTE: no apostrophes in this block — the image builder interpolates it
    # inside single quotes (see lib/mc/images.nix extraCommands).
    [advanced]
    login-ratelimit = 0
  '';

  # bukkit.yml for the lobby backend. Paper writes full defaults on first
  # run, including `settings.connection-throttle: 4000` — a per-address login
  # throttle. Behind Velocity all players arrive on the proxy's address, so
  # the default would serialise joins at the backend too (the proxy-side
  # `login-ratelimit` below is the matching fix). Bake a minimal override
  # turning it off; keys absent here fall back to CraftBukkit inline defaults,
  # the same pattern the HCF bukkit.yml below relies on.
  lobbyBukkitYml = ''
    settings:
      connection-throttle: 0
  '';

  # bukkit.yml for the HCF backend: binds the default world ("world") to the
  # Aethralis-HCF plugin's chunk generator. Bukkit consults this while loading
  # the default world — before plugins enable — which is why the plugin loads
  # at STARTUP (see aethralis-hcf plugin.yml). Only baked into the mc-hcf
  # image. Throttle off for consistency with the lobby (HCF receives one
  # transferred player at a time, but keep it off for HCF load tests too).
  bukkitYml = ''
    settings:
      connection-throttle: 0
    worlds:
      world:
        generator: Aethralis-HCF
  '';

  # bukkit.yml for the TNT Run backend: binds the default world ("world") to
  # the Aethralis-TntRun plugin's void chunk generator (same STARTUP/generator
  # pattern as HCF). Only baked into the mc-tntrun image; the Gitops ConfigMap
  # carries the same binding for prod.
  tntrunBukkitYml = ''
    settings:
      connection-throttle: 0
    worlds:
      world:
        generator: Aethralis-TntRun
  '';

  # Whitelist / ops are keyed by UUID: the backend matches on UUID, not name.
  # With the proxy online (velocityOnlineMode=true) players present their real
  # Mojang UUID; in offline-mode testing they present the name-derived offline
  # UUID, so hosts whitelist both (see hosts/minebox).
  whitelistJson = builtins.toJSON (map (p: { inherit (p) name uuid; }) cfg.whitelist);

  opsJson = builtins.toJSON (
    map (p: {
      inherit (p) name uuid;
      level = 4;
      bypassesPlayerLimit = false;
    }) cfg.ops
  );
}
