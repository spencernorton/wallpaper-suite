#!/usr/bin/env bash
# settingsRoute.js: the native panel resolves only when both the desktop entry
# and the backend D-Bus service file exist; the launch helper runs the entry.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

MARKER="$WORK/launched"
STUB="$WORK/stub-panel"
printf '#!/bin/sh\ntouch "%s"\n' "$MARKER" >"$STUB"
chmod +x "$STUB"

# Layout: $1 = data dir; $2 = entry (1/0); $3 = service (1/0)
make_data() {
    mkdir -p "$1/applications" "$1/dbus-1/services"
    if [[ "$2" == 1 ]]; then
        cat >"$1/applications/gnome-wallpaper-panel.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Wallpaper
Exec=$STUB
NoDisplay=true
DESKTOP
    fi
    if [[ "$3" == 1 ]]; then
        printf '[D-BUS Service]\nName=tech.norvi.WallpaperManager1\nExec=/bin/true\n' \
            >"$1/dbus-1/services/tech.norvi.WallpaperManager1.service"
    fi
}

run_case() { # name entry service expectation home|system
    local name=$1 data="$WORK/$1/data"
    make_data "$data" "$2" "$3"
    rm -f "$MARKER"
    local home="$WORK/$name/empty-home" dirs=$data
    mkdir -p "$home"
    if [[ "$5" == home ]]; then home=$data dirs="$WORK/$name/none"; fi
    XDG_DATA_HOME=$home XDG_DATA_DIRS=$dirs \
        gjs -m "$ROOT/tests/settings-route.gjs" "$ROOT" "$4" "$MARKER"
}

run_case both-system 1 1 present system
run_case both-home 1 1 present home
run_case no-service 1 0 absent system
run_case no-entry 0 1 absent system
run_case neither 0 0 absent system
echo "settings route tests passed"
