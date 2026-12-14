# nix-phos5gui

[Phos5GUI](https://github.com/Dysonian-Lab/Phos5GUI) (Phosphor) for Nix: the Proxmark5 desktop GUI for identifying, emulating and cloning LF/HF cards, built from source with Tauri.

Upstream ships only a Windows build, with a patched `proxmark3.exe`, its DLLs and prebuilt firmware in the repository. This flake uses none of that. The GUI drives `proxmark3` from [nix-proxmark5](https://github.com/tioan/nix-proxmark5)'s `proxmark3-pm5`, and the firmware it offers to flash is built from the same proxmark3 commit, for the PM5 variants you choose (standard and BWM by default). Client and firmware always match.

| Output | What it is |
|---|---|
| `packages.<system>.phos5gui` | `phosphor`, the GUI, with `proxmark3-pm5` and matching firmware (see [Firmware](#firmware)) |
| `packages.<system>.default` | `phos5gui` |
| `apps.<system>.default` | starts the GUI |
| `overlays.default` | `pkgs.phos5gui` and `pkgs.proxmark3-pm5`, built against your nixpkgs |
| `nixosModules.default` | `programs.phos5gui`: the GUI, the proxmark3 udev rules and group `dialout` for the users you name |

Systems: `x86_64-linux`, `aarch64-linux`, `aarch64-darwin`. Tested on aarch64-darwin with a PM5 (BWM): the app finds it from Finder and from `phosphor`. On x86_64-linux the package builds, `nix flake check` passes and the client talks to a PM5 on `/dev/ttyACM0`; the GUI's own device detection has not been tried on a Linux desktop yet. aarch64-linux evaluates but has not been built.

## Use

```sh
nix run github:tioan/nix-phos5gui
```

As a flake input on NixOS:

```nix
inputs.phos5gui.url = "github:tioan/nix-phos5gui";
inputs.phos5gui.inputs.nixpkgs.follows = "nixpkgs";

# in a module
imports = [ inputs.phos5gui.nixosModules.default ];
programs.phos5gui = {
  enable = true;
  users = [ "alice" ];   # added to group dialout for /dev/ttyACM*
  # firmwareVariants = [ "bwm" ];   # see Firmware
};
```

Or only the package:

```nix
environment.systemPackages = [ inputs.phos5gui.packages.${pkgs.stdenv.hostPlatform.system}.phos5gui ];
```

If you already use nix-proxmark5, let both share one client: `inputs.phos5gui.inputs.proxmark5.follows = "proxmark5";`.

## Where things go

- Logs: `$XDG_STATE_HOME/phos5gui/logs` (`~/.local/state/phos5gui/logs`), override with `PHOSPHOR_LOG_DIR`.
- Dumps: `$XDG_STATE_HOME/phos5gui/dumps`, override with `PHOSPHOR_DUMPS_DIR`.
- Card history (SQLite): `$XDG_DATA_HOME/phos5gui` (`~/.local/share/phos5gui`), on macOS too. A database from an earlier version in `~/Library/Application Support/com.phosphor.app` or `~/.local/share/com.phosphor.app` is moved over once, and the old directory is removed if nothing else is left in it.

`XDG_STATE_HOME` and `XDG_DATA_HOME` count only when they are absolute paths; otherwise the defaults above apply, as the XDG Base Directory spec says.

One exception is forced by the OS: on macOS the system WebView (WKWebView) keeps its own data in `~/Library/WebKit/com.phosphor.app` and `~/Library/Caches/com.phosphor.app`. WebKit on macOS can't be pointed at another directory. On Linux WebKitGTK already uses `$XDG_DATA_HOME` and `$XDG_CACHE_HOME`.

On macOS the `.app` works from Finder and Spotlight as well as through `phosphor`: the client is linked into its `Contents/MacOS`.

## Firmware

`firmwareVariants` chooses which PM5 firmware the GUI offers to flash: `[ "standard" "bwm" ]` (default), one of them, or `[ ]` for none. `"bwm"` comes with `proxmark3-pm5` at no cost; `"standard"` is a second full proxmark3 build, once per proxmark3 or nixpkgs change. Without a variant the GUI reports the firmware as missing when you try to flash it.

```nix
phos5gui.override { firmwareVariants = [ "bwm" ]; }
# or, with the module
programs.phos5gui.firmwareVariants = [ "bwm" ];
```

The GUI expects a PM5 with `CAPABILITIES_VERSION` 13 (`hw version`). If the PM5 still runs firmware from another build, such as upstream's Windows release, flash the matching firmware first, from the GUI or with nix-proxmark5's `pm3-flash-bootrom` and `pm3-flash-fullimage`.

## Wi-Fi and Bluetooth LE
A PM5 BWM can be used without a cable. This is the short version for users; the patch notes under "Changes to upstream" have the details.
- Wi-Fi: add `tcp:<host>:<port>` to `PHOSPHOR_TCP_PORTS` or to `$XDG_CONFIG_HOME/phos5gui/tcp-ports` (else `~/.config/phos5gui/tcp-ports`). Port 18888 is the default of `pm5 bwm wifi on --port`; if you set another one on the BWM, use that. 18888 is taken from the client source and docs, not measured on a device.
- Bluetooth LE: add `ble:<name|UUID>` to the same two places, for example `ble:Proxmark5`. The `proxmark3` client from nix-proxmark5 v0.2.0 opens the port itself. There is no bridge script and no extra Bluetooth crate.
- Wi-Fi setup: the "WI-FI SETUP" button in the BWM panel runs `pm5 bwm wifi on|status|off` over the active link and offers to switch to the `tcp:` address it finds. Add that address to `tcp-ports` to keep it after the GUI exits.
- Flashing firmware, bootrom and FPGA works over USB only. Over `tcp:` and `ble:` the GUI refuses it.
- macOS asks for Bluetooth access the first time a `ble:` port is used. Allow it for the app that started the GUI (Terminal, or the `.app`). If you denied it, switch it on again under System Settings, Privacy & Security, Bluetooth.
- A BLE link is not encrypted unless the BWM requires pairing. Turn pairing on with the "BLE PAIRING" button in the BWM panel, over USB or `tcp:` (or with `pm5 bwm ble pairing --on -k <pin>`). Without pairing, Wi-Fi setup over BLE is locked: the password is never sent over an unencrypted link, and there is no override. Reading the Wi-Fi status still works.
- BLE pairing: the dialog shows whether pairing is required, whether the PIN is still the factory 123456, and how many devices are bonded. It turns pairing on with a 6-digit PIN, changes the PIN, turns pairing off and forgets all bonded devices. Over BLE a PIN can only be changed when pairing is already on; turning pairing off or forgetting bonds over BLE needs a confirmation. After a PIN change, devices paired before have to forget the BWM and pair again (macOS: System Settings, Bluetooth).
- The Wi-Fi password and the BLE PIN are not kept: the GUI does not log them, and `pm5 bwm wifi on`, `pm5 bwm ble pairing` and `pm5 bwm ble status` (which prints the PIN) run as their own client with `--incognito`, so the client writes them neither to its history nor to its session log. While that client runs, the value is visible in its argument list to other local users (`ps`).

What was tested on a PM5 with BWM from macOS (2026-12-12): `tcp:` over Wi-Fi, `ble:` with the client's own BLE support, and the macOS Bluetooth prompt. Not yet tested on hardware: the Wi-Fi setup dialog, the BLE pairing dialog and their `--incognito` client runs.

## Changes to upstream

`pkgs/phos5gui-unix.patch`, needed because upstream only builds and runs on Windows (to be offered upstream):

- fixes a use-after-move in the non-Windows path that spawns `proxmark3` (upstream does not compile on Linux or macOS without it);
- accepts macOS's `/dev/cu.usbmodem*` ports: detection picks them, and every command was then refused as "Invalid port";
- puts the executable's directory first on PATH, so a `.app` started from Finder finds the client next to it;
- finds the firmware in a macOS `.app`'s `Contents/Resources`;
- always writes logs and dumps to `$XDG_STATE_HOME/phos5gui`, never next to the executable (Home Manager copies the `.app` writable into `~/Applications`), adds `PHOSPHOR_DUMPS_DIR`, and creates the log directory;
- names `proxmark3`, not `proxmark3.exe`, in the log header;
- keeps the card history in `$XDG_DATA_HOME/phos5gui` and moves an existing one over;
- ignores empty or relative `XDG_*` values;
- sends the direct serial NG frames with the CRC the firmware expects (CRC-14443-A, high byte first), so the capabilities probe works and the yellow "Could not verify device capabilities version" banner goes away;
- reads the version status in the shape the backend sends it and treats identical version strings as a match (no false flash prompt);
- shows the PM5 tabs for a device the client reports as "Proxmark5";
- PM5 panels use the firmware's real commands and structs: BWM battery (`bwm_battery_info_t`), CEP (`cep_status_t`), factory info (`CMD_EEPROM_FACTORY_INFO_READ`), RGB colour (`CMD_PM5_RGB_SET`). FPGA status, RGB read-back, power rails and antenna telemetry have no firmware command; their panels say so and send nothing. Upstream used opcodes there that belong to other firmware commands (for example `CMD_FPGA_BITSTREAM_CONFIG_START`, `CMD_PM5_POWERSAVE`, `CMD_ANT_CONTROL_WRITE`);
- the PM5 provisioning flow writes the FPGA image with the client (`pm5 fpga upgrade -f fpga_pm5`, or `hw fpga config` on older clients) and checks it with `hw version`, instead of sending the whole image in one frame.

`pkgs/phos5gui-tcp-transport.patch`, to reach a PM5 BWM over Wi-Fi (tested on a PM5 with BWM from macOS, 2026-12-12):

- accepts `tcp:<host>:<port>` as a port, next to the USB serial ports, for the `proxmark3` client and for the GUI's own NG queries;
- adds `tcp:` ports to the ones device detection tries, after the USB ports (a PM5 that answers on USB is used in preference, it is faster and needs no name lookup), from `PHOSPHOR_TCP_PORTS` and from the file `$XDG_CONFIG_HOME/phos5gui/tcp-ports` (else `~/.config/phos5gui/tcp-ports`). Both take commas or whitespace as separators, the file also allows `#` comments, and both are merged. The file is for starts from Finder or Spotlight, which have no wrapper and no environment. macOS uses `~/.config` too, not `~/Library/Application Support`, so one path works everywhere and no extra crate is needed. As the XDG spec requires, an empty or relative `XDG_CONFIG_HOME` counts as unset; a relative `HOME` means no file is read, so the working directory never decides where it is looked up. The GUI has no field to type a port: its connect step only offers what detection found, so one of these two sources is required. Example:

  ```sh
  mkdir -p ~/.config/phos5gui
  echo 'tcp:192.168.1.77:18888' > ~/.config/phos5gui/tcp-ports
  ```

- skips a `tcp:` candidate that does not accept a connection within 1.5 s, so a switched-off BWM costs one short wait per scan instead of the full tripled detect timeout (about 9 s); a host name such as `Proxmark5.local` gets up to 6 s more for the lookup, because macOS took 4-5 s to resolve the BWM's mDNS name. The GUI resolves a name once per app start and keeps the address until a connection to it fails (see the tcp-resolve-once patch below), so the panels' polls and every spawned `proxmark3` call are not slowed down by the lookup;
- timeouts are three times longer on `tcp:` links;
- firmware, bootrom and FPGA flashing is refused unless the PM5 is connected over USB.

Port 18888 is the default of `pm5 bwm wifi on --port` (`hw bwm wifi --port` in clients before the rename): the client sends it to the BWM as the TCP listen port. In `client/src/cmdbwm.c` of proxmark3 `df01f8a`, the revision nix-proxmark5 v0.2.0 pins, the option reads "TCP / UDP server listen port (default 18888)". The docs name the same default (`doc/md/PM5_Start_Here/PM5-BWM-USAGE.md`). A PM5 with BWM answered on 18888 in a test on 2026-12-12. If the BWM was set up with another `--port`, use that one in `tcp-ports`.

`pkgs/phos5gui-ble.patch`, to reach a PM5 BWM over Bluetooth LE without a bridge (not yet tested on hardware). It applies on top of the tcp-transport patch, adds no crates and so leaves `cargoHash` alone. It needs the `proxmark3` client of nix-proxmark5 v0.2.0, which opens `ble:` ports itself (CoreBluetooth on macOS, BlueZ on Linux); this flake takes that input from the tag `v0.2.0`.
- accepts `ble:<name|UUID>` as a port, for example `ble:Proxmark5` (the BWM's default name) or the peripheral UUID that `proxmark3 --list` prints on macOS. Names and UUIDs may use letters, digits, `.`, `_` and `-`, up to 64 characters. The port is handed to the spawned client as `-p ble:...`, for single commands and for the persistent session;
- lists `ble:` ports in the same two places as `tcp:` ones, `PHOSPHOR_TCP_PORTS` and the `tcp-ports` file (the names stay for compatibility). Detection does not scan for BLE devices by itself: a scan takes seconds, blocks the single BLE link and triggers the system's Bluetooth prompt. A configured `tcp:` port is tried after the USB ports, a `ble:` one after that:
  ```sh
  echo 'ble:Proxmark5' >> ~/.config/phos5gui/tcp-ports
  ```
- the GUI's own NG queries (the PM5 panels, capability probe) do not open `ble:` themselves, the GUI has no BLE stack. They go through the client, which sends the frame with its Lua `core.SendCommandNG` and prints the reply. With the persistent PM5 session running on a `ble:` port, a query is run in that session as `script run phos5gui-ng.lua ...`, so there is no second client and no reconnect. Without a session, each query is relayed through a one-shot `proxmark3 -p ble:... -l phos5gui-ng.lua`, which scans and connects anew. The script is written to the dumps directory (`PHOSPHOR_DUMPS_DIR`) on first use, and a `ble:` session starts the client in that directory so it finds the script;
- the BWM takes one BLE client at a time, so everything on BLE is strictly serialized: all `ble:` ports share one lock (a name and a UUID can be the same device), one NG query runs at a time in the whole app, and a query waits for a command the session is running. A one-shot client (a spawned command or a relayed query without a session) refuses to start while the persistent session holds the link;
- timeouts are three times longer on `ble:` links, with 20 s on top for the client's scan and connect;
- firmware, bootrom and FPGA flashing is refused over BLE, like over `tcp:`;
- adds `src-tauri/Info.plist` with `NSBluetoothAlwaysUsageDescription`, which Tauri merges into the macOS bundle. macOS ties a child process's Bluetooth access to the app that started it, so the app's bundle needs the key for the spawned client; an app without it is ended by the system at the first Bluetooth use.
Not verified: BLE on hardware, the relay script against a real client (the Lua binding is used as documented in the client source), `script run` with the relay script inside a real session, and the Info.plist in a macOS bundle.
`pkgs/phos5gui-wifi-setup.patch`, to set up the BWM's Wi-Fi from the GUI (not yet tested on hardware). It applies on top of the usb-first patch, adds no crates and so leaves `cargoHash` alone. It needs the `proxmark3` client of nix-proxmark5 v0.2.0, whose command tree is `pm5 bwm wifi on|status|off` (checked in `cmdbwm.c` of proxmark3 df01f8a); the older `hw bwm wifi --ssid` spelling is not supported.
- adds a "WI-FI SETUP" button to the BWM panel. The dialog runs `pm5 bwm wifi on --ssid ... --pwd ...`, `pm5 bwm wifi status` and `pm5 bwm wifi off` over the active link (USB, `ble:` or `tcp:`), shows the state and the IP, and offers to switch to `tcp:<ip>:<port>`. The port comes from the client's hint line (18888 by default); `status` does not print it, so a server on another port is only found right after the bring-up. A UDP server is never offered, the GUI has no `udp:` transport. The switch is valid until the GUI exits; add the address to `tcp-ports` to keep it;
- over BLE the dialog asks the BWM first (`pm5 bwm ble status`). If the BWM requires pairing, the setup runs. Otherwise (pairing not required, or the answer cannot be read) the setup is locked, with no override: the form is disabled with the reason, and the backend refuses `pm5 bwm wifi on` on its own check of the BWM. `status` and `off` carry no secret and still work. The changes for this are in the ble-pairing patch below;
- the password is never written to the GUI's log or to the client's files. It lives in the dialog's state until it has been sent. `pm5 bwm wifi on` runs as its own one-shot client with `--incognito` before `-f`, never through the interactive session, so the client keeps the command out of its history and session log (without `--incognito` both would hold the password in plain text). `--pwd <value>` is also blanked in the GUI's session log, the terminal panel and error messages. While that client runs, the password is in its argument list and visible to other local users of the Mac (`ps`). SSID and password are quoted with the one quote kind they do not contain. Values with `;`, control characters, both quote kinds, or `~` as a path (`~`, `~/...`, which the client expands to the home directory) are refused with a message that does not repeat the value;
- the SSID is limited to 32 bytes and the password to 63, as in 802.11 and the client's buffers; an empty password means an open network.
Not verified: the dialog in a running GUI, the commands against a real BWM and whether the Wi-Fi configuration survives a power cycle.

`pkgs/phos5gui-ble-pairing.patch`, BLE pairing from the GUI and a strict rule for secrets over BLE (not yet tested on hardware). It applies on top of the wifi-setup patch and adds no crates. It uses `pm5 bwm ble status|pairing|forget` of the client of nix-proxmark5 v0.2.0 on (checked in `cmdbwm.c` of proxmark3 df01f8a; needs BWM firmware V10):
- adds a "BLE PAIRING" button to the BWM panel. The dialog reads `pm5 bwm ble status` and runs `pm5 bwm ble pairing --on -k <pin>`, `pm5 bwm ble pairing -k <pin>`, `pm5 bwm ble pairing --off` and `pm5 bwm ble forget --all`, then reads the state back. Over BLE the link drops when pairing is switched on or off, so the read-back may fail; the dialog says so;
- the PIN must be exactly 6 digits, as the client requires, and not the factory 123456. Digits only also rules out `;`, quotes and control characters;
- rules per link, checked in the backend against the BWM's own answer: USB and `tcp:` allow everything. Over `ble:` with pairing required, the PIN can be changed; turning pairing off or forgetting bonds needs a confirmation. Over `ble:` without pairing, or when the state cannot be read, setting a PIN or turning pairing on is refused;
- the Wi-Fi setup follows the same rule: over `ble:` without pairing `pm5 bwm wifi on` is refused, with no override (the confirm path of the wifi-setup patch is gone);
- `pm5 bwm ble pairing` and `pm5 bwm ble status` run as one-shot clients with `--incognito` before `-f`, because one carries the PIN and the other prints it. The GUI blanks the PIN in its session log, the terminal panel and error messages: the `-k`/`--key` value of `pm5 bwm ble pairing` and the passkey in the status output. `-k` of other commands (card keys) is left alone. The status returned to the frontend holds no PIN, only whether it is the factory one.
Not verified: the dialog in a running GUI and the commands against a real BWM.

`pkgs/phos5gui-card-blink.patch`, a short LED blink when a scan finds a card (on top of the ble-pairing patch, last in the chain):

- when a scan finds a card, the PM5's RGB LED flashes green three times (`CMD_PM5_RGB_SET`, `[0, 255, 0]`, 200 ms on, then `[0, 0, 0]` for 150 ms), about 1 s in all. `[0, 0, 0]` hands the LED back to the firmware, so the pause shows the firmware's own colour, and the sequence always ends with it, also after an error;
- over `tcp:` the BWM serves one client at a time and may still hold the connection of the `proxmark3` client that just ran the scan. The blink therefore keeps trying for about 2 s (pauses of 100 ms, doubling up to 400 ms) while the port lock is taken or the connection fails, as long as no flash has been acknowledged. Over USB it does not wait. A taken lock or a session client on the port still means no blink;
- a failed or skipped blink is written to the session log (and to the `debug` log, `RUST_LOG=debug`, since the app now installs a logger that reads `RUST_LOG`);
- only the scan wizard blinks (the place where the GUI decides "card found"); reads from the other tabs do not;
- off by default (opt-in), because it touches the PM5 without being asked. It only ever touches a PM5, over USB, `tcp:` (the BWM answers the same frames over Wi-Fi) or `ble:` (through the client, see the card-blink-ble patch below), sends nothing to other devices and nothing while a `proxmark3` client uses the port: neither while the port lock is taken nor while the interactive session's client has the port open. A failed blink is only logged and never changes the scan result;
- on with a file `$XDG_CONFIG_HOME/phos5gui/card-blink` (else `~/.config/phos5gui/card-blink`, on macOS too) whose first word is `on` (`1`, `true`, `yes` and `enabled` work too; `#` starts a comment). Without the file, with an empty file or with any other word it stays off; delete the file or write `off` to switch it off again:
  ```sh
  mkdir -p ~/.config/phos5gui
  echo on > ~/.config/phos5gui/card-blink
  ```

`pkgs/phos5gui-port-flag.patch`, the device port on the command line (on top of the card-blink patch):

- `phosphor --port <port>` (or `--port=<port>`, repeatable) names a device port: `--port tcp:Proxmark5.local:18888`, `--port ble:Proxmark5` or `--port /dev/cu.usbmodem…`. It works through the wrapper and with `open -a "Phosphor 2.2 GUI" --args --port …`;
- values are checked like every port (`transport::is_valid_port`); invalid ones are reported on stderr and ignored;
- order of detection candidates: `--port` first, then USB ports, then `tcp:` ports from `PHOSPHOR_TCP_PORTS` and the `tcp-ports` file, then `ble:` ports. A `--port` value that is also listed elsewhere is tried once, at its place as a `--port`. `--port` goes before USB on purpose: it is the most explicit choice there is, and the USB-before-wireless rule still holds for the configured ports.

`pkgs/phos5gui-upstream-sync.patch`, two fixes taken from the upstream pull requests Dysonian-Lab/Phos5GUI #6 and #7:

- two identical version strings only count as a match if they look like a client or firmware version (`<owner>/<branch>/<tag>` as the first word, each part `[A-Za-z0-9._+-]+`). The same error text on both sides (`?????`, `[!!] timeout`, `a//b`, `no version`) is a mismatch now;
- the dead parsers `parse_rgb_status`, `parse_power_status`, `parse_fpga_status` and `parse_antenna_status` and their tests are gone; the structs stay, the commands still return them.

`pkgs/phos5gui-bwm-poll.patch`, the BWM panel shows values without REFRESH, also over slow links:

- every poll used to invalidate the one before it. Over `tcp:` or `ble:` an answer takes longer than the 5 s interval, so each answer arrived already stale and was dropped, and the panel stayed on "No telemetry yet" until a manual REFRESH. Now an answer is dropped only when the port or the capability changed;
- polls do not overlap: a tick, or REFRESH, while a query is still running waits for that query (REFRESH shows its busy state until it ends).

`pkgs/phos5gui-splash-detect.patch`, device detection no longer waits for the splash screen:

- cause (upstream): the splash screen restarted its whole timer schedule on every phase change, so it cycled between two phases and never ended by itself; the app, and with it the auto-connect, only went on after a key press or click. The timers run once now and the splash ends after about 7 s;
- detection starts at once, behind the splash screen (the wizard state is mounted from the start). The auto-connect of the main view sees it running or finished and does not start a second one.

`pkgs/phos5gui-ble-first-connect.patch`, the first BLE connect survives the macOS passkey prompt:

- a `ble:` candidate gets 45 s instead of 9 s during detection, and the terminal says so ("If macOS asks for the BWM's passkey, enter it"). `ble:` ports are tried last, after USB and `tcp:`, and only if configured, so every other detection keeps its short timeout;
- the error text for "no device answered" names the transport: with a `tcp:` or `ble:` port in play it gives Wi-Fi and BLE hints (device on, same network, passkey, one BLE client at a time) instead of PC mode advice; the terminal and the error screen drop the Windows-only steps (Device Manager, CH340, `proxmark3.exe`) on other systems.

`pkgs/phos5gui-quiet-logs.patch`, a clean session log and no log-file flood:

- the output of a command is written to the session log once, in its "raw output" block; the extra `[out]` lines are gone (the terminal panel still shows it). Messages that are not command output are logged as before;
- the clients the GUI starts to relay its own NG queries over `ble:` (the BWM panel polls every 5 s) run with `--incognito` before `-f`, so they leave no history and no new file in `~/.local/state/proxmark3/logs/`. Commands the user triggers log as before.

`pkgs/phos5gui-tcp-resolve-once.patch`, a `tcp:` host name is resolved once per app start:

- the first lookup of a name such as `Proxmark5.local` (4-5 s with mDNS on macOS) is kept until the GUI exits; the spawned `proxmark3` clients get `-p tcp:<ipv4>:<port>` and the GUI's own NG connections use the same address. The UI, the logs and the per-port lock keep the name from `tcp-ports`. An IPv6-only answer is not passed on (the client's `tcp:` parser takes no IPv6 literal), the client then gets the name;
- the address is looked up again only when it fails: a NG connection that cannot connect looks the name up again and retries once if the answer differs; a command or session start that fails checks whether the cached address still accepts connections and, if not and the name now points elsewhere, runs once more. Nothing is retried while the old address still answers, so no command is repeated by mistake;
- not done: reusing one client session for routine queries (every command is still its own `proxmark3` process).

`pkgs/phos5gui-card-blink-ble.patch`, the card-found blink over `ble:` too (on top of the card-blink patch):

- over `ble:` the blink goes through the client, never through a second BLE connection: as one `script run phos5gui-blink.lua` in the persistent session if that holds the link, otherwise as one `proxmark3 --incognito -p ble:… -l phos5gui-blink.lua` for the whole blink (one connect, not one per frame). The script sends green, waits, sends `[0, 0, 0]` and repeats; the release is sent after every flash, also when the green frame failed. It is written to the dumps directory on first use, like the NG relay script;
- the blink never waits for the link: if the BLE lock is taken, an exchange is running or the session is busy, it is skipped and the reason goes to the session log, with the time a blink took ("Card blink on ble:… took N ms"). A scan right after a blink waits for the port lock like for any client, it does not fail as busy;
- how long the one-shot blink takes without a session is not measured yet (it costs one BLE connect); the log line above is there to measure it.

`pkgs/phos5gui-scan-dedupe.patch`, fewer round trips on connect and scan (on top of the card-blink-ble patch, not last any more):

- a scan of a MIFARE Classic card runs `hf 14a info` once. The scan's first step already has the output; the Classic enrichment reads the PRNG quality from it instead of running the command again. A quick scan, which finds the card with `hf search`, still runs it once, since it has no earlier output. The scan then runs `hf mf info` as before;
- the capabilities probe (`CMD_PING`, `CMD_CAPABILITIES`) runs once per connection. On connect both `check_firmware_version` (wizard) and `evaluate_version_match` (version mediation) asked for it, so the device answered twice: four BLE connects instead of two, and "Layer 1 probe succeeded" twice in the log. The second caller now waits for the first and takes its answer. The answer is kept for 60 s per port and cleared earlier by a new device detection and by firmware flashing, so a flash never leaves the old firmware's answer behind. A failed probe is not kept. After `hw version` the connect still costs one more BLE connect, as before.

`pkgs/phos5gui-ng-payload-limit.patch`, the NG relay refuses payloads over 512 bytes (on top of the scan-dedupe patch, last in the chain):

- the client reads the payload of `core.SendCommandNG` from a hex string and cuts it at 1024 characters, so a frame with more than 512 payload bytes was sent truncated and never got a reply; the GUI then waited for its timeout. `client_ng` now refuses such a frame before it uses the session or starts a client, with an error that names the command, the size and the limit;
- no current caller reaches the limit: the PING of the capabilities probe carries 32 bytes, the RGB frames 3 bytes, all other panel queries none. The limit matters only for future callers, so there is nothing to test on hardware.

Not verified on hardware (Claude does the hardware test on gusto): the saved time over Wi-Fi and BLE, and the log of a real connect.

`tauri.conf.json` is changed at build time: no Windows sidecar and DLLs, only the chosen firmware and the capabilities manifest as resources. The FPGA image comes from the client's own resources.

## Updating

Set `version` in `pkgs/phos5gui.nix` to the new upstream tag, `src.hash`, `npmDeps.hash` and `cargoHash` to `""`, and build once per hash, pasting the printed one. Check that `src-tauri/capabilities/pm5.json` still says `"capabilities_version": 13` and that the `proxmark3-pm5` in `flake.lock` speaks the same version. The client follows nix-proxmark5: `nix flake update proxmark5`.

```sh
nix flake check
nix fmt
```

## Credits

- [Dysonian-Lab/Phos5GUI](https://github.com/Dysonian-Lab/Phos5GUI), GPL-3.0: the GUI.
- [RfidResearchGroup/proxmark3](https://github.com/RfidResearchGroup/proxmark3), GPL-3.0: client and firmware.

The Nix files in this repository are under the MIT license (`LICENSE`).
