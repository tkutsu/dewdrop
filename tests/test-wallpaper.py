#!/usr/bin/env python3
"""Exercise wallpaper motion, glass sampling, flat colours and saved options in Qt."""

import os
from pathlib import Path
from test_support import fixture_root
import shutil
import subprocess
import tempfile

from test_support import copy_shell, shell_env

ROOT = Path(__file__).resolve().parents[1]

FOLDER_SWITCH = r"""
import QtQuick
import QtTest
import Quickshell
import qs.src.core
import qs.src.services
ShellRoot {
    TestCase { id: test; when: false
        function run() {
            tryVerify(() => Wallpaper.files.length === 2, 3000);
            Settings.wallpaperDir = Quickshell.shellPath('other wallpapers');
            tryVerify(() => Wallpaper.files.length === 1 && Wallpaper.files[0] === Quickshell.shellPath('other wallpapers/only.png'), 3000);
            Settings.wallpaperDir = Quickshell.shellPath('wallpapers');
            tryVerify(() => Wallpaper.files.length === 2 && Wallpaper.files.every(f => f.startsWith(Settings.wallpaperDir + '/')), 3000);
            console.log('PASS: changing the wallpaper folder refreshes the file list');
        }
    }
    Timer { interval: 100; running: true; onTriggered: {
        try { test.run(); } catch (e) { console.log('FAIL: ' + e); }
        Qt.quit();
    } }
}
"""

COMMAND = r"""
import QtQuick
import QtTest
import Quickshell
import qs.src.core
import qs.src.services
ShellRoot {
    TestCase { id: test; when: false
        function run() {
            tryVerify(() => Wallpaper.files.length === 2, 3000);
            Settings.wallpaperCommand = "'" + Quickshell.shellPath('record') + "'";
            // A burst of picks settles into one run, for the last.
            Wallpaper.show(0);
            Wallpaper.show(1);
            Wallpaper.setColor('#112233');
            wait(1500);
            // Parallax saves state but is not a new wallpaper.
            Wallpaper.setParallax(true);
            wait(1000);
            Wallpaper.show(0);
            wait(1500);
            console.log('PASS: picks reach wallpaperCommand');
        }
    }
    Timer { interval: 100; running: true; onTriggered: {
        try { test.run(); } catch (e) { console.log('FAIL: ' + e); }
        Qt.quit();
    } }
}
"""

SCENARIO = r"""
import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import qs.src.core
import qs.src.components
import qs.src.modules
import qs.src.services
import qs.testing
ShellRoot {
    id: root
    property int grabs: 0
    property var one: ({ id: 1, name: '1', monitor: Hyprland.monitor })
    property var two: ({ id: 2, name: '2', monitor: Hyprland.monitor })
    property var three: ({ id: 3, name: '3', monitor: Hyprland.monitor })
    Window {
        visible: true; width: 400; height: 220
        Backdrop { id: desktop; modelData: ({ name: 'fixture', width: 400, height: 200 }); width: 400; height: 200 }
        WallpaperStrip { id: strip; screen: desktop.screen; width: 400; height: 24 }
        TestCase {
            id: test
            when: false
            function check(ok, message) { if (!ok) throw new Error(message); }
            function near(a, b) { return Math.abs(a - b) < 0.002; }
            function faded() { return desktop.back.path === '' && desktop.back.swatch === ''; }
            function visit(workspace) {
                Hyprland.monitor.activeWorkspace = workspace;
                wait(20);
                tryVerify(() => !desktop.pan.running, 1500);
            }
            function checkWorkspaceMotion() {
                const pan = desktop.pan;
                // Samples from the installed hyprutils 0.14.2 advanceSpring,
                // using Hyprland's glide (mass 1, stiffness 246.7, damping 31.42).
                for (const [seconds, expected] of [[0.008, 0.007263184], [0.2, 0.820896506], [0.4, 0.986360431], [0.6, 0.999153376]]) {
                    pan.moveTo(0, true);
                    pan.moveTo(1, false);
                    pan.motion.pause();
                    pan.advance(seconds);
                    check(Math.abs(pan.fraction - expected) < 0.000002, 'pan matches the compositor curve at ' + seconds + ' seconds: ' + pan.fraction);
                    check(pan.running, 'pan continues while the compositor spring is moving');
                }
                pan.advance(0.175);
                check(!pan.running && pan.fraction === 1, 'pan stops on the compositor spring completion frame');
                pan.moveTo(0, true);
                pan.moveTo(1, false);
                pan.motion.pause();
                pan.advance(0.08);
                const turningCrop = pan.fraction;
                pan.moveTo(0, false);
                pan.motion.pause();
                check(pan.fraction === turningCrop, 'reversal starts at the visible crop');
                pan.advance(0.2);
                check(Math.abs(pan.fraction - turningCrop * (1 - 0.820896506)) < 0.000002, 'reversal restarts the incoming workspace curve without old momentum');
                pan.moveTo(0, true);
            }
            function run() {
                tryVerify(() => Wallpaper.restored && desktop.ready, 5000);
                check(!Wallpaper.parallax && Wallpaper.parallaxY === 0.5, 'older state files default to stationary wallpaper');
                Hyprland.workspaces.values = [root.one, root.two, root.three];
                Hyprland.toplevels.values = [root.one, root.two, root.three].map(w => ({workspace: w}));
                Hyprland.monitor.activeWorkspace = root.one;
                Wallpaper.setParallax(true);
                wait(20);
                tryVerify(() => !desktop.pan.running, 1500);
                check(near(desktop.pan.fraction, 0), 'first workspace uses the start of the occupied-plus-empty ring');
                tryVerify(() => desktop.front.zoom > 1 && faded(), 2000);
                checkWorkspaceMotion();
                const firstImage = strip.stripFor(desktop.front).children[0];
                tryVerify(() => strip.readyFor(desktop.front), 5000);
                const request = firstImage.sampleRequest;
                const sourceClip = JSON.stringify(firstImage.sourceClipRect);
                const left = strip.average(0, 16);
                const panStart = desktop.pan.fraction;
                Hyprland.monitor.activeWorkspace = root.three;
                wait(200);
                const progress = (desktop.pan.fraction - panStart) / (2 / 3 - panStart);
                check(progress > 0.76 && progress < 0.89, 'wallpaper follows the workspace glide spring at 200 ms');
                tryVerify(() => !desktop.pan.running, 1500);
                check(near(desktop.pan.fraction, 2 / 3), 'direct jump leaves travel for the next workspace');
                const right = strip.average(0, 16);
                check(right.b > left.b && right.r < left.r, 'glass colour sampling follows horizontal pan');
                check(firstImage.sampleRequest === request && JSON.stringify(firstImage.sourceClipRect) === sourceClip, 'pan does not reload or resample the wallpaper strip');
                check(near(firstImage.x, -32 * 2 / 3), 'strip uses the same travel as the desktop');
                Wallpaper.setParallaxY(0.2);
                wait(20);
                check(near(desktop.front.offsetY, 0.3 * 200 * 0.08), 'height moves the desktop crop');
                check(near(firstImage.y, 0.3 * 200 * 0.08 - 8), 'strip uses the same height as the desktop');
                check(firstImage.sampleRequest === request && JSON.stringify(firstImage.sourceClipRect) === sourceClip, 'height does not reload or resample the wallpaper strip');
                check(strip.average(0, 16).g < right.g, 'glass colour sampling follows the height');
                desktop.grabToImage(result => { result.saveToFile(Quickshell.shellPath('desktop.png')); root.grabs++; });
                strip.sourceItem.grabToImage(result => { result.saveToFile(Quickshell.shellPath('strip.png')); root.grabs++; });
                tryVerify(() => root.grabs === 2, 1000);
                const beforeNewRight = desktop.front.offsetX;
                const newRight = {id: 4, name: '4', monitor: Hyprland.monitor};
                Hyprland.workspaces.values = [root.one, root.two, root.three, newRight];
                visit(newRight);
                check(near(desktop.front.offsetX - beforeNewRight, -32 / 3), 'entering the edge empty slot moves by a full workspace step');
                visit(root.one);
                check(near(desktop.pan.fraction, 0), 'empty-to-first wraps to the first crop');
                visit(newRight);
                check(near(desktop.pan.fraction, 1), 'first-to-empty wraps to the last crop');
                Hyprland.workspaces.values = [root.one, root.two, root.three];
                visit(root.three);
                check(near(desktop.front.offsetX, beforeNewRight), 'removing the empty workspace restores the same occupied crop');
                const current = desktop.pan.fraction;
                root.three.id = 2; root.three.name = '2';
                Hyprland.toplevels.values = [root.one, root.three].map(w => ({workspace: w}));
                Hyprland.workspaces.values = [root.one, root.three];
                wait(100);
                check(near(desktop.pan.fraction, current), 'compaction leaves the active crop in place');
                Hyprland.workspaces.values = [root.one, root.three, {id: 3, name: '3', monitor: Hyprland.monitor}];
                wait(100);
                check(near(desktop.pan.fraction, current), 'creation leaves the active crop in place');
                visit({ id: -99, name: 'special:fixture' });
                check(near(desktop.pan.fraction, current), 'special workspace retains underlying crop');
                visit({ id: 90, name: 'named-fixture' });
                check(near(desktop.pan.fraction, current), 'named workspace retains underlying crop');
                visit(root.one);
                check(near(desktop.pan.fraction, 0), 'last-to-first wraps across finite travel');
                Hyprland.monitor.activeWorkspace = root.three;
                wait(20);
                Hyprland.monitor.activeWorkspace = root.one;
                wait(20);
                tryVerify(() => !desktop.pan.running, 1500);
                check(near(desktop.pan.fraction, 0), 'rapid reversal settles at latest workspace');
                strip.atTop = false;
                tryVerify(() => strip.readyFor(desktop.front), 5000);
                check(firstImage.sourceClipRect.y > 150, 'bottom bar crops the bottom of the image');
                Wallpaper.show(1);
                Hyprland.monitor.activeWorkspace = root.three;
                tryVerify(() => desktop.front.path === Wallpaper.current && strip.readyFor(desktop.front), 5000);
                check(desktop.front.opacity === 1 && desktop.back.path === '', 'wallpaper change mid-pan finishes its crossfade');
                tryVerify(() => !desktop.pan.running, 1500);
                const zoomedCrop = desktop.front.offsetX;
                Wallpaper.setParallax(false);
                tryVerify(() => desktop.progress > 0, 1000);
                check(desktop.front.zoom > 1 && near(desktop.front.offsetX, zoomedCrop), 'disabling parallax crossfades from the zoomed crop');
                tryVerify(() => desktop.front.zoom === 1 && faded(), 2000);
                check(near(desktop.front.offsetX, 0), 'disabled parallax restores ordinary crop');
                Hyprland.toplevels.values = [{workspace: root.one}];
                Hyprland.workspaces.values = [root.one];
                Hyprland.monitor.activeWorkspace = root.one;
                Wallpaper.setParallax(true);
                wait(20);
                tryVerify(() => !desktop.pan.running, 1500);
                check(near(desktop.pan.fraction, 0), 'one occupied workspace retains its virtual empty slot');
                tryVerify(() => desktop.front.zoom > 1 && faded(), 2000);
                const loneCrop = desktop.front.offsetX;
                Hyprland.workspaces.values = [root.one, root.two];
                visit(root.two);
                check(desktop.front.offsetX < loneCrop - 0.5, 'first newly created workspace moves away from the occupied crop');
                const elsewhere = {id: 7, name: '7', monitor: {}};
                Hyprland.workspaces.values = [root.one, root.two, elsewhere];
                Hyprland.toplevels.values = [{workspace: root.one}, {workspace: elsewhere}];
                visit(root.one);
                visit(root.two);
                check(near(desktop.pan.fraction, 1), "another monitor's workspaces do not join the pan");


                Wallpaper.setColor('#8090a0');
                tryVerify(() => desktop.front.swatch !== '' && desktop.front.path === '', 5000);
                Hyprland.monitor.activeWorkspace = root.one;
                wait(20);
                check(!desktop.pan.running && near(desktop.pan.fraction, 0), 'a flat colour jumps rather than animating an unseen pan');
                tryVerify(() => near(desktop.front.color.r, Qt.color('#8090a0').r) && near(desktop.front.color.b, Qt.color('#8090a0').b), 1000);
                Wallpaper.setColor('#000000');
                check(desktop.wantedColor === '#000000' && desktop.wantedPath === '', 'black remains a valid flat colour');
                Wallpaper.show(0);
                check(desktop.wantedColor === '' && desktop.wantedPath !== '', 'an image replaces the flat colour');
                Wallpaper.setColor('#8090a0');
                Wallpaper.setParallax(true);
                check(desktop.parallax && desktop.wantedZoom > 1, 'parallax zooms the picture');
                wait(150);
                console.log('PASS: workspace pan, compaction, wrapping, glass sampling, crossfades and flat colours');
            }
        }
        Timer { interval: 100; running: true; onTriggered: { try { test.run(); } catch (e) { console.log('FAIL: ' + e); } Qt.quit(); } }
    }
}
"""

UI = r"""
import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import qs.src.core
import qs.src.components
import qs.src.services
ShellRoot {
    Window {
        id: fixtureWindow
        visible: true; width: 584; height: body.implicitHeight + 24; color: '#171717'
        // A page that scrolls, as the settings window's does.
        Flickable {
            id: page
            anchors.fill: parent
            contentHeight: body.implicitHeight + 600
            Column {
                id: body
                x: 12; y: 12; width: 560; spacing: 12
                WallpaperGrid { id: grid; width: parent.width }
                WallpaperFraming { id: framing; width: parent.width }
                Loader { id: colour; width: parent.width; active: false; sourceComponent: WallpaperColour { width: colour.width } }
            }
        }
        TestCase { id: test; when: false
            function check(ok, message) { if (!ok) throw new Error(message); }
            function bounds(item, within) {
                const a = item.mapToItem(within, 0, 0), b = item.mapToItem(within, item.width, item.height);
                return Qt.rect(Math.min(a.x, b.x), Math.min(a.y, b.y), Math.abs(b.x - a.x), Math.abs(b.y - a.y));
            }
            function find(item, found) {
                if (item.snapMode !== undefined && item.cellWidth !== undefined) found.view = item;
                if (item.cursorShape === Qt.OpenHandCursor) found.frameArea = item;
                if (item.name === 'Parallax zoom' && item.moved !== undefined) found.zoom = item;
                if (item.name === 'Wallpaper H' && item.moved !== undefined) found.hue = item;
                if (item.text?.endsWith('%')) found.readout = item;
                if (item.keyFocus !== undefined && item.setting?.title === 'Wallpaper colour code') found.code = item;
                for (const child of item.children) find(child, found);
            }
            function run() {
                tryVerify(() => Wallpaper.restored, 5000);
                Wallpaper.show(0);
                wait(100);
                const controls = {};
                find(body, controls);
                const view = controls.view;

                // The thumbnails fill the row in whole cells and put a picture up.
                const filled = grid.columns * grid.cellWidth + (grid.columns - 1) * grid.gap;
                check(grid.columns === 5 && filled <= 560 && filled > 560 - grid.columns, 'thumbnails fill the row in whole pixels: ' + grid.columns + ' x ' + grid.cellWidth);
                check(!view.interactive, 'a short library does not scroll');
                const second = view.itemAtIndex(1);
                mouseClick(second, second.width / 2, second.height / 2);
                check(Wallpaper.current === Wallpaper.files[1] && second.current, 'a click on a thumbnail puts it on screen');
                Wallpaper.show(0);
                const files = Wallpaper.files.slice();
                Wallpaper.files = Array.from({length: 10}, () => files[0]);
                wait(50);
                view.positionViewAtIndex(9, GridView.Contain);
                check(!view.interactive && view.contentY === 0, 'two full rows keep the top row whole');
                Wallpaper.files = Array.from({length: 30}, () => files[0]);
                wait(50);
                check(view.interactive && view.height === 3 * view.cellHeight - 4 && grid.height === view.height, 'a long library scrolls inside three rows');
                view.positionViewAtIndex(29, GridView.Contain);
                check(view.contentY === 3 * view.cellHeight, 'the last row of a long library ends flush with the view: ' + view.contentY);
                Wallpaper.files = files;
                wait(50);

                // The framing: the picture, then a vertical zoom track, then its percentage.
                const zoom = controls.zoom, readout = controls.readout, area = controls.frameArea;
                check(zoom && readout && area, 'framing has its zoom track, readout and picture');
                const track = bounds(zoom, framing), picture = bounds(area, framing);
                check(track.height > track.width && picture.x >= 0 && picture.x + picture.width < track.x, 'zoom track is vertical to the right of the picture');
                const hint = bounds(readout, framing);
                const knob = zoom.mapToItem(framing, zoom.knobX, zoom.height / 2);
                check(track.x + track.width < hint.x && hint.x + hint.width <= framing.width && Math.abs(hint.y + hint.height / 2 - knob.y) < 0.5 && readout.text === '108%', 'zoom percentage sits beside the knob');
                check(readout.font.pixelSize === Theme.footnoteSize && ['r', 'g', 'b', 'a'].every(k => Math.abs(readout.color[k] - Theme.label2[k]) < 1 / 255), 'zoom percentage uses the gray hint style');
                const originalZoom = Settings.wallpaperParallaxZoom;
                mouseClick(zoom, zoom.width - 1, zoom.height / 2);
                check(readout.text === '130%' && framing.zoom === 1.3, 'top of vertical track previews maximum zoom');
                tryCompare(Settings, 'wallpaperParallaxZoom', 1.3, 1000);
                mouseClick(zoom, 1, zoom.height / 2);
                tryCompare(Settings, 'wallpaperParallaxZoom', 1, 1000);
                check(readout.text === '100%' && bounds(readout, framing).y + readout.height <= picture.y + picture.height, 'bottom of vertical track selects minimum zoom');
                Settings.set('wallpaperParallaxZoom', originalZoom);
                mouseClick(area, area.width / 2, area.height * 0.25);
                check(Math.abs(Wallpaper.parallaxY - 0.25) < 0.02, 'pressing a quarter down the picture frames a quarter down');
                mouseWheel(area, area.width / 2, area.height / 2, 0, -120);
                wait(50);
                check(Math.abs(Wallpaper.parallaxY - 0.25) < 0.02, 'the framing leaves the wheel alone');
                // A grabbed picture or zoom knob keeps its drag: the page
                // under it never scrolls.
                page.contentY = 0;
                mousePress(area, area.width / 2, area.height * 0.2);
                for (let step = 1; step <= 12; step++)
                    mouseMove(area, area.width / 2, area.height * (0.2 + step * 0.05));
                mouseRelease(area, area.width / 2, area.height * 0.8);
                check(page.contentY === 0 && Math.abs(Wallpaper.parallaxY - 0.8) < 0.02, 'dragging the picture moves the frame, not the page: contentY ' + page.contentY + ', y ' + Wallpaper.parallaxY);
                const zoomFrom = Settings.wallpaperParallaxZoom;
                mousePress(zoom, zoom.width / 2, zoom.height / 2);
                for (let step = 1; step <= 12; step++)
                    mouseMove(zoom, zoom.width / 2 + step * 4, zoom.height / 2);
                mouseRelease(zoom, zoom.width / 2 + 48, zoom.height / 2);
                check(page.contentY === 0 && framing.zoom !== zoomFrom, 'dragging the zoom track zooms, not the page: contentY ' + page.contentY);
                tryVerify(() => Settings.wallpaperParallaxZoom === framing.zoom, 1000);
                Settings.set('wallpaperParallaxZoom', zoomFrom);
                wait(500);

                // The colour: the switch's other half, a code and three tracks.
                Wallpaper.setMonochrome(true);
                check(Wallpaper.color !== '', 'monochrome puts a colour up');
                colour.active = true;
                wait(50);
                find(colour, controls);
                check(colour.item.hex === Wallpaper.color, 'the colour opens on the colour on screen');
                controls.code.keyFocus();
                keyClick(Qt.Key_A, Qt.ControlModifier);
                for (const c of '#3a7') keyClick(c);
                keyClick(Qt.Key_Return);
                tryVerify(() => Wallpaper.color === '#33aa77', 1000, 'a typed code becomes the wallpaper: ' + Wallpaper.color);
                const hue = controls.hue;
                mouseClick(hue, 1, hue.height / 2);
                check(Wallpaper.color !== '#33aa77' && colour.item.hsv[0] < 5 && colour.item.hex === Wallpaper.color, 'the hue track moves the colour: ' + colour.item.hsv);
                Wallpaper.setMonochrome(false);
                check(Wallpaper.color === '' && Wallpaper.current !== '', 'and monochrome off puts the picture back');

                const preview = Quickshell.env('QUICKSHELL_WALLPAPER_PREVIEW');
                if (preview) {
                    let saved = false;
                    body.grabToImage(result => { saved = result.saveToFile(preview); });
                    tryVerify(() => saved, 1000);
                }
                Wallpaper.files = [];
                wait(30);
                check(grid.height > 0 && grid.height < 40, 'an empty folder says so in a line');
                console.log('PASS: wallpaper settings: thumbnails, framing and colour');
            }
        }
        Timer { interval: 100; running: true; onTriggered: { try { test.run(); } catch (e) { console.log('FAIL: ' + e + '\n' + e.stack); } Qt.quit(); } }
    }
}
"""

RELOAD = r"""
import QtQuick
import QtTest
import Quickshell
import qs.src.services
ShellRoot {
    TestCase { id: test; when: false
        function run() {
            tryVerify(() => Wallpaper.restored, 5000);
            if (Wallpaper.color !== '#8090a0' || !Wallpaper.parallax || Math.abs(Wallpaper.parallaxY - 0.2) > 0.001)
                throw new Error('saved colour, parallax and its height did not restore');
            console.log('PASS: wallpaper options survive restart');
        }
    }
    Timer { interval: 100; running: true; onTriggered: { try { test.run(); } catch (e) { console.log('FAIL: ' + e); } Qt.quit(); } }
}
"""


def run_shell(target, scenario):
    (target / 'shell.qml').write_text(scenario)
    env = shell_env(target)
    for key in ('WAYLAND_DISPLAY', 'HYPRLAND_INSTANCE_SIGNATURE'):
        env.pop(key, None)
    result = subprocess.run(['qs', '-p', str(target), '--no-color'], env=env, capture_output=True, text=True, timeout=20)
    output = result.stdout + result.stderr
    print(output, end='')
    assert result.returncode == 0 and 'PASS:' in output and 'FAIL:' not in output, output
    for error in ('ReferenceError:', 'TypeError:', 'Binding loop', 'Failed to load configuration', 'Cannot assign', 'Unable to assign'):
        assert error not in output, output


def main():
    with tempfile.TemporaryDirectory(prefix='quickshell-wallpaper-test-#?%-') as folder:
        target = fixture_root(folder)
        copy_shell(target)
        for name in ('src/services', 'src/components', 'src/modules', 'testing', 'wallpapers', 'cache', 'runtime'):
            (target / name).mkdir(mode=0o700, exist_ok=True)
        for name in ('src/core/Theme.qml', 'src/services/Wallpaper.qml', 'src/services/WallClock.qml', 'src/components/QueuedProcess.qml', 'src/components/WallpaperStrip.qml', 'src/modules/Backdrop.qml', 'src/components/WallpaperGrid.qml', 'src/components/WallpaperFraming.qml', 'src/components/WallpaperColour.qml', 'src/components/PopupText.qml', 'src/components/Glyph.qml', 'src/components/BarText.qml', 'src/components/FittedIcon.qml', 'src/components/Slider.qml'):
            source = (ROOT / name).read_text().replace('import Quickshell.Hyprland', 'import qs.testing')
            if name == 'src/services/Wallpaper.qml':
                # Keep border IPC off the host; exercise all wallpaper state and timers.
                source = source.replace('Quickshell.execDetached(["hyprctl", "eval",', 'Hyprland.recordBorder(["hyprctl", "eval",')
            if name == 'src/modules/Backdrop.qml':
                # Render the real image layers in a test window without a Wayland surface.
                source = source.replace('PanelWindow {', 'Item {', 1).replace('    screen: modelData', '    property var screen: modelData\n    readonly property real devicePixelRatio: 1')
                source = source.replace('    WlrLayershell.namespace: "quickshell:backdrop"\n    WlrLayershell.layer: WlrLayer.Background\n', '')
                start = source.index('    anchors {')
                end = source.index('    visible: root.ready', start)
                source = source[:start] + source[end:]
            (target / name).write_text(source)
        (target / 'testing/Hyprland.qml').write_text("""pragma Singleton
import QtQuick
QtObject {
    property QtObject monitor: QtObject { property var activeWorkspace: null }
    property QtObject workspaces: QtObject { property var values: [] }
    property QtObject toplevels: QtObject { property var values: [] }
    signal rawEvent(var event)
    function monitorFor(screen) { return monitor; }
    function recordBorder(command) {}
}
""")
        (target / 'src/core/Settings.qml').write_text("""pragma Singleton
import QtQuick
import Quickshell
QtObject {
    property string wallpaperDir: Quickshell.shellPath('wallpapers')
    property string wallpaperCommand: ''
    property real wallpaperParallaxZoom: 1.08
    readonly property string font: 'Sans'
    readonly property string monoFont: 'Monospace'
    property bool reduceTransparency: false
    function set(key, value) { this[key] = value; }
    function inTerminal(command) { return command; }
}
""")
        (target / 'src/core/Paths.qml').write_text("pragma Singleton\nimport QtQuick\nimport Quickshell\nQtObject { function cache(name) { return Quickshell.shellPath('cache/' + name); } }\n")
        # Real decoded images and ImageMagick colour grids, confined to fixtures.
        # Green rises down the picture, so a vertical misplacement shows too.
        for name, gradient in (('a.png', 'red-blue'), ('b.png', 'green-yellow')):
            subprocess.run(['magick', '-size', '200x432', 'gradient:' + gradient, '-rotate', '-90', '(', '-size', '432x200', 'gradient:black-lime', ')', '-compose', 'plus', '-composite', str(target / 'wallpapers' / name)], check=True)
        (target / 'scripts').mkdir(exist_ok=True)
        shutil.copy(ROOT / 'scripts/wallpaper-thumbs', target / 'scripts/wallpaper-thumbs')
        (target / 'wallpapers/.current_wallpaper').write_text(str(target / 'wallpapers/a.png') + '\n\n\n')
        run_shell(target, SCENARIO)
        saved = (target / 'wallpapers/.current_wallpaper').read_text().splitlines()
        assert saved == ['#8090a0', '#8090a0', '', 'parallax', '0.2'], saved
        run_shell(target, RELOAD)
        # Compare actual Qt-rendered desktop and bar pixels, not only crop formulas.
        from PIL import Image
        desktop = Image.open(target / 'desktop.png').convert('RGB')
        strip = Image.open(target / 'strip.png').convert('RGB')
        for x in range(8, 392, 16):
            for y in range(2, 22, 4):
                assert max(abs(a - b) for a, b in zip(desktop.getpixel((x, y)), strip.getpixel((x, y)))) <= 3, (x, y, desktop.getpixel((x, y)), strip.getpixel((x, y)))
        print('PASS: glass strip pixels match the rendered desktop')
        run_shell(target, UI)
        (target / 'other wallpapers').mkdir()
        shutil.copy(target / 'wallpapers/a.png', target / 'other wallpapers/only.png')
        run_shell(target, FOLDER_SWITCH)
        record = target / 'record'
        record.write_text('#!/bin/sh\nprintf \'%s\\n\' "$1" >> "$(dirname "$0")/heard"\n')
        record.chmod(0o700)
        run_shell(target, COMMAND)
        heard = (target / 'heard').read_text().splitlines()
        assert heard == ['#112233', str(target / 'wallpapers/a.png')], heard
        print('PASS: wallpaperCommand hears each settled pick once, and not parallax')


if __name__ == '__main__':
    main()
