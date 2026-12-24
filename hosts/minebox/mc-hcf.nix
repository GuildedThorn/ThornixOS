{
  thorn.mc-hcf.enable = true;
  thorn.mc-hcf.environment = "prod";
  # Offline-mode UUID entry mirrors mc-lobby (backends match by UUID); drop
  # it when velocityOnlineMode flips back on.
  thorn.mc-hcf.whitelist = [
    {
      name = "GuildedThorn";
      uuid = "9381854f-3bfc-4fda-9734-0646e021492d";
    }
    {
      name = "GuildedThorn";
      uuid = "f9ce1539-785a-359c-902e-e3cba57956aa";
    }
  ];
  thorn.mc-hcf.ops = [
    {
      name = "GuildedThorn";
      uuid = "9381854f-3bfc-4fda-9734-0646e021492d";
    }
  ];

  # Read-only reposilite creds for baking the prod plugin pin at image build
  # time (LAN-only repo; sops later).
  thorn.mc-hcf.reposilitePassword = "sOBcWCXP+EW4qW90zsrzVLc7P/gArWZeqXYDinuigOV0+2eabbh0yA4JswmUp4N0";
  thorn.mc-hcf.pluginPins = {
    aethralis-hcf = {
      value = "0.1.0-20261224.061646-10";
      sha256 = "30cc6ce1e72d3b318e9a2f5e4ced67368d5e20c9d029c57fb41c11dea1cc33c3";
    };
  };

  # Via stack mirrors mc-lobby: Velocity forwards the client's protocol to
  # this backend too, so it must bridge older clients (see mc-lobby.nix).
  thorn.mc-hcf.extraPluginPins = {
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
