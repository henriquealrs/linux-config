#!/usr/bin/env bash
#
# Shared (Arch + Ubuntu) protection against memory-exhaustion freezes:
#   - earlyoom: kills the worst offender before the system thrashes swap
#   - zram:     compressed swap in RAM, used before slow disk swap
#   - cargo:    caps parallel build jobs to limit peak RAM on big workspaces
# Called by install.sh, update.sh, install_ubuntu.sh and update_ubuntu.sh.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$ROOT_DIR/.."

log() {
  printf '[memory-protection] %s\n' "$*"
}

install_packages() {
  if command -v pacman >/dev/null 2>&1; then
    sudo pacman -S --noconfirm --needed earlyoom zram-generator
  elif command -v apt-get >/dev/null 2>&1; then
    sudo apt-get install -y earlyoom systemd-zram-generator
  else
    log "Unsupported distro (no pacman or apt-get); skipping packages"
    return 1
  fi
}

install_system_configs() {
  sudo install -Dm644 "$REPO_DIR/etc/default/earlyoom" /etc/default/earlyoom
  sudo install -Dm644 "$REPO_DIR/etc/systemd/zram-generator.conf" /etc/systemd/zram-generator.conf
  sudo install -Dm644 "$REPO_DIR/etc/sysctl.d/99-zram.conf" /etc/sysctl.d/99-zram.conf
  log "Installed earlyoom, zram and sysctl configs into /etc"
}

enable_services() {
  sudo systemctl daemon-reload
  sudo systemctl enable earlyoom
  sudo systemctl restart earlyoom
  # No restart: swapoff of an in-use zram device can stall. A size change applies on next boot.
  sudo systemctl start systemd-zram-setup@zram0.service
  sudo sysctl --system >/dev/null
  log "earlyoom $(systemctl is-active earlyoom); swap devices:"
  swapon --show
}

install_cargo_config() {
  install -Dm644 "$REPO_DIR/.cargo/config.toml" "$HOME/.cargo/config.toml"
  log "Copied .cargo/config.toml -> $HOME/.cargo/config.toml"
}

install_packages
install_system_configs
enable_services
install_cargo_config
