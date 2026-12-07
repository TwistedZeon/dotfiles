{
  ...
}:
{
  flake.homeModules.firefox = {
    programs.firefox = {
      enable = true;

      configPath = ".config/mozilla/firefox";

      profiles.default = {
        id = 0;
        isDefault = true;

        settings = {
          "toolkit.legacyUserProfileCustomizations.stylesheets" = true;
          "sidebar.revamp" = false;
          "browser.startup.homepage" = "http://192.168.0.170:7575/";
          "browser.download.autohideButton" = false;
        };

        userChrome = builtins.readFile ./userChrome.css;
      };
    };
  };
}
