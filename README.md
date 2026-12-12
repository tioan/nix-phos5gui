# nix-phos5gui

[Phos5GUI](https://github.com/Dysonian-Lab/Phos5GUI) (Phosphor) for Nix: the Proxmark5 desktop GUI for identifying, emulating and cloning LF/HF cards, built from source with Tauri.

Upstream ships only a Windows build, with a patched `proxmark3.exe`, its DLLs and prebuilt firmware in the repository. This flake uses none of that. The GUI drives `proxmark3` from [nix-proxmark5](https://github.com/tioan/nix-proxmark5)'s `proxmark3-pm5`, and the firmware it offers to flash is built from the same proxmark3 commit, once per PM5 variant (standard and BWM). Client and firmware always match.

| Output | What it is |
|---|---|
| `packages.<system>.phos5gui` | `phosphor`, the GUI, with `proxmark3-pm5` on its PATH and matching firmware for both variants |
| `packages.<system>.default` | `phos5gui` |
| `apps.<system>.default` | starts the GUI |
| `overlays.default` | `pkgs.phos5gui` and `pkgs.proxmark3-pm5`, built against your nixpkgs |
| `nixosModules.default` | `programs.phos5gui`: the GUI, the proxmark3 udev rules and group `dialout` for the users you name |

Systems: `x86_64-linux`, `aarch64-linux`, `aarch64-darwin`. Tested on x86_64-linux and aarch64-darwin: it builds, `nix flake check` passes and the GUI window comes up (without a PM5 attached). aarch64-linux evaluates but has not been built yet.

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
- Card history (SQLite): `~/.local/share/com.phosphor.app` on Linux, `~/Library/Application Support/com.phosphor.app` on macOS.

On macOS, start the GUI with `phosphor` (or `nix run`), not by double-clicking the `.app`: only the wrapper sets the PATH to the client and the firmware location.

## Firmware

The GUI expects a PM5 with `CAPABILITIES_VERSION` 13 (`hw version`). If the PM5 still runs firmware from another build, such as upstream's Windows release, flash the matching firmware first, from the GUI or with nix-proxmark5's `pm3-flash-bootrom` and `pm3-flash-fullimage`.

## Wi-Fi and Bluetooth LE
A PM5 BWM can be used without a cable. This is the short version for users; the patch notes under "Changes to upstream" have the details.
- Wi-Fi: add `tcp:<host>:<port>` to `PHOSPHOR_TCP_PORTS` or to `$XDG_CONFIG_HOME/phos5gui/tcp-ports` (else `~/.config/phos5gui/tcp-ports`). Port 18888 is the default of `pm5 bwm wifi on --port`; if you set another one on the BWM, use that. 18888 is taken from the client source and docs, not measured on a device.
- Bluetooth LE: add `ble:<name|UUID>` to the same two places, for example `ble:Proxmark5`. The `proxmark3` client from nix-proxmark5 v0.2.0 opens the port itself. There is no bridge script and no extra Bluetooth crate.
- Wi-Fi setup: the "WI-FI SETUP" button in the BWM panel runs `pm5 bwm wifi on|status|off` over the active link and offers to switch to the `tcp:` address it finds. Add that address to `tcp-ports` to keep it after the GUI exits.
- Flashing firmware, bootrom and FPGA works over USB only. Over `tcp:` and `ble:` the GUI refuses it.
- macOS asks for Bluetooth access the first time a `ble:` port is used. Allow it for the app that started the GUI (Terminal, or the `.app`). If you denied it, switch it on again under System Settings, Privacy & Security, Bluetooth.
- A BLE link is not encrypted unless the BWM requires pairing. The setup dialog warns about this and sends the Wi-Fi password only after you confirm. Do the Wi-Fi setup over USB if you can.

What was tested: the patches apply and the package builds. What was not: Wi-Fi, BLE and the setup dialog on a real BWM, and the macOS Bluetooth prompt. Treat all three as untested on hardware.

## Changes to upstream

`pkgs/phos5gui-unix.patch`, needed because upstream only builds for Windows:

- fixes a use-after-move in the non-Windows path that spawns `proxmark3` (upstream does not compile on Linux or macOS without it);
- adds `PHOSPHOR_DUMPS_DIR`, since upstream writes dumps next to its executable, which is read-only in the Nix store.

`pkgs/phos5gui-tcp-transport.patch`, to reach a PM5 BWM over Wi-Fi (not yet tested on hardware):

- accepts `tcp:<host>:<port>` as a port, next to the USB serial ports, for the `proxmark3` client and for the GUI's own NG queries;
- adds `tcp:` ports to the ones device detection tries, first in line, from `PHOSPHOR_TCP_PORTS` and from the file `$XDG_CONFIG_HOME/phos5gui/tcp-ports` (else `~/.config/phos5gui/tcp-ports`). Both take commas or whitespace as separators, the file also allows `#` comments, and both are merged. The file is for starts from Finder or Spotlight, which have no wrapper and no environment. macOS uses `~/.config` too, not `~/Library/Application Support`, so one path works everywhere and no extra crate is needed. As the XDG spec requires, an empty or relative `XDG_CONFIG_HOME` counts as unset; a relative `HOME` means no file is read, so the working directory never decides where it is looked up. The GUI has no field to type a port: its connect step only offers what detection found, so one of these two sources is required. Example:

  ```sh
  mkdir -p ~/.config/phos5gui
  echo 'tcp:192.168.1.77:18888' > ~/.config/phos5gui/tcp-ports
  ```

- skips a `tcp:` candidate that does not accept a connection within 1.5 s, so a switched-off BWM costs one short wait per scan instead of the full tripled detect timeout (about 9 s);
- timeouts are three times longer on `tcp:` links;
- firmware, bootrom and FPGA flashing is refused unless the PM5 is connected over USB.

Port 18888 is the default of `pm5 bwm wifi on --port` (`hw bwm wifi --port` in clients before the rename): the client sends it to the BWM as the TCP listen port. In `client/src/cmdbwm.c` of proxmark3 `df01f8a`, the revision nix-proxmark5 v0.2.0 pins, the option reads "TCP / UDP server listen port (default 18888)". The docs name the same default (`doc/md/PM5_Start_Here/PM5-BWM-USAGE.md`). The BWM firmware ships as a binary and nothing here has been measured on a device, so treat it as documented, not confirmed on hardware. If the BWM was set up with another `--port`, use that one in `tcp-ports`.

`pkgs/phos5gui-ble.patch`, to reach a PM5 BWM over Bluetooth LE without a bridge (not yet tested on hardware). It applies on top of the tcp-transport patch, adds no crates and so leaves `cargoHash` alone. It needs the `proxmark3` client of nix-proxmark5 v0.2.0, which opens `ble:` ports itself (CoreBluetooth on macOS, BlueZ on Linux); this flake takes that input from the tag `v0.2.0`.
- accepts `ble:<name|UUID>` as a port, for example `ble:Proxmark5` (the BWM's default name) or the peripheral UUID that `proxmark3 --list` prints on macOS. Names and UUIDs may use letters, digits, `.`, `_` and `-`, up to 64 characters. The port is handed to the spawned client as `-p ble:...`, for single commands and for the persistent session;
- lists `ble:` ports in the same two places as `tcp:` ones, `PHOSPHOR_TCP_PORTS` and the `tcp-ports` file (the names stay for compatibility). Detection does not scan for BLE devices by itself: a scan takes seconds, blocks the single BLE link and triggers the system's Bluetooth prompt. A configured `ble:` port is tried after the USB ports, a `tcp:` one before them:
  ```sh
  echo 'ble:Proxmark5' >> ~/.config/phos5gui/tcp-ports
  ```
- the GUI's own NG queries (the PM5 panels, capability probe) do not open `ble:` themselves, the GUI has no BLE stack. They go through the client, which sends the frame with its Lua `core.SendCommandNG` and prints the reply. With the persistent PM5 session running on a `ble:` port, a query is run in that session as `script run phos5gui-ng.lua ...`, so there is no second client and no reconnect. Without a session, each query is relayed through a one-shot `proxmark3 -p ble:... -l phos5gui-ng.lua`, which scans and connects anew. The script is written to the dumps directory (`PHOSPHOR_DUMPS_DIR`) on first use, and a `ble:` session starts the client in that directory so it finds the script;
- the BWM takes one BLE client at a time, so everything on BLE is strictly serialized: all `ble:` ports share one lock (a name and a UUID can be the same device), one NG query runs at a time in the whole app, and a query waits for a command the session is running. A one-shot client (a spawned command or a relayed query without a session) refuses to start while the persistent session holds the link;
- timeouts are three times longer on `ble:` links, with 20 s on top for the client's scan and connect;
- firmware, bootrom and FPGA flashing is refused over BLE, like over `tcp:`;
- adds `src-tauri/Info.plist` with `NSBluetoothAlwaysUsageDescription`, which Tauri merges into the macOS bundle. macOS ties a child process's Bluetooth access to the app that started it, so the app's bundle needs the key for the spawned client; an app without it is ended by the system at the first Bluetooth use.
Not verified: BLE on hardware, the relay script against a real client (the Lua binding is used as documented in the client source), `script run` with the relay script inside a real session, and the Info.plist in a macOS bundle.
`pkgs/phos5gui-wifi-setup.patch`, to set up the BWM's Wi-Fi from the GUI (not yet tested on hardware). It applies on top of the ble patch, adds no crates and so leaves `cargoHash` alone. It needs the `proxmark3` client of nix-proxmark5 v0.2.0, whose command tree is `pm5 bwm wifi on|status|off` (checked in `cmdbwm.c` of proxmark3 df01f8a); the older `hw bwm wifi --ssid` spelling is not supported.
- adds a "WI-FI SETUP" button to the BWM panel. The dialog runs `pm5 bwm wifi on --ssid ... --pwd ...`, `pm5 bwm wifi status` and `pm5 bwm wifi off` over the active link (USB, `ble:` or `tcp:`), shows the state and the IP, and offers to switch to `tcp:<ip>:<port>`. The port comes from the client's hint line (18888 by default); `status` does not print it, so a server on another port is only found right after the bring-up. A UDP server is never offered, the GUI has no `udp:` transport. The switch is valid until the GUI exits; add the address to `tcp-ports` to keep it;
- over BLE the dialog warns that the link is not encrypted (unless the BWM requires pairing) and the backend refuses to send the password until the user has confirmed it. Prefer USB for the setup;
- the password is never stored or logged. It lives in the dialog's state until it has been sent, and `--pwd <value>` is blanked in the session log, the terminal panel and error messages. SSID and password are quoted with the one quote kind they do not contain. Values with `;`, control characters, both quote kinds, or `~` as a path (`~`, `~/...`, which the client expands to the home directory) are refused with a message that does not repeat the value;
- the SSID is limited to 32 bytes and the password to 63, as in 802.11 and the client's buffers; an empty password means an open network.
Not verified: the dialog in a running GUI, the commands against a real BWM and whether the Wi-Fi configuration survives a power cycle.
`tauri.conf.json` is changed at build time: no Windows sidecar and DLLs, only the firmware tree and the capabilities manifest as resources.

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
