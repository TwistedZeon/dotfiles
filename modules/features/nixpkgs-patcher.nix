{
  ...
}:
{
  flake.nixosModules.nixpkgs-patcher =
    {
      pkgs,
      ...
    }:
    {
      nixpkgs-patcher = {
        enable = true;

        settings.patches = [
          (pkgs.writeText "handbrake-remove-obsolete-ffmpeg.patch" ''
            diff --git a/pkgs/by-name/ha/handbrake/package.nix b/pkgs/by-name/ha/handbrake/package.nix
            --- a/pkgs/by-name/ha/handbrake/package.nix
            +++ b/pkgs/by-name/ha/handbrake/package.nix
            @@ -150,2 +150 @@
            -      "''${src}/contrib/ffmpeg/A26-avformat-movenc-fix-mov_create_dvd_sub_decoder_speci.patch"
                 ];
          '')
          (pkgs.fetchurl {
            name = "handbrake-1.12.0.patch";
            url = "https://github.com/NixOS/nixpkgs/compare/nixos-unstable...pull/608525/head.diff";
            hash = "sha256-K2D+uAWArzpgX5gm7FCzFsX1I9+4KyChkZgP0o473a8=";
          })
        ];
      };
    };
}
