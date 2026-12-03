#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/extension/schemas"
cp "$ROOT"/schemas/*.xml "$WORK/extension/schemas/"
glib-compile-schemas --strict "$WORK/extension/schemas"
# Mask any native Wallpaper panel on the host (Hidden=true deletes an entry) so
# Preferences builds its full UI; the real data dirs stay for image loaders.
mkdir -p "$WORK/mask/applications"
printf "[Desktop Entry]\nType=Application\nName=masked\nHidden=true\n" \
    >"$WORK/mask/applications/gnome-wallpaper-panel.desktop"
dbus-run-session -- env \
    GI_TYPELIB_PATH="/usr/lib/gnome-shell/girepository-1.0${GI_TYPELIB_PATH:+:$GI_TYPELIB_PATH}" \
    XDG_DATA_HOME="$WORK/mask" \
    GSETTINGS_BACKEND=memory \
    xvfb-run -a gjs -m "$ROOT/tests/manager-smoke.gjs" "$ROOT" "$WORK/extension"
