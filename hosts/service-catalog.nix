# Canonical catalog for the user-facing and operator-facing services Casita
# can report. Probe URLs are consumed by the SOC; launch URLs are safe links
# for Home Assistant and may intentionally differ from health endpoints.
[
  {
    id = "anvil";
    name = "Anvil";
    role = "PKI and ACME";
    host = "anvil";
    inventoryHost = "anvil";
    probeUrl = "https://anvil.guildedthorn.arpa/health";
    launchUrl = "https://anvil.guildedthorn.arpa/health";
    icon = "mdi:certificate-outline";
    aliases = [
      "anvil"
      "certificate authority"
      "pki"
      "acme"
    ];
  }
  {
    id = "nix-cache";
    name = "Nix cache";
    role = "Fleet binary cache";
    host = "granite";
    inventoryHost = "granite";
    probeUrl = "https://cache.guildedthorn.arpa/nix-cache-info";
    launchUrl = "https://cache.guildedthorn.arpa/nix-cache-info";
    icon = "mdi:package-variant-closed";
    aliases = [
      "cache"
      "nix cache"
      "harmonia"
      "binary cache"
      "substituter"
    ];
  }
  {
    id = "atlas";
    name = "Atlas";
    role = "NetBox inventory";
    host = "atlas";
    inventoryHost = "atlas";
    probeUrl = "https://atlas.guildedthorn.arpa/";
    launchUrl = "https://atlas.guildedthorn.arpa/";
    icon = "mdi:server-network";
    aliases = [
      "atlas"
      "netbox"
      "inventory"
    ];
  }
  {
    id = "casebook";
    name = "Casebook";
    role = "TheHive incident response";
    host = "casebook";
    inventoryHost = "casebook";
    probeUrl = "https://casebook.guildedthorn.arpa/";
    launchUrl = "https://casebook.guildedthorn.arpa/";
    icon = "mdi:briefcase-search-outline";
    aliases = [
      "casebook"
      "the hive"
      "thehive"
      "incident response"
    ];
  }
  {
    id = "searxng";
    name = "SearXNG";
    role = "Private metasearch";
    host = "codex";
    inventoryHost = "codex";
    probeUrl = "https://search.guildedthorn.arpa/";
    launchUrl = "https://search.guildedthorn.arpa/";
    icon = "mdi:magnify";
    aliases = [
      "searx"
      "searxng"
      "search"
      "metasearch"
    ];
  }
  {
    id = "miniflux";
    name = "Miniflux";
    role = "Feed reader";
    host = "codex";
    inventoryHost = "codex";
    probeUrl = "https://feeds.guildedthorn.arpa/healthcheck";
    launchUrl = "https://feeds.guildedthorn.arpa/";
    icon = "mdi:rss";
    aliases = [
      "miniflux"
      "feeds"
      "feed reader"
      "rss"
    ];
  }
  {
    id = "rss-bridge";
    name = "RSS-Bridge";
    role = "RSS feed generator";
    host = "codex";
    inventoryHost = "codex";
    probeUrl = "https://rss-bridge.guildedthorn.arpa/?action=health";
    launchUrl = "https://rss-bridge.guildedthorn.arpa/";
    icon = "mdi:rss-box";
    aliases = [
      "rss bridge"
      "feed generator"
      "nixpkgs updates"
    ];
  }
  {
    id = "cyberchef";
    name = "CyberChef";
    role = "Data analysis and transformation";
    host = "codex";
    inventoryHost = "codex";
    probeUrl = "https://cyberchef.guildedthorn.arpa/";
    launchUrl = "https://cyberchef.guildedthorn.arpa/";
    icon = "mdi:chef-hat";
    aliases = [
      "cyberchef"
      "cyber chef"
      "data analysis"
      "encoding"
      "encoding"
    ];
  }
  {
    id = "courier";
    name = "Courier";
    role = "Stalwart mail";
    host = "courier";
    inventoryHost = "courier";
    probeUrl = "https://courier.guildedthorn.arpa/admin";
    launchUrl = "https://courier.guildedthorn.arpa/admin";
    icon = "mdi:email-fast-outline";
    aliases = [
      "courier"
      "mail"
      "email"
      "stalwart"
    ];
  }
  {
    id = "forge";
    name = "Forge";
    role = "Hydra continuous integration";
    host = "forge";
    inventoryHost = "forge";
    probeUrl = "https://forge.guildedthorn.arpa/";
    launchUrl = "https://forge.guildedthorn.arpa/";
    icon = "mdi:hammer-wrench";
    aliases = [
      "forge"
      "hydra"
      "continuous integration"
      "build server"
    ];
  }
  {
    id = "herald";
    name = "Herald";
    role = "ntfy notifications";
    host = "herald";
    inventoryHost = "herald";
    probeUrl = "https://herald.guildedthorn.arpa/v1/health";
    launchUrl = "https://herald.guildedthorn.arpa/";
    icon = "mdi:bell-ring-outline";
    aliases = [
      "herald"
      "notifications"
      "ntfy"
    ];
  }
  {
    id = "hound";
    name = "Hound";
    role = "Velociraptor endpoint response";
    host = "hound";
    inventoryHost = "hound";
    probeUrl = "https://hound.guildedthorn.arpa/app/index.html";
    launchUrl = "https://hound.guildedthorn.arpa/app/index.html";
    icon = "mdi:dog-side";
    aliases = [
      "hound"
      "velociraptor"
      "endpoint response"
      "endpoint security"
    ];
  }
  {
    id = "identity";
    name = "Identity";
    role = "Authentik single sign-on";
    host = "identity";
    inventoryHost = "identity";
    probeUrl = "https://identity.guildedthorn.arpa/";
    launchUrl = "https://identity.guildedthorn.arpa/";
    icon = "mdi:account-key-outline";
    aliases = [
      "identity"
      "authentik"
      "single sign on"
      "sso"
    ];
  }
  {
    id = "casita";
    name = "Casita Home Assistant";
    role = "Home automation and voice orchestration";
    host = "mitm";
    inventoryHost = "mitm";
    probeUrl = "https://mitm.guildedthorn.arpa/health/casita";
    launchUrl = "https://mitm.guildedthorn.arpa/thorn-home/0";
    icon = "mdi:home-assistant";
    aliases = [
      "casita"
      "home assistant"
      "home automation"
      "voice orchestration"
    ];
  }
  {
    id = "resolver-primary";
    name = "Resolver Primary";
    role = "Technitium DNS primary";
    host = "resolver";
    inventoryHost = "resolver";
    probeUrl = "https://resolver.guildedthorn.arpa/";
    launchUrl = "https://resolver.guildedthorn.arpa/";
    icon = "mdi:dns";
    aliases = [
      "resolver"
      "primary dns"
      "technitium"
    ];
  }
  {
    id = "resolver-secondary";
    name = "Resolver Secondary";
    role = "Technitium DNS secondary";
    host = "mitm";
    inventoryHost = "mitm";
    probeUrl = "https://resolver2.guildedthorn.arpa/";
    launchUrl = "https://resolver2.guildedthorn.arpa/";
    icon = "mdi:dns-outline";
    aliases = [
      "resolver two"
      "secondary dns"
      "technitium secondary"
    ];
  }
  {
    id = "hashtopolis";
    name = "Hashtopolis";
    role = "Distributed password recovery";
    host = "mitm";
    inventoryHost = "mitm";
    probeUrl = "https://hashtopolis.guildedthorn.arpa/";
    launchUrl = "https://hashtopolis.guildedthorn.arpa/";
    icon = "mdi:hash";
    aliases = [
      "hashtopolis"
      "password recovery"
      "cracking rig"
      "hashcat"
    ];
  }
  {
    id = "ephemeris";
    name = "Ephemeris";
    role = "Project memory and planning engine";
    host = "ephemeris";
    inventoryHost = "ephemeris";
    probeUrl = "https://ephemeris.guildedthorn.arpa/health";
    launchUrl = "https://ephemeris.guildedthorn.arpa/";
    icon = "mdi:orbit-variant";
    aliases = [
      "ephemeris"
      "project memory"
      "planning engine"
      "evidence graph"
    ];
  }
  {
    id = "vault";
    name = "Vault";
    role = "Vaultwarden password manager";
    host = "vault";
    inventoryHost = "vault";
    probeUrl = "https://vault.guildedthorn.arpa/alive";
    launchUrl = "https://vault.guildedthorn.arpa/";
    icon = "mdi:safe-square-outline";
    aliases = [
      "vault"
      "vaultwarden"
      "bitwarden"
      "password manager"
      "passwords"
    ];
  }
  {
    id = "deck-voice";
    name = "Deck Voice";
    role = "Living-room voice satellite";
    host = "deck";
    probeUrl = "http://172.16.25.26:10701/api/health";
    launchUrl = "";
    icon = "mdi:account-voice";
    aliases = [
      "deck voice"
      "voice satellite"
      "steam deck assistant"
      "microphone"
    ];
  }
  {
    id = "ollama";
    name = "Ollama";
    role = "Casita local conversation model";
    host = "deck";
    probeUrl = "http://172.16.25.26:11434/api/tags";
    launchUrl = "";
    icon = "mdi:brain";
    aliases = [
      "ollama"
      "granite"
      "local model"
      "conversation model"
    ];
  }
  {
    id = "kokoro";
    name = "Kokoro";
    role = "Casita natural speech synthesis";
    host = "deck";
    probeUrl = "http://172.16.25.26:10202/health";
    launchUrl = "";
    icon = "mdi:account-voice-outline";
    aliases = [
      "kokoro"
      "natural voice"
      "speech synthesis"
      "text to speech"
    ];
  }
  {
    id = "opencanary";
    name = "Lure OpenCanary";
    role = "Deception and honeypot sensor";
    host = "lure";
    inventoryHost = "lure";
    probeUrl = "http://172.16.25.58:9101/health";
    launchUrl = "";
    icon = "mdi:bird";
    aliases = [
      "lure"
      "open canary"
      "opencanary"
      "honeypot"
      "deception sensor"
    ];
  }
  {
    id = "thornflix";
    name = "ThornFlix Jellyfin";
    role = "Personal media streaming";
    host = "granite";
    inventoryHost = "granite";
    probeUrl = "https://jellyfin.guildedthorn.arpa/";
    launchUrl = "https://jellyfin.guildedthorn.arpa/";
    icon = "mdi:jellyfish";
    aliases = [
      "thorn flix"
      "thornflix"
      "jellyfin"
      "media server"
    ];
  }
  {
    id = "musicgrabber";
    name = "MusicGrabber";
    role = "Spotify playlist importer";
    host = "granite";
    inventoryHost = "granite";
    probeUrl = "https://musicgrabber.guildedthorn.arpa/";
    launchUrl = "https://musicgrabber.guildedthorn.arpa/";
    icon = "mdi:music-download";
    aliases = [
      "music grabber"
      "musicgrabber"
      "spotify playlists"
      "music downloads"
    ];
  }
  {
    id = "livesports";
    name = "Live Sports";
    role = "Nuvio live sports addon";
    host = "granite";
    inventoryHost = "granite";
    probeUrl = "https://livesports.guildedthorn.arpa/manifest.json";
    launchUrl = "https://livesports.guildedthorn.arpa/configure";
    icon = "mdi:sports";
    aliases = [
      "live sports"
      "livesports"
      "nuvio"
      "stremio"
      "sports addon"
    ];
  }
  {
    id = "wiki";
    name = "Wikipedia";
    role = "Offline Wikipedia (Kiwix ZIM on Granite)";
    host = "mitm";
    inventoryHost = "mitm";
    probeUrl = "https://wiki.guildedthorn.arpa/";
    launchUrl = "https://wiki.guildedthorn.arpa/";
    icon = "mdi:books";
    aliases = [
      "wiki"
      "wikipedia"
      "kiwix"
      "offline encyclopedia"
      "reference"
    ];
  }
  {
    id = "owncast";
    name = "Owncast";
    role = "Self-hosted live streaming";
    host = "websites";
    inventoryHost = "websites";
    probeUrl = "https://owncast.guildedthorn.arpa/api/status";
    launchUrl = "https://owncast.guildedthorn.arpa/";
    icon = "mdi:broadcast";
    aliases = [
      "owncast"
      "live stream"
      "live streaming"
      "broadcast"
    ];
  }
  {
    id = "icecast";
    name = "Icecast";
    role = "Audio streaming";
    host = "websites";
    inventoryHost = "websites";
    probeUrl = "https://icecast.guildedthorn.arpa/status-json.xsl";
    launchUrl = "https://icecast.guildedthorn.arpa/";
    icon = "mdi:audio-variant";
    aliases = [
      "icecast"
      "radio"
      "audio stream"
      "audio streaming"
      "streaming"
    ];
  }
  {
    id = "loom";
    name = "Loom";
    role = "n8n automation";
    host = "loom";
    inventoryHost = "loom";
    probeUrl = "https://loom.guildedthorn.arpa/healthz";
    launchUrl = "https://loom.guildedthorn.arpa/home/workflows";
    icon = "mdi:transit-connection-variant";
    aliases = [
      "loom"
      "n eight n"
      "n8n"
      "automation"
      "workflows"
    ];
  }
  {
    id = "proxmox";
    name = "Proxmox";
    role = "Virtualization cluster";
    host = "mac";
    inventoryHost = "mac";
    probeUrl = "https://proxmox.guildedthorn.arpa:8006/";
    launchUrl = "https://proxmox.guildedthorn.arpa:8006/";
    icon = "mdi:server";
    aliases = [
      "proxmox"
      "hypervisor"
      "virtual machines"
      "mac"
    ];
  }
  {
    id = "oracle";
    name = "Oracle";
    role = "OpenCTI threat intelligence";
    host = "oracle";
    inventoryHost = "oracle";
    probeUrl = "https://oracle.guildedthorn.arpa/";
    launchUrl = "https://oracle.guildedthorn.arpa/";
    icon = "mdi:database-search-outline";
    aliases = [
      "oracle"
      "open c t i"
      "opencti"
      "threat intelligence"
    ];
  }
  {
    id = "pixie";
    name = "Pixie";
    role = "Network boot and provisioning";
    host = "pixie";
    inventoryHost = "pixie";
    probeUrl = "http://172.16.25.53/boot.ipxe";
    launchUrl = "http://pixie.guildedthorn.arpa/boot.ipxe";
    icon = "mdi:lan-connect";
    aliases = [
      "pixie"
      "network boot"
      "netboot"
      "provisioning"
      "p x e"
      "pxe"
    ];
  }
  {
    id = "sieve";
    name = "Sieve";
    role = "Greenbone vulnerability scanner";
    host = "sieve";
    inventoryHost = "sieve";
    probeUrl = "https://sieve.guildedthorn.arpa/";
    launchUrl = "https://sieve.guildedthorn.arpa/";
    icon = "mdi:shield-search";
    aliases = [
      "sieve"
      "greenbone"
      "vulnerability scanner"
      "vulnerability management"
    ];
  }
  {
    id = "soc";
    name = "SOC";
    role = "Grafana security operations";
    host = "soc";
    inventoryHost = "soc";
    probeUrl = "https://soc.guildedthorn.arpa:3000/api/health";
    launchUrl = "https://soc.guildedthorn.arpa:3000/";
    icon = "mdi:shield-home-outline";
    aliases = [
      "soc"
      "security operations"
      "grafana"
      "siem"
    ];
  }
  {
    id = "guildedthorn";
    name = "GuildedThorn.com";
    role = "Public website";
    host = "websites";
    inventoryHost = "websites";
    probeUrl = "https://guildedthorn.com/";
    launchUrl = "https://guildedthorn.com/";
    icon = "mdi:web";
    aliases = [
      "guilded thorn"
      "guildedthorn dot com"
      "public website"
      "website"
      "websites"
    ];
  }
  {
    id = "seaweedfs";
    name = "SeaweedFS";
    role = "S3 object storage";
    host = "granite";
    inventoryHost = "granite";
    probeUrl = "https://truenas.guildedthorn.arpa:30304/";
    launchUrl = "";
    icon = "mdi:database-cog-outline";
    aliases = [
      "seaweed f s"
      "seaweedfs"
      "s three"
      "s3"
      "object storage"
    ];
  }
  {
    id = "loki";
    name = "Loki";
    role = "Central log aggregation";
    host = "soc";
    inventoryHost = "soc";
    probeUrl = "http://127.0.0.1:3101/ready";
    launchUrl = "https://soc.guildedthorn.arpa:3000/explore";
    icon = "mdi:text-search";
    aliases = [
      "loki"
      "logs"
      "log service"
      "log aggregation"
    ];
  }
  {
    id = "prometheus";
    name = "Prometheus";
    role = "Metrics and alerting";
    host = "soc";
    inventoryHost = "soc";
    probeUrl = "http://127.0.0.1:9091/-/ready";
    launchUrl = "https://soc.guildedthorn.arpa:3000/d/service-health";
    icon = "mdi:chart-timeline-variant-shimmer";
    aliases = [
      "prometheus"
      "metrics"
      "monitoring"
      "alerting"
    ];
  }
]
