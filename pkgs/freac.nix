# Standalone fre:ac derivation.
#
# Import with:
#   freac-custom = pkgs.callPackage ./packages/freac.nix { };
#
# fre:ac, BoCA and smooth are taken from one pinned upstream checkout. The
# latter two are Git submodules, so fetching them from the fre:ac revision
# keeps their APIs in sync with the application source.

{
  lib,
  stdenv,
  fetchurl,
  pkg-config,
  nasm,
  makeWrapper,
  wrapGAppsHook3,
  systemd,
  wayland,
  wayland-scanner,

  # smooth build dependencies.
  bzip2,
  curl,
  fribidi,
  gtk3,
  iconv,
  libcpuid,
  libjpeg,
  libpng,
  libwebp,
  libxml2,
  libdecor,
  libxkbcommon,

  # BoCA build dependencies.
  expat,
  libcdio,
  libcdio-paranoia,
  libpulseaudio,
  uriparser,
  zlib,

  # Runtime codec and DSP libraries loaded by BoCA components.
  faac,
  faad2,
  fdk_aac,
  ffmpeg,
  flac,
  mp4v2,
  libogg,
  libopus,
  libsamplerate,
  libsndfile,
  libvorbis,
  mpg123,
  rnnoise,
  rubberband,
  speex,
  wavpack,
}:

let
  # The parent revision pins the exact compatible smooth and BoCA commits
  # through its Git submodule references.
  freacSrc = builtins.fetchGit {
    url = "https://github.com/enzo1982/freac.git";
    ref = "master";
    rev = "6b95ae34b9a216f724cf01841d7cdccd9caa7119";
    submodules = true;
  };

  # Keep this encoder private to fre:ac; it does not replace pkgs.lame.
  lame41 = stdenv.mkDerivation (finalAttrs: {
    pname = "lame";
    version = "4.1";

    src = fetchurl {
      url = "mirror://sourceforge/lame/lame-${finalAttrs.version}.tar.gz";
      hash = "sha256-nkKYOLb30iLByLE6uiKt9Ro9u16F74NaGp3D0XlnuxE=";
    };

    outputs = [ "out" "lib" "doc" ];
    outputMan = "out";

    nativeBuildInputs = [
      pkg-config
      nasm
    ];

    buildInputs = [ mpg123 ];

    configureFlags = [
      "--enable-nasm"
      "--enable-cpml"
      "--with-fileio=lame"
      "--enable-analyzer-hooks"
      "--enable-decoder"
      "--enable-frontend"
      "--enable-dynamic-frontends"
    ];

    enableParallelBuilding = true;

    meta = {
      description = "High quality MPEG Audio Layer III (MP3) encoder";
      homepage = "https://lame.sourceforge.io/";
      license = lib.licenses.lgpl2;
      platforms = lib.platforms.linux;
    };
  });

  # Build smooth from the submodule revision referenced by fre:ac itself.
  # Using pkgs.smooth 0.9.10 here can silently mix unrelated source revisions.
  smoothLatest = stdenv.mkDerivation {
    pname = "smooth";
    version = "0.9.10-unstable-20261218";
    src = "${freacSrc}/smooth";

    # smooth generates Wayland protocol headers during the build. The
    # scanner package also provides wayland-scanner.pc, which its Makefiles
    # query to locate the wayland-scanner executable.
    nativeBuildInputs = [
      pkg-config
      wayland-scanner
    ];

    buildInputs = [
      bzip2
      curl
      fribidi
      gtk3
      iconv
      libcpuid
      libjpeg
      libpng
      libwebp
      libxml2
      libdecor
      libxkbcommon
      wayland
      zlib
    ];

    makeFlags = [
      "prefix=$(out)"
      "config=systemlibbz2,systemlibcpuid,systemlibcurl,systemlibfribidi,systemlibiconv,systemlibjpeg,systemlibpng,systemlibwebp,systemlibxml2,systemzlib"
    ];

    meta = {
      description = "Object-oriented class library used by fre:ac";
      homepage = "https://github.com/enzo1982/smooth";
      license = lib.licenses.artistic2;
      platforms = lib.platforms.linux;
    };
  };

  # Build BoCA from the matching submodule revision.
  # This fixes the API mismatch seen when fre:ac master was compiled against
  # nixpkgs BoCA 1.0.7.
  bocaLatest = stdenv.mkDerivation {
    pname = "BoCA";
    version = "1.0.7-unstable-20261218";
    src = "${freacSrc}/boca";

    nativeBuildInputs = [ pkg-config ];

    buildInputs = [
      expat
      libcdio
      libcdio-paranoia
      libpulseaudio
      smoothLatest
      uriparser
      zlib
    ];

    makeFlags = [
      "prefix=$(out)"
      "config=systemlibexpat,systemliburiparser,systemzlib"
    ];

    meta = {
      description = "Component framework used by fre:ac";
      homepage = "https://github.com/enzo1982/BoCA";
      license = lib.licenses.gpl2Plus;
      platforms = lib.platforms.linux;
    };
  };

  # Runtime codec and DSP libraries loaded dynamically by BoCA components.
  codecLibraries = [
    lame41
    faac
    faad2
    fdk_aac
    flac
    mp4v2
    libogg
    libopus
    libsamplerate
    libsndfile
    libvorbis
    mpg123
    rnnoise
    rubberband
    speex
    wavpack
    ffmpeg
  ];

  # BoCA installs its loadable components under lib/boca in addition to the
  # shared libraries in lib. Include both locations for runtime discovery.
  runtimeLibraryPath = lib.concatStringsSep ":" (
    [
      "${bocaLatest}/lib/boca"
      "${bocaLatest}/lib"
      "${smoothLatest}/lib"
    ]
    ++ [ (lib.makeLibraryPath codecLibraries) ]
  );
in
stdenv.mkDerivation {
  pname = "freac";
  version = "1.1.8-unstable-20261218";
  src = freacSrc;

  nativeBuildInputs = [
    makeWrapper
    wrapGAppsHook3
  ];

  buildInputs = [
    bocaLatest
    smoothLatest
    systemd
  ];

  makeFlags = [ "prefix=$(out)" ];
  enableParallelBuilding = true;

  postFixup = ''
    # Apply the GUI scale only to the graphical application, not freaccmd.
    if [ -x "$out/bin/freac" ]; then
      wrapProgram "$out/bin/freac" \
        --add-flags "--scale:1.25" \
        --prefix LD_LIBRARY_PATH : "${runtimeLibraryPath}" \
        --prefix PATH : "${lib.makeBinPath [ ffmpeg wavpack ]}"
    fi

    if [ -x "$out/bin/freaccmd" ]; then
      wrapProgram "$out/bin/freaccmd" \
        --prefix LD_LIBRARY_PATH : "${runtimeLibraryPath}" \
        --prefix PATH : "${lib.makeBinPath [ ffmpeg wavpack ]}"
    fi
  '';

  passthru = {
    lame = lame41;
    boca = bocaLatest;
    smooth = smoothLatest;
  };

  meta = {
    description = "Audio converter and CD ripper with support for popular audio formats and encoders";
    homepage = "https://www.freac.org/";
    changelog = "https://github.com/enzo1982/freac/blob/master/Readme";
    license = lib.licenses.gpl2Plus;
    platforms = lib.platforms.linux;
    mainProgram = "freac";
  };
}
