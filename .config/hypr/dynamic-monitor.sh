#!/usr/bin/env bash
set -euo pipefail

sleep 1

WALLPAPER_SCRIPT="$HOME/.config/hypr/random_wallpaper.sh"
STATE_DIR="${XDG_RUNTIME_DIR:-/tmp}/hypr-dynamic-monitor"
STATE_KEY="${HYPRLAND_INSTANCE_SIGNATURE:-default}"
STATE_KEY="${STATE_KEY//[^A-Za-z0-9_.-]/_}"
STATE_FILE="$STATE_DIR/layout-$STATE_KEY"
LOCK_FILE="$STATE_DIR/lock-$STATE_KEY"

log() {
  printf '[dynamic-monitor] %s\n' "$*"
}

acquire_lock() {
  mkdir -p "$STATE_DIR"

  if ! command -v flock >/dev/null 2>&1; then
    return 0
  fi

  exec 9>"$LOCK_FILE"
  if ! flock -n 9; then
    log "Another monitor refresh is already running"
    exit 0
  fi
}

find_monitor_path() {
  local name="$1"
  local path

  for path in /sys/class/drm/*-"${name}"; do
    [[ -e "$path" ]] || continue
    printf '%s\n' "$path"
    return 0
  done

  return 1
}

monitor_name_from_path() {
  basename "$1" | sed 's/^card[0-9]\+-//'
}

read_monitor_path_status() {
  local path="$1"

  if [[ ! -e "$path/status" ]]; then
    printf 'missing\n'
    return 1
  fi

  <"$path/status" tr -d '\n'
  printf '\n'
}

is_internal_monitor() {
  case "$1" in
    eDP-*|LVDS-*|DSI-*)
      return 0
      ;;
  esac

  return 1
}

detect_internal_monitor() {
  local path

  if [[ -n "${INT:-}" ]] &&
    path="$(find_monitor_path "$INT")" &&
    [[ "$(read_monitor_path_status "$path")" == "connected" ]]; then
    monitor_name_from_path "$path"
    return 0
  fi

  for path in /sys/class/drm/*-eDP-* /sys/class/drm/*-LVDS-* /sys/class/drm/*-DSI-*; do
    [[ -e "$path" ]] || continue
    [[ "$(read_monitor_path_status "$path")" == "connected" ]] || continue
    monitor_name_from_path "$path"
    return 0
  done

  return 1
}

detect_external_monitor() {
  local path connector

  if [[ -n "${EXT:-}" ]] &&
    path="$(find_monitor_path "$EXT")" &&
    [[ "$(read_monitor_path_status "$path")" == "connected" ]]; then
    monitor_name_from_path "$path"
    return 0
  fi

  for path in /sys/class/drm/card*-*; do
    [[ -e "$path/status" ]] || continue
    connector="$(monitor_name_from_path "$path")"

    if is_internal_monitor "$connector"; then
      continue
    fi

    if [[ "$(read_monitor_path_status "$path")" == "connected" ]]; then
      printf '%s\n' "$connector"
      return 0
    fi
  done

  return 1
}

list_connected_external_monitors() {
  local path connector

  for path in /sys/class/drm/card*-*; do
    [[ -e "$path/status" ]] || continue
    connector="$(monitor_name_from_path "$path")"

    if is_internal_monitor "$connector"; then
      continue
    fi

    if [[ "$(read_monitor_path_status "$path")" == "connected" ]]; then
      printf '%s\n' "$connector"
    fi
  done
}

read_monitor_status() {
  local monitor="$1"
  local path

  if ! path="$(find_monitor_path "$monitor")"; then
    printf 'missing\n'
    return 1
  fi

  <"$path/status" tr -d '\n'
  printf '\n'
}

apply_monitor() {
  local monitor="$1"
  local state="$2"

  case "$state" in
    disable)
      hyprctl eval "hl.monitor({output = \"${monitor}\", disabled = true})" >/dev/null
      ;;
    preferred,auto,1)
      hyprctl eval "hl.monitor({output = \"${monitor}\", disabled = false, mode = \"preferred\", position = \"auto\", scale = 1})" >/dev/null
      ;;
    preferred,auto,auto)
      hyprctl eval "hl.monitor({output = \"${monitor}\", disabled = false, mode = \"preferred\", position = \"auto\", scale = \"auto\"})" >/dev/null
      ;;
    *)
      log "Unsupported monitor state for Lua config: ${monitor},${state}"
      return 1
      ;;
  esac
}

move_to() {
  local mon="$1"
  hyprctl workspaces \
    | awk '/^workspace/ {print $3}' \
    | xargs -r -I{} hyprctl dispatch "hl.dsp.workspace.move({workspace = {}, monitor = \"${mon}\"})" >/dev/null
}

refresh_wallpaper() {
  if [[ -x "$WALLPAPER_SCRIPT" ]]; then
    "$WALLPAPER_SCRIPT" >/dev/null 2>&1 || true
  fi
}

layout_has_changed() {
  local desired_layout="$1"
  local previous_layout=""

  if [[ -f "$STATE_FILE" ]]; then
    previous_layout="$(<"$STATE_FILE")"
  fi

  [[ "$previous_layout" != "$desired_layout" ]]
}

save_layout() {
  printf '%s\n' "$1" >"$STATE_FILE"
}

disable_other_connected_externals() {
  local target="$1"
  local monitor

  while IFS= read -r monitor; do
    [[ -n "$monitor" ]] || continue
    [[ "$monitor" == "$target" ]] && continue
    apply_monitor "$monitor" "disable"
  done < <(list_connected_external_monitors)
}

acquire_lock

if ! command -v hyprctl >/dev/null 2>&1; then
  log "hyprctl not found; skipping monitor reconfiguration"
  exit 0
fi

INT_MONITOR="$(detect_internal_monitor || true)"
EXT_MONITOR="$(detect_external_monitor || true)"

if [[ -z "$INT_MONITOR" ]]; then
  log "Could not detect the internal monitor"
  exit 1
fi

hdmi_status="disconnected"
if [[ -n "$EXT_MONITOR" ]]; then
  hdmi_status="$(read_monitor_status "$EXT_MONITOR" || printf 'disconnected\n')"
fi

log "Detected monitors: internal=${INT_MONITOR:-none}, external=${EXT_MONITOR:-none}, external_status=${hdmi_status}"

if [[ "$hdmi_status" == "connected" ]]; then
  desired_layout="external:${EXT_MONITOR}"
  if ! layout_has_changed "$desired_layout"; then
    log "Monitor layout unchanged: $desired_layout"
    exit 0
  fi

  log "External monitor detected -> switching to external only: $EXT_MONITOR"
  apply_monitor "$INT_MONITOR" "disable"
  disable_other_connected_externals "$EXT_MONITOR"
  apply_monitor "$EXT_MONITOR" "preferred,auto,1"
  move_to "$EXT_MONITOR"
  save_layout "$desired_layout"
else
  desired_layout="internal:${INT_MONITOR}"
  if ! layout_has_changed "$desired_layout"; then
    log "Monitor layout unchanged: $desired_layout"
    exit 0
  fi

  log "No external monitor detected -> switching to internal only: $INT_MONITOR"
  disable_other_connected_externals ""
  apply_monitor "$INT_MONITOR" "preferred,auto,1"
  move_to "$INT_MONITOR"
  save_layout "$desired_layout"
fi

refresh_wallpaper
