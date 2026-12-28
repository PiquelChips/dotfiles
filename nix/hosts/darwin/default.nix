{
  config,
  self,
  username,
  pkgs,
  lib,
  ...
}:
{
  nixpkgs = {
    config.allowUnfreePredicate =
      pkg:
      builtins.elem (lib.getName pkg) [
        "claude-code"
        "obsidian"
      ];
  };

  nix = {
    gc = {
      automatic = true;
      options = "--delete-older-than 10d";
      interval = {
        Weekday = 0;
        Hour = 3;
        Minute = 15;
      };
    };
    optimise.automatic = true;
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      trusted-users = [
        "root"
        "@admin"
        username
      ];
    };
  };

  users.users.${username} = {
    home = "/Users/${username}";
    shell = pkgs.zsh;
  };

  networking.computerName = config.networking.hostName;

  security.pam.services.sudo_local = {
    touchIdAuth = true;
    reattach = true;
  };

  programs.zsh.enable = true;
  environment = {
    shells = [ pkgs.zsh ];
    variables = {
      LANG = "en_US.UTF-8";
      EDITOR = "vim";
      GIT_CONFIG_SYSTEM = "/etc/gitconfig";

      # Rust's Darwin standard library expects Apple's SDK libraries. Use
      # the system Clang instead of the Nix GCC wrapper, whose SDK is
      # missing the libiconv stub used by the Rust linker.
      CARGO_TARGET_AARCH64_APPLE_DARWIN_LINKER = "/usr/bin/clang";
      # Build scripts' C and C++ (the `cc` crate) use the system Clang too:
      # the Nix GCC builds against libstdc++, which Rust's libc++ link
      # can't resolve.
      CC_aarch64_apple_darwin = "/usr/bin/clang";
      CXX_aarch64_apple_darwin = "/usr/bin/clang++";

      ANI_CLI_DOWNLOAD_DIR = "$HOME/Movies/Anime";
    };
    systemPackages = self.lib.dotfiles.commonPackages { inherit pkgs; } ++ [
      # Apple's OpenSSH can't use security keys such as the YubiKey.
      pkgs.openssh
    ];
  };

  environment.etc."gitconfig".text = lib.generators.toGitINI self.lib.dotfiles.gitConfig;

  fonts.packages = with pkgs; [ nerd-fonts.jetbrains-mono ];

  system = {
    activationScripts.postActivation.text = ''
      # SystemUIServer can keep showing Siri after StatusMenuVisible changes.
      /usr/bin/killall -qu ${lib.escapeShellArg config.system.primaryUser} SystemUIServer || true

      # Restore Command-Space for Spotlight and reserve Shift-Command-3 through 6 for AeroSpace.
      spotlight='<dict><key>enabled</key><true/><key>value</key><dict>
        <key>type</key><string>standard</string><key>parameters</key>
        <array><integer>32</integer><integer>49</integer><integer>1048576</integer></array>
      </dict></dict>'
      disabled='<dict><key>enabled</key><false/></dict>'
      launchctl asuser "$(id -u ${username})" sudo -H -u ${username} /usr/bin/defaults write \
        com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add \
        64 "$spotlight" 28 "$disabled" 30 "$disabled" 184 "$disabled" 181 "$disabled"

      sudo -u ${username} mkdir -p \
        "/Users/${username}/Pictures/Screenshots" \
        "/Users/${username}/.config/ghostty" \
        "/Users/${username}/Library/Application Support/com.mitchellh.ghostty" \
        "/Users/${username}/.config/aerospace"

      ln -sfn "/etc/gitconfig" "/Users/${username}/.gitconfig"
      chown -h ${username}:staff "/Users/${username}/.gitconfig"

      ln -sfn "/Users/${username}/dotfiles/config/ghostty/config.ghostty" "/Users/${username}/.config/ghostty/config.ghostty"
      chown -h ${username}:staff "/Users/${username}/.config/ghostty/config.ghostty"

      ln -sfn "/Users/${username}/dotfiles/config/ghostty/config.ghostty" "/Users/${username}/Library/Application Support/com.mitchellh.ghostty/config.ghostty"
      chown -h ${username}:staff "/Users/${username}/Library/Application Support/com.mitchellh.ghostty/config.ghostty"

      ln -sfn "/Users/${username}/dotfiles/config/aerospace/aerospace.toml" "/Users/${username}/.config/aerospace/aerospace.toml"
      chown -h ${username}:staff "/Users/${username}/.config/aerospace/aerospace.toml"

      ardiaConfig="/Users/${username}/.config/ardia/config.json"
      ardiaSource="/Users/${username}/dotfiles/config/ardia/config.json"
      if [[ $(readlink "$ardiaConfig" || true) == "/Users/${username}/dotfiles/dotfiles/ardia/config.json" ]]; then
        sudo -u ${username} ln -sfn "$ardiaSource" "$ardiaConfig"
      elif [[ ! -e "$ardiaConfig" && ! -L "$ardiaConfig" ]]; then
        sudo -u ${username} mkdir -p "$(dirname "$ardiaConfig")"
        sudo -u ${username} ln -s "$ardiaSource" "$ardiaConfig"
      elif [[ ! "$ardiaConfig" -ef "$ardiaSource" ]]; then
        echo "Keeping $ardiaConfig. Merge the shortcut from $ardiaSource to enable Option-Space." >&2
      fi
    '';
    primaryUser = username;
    keyboard = {
      enableKeyMapping = true;
      remapCapsLockToControl = true;
    };
    defaults = {
      controlcenter = {
        AirDrop = false;
        BatteryShowPercentage = true;
        Bluetooth = false;
        Display = false;
        FocusModes = false;
        Sound = false;
      };
      CustomUserPreferences =
        let
          byHost = "${config.users.users.${username}.home}/Library/Preferences/ByHost";
        in
        {
          "com.apple.Passwords".EnableMenuBarExtra = true;
          "com.apple.Siri".StatusMenuVisible = false;
          "com.apple.TextInputMenu".visible = false;
          "com.apple.TextInputMenuAgent"."NSStatusItem VisibleCC Item-0" = false;
          "${byHost}/com.apple.Spotlight".MenuItemHidden = true;
          "${byHost}/com.apple.controlcenter" = {
            # Hide the menu bar icons without disabling the controls.
            KeyboardBrightness = 8;
            Spotlight = 8;
            # Show When Active. The nix-darwin boolean only offers Always Show or hidden.
            NowPlaying = 2;
          };
        };
      desktopservices = {
        DSDontWriteNetworkStores = true;
        DSDontWriteUSBStores = true;
      };
      dock = {
        autohide = true;
        autohide-delay = 2.0;
        expose-animation-duration = 0.1;
        mru-spaces = false;
        persistent-apps = [ ];
        show-recents = false;
      };
      finder = {
        AppleShowAllExtensions = true;
        AppleShowAllFiles = true;
        FXPreferredViewStyle = "Nlsv";
        ShowPathbar = true;
        ShowStatusBar = true;
        _FXShowPosixPathInTitle = true;
      };
      hitoolbox.AppleFnUsageType = "Do Nothing";
      menuExtraClock = {
        Show24Hour = true;
        ShowDate = 1;
        ShowDayOfWeek = true;
        ShowSeconds = false;
      };
      NSGlobalDomain = {
        AppleInterfaceStyle = "Dark";
        AppleKeyboardUIMode = 2;
        ApplePressAndHoldEnabled = false;
        InitialKeyRepeat = 15;
        KeyRepeat = 2;
        NSAutomaticCapitalizationEnabled = false;
        NSAutomaticDashSubstitutionEnabled = false;
        NSAutomaticInlinePredictionEnabled = false;
        NSAutomaticPeriodSubstitutionEnabled = true;
        NSAutomaticQuoteSubstitutionEnabled = false;
        NSAutomaticSpellingCorrectionEnabled = false;
        NSStatusItemSpacing = 8;
        NSStatusItemSelectionPadding = 4;
        NSWindowResizeTime = 0.1;
        _HIHideMenuBar = false;
        "com.apple.keyboard.fnState" = false;
      };
      smb.NetBIOSName = config.networking.hostName;
      trackpad = {
        Clicking = true;
        TrackpadRightClick = true;
        TrackpadThreeFingerDrag = true;
      };
      WindowManager = {
        EnableStandardClickToShowDesktop = false;
        EnableTilingByEdgeDrag = false;
        EnableTilingOptionAccelerator = false;
        EnableTopTilingByEdgeDrag = false;
        StandardHideWidgets = true;
      };
    };
  };

  homebrew = {
    enable = true;
    onActivation = {
      autoUpdate = true;
      cleanup = "zap";
      upgrade = true;
    };
    casks = [
      # Env
      "ardia"
      "zen"
      "nikitabobko/tap/aerospace"
      "ladybird"
      "shottr"
      "yubico-authenticator"

      # Dev
      "blender"
      "ghostty"
      "t3-code@nightly"
      "tailscale-app"

      # Games
      "steam"
      "epic-games"
      "heroic"
      "hytale"

      "discord"
      "spotify"
      "obsidian"
      "iina"
      "slack"
    ];
  };

  # Temporary workaround for nix-darwin manual generation breakage with the
  # currently pinned nixpkgs/nixos-render-docs combination.
  documentation.enable = false;
  system.tools.darwin-uninstaller.enable = false;
}
