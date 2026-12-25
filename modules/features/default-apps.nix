{
  ...
}:
{
  flake.nixosModules.defaults =
    {
      ...
    }:
    {
      xdg.mime.defaultApplications = {
        "application/pdf" = "zen-beta.desktop";
        "x-scheme-handler/http" = "zen-beta.desktop";
        "x-scheme-handler/https" = "zen-beta.desktop";
        "x-scheme-handler/about" = "zen-beta.desktop";
        "x-scheme-handler/unknown" = "zen-beta.desktop";
        "x-scheme-handler/mailto" = "thunderbird.desktop";
        "text/html" = "zen-beta.desktop";
        "application/x-extension-htm" = "zen-beta.desktop";
        "application/x-extension-html" = "zen-beta.desktop";
        "application/x-extension-shtml" = "zen-beta.desktop";
        "application/xhtml+xml" = "zen-beta.desktop";
        "application/x-extension-xhtml" = "zen-beta.desktop";
        "application/x-extension-xht" = "zen-beta.desktop";
        "video/*" = "mpv.desktop";
        "image/*" = "com.interversehq.qView.desktop";
        "inode/directory" = "dev.noctalia.luciole.desktop";
      };
    };
}
