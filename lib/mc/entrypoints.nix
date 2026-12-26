# Container entrypoints. They render the baked templates against the secrets
# injected by envFrom, then exec the JVM, so no secret is ever written into the
# store or image. Each script is wrapped in a directory because
# buildLayeredImage `contents` entries must be directory trees.
#
# Plugin jars are NOT baked into the images: the entrypoint fetches whatever
# /opt/plugin-pins.txt lists (a Gitops ConfigMap file owned by aethralis-mc),
# one `<dest>|<sha256>|<url>` entry per line, and sha256-verifies each download
# before Paper/Velocity loads it. Bumping a plugin therefore edits the
# aethralis-mc repo only — new ConfigMap hash, pods roll, no Nix commit. The
# dev overlay ships no pins file: its plugins arrive via the hostPath sync.
{ pkgs, cfg }:
rec {
  # CA bundle for the runtime fetch: public roots (GitHub release jars) plus
  # the ThornCloud/Anvil chain securing the LAN-only reposilite. Baked into
  # every image and exported as SSL_CERT_FILE by the entrypoints. Wrapped in
  # a directory because buildLayeredImage's symlinkJoin (lndir) rejects bare
  # regular-file contents entries.
  caBundle = pkgs.runCommand "mc-ca-bundle-dir" { } ''
    mkdir -p $out/etc/ssl/certs
    cat ${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt \
      ${../../certs/ThornCloud_CA.crt} \
      ${../../certs/anvil-intermediate.crt} \
      > $out/etc/ssl/certs/ca-bundle.crt
  '';

  # Fetch the pinned plugin jars from /opt/plugin-pins.txt when present. An
  # absent file skips the fetch entirely (dev overlay). Reposilite creds come
  # from the mc-secrets envFrom; a per-host netrc keeps them off GitHub URLs.
  fetchPinnedPlugins = ''
    if [ -f /opt/plugin-pins.txt ]; then
      mkdir -p /data/plugins
      # The baked images ship no /tmp (the JVM would create it later, but the
      # fetch runs before exec), so materialise it before writing the netrc.
      mkdir -p /tmp
      repo_host=$(printf '%s' "''${REPOSILITE_URL:-https://reposilite.guildedthorn.arpa/private}" | ${pkgs.gnused}/bin/sed -E 's|^https?://([^/]+).*|\1|')
      printf 'machine %s\n  login %s\n  password %s\n' \
        "$repo_host" "''${REPOSILITE_USER:-s}" "''${REPOSILITE_PASSWORD:?REPOSILITE_PASSWORD is required for plugin pins}" > /tmp/.netrc
      chmod 600 /tmp/.netrc
      while IFS='|' read -r dest sha url; do
        [ -n "$dest" ] || continue
        case "$dest" in
          '#'*) continue ;;
        esac
        echo "plugin-pins: fetching $dest"
        # --location: GitHub release URLs 302-redirect to the object store.
        # --netrc-file is machine-scoped, so reposilite creds never reach
        # non-reposilite hosts.
        ${pkgs.curl}/bin/curl --fail --location --silent --show-error --max-time 120 \
          --netrc-file /tmp/.netrc \
          -o "/data/plugins/$dest" "$url"
        printf '%s  %s\n' "$sha" "/data/plugins/$dest" | ${pkgs.coreutils}/bin/sha256sum -c -
      done < /opt/plugin-pins.txt
    fi
  '';

  # Shared Paper renderer: server.properties + paper-global.yml + eula +
  # whitelist/ops, pinned plugin fetch, then exec the server jar. `jar` names
  # the server binary baked at the image root (lobby: /lobby.jar, hcf:
  # /hcf.jar); `extra` is a snippet run after the standard files are
  # materialised (the HCF entrypoint uses it to drop in bukkit.yml).
  paperEntrypoint =
    {
      jar ? "lobby.jar",
      extra ? "",
    }:
    pkgs.runCommand "mc-paper-entry" { } ''
      mkdir -p $out
      cp ${pkgs.writeScript "mc-paper-entrypoint.sh" ''
        #!${pkgs.runtimeShell}
        set -euo pipefail
        : "''${FORWARDING_SECRET:?FORWARDING_SECRET is required}"
        : "''${RCON_PASSWORD:?RCON_PASSWORD is required}"
        export SSL_CERT_FILE=${caBundle}/etc/ssl/certs/ca-bundle.crt
        export CURL_CA_BUNDLE=${caBundle}/etc/ssl/certs/ca-bundle.crt
        ${fetchPinnedPlugins}
        ${pkgs.gnused}/bin/sed \
          -e "s|__RCON_PASSWORD__|''${RCON_PASSWORD}|g" \
          /opt/server.properties.tmpl > /data/server.properties
        mkdir -p /data/config
        ${pkgs.gnused}/bin/sed \
          -e "s|__FORWARDING_SECRET__|''${FORWARDING_SECRET}|g" \
          /opt/paper-global.yml.tmpl > /data/config/paper-global.yml
        echo "eula=true" > /data/eula.txt
        cp /opt/whitelist.json /data/whitelist.json
        cp /opt/ops.json /data/ops.json
        ${extra}
        exec ${pkgs.jdk25}/bin/java -Xms1G -Xmx${toString cfg.lobbyHeapGb}G -jar /${jar} nogui
      ''} $out/entrypoint.sh
      chmod +x $out/entrypoint.sh
    '';

  lobbyEntrypoint = paperEntrypoint { extra = "cp /opt/bukkit.yml /data/bukkit.yml"; };

  # HCF backend: identical rendering plus bukkit.yml, which binds the default
  # world to the Aethralis-HCF chunk generator before plugins enable.
  hcfEntrypoint = paperEntrypoint {
    jar = "hcf.jar";
    extra = "cp /opt/bukkit.yml /data/bukkit.yml";
  };

  # TNT Run backend: same pattern as HCF (bukkit.yml binds the default world
  # to the Aethralis-TntRun void generator before plugins enable).
  tntrunEntrypoint = paperEntrypoint {
    jar = "tntrun.jar";
    extra = "cp /opt/bukkit.yml /data/bukkit.yml";
  };

  proxyEntrypoint = pkgs.runCommand "mc-velocity-entry" { } ''
    mkdir -p $out
    cp ${pkgs.writeScript "mc-velocity-entrypoint.sh" ''
      #!${pkgs.runtimeShell}
      set -euo pipefail
      : "''${FORWARDING_SECRET:?FORWARDING_SECRET is required}"
      export SSL_CERT_FILE=${caBundle}/etc/ssl/certs/ca-bundle.crt
      export CURL_CA_BUNDLE=${caBundle}/etc/ssl/certs/ca-bundle.crt
      ${fetchPinnedPlugins}
      printf '%s' "''${FORWARDING_SECRET}" > /data/forwarding.secret
      cp /opt/velocity.toml.tmpl /data/velocity.toml
      exec ${pkgs.jdk25}/bin/java -Xms512M -Xmx${toString cfg.proxyHeapGb}G -jar /velocity.jar
    ''} $out/entrypoint.sh
    chmod +x $out/entrypoint.sh
  '';
}
