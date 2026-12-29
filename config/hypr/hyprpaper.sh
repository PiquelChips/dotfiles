#!/usr/bin/env bash
set -eu

hyprdir="$HOME/.config/hypr"
if [[ -f "$hyprdir/hyprpaper.conf" ]]; then
    exec hyprpaper
fi

shopt -s nullglob
files=("$hyprdir"/wallpaper/*)
(( ${#files[@]} )) || exit 0
config="${XDG_RUNTIME_DIR:?}/hyprpaper.conf"
for monitor in DP-3 HDMI-A-1 ""; do
    cat <<WALLPAPER
wallpaper {
    monitor = $monitor
    path = ${files[RANDOM % ${#files[@]}]}
    fit_mode = cover
}
WALLPAPER
done > "$config"

exec hyprpaper -c "$config"
