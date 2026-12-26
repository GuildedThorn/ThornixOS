# Lobby (Paper backend) and Velocity proxy container images. Tags are
# content-addressed: any change to baked config, entrypoints, JVM, or server
# jars yields a new tag, so `kubectl apply` rolls pods even under
# imagePullPolicy: IfNotPresent.
#
# Plugin jars are NOT baked: the entrypoint fetches the pins listed in
# /opt/plugin-pins.txt at startup (a Gitops ConfigMap file owned by
# aethralis-mc — see lib/mc/entrypoints.nix). Plugin iteration deploys
# through the gitops repo alone and never rolls these tags.
{
  pkgs,
  cfg,
  configs,
  entrypoints,
}:
let
  inherit (entrypoints) lobbyEntrypoint proxyEntrypoint caBundle;

  shortHash = s: builtins.substring 0 12 (builtins.hashString "sha256" s);

  lobbyTag = "${cfg.environment}-${
    shortHash (
      configs.playerProperties
      + configs.paperGlobal
      + configs.whitelistJson
      + configs.opsJson
      + configs.lobbyBukkitYml
      + toString lobbyEntrypoint
      + toString pkgs.coreutils
      + toString pkgs.curl
      + toString caBundle
      + pkgs.jdk25.version
      + pkgs.papermc.version
    )
  }";

  proxyTag = "${cfg.environment}-${
    shortHash (
      configs.velocity
      + toString proxyEntrypoint
      + toString pkgs.coreutils
      + toString pkgs.curl
      + toString caBundle
      + pkgs.jdk25.version
      + pkgs.velocity.version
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
      pkgs.curl
      mcJars
      lobbyEntrypoint
      caBundle
    ];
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
      pkgs.curl
      mcJars
      proxyEntrypoint
      caBundle
    ];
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
