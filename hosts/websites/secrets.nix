{ config, pkgs, ... }:
{
  sops.defaultSopsFile = ./secrets.yaml;
  sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  thorn.telemetry.enable = true;

  # The app's whole dotenv as one opaque secret (Jwt__Key,
  # MongoDB__ConnectionString, RabbitMQ__Password, Spotify__ClientSecret, ...).
  # Edit with `sops hosts/websites/secrets.yaml` and paste the contents of the
  # previous /etc/guildedthorn/secrets.env verbatim.
  sops.secrets.guildedthorn_env.restartUnits = [ "guildedthorn.service" ];

  # Cloudflare tunnel token: store the bare token; the template wraps it in
  # the TUNNEL_TOKEN= form cloudflared expects from its EnvironmentFile.
  sops.secrets.cloudflared_tunnel_token.restartUnits = [ "cloudflared.service" ];
  sops.templates."cloudflared.env".content = ''
    TUNNEL_TOKEN=${config.sops.placeholder.cloudflared_tunnel_token}
  '';

  # Icecast's config carries both its admin and source credentials, so render
  # the whole XML from secrets rather than putting them in the Nix store.
  sops.secrets.icecast_admin_password.restartUnits = [ "icecast.service" ];
  sops.secrets.icecast_source_password.restartUnits = [ "icecast.service" ];
  sops.templates."icecast.xml" = {
    owner = "icecast";
    group = "icecast";
    mode = "0440";
    restartUnits = [ "icecast.service" ];
    content = ''
      <?xml version="1.0"?>
      <icecast>
        <hostname>icecast.guildedthorn.arpa</hostname>

        <authentication>
          <source-password>${config.sops.placeholder.icecast_source_password}</source-password>
          <admin-user>admin</admin-user>
          <admin-password>${config.sops.placeholder.icecast_admin_password}</admin-password>
        </authentication>

        <paths>
          <logdir>/var/log/icecast</logdir>
          <adminroot>${pkgs.icecast}/share/icecast/admin</adminroot>
          <webroot>${pkgs.icecast}/share/icecast/web</webroot>
          <alias source="/" dest="/status.xsl"/>
        </paths>

        <listen-socket>
          <port>8001</port>
          <bind-address>127.0.0.1</bind-address>
        </listen-socket>

        <security>
          <chroot>0</chroot>
        </security>

        <mount>
          <mount-name>/stream.mp3</mount-name>
          <password>${config.sops.placeholder.icecast_source_password}</password>
          <public>0</public>
        </mount>
      </icecast>
    '';
  };
}
