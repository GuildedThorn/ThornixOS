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
    # Load-test bots (offline UUIDs) for multi-bot autoscale stress testing.
    # Drop when the stress harness is retired.
    {
      name = "Thorn00";
      uuid = "f7419793-fe71-3521-a59c-28df5e153156";
    }
    {
      name = "Thorn01";
      uuid = "363218fc-240f-309c-81a0-c78cbd30a508";
    }
    {
      name = "Thorn02";
      uuid = "5f203d13-c812-3b27-8920-635a2602d5a6";
    }
    {
      name = "Thorn03";
      uuid = "f1e5b22c-1ce6-31e5-a2cd-f1c8a668d22f";
    }
    {
      name = "Thorn04";
      uuid = "ce82658c-b9b3-3d2c-a56d-643746c7390b";
    }
    {
      name = "Thorn05";
      uuid = "e5a4666e-433a-3c73-af8d-9d3abe00af16";
    }
    {
      name = "Thorn06";
      uuid = "15ad9c22-5c76-32c9-b0e1-6765e4c44040";
    }
    {
      name = "Thorn07";
      uuid = "1262d106-9d14-33eb-b3d2-c8b46a5eac27";
    }
    {
      name = "Thorn08";
      uuid = "b448ba3c-582d-33ba-bee8-82d47d60ab14";
    }
    {
      name = "Thorn09";
      uuid = "ff22cbef-08b3-336d-8d0e-637e3163fdb0";
    }
    {
      name = "Thorn10";
      uuid = "a4f54afc-828a-3feb-8a4e-a8f45db89b8a";
    }
    {
      name = "Thorn11";
      uuid = "a1afae57-ef72-3cd3-b8dd-a1bd2ac7b52c";
    }
    {
      name = "Thorn12";
      uuid = "de90d314-d1d9-344a-aafb-23bc7ba9a10b";
    }
    {
      name = "Thorn13";
      uuid = "93cadc47-30b4-3ffc-a984-63321de516f8";
    }
    {
      name = "Thorn14";
      uuid = "9306af29-d473-32dc-af0c-747f15786cc1";
    }
    {
      name = "Thorn15";
      uuid = "ad9e321b-0dd0-3243-b0ea-eaa5fef59b16";
    }
    {
      name = "Thorn16";
      uuid = "7fc4c445-ed4e-300a-a86d-02122e3b61f1";
    }
    {
      name = "Thorn17";
      uuid = "90730ab5-a0ea-31ce-9267-9452d1a6dcee";
    }
    {
      name = "Thorn18";
      uuid = "25d539eb-3107-3045-ad22-6d550bf06a73";
    }
    {
      name = "Thorn19";
      uuid = "b0658403-b8a4-3307-875b-99df7bf0f869";
    }
    {
      name = "Thorn20";
      uuid = "50e825e2-3d8f-3fb0-8680-c1c2ad5ebeca";
    }
    {
      name = "Thorn21";
      uuid = "3710942e-f103-3b16-a5bc-1162ea463c2d";
    }
    {
      name = "Thorn22";
      uuid = "ecc868c4-f2ce-39f3-be85-43a8efb52748";
    }
    {
      name = "Thorn23";
      uuid = "ea6433db-7923-361f-b40f-21d3bd9abd3c";
    }
    {
      name = "Thorn24";
      uuid = "25c13706-23ac-348a-99c1-d57e19a1b4e3";
    }
    {
      name = "Thorn25";
      uuid = "6dec93c2-579f-399b-b835-131be4b4e067";
    }
    {
      name = "Thorn26";
      uuid = "03ee9426-5f6f-3687-be7f-5c957892f16b";
    }
    {
      name = "Thorn27";
      uuid = "379f6853-add4-362f-be95-6e87866e7f35";
    }
    {
      name = "Thorn28";
      uuid = "0f39597e-fbc8-39ac-92e0-daa793c00127";
    }
    {
      name = "Thorn29";
      uuid = "0e574597-5dc0-377e-8de6-ba036fc3c196";
    }
    {
      name = "Thorn30";
      uuid = "7935366a-5aa9-3224-ac97-0fccdd43a581";
    }
    {
      name = "Thorn31";
      uuid = "b36a7c6a-f6b3-3d54-a8ac-5ba0f18cb901";
    }
    {
      name = "Thorn32";
      uuid = "356c2e0c-e62e-3714-9e39-60d01d1ef6ab";
    }
    {
      name = "Thorn33";
      uuid = "a05c225b-d776-368a-9976-840f5ce453e8";
    }
    {
      name = "Thorn34";
      uuid = "9633e3ea-7521-3159-9440-d7816f274874";
    }
    {
      name = "Thorn35";
      uuid = "725c56b1-0804-3187-be1c-050252ef188e";
    }
    {
      name = "Thorn36";
      uuid = "c33a1977-01f2-3ff3-b0c7-3cfa90075948";
    }
    {
      name = "Thorn37";
      uuid = "294d16f7-05ec-31f8-ab35-c1bb748b46cc";
    }
    {
      name = "Thorn38";
      uuid = "58bba1e3-6743-38f2-8b54-562c9c17aeba";
    }
    {
      name = "Thorn39";
      uuid = "0dbde13e-c28b-3803-8cb1-02ba9b7d8cbc";
    }
    {
      name = "Thorn40";
      uuid = "5ec7e893-65bf-3352-9ef0-82d0307c272b";
    }
    {
      name = "Thorn41";
      uuid = "2717b5b2-d38a-31d1-91c6-116c7f877b85";
    }
    {
      name = "Thorn42";
      uuid = "76823bda-aeb9-3243-a0e7-8d623b2862a8";
    }
    {
      name = "Thorn43";
      uuid = "58fbfde3-9770-3ed7-9443-0174391545a9";
    }
    {
      name = "Thorn44";
      uuid = "b3636080-b7ef-3207-9b03-54c281c80881";
    }
    {
      name = "Thorn45";
      uuid = "e4341dde-35e3-3961-be86-2cbfb3f60009";
    }
    {
      name = "Thorn46";
      uuid = "ac3a3a36-7ba5-3fcb-a46b-27c7146f12ce";
    }
    {
      name = "Thorn47";
      uuid = "9babe107-ef55-3bd7-9b70-9ed545ad2622";
    }
    {
      name = "Thorn48";
      uuid = "b2e81d6e-ae21-3d73-95a4-5dd52b7d35c4";
    }
    {
      name = "Thorn49";
      uuid = "23eac696-8493-3062-a2f6-c292d6a66b3a";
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
      value = "0.1.0-20261225.112751-6";
      sha256 = "17cad9514a3d473c1e50b83fa42d75c219c293a7fb87196b2c9e07d2a926cc49";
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
