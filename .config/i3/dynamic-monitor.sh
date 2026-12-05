#!/usr/bin/env bash
set -euo pipefail

state=$(xrandr --query)
internal=$(awk '$2 == "connected" && $1 ~ /^(eDP|LVDS|DSI)/ {print $1; exit}' <<< "$state")
external=$(awk '$2 == "connected" && $1 !~ /^(eDP|LVDS|DSI)/ {print $1; exit}' <<< "$state")
target="${external:-$internal}"
if [[ -z "$target" ]]; then
  echo "No connected display found" >&2
  exit 1
fi

# Only reconfigure when the active layout differs, avoiding flicker every timer tick.
mapfile -t active < <(awk '$2 == "connected" && $0 ~ /[0-9]+x[0-9]+\+[0-9]+\+[0-9]+/ {print $1}' <<< "$state")
if [[ ${#active[@]} -eq 1 && "${active[0]}" == "$target" ]]; then
  exit 0
fi

args=(--output "$target" --auto --primary)
for output in "${active[@]}"; do
  [[ "$output" == "$target" ]] || args+=(--output "$output" --off)
done
xrandr "${args[@]}"

if [[ -x "$HOME/.config/i3/random_wallpaper.sh" ]]; then
  "$HOME/.config/i3/random_wallpaper.sh" >/dev/null 2>&1 || true
fi
