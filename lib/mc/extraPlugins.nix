# Non-reposilite plugin jars pinned by direct URL + sha256 (e.g. the Via
# stack from GitHub releases). Baked into /data/plugins alongside the
# reposilite pins so Paper loads them at startup. Each entry yields a
# contents directory and an identifying hash folded into the content-
# addressed image tag, so bumping url+sha256 rolls the pods on apply.
{ pkgs, extraPluginPins }:
let
  entries = builtins.attrValues (
    builtins.mapAttrs (name: pin: {
      contents = [
        (pkgs.runCommand "mc-${name}-plugin" { } ''
          mkdir -p $out/data/plugins
          cp ${
            pkgs.fetchurl {
              url = pin.url;
              sha256 = pin.sha256;
            }
          } $out/data/plugins/${name}.jar
        '')
      ];
      hash = name + pin.url + pin.sha256;
    }) extraPluginPins
  );
in
{
  contents = builtins.concatLists (map (e: e.contents) entries);
  hash = builtins.concatStringsSep "" (map (e: e.hash) entries);
}
