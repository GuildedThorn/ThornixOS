# Reposilite snapshot fetching for prod plugin pins.
#
# CI (Hydra on forge) publishes each plugin as a timestamped 0.1.0-SNAPSHOT jar
# on green; reposilite keeps only the latest per version, so a prod pin must
# name an exact snapshot value + sha256 (immutable once published). Auth is a
# netrc file materialised in the store: reposilite is LAN-only with a read-only
# user, acceptable for v1 — move the credentials into sops once an age identity
# can edit hosts/shared/minecraft-secrets.yaml unattended (same rationale as
# modules/services/mc-dev.nix).
{
  pkgs,
  reposiliteUrl,
  reposiliteUser,
  reposilitePassword,
  snapshotVersion,
}:
let
  host = builtins.head (builtins.match "https?://([^/]+)/.*" reposiliteUrl);

  netrc = pkgs.writeText "reposilite-netrc" ''
    machine ${host}
      login ${reposiliteUser}
      password ${reposilitePassword}
  '';
in
{
  # Fetch one pinned timestamped snapshot jar as a single-file derivation.
  # fetchurl's curlOptsList carries the netrc so the read-only creds never
  # appear in the URL or derivation name.
  mkPlugin =
    artifact: value: sha256:
    pkgs.fetchurl {
      url = "${reposiliteUrl}/net/aethralis/${artifact}/${snapshotVersion}/${artifact}-${value}.jar";
      inherit sha256;
      curlOptsList = [
        "--netrc"
        "--netrc-file=${netrc}"
      ];
    };
}
