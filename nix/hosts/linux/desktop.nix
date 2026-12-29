{ pkgs, username, ... }:
let
  hypr = ../../../config/hypr;
  files = builtins.attrNames (removeAttrs (builtins.readDir hypr) [ "hyprpaper.conf" ]);
in
{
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
    appimage = {
      enable = true;
      binfmt = true;
    };
  };

  services = {
    flatpak.enable = true;
    hypridle.enable = true;
  };

  fonts = {
    enableDefaultPackages = true;
    packages = with pkgs; [ nerd-fonts.jetbrains-mono ];
  };

  users.users.${username}.packages = with pkgs; [
    hyprlauncher
    hyprpaper
    hyprpolkitagent
    hyprpwcenter
    hyprtoolkit
    pwvucontrol

    wl-clipboard
    feh
    grim
    slurp
    swappy

    blender
    discord
    firefox
    ghostty
    heroic
    jetbrains-toolbox
    obsidian
    prismlauncher
    spotify
  ];

  environment.systemPackages = with pkgs; [
    alsa-scarlett-gui
    ghostty.terminfo
    xdg-user-dirs
  ];

  environment.etc = {
    "dotfiles-ghostty/config.ghostty".source = ../../../config/ghostty/config.ghostty;
    "dotfiles-hypr".source = hypr;
  };

  systemd.user.services.systemd-tmpfiles-setup.preStart = ''
    dir="$HOME/.config/hypr"
    if [[ "$USER" == "${username}" && "$(readlink "$dir")" == ../dotfiles/dotfiles/hypr ]]; then
      unlink "$dir"
    fi
  '';

  systemd.user.tmpfiles.users.${username}.rules = [
    "L %h/.config/ghostty/config.ghostty - - - - /etc/dotfiles-ghostty/config.ghostty"
  ]
  ++ map (file: "L %h/.config/hypr/${file} - - - - /etc/dotfiles-hypr/${file}") files;
}
