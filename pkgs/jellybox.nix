
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,

  alsa-lib,
  curl,
  dbus,
  gtk3,
  jsoncpp,
  libglvnd,
  libpulseaudio,
  libsecret,
  libxkbcommon,
  mpv-unwrapped,
  sqlite,
  wayland,
  xdg-user-dirs,
  xdg-utils,
  xkeyboard_config,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "jellybox";
  version = "2.13.0";

  src = fetchurl {
    url = "https://github.com/avdept/JellyBoxPlayer/releases/download/v${finalAttrs.version}/jellybox-linux-x64.tar.gz";
    hash = "sha256-Env38l3R1IvD5YI+EImy914tOEdJf1oGKOtfH0NtoOE=";
  };

  sourceRoot = ".";

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];

  buildInputs = [
    alsa-lib
    curl
    dbus
    gtk3
    jsoncpp
    libglvnd
    libpulseaudio
    libsecret
    libxkbcommon
    mpv-unwrapped
    sqlite
    stdenv.cc.cc.lib
    wayland
  ];

  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    # Locate the actual Flutter application bundle.
    binary="$(find . -type f -name jellybox -print -quit)"

    if [ -z "$binary" ]; then
      echo "Could not find the JellyBox executable!"
      exit 1
    fi

    bundle="$(dirname "$binary")"

    # The executable needs its accompanying Flutter assets and libraries.
    if [ ! -d "$bundle/data" ] || [ ! -d "$bundle/lib" ]; then
      echo "JellyBox bundle is missing its data or lib directory!"
      exit 1
    fi

    mkdir -p "$out/lib/jellybox"
    mkdir -p "$out/bin"
    mkdir -p "$out/share/applications"

    # Preserve the original bundle layout.
    cp -a "$bundle/." "$out/lib/jellybox/"

    # Install JellyBox's application icon.
    install -Dm644 \
      "$out/lib/jellybox/data/flutter_assets/assets/images/jellybox_logo.svg" \
      "$out/share/icons/hicolor/scalable/apps/jellybox.svg"

    chmod +x "$out/lib/jellybox/jellybox"

    # Desktop launcher.
    makeWrapper \
      "$out/lib/jellybox/jellybox" \
      "$out/bin/jellybox" \
      --prefix PATH : "${lib.makeBinPath [
        xdg-user-dirs
        xdg-utils
      ]}" \
      --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath [
        libglvnd
      ]}" \
      --unset GIO_EXTRA_MODULES \
      --set XKB_CONFIG_ROOT "${xkeyboard_config}/share/X11/xkb"

    cat > "$out/share/applications/jellybox.desktop" <<EOF
    [Desktop Entry]
    Type=Application
    Name=JellyBox
    GenericName=Music Player
    Comment=Music player for Jellyfin, Emby and Navidrome
    Exec=jellybox
    Icon=jellybox
    Categories=AudioVideo;Player;Network;
    Terminal=false
    StartupWMClass=jellybox
    EOF

    runHook postInstall
  '';

  meta = {
    description = "Native music player for Jellyfin, Emby and Navidrome";
    homepage = "https://github.com/avdept/JellyBoxPlayer";
    license = lib.licenses.agpl3Only;
    platforms = [ "x86_64-linux" ];
    mainProgram = "jellybox";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
