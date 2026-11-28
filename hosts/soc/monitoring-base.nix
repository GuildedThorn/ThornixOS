{ inputs, ... }:
{
  # Suricata and Zeek sensors enrich source addresses locally before
  # shipping the events to Loki.
  thorn.geoip.enable = true;

  # Trust the LAN CA so Loki's S3 client can verify the SeaweedFS
  # gateway's certificate.
  security.pki.certificates = [
    (builtins.readFile "${inputs.self}/certs/ThornCloud_CA.crt")
  ];
}
