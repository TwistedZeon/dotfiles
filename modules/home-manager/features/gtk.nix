{
  ...
}:
{
  flake.homeModules.gtk =
    {
      pkgs,
      ...
    }:
    {
      # Install the GTK theme used by Noctalia.
      # Noctalia selects the light/dark variant automatically.
      home.packages = [
        pkgs.adw-gtk3
      ];

      gtk = {
        enable = true;

        # Let Noctalia manage the actual GTK theme.
        theme = null;

        # Preserve your existing icon theme.
        iconTheme = {
          name = "Papirus-Dark";
          package = pkgs.papirus-icon-theme;
        };

        # Let Noctalia manage GTK4 colours as well.
        # Avoid Home Manager injecting a separate GTK4 theme.
        gtk4.theme = null;
      };
    };
}
