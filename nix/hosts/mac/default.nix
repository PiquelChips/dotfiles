{ inputs, self, ... }:
let
  macModule =
    {
      pkgs,
      lib,
      ...
    }:
    {
      nixpkgs = {
        hostPlatform = "aarch64-darwin";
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
            "ronan"
          ];
        };
      };

      users.users.ronan = {
        home = "/Users/ronan";
        shell = pkgs.zsh;
      };

      networking.hostName = "piquel-darwin";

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
          ln -sfn "/etc/gitconfig" "/Users/ronan/.gitconfig"
          chown -h ronan:staff "/Users/ronan/.gitconfig"

          mkdir -p "/Users/ronan/.config/ghostty"
          ln -sfn "/Users/ronan/dotfiles/dotfiles/ghostty/config.ghostty" "/Users/ronan/.config/ghostty/config.ghostty"
          chown -h ronan:staff "/Users/ronan/.config/ghostty/config.ghostty"

          mkdir -p "/Users/ronan/Library/Application Support/com.mitchellh.ghostty"
          ln -sfn "/Users/ronan/dotfiles/dotfiles/ghostty/config.ghostty" "/Users/ronan/Library/Application Support/com.mitchellh.ghostty/config.ghostty"
          chown -h ronan:staff "/Users/ronan/Library/Application Support/com.mitchellh.ghostty/config.ghostty"

          mkdir -p "/Users/ronan/.config/aerospace"
          ln -sfn "/Users/ronan/dotfiles/dotfiles/aerospace/aerospace.toml" "/Users/ronan/.config/aerospace/aerospace.toml"
          chown -h ronan:staff "/Users/ronan/.config/aerospace/aerospace.toml"
        '';
        primaryUser = "ronan";
        stateVersion = 6;
        keyboard = {
          enableKeyMapping = true;
          remapCapsLockToControl = true;
        };
        defaults = {
          controlcenter = {
            AirDrop = false;
            BatteryShowPercentage = true;
            Bluetooth = true;
            Display = false;
            FocusModes = false;
            NowPlaying = true;
            Sound = true;
          };
          desktopservices.DSDontWriteNetworkStores = true;
          dock.autohide = true;
          finder = {
            AppleShowAllExtensions = true;
            FXPreferredViewStyle = "Nlsv";
            ShowPathbar = true;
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
            NSAutomaticPeriodSubstitutionEnabled = false;
            NSAutomaticQuoteSubstitutionEnabled = false;
            NSAutomaticSpellingCorrectionEnabled = false;
            NSStatusItemSpacing = 8;
            NSStatusItemSelectionPadding = 4;
            _HIHideMenuBar = false;
            "com.apple.keyboard.fnState" = true;
          };
          trackpad = {
            Clicking = true;
            TrackpadRightClick = true;
            TrackpadThreeFingerDrag = true;
          };
          WindowManager = {
            EnableStandardClickToShowDesktop = false;
            EnableTilingByEdgeDrag = false;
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
          "zen"
          "raycast"
          "nikitabobko/tap/aerospace"
          "ladybird"

          # Dev
          "blender"
          "ghostty"
          "t3-code@nightly"
          "shottr"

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
    };
in
{
  flake.darwinConfigurations = {
    mac = inputs.nix-darwin.lib.darwinSystem {
      specialArgs = { inherit inputs self; };
      modules = [
        self.darwinModules.agent-tools
        self.darwinModules.binary-caches
        self.darwinModules.nvim
        self.darwinModules.zsh
        self.darwinModules.tmux
        self.darwinModules.piquel-cli
        self.darwinModules.piqueld
        self.darwinModules.sccache
        self.darwinModules.cargo
        macModule
      ];
    };
  };
}
