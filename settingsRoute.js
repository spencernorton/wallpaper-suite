// Route to the desktop's native Wallpaper settings panel, when it exists.
//
// A GNOME Settings build that provides a Wallpaper panel installs the
// `gnome-wallpaper-panel.desktop` entry and a D-Bus activatable backend
// service. Both must be present: the entry alone would open a panel with
// nothing behind it. Only cheap file and desktop-entry lookups happen here
// (no D-Bus calls, nothing blocking, nothing throws), so this module is safe
// to import from both the Shell process and the preferences process.

import GLib from 'gi://GLib';

// GJS 1.86+ moved DesktopAppInfo to GioUnix and warns on the Gio alias; older
// platforms (GNOME 46) only have the Gio one.
let DesktopAppInfo;
try {
    ({default: {DesktopAppInfo}} = await import('gi://GioUnix'));
} catch (_) {
    ({default: {DesktopAppInfo}} = await import('gi://Gio'));
}

const PANEL_DESKTOP_ID = 'gnome-wallpaper-panel.desktop';
const BACKEND_SERVICE_FILE = 'dbus-1/services/tech.norvi.WallpaperManager1.service';

function backendServiceInstalled() {
    const dirs = [GLib.get_user_data_dir(), ...GLib.get_system_data_dirs()];
    return dirs.some(dir => {
        try {
            return GLib.file_test(
                GLib.build_filenamev([dir, BACKEND_SERVICE_FILE]),
                GLib.FileTest.IS_REGULAR);
        } catch (_) {
            return false;
        }
    });
}

/**
 * @returns {Gio.DesktopAppInfo|null} the native Wallpaper panel entry, or null
 *   when it or its backend service is not installed.
 */
export function nativeSettingsPanel() {
    try {
        const app = DesktopAppInfo.new(PANEL_DESKTOP_ID);
        return app && backendServiceInstalled() ? app : null;
    } catch (_) {
        return null;
    }
}

/**
 * @param {Gio.AppLaunchContext|null} [context]
 * @returns {boolean} whether the native panel was launched.
 */
export function launchNativeSettings(context = null) {
    try {
        const app = nativeSettingsPanel();
        return app ? app.launch([], context) : false;
    } catch (_) {
        return false;
    }
}
