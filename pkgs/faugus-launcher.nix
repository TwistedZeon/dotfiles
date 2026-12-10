
{
  coreutils,
  fetchFromGitHub,
  gawk,
  gnugrep,
  gobject-introspection,
  icoextract,
  lib,
  libadwaita,
  libgudev,
  libmanette,
  lsfg-vk,
  meson,
  ninja,
  nix-update-script,
  pciutils,
  python3Packages,
  umu-launcher,
  wrapGAppsHook4,
  xdg-utils,
}:

python3Packages.buildPythonApplication (finalAttrs: {
  pname = "faugus-launcher";
  version = "2.6.4";
  pyproject = false;

  src = fetchFromGitHub {
    owner = "Faugus";
    repo = "faugus-launcher";
    tag = finalAttrs.version;
    hash = "sha256-3f62pHgV1rVjQs5fldXgAFg2I46Y1lMtlACh2v/MXEU=";
  };

  nativeBuildInputs = [
    gobject-introspection
    meson
    ninja
    wrapGAppsHook4
  ];

  buildInputs = [
    libadwaita
    libgudev
    libmanette
  ];

  dependencies = with python3Packages; [
    pefile
    pillow
    psutil
    pygobject3
    requests
    vdf
  ];

  # Upstream has no automated test suite.
  doCheck = false;
  pythonImportsCheck = [ "faugus" ];

  postPatch = ''
    substituteInPlace faugus-launcher \
      --replace-fail "/usr/bin/python3" "${python3Packages.python.interpreter}"

    substituteInPlace faugus/path_manager.py \
      --replace-fail "PathManager.user_data('faugus-launcher/umu-run')" "'${lib.getExe umu-launcher}'" \
      --replace-fail "/usr/lib/liblsfg-vk-layer.so" "${lib.getLib lsfg-vk}/lib/liblsfg-vk-layer.so"
  '';

  dontWrapGApps = true;

  runtimeInputs = [
    coreutils
    gawk
    gnugrep
    icoextract
    pciutils
    umu-launcher
    xdg-utils
  ];

  postFixup = ''
    gappsWrapperArgs+=(
      --prefix PYTHONPATH : "$program_PYTHONPATH"
      --suffix PATH : ${lib.escapeShellArg (lib.makeBinPath finalAttrs.runtimeInputs)}
    )
    wrapGApp $out/bin/faugus-launcher
  '';

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Simple and lightweight app for running Windows games using UMU-Launcher";
    homepage = "https://github.com/Faugus/faugus-launcher";
    changelog = "https://github.com/Faugus/faugus-launcher/releases/tag/${finalAttrs.src.tag}";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ RoGreat ];
    mainProgram = "faugus-launcher";
    platforms = lib.platforms.linux;
  };
})
