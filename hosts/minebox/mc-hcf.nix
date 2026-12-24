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
}
