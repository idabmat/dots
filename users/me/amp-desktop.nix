{
  lib,
  stdenv,
  fetchurl,
  asar,
  autoPatchelfHook,
  dpkg,
  makeWrapper,
  wrapGAppsHook3,

  # Linked by the Electron binary and the passkey helper
  alsa-lib,
  at-spi2-atk,
  cairo,
  cups,
  dbus,
  expat,
  glib,
  gtk3,
  libgbm,
  libx11,
  libxcb,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxkbcommon,
  libxrandr,
  nspr,
  nss,
  pango,
  systemd,

  # Loaded at runtime
  libGL,
  libnotify,
  libpulseaudio,
  libsecret,
  pciutils,
  pipewire,
  vulkan-loader,
  xdg-utils,

  # Extra Chromium flags for every launch, such as a scale factor
  commandLineArgs ? "",
}:

# Amp publishes the app only as packages for apt, dnf and the AUR. This
# repackages the .deb the way the AUR package does.
stdenv.mkDerivation (finalAttrs: {
  pname = "amp-desktop";
  # To update: take Version and SHA256 from the signed apt index,
  # https://static.ampcode.com/linux/dists/stable/main/binary-amd64/Packages
  # and convert the hash with `nix hash convert --hash-algo sha256 --to sri`.
  version = "0.1.29945281";

  src = fetchurl {
    url = "https://static.ampcode.com/linux/${finalAttrs.version}/amp-desktop-${finalAttrs.version}-amd64.deb";
    hash = "sha256-Ouo26K1LU5oifuMQEFCnuR2Qs68EV/4T+uBAmIaeUmg=";
  };

  nativeBuildInputs = [
    asar
    autoPatchelfHook
    dpkg
    makeWrapper
    wrapGAppsHook3
  ];

  buildInputs = [
    alsa-lib
    at-spi2-atk
    cairo
    cups
    dbus
    expat
    glib
    gtk3
    libgbm
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    nspr
    nss
    pango
    stdenv.cc.cc
    systemd
  ];

  # Electron loads these with dlopen, so autoPatchelfHook cannot find them.
  runtimeDependencies = map lib.getLib [
    libGL
    libnotify
    libpulseaudio
    libsecret
    pciutils
    pipewire
    systemd
    vulkan-loader
  ];

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb --fsys-tarfile $src | tar --extract
    runHook postUnpack
  '';

  # "Open at Login" writes the running binary into ~/.config/autostart. Here
  # that is a store path, which skips the wrapper and keeps starting the old
  # version after an update. Let the wrapper name the launcher instead.
  postPatch = ''
    asar extract opt/amp/resources/app.asar app
    substituteInPlace app/dist/main.js \
      --replace-fail $'var loginItemCommand = [\n  process.execPath,' \
        $'var loginItemCommand = [\n  process.env.AMP_DESKTOP_LAUNCHER || process.execPath,'
    asar pack app opt/amp/resources/app.asar
  '';

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/bin $out/opt $out/share
    cp -r opt/amp $out/opt/amp
    cp -r usr/share/applications usr/share/icons $out/share/

    # The bundled loader does not look for the drivers in /run/opengl-driver.
    ln -sf ${lib.getLib vulkan-loader}/lib/libvulkan.so.1 $out/opt/amp/libvulkan.so.1

    # The entry registers the link that returns to the app after signing in.
    substituteInPlace $out/share/applications/amp-desktop.desktop \
      --replace-fail /opt/amp/amp-desktop amp-desktop

    runHook postInstall
  '';

  dontWrapGApps = true;

  # gdbus finds the tray host and follows the system color scheme; xdg-open
  # opens the browser to sign in. The launcher is the profile's amp-desktop when
  # there is one, so it stays valid across updates. Looking it up needs a shell
  # wrapper; wrapGAppsHook3 makes makeWrapper the binary one.
  preFixup = ''
    makeShellWrapper $out/opt/amp/amp-desktop $out/bin/amp-desktop \
      "''${gappsWrapperArgs[@]}" \
      --suffix PATH : ${
        lib.makeBinPath [
          glib
          xdg-utils
        ]
      } \
      --run "export AMP_DESKTOP_LAUNCHER=\"\$(command -v amp-desktop || echo $out/bin/amp-desktop)\"" \
      --add-flags ${lib.escapeShellArg commandLineArgs}
  '';

  # Leave the prebuilt binaries as upstream shipped them.
  dontStrip = true;

  meta = {
    description = "Amp, the frontier coding agent, as a desktop app";
    homepage = "https://ampcode.com/docs/apps/linux";
    license = lib.licenses.unfree;
    mainProgram = "amp-desktop";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
