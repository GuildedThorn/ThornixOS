# Canonical recovery contract for stateful ThornixOS services. The SOC joins
# these declarations to success metrics emitted only after the matching
# backup and application-aware restore complete.
let
  managed =
    {
      id,
      host ? id,
      metricHost ? host,
      metricDataset ? host,
      services,
      backupTimer ? "restic-backups-${host}.timer",
    }:
    {
      inherit
        id
        host
        metricHost
        metricDataset
        services
        backupTimer
        ;
      protection = "off-host-restic";
      restoreTimer = "thorn-backup-restore-test.timer";
      maxAgeHours = 36;
      restoreMaxAgeHours = 192;
    };
  unprotected =
    {
      id,
      host ? id,
      services,
    }:
    {
      inherit id host services;
      metricHost = host;
      metricDataset = host;
      protection = "unprotected";
      backupTimer = null;
      restoreTimer = null;
      maxAgeHours = 36;
      restoreMaxAgeHours = 192;
    };
in
[
  (managed {
    id = "anvil-state";
    host = "anvil";
    services = [ "step-ca" ];
  })
  (managed {
    id = "ephemeris-state";
    host = "ephemeris";
    services = [ "ephemeris" ];
  })
  (managed {
    id = "atlas-state";
    host = "atlas";
    services = [ "netbox" ];
  })
  (managed {
    id = "casebook-state";
    host = "casebook";
    services = [ "thehive" ];
  })
  (managed {
    id = "codex-state";
    host = "codex";
    services = [
      "miniflux"
      "searxng"
    ];
  })
  (managed {
    id = "courier-state";
    host = "courier";
    services = [ "stalwart" ];
  })
  (managed {
    id = "forge-state";
    host = "forge";
    services = [
      "hydra"
      "thornix-promotion"
    ];
  })
  (managed {
    id = "herald-state";
    host = "herald";
    services = [ "ntfy" ];
  })
  (managed {
    id = "hound-state";
    host = "hound";
    services = [ "velociraptor" ];
  })
  (managed {
    id = "identity-state";
    host = "identity";
    services = [ "authentik" ];
  })
  (managed {
    id = "loom-state";
    host = "loom";
    services = [ "n8n" ];
  })
  (managed {
    id = "proxmox-state";
    host = "mac";
    metricHost = "proxmox";
    services = [ "proxmox" ];
  })
  (managed {
    id = "home-assistant-state";
    host = "mitm";
    services = [
      "casita"
      "home-assistant"
    ];
  })
  (managed {
    id = "oracle-state";
    host = "oracle";
    services = [ "opencti" ];
  })
  (managed {
    id = "sieve-state";
    host = "sieve";
    services = [ "greenbone" ];
  })
  (managed {
    id = "vault-state";
    host = "vault";
    services = [ "vaultwarden" ];
  })
  (managed {
    id = "resolver-state";
    host = "resolver";
    services = [ "technitium" ];
  })
  (managed {
    id = "websites-state";
    host = "websites";
    services = [ "owncast" ];
  })
  (managed {
    id = "soc-state";
    host = "soc";
    metricDataset = "soc";
    backupTimer = "restic-backups-prometheus.timer";
    services = [
      "grafana"
      "prometheus"
    ];
  })
  # The TrueNAS apps moved to granite. SeaweedFS volume data holds the fleet's
  # restic repositories, so the snapshot excludes volume-data and protects the
  # app state/metadata rather than copying the backup target into itself.
  (managed {
    id = "granite-app-state";
    host = "granite";
    services = [
      "jellyfin"
      "seaweedfs"
    ];
  })
]
