// Child process for tests/test-settings-route.sh. XDG_DATA_HOME and
// XDG_DATA_DIRS must be set before gjs starts because GLib caches them.
import GLib from 'gi://GLib';

const [sourceRoot, expectation, marker] = ARGV;
const {nativeSettingsPanel, launchNativeSettings} = await import(
    `file://${sourceRoot}/settingsRoute.js`);

const panel = nativeSettingsPanel();
if (expectation === 'absent') {
    if (panel !== null)
        throw new Error('expected no native panel');
    if (launchNativeSettings(null) !== false)
        throw new Error('launch must report false without a panel');
} else {
    if (!panel || panel.get_id() !== 'gnome-wallpaper-panel.desktop')
        throw new Error('expected the native panel entry');
    if (launchNativeSettings(null) !== true)
        throw new Error('launch must report true');
    const loop = new GLib.MainLoop(null, false);
    let waited = 0;
    GLib.timeout_add(GLib.PRIORITY_DEFAULT, 50, () => {
        waited += 50;
        if (GLib.file_test(marker, GLib.FileTest.EXISTS) || waited > 5000) {
            loop.quit();
            return GLib.SOURCE_REMOVE;
        }
        return GLib.SOURCE_CONTINUE;
    });
    loop.run();
    if (!GLib.file_test(marker, GLib.FileTest.EXISTS))
        throw new Error('stub launcher did not run');
}
print(`settings route ${expectation} ok`);
