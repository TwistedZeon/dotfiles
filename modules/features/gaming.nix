
{
  inputs,
  ...
}:
{
  flake.nixosModules.gaming =
    {
      pkgs,
      lib,
      ...
    }:
    let
      protonGE = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.proton-ge-bin;
    in
    {
      hardware.graphics.enable = lib.mkDefault true;

      programs = {
        gamemode.enable = true;
        gamescope.enable = true;
        gamescope.capSysNice = false;

        steam = {
          enable = true;
          remotePlay.openFirewall = true;
          dedicatedServer.openFirewall = true;

          package = pkgs.steam.override {
            extraProfile = ''
              export DXVK_HUD=0
              export MANGOHUD=1
            '';
          };

          extraPackages = with pkgs; [
            SDL2
          ];

          protontricks.enable = true;
        };
      };

      # Expose the Nix-managed GE-Proton build to Faugus.
      system.userActivationScripts.faugusProtonGE = {
        text = ''
          # Only manage Proton for Zeon's account.
          if [ "''${USER:-}" != "zeon" ]; then
            exit 0
          fi

          compat_dir="$HOME/.local/share/Steam/compatibilitytools.d"
          link="$compat_dir/GE-Proton Nix"
          target="${protonGE.steamcompattool}"

          mkdir -p "$compat_dir"

          # Never overwrite an existing, unmanaged installation.
          if [ -L "$link" ]; then
            case "$(readlink "$link")" in
              "$target"|/nix/store/*-proton-ge-bin-*-steamcompattool)
                ;;
              *)
                echo "Refusing to replace unmanaged Proton symlink: $link" >&2
                exit 1
                ;;
            esac
          elif [ -e "$link" ]; then
            echo "Refusing to replace existing Proton directory: $link" >&2
            exit 1
          fi

          # Remove obsolete versioned links belonging to this package.
          for old_link in "$compat_dir"/GE-Proton*; do
            [ -L "$old_link" ] || continue
            [ "$old_link" = "$link" ] && continue

            case "$(readlink "$old_link")" in
              /nix/store/*-proton-ge-bin-*-steamcompattool)
                rm -f -- "$old_link"
                ;;
            esac
          done

          # Create or update the versioned link.
          ln -sfnT "$target" "$link"
        '';
      };

      environment.systemPackages = with pkgs; [
        inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.faugus-launcher
        inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.udpfsd
        inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.ps3netsrv
        steam-run
        dxvk
        gamescope
        goverlay
        heroic
        prismlauncher
        openttd
        ryubing
        pcsx2
        ppsspp
        dolphin-emu
        tochd
        r2modman
        scummvm
        wineWow64Packages.staging
        winetricks
        openmw
      ];
    };
}
