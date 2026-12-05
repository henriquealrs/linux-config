#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REMOTE_NAME="gdrive"
MOUNT_DIR="$HOME/GoogleDrive"
UNIT_NAME="rclone-gdrive.service"
UNIT_SOURCE="$ROOT_DIR/../.config/systemd/user/$UNIT_NAME"
UNIT_DEST="$HOME/.config/systemd/user/$UNIT_NAME"

log() {
  printf '[rclone-gdrive] %s\n' "$*"
}

has_remote() {
  rclone listremotes | grep -Fxq "$REMOTE_NAME:"
}

configure_remote() {
  local config_file

  if has_remote; then
    log "Using existing $REMOTE_NAME: remote"
    return
  fi

  if [[ ! -t 0 || ! -t 1 ]]; then
    log "Cannot authorize Google Drive without an interactive terminal."
    log "Run this script again from a terminal to configure $REMOTE_NAME:."
    return 1
  fi

  log "Opening rclone's Google Drive authorization flow for $REMOTE_NAME:."
  rclone config create "$REMOTE_NAME" drive scope drive --no-output
  config_file="$(rclone config file | tail -n 1)"
  if [[ -f "$config_file" ]]; then
    chmod 600 "$config_file"
  fi
  has_remote
}

if ! command -v rclone >/dev/null 2>&1; then
  log "rclone is required. On Arch, install it with: sudo pacman -S rclone"
  exit 1
fi

if ! command -v fusermount3 >/dev/null 2>&1; then
  log "fusermount3 is required. On Arch, install it with: sudo pacman -S fuse3"
  exit 1
fi

install -Dm644 "$UNIT_SOURCE" "$UNIT_DEST"
mkdir -p "$MOUNT_DIR" "$HOME/.cache"

if ! configure_remote; then
  log "Installed $UNIT_NAME but left it disabled until $REMOTE_NAME: is configured."
  exit 0
fi

systemctl --user daemon-reload
systemctl --user enable --now "$UNIT_NAME"
log "Google Drive is mounted at $MOUNT_DIR"
