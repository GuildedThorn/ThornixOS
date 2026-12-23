{ config, inputs, ... }:
let
  homeManagerThorn = config.homeManager.modules.thorn;
  fleet = import ../../hosts/inventory.nix;
  rice = import ../../lib/rice.nix;
in
{
  nixos.modules.thorn-system =
    {
      config,
      lib,
      ...
    }:
    let
      hostName = config.networking.hostName;
      host = fleet.${hostName} or null;
      deployment = if host == null then { enable = false; } else host.deployment;
    in
    {
      assertions = [
        {
          assertion = host != null;
          message = "${hostName} is missing from hosts/inventory.nix";
        }
      ];

      time.timeZone = "America/Chicago";

      i18n.defaultLocale = "en_US.UTF-8";
      i18n.extraLocaleSettings = {
        LC_ADDRESS = "en_US.UTF-8";
        LC_IDENTIFICATION = "en_US.UTF-8";
        LC_MEASUREMENT = "en_US.UTF-8";
        LC_MONETARY = "en_US.UTF-8";
        LC_NAME = "en_US.UTF-8";
        LC_NUMERIC = "en_US.UTF-8";
        LC_PAPER = "en_US.UTF-8";
        LC_TELEPHONE = "en_US.UTF-8";
        LC_TIME = "en_US.UTF-8";
      };

      security.pki.certificates = [
        (builtins.readFile "${inputs.self}/certs/ThornCloud_CA.crt")
      ];

      services.comin = lib.mkIf deployment.enable {
        enable = true;
        desktop.enable = host.class == "workstation" || host.class == "laptop";
        remotes = [
          {
            name = "origin";
            url = "https://github.com/GuildedThorn/ThornixOS.git";
            # Hydra proves the complete fleet before advancing this pointer.
            branches.main.name = deployment.branch;
          }
        ];
      };
    };

  nixos.modules.thorn-admin =
    { pkgs, ... }:
    {
      users.users.thorn = {
        isNormalUser = true;
        shell = pkgs.zsh;
        extraGroups = [
          "wheel"
          "xen"
          "kvm"
          "media"
          "audio"
        ];
        packages = with pkgs; [
          tree
          btop
          gtop
        ];
      };

      # `media` is the group granite's *arr stack and Jellyfin own the media
      # pool with. NFSv4 with AUTH_SYS carries numeric GIDs only, so every host
      # must resolve the name to granite's number to read `/platter/media`
      # (`2770 root:media`). Pin it rather than let each host allocate its own.
      users.groups.media.gid = 989;

      programs.zsh.enable = true;

      environment.systemPackages = with pkgs; [
        tree-sitter
        wget
        cifs-utils
        nfs-utils
        usbutils
        p7zip
        unzip
        nmap
        bind
        coreutils
        findutils
        diffutils
        gnumake
      ];
    };

  nixos.modules.thorn-user =
    { pkgs, ... }:
    {
      home-manager.users.thorn = homeManagerThorn;

      security.pam.services.login.enableGnomeKeyring = true;

      environment.systemPackages = with pkgs; [
        gvfs
        samba
        openvpn
        fuse
        ripdrag
        pcsc-tools
        glibc
        wev
      ];

      users.users.thorn.extraGroups = [
        "networkmanager"
        "corectrl"
        "input"
      ];

      users.users.thorn.packages = with pkgs; [ mpv ];

      # Client authentication is independent from whether this host accepts
      # inbound SSH connections.
      programs.ssh.startAgent = true;

      fonts = {
        enableDefaultPackages = true;

        packages = with pkgs; [
          geist-font
          noto-fonts-color-emoji

          nerd-fonts.geist-mono
        ];

        fontconfig = {
          enable = true;

          defaultFonts = {
            sansSerif = [ "Geist" ];
            serif = [ "Geist" ];
            monospace = [ "GeistMono Nerd Font" ];
            emoji = [ "Noto Color Emoji" ];
          };

          # Optional but usually nice
          hinting = {
            enable = true;
            style = "slight";
          };

          subpixel = {
            rgba = "rgb";
            lcdfilter = "default";
          };
        };
      };

      stylix = {
        enable = true;
        base16Scheme = "${inputs.self}/assets/catppuccin-mocha.yaml";
        cursor = {
          inherit (rice.cursor) name size;
          package = pkgs.catppuccin-cursors.mochaMauve;
        };
        fonts = {
          sansSerif = {
            package = pkgs.geist-font;
            name = rice.fonts.sans;
          };
          serif = {
            package = pkgs.geist-font;
            name = rice.fonts.sans;
          };
          monospace = {
            package = pkgs.nerd-fonts.geist-mono;
            name = rice.fonts.mono;
          };
          emoji = {
            package = pkgs.noto-fonts-color-emoji;
            name = "Noto Color Emoji";
          };
        };
      };

      boot = {
        # Enable "Silent boot"
        consoleLogLevel = 3;
        kernelParams = [
          "quiet"
          "udev.log_level=3"
          "systemd.show_status=auto"
        ];
        # Hide the OS choice for bootloaders.
        # It's still possible to open the bootloader list by pressing any key
        # It will just not appear on screen unless a key is pressed
        loader.timeout = 0;
      };
    };
}
