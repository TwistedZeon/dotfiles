{
  inputs,
  ...
}:
{
  flake.nixosModules.noctalia-greeter =
    {
      pkgs,
      ...
    }:
    {
      imports = [
        inputs.noctalia-greeter.nixosModules.default
      ];

      services.displayManager.noctalia-greeter = {
        enable = true;

        greeter-args = "";

        # Allow Zeon to sync appearance without Polkit prompts.
        passwordless-sync-users = [
          "zeon"
        ];

        settings = {
          cursor = {
            theme = "Posy_Cursor";
            size = 24;
            path = "${pkgs.posy-cursors}/share/icons";
          };

          keyboard = {
            layout = "us";
            numlock = true;
          };
        };
      };
    };
}
