{
  description = "Phos5GUI for Nix: the Proxmark5 desktop GUI, driving the proxmark3-pm5 client and firmware from nix-proxmark5";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    proxmark5 = {
      # v0.2.2 pins a proxmark3 client with the native CoreBluetooth transport
      # (`-p ble:<name|UUID>`), the `pm5 bwm` command names, XDG paths and core.sd() for Lua scripts.
      url = "github:tioan/nix-proxmark5/v0.2.2";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      proxmark5,
    }:
    let
      inherit (nixpkgs) lib;
      systems = [
        "aarch64-darwin"
        "x86_64-linux"
        "aarch64-linux"
      ];
      forSystems = f: lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
      packagesFor = pkgs: rec {
        phos5gui = pkgs.callPackage ./pkgs/phos5gui.nix {
          inherit (proxmark5.packages.${pkgs.stdenv.hostPlatform.system}) proxmark3-pm5;
        };
        default = phos5gui;
      };
    in
    {
      packages = forSystems packagesFor;

      apps = forSystems (pkgs: rec {
        phos5gui = {
          type = "app";
          program = lib.getExe (packagesFor pkgs).phos5gui;
          meta.description = "Start the Phos5GUI desktop app";
        };
        default = phos5gui;
      });

      # For a flake that brings its own nixpkgs: pkgs.phos5gui (and
      # pkgs.proxmark3-pm5 from nix-proxmark5), built against that nixpkgs.
      overlays.default = lib.composeExtensions proxmark5.overlays.default (
        final: _prev: {
          phos5gui = final.callPackage ./pkgs/phos5gui.nix { };
        }
      );

      # programs.phos5gui.enable: the GUI, the proxmark3 udev rules and
      # serial access for the users you name.
      nixosModules.default = import ./nixos-module.nix { inherit (self) packages; };

      checks = forSystems (
        pkgs:
        let
          own = packagesFor pkgs;
          # The module, evaluated (not built) on a minimal system.
          nixosConfig =
            (nixpkgs.lib.nixosSystem {
              modules = [
                self.nixosModules.default
                {
                  nixpkgs.hostPlatform = pkgs.stdenv.hostPlatform.system;
                  boot.loader.grub.enable = false;
                  fileSystems."/" = {
                    device = "none";
                    fsType = "tmpfs";
                  };
                  system.stateVersion = "26.05";
                  users.users.alice.isNormalUser = true;
                  programs.phos5gui = {
                    enable = true;
                    users = [ "alice" ];
                  };
                }
              ];
            }).config;
        in
        {
          inherit (own) phos5gui;
          # The wrapper finds the client and the firmware for both variants;
          # no display or device needed.
          smoke = pkgs.runCommand "nix-phos5gui-smoke" { } ''
            bin=${lib.getExe own.phos5gui}
            test -x "$bin"
            grep -q '${own.phos5gui.proxmark3-pm5}/bin' "$bin"
            res="${own.phos5gui}/${own.phos5gui.resourceDir}"
            grep -q TAURI_RESOURCE_DIR "$bin"
            for v in standard bwm; do
              test -f "$res/firmware/pm5/$v/bootrom.elf"
              test -f "$res/firmware/pm5/$v/fullimage.elf"
            done
            # Standard and BWM images differ: two builds, not one copied twice.
            ! cmp -s "$res/firmware/pm5/standard/fullimage.elf" "$res/firmware/pm5/bwm/fullimage.elf"
            touch $out
          '';
          # firmwareVariants: only what was asked for ends up in the bundle,
          # and the app still builds with none.
          firmware-variants =
            let
              bwmOnly = own.phos5gui.override { firmwareVariants = [ "bwm" ]; };
              none = own.phos5gui.override { firmwareVariants = [ ]; };
            in
            pkgs.runCommand "nix-phos5gui-firmware-variants" { } ''
              res="${bwmOnly}/${bwmOnly.resourceDir}"
              test -f "$res/firmware/pm5/bwm/fullimage.elf"
              test ! -e "$res/firmware/pm5/standard"
                res="${none}/${none.resourceDir}"
              test ! -e "$res/firmware"
              test -f "$res/capabilities/pm5.json"
              touch $out
            '';
        }
        // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
          # Package, udev rules and dialout group end up in the system.
          nixos-module =
            assert builtins.elem own.phos5gui nixosConfig.environment.systemPackages;
            assert builtins.elem own.phos5gui.proxmark3-pm5 nixosConfig.services.udev.packages;
            assert builtins.elem "dialout" nixosConfig.users.users.alice.extraGroups;
            pkgs.runCommand "nix-phos5gui-nixos-module" { } "touch $out";
        }
      );

      formatter = forSystems (pkgs: pkgs.nixfmt-tree);
    };
}
