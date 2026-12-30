{
  config,
  lib,
  pkgs,
  username,
  ...
}:
let
  cfg = config.programs.xcode;
  sdks = {
    iOS = "iphonesimulator";
    watchOS = "watchsimulator";
    tvOS = "appletvsimulator";
    visionOS = "xrsimulator";
  };
  version = if cfg.version == "latest" then "--latest" else lib.escapeShellArg cfg.version;
  setup = pkgs.writeShellApplication {
    name = "setup-xcode";
    runtimeInputs = [ pkgs.jq ];
    text = ''
      cd "$HOME"
      ${lib.escapeShellArg config.homebrew.prefix}/bin/xcodes install --select ${version}
      if ! xcodebuild -checkFirstLaunchStatus; then
        sudo /usr/bin/xcodebuild -runFirstLaunch
      fi

      ${lib.optionalString (cfg.platforms != [ ]) ''
        runtimes=$(xcrun simctl list runtimes --json)

        install_runtime() {
          local platform=$1 sdk=$2 version
          if version=$(xcrun --sdk "$sdk" --show-sdk-version) &&
            jq -e --arg os "$platform" --arg version "$version" '
              def majorMinor: split(".")[:2];
              any(.runtimes[]; .isAvailable and (.name | startswith($os + " "))
                and (.version | majorMinor) == ($version | majorMinor))
            ' <<< "$runtimes" >/dev/null; then
            return
          fi
          xcodebuild -downloadPlatform "$platform"
        }

        ${lib.concatMapStringsSep "\n" (os: "install_runtime ${os} ${sdks.${os}}") (
          lib.unique cfg.platforms
        )}
      ''}
    '';
  };
in
{
  options.programs.xcode = {
    enable = lib.mkEnableOption "Xcode and its simulator runtimes";
    version = lib.mkOption {
      type = lib.types.strMatching "latest|[0-9]+([.][0-9]+){1,2}";
      default = "latest";
      description = "Stable Xcode version to install and select, or latest for the newest release.";
    };
    platforms = lib.mkOption {
      type = lib.types.listOf (lib.types.enum (builtins.attrNames sdks));
      default = [ ];
      description = "Platforms to install simulator runtimes for.";
    };
  };

  config = lib.mkIf cfg.enable {
    homebrew.brews = [ "xcodes" ];
    system.activationScripts.postActivation.text = lib.mkAfter ''
      sudo -H -u ${lib.escapeShellArg username} ${lib.getExe setup}
    '';
  };
}
