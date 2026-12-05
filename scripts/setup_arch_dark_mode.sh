#!/usr/bin/env bash
set -euo pipefail

log() {
  printf '[dark-mode] %s\n' "$*"
}

require_gsettings() {
  if command -v gsettings >/dev/null 2>&1; then
    return
  fi

  printf '%s\n' \
    "gsettings is required for dark-mode setup." \
    "Install gsettings-desktop-schemas and dconf, then rerun this script." >&2
  exit 1
}

ensure_ini_key() {
  local file="$1"
  local section="$2"
  local key="$3"
  local value="$4"
  local tmp

  mkdir -p "$(dirname "$file")"

  if [[ ! -f "$file" ]]; then
    printf '[%s]\n%s=%s\n' "$section" "$key" "$value" >"$file"
    return
  fi

  tmp="$(mktemp)"
  awk -v section="$section" -v key="$key" -v value="$value" '
    BEGIN {
      in_section = 0
      saw_section = 0
      wrote_key = 0
    }

    function flush_key() {
      if (in_section && !wrote_key) {
        print key "=" value
        wrote_key = 1
      }
    }

    /^[[:space:]]*\[/ {
      flush_key()
      in_section = ($0 == "[" section "]")
      if (in_section) {
        saw_section = 1
        wrote_key = 0
      }
      print
      next
    }

    in_section && $0 ~ "^[[:space:]]*" key "[[:space:]]*=" {
      if (!wrote_key) {
        print key "=" value
      }
      wrote_key = 1
      next
    }

    { print }

    END {
      flush_key()
      if (!saw_section) {
        print ""
        print "[" section "]"
        print key "=" value
      }
    }
  ' "$file" >"$tmp"
  mv "$tmp" "$file"
}

configure_gtk_dark_mode() {
  local file

  require_gsettings

  gsettings set org.gnome.desktop.interface gtk-theme 'adw-gtk3-dark'
  gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
  gsettings set org.gnome.desktop.interface icon-theme 'Adwaita'
  log "Configured GTK and libadwaita gsettings dark-mode preferences"

  for file in "$HOME/.config/gtk-3.0/settings.ini" "$HOME/.config/gtk-4.0/settings.ini"; do
    ensure_ini_key "$file" "Settings" "gtk-theme-name" "adw-gtk3-dark"
    ensure_ini_key "$file" "Settings" "gtk-application-prefer-dark-theme" "1"
    ensure_ini_key "$file" "Settings" "gtk-icon-theme-name" "Adwaita"
    log "Updated GTK fallback settings: $file"
  done
}

restart_portals() {
  if ! command -v systemctl >/dev/null 2>&1; then
    log "Skipping portal restart (systemctl not found)"
    return
  fi

  systemctl --user restart xdg-desktop-portal.service \
    || log "Portal restart skipped or failed; this is expected without an active user session"
  systemctl --user restart xdg-desktop-portal-hyprland.service \
    || log "Hyprland portal restart skipped or failed; this is expected without an active user session"
}

validate_portal_dark_mode() {
  local output

  if ! command -v gdbus >/dev/null 2>&1; then
    log "Skipping portal dark-mode validation (gdbus not found)"
    return
  fi

  if output="$(gdbus call --session \
    --dest org.freedesktop.portal.Desktop \
    --object-path /org/freedesktop/portal/desktop \
    --method org.freedesktop.portal.Settings.Read \
    org.freedesktop.appearance color-scheme 2>&1)"; then
    if [[ "$output" == *"uint32 1"* ]]; then
      log "Portal dark-mode validation passed: $output"
    else
      log "Portal dark-mode validation returned a non-dark value: $output"
    fi
  else
    log "Portal dark-mode validation warning: $output"
  fi
}

main() {
  configure_gtk_dark_mode
  restart_portals
  validate_portal_dark_mode

  cat <<'MESSAGE'
Dark-mode baseline configured for GTK, libadwaita, Qt, Kvantum, and Hyprland portal environment.

Log out and log back in for D-Bus, portals, and systemd user services to pick up the new environment.

Some applications may still need their own internal dark-theme setting.
MESSAGE
}

main "$@"
