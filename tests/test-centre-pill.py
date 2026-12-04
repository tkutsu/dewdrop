#!/usr/bin/env python3
"""Exercise live module moves, fixed and fused centre modules, centring on the date, the time and Weather, drawer modes and saved layout."""

import json
from pathlib import Path
from test_support import fixture_root
import re
import runpy
import subprocess
import tempfile

from test_support import ROOT, copy_shell, read_settings, shell_env

RIGHT_TESTS = runpy.run_path(str(Path(__file__).with_name("test-right-pill.py")))


def block(source, marker, start):
    at = source.rindex(start, 0, source.index(marker))
    opening = source.index("{", at)
    depth, end = 1, opening + 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    return source[at:end]


def run_shell(target, qml):
    (target / "shell.qml").write_text(qml)
    result = subprocess.run(["qs", "-p", str(target), "--no-color"], env=shell_env(target), capture_output=True, text=True, timeout=60)
    output = result.stdout + result.stderr
    print(output, end="")
    assert result.returncode == 0 and "PASS:" in output, output
    for error in ("FAIL:", "ReferenceError:", "TypeError:", "Binding loop", "Unable to assign", "Cannot assign", "Failed to load configuration"):
        assert error not in output, output


QML = r"""
import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtTest
import Quickshell
import qs.src.core
import qs.src.bar
import qs.src.components
import qs.src.modules
import qs.src.services as Services
ShellRoot {
    id: bar
    property real materialZoom: 1
    property real materialBend: Theme.glassBend
    QtObject { id: countdown; property real reveal: 0; property string shownGlyph: ""; property bool stowed: true; property bool settled: false; property bool iconInCentre: false; property bool dismissed: false; property Item mergedIcon: null; property var iconHandoff: ({progress: 1, targetX: 0}); function expand() {} }
    QtObject { id: alarm; property real reveal: 0; property string shownGlyph: ""; property bool stowed: true; property bool settled: false; property bool iconInCentre: false; property bool dismissed: false; property Item mergedIcon: null; property var iconHandoff: ({progress: 1, targetX: 0}); function expand() {} }
    function check(ok, why) { if (!ok) throw Error(why); }
    function openFromClock(item) {}
    QtObject { id: recording; property bool iconInCentre: true; property bool stowed: true; property var iconHandoff: ({progress: 1, targetX: 0}) }
    QtObject { id: nowPlaying; property bool paused: true; property bool expanded: false; property bool iconInCentre: true; property bool stowed: true; property var iconHandoff: ({progress: 1, targetX: 0}); property var player: null; property real reveal: 0; property string label: ''; property string appName: ''; property string shownApp: '' }
    QtObject { id: music; property bool paused: true; property bool expanded: false; property bool iconInCentre: true; property bool stowed: true; property var iconHandoff: ({progress: 1, targetX: 0}); property real reveal: 0 }
    QtObject { id: notice; property bool stowed: true; property real reveal: 0; property Item mergedIcon: null; property var iconHandoff: ({progress: 1, targetX: 0}) }
    QtObject { id: noticePill; property real dropReveal: 0; property vector4d foldBox: Qt.vector4d(0, 0, 0, 0) }
    readonly property var drops: ({lip: function() { return 0; }})
    QtObject { id: barHover; property bool hovered: true }
    Item { id: wallpaperImage }
    REGISTRY
    SETTINGS_METADATA
    readonly property var drawerRows: DRAWER_ROWS
    Window {
        visible: true; width: 1800; height: 180
        Item {
            id: host
            width: 1800; height: 80
            CENTRAL
            RIGHT
            DISMISSAL
        }
        TestCase {
            id: test
            when: false
            function settle() { wait(Theme.foldMs + 150); }
            function waitVisibility(item, visible) {
                for (let frame = 0; frame < 200 && (item.visible !== visible || (visible && item.reveal < 1)); frame++) wait(10);
                bar.check(item.visible === visible && (!visible || item.reveal === 1), 'drawer fold settles for ' + (item.settingsKey || item.pinKey));
                wait(Theme.foldMs + 50);
            }
            function centralItems() { return clockPill.shown.filter(item => clockPill.order.includes(item.settingsKey)); }
            // The screen's middle goes through the middle of the span of the
            // date, the time and Weather that are out, or the pill's own
            // middle when none is.
            function checkCentre(why) {
                const anchors = centralItems().filter(item => ModulePlaces.fixedCentre.includes(item.settingsKey) && !item.stowed);
                if (anchors.length === 0) {
                    bar.check(Math.abs(clockPill.x + clockPill.width / 2 - host.width / 2) <= 1, why + ': pill is centred with none out');
                    return;
                }
                const left = Math.min(...anchors.map(item => item.keyBox.mapToItem(host, 0, 0).x));
                const right = Math.max(...anchors.map(item => item.keyBox.mapToItem(host, item.keyBox.width, 0).x));
                bar.check(Math.abs((left + right) / 2 - host.width / 2) <= 1, why + ': span ' + left + '..' + right + ' is not centred');
            }
            function transfer(item, destination, before) {
                const source = item.pill;
                const key = item.settingsKey;
                // Into the right pill's middle: late in a long run of
                // synthetic drags, the offscreen pointer lands about 20 px
                // right of where it was sent, past the screen's last pixel.
                const x = before ? before.x : destination === rightPill ? destination.width / 2 : destination.width - 1;
                const prior = JSON.stringify(ModulePlaces.places);
                mousePress(item, item.width / 2, 20);
                mouseMove(destination, x, 20, 20); mouseMove(destination, x, 20, 20);
                bar.check(source.dragging && source.dropMoves, key + ': drag reaches peer');
                bar.check(JSON.stringify(ModulePlaces.places) === prior, 'hover does not save placement');
                bar.check(destination.children.some(child => child._at !== undefined && !isNaN(child.target)), 'destination shows insertion line');
                mouseRelease(destination, x, 20); settle();
                bar.check(item.pill === destination && !source.dragging, key + ': same live module arrives');
                bar.check(bar.movableModules.length === 17 && clockPill.modules.length + rightPill.modules.length === 17, 'every module has exactly one instance');
                bar.check(item.pinKey === key, 'pin controls remain available in either pill');
                if (destination === rightPill) bar.check(DrawerPins.pinned(key), key + ': transfer automatically pins');
                else bar.check(!item.stowed && item.visible, key + ': open drawer reveals central modules');
                bar.check(bar.drawerRows.some(row => row.id === 'pin:' + key), 'mode settings remain available in both pills');
                checkCentre('after moving ' + key);
                mouseClick(item, item.width / 2, 20);
                bar.check(OpenPopup.owner === item, key + ': popup still opens');
                OpenPopup.dismiss();
            }
            // The date, the time and Weather can be reordered but never leave.
            function checkFixed(item) {
                const key = item.settingsKey;
                const prior = JSON.stringify(ModulePlaces.places);
                const pins = JSON.stringify(DrawerPins.pins);
                mousePress(item, item.width / 2, 20);
                mouseMove(rightPill, rightPill.width / 2, 20, 20); mouseMove(rightPill, rightPill.width / 2, 20, 20);
                bar.check(!rightPill.children.some(child => child._at !== undefined && !isNaN(child.target) && child.opacity > 0),
                    key + ': the right pill offers no place for it');
                mouseRelease(rightPill, rightPill.width / 2, 20); settle();
                bar.check(item.pill === clockPill && ModulePlaces.centre.includes(key), key + ': stays in the centre pill');
                bar.check(JSON.stringify(ModulePlaces.places) === prior && JSON.stringify(DrawerPins.pins) === pins,
                    key + ': a refused move saves no placement or pin');
                OpenPopup.dismiss();
                bar.check(!clockPill.transferableKeys.includes(key) && !rightPill.transferableKeys.includes(key), key + ': not transferable');
            }
            function run() {
                // Fixed and fused modules.
                bar.check(day.pill === clockPill && clock.pill === clockPill && weather.pill === clockPill, 'the date, the time and Weather start in the centre pill');
                bar.check(bell.pill === clockPill && timerModule.pill === clockPill && bell.trailingControl && timerModule.trailingControl
                    && bell.settingsKey === '' && timerModule.settingsKey === '', 'the bell and timers are fused to the centre pill');
                bar.check(![...ModulePlaces.centre, ...ModulePlaces.right].some(key => key === 'bell' || key === 'countdown'), 'fused modules are not ordered');
                bar.check(recordingNote.pill === clockPill && recordingNote.settingsKey === '' && recordingNote.pinKey === '' && recordingNote.leadingControl,
                    'Privacy is fused to the centre pill\'s left end with the players');
                bar.check(![...ModulePlaces.centre, ...ModulePlaces.right].includes('privacy') && !bar.drawerRows.some(row => row.id === 'pin:privacy'),
                    'Privacy is neither ordered nor pinned');
                bar.check(centralItems().map(item => item.settingsKey).join(',') === 'date,time', 'Auto hides quiet central weather by default');
                bar.check(weather.stowed && drawer.holding, 'quiet central modules are available through the drawer');
                checkCentre('nothing pinned');
                drawer.open = true; settle();
                bar.check(recordingNote.stowed, 'the open drawer leaves idle Privacy out, like the media notes');
                bar.check(centralItems()[0] === day && centralItems()[1] === clock, 'the date, then the time');
                bar.check(bell.pinKey === '' && timerModule.pinKey === '' && !bar.drawerRows.some(row => row.id === 'pin:bell' || row.id === 'pin:countdown'),
                    'the bell and timers have no pin, like the media notes');
                // The timers stub is never idle by itself. (The bell has notices
                // here; test-notification-merge checks it empty.)
                timerModule.quiet = true; settle();
                bar.check(timerModule.stowed, 'the open drawer leaves idle timers out, like the media notes');
                timerModule.quiet = false; settle();
                for (const item of [day, clock, weather]) {
                    const key = item.pinKey;
                    mouseClick(item, item.width / 2, 20, Qt.MiddleButton);
                    bar.check(DrawerPins.pinned(key), 'middle click pins central ' + key);
                    bar.check(item.marksPin, 'central pin mark appears while drawer is open');
                    drawer.open = false; settle();
                    bar.check(!item.stowed && item.visible, 'pinned central module stays visible: ' + key);
                    drawer.open = true; settle();
                    mouseClick(item, item.width / 2, 20, Qt.MiddleButton);
                    bar.check(DrawerPins.mode(key) === 'auto', 'middle click unpins central ' + key);
                }
                for (const item of [day, clock, weather]) checkFixed(item);
                drawer.open = false; settle(); waitVisibility(weather, false);

                // Centring on the date, the time and Weather, whichever are out.
                DrawerPins.setMode('time', 'pinned'); settle();
                checkCentre('the time pinned alone');
                DrawerPins.setMode('date', 'pinned'); settle();
                checkCentre('the date and time pinned');
                weather.quiet = false; settle(); waitVisibility(weather, true);
                checkCentre('Weather coming out joins the span');
                DrawerPins.setMode('weather', 'pinned'); settle();
                checkCentre('the date, the time and Weather pinned');
                ModulePlaces.move('weather', 'centre', 'date', ['date', 'time', 'weather']); settle();
                checkCentre('Weather before the date');
                ModulePlaces.move('weather', 'centre', null, ['weather', 'date', 'time']); settle();
                checkCentre('Weather after the time');
                settle();
                checkCentre('the fused notes grow the pill round the span');

                // The fused notes sit after the ordered modules, the last to
                // merge on the outer edge.
                const lastOrdered = Math.max(...centralItems().map(item => item.Layout.column));
                bar.check(bell.Layout.column > lastOrdered && timerModule.Layout.column > lastOrdered, 'fused notes follow the ordered modules');
                bar.check(bell.Layout.column > timerModule.Layout.column, 'the bell starts outermost');
                timerModule.landing = true; wait(10);
                bar.check(timerModule.Layout.column > bell.Layout.column && clockPill.trailingOrder[0] === timerModule, 'the timer landing last takes the outer edge');
                timerModule.landing = false;
                clockPill.putOutside(bell); settle();
                bar.check(bell.Layout.column > timerModule.Layout.column, 'the bell taking its notice back takes the outer edge');
                checkCentre('trading the fused notes keeps the centre');
                // Privacy and the media notes keep the order they merged in, newest outside.
                clockPill.putOutside(musicNote);
                clockPill.putOutside(recordingNote);
                clockPill.putOutside(nowPlayingNote);
                bar.check(clockPill.leadingOrder[0] === nowPlayingNote && clockPill.leadingOrder[1] === recordingNote && clockPill.leadingOrder[2] === musicNote,
                    'leading notes stack newest first');
                bar.check(nowPlayingNote.Layout.column < recordingNote.Layout.column && recordingNote.Layout.column < musicNote.Layout.column
                    && musicNote.Layout.column < Math.min(...centralItems().map(item => item.Layout.column)), 'leading notes come before the ordered modules, newest outermost');
                clockPill.putOutside(musicNote);
                bar.check(clockPill.leadingOrder.map(note => [nowPlayingNote, recordingNote, musicNote].indexOf(note)).join(',') === '2,0,1',
                    'a note merging again moves out and the others keep their order');

                // Other modules move both ways, and none is locked in.
                drawer.open = true; settle();
                transfer(audio, clockPill, clock);
                checkCentre('an Auto module moved between the pinned ones');
                transfer(network, clockPill, null);
                bar.check(centralItems().length === 5, 'central modules gather round the date, the time and Weather');
                transfer(audio, rightPill, null);
                transfer(network, rightPill, null);
                bar.check(ModulePlaces.centre.slice().sort().join(',') === 'date,time,weather', 'the last movable module can leave the centre');
                DrawerPins.setMode('email', 'drawer');
                transfer(email, clockPill, null);
                bar.check(email.quiet && !email.stowed && email.pinKey === 'email', 'open drawer reveals pinnable quiet central module');
                const emailMode = bar.drawerRows.find(row => row.id === 'pin:email');
                emailMode.set('auto'); wait(10);
                drawer.open = false; settle(); waitVisibility(email, false);
                bar.check(email.stowed && email.pill === clockPill && ModulePlaces.centre.includes('email'), 'central Auto hides quiet module without moving it');
                emailMode.set('pinned'); wait(10); settle(); waitVisibility(email, true);
                checkCentre('a pinned module beside the date, the time and Weather leaves the span alone');
                emailMode.set('drawer'); wait(10); settle(); waitVisibility(email, false);
                drawer.open = true; settle(); waitVisibility(email, true);
                transfer(email, rightPill, null);
                // Every other movable module supports both transfer directions.
                for (const item of bar.movableModules.filter(item => !['date', 'time', 'weather', 'email', 'audio', 'network'].includes(item.settingsKey))) {
                    transfer(item, clockPill, null);
                    transfer(item, rightPill, null);
                }
                transfer(tray, clockPill, null);
                DrawerPins.setMode('tray:fixture', 'drawer'); wait(10);
                drawer.open = false; settle();
                bar.check(!tray.entryTucked && tray.visible, 'Pinned central tray reveals hidden entries');
                DrawerPins.setMode('tray', 'auto'); wait(10); settle(); waitVisibility(tray, false);
                bar.check(tray.entryTucked, 'Auto central tray hides tucked entries');
                drawer.open = true; settle(); waitVisibility(tray, true);
                bar.check(!tray.entryTucked, 'drawer reveals central tray entries');
                DrawerPins.setMode('tray:fixture', 'auto'); wait(10);
                transfer(tray, rightPill, null);

                // The date, the time, Weather and a right module share the drawer modes.
                for (const item of [day, clock, weather, audio]) {
                    const key = item.pinKey;
                    if (DrawerPins.pinned(key)) mouseClick(item, item.width / 2, 20, Qt.MiddleButton);
                    bar.check(!DrawerPins.pinned(key), 'middle click unpins ' + key);
                    const row = bar.drawerRows.find(row => row.id === 'pin:' + key);
                    bar.check(row !== undefined, 'drawer settings include ' + key);
                    row.set('drawer');
                    wait(10);
                    bar.check(row.get() === 'drawer', 'drawer selector changes ' + key);
                    drawer.open = false; settle();
                    waitVisibility(item, false);
                    bar.check(item.stowed && !item.visible, 'Drawer hides ' + key);
                    drawer.open = true; settle();
                    waitVisibility(item, true);
                    bar.check(item.visible && !item.stowed, 'drawer reveals ' + key);
                    mouseClick(item, item.width / 2, 20, Qt.MiddleButton);
                    bar.check(DrawerPins.pinned(key), 'middle click pins ' + key);
                    drawer.open = false; settle();
                    bar.check(item.visible && !item.stowed, 'pinned module remains visible');
                    drawer.open = true;
                }
                checkCentre('the date, the time and Weather pinned again');

                // A cancelled transfer leaves layout and pin mode untouched.
                settle();
                transfer(audio, clockPill, null);
                const prior = JSON.stringify(ModulePlaces.places);
                const pins = JSON.stringify(DrawerPins.pins);
                mousePress(audio, audio.width / 2, 20);
                mouseMove(clockPill, 1, 20, 20); mouseMove(clockPill, 1, 20, 20);
                const gap = (clockPill.mapToItem(host, clockPill.width, 0).x + rightPill.mapToItem(host, 0, 0).x) / 2;
                mouseMove(host, gap, 20, 20); mouseRelease(host, gap, 20); wait(30);
                bar.check(JSON.stringify(ModulePlaces.places) === prior && JSON.stringify(DrawerPins.pins) === pins, 'release between pills cancels without pinning');
                // A real relocation animates the central pill.
                ModulePlaces.move('audio', 'right', null, ['audio']); wait(20);
                bar.check(clockPill.animating && Tooltips.blocked, 'centre position animates and suppresses tooltips');
                settle(); checkCentre('animated layout');
                ModulePlaces.move('audio', 'centre', null, ['audio']); settle();
                checkCentre('moved back');
                DrawerPins.setMode('time', 'drawer');
                drawer.open = false; settle();
                waitVisibility(clock, false);
                bar.check(!clock.visible && clock.stowed, 'the time can remain hidden in the drawer');
                checkCentre('the hidden time leaves the date and Weather as the span');
                DrawerPins.setMode('date', 'auto'); settle();
                DrawerPins.setMode('weather', 'auto'); settle();
                checkCentre('Auto modes keep the date and the time as the span');
                // A player folding into the pill as an icon, and leaving it,
                // returns the date to where it stood once the recoil settles.
                const dayAt = () => day.keyBox.mapToItem(host, 0, 0).x;
                const before = dayAt();
                nowPlaying.player = {}; settle(); waitVisibility(nowPlayingNote, true);
                checkCentre('the player icon merged in');
                bar.check(Math.abs(dayAt() - before) <= 1, 'the date returns after the player merges in: ' + before + ' -> ' + dayAt());
                nowPlaying.player = null; settle(); waitVisibility(nowPlayingNote, false);
                checkCentre('the player icon gone');
                bar.check(Math.abs(dayAt() - before) <= 1, 'the date returns after the player leaves: ' + before + ' -> ' + dayAt());
                bar.check(ModulePlaces.centre.includes('audio'), 'central layout saved');
                console.log('PASS: fixed and fused centre modules, centring on the date, the time and Weather, drawer modes and live transfers');
            }
        }
    }
    PLACEMENT_CONNECTION
    Timer { interval: 200; running: true; onTriggered: { try { test.run(); } catch (e) { console.log('FAIL: ' + e + '\n' + e.stack); } Qt.quit(); } }
}
"""


def main():
    source = (ROOT / "src/bar/Bar.qml").read_text()
    registry = source[source.index('    readonly property var movableModules:'):source.index('    // Split inside')]
    qml = QML.replace('REGISTRY', registry)
    qml = qml.replace('CENTRAL', block(source, 'id: clockPill', 'Pill {'))
    qml = qml.replace('RIGHT', block(source, 'id: rightPill', 'Pill {'))
    qml = qml.replace('DISMISSAL', block(source, 'enabled: drawer.open || OpenPopup.owner', 'MouseArea {'))
    qml = qml.replace('PLACEMENT_CONNECTION', block(source, 'function onCentreKeysChanged', 'Connections {'))
    menu = (ROOT / 'src/modules/SettingsMenu.qml').read_text()
    metadata = menu[menu.index('    readonly property var modules:'):menu.index('    // Running now,')]
    metadata = metadata.replace('readonly property var modules:', 'readonly property var settingsModules:').replace('root.modules', 'bar.settingsModules').replace('root.', 'bar.')
    qml = qml.replace('SETTINGS_METADATA', metadata)
    rows = re.search(r'rows: (\[\.\.\.ModulePlaces\.centre[^\n]+)', menu).group(1)
    qml = qml.replace('DRAWER_ROWS', rows.replace('root.modules', 'bar.settingsModules').replace('root.placement', 'bar.placement'))
    with tempfile.TemporaryDirectory(prefix='qs-centre-') as folder:
        target = fixture_root(folder)
        copy_shell(target)
        (target / 'src/services/Privacy.qml').write_text('pragma Singleton\nimport QtQuick\nQtObject { property string summary: ""; property bool active: false }\n')
        (target / 'src/services/Mpd.qml').write_text('pragma Singleton\nimport QtQuick\nQtObject { property bool loaded: false; property string label: "" }\n')
        for name, contents in RIGHT_TESTS['STUBS'].items():
            if name not in ('src/core/Settings.qml', 'src/core/DrawerPins.qml'):
                if name == 'src/core/OpenPopup.qml':
                    contents = contents.replace('function dismiss()', 'function deselect() { selected = null; } function dismiss()')
                (target / name).write_text(contents)
        paths = target / 'src/core/Paths.qml'
        paths.write_text(paths.read_text().replace('function state(name)', 'function cache(name) { return Quickshell.shellPath("cache/" + name); } function state(name)'))
        (target / 'state').mkdir(exist_ok=True)
        (target / 'src/core/Settings.qml').write_text((ROOT / 'src/core/Settings.qml').read_text())
        for name in ('WeatherPopup',):
            (target / f'src/components/{name}.qml').write_text('import QtQuick\nItem {}\n')
        (target / 'src/components/Glyph.qml').write_text('import QtQuick\nItem { property real inkBase; property color inkColor; property real turn; property int inkSize; implicitWidth: 16; implicitHeight: 20; property string text; property var alternates: []; property int fontSize; property color color; property real nudge: 0; property var shifts: ({}); property bool turnsFromTop: false; property real inkWidth: 0 }\n')
        (target / 'src/components/AppIcon.qml').write_text('import QtQuick\nItem { implicitWidth: 16; implicitHeight: 20; property string windowClass; property bool tightWidth: false }\n')
        (target / 'src/components/RollingText.qml').write_text('import QtQuick\nItem { implicitWidth: 48; implicitHeight: 20; property string text; property var smallRanges; property bool tightWidth: false; property int fontSize }\n')
        (target / 'src/modules/Clock.qml').write_text('import QtQuick\nimport qs.src.components\nBarItem { id: root; settingsKey: "time"; property int middleClicks: 0; actions: ({ [Qt.MiddleButton]: () => root.middleClicks++ }); popup: Component { Item {} } Rectangle { implicitWidth: 50; implicitHeight: 20 } }\n')
        (target / 'src/modules/Day.qml').write_text('import QtQuick\nimport qs.src.components\nBarItem { settingsKey: "date"; popup: Component { Item {} } Rectangle { implicitWidth: 70; implicitHeight: 20 } }\n')
        (target / 'src/services/Timers.qml').write_text('pragma Singleton\nimport QtQuick\nQtObject { property var timerSide: null; property var alarmSide: null }\n')
        (target / 'src/modules/Timers.qml').write_text('import QtQuick\nimport qs.src.components\nBarItem { settingsKey: "countdown"; property var side; property bool expanded: false; property bool wantsExpansion: false; property bool collapsed: false; property real handoffProgress: 1; property real handoffOffset: 0; property bool landing: false; property string landingGlyph: ""; readonly property Item icon: null; signal expandRequested(); popup: Component { Item {} } Rectangle { implicitWidth: 16; implicitHeight: 20 } }\n')
        (target / 'src/modules/Drawer.qml').write_text('import QtQuick\nimport qs.src.components\nBarItem { property bool open: false; property bool out: open; property real windup: 0; property bool moving: false; property bool holding: false; property bool pointerNear: false; present: holding; Rectangle { implicitWidth: 8; implicitHeight: 20 } }\n')
        (target / 'src/modules/LauncherButton.qml').write_text('import QtQuick\nimport qs.src.components\nBarItem { Rectangle { implicitWidth: 16; implicitHeight: 20 } }\n')
        names = ['Audio', 'Email', 'Tasks', 'Updater', 'Feeds', 'NotificationBell', 'IdleInhibit', 'NightMode', 'Sys', 'Drives', 'Energy', 'Bluetooth', 'Network', 'Tray', 'Language']
        for name in names:
            tucked = re.search(r'            readonly property bool tucked: [^\n]+', (ROOT / 'src/modules/Tray.qml').read_text()).group(0)
            extra = 'id: root; property bool drawerOut: false; readonly property bool tucks: DrawerPins.kept("tray:fixture"); readonly property bool entryTucked: entry.tucked; Item { id: entry; property var modelData: ({id: "fixture"}); ' + tucked + ' }' if name == 'Tray' else ''
            if name == 'NotificationBell': extra = 'property bool noticeMerging: false; property bool handingOff: false; property real handoffProgress: 1; property real handoffX: 0;'
            quiet = 'true' if name in ('Email', 'Updater', 'Feeds') else 'false'
            if name == 'Tray': quiet = 'DrawerPins.kept("tray:fixture")'
            (target / f'src/modules/{name}.qml').write_text(f'import QtQuick\nimport qs.src.core\nimport qs.src.bar\nimport qs.src.components\nBarItem {{ {extra} quiet: {quiet}; popup: Component {{ Item {{}} }} Rectangle {{ implicitWidth: 22; implicitHeight: 20 }} }}\n')
        (target / 'src/services/Weather.qml').write_text("pragma Singleton\nimport QtQuick\nQtObject { property string tooltip: 'Weather'; property string icon: 'sun'; property var tints: ({}); property bool outlook: true; property bool stale: false; function refresh(force) {} function formatTemperature(value, unit) { return ''; } function temperatureFigure(value) { return ''; } }\n")
        theme = (target / 'src/core/Theme.qml').read_text().replace('property int glyphSize:', 'property int textSize: 14; property var figures: ({}); function barInk(item, color) { return color; } property int trayGlyphSize: 16; property real dimOpacity: 0.5; property int glyphSize:')
        glyphs = {key: 'icon' for key in re.findall(r'Theme.glyph\.(\w+)', metadata)}
        glyphs.update(pin='pin', track='music', micMuted='mic', vol=['volume'], wifiStrength=['wifi'],
                      timer='timer', timerPaused='paused', timerRing='ring', alarm='alarm')
        theme = re.sub(r'property var glyph: [^\n]+', 'property var glyph: (' + json.dumps(glyphs) + ')', theme)
        (target / 'src/core/Theme.qml').write_text(theme)
        run_shell(target, qml)
        saved = read_settings(target)['modulePlaces']
        centre_order, right_order = saved['centre'], saved['right']
        restart = '''import QtQuick
import Quickshell
import qs.src.core
import qs.src.bar
ShellRoot {
property var centre: ModulePlaces.centre
property var centreOrder: ModulePlaces.centre
property var rightOrder: ModulePlaces.right
property var pins: DrawerPins.pins
Timer { interval: 150; running: true; onTriggered: {
    if (centre.slice().sort().join(',') !== 'audio,date,time,weather' || !DrawerPins.kept('time') || JSON.stringify(centreOrder) !== 'CENTRE_ORDER' || JSON.stringify(rightOrder) !== 'RIGHT_ORDER') console.log('FAIL: saved layout or drawer mode: ' + centre.join(','));
    else console.log('PASS: module places and drawer modes survive restart');
    Qt.quit();
} } }'''
        run_shell(target, restart.replace('CENTRE_ORDER', json.dumps(centre_order, separators=(',', ':'))).replace('RIGHT_ORDER', json.dumps(right_order, separators=(',', ':'))))


if __name__ == '__main__':
    main()
