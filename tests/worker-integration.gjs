#!/usr/bin/gjs -m

import GLib from 'gi://GLib';
import Gio from 'gi://Gio';
import GdkPixbuf from 'gi://GdkPixbuf';

const root = ARGV[0] || GLib.get_current_dir();
const worker = GLib.build_filenamev([root, 'compositor-worker.js']);
const tempDir = GLib.dir_make_tmp('wallpaper-suite-worker-test-XXXXXX');

function assert(condition, message) {
    if (!condition)
        throw new Error(`assertion failed: ${message}`);
}

function image(name, fill) {
    const path = GLib.build_filenamev([tempDir, name]);
    const pixbuf = GdkPixbuf.Pixbuf.new(GdkPixbuf.Colorspace.RGB, false, 8, 24, 24);
    pixbuf.fill(fill);
    pixbuf.savev(path, 'png', [], []);
    return path;
}

function run(job) {
    const process = Gio.Subprocess.new(
        ['gjs', '-m', worker, JSON.stringify(job)],
        Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_PIPE
    );
    const [, stdout, stderr] = process.communicate_utf8(null, null);
    let result = null;
    try { result = JSON.parse(stdout.trim().split('\n').filter(Boolean).at(-1)); } catch (_) {}
    return {successful: process.get_successful(), result, stderr};
}

const red = image('red.png', 0xff0000ff);
const blue = image('blue.png', 0x0000ffff);
const corrupt = GLib.build_filenamev([tempDir, 'corrupt.png']);
GLib.file_set_contents(corrupt, 'this is not an image');

const monitors = [
    {connector: 'left', x: -20, y: -5, width: 20, height: 48},
    {connector: 'right', x: 0, y: 3, width: 30, height: 10},
];
const left = '0,0,20x48';
const right = '20,8,30x10';
const outPath = GLib.build_filenamev([tempDir, 'negative.jpg']);
const job = {
    monitors,
    assignments: {left: red, right: blue},
    modes: {left: 'zoom', right: 'zoom'},
    quality: 95,
    outPath,
    tempPath: `${outPath}.tmp.test`,
    generation: 1,
    signature: 'worker-test',
    sidecarPath: `${outPath}.meta.json`,
    sidecarTempPath: `${outPath}.meta.json.tmp`,
};
function readSidecar() {
    const [, contents] = GLib.file_get_contents(job.sidecarPath);
    return JSON.parse(new TextDecoder().decode(contents));
}

const successful = run(job);
assert(successful.successful, `negative-coordinate render failed: ${successful.stderr}`);
assert(successful.result?.ok && successful.result.sidecarWritten,
    'worker returns a structured success result and writes a sidecar');
assert(successful.result.width === 50 && successful.result.height === 48,
    'worker reports translated full virtual bounds');
const rendered = GdkPixbuf.Pixbuf.new_from_file(outPath);
assert(rendered.get_width() === 50 && rendered.get_height() === 48,
    'negative-origin canvas preserves both monitors');
const distinct = readSidecar();
assert(distinct.panelLuminanceP95[left] === 0.2126 && distinct.panelLuminanceP95[right] === 0.0722,
    'each offset luminance strip samples its own monitor, including a height under 40 pixels');

const sharedJob = {...job, assignments: {left: red, right: red}, modes: {left: 'fit', right: 'stretch'}};
assert(run(sharedJob).successful, 'a shared source renders with different monitor modes');
const shared = readSidecar();
assert(shared.sha256 !== distinct.sha256 && shared.panelLuminanceP95[left] === 0.2126 &&
    shared.panelLuminanceP95[right] === 0.2126, 'both monitor strips reflect the shared red source');

image('red.png', 0x00ff00ff);
assert(run(sharedJob).successful, 'a later job decodes the replacement at the same path');
const replaced = readSidecar();
assert(replaced.sha256 !== shared.sha256 && replaced.panelLuminanceP95[left] === 0.7152 &&
    replaced.panelLuminanceP95[right] === 0.7152, 'neither monitor uses the earlier decode');

const failed = run({...sharedJob, assignments: {left: red, right: corrupt}});
assert(!failed.successful && failed.result?.code === 'source-decode-failed',
    'an unreadable final image prevents a complete render');
const [, priorJpeg] = GLib.file_get_contents(outPath);
assert(GLib.compute_checksum_for_bytes(GLib.ChecksumType.SHA256, GLib.Bytes.new(priorJpeg)) ===
    replaced.sha256 && readSidecar().sha256 === replaced.sha256,
    'a failed render preserves the previous JPEG and its sidecar');

const sentinelPath = GLib.build_filenamev([tempDir, 'sentinel.jpg']);
GLib.file_set_contents(sentinelPath, 'last-known-good');
const missing = run({
    monitors,
    assignments: {left: red},
    modes: {},
    quality: 92,
    outPath: sentinelPath,
    tempPath: `${sentinelPath}.tmp.missing`,
    generation: 2,
});
assert(!missing.successful && missing.result?.code === 'missing-assignment',
    'one missing assignment fails the complete render');
const [, sentinelAfterMissing] = GLib.file_get_contents(sentinelPath);
assert(new TextDecoder().decode(sentinelAfterMissing) === 'last-known-good',
    'missing assignment leaves the last-known-good output untouched');
assert(!GLib.file_test(`${sentinelPath}.tmp.missing`, GLib.FileTest.EXISTS),
    'failed render removes only its own temporary file');

print('worker-integration: all tests passed');
