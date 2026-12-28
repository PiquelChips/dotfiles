{
  lib,
  pkgs,
  self,
  username,
  ...
}:
{
  imports = [
    self.nixosModules.rustup
    ./system.nix
    ./desktop.nix
  ];

  users = {
    defaultUserShell = pkgs.zsh;
    users.${username} = {
      isNormalUser = true;
      extraGroups = [
        "networkmanager"
        "wheel"
        "docker"
      ]; # "scanner" "lp" ];
      shell = pkgs.zsh;
      packages = self.lib.dotfiles.commonPackages { inherit pkgs; };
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
}
