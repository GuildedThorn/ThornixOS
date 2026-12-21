{ ... }:
{
  networking = {
    hostName = "websites";
    enableIPv6 = false;
    useDHCP = false;

    interfaces.eth0.ipv4.addresses = [
      {
        address = "172.16.25.50";
        prefixLength = 24;
      }
    ];

    defaultGateway = "172.16.25.1";
    # Clustered Technitium handles normal resolution; Unbound remains fallback.
    nameservers = [
      "172.16.25.66"
      "172.16.25.2"
      "172.16.25.1"
    ];

    # Kept as a belt-and-suspenders pin: the SeaweedFS S3 cert is issued
    # for the hostname, so this name must resolve even if firewall DNS is
    # briefly down.
    hosts = {
      "172.16.25.4" = [ "truenas.guildedthorn.arpa" ];
    };

    # cloudflared is outbound-only. SSH is restricted to administrator hosts.
    # Owncast and Icecast are served over HTTPS on their internal domains;
    # RTMP ingest remains restricted to OBS-capable workstations. Icecast binds
    # only to loopback, so no direct port 8001 rule is needed.
    firewall.extraCommands = ''
      iptables -w -A nixos-fw -p tcp --dport 22 -s 172.16.25.3/32 -j nixos-fw-accept
      iptables -w -A nixos-fw -p tcp --dport 22 -s 192.168.1.6/32 -j nixos-fw-accept
      iptables -w -A nixos-fw -p tcp --dport 22 -s 10.10.10.4/32 -j nixos-fw-accept
      iptables -w -A nixos-fw -p tcp --dport 443 -s 172.16.25.0/24 -j nixos-fw-accept
      iptables -w -A nixos-fw -p tcp --dport 443 -s 192.168.1.0/24 -j nixos-fw-accept
      iptables -w -A nixos-fw -p tcp --dport 443 -s 10.10.10.0/24 -j nixos-fw-accept
      iptables -w -A nixos-fw -p tcp --dport 1935 -s 192.168.1.6/32 -j nixos-fw-accept
      iptables -w -A nixos-fw -p tcp --dport 1935 -s 192.168.1.74/32 -j nixos-fw-accept
      iptables -w -A nixos-fw -p tcp --dport 1935 -s 10.10.10.4/32 -j nixos-fw-accept
    '';

  };
}
