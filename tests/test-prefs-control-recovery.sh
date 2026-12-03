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

# Stock data dirs: a native Wallpaper panel on the host must not redirect Preferences.
dbus-run-session -- env \
    GI_TYPELIB_PATH="/usr/lib/gnome-shell/girepository-1.0${GI_TYPELIB_PATH:+:$GI_TYPELIB_PATH}" \
    XDG_DATA_HOME="$WORK/empty-home" XDG_DATA_DIRS="$WORK/no-data" \
    GSETTINGS_BACKEND=memory \
    xvfb-run -a gjs -m "$ROOT/tests/prefs-control-recovery.gjs" \
        "$ROOT" "$WORK/extension"
