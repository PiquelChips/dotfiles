{ username, ... }:
let
  hypr = ../../../config/hypr;
  files = builtins.attrNames (removeAttrs (builtins.readDir hypr) [ "hyprpaper.conf" ]);
in
{
  environment.etc = {
    "dotfiles-ghostty/config.ghostty".source = ../../../config/ghostty/config.ghostty;
    "dotfiles-hypr".source = hypr;
  };

  systemd.user.tmpfiles.users.${username}.rules = [
    "L %h/.config/ghostty/config.ghostty - - - - /etc/dotfiles-ghostty/config.ghostty"
  ]
  ++ map (file: "L %h/.config/hypr/${file} - - - - /etc/dotfiles-hypr/${file}") files;
}
