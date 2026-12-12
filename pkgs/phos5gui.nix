# Phos5GUI (Phosphor), a Tauri v2 desktop GUI for the Proxmark5.
#   https://github.com/Dysonian-Lab/Phos5GUI
#
# Upstream only ships a Windows build: a patched proxmark3.exe sidecar, its
# DLLs and prebuilt firmware live in the repository. Here none of that is
# used. The GUI drives `proxmark3` from proxmark3-pm5 (nix-proxmark5), and
# the firmware it offers to flash is built from the same proxmark3 source,
# once per PM5 variant (standard, BWM), so client and firmware always match.
#
# How the GUI finds things:
#   - client: `proxmark3` next to its executable, else on PATH. The wrapper
#     puts proxmark3-pm5 first on PATH.
#   - firmware: $TAURI_RESOURCE_DIR/firmware/pm5/<variant>/, which the
#     wrapper points at the bundled resources (lib/<productName> on Linux,
#     the .app's Resources on macOS).
#   - logs and dumps: upstream writes them next to the executable, which is
#     read-only in the store. The wrapper sets PHOSPHOR_LOG_DIR and (with
#     the patch below) PHOSPHOR_DUMPS_DIR to $XDG_STATE_HOME/phos5gui.
#   - card history: SQLite in Tauri's app data dir (~/.local/share/
#     com.phosphor.app, ~/Library/Application Support/com.phosphor.app).
#
# UPDATING: set `version` and `rev` to the new upstream tag, src.hash,
# npmDeps.hash and cargoHash to "", and build three times, pasting each
# printed hash. Check that capabilities/pm5.json still says
# "capabilities_version": 13 and that proxmark3-pm5 speaks the same version.
{
  lib,
  stdenv,
  rustPlatform,
  fetchFromGitHub,
  cargo-tauri,
  nodejs,
  npmHooks,
  fetchNpmDeps,
  pkg-config,
  jq,
  makeShellWrapper,
  wrapGAppsHook3,
  glib,
  glib-networking,
  gtk3,
  libsoup_3,
  openssl,
  sqlite,
  systemdLibs,
  webkitgtk_4_1,
  proxmark3-pm5,
}:

let
  # The GUI flashes either variant; build the firmware for both from the
  # client's own source.
  pm3Bwm = proxmark3-pm5;
  pm3Standard = proxmark3-pm5.overrideAttrs (old: {
    pname = "${old.pname}-standard";
    makeFlags = map (
      f: if lib.hasPrefix "PLATFORM_EXTRAS=" f then "PLATFORM_EXTRAS=" else f
    ) old.makeFlags;
  });
  # productName in tauri.conf.json: the name of the .app on macOS.
  appName = "Phosphor 2.2 GUI";
  # Where the Tauri bundle puts firmware/ and capabilities/.
  resourceDir =
    if stdenv.hostPlatform.isDarwin then
      "Applications/${appName}.app/Contents/Resources"
    else
      "lib/${appName}";
in
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "phos5gui";
  version = "2.2.3";

  src = fetchFromGitHub {
    owner = "Dysonian-Lab";
    repo = "Phos5GUI";
    rev = "v${finalAttrs.version}";
    hash = "sha256-s7mOO7hGLlHOG195vVB/enCi7/9Vh3gIvV/P3qaFyMI=";
  };

  npmDeps = fetchNpmDeps {
    inherit (finalAttrs) src;
    hash = "sha256-gFwGVeVBRN8Y1QxCYNIFXDVnps03KpF5eZCWH7BzLHE=";
  };

  # Upstream only builds for Windows. The patch fixes a use-after-move in
  # the non-Windows spawn path and lets dumps go to $PHOSPHOR_DUMPS_DIR
  # instead of next to the (read-only) executable.
  #
  # The tcp-transport patch lets the GUI reach a PM5 BWM over Wi-Fi
  # (`tcp:<host>:<port>`, default port 18888), see README. It applies on top
  # of the unix patch.
  #
  # The ble patch accepts `ble:<name|UUID>` ports: the client (proxmark3-pm5
  # from nix-proxmark5 v0.2.0 on) opens the BLE link itself, and the GUI's own
  # NG queries are relayed through it. It applies on top of the tcp-transport
  # patch and adds no crates, so cargoHash stays.
  #
  # The wifi-setup patch adds a Wi-Fi setup dialog to the BWM panel
  # (`pm5 bwm wifi on|status|off` of the same client). It applies on top of
  # the ble patch and adds no crates either.
  patches = [
    ./phos5gui-unix.patch
    ./phos5gui-tcp-transport.patch
    ./phos5gui-ble.patch
    ./phos5gui-wifi-setup.patch
  ];

  cargoRoot = "src-tauri";
  buildAndTestSubdir = finalAttrs.cargoRoot;
  cargoHash = "sha256-ELuYRT1taCv7Q5dUvmC+QDBI+EfdZGAwQZVHPUSHZew=";

  postPatch = ''
    # Drop the Windows sidecar and its DLLs; Linux and macOS use the
    # client from PATH. Bundle only the firmware tree and the manifest.
    jq '
      .bundle.externalBin = []
      | .bundle.resources = [
          "firmware/pm5/standard/*",
          "firmware/pm5/bwm/*",
          "firmware/pm5/fpga_bitstream.bin",
          "capabilities/pm5.json"
        ]
      | .bundle.targets = "all"
    ' src-tauri/tauri.conf.json > tauri.conf.json.new
    mv tauri.conf.json.new src-tauri/tauri.conf.json
    rm -rf src-tauri/binaries

    # Firmware that matches the client.
    fw=src-tauri/firmware/pm5
    install -m644 ${pm3Standard}/share/proxmark3/firmware/bootrom.elf $fw/standard/bootrom.elf
    install -m644 ${pm3Standard}/share/proxmark3/firmware/fullimage.elf $fw/standard/fullimage.elf
    install -m644 ${pm3Bwm}/share/proxmark3/firmware/bootrom.elf $fw/bwm/bootrom.elf
    install -m644 ${pm3Bwm}/share/proxmark3/firmware/fullimage.elf $fw/bwm/fullimage.elf
    install -m644 ${pm3Bwm}/share/proxmark3/resources/fpga_pm5.bin $fw/fpga_bitstream.bin
  '';

  nativeBuildInputs = [
    cargo-tauri.hook
    npmHooks.npmConfigHook
    nodejs
    pkg-config
    jq
    makeShellWrapper
  ]
  ++ lib.optional stdenv.hostPlatform.isLinux wrapGAppsHook3;

  # rusqlite links -lsqlite3: newer macOS SDKs in nixpkgs no longer ship
  # the system's libsqlite3, so bring nixpkgs' on every platform.
  buildInputs = [
    sqlite
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [
    glib
    glib-networking
    gtk3
    libsoup_3
    openssl
    systemdLibs # libudev for serialport
    webkitgtk_4_1
  ];

  # Tests expect the upstream Windows firmware and a device.
  doCheck = false;

  # macOS: link the binary inside the .app into bin.
  postInstall = lib.optionalString stdenv.hostPlatform.isDarwin ''
    mkdir -p $out/bin
    ln -s "$out/Applications/${appName}.app/Contents/MacOS/phosphor" $out/bin/phosphor
  '';

  # One wrapper for both platforms: client on PATH, firmware location, and
  # writable directories for logs and dumps. A shell wrapper, since the
  # paths depend on $HOME.
  dontWrapGApps = true;
  postFixup = ''
    ${lib.optionalString stdenv.hostPlatform.isLinux ''makeWrapperArgs+=("''${gappsWrapperArgs[@]}")''}
    wrapProgramShell $out/bin/phosphor \
      "''${makeWrapperArgs[@]}" \
      --prefix PATH : ${lib.makeBinPath [ proxmark3-pm5 ]} \
      --set-default TAURI_RESOURCE_DIR "$out/${resourceDir}" \
      --run 'state="''${XDG_STATE_HOME:-$HOME/.local/state}/phos5gui"' \
      --run 'export PHOSPHOR_LOG_DIR="''${PHOSPHOR_LOG_DIR:-$state/logs}"' \
      --run 'export PHOSPHOR_DUMPS_DIR="''${PHOSPHOR_DUMPS_DIR:-$state/dumps}"'
  '';

  passthru = {
    inherit pm3Standard pm3Bwm resourceDir;
  };

  meta = {
    description = "Desktop GUI for the Proxmark5: identify, emulate and clone LF/HF cards";
    homepage = "https://github.com/Dysonian-Lab/Phos5GUI";
    license = lib.licenses.gpl3Only;
    mainProgram = "phosphor";
    platforms = [
      "aarch64-darwin"
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
})
