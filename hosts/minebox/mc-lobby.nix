{
  thorn.mc-lobby.enable = true;
  thorn.mc-lobby.environment = "prod";
  # Offline-mode testing while the premium account E2E is pending: the proxy
  # accepts offline-auth clients; backends whitelist by UUID, so the offline
  # UUID (md5 "OfflinePlayer:GuildedThorn") is whitelisted alongside the real
  # one. Drop the offline entry when velocityOnlineMode flips back on.
  thorn.mc-lobby.velocityOnlineMode = false;
  thorn.mc-lobby.whitelist = [
    {
      name = "GuildedThorn";
      uuid = "9381854f-3bfc-4fda-9734-0646e021492d";
    }
    {
      name = "GuildedThorn";
      uuid = "f9ce1539-785a-359c-902e-e3cba57956aa";
    }
  ];
  thorn.mc-lobby.ops = [
    {
      name = "GuildedThorn";
      uuid = "9381854f-3bfc-4fda-9734-0646e021492d";
    }
  ];

  # Read-only reposilite creds for baking prod plugin pins at image build time
  # (LAN-only repo; sops later). Pins are timestamped snapshots published by
  # Hydra on green; bump value+sha256 to roll new images.
  thorn.mc-lobby.reposilitePassword = "sOBcWCXP+EW4qW90zsrzVLc7P/gArWZeqXYDinuigOV0+2eabbh0yA4JswmUp4N0";
  thorn.mc-lobby.pluginPins = {
    aethralis-lobby = {
      value = "0.1.0-20261224.061658-3";
      sha256 = "3818c6ef9556a6b2d5b9e3c961b287f7837ee630a1cc83ab6c8f7be5a7b941e5";
    };
    aethralis-velocity = {
      value = "0.1.0-20261224.061911-4";
      sha256 = "048e4d441f61c3aa9295018f98e0b6955343b35897b1aac5f6c3b5505a9c5fe6";
    };
  };
}
