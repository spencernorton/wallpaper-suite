import Adw from 'gi://Adw';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Gtk from 'gi://Gtk?version=4.0';

if (ARGV.length < 2 || ARGV.length > 4)
    throw new Error('Expected SOURCE_ROOT SCHEMA_EXTENSION_DIR [native MARKER]');

const [sourceRoot, extensionDir, mode = 'full', marker] = ARGV;
const resourcePath = '/usr/share/gnome-shell/org.gnome.Shell.Extensions.src.gresource';
const resource = Gio.Resource.load(resourcePath);
Gio.resources_register(resource);

Gtk.init();
Adw.init();

const metadataFile = Gio.File.new_for_path(
    GLib.build_filenamev([sourceRoot, 'metadata.json']));
const [, metadataBytes] = metadataFile.load_contents(null);
const metadata = JSON.parse(new TextDecoder().decode(metadataBytes));
metadata.dir = Gio.File.new_for_path(extensionDir);
metadata.path = sourceRoot;

const moduleUri = Gio.File.new_for_path(
    GLib.build_filenamev([sourceRoot, 'prefs.js'])).get_uri();
const {default: Preferences} = await import(moduleUri);
const preferences = new Preferences(metadata);
if (mode === 'native') {
    // A native Wallpaper panel is installed: the window must only redirect.
    const nativeWindow = new Adw.PreferencesWindow();
    let closed = false;
    nativeWindow.connect('close-request', () => {
        closed = true;
        return false;
    });
    preferences.fillPreferencesWindow(nativeWindow);
    nativeWindow.present();

    const nativeLoop = new GLib.MainLoop(null, false);
    let waited = 0;
    GLib.timeout_add(GLib.PRIORITY_DEFAULT, 50, () => {
        waited += 50;
        if ((closed && GLib.file_test(marker, GLib.FileTest.EXISTS)) || waited > 8000) {
            nativeLoop.quit();
            return GLib.SOURCE_REMOVE;
        }
        return GLib.SOURCE_CONTINUE;
    });
    nativeLoop.run();

    if (preferences._monitorRows !== undefined || preferences._libraryIndexer !== undefined)
        throw new Error('native mode built the full preferences UI');
    if (!GLib.file_test(marker, GLib.FileTest.EXISTS))
        throw new Error('native mode did not launch the panel');
    if (!closed)
        throw new Error('native mode did not close the preferences window');
    print('preferences native redirect smoke test passed');
    imports.system.exit(0);
}

const settings = preferences.getSettings();
const retainedRequestId = 'prefs-smoke-pending-request';
const retainedOperationId = 'prefs-smoke-pending-operation';
settings.set_value(
    'control-pending-operation',
    new GLib.Variant('a{ss}', {
        'request-id': retainedRequestId,
        'operation-id': retainedOperationId,
    })
);
const window = new Adw.PreferencesWindow();
preferences.fillPreferencesWindow(window);
window.present();

const loop = new GLib.MainLoop(null, false);
GLib.timeout_add(GLib.PRIORITY_DEFAULT, 150, () => {
    window.close();
    loop.quit();
    return GLib.SOURCE_REMOVE;
});
loop.run();

const retained = settings.get_value('control-pending-operation').deepUnpack();
if (retained['request-id'] !== retainedRequestId ||
    retained['operation-id'] !== retainedOperationId)
    throw new Error('closing Preferences discarded the pending request identity');

if (preferences._monitorRows === undefined)
    throw new Error('stock mode did not build the full preferences UI');

print('preferences window smoke test passed');
