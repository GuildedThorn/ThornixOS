{ inputs, ... }:
{
  homeManager.modules.thorn =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.thorn.programs.nixcord;
      rice = import ../../lib/rice.nix;
      inherit (rice) colors;
      hex = color: "#${color}";

      # Native Phoenix/Sunbird theme using the repo's Catppuccin Mocha palette.
      thornixTheme = pkgs.writeText "thornix.theme.css" ''
        /**
         * @name Thornix
         * @description Catppuccin Mocha theme matching ThornixOS rice.
         */
        .theme-dark,
        .theme-darker,
        .theme-midnight,
        .visual-refresh.theme-dark,
        .visual-refresh .theme-dark {
          --background-primary: ${hex colors.base};
          --background-secondary: ${hex colors.mantle};
          --background-secondary-alt: ${hex colors.crust};
          --background-tertiary: ${hex colors.crust};
          --background-accent: ${hex colors.surface0};
          --background-floating: ${hex colors.mantle};
          --background-mentioned: #${colors.mauve}14;
          --background-mentioned-hover: #${colors.mauve}1f;
          --background-modifier-hover: ${hex colors.surface0};
          --background-modifier-active: ${hex colors.surface1};
          --background-modifier-selected: ${hex colors.surface1};
          --background-modifier-accent: ${hex colors.surface0};
          --channeltextarea-background: ${hex colors.surface0};
          --modal-background: ${hex colors.base};
          --modal-footer-background: ${hex colors.mantle};
          --home-background: ${hex colors.base};

          --text-normal: ${hex colors.text};
          --text-muted: ${hex colors.subtext0};
          --text-link: ${hex colors.blue};
          --header-primary: ${hex colors.text};
          --header-secondary: ${hex colors.subtext1};
          --channels-default: ${hex colors.subtext0};

          --interactive-normal: ${hex colors.subtext1};
          --interactive-hover: ${hex colors.text};
          --interactive-active: ${hex colors.text};
          --interactive-muted: ${hex colors.overlay0};

          --brand-experiment: ${hex colors.mauve};
          --brand-experiment-560: ${hex colors.mauve};
          --control-brand-foreground: ${hex colors.mauve};

          --status-danger: ${hex colors.red};
          --status-positive: ${hex colors.green};
          --status-warning: ${hex colors.yellow};

          --scrollbar-auto-thumb: ${hex colors.surface2};
          --scrollbar-auto-track: ${hex colors.mantle};
          --scrollbar-thin-thumb: ${hex colors.surface2};
          --input-background: ${hex colors.surface0};
        }
      '';
    in
    {
      imports = [ inputs.nixcord.homeModules.nixcord ];

      options.thorn.programs.nixcord.enable =
        lib.mkEnableOption "Thorn's Nixcord Discord (Phoenix + Sunbird) configuration";

      config = lib.mkIf cfg.enable {
        nixpkgs.config.allowUnfreePackages = [ "discord-phoenix" ];

        programs.nixcord = {
          enable = true;
          discord.phoenix = {
            enable = true;
            clientMod = "sunbird";
            sunbird.themes.thornix.file = thornixTheme;
          };
          config.plugins.sunbird = {
            #callTimer.enable = true;
            #ctrlEnterSend.enable = true;
            desktop-themes = {
              enable = true;
              theme = "file:thornix.theme.css";
            };
          };
        };
      };
    };
}
