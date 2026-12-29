{ inputs, self, ... }:
let
  yubikey = "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIP1SzBK0Kx5/htvjD0egGCCxSDZWzBLI8MKESHlxjuE+AAAACnNzaDpwaXF1ZWw= piquel yubikey 1";
in
{
  flake = {
    nixosConfigurations.piquel = inputs.nixpkgs.lib.nixosSystem {
      modules = [
        self.nixosModules.agent-tools
        self.nixosModules.binary-caches
        self.nixosModules.nvim
        self.nixosModules.zsh
        self.nixosModules.ssh-session
        self.nixosModules.tmux
        self.nixosModules.piquel-cli
        self.nixosModules.piqueld
        self.nixosModules.build-machine
        self.nixosModules.secrets
        self.nixosModules.sccache
        self.nixosModules.rustup
        self.nixosModules.cargo
        # Do not add for now, wait for easy access to nightly
        # Before activating, make sure to move the state directory to the configured location
        #self.nixosModules.t3-code

        self.nixosModules.piquel
      ];
    };
    nixosModules.piquel =
      {
        pkgs,
        config,
        lib,
        ...
      }:
      {
        imports = [
          ./system.nix
        ];

        environment.etc."dotfiles-ghostty/config.ghostty".source = ../../../dotfiles/ghostty/config.ghostty;

        system.activationScripts.ghostty = lib.stringAfter [ "users" ] ''
          install -d -o piquel -g users /home/piquel/.config/ghostty
          ln -sfn /etc/dotfiles-ghostty/config.ghostty /home/piquel/.config/ghostty/config.ghostty
          chown -h piquel:users /home/piquel/.config/ghostty/config.ghostty
        '';

        users = {
          defaultUserShell = pkgs.zsh;
          users.piquel = {
            isNormalUser = true;
            extraGroups = [
              "networkmanager"
              "wheel"
              "docker"
            ]; # "scanner" "lp" ];
            shell = pkgs.zsh;
            packages = self.lib.dotfiles.commonPackages { inherit pkgs; };
            hashedPasswordFile = config.age.secrets.psswd.path;
            openssh.authorizedKeys.keys = [
              "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHVqRluVYJXXoNYyFQzkZm2v2bRnAv/PNuoLRr2G2/Dv piquel@piquel.fr"
              yubikey
              ''cert-authority,principals="piquel" ${yubikey}''
            ];
          };
        };

        nixpkgs = {
          config.allowUnfreePredicate =
            pkg:
            builtins.elem (lib.getName pkg) [
              "claude-code"
              "spotify"
              "jetbrains-toolbox"
              "discord"
              "discord-unwrapped"
              "steam"
              "steam-original"
              "steam-unwrapped"
              "steam-run"
              "obsidian"
            ];
        };

        programs = {
          hyprland = {
            enable = true;
            xwayland.enable = true;
          };
          hyprlock.enable = true;
          steam = {
            enable = true;
            gamescopeSession.enable = true;
            extest.enable = true;
            localNetworkGameTransfers.openFirewall = true;
          };
          xwayland.enable = true;
          nix-index = {
            enable = true;
            enableZshIntegration = true;
            enableBashIntegration = false;
            enableFishIntegration = false;
          };
          git = {
            enable = true;
            lfs.enable = true;
            config = self.lib.dotfiles.gitConfig;
          };
          appimage = {
            enable = true;
            binfmt = true;
          };
        };

        services = {
          openssh = {
            enable = true;
            settings = {
              UsePAM = false;
              PasswordAuthentication = false;
              PermitRootLogin = "no";
              # Only the hybrid post-quantum key exchanges, so no session is
              # classical-only. A client with none of them cannot connect.
              # OpenSSH 9.0 to 9.8 offer sntrup761 only under its
              # `@openssh.com` name.
              KexAlgorithms = [
                "mlkem768x25519-sha256"
                "sntrup761x25519-sha512"
                "sntrup761x25519-sha512@openssh.com"
              ];
            };
          };
          flatpak.enable = true;
          hypridle.enable = true;
          locate = {
            enable = true;
            interval = "weekly";
          };
          tailscale = {
            enable = true;
            # Allow Tailscale's UDP port, for direct connections.
            openFirewall = true;
            # By default Tailscale's own firewall rules accept everything from
            # the tailnet ahead of NixOS's. This keeps its rules out of the way,
            # so NixOS's firewall decides what the tailnet reaches: the ports
            # open on every interface or on `tailscale0`. tailscaled still
            # answers Tailscale Serve (T3 Code, BuildKit) and Taildrop itself, so they
            # need no port. Logging in again with `tailscale up` must repeat
            # this flag.
            extraSetFlags = [ "--netfilter-mode=nodivert" ];
          };
        };

        fonts = {
          enableDefaultPackages = true;
          packages = with pkgs; [ nerd-fonts.jetbrains-mono ];
        };

        virtualisation.docker = {
          enable = true;
        };

        # Docker can exit before deleting the overlay VXLAN links it moves back
        # to the host network namespace on shutdown (moby/moby#49555). A
        # leftover `vx-<vni>-<network>` link then blocks that overlay network
        # with "error creating vxlan interface: file exists" until it is
        # deleted by hand. Docker only creates these links in the host
        # namespace while it runs, so any found before it starts are stale.
        # The `-` prefix keeps a failed cleanup from stopping Docker itself.
        systemd.services.docker.serviceConfig.ExecStartPre = [
          "-${pkgs.writeShellScript "docker-remove-stale-vxlan" ''
            ${pkgs.iproute2}/bin/ip -br link show type vxlan | while read -r link _; do
              case "$link" in
                # Docker names them `vx-%06x-<network ID>`.
                vx-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-?*)
                  echo "removing stale Docker overlay link $link"
                  ${pkgs.iproute2}/bin/ip link delete "$link"
                  ;;
              esac
            done
          ''}"
        ];
      };
  };
}
