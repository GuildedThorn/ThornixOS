{ pkgs, ... }:
{
  home = {
    stateVersion = "26.11";
  };

  thorn.desktop.hyprland.enable = true;
  thorn.desktop.rice.enable = true;
  thorn.programs.nixcord.enable = true;
  thorn.programs.ghostty.enable = true;
  thorn.programs.firefox.enable = true;
  thorn.programs.firefox.glanceHomepage = true;
  thorn.programs.claude-code.enable = true;

  wayland.windowManager.hyprland.settings = {
    monitor = [
      {
        # Broksonic (ORION) panel, left.
        output = "DP-2";
        mode = "1920x1080@60.00";
        position = "0x0";
        scale = "1.0";
      }
      {
        # HP Slate 21 Pro, directly right of the Broksonic.
        output = "DP-1";
        mode = "1920x1080@60.00";
        position = "1920x0";
        scale = "1.0";
      }
      # Headless output for the capture card preview (thorn.captureCard). No
      # display is attached, so the preview window is shareable but invisible.
      # It is created at session start by elgato-capture-preview.service. The
      # physical outputs end at x=3840, and the 200px gap keeps the pointer and
      # window drags from ever crossing onto this output.
      {
        output = "CAPTURE-OUT";
        mode = "1920x1080@60.0";
        position = "4040x0";
        scale = "1.0";
      }
    ];

    # Pin the headless output to its own workspace so no workspace bind,
    # window placement or focus change can land on it by accident.
    workspace_rule = [
      {
        workspace = "9";
        monitor = "CAPTURE-OUT";
        default = true;
      }
    ];
  };
}
