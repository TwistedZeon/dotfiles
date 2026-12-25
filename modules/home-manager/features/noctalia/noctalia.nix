{
  ...
}:
{
  flake.homeModules.noctalia =
    {
      ...
    }:
    {
      programs.noctalia = {
        enable = true;
        settings = ./noctalia-config.toml;
      };

      home.file = {
        ".config/noctalia/palettes/MyPalette.json".source =
          ./zeon-palette.json;

        ".config/noctalia/templates/feishin.css".source =
          ./templates/feishin.css;

        ".config/noctalia/templates/thunderbird.css".source =
          ./templates/thunderbird.css;

        ".config/noctalia/templates/thunderbird-apply.sh" = {
          source = ./templates/thunderbird-apply.sh;
          executable = true;
        };

        ".config/noctalia/templates.toml".source =
          ./templates.toml;
      };
    };
}
