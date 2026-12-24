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
  # from Agones allocations instead. `hcf` is the static game-server upstream
  # the lobby selector and HCF's /lobby command route through.
  velocity = ''
    config-version = "2.9"
    bind = "0.0.0.0:${toString cfg.lobbyPort}"
    motd = "<#09add3>${cfg.networkName}"
    online-mode = ${lib.boolToString (cfg.velocityOnlineMode or true)}
    player-info-forwarding-mode = "modern"
    forwarding-secret-file = "forwarding.secret"

    [servers]
    lobby = "mc-lobby.${cfg.namespace}.svc.cluster.local:${toString cfg.lobbyPort}"
    hcf = "mc-hcf.${cfg.namespace}.svc.cluster.local:${toString cfg.lobbyPort}"

    try = ["lobby"]

    [forced-hosts]
    "lobby.${cfg.domainSuffix}" = ["lobby"]

    [query]
    enabled = false
  '';

  # bukkit.yml for the HCF backend: binds the default world ("world") to the
  # Aethralis-HCF plugin's chunk generator. Bukkit consults this while loading
  # the default world — before plugins enable — which is why the plugin loads
  # at STARTUP (see aethralis-hcf plugin.yml). Only baked into the mc-hcf
  # image; the lobby and dev images never reference it.
  bukkitYml = ''
    worlds:
      world:
        generator: Aethralis-HCF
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
