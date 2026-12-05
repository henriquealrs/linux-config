#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log() {
  printf '[update-ubuntu] %s\n' "$*"
}

sync_tree() {
  local rel="$1"
  local src="$ROOT_DIR/../$rel"
  local dest="$HOME/$rel"

  if [[ ! -d "$src" ]]; then
    log "Skipping $rel (not found in repo)"
    return
  fi

  mkdir -p "$dest"
  rsync -a --delete "$src/" "$dest/"
  log "Synced $rel -> $dest"
}

sync_tree ".config/i3"
sync_tree ".config/dunst"
sync_tree ".config/polybar"
sync_tree ".config/tmux"

mkdir -p "$HOME/.config/i3/wallpapers"
rsync -a --delete "$ROOT_DIR/../wallpapers/" "$HOME/.config/i3/wallpapers/"
log "Synced wallpapers -> $HOME/.config/i3/wallpapers"

chmod +x "$HOME/.config/i3/random_wallpaper.sh"
chmod +x "$HOME/.config/i3/dynamic-monitor.sh"
chmod +x "$HOME/.config/i3/screenshot.sh"
chmod +x "$HOME/.config/polybar/launch.sh"

install -Dm755 "$ROOT_DIR/autodisplay_ubuntu.sh" "$HOME/.local/bin/autodisplay_ubuntu.sh"
install -Dm644 "$ROOT_DIR/../.config/systemd/user/auto-display.service" "$HOME/.config/systemd/user/auto-display.service"
install -Dm644 "$ROOT_DIR/../.config/systemd/user/auto-display.timer" "$HOME/.config/systemd/user/auto-display.timer"
if command -v systemctl >/dev/null 2>&1; then
  if [[ -n "${DISPLAY:-}" ]]; then
    systemctl --user import-environment DISPLAY XAUTHORITY || log "Failed to import display environment"
  fi
  systemctl --user daemon-reload || log "Failed to reload user systemd units"
  systemctl --user enable --now auto-display.timer || log "Failed to enable auto-display.timer"
fi
if [[ -n "${DISPLAY:-}" ]]; then
  "$HOME/.config/i3/dynamic-monitor.sh" || log "Live display refresh failed"
fi

log "Ubuntu i3 configs applied."
