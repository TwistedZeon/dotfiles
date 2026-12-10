
{
  ...
}:
{
  flake.homeModules.umbriel =
    {
      ...
    }:
    {
      programs.umbriel = {
        enable = true;
        settings = {
          general = {
            autostart = [
              "noctalia"
              "thunderbird"
              "sleep 5s && vesktop"
              "sleep 2s && steam"
            ];
            show_cheatsheet = false;
            xwayland = true;
            xwayland_native_resolution = false;
            xwayland_xsettings = true;
          };

          # Layout & Appearance
          layout = {
            gap = 0;
            scrolling = {
              default_extent_fraction = 0.5; # Not sure if I need this yet
              center_underfull_strip = false;
            };
          };

          appearance = {
            border_width = 1;
            outer_border_width = 0;
            corner_radius = 0;
            blur = {
              enabled = true;
              optimized = true;
              passes = 3;
              radius = 3;
              noise = 0.02;
              saturation = 1.5;
            };
          };

          colors = {
            background = "#181211FF";
            text_primary = "#FFFFFFFF";
            text_muted = "#B0A5A2FF";

            accent_primary = "#DB4343FF";
            accent_secondary = "#DEB764FF";

            warning = "#DEB764FF";
            error = "#9B0000FF";

            insert_hint = "#DB434380";
            backdrop = "#181211FF";
            shadow = "#000000A0";

            border = {
              focused = "#DB4343FF";
              unfocused = "#505050FF";
              outer = "#181211FF";
            };

            overview = {
              background_tint = "#181211B0";
              workspace_background = "#181211DD";
              badge = "#DB4343FF";
            };
          };

          # Keyboard & Mouse
          input.keyboard = {
            layout = "us";
            numlock_toggle = true;
          };

          input.mouse = {
            accel_profile = "flat";
          };

          input.cursor = {
            theme = "Posy_Cursor";
          };

          input.focus = {
            follows_mouse = "sloppy";
          };

          # Outputs
          output.DP-1 = {
            mode = "1920x1080@143.980";
            position = [ 0 0 ];
            scale = 1.0;
            workspaces = "dynamic";
            vrr = "disabled";
          };

          output.HDMI-A-1 = {
            mode = "1440x900@74.984";
            position = [ 1920 50 ];
            scale = 1.0;
          };

          # Named Workspaces
          workspace = [
            {
              name = "Chat";
              home_output = "DP-1";
            }
            {
              name = "Gaming";
              home_output = "DP-1";
            }
            {
              name = "Main";
              home_output = "DP-1";
            }
          ];

          # Keybinds
          keybinds = {
            "Mod+Return" = "spawn ghostty";
            "Mod+E" = "spawn luciole";
            "Mod+O" = "overview-toggle";
            "Mod+Q" = "window-close";
            "Mod+S" = "spawn noctalia msg panel-toggle launcher";
            "Mod+Ctrl+V" = "spawn noctalia msg panel-toggle clipboard";
            "Mod+Shift+S" = "spawn noctalia msg screenshot-region";
            "Mod+Ctrl+S" = "spawn noctalia msg screenshot-fullscreen";
            "Mod+Shift+Q" = "spawn noctalia msg panel-toggle session";
            "Mod+Shift+R" = "spawn noctalia msg plugin noctalia/screen_recorder:service all toggle focused";

            # Media Keys
            "XF86AudioRaiseVolume" = "spawn noctalia msg volume-up";
            "XF86AudioLowerVolume" = "spawn noctalia msg volume-down";
            "XF86AudioMute" = "spawn noctalia msg volume-mute";
            "XF86AudioMicMute" = "spawn noctalia msg mic-mute";
            "XF86AudioNext" = "spawn noctalia msg media next";
            "XF86AudioPrev" = "spawn noctalia msg media previous";
            "XF86AudioPlay" = "spawn noctalia msg media toggle";
            "XF86AudioPause" = "spawn noctalia msg media toggle";

            # Workspace Switching
            "Alt+Tab" = "spawn noctalia msg window-switcher hold";

            "Mod+Left" = "column-move-left";
            "Mod+Right" = "column-move-right";

            "Mod+WheelDown" = "workspace-next";
            "Mod+WheelUp" = "workspace-previous";
            "Mod+Ctrl+WheelDown" = "column-move-to-workspace-next";
            "Mod+Ctrl+WheelUp" = "column-move-to-workspace-previous";
            "Mod+Shift+WheelDown" = "window-focus-right";
            "Mod+Shift+WheelUp" = "window-focus-left";
            "Mod+Ctrl+Shift+WheelDown" = "column-move-right";
            "Mod+Ctrl+Shift+WheelUp" = "column-move-left";

            # Numbered Workspace Switching (Current Monitor)
            "Mod+1" = "workspace-switch --index 1";
            "Mod+2" = "workspace-switch --index 2";
            "Mod+3" = "workspace-switch --index 3";
            "Mod+4" = "workspace-switch --index 4";
            "Mod+5" = "workspace-switch --index 5";
            "Mod+6" = "workspace-switch --index 6";
            "Mod+7" = "workspace-switch --index 7";
            "Mod+8" = "workspace-switch --index 8";
            "Mod+9" = "workspace-switch --index 9";

            # Move Windows to Numbered Workspaces (Current Monitor)
            "Mod+CTRL+1" = "window-move-to-workspace --index 1";
            "Mod+CTRL+2" = "window-move-to-workspace --index 2";
            "Mod+CTRL+3" = "window-move-to-workspace --index 3";
            "Mod+CTRL+4" = "window-move-to-workspace --index 4";
            "Mod+CTRL+5" = "window-move-to-workspace --index 5";
            "Mod+CTRL+6" = "window-move-to-workspace --index 6";
            "Mod+CTRL+7" = "window-move-to-workspace --index 7";
            "Mod+CTRL+8" = "window-move-to-workspace --index 8";
            "Mod+CTRL+9" = "window-move-to-workspace --index 9";

            # Layout Controls
            "Mod+Ctrl+F" = "window-toggle-maximize";
            "Mod+C" = "column-center";
            "Mod+Minus" = "window-modify-primary-extent -0.1";
            "Mod+Equal" = "window-modify-primary-extent 0.1";
            "Mod+Shift+Minus" = "window-modify-secondary-extent -0.1";
            "Mod+Shift+Equal" = "window-modify-secondary-extent 0.1";

            # Modes
            "Mod+T" = "window-toggle-floating";
            "Mod+F" = "window-toggle-fullscreen";
          };

          # Layer Rules
          layer_rule = [
            {
              match.namespace = ''^noctalia-(bar-[^"]+|notification|dock|panel|attached-panel|osd|desktop-widget-[^"]*)$'';
              blur = true;
              blur_ignore_alpha = 0.5;
              blur_popups = true;
            }
          ];

          # Window Rules
          window_rule = [
            # Automatically fill the workspace when only one tiled column remains
            {
              match.is_alone = true;
              default_maximize = true;
            }

            # Chat
            {
              match.app_id = "thunderbird";
              default_maximize = true;
              default_workspace = "Chat";
              default_scrolling_column_order = 1;
            }
            {
              match.app_id = "vesktop";
              default_maximize = true;
              default_workspace = "Chat";
              default_scrolling_column_order = 2;
            }
            {
              match.app_id = "mumble";
              default_maximize = true;
              default_workspace = "Chat";
              default_scrolling_column_order = 3;
            }
            {
              match.app_id = "mumble";
              match.title = "Mumble Server Connect";
              default_maximize = false;
              default_workspace = "Chat";
            }

            # Gaming
            {
              match.content_type = "game";
              vrr = "always";
              default_floating = false;
              confine_pointer = true;
            }
            {
              match.xdg_tag = "proton-game";
              vrr = "always";
              default_floating = false;
              confine_pointer = true;
            }
            {
              match.app_id = "steam_app.*";
              vrr = "always";
              default_floating = false;
              confine_pointer = true;
            }
            {
              match.app_id = "steam";
              default_maximize = true;
              default_workspace = "Gaming";
              default_scrolling_column_order = 1;
            }
            {
              match.app_id = "steam";
              match.title = "Friends List";
              default_workspace = "Gaming";
              default_maximize = false;
              default_scrolling_extent = 0.25;
            }
            {
              match.app_id = "io.github.Faugus.faugus-launcher";
              default_maximize = true;
              default_workspace = "Gaming";
              default_scrolling_column_order = 2;
            }
            {
              match.title = "^PlayOnline Viewer Ver[.][0-9]+[.][0-9]+[.][0-9]+[a-z]? - \\[Ashita - [0-9]+[.][0-9]+[.][0-9]+[.][0-9]+\\]$";
              default_workspace = "Gaming";
              default_maximize = false;
              default_floating = true;
              default_floating_size_px = {
                width = 640;
                height = 480;
              };
            }
            {
              match.app_id = "org.prismlauncher.PrismLauncher";
              default_workspace = "Gaming";
            }
            {
              match.app_id = "heroic";
              default_maximize = true;
              default_workspace = "Gaming";
            }
            {
              match.app_id = "scummvm";
              default_maximize = true;
              default_workspace = "Gaming";
            }
            {
              match.app_id = "PPSSPPSDL";
              default_maximize = true;
              default_workspace = "Gaming";
            }

            # Main
            {
              match.app_id = "firefox";
              default_maximize = true;
              default_workspace = "Main";
              default_scrolling_column_order = 1;
            }
            {
              match.title = "^(Picture-in-Picture|Picture in picture)$";
              default_pinned = true;
              default_floating = true;
              default_maximize = false;
              default_floating_size_px = {
                width = 480;
                height = 270;
              };
              default_position = {
                x = 32;
                y = 32;
                anchor = "top_right";
              };
            }

            # Other
            {
              match.app_id = "^com.mitchellh.ghostty$";
              blur = true;
              blur_optimized = true;
            }
            {
              match.app_id = "dev.zed.Zed";
              default_maximize = true;
            }
            {
              match.app_id = "winboat";
              default_maximize = true;
            }
            {
              match.app_id = "ps5upload-desktop";
              default_maximize = true;
            }
            {
              match.app_id = "tv.plex.Plex";
              default_maximize = true;
            }
          ];
        };
      };
    };
}
