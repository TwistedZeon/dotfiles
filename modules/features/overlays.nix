{
  ...
}:
{
  flake.nixosModules.overlays =
    {
      ...
    }:
    {
      nixpkgs.overlays = [
        # Removes fast math which can cause inaccuracies and blurry output
        (_: prev: {
          gamescope = prev.gamescope.overrideAttrs (_: {
            # https://github.com/ValveSoftware/gamescope/issues/1924#issuecomment-3725667842
            NIX_CFLAGS_COMPILE = [ "-fno-fast-math" ];
          });
        })
        # Nixpkgs overlay providing HandBrake 1.11.2 linked against SVT-AV1 4.3.1.
        (import ../../overlays/handbrake-svt431.nix)
      ];
    };
}
