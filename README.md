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

## Changes to upstream

`pkgs/phos5gui-unix.patch`, needed because upstream only builds for Windows:

- fixes a use-after-move in the non-Windows path that spawns `proxmark3` (upstream does not compile on Linux or macOS without it);
- adds `PHOSPHOR_DUMPS_DIR`, since upstream writes dumps next to its executable, which is read-only in the Nix store.

`pkgs/phos5gui-tcp-transport.patch`, to reach a PM5 BWM over Wi-Fi (not yet tested on hardware):

- accepts `tcp:<host>:<port>` as a port, next to the USB serial ports, for the `proxmark3` client and for the GUI's own NG queries (the BWM listens on port 18888);
- `PHOSPHOR_TCP_PORTS` (comma or space separated) adds `tcp:` ports to the ones device detection tries, first in line;
- timeouts are three times longer on `tcp:` links;
- firmware, bootrom and FPGA flashing is refused unless the PM5 is connected over USB.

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
