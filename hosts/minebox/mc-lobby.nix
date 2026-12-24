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
      value = "0.1.0-20261224.092851-5";
      sha256 = "a466dd120a42dfbf12ac57675c8419ef0dcb1bafea123a266938f02f803d685f";
    };
  };

  # Via stack on the Paper backend: Velocity forwards the CLIENT's protocol
  # version to backends (VelocityServerConnection.startHandshake), so Paper
  # 26.3 rejects anything below 777 — including the 26.1 E2E bot. ViaVersion +
  # ViaBackwards bridge 775..777 on the backend leg (and let real older
  # clients join). 5.13.2 supports protocols 770-779.
  thorn.mc-lobby.extraPluginPins = {
    viaversion = {
      url = "https://github.com/ViaVersion/ViaVersion/releases/download/5.13.2/ViaVersion-5.13.2.jar";
      sha256 = "89272f936bc2248a0329a35962f1d8ef56ce0fb4f1bab203ecb6145502f4dc00";
    };
    viabackwards = {
      url = "https://github.com/ViaVersion/ViaBackwards/releases/download/5.13.2/ViaBackwards-5.13.2.jar";
      sha256 = "5fa205c1fc9d2c87553bae9ef6f97a1519f4c17c71b5438ae58a46ac0e600dc0";
    };
  };
}
