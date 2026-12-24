# Lobby (Paper backend) and Velocity proxy container images. Tags are
# content-addressed: any change to baked config, entrypoints, JVM, server
# jars, or plugin pins yields a new tag, so `kubectl apply` rolls pods even
# under imagePullPolicy: IfNotPresent.
{
  pkgs,
  cfg,
  configs,
  entrypoints,
}:
let
  inherit (entrypoints) lobbyEntrypoint proxyEntrypoint;

  shortHash = s: builtins.substring 0 12 (builtins.hashString "sha256" s);

  # ---- prod plugin pins (reposilite timestamped snapshots) ----
  # Dev pool cfgs carry no pins: the dev server fetches floating snapshots at
  # runtime, and its hostPath mount masks /data/plugins anyway. Empty pins
  # therefore bake nothing and leave the tag unchanged.
  pluginPins = cfg.pluginPins or { };
  snapshotVersion = cfg.snapshotVersion or "0.1.0-SNAPSHOT";

  reposilite = import ./reposilite.nix {
    inherit pkgs;
    reposiliteUrl = cfg.reposiliteUrl or "https://reposilite.guildedthorn.arpa/private";
    reposiliteUser = cfg.reposiliteUser or "s";
    reposilitePassword = cfg.reposilitePassword or "";
    inherit snapshotVersion;
  };

  # Bake a pinned jar into the image at data/plugins/<artifact>.jar. Returns
  # the contents entry plus the pin's identifying hash for the tag.
  mkPluginContents =
    artifact:
    let
      pin = pluginPins.${artifact} or null;
      jar = if pin == null then null else reposilite.mkPlugin artifact pin.value pin.sha256;
    in
    {
      contents =
        if jar == null then
          [ ]
        else
          [
            (pkgs.runCommand "mc-${artifact}-plugin" { } ''
              mkdir -p $out/data/plugins
              cp ${jar} $out/data/plugins/${artifact}.jar
            '')
          ];
      hash = if pin == null then "" else pin.value + pin.sha256;
    };

  lobbyPlugin = mkPluginContents "aethralis-lobby";
  velocityPlugin = mkPluginContents "aethralis-velocity";

  # URL-pinned jars (e.g. the Via stack bridging older clients through the
  # Velocity->Paper leg) baked into the lobby backend image only; the proxy
  # speaks every client protocol natively and needs no translation.
  extraPlugins = import ./extraPlugins.nix {
    inherit pkgs;
    extraPluginPins = cfg.extraPluginPins or { };
  };

  lobbyTag = "${cfg.environment}-${
    shortHash (
      configs.playerProperties
      + configs.paperGlobal
      + configs.whitelistJson
      + configs.opsJson
      + configs.lobbyBukkitYml
      + toString lobbyEntrypoint
      + toString pkgs.coreutils
      + pkgs.jdk25.version
      + pkgs.papermc.version
      + lobbyPlugin.hash
      + extraPlugins.hash
    )
  }";

  proxyTag = "${cfg.environment}-${
    shortHash (
      configs.velocity
      + toString proxyEntrypoint
      + toString pkgs.coreutils
      + pkgs.jdk25.version
      + pkgs.velocity.version
      + velocityPlugin.hash
    )
  }";

  # Jars are unpacked to a stable layout so the image never depends on upstream
  # output names. Swapping the backend server jar (e.g. to a Leaf build) is a
  # one-line change here.
  mcJars = pkgs.runCommand "mc-server-jars" { } ''
    mkdir -p $out
    cp ${pkgs.papermc}/share/papermc/papermc.jar $out/lobby.jar
    cp ${pkgs.velocity}/share/velocity/velocity.jar $out/velocity.jar
  '';

  lobbyImage = pkgs.dockerTools.buildLayeredImage {
    name = "localhost/guildedthorn/mc-lobby";
    tag = lobbyTag;
    contents = [
      pkgs.coreutils
      pkgs.jdk25
      pkgs.gnused
      mcJars
      lobbyEntrypoint
    ]
    ++ lobbyPlugin.contents
    ++ extraPlugins.contents;
    extraCommands = ''
      mkdir -p ./opt ./data
      printf '%s' '${configs.playerProperties}' > ./opt/server.properties.tmpl
      printf '%s' '${configs.paperGlobal}' > ./opt/paper-global.yml.tmpl
      printf '%s' '${configs.whitelistJson}' > ./opt/whitelist.json
      printf '%s' '${configs.opsJson}' > ./opt/ops.json
      printf '%s' '${configs.lobbyBukkitYml}' > ./opt/bukkit.yml
    '';
    config = {
      WorkingDir = "/data";
      Entrypoint = [ "/entrypoint.sh" ];
    };
  };

  proxyImage = pkgs.dockerTools.buildLayeredImage {
    name = "localhost/guildedthorn/mc-velocity";
    tag = proxyTag;
    contents = [
      pkgs.coreutils
      pkgs.jdk25
      pkgs.gnused
      mcJars
      proxyEntrypoint
    ]
    ++ velocityPlugin.contents;
    extraCommands = ''
      mkdir -p ./opt ./data
      printf '%s' '${configs.velocity}' > ./opt/velocity.toml.tmpl
    '';
    config = {
      WorkingDir = "/data";
      Entrypoint = [ "/entrypoint.sh" ];
    };
  };
in
{
  inherit
    lobbyTag
    proxyTag
    lobbyImage
    proxyImage
    ;
}
