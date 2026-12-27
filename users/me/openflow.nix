{
  lib,
  appimageTools,
  buildFHSEnv,
  fetchurl,
  imagemagick,

  # Extra Chromium flags for every launch, such as a scale factor
  commandLineArgs ? "",
}:

# OpenFlow ships an Electron shell and a PyInstaller-frozen Python backend
# built against glibc 2.35. This runs the release AppImage in an FHS
# environment instead of rebuilding both from source.
#
# The keyboard's serial ports also need the upstream udev rule, which
# hosts/nixtab/default.nix installs.
let
  pname = "openflow";
  # To update: take the AppImage digest from the release's assets,
  # https://api.github.com/repos/create-collective/openflow/releases/latest
  # and convert it with `nix hash convert --hash-algo sha256 --to sri`.
  version = "0.7.1";

  src = fetchurl {
    url = "https://github.com/create-collective/openflow/releases/download/openflow-v${version}/OpenFlow-${version}-linux-x86_64.AppImage";
    hash = "sha256-g66CAgpAqEdwTJ1J7n2KHr1cf5H2k5/SHjmfLn2RFH0=";
  };

  contents = appimageTools.extract { inherit pname version src; };
in
# appimageTools.wrapType2 starts the app through its AppRun, which sets
# APPIMAGE to itself. The in-app updater then tries to replace that read-only
# file. Without APPIMAGE it offers a download link, as for a .deb install.
buildFHSEnv (
  appimageTools.defaultFhsEnvArgs
  // {
    inherit pname version;

    runScript =
      "${contents}/openflow"
      + lib.optionalString (commandLineArgs != "") " ${lib.escapeShellArg commandLineArgs}";

    extraInstallCommands = ''
      install -Dm444 ${contents}/openflow.desktop $out/share/applications/openflow.desktop
      substituteInPlace $out/share/applications/openflow.desktop \
        --replace-fail 'Exec=AppRun --no-sandbox %U' 'Exec=openflow %U'
      # The AppImage ships only a 1024x1024 icon, a size the hicolor theme
      # does not list, so icon lookups never find it.
      mkdir -p $out/share/icons/hicolor/512x512/apps
      ${lib.getExe imagemagick} ${contents}/usr/share/icons/hicolor/1024x1024/apps/openflow.png \
        -resize 512x512 $out/share/icons/hicolor/512x512/apps/openflow.png
    '';

    meta = {
      description = "Offline configurator for the Naya Create keyboard";
      homepage = "https://github.com/create-collective/openflow";
      license = lib.licenses.asl20;
      mainProgram = "openflow";
      platforms = [ "x86_64-linux" ];
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    };
  }
)
