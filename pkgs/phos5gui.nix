# Phos5GUI (Phosphor), a Tauri v2 desktop GUI for the Proxmark5.
#   https://github.com/Dysonian-Lab/Phos5GUI
#
# Upstream only ships a Windows build: a patched proxmark3.exe sidecar, its
# DLLs and prebuilt firmware live in the repository. Here none of that is
# used. The GUI drives `proxmark3` from proxmark3-pm5 (nix-proxmark5), and
# the firmware it offers to flash is built from the same proxmark3 source,
# once per PM5 variant chosen in `firmwareVariants` (default: standard and
# BWM), so client and firmware always match.
#
# How the GUI finds things:
#   - client: `proxmark3` next to its executable, else on PATH. On macOS
#     the client is linked into the .app's Contents/MacOS, so the .app also
#     works from Finder or Spotlight; `phosphor` (the wrapper) puts
#     proxmark3-pm5 first on PATH on both platforms.
#   - firmware: $TAURI_RESOURCE_DIR/firmware/pm5/<variant>/, which the
#     wrapper points at the bundled resources (lib/<productName> on Linux),
#     else the .app's Contents/Resources on macOS.
#   - logs and dumps: upstream writes them next to the executable, which is
#     read-only in the store; with the patch below they go to
#     $XDG_STATE_HOME/phos5gui (~/.local/state/phos5gui) instead.
#   - card history: SQLite in $XDG_DATA_HOME/phos5gui (~/.local/share/
#     phos5gui), on macOS too (patch); copied over once from Tauri's app
#     data dir, where earlier versions kept it.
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
  # Which PM5 firmware the GUI offers to flash: any of "standard" and
  # "bwm", or [ ] for none (the GUI then reports the firmware as missing
  # when asked to flash). "bwm" comes with proxmark3-pm5 for free;
  # "standard" is a second full proxmark3 build.
  firmwareVariants ? [
    "standard"
    "bwm"
  ],
}:

assert lib.assertMsg (lib.all (
  v:
  lib.elem v [
    "standard"
    "bwm"
  ]
) firmwareVariants) "phos5gui: firmwareVariants may only contain \"standard\" and \"bwm\"";

let
  # The firmware is built from the client's own source, so both match.
  pm3For = {
    bwm = proxmark3-pm5;
    standard = proxmark3-pm5.overrideAttrs (old: {
      pname = "${old.pname}-standard";
      makeFlags = map (
        f: if lib.hasPrefix "PLATFORM_EXTRAS=" f then "PLATFORM_EXTRAS=" else f
      ) old.makeFlags;
    });
  };
  withFirmware = firmwareVariants != [ ];
  # productName in tauri.conf.json: the name of the .app on macOS.
  appName = "Phosphor 2.2 GUI";
  resources =
    map (v: "firmware/pm5/${v}/*") firmwareVariants
    ++ [ "capabilities/pm5.json" ];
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

  # Upstream only builds and runs on Windows. The patch (to be offered
  # upstream) fixes a use-after-move in the non-Windows spawn path, accepts
  # macOS's /dev/cu.usbmodem* ports (detection picks them, and every
  # command was then refused as "Invalid port"), puts the executable's
  # directory first on PATH, finds the firmware in a macOS .app's
  # Resources, always writes logs and dumps to $XDG_STATE_HOME/phos5gui (even
  # when the app bundle is writable; $PHOSPHOR_LOG_DIR and
  # $PHOSPHOR_DUMPS_DIR still override), names `proxmark3`, not
  # `proxmark3.exe`, in the log header, and keeps the card history in
  # $XDG_DATA_HOME/phos5gui (empty or relative XDG_* values are ignored).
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
  # The port-filter patch keeps ports that cannot be a PM3 (macOS
  # /dev/cu.Bluetooth-Incoming-Port, debug consoles) out of the detection
  # sweep: serialport lists every tty, and opening the Bluetooth one blocks
  # for the whole 3 s probe timeout on every run.
  # The usb-first patch makes detection try USB ports before `tcp:` and
  # `ble:` ones (tcp: used to come first, so a PM5 on USB and Wi-Fi at once
  # was reached over Wi-Fi).
  #
  # The wifi-setup patch adds a Wi-Fi setup dialog to the BWM panel
  # (`pm5 bwm wifi on|status|off` of the same client). It applies on top of
  # the usb-first patch and adds no crates either.
  #
  # The ble-pairing patch adds a BLE pairing dialog to the BWM panel
  # (`pm5 bwm ble pairing`, `pm5 bwm ble forget`) and locks the Wi-Fi setup
  # over a BLE link without pairing. It applies on top of the wifi-setup patch
  # and adds no crates.
  #
  # The card-blink patch makes the PM5's LED flash green three times when a
  # scan finds a card (USB, tcp: and, with the card-blink-ble patch, ble:; opt-in: on with
  # `on` in $XDG_CONFIG_HOME/phos5gui/card-blink), see README. It applies on top of the ble-pairing patch, the last of the chain.
  # The port-flag patch: phosphor: --port flag for the device port, see README. On top of the previous patch, no new crates.
  # The upstream-sync patch: version check and dead parsers, see README. On top of the previous patch, no new crates.
  # The bwm-poll patch: BWM panel polling over slow links, see README. On top of the previous patch, no new crates.
  # The splash-detect patch: device detection during the splash screen, see README. On top of the previous patch, no new crates.
  # The ble-first-connect patch: first BLE connect while macOS asks for the PIN, see README. On top of the previous patch, no new crates.
  # The quiet-logs patch: session log once, quiet relay clients, see README. On top of the previous patch, no new crates.
  # The tcp-resolve-once patch: resolve the tcp: host name once per app start, see README. On top of the previous patch, no new crates.
  # The card-blink-ble patch: card-found blink over BLE, see README. On top of the previous patch, no new crates.
  # The scan-dedupe patch: one `hf 14a info` per scan and one capabilities probe per connection, see README. On top of the previous patch, no new crates.
  # The ng-payload-limit patch: the NG relay refuses payloads over 512 bytes, see README. On top of the previous patch, no new crates.
  patches = [
    ./phos5gui-unix.patch
    ./phos5gui-tcp-transport.patch
    ./phos5gui-ble.patch
    ./phos5gui-port-filter.patch
    ./phos5gui-usb-first.patch
    ./phos5gui-wifi-setup.patch
    ./phos5gui-ble-pairing.patch
    ./phos5gui-card-blink.patch
    ./phos5gui-port-flag.patch
    ./phos5gui-upstream-sync.patch
    ./phos5gui-bwm-poll.patch
    ./phos5gui-splash-detect.patch
    ./phos5gui-ble-first-connect.patch
    ./phos5gui-quiet-logs.patch
    ./phos5gui-tcp-resolve-once.patch
    ./phos5gui-card-blink-ble.patch
    ./phos5gui-scan-dedupe.patch
    ./phos5gui-ng-payload-limit.patch
  ];

  cargoRoot = "src-tauri";
  buildAndTestSubdir = finalAttrs.cargoRoot;
  cargoHash = "sha256-ELuYRT1taCv7Q5dUvmC+QDBI+EfdZGAwQZVHPUSHZew=";

  postPatch = ''
    # Drop the Windows sidecar and its DLLs; Linux and macOS use the
    # client from PATH. Bundle only the chosen firmware and the manifest.
    jq --argjson resources ${lib.escapeShellArg (builtins.toJSON resources)} '
      .bundle.externalBin = []
      | .bundle.resources = $resources
      | .bundle.targets = "all"
    ' src-tauri/tauri.conf.json > tauri.conf.json.new
    mv tauri.conf.json.new src-tauri/tauri.conf.json
    rm -rf src-tauri/binaries

    # Upstream's prebuilt firmware goes; the chosen variants, built from
    # the client's source, come in.
    fw=src-tauri/firmware/pm5
    rm -rf $fw
    mkdir -p $fw
  ''
  + lib.concatMapStrings (v: ''
    install -Dm644 ${pm3For.${v}}/share/proxmark3/firmware/bootrom.elf $fw/${v}/bootrom.elf
    install -Dm644 ${pm3For.${v}}/share/proxmark3/firmware/fullimage.elf $fw/${v}/fullimage.elf
  '') firmwareVariants;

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

  # macOS: link the binary inside the .app into bin, and the client next
  # to the app's executable, where it looks first. Started from Finder or
  # Spotlight the .app has no wrapper and no Nix PATH; the patch finds the
  # firmware in Contents/Resources and writes logs and dumps to
  # ~/.local/state/phos5gui then.
  postInstall = lib.optionalString stdenv.hostPlatform.isDarwin ''
    mkdir -p $out/bin
    macos="$out/Applications/${appName}.app/Contents/MacOS"
    ln -s "$macos/phosphor" $out/bin/phosphor
    for f in ${proxmark3-pm5}/bin/*; do
      ln -s "$f" "$macos/$(basename "$f")"
    done
  '';

  # One wrapper for both platforms: client on PATH and the firmware
  # location. Logs and dumps need nothing: the patch falls back to
  # $XDG_STATE_HOME/phos5gui when the executable's directory is read-only.
  dontWrapGApps = true;
  postFixup = ''
    ${lib.optionalString stdenv.hostPlatform.isLinux ''makeWrapperArgs+=("''${gappsWrapperArgs[@]}")''}
    wrapProgramShell $out/bin/phosphor \
      "''${makeWrapperArgs[@]}" \
      --prefix PATH : ${lib.makeBinPath [ proxmark3-pm5 ]} \
      --set-default TAURI_RESOURCE_DIR "$out/${resourceDir}"
  '';

  passthru = {
    inherit firmwareVariants resourceDir;
    inherit proxmark3-pm5;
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
