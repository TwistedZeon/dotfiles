{
  ...
}:
{
  flake.homeModules.zed = {
    programs.zed-editor = {
      enable = true;
      extensions = [
        "nix"
      ];

      userSettings = {
        theme = {
          mode = "system";
          dark = "Noctalia Dark";
          light = "Noctalia Light";
        };

        theme_overrides = {
          "Noctalia Light" = {
            # Modified filenames in the Project Panel.
            modified = "#713B36";

            # Git change indicators in the editor.
            "version_control.modified" = "#713B36";

            # Untracked and newly created files.
            created = "#76508A";

            syntax = {
              # Muted plum: booleans, numbers and constants.
              boolean = {
                color = "#76508A";
              };
              constant = {
                color = "#76508A";
              };
              "constant.builtin" = {
                color = "#76508A";
              };
              number = {
                color = "#76508A";
              };

              # Burnt copper: strings and literals.
              string = {
                color = "#A23A18";
              };
              "string.escape" = {
                color = "#A23A18";
              };
              "string.regex" = {
                color = "#A23A18";
              };
              "string.special" = {
                color = "#A23A18";
              };
              "string.special.symbol" = {
                color = "#A23A18";
              };
              "text.literal" = {
                color = "#A23A18";
              };

              # Dusty terracotta: keywords, brackets and types.
              constructor = {
                color = "#875047";
              };
              enum = {
                color = "#875047";
              };
              keyword = {
                color = "#875047";
              };
              "punctuation.bracket" = {
                color = "#875047";
              };
              "punctuation.special" = {
                color = "#875047";
              };
              tag = {
                color = "#875047";
              };
              type = {
                color = "#875047";
              };
              "type.builtin" = {
                color = "#875047";
              };
            };
          };
        };

        hour_format = "hour12";
        buffer_font_family = "JetBrainsMono Nerd Font";
        vim_mode = false;

        diagnostics = {
          inline = {
            enabled = true;
            min_column = 80;
          };
        };

        telemetry = {
          diagnostics = false;
          metrics = false;
        };

        lsp = {
          nix = {
            binary = {
              path_lookup = true;
            };
          };
          clangd = {
            binary.path_lookup = true;
          };
        };

        languages = {
          "Nix" = {
            language_servers = [ "nixd" ];
            external = {
              arguments = [
                "--quiet"
                "--"
              ];
              command = "nixfmt";
            };
          };

          "JSON" = {
            external = {
              arguments = [
                "format"
                "--stdin-file-path"
                "{buffer_path}"
              ];
              command = "biome";
            };
          };

          "C++" = {
            language_servers = [ "clangd" ];
          };

          "C" = {
            language_servers = [ "clangd" ];
          };
        };
      };
    };
  };
}
