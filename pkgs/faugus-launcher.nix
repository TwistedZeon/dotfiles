
{
  coreutils,
  fetchFromGitHub,
  gawk,
  glib-networking,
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
  webkitgtk_6_0,
  wrapGAppsHook4,
  xdg-utils,
}:

python3Packages.buildPythonApplication (finalAttrs: {
  pname = "faugus-launcher";
  version = "2.7.2";
  pyproject = false;

  src = fetchFromGitHub {
    owner = "Faugus";
    repo = "faugus-launcher";
    tag = finalAttrs.version;
    hash = "sha256-MbSrbjEH0dmp+b2Vp8LVmhijuvkcCTXcakp7I0izj14=";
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
    webkitgtk_6_0
    glib-networking
  ];

  dependencies = with python3Packages; [
    pefile
    pillow
    psutil
    pygobject3
    qrcode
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
      --prefix GIO_EXTRA_MODULES : "${glib-networking}/lib/gio/modules"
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
