#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORK=$(mktemp -d)
cleanup() {
    rm -rf "$WORK"
}
trap cleanup EXIT

mkdir -p "$WORK/extension/schemas"
cp "$ROOT/schemas/org.gnome.shell.extensions.wallpaper-suite.gschema.xml" \
    "$WORK/extension/schemas/"
glib-compile-schemas --strict "$WORK/extension/schemas"

# Stock case: data dirs without a native panel, whatever the host provides.
mkdir -p "$WORK/stock-data"
GI_TYPELIB_PATH="/usr/lib/gnome-shell/girepository-1.0${GI_TYPELIB_PATH:+:$GI_TYPELIB_PATH}" \
XDG_DATA_HOME="$WORK/empty-home" XDG_DATA_DIRS="$WORK/stock-data" \
GSETTINGS_BACKEND=memory xvfb-run -a \
    gjs -m "$ROOT/tests/prefs-smoke.js" "$ROOT" "$WORK/extension"

# Native Wallpaper panel present: stub entry + backend service in fake data dirs.
NATIVE="$WORK/native-data"
MARKER="$WORK/native-launched"
mkdir -p "$NATIVE/applications" "$NATIVE/dbus-1/services"
printf '#!/bin/sh\ntouch "%s"\n' "$MARKER" >"$WORK/stub-panel"
chmod +x "$WORK/stub-panel"
cat >"$NATIVE/applications/gnome-wallpaper-panel.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Wallpaper
Exec=$WORK/stub-panel
NoDisplay=true
DESKTOP
printf '[D-BUS Service]\nName=tech.norvi.WallpaperManager1\nExec=/bin/true\n' \
    >"$NATIVE/dbus-1/services/tech.norvi.WallpaperManager1.service"
GI_TYPELIB_PATH="/usr/lib/gnome-shell/girepository-1.0${GI_TYPELIB_PATH:+:$GI_TYPELIB_PATH}" \
XDG_DATA_HOME="$WORK/empty-home" XDG_DATA_DIRS="$NATIVE" \
GSETTINGS_BACKEND=memory xvfb-run -a \
    gjs -m "$ROOT/tests/prefs-smoke.js" "$ROOT" "$WORK/extension" native "$MARKER"

GSETTINGS_BACKEND=memory xvfb-run -a \
    gjs -m "$ROOT/tests/library-picker-smoke.js" "$ROOT" "$WORK"
