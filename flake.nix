{
  description = "ThornixOS: NixOS, Home Manager, and OpenWrt fleet configuration";

  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.xz";

    # Project memory and planning engine (local-first, evidence-backed execution graph).
    ephemeris = {
      url = "github:GuildedThorn/Ephemeris";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Stable Raspberry Pi kernel is binary-cached for aarch64 and retains the
    # downstream Google Voice HAT drivers missing from mainline Linux.
    nixpkgs-rpi.url = "github:NixOS/nixpkgs/nixos-25.11";

    # Kernel-only pin for hosts whose hardware support has not caught up to
    # linuxPackages_latest. Nixpkgs deletes non-LTS kernel branches when they
    # reach upstream EOL (linux_7_2 now throws), so keep the last rev that still
    # ships 7.2.15 for granite (OpenZFS 2.4.4 supports Linux <= 7.2) and
    # viewfinder (sc0710 confirmed through 7.2). Do not follow this input from
    # the main nixpkgs; bumping it would remove linuxPackages_7_2 again.
    nixpkgs-kernel72.url = "github:NixOS/nixpkgs/f9a75f41be3a74eab55d3a7679d34ad6cc0da977";

    openwrt-imagebuilder = {
      url = "github:astro/nix-openwrt-imagebuilder";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    finix-src = {
      url = "github:finix-community/finix/9c5be65fb633085244922075df3eae16b053dbd7";
      flake = false;
    };

    jovian-nixos = {
      url = "github:Jovian-Experiments/Jovian-NixOS";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    import-tree.url = "github:vic/import-tree";

    flake-compat = {
      url = "github:NixOS/flake-compat";
      flake = false;
    };

    hermes = {
      url = "github:nousresearch/hermes-agent";
    };

    hyprland = {
      url = "github:hyprwm/Hyprland";

      # Without this, Hyprland (and xdg-desktop-portal-hyprland) build against
      # their own pinned nixpkgs' qtbase, which drifts from the qtbase used to
      # build the system's Qt style plugins (e.g. Kvantum). Loading a plugin
      # built against a different qtbase point release into a process linked
      # against another crashes on launch - this is what broke the
      # hyprland-share-picker screenshare dialog.
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hyprland-plugins = {
      url = "github:hyprwm/hyprland-plugins";
      inputs.hyprland.follows = "hyprland";
    };

    spicetify-nix.url = "github:Gerg-L/spicetify-nix";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hjem = {
      url = "github:feel-co/hjem";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    stylix = {
      url = "github:nix-community/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    comin = {
      url = "github:nlewo/comin";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixvim = {
      url = "github:nix-community/nixvim";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    lanzaboote = {
      url = "github:nix-community/lanzaboote";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    bootvine = {
      url = "git+https://codeberg.org/wvhulle/bootvine";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    files = {
      url = "github:mightyiam/files";
      # The pinned commit's flakeModules.default deliberately throws,
      # directing consumers to flake = false + a direct file import instead.
      flake = false;
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sc0710.url = "github:Nakildias/sc0710";

    yazi.url = "github:sxyazi/yazi";

    proxmox-nixos.url = "github:SaumonNet/proxmox-nixos";
    # proxmox-nixos hard-pins nixpkgs-stable and builds every pve* package
    # (and its glibc) from it, while system PAM modules come from the root
    # nixpkgs.  When the two glibc versions diverge, pvedaemon can no longer
    # dlopen pam_unix.so and web-UI login 401s.  This alias feeds
    # security.pam.package in modules/services/proxmox.nix.
    nixpkgs-stable.follows = "proxmox-nixos/nixpkgs-stable";

    scroll-flake = {
      url = "github:Diax170/scroll-flake";
      inputs.nixpkgs.follows = "nixpkgs"; # this assumes nixos unstable
    };
    awww.url = "git+https://codeberg.org/LGFae/awww";

    guildedthorn-com.url = "github:GuildedThorn/GuildedThorn.com";
    guildedthorn-bot.url = "github:GuildedThorn/ThornBot";

    nix-flatpak.url = "github:gmodena/nix-flatpak/";

    nixcord = {
      url = "github:4evy/nixcord";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Source locks for OpenCode's Python integrations. Their own uv.lock files
    # are exported during the Nix build, so both the top-level tools and every
    # transitive Python dependency stay reproducible.
    opencode-jcodemunch-src = {
      url = "github:jgravelle/jcodemunch-mcp/v1.108.279";
      flake = false;
    };

    opencode-serena-src = {
      url = "github:oraios/serena/v1.7.0";
      flake = false;
    };

    # Shared source for the FreeCAD addon and OpenCode's MCP bridge.
    opencode-freecad-mcp-src = {
      url = "github:neka-nat/freecad-mcp/0ff3dd380f0deb13677aff4d9a0c94fae326c44a";
      flake = false;
    };

    # Observe-only host audit stack (rpc/ipc/session daemons).
    audit-stack = {
      url = "github:GuildedThorn/audit-stack";
      flake = false;
    };

    # Source lock for OpenCode's Ghidra MCP bridge. Paired with the pinned
    # release wheel below; the extension itself is installed into the
    # per-user Ghidra profile (it must match the Ghidra build exactly).
    opencode-ghidra-mcp-src = {
      url = "github:bethington/ghidra-mcp/v7.0.0";
      flake = false;
    };
  };

  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}
