# Changelog

## v0.1.12 – 2026-12-21

The NG payload limit leaves the BLE relay again.

- Patch `phos5gui-ng-payload-limit` removed: it only worked around a proxmark3 client limit, now reported as RfidResearchGroup/proxmark3#4156, and Dysonian-Lab/Phos5GUI#17 no longer carries it.

## v0.1.11 – 2026-12-15

The BLE relay rejects oversized NG payloads.

- The BLE relay refuses NG payloads over 512 bytes (new patch `phos5gui-ng-payload-limit`).

## v0.1.10 – 2026-12-14

Fewer redundant device queries per scan.

- One `hf 14a info` per scan and one capabilities probe per connection.

## v0.1.9 – 2026-12-13

BLE and slow-link fixes.

- Card-found blink also works over BLE; the first BLE connect works while macOS asks for the PIN.
- Device detection runs during the splash screen; the BWM panel polls sensibly over slow links.
- The `tcp:` host name is resolved once per app start; the session log is written once and relay clients are quiet.
- Version check and parsers fixed; `phosphor` gets a `--port` flag for the device port.

## v0.1.8 – 2026-12-13

PM5 LED blink when a scan finds a card.

- The blink flashes three times, skips an active session, retries over `tcp:`, logs failures and never uses `ble:`.

## v0.1.7 – 2026-12-13

Wi-Fi setup and BLE pairing.

- New Wi-Fi setup dialog over the active link (`pm5 bwm wifi`); the password only goes through an `--incognito` one-shot client.
- BLE pairing dialog; no Wi-Fi setup over an unpaired BLE link.
- README section for Wi-Fi and BLE use.

## v0.1.6 – 2026-12-13

- Detection tries USB ports before `tcp:` and `ble:`.

## v0.1.5 – 2026-12-13

- `proxmark3-pm5` from nix-proxmark5 v0.2.2 (`core.sd` for Lua).
- The fallback port list is used only for an empty enumeration; ports that cannot be a PM3 stay out of the detection sweep.

## v0.1.4 – 2026-12-12

- `proxmark3-pm5` from nix-proxmark5 v0.2.1 (XDG paths); logs and dumps always go to XDG paths on macOS and Linux.
- The PM5 FPGA is written once with `pm5 fpga upgrade` and the long timeout.
- `ble:` ports and NG queries go through the client session, no bridge.

## v0.1.3 – 2026-12-12

- `tcp:<host>:<port>` is accepted as a transport, also with mDNS host names; new tcp-ports config file and a fast reachability check.
- The tcp-ports path follows the XDG rule strictly (a relative `HOME` is refused).
- AGENTS.md: the XDG Base Directory spec is mandatory.

## v0.1.2 – 2026-12-12

- Works when the `.app` is started from Finder or Spotlight; macOS ports, XDG paths and configurable firmware.
- Fixed NG frame CRC (high byte first) and identical-version comparison.
- Panels use the firmware's real PM5 commands, PM5 tabs show for a device reported as Proxmark5, and the version status is read as the backend sends it.
- The old card history is moved, not copied.

## v0.1.1 – 2026-12-12

- Links nixpkgs' sqlite; README notes that aarch64-darwin is tested.

## v0.1.0 – 2026-12-12

Initial release: Phos5GUI 2.2.3 built from source with Tauri, driving `proxmark3-pm5` from nix-proxmark5 with matching firmware for both PM5 variants.

- Package, app, overlay and NixOS module.
