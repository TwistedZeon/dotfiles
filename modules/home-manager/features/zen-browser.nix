{
  ...
}:
{
  flake.homeModules.zen-browser = {
    programs.zen-browser = {
      enable = true;
      setAsDefaultBrowser = false;

      configPath = ".zen";

      profiles.default = {
        path = "636i2k57.Default Profile";
        isDefault = true;

        settings = {
          "zen.view.hide-window-controls" = false;
        };
      };
    };
  };
}
