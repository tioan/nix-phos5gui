# programs.phos5gui: the GUI, plus what a PM5 on USB needs on NixOS: the
# proxmark3 udev rules (ModemManager keeps its hands off the port, the port
# belongs to group dialout) and that group for the users you name.
{ packages }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.phos5gui;
  own = packages.${pkgs.stdenv.hostPlatform.system};
in
{
  options.programs.phos5gui = {
    enable = lib.mkEnableOption "Phos5GUI, the Proxmark5 desktop GUI";
    package = lib.mkOption {
      type = lib.types.package;
      default = own.phos5gui;
      defaultText = lib.literalExpression "nix-phos5gui.packages.\${system}.phos5gui";
      description = "The Phos5GUI package.";
    };
    firmwareVariants = lib.mkOption {
      type = lib.types.listOf (
        lib.types.enum [
          "standard"
          "bwm"
        ]
      );
      default = [
        "standard"
        "bwm"
      ];
      example = [ "bwm" ];
      description = ''
        PM5 firmware the GUI offers to flash, built from the client's source.
        "bwm" comes with the client; "standard" is a second proxmark3 build.
        [ ] leaves the firmware out.
      '';
    };
    users = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "alice" ];
      description = "Users added to group dialout, so they can open the PM5's serial port.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      (cfg.package.override { inherit (cfg) firmwareVariants; })
    ];
    services.udev.packages = [ cfg.package.passthru.proxmark3-pm5 ];
    users.users = lib.genAttrs cfg.users (_: {
      extraGroups = [ "dialout" ];
    });
  };
}
