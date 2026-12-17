# Nixpkgs overlay providing HandBrake with SVT-AV1 4.3.1.
#
# Add this overlay to your NixOS/Home Manager nixpkgs.overlays, then use
# pkgs.handbrake-svt431. The normal pkgs.handbrake package is unchanged.

final: prev:
let
  svtAv1_4_3_1 = final.svt-av1.overrideAttrs (old: rec {
    version = "4.3.1";

    # SVT-AV1 moved its canonical repository from GitLab to GitHub in 4.3.0.
    src = final.fetchFromGitHub {
      owner = "AOMediaCodec";
      repo = "SVT-AV1";
      tag = "v${version}";
      hash = "sha256-3Z23LtZNgyimaYGgXQVDrNVNPNSWgZ8fWEsBZuoCSgs=";
    };

    # Apply HandBrake's SVT-AV1 compatibility patch from the SVT source root.
    # Do not pushd to the parent directory: the patch paths start at Source/.
    postPatch = (old.postPatch or "") + ''
      for patchFile in ${prev.handbrake.src}/contrib/svt-av1/*.patch; do
        patch -p1 < "$patchFile"
      done
    '';
  });

  handbrakeSvt431 = prev.handbrake.overrideAttrs (old:
    let
      isSvtAv1 = drv: (drv.pname or "") == "svt-av1";
      svtInputs = builtins.filter isSvtAv1 old.buildInputs;
    in
    {
      # Give this derivation a distinct store name while retaining HandBrake's
      # normal version and GUI. Install this OR pkgs.handbrake in one profile;
      # both packages provide the same desktop-file and icon paths.
      pname = "handbrake-svt431";
      name = "handbrake-svt431-${old.version}";

      buildInputs =
        assert builtins.length svtInputs == 1;
        builtins.map
          (drv: if isSvtAv1 drv then svtAv1_4_3_1 else drv)
          old.buildInputs;

      meta = old.meta // {
        description = "HandBrake with SVT-AV1 4.3.1";
        mainProgram = "ghb";
      };

      passthru = (old.passthru or { }) // {
        svtAv1Version = svtAv1_4_3_1.version;
      };
    }
  );
in
{
  handbrake-svt431 = handbrakeSvt431;
}
