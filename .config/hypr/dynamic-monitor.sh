#!/usr/bin/env bash
set -euo pipefail

# Include disabled outputs so the laptop display can be restored after unplugging.
all=$(hyprctl monitors all)
active=$(hyprctl monitors)
mapfile -t outputs < <(awk '/^Monitor / {print $2}' <<< "$all")
mapfile -t enabled < <(awk '/^Monitor / {print $2}' <<< "$active")

internal=""
external=""
for output in "${outputs[@]}"; do
  # Connector names are inserted into Lua strings below.
  [[ "$output" =~ ^[a-zA-Z0-9_.-]+$ ]] || { echo "Invalid output name: $output" >&2; exit 1; }
  case "$output" in
    eDP*|LVDS*|DSI*) [[ -n "$internal" ]] || internal="$output" ;;
    *) [[ -n "$external" ]] || external="$output" ;;
  esac
done

target="${external:-$internal}"
if [[ -z "$target" ]]; then
  echo "No connected display found" >&2
  exit 1
fi

# Enable the destination first; disabling an output migrates its workspaces.
changed=0
if [[ ! " ${enabled[*]} " == *" $target "* ]]; then
  hyprctl eval "hl.monitor({ output = \"$target\", mode = \"preferred\", position = \"auto\", scale = 1 })"
  changed=1
fi
for output in "${enabled[@]}"; do
  [[ "$output" == "$target" ]] && continue
  [[ "$output" =~ ^[a-zA-Z0-9_.-]+$ ]] || { echo "Invalid output name: $output" >&2; exit 1; }
  hyprctl eval "hl.monitor({ output = \"$output\", disabled = true })"
  changed=1
done

if (( changed )) && [[ -x "$HOME/.config/hypr/random_wallpaper.sh" ]]; then
  "$HOME/.config/hypr/random_wallpaper.sh" >/dev/null 2>&1 || true
fi
