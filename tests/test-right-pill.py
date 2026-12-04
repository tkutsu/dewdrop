#!/usr/bin/env python3
"""Test order logic, saved state, and the real pill's pointer and layout behavior."""

import json
import os
from pathlib import Path
from test_support import fixture_root
import shutil
import subprocess
import tempfile

from test_support import copy_shell, read_settings, shell_env

ROOT = Path(__file__).resolve().parents[1]

LOGIC = r"""
const fs = require('fs');
const vm = require('vm');
const assert = require('assert/strict');
const context = vm.createContext({});
// Top-level consts stay out of a vm context's globals, so hand them over.
vm.runInContext(fs.readFileSync(process.argv[1], 'utf8') + '\nthis.defaults = defaults; this.fixed = fixedCentre;', context);
const { normalise, move, defaults, fixed } = context;
const equal = (actual, expected) => assert.equal(JSON.stringify(actual), JSON.stringify(expected));
const plain = places => JSON.parse(JSON.stringify(places));
const start = plain(normalise(null));
equal(start, { centre: defaults.centre, right: defaults.right });
for (const bad of [{}, 'audio', 42, { centre: 'audio', right: null }]) equal(normalise(bad), start);
// Duplicates and keys in both pills keep their first place, unknown keys
// (Privacy, fused since) go;
// fixed modules come back to the centre, missing ones go to their pill's end.
equal(normalise({ centre: ['audio', 'weather', 'audio', 'obsolete'], right: ['privacy', 'network', 'audio'] }),
    { centre: ['audio', 'weather', 'date', 'time'], right: ['network', ...defaults.right.filter(k => !['audio', 'network'].includes(k))] });
// Within a pill: visible slots refill, hidden modules keep theirs.
const visible = ['audio', 'tasks', 'network'];
const moved = plain(move(start, 'audio', 'right', null, visible));
const expected = [...defaults.right];
expected[0] = 'tasks'; expected[2] = 'network'; expected[defaults.right.indexOf('network')] = 'audio';
equal(moved.right, expected);
equal(moved.centre, defaults.centre);
equal(move(moved, 'audio', 'right', 'tasks', visible).right, defaults.right);
for (const noop of [['audio', 'tasks'], ['audio', 'audio'], ['email', null], ['audio', 'email']])
    equal(move(start, noop[0], 'right', noop[1], visible), start);
equal(move(start, 'audio', 'right', null, ['audio']), start);
// Between pills: out of one list, into the other at the drop.
const across = plain(move(start, 'audio', 'centre', 'date', [...defaults.centre, 'audio']));
equal(across.centre, ['audio', 'date', 'time', 'weather']);
equal(across.right, defaults.right.filter(k => k !== 'audio'));
const back = plain(move(across, 'audio', 'right', null, ['email', 'audio']));
equal(back.centre, defaults.centre);
equal(back.right, [...defaults.right.filter(k => k !== 'audio'), 'audio']);
// Fixed modules never leave the centre.
for (const key of fixed) equal(move(start, key, 'right', null, [key, 'audio']), start);
const keys = defaults.right;
for (let source = 0; source < keys.length; source++) {
    for (let slot = 0; slot <= keys.length; slot++) {
        const before = keys[slot] ?? null;
        const wanted = [...keys];
        if (before !== keys[source]) {
            wanted.splice(source, 1);
            wanted.splice(before === null ? wanted.length : wanted.indexOf(before), 0, keys[source]);
        }
        equal(move(start, keys[source], 'right', before, keys).right, wanted);
    }
}
console.log('PASS: normalisation, visible slots, transfers and moves in both directions');
"""

POINTER = r"""
import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtTest
import Quickshell
import qs.src.core
import qs.src.bar
import qs.src.components
ShellRoot {
    id: root
    property int clicks: 0
    property int rights: 0
    function check(ok, message) { if (!ok) throw new Error(message); }
    Window {
        visible: true; width: 1000; height: 250
        Item {
            id: host
            width: 850; height: 100; x: 30; y: 30
            Pill {
                id: pill
                place: 'right'
                drawsSlab: false
                BarItem { id: drawer; Rectangle { implicitWidth: 12; implicitHeight: 20 } }
                BarItem {
                    id: audio
                    pinKey: 'audio'
                    tooltip: 'Audio'
                    popup: Component { Item {} }
                    actions: ({ [Qt.RightButton]: () => root.rights++ })
                    Rectangle { implicitWidth: 30; implicitHeight: 20 }
                }
                BarItem {
                    id: email
                    pinKey: 'email'
                    actions: ({ [Qt.LeftButton]: () => root.clicks++, [Qt.RightButton]: () => root.rights++ })
                    Rectangle { implicitWidth: 40; implicitHeight: 20 }
                }
                BarItem {
                    id: tasks
                    pinKey: 'tasks'
                    Rectangle { implicitWidth: 22; implicitHeight: 20 }
                }
                BarItem {
                    id: network
                    settingsKey: 'network'
                    ClickArea {
                        id: trayClick
                        implicitWidth: 42; implicitHeight: 20
                        actions: ({ [Qt.LeftButton]: () => root.clicks++, [Qt.RightButton]: () => root.rights++ })
                    }
                }
                BarItem { id: language; pinKey: 'language'; Rectangle { implicitWidth: 15; implicitHeight: 20 } }
                BarItem { id: launcher; actions: ({ [Qt.LeftButton]: () => root.clicks++ }); Rectangle { implicitWidth: 12; implicitHeight: 20 } }
            }
        }
        TestCase {
            id: test
            name: 'RightPill'
            when: false
            function drag(item, point) {
                mousePress(item, item.width / 2, item.height / 2, Qt.LeftButton);
                mouseMove(pill, point.x, point.y, 20);
                mouseMove(pill, point.x, point.y, 20);
                root.check(pill.dragging, 'drag takes over the child');
                root.check(item.reordering, 'source dims');
                mouseRelease(pill, point.x, point.y, Qt.LeftButton);
                root.check(!pill.dragging, 'release ends the drag');
                wait(30);
            }
            function run() {
                root.check(audio.x < email.x && email.x < tasks.x && tasks.x < network.x, 'default layout');
                mouseClick(audio, audio.width / 2, 20, Qt.LeftButton);
                root.check(OpenPopup.owner === audio, 'popup opener gets a plain left click');
                mouseClick(audio, audio.width / 2, 20, Qt.MiddleButton);
                root.check(DrawerPins.pinned('audio'), 'middle click pins');
                mouseClick(audio, audio.width / 2, 20, Qt.RightButton);
                root.check(root.rights === 1, 'right click reaches module');
                mouseClick(email, email.width / 2, 20, Qt.LeftButton);
                mouseClick(trayClick, trayClick.width / 2, 10, Qt.LeftButton);
                root.check(root.clicks === 2, 'module and nested tray-style clicks');
                drag(audio, Qt.point(language.x + language.width, 20));
                root.check(OpenPopup.owner === null, 'drag dismisses popup');
                root.check(audio.x > language.x && audio.x < launcher.x, 'first module moves to the last slot');
                root.check(ModulePlaces.right[0] === 'email', 'drop updates order');
                root.check(ModulePlaces.right[3] === 'updater', 'hidden key keeps its slot');
                const saved = JSON.stringify(ModulePlaces.right);
                const clicks = root.clicks;
                drag(network, Qt.point(-30, 20));
                root.check(JSON.stringify(ModulePlaces.right) === saved, 'outside release leaves order unchanged');
                root.check(root.clicks === clicks, 'nested tray-style drag suppresses click');
                mousePress(email, email.width / 2, 20, Qt.LeftButton);
                mouseMove(pill, launcher.x - 1, 20, 20);
                mouseMove(pill, launcher.x - 1, 20, 20);
                root.check(pill.dragging, 'module drag starts');
                email.stowed = true; wait(30);
                root.check(!pill.dragging, 'stowed source cancels');
                mouseRelease(pill, launcher.x - 1, 20, Qt.LeftButton);
                root.check(JSON.stringify(ModulePlaces.right) === saved, 'cancelled source writes nothing');
                email.stowed = false; wait(30);
                drag(audio, Qt.point(email.x, 20));
                root.check(audio.x < email.x, 'last module moves back to first');
                mousePress(tasks, tasks.width / 2, 20, Qt.LeftButton);
                mouseMove(pill, network.x + network.width, 20, 20);
                mouseMove(pill, network.x + network.width, 20, 20);
                root.check(pill.dragging, 'middle module drag starts');
                tasks.present = false; wait(30);
                root.check(!pill.dragging, 'removed source cancels');
                mouseRelease(pill, 10, 20, Qt.LeftButton);
                tasks.present = true; wait(30);
                const beforeNoop = JSON.stringify(ModulePlaces.right);
                mousePress(email, email.width / 2, 20, Qt.LeftButton);
                mouseMove(pill, launcher.x - 1, 20, 20); mouseMove(pill, launcher.x - 1, 20, 20);
                root.check(pill.dragging, 'drag starts before controller is disabled');
                pill.order = []; mouseMove(pill, launcher.x - 2, 20, 20); wait(30);
                root.check(!pill.dragging, 'disabling the controller cancels the drag');
                mouseRelease(pill, launcher.x - 1, 20, Qt.LeftButton);
                pill.order = Qt.binding(() => ModulePlaces.right); wait(30);
                root.check(JSON.stringify(ModulePlaces.right) === beforeNoop, 'disabled controller writes nothing');
                root.check(!ModulePlaces.move('audio', 'right', 'email', pill.shown.filter(m => pill.order.includes(m.settingsKey)).map(m => m.settingsKey)), 'own slot does not write');
                root.check(JSON.stringify(ModulePlaces.right) === beforeNoop, 'own slot preserves order');
                const own = email.x + email.width - 1;
                mousePress(email, email.width / 2, 20, Qt.LeftButton);
                mouseMove(pill, own, 20, 20); mouseMove(pill, own, 20, 20);
                root.check(pill.dragging && !pill.dropMoves, 'own slot shows no drop line');
                mouseRelease(pill, own, 20, Qt.LeftButton);
                root.check(JSON.stringify(ModulePlaces.right) === beforeNoop, 'own slot drop writes nothing');
                mousePress(launcher, launcher.width / 2, 20, Qt.LeftButton);
                mouseMove(pill, email.x, 20, 20); mouseMove(pill, email.x, 20, 20);
                root.check(!pill.dragging, 'launcher stays fixed');
                mouseRelease(pill, email.x, 20, Qt.LeftButton);
                console.log('PASS: pill pointer, popup, pin, order and cancellation');
            }
        }
    }
    Timer { interval: 200; running: true; onTriggered: { try { test.run(); } catch (e) { console.log('FAIL: ' + e); } Qt.quit(); } }
}
"""

STUBS = {
    'src/core/DrawerPins.qml': "pragma Singleton\nimport QtQuick\nQtObject { property var pins: ({}); function pinned(k) { return pins[k] === true; } function kept(k) { return pins[k] === false; } function toggle(k) { const next = Object.assign({}, pins); next[k] = !pinned(k); pins = next; } }",
    'src/core/OpenPopup.qml': "pragma Singleton\nimport QtQuick\nQtObject { property Item selected: null; property Item owner: null; function dismiss() { owner = null; } function close(item) { if (owner === item) owner = null; } function toggle(item) { owner = owner === item ? null : item; } function browse(item, hovered) {} }",
    'src/core/Theme.qml': """pragma Singleton
import QtQuick
QtObject {
    property int gap: 10; property int barHeight: 30; property int barInset: 4
    property int barMargin: 5; property int pillPad: 6; property int pillRadius: 15
    property real pillTrack: 1; property real pillTrackFoot: 1; property real pillTrackRest: 0.2
    property color fg: 'white'; property color backdrop: 'black'; property color tint: 'black'; property color barBg: 'black'
    property var smooth: ({spring: 8, damping: 0.6}); property var snappy: ({spring: 9, damping: 0.45}); property var bouncy: ({spring: 3, damping: 0.4})
    property int moduleEnterMs: 200; property int moduleExitMs: 220; property int moduleRetireMs: 150
    property int moduleOpenMs: 240; property int moduleCloseMs: 200; property real moduleSink: 4; property int moduleRiseMs: 100
    property int startMs: 10000; property int foldMs: 100; property int fadeMs: 120
    property int pressDip: 1; property int pinMarkSize: 6; property int pinGlyphSize: 6
    property color markRimTop: 'white'; property int iconSize: 12
    property real glassBend: 1
    property int markInset: 3; property int keyMarkWidth: 24
    property int focusDotSize: 4; property real focusDotLine: 23; property int markMs: 200; property int badgeSize: 12; property real focusDotClearance: 1.5
    property Item pressedInk: null; property real pressedLift: 0
    property color selectionStrong: 'grey'; property color markLifted: 'white'
    property int glyphSize: 16
    property string bodyFont: 'sans'; property int bodyWeight: 400; property int rollMs: 300
    property int twinMs: 300; property int foldLandMs: 192
    property var glyph: ({pin: 'p', nightOn: 'on', nightOff: 'off'})
    function moduleOpacity(progress) { return Math.min(1, progress / 0.55); }
    function moduleScale(progress) { return 0.8 + 0.2 * progress; }
    function moduleRetireScale(progress) { return 0.7 + 0.3 * progress; }
    function pillTop(height) { return (height - barHeight) / 2; }
    function mix(a, b, c) { return a; }
    function badgeBg(item) { return 'black'; }
    property color badgeFg: 'white'
} """,
    'src/core/Paths.qml': "pragma Singleton\nimport Quickshell\nSingleton { function state(name) { return Quickshell.shellPath('state/' + name); } }",
    'src/components/Liquid.qml': "import QtQuick\nItem { property var backdrop; property vector4d box0; property real reach; property vector4d fill; property vector4d rimTop; property real rimFrom; property real rimTo; property real bend }",
    'src/components/Rim.qml': "import QtQuick\nItem { property real radius; property real lineWidth; property color topColor; property color bottomColor }",
    'src/components/Glyph.qml': "import QtQuick\nItem { property real inkBase; property string text; property var alternates: []; property int fontSize; property int inkSize: 0; property color color; property color inkColor; property real nudge: 0; property var shifts: ({}); property real turn: 0; property bool turnsFromTop: false; property real inkWidth: 0 }",
    'src/components/Badge.qml': "import QtQuick\nItem {}",
    'src/components/HoverPopup.qml': "import QtQuick\nItem { property Item anchorItem; property bool hovered; property bool pressed; property bool open; property string text; property Component popup; property var item: null }",
}


RESTORED_LAYOUT = r"""
import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import qs.src.core
import qs.src.bar
import qs.src.components
ShellRoot {
    id: root
    Window {
        visible: true; width: 1000; height: 250
        Item {
            id: host
            width: 850; height: 100
            Loader {
                id: loader
                sourceComponent: Pill {
                    place: 'right'
                    drawsSlab: false
                    BarItem { Rectangle { implicitWidth: 12; implicitHeight: 20 } }
                    BarItem { id: audio; pinKey: 'audio'; Rectangle { implicitWidth: 30; implicitHeight: 20 } }
                    BarItem { id: network; settingsKey: 'network'; Rectangle { implicitWidth: 30; implicitHeight: 20 } }
                    BarItem { id: language; pinKey: 'language'; Rectangle { implicitWidth: 30; implicitHeight: 20 } }
                    BarItem { id: launcher; Rectangle { implicitWidth: 12; implicitHeight: 20 } }
                    function setPresent(value) { audio.present = network.present = language.present = value; }
                    function checkPosition(why) {
                        if (!(audio.x > language.x && audio.x < launcher.x))
                            throw Error(why + ': volume reset from beside launcher to the left');
                        if (JSON.stringify(ModulePlaces.right) !== JSON.stringify(EXPECTED_ORDER))
                            throw Error(why + ': saved order changed');
                    }
                }
            }
        }
        TestCase {
            id: test
            when: false
            function run() {
                loader.item.checkPosition('restart');
                host.visible = false; wait(30); host.visible = true; wait(30);
                loader.item.checkPosition('bar restored');
                loader.item.setPresent(false); wait(30);
                loader.item.setPresent(true); wait(30);
                loader.item.checkPosition('modules restored');
                loader.active = false; wait(30); loader.active = true; wait(30);
                loader.item.checkPosition('pill recreated');
                console.log('PASS: restored volume stays beside launcher');
            }
        }
    }
    Timer { interval: 200; running: true; onTriggered: { try { test.run(); } catch (e) { console.log('FAIL: ' + e); } Qt.quit(); } }
}
"""


MOVING_LAYOUT = r"""
import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import qs.src.core
import qs.src.bar
import qs.src.components
ShellRoot {
    Window {
        visible: true; width: 600; height: 100
        Item {
            id: host; width: 600; height: 80
            Pill {
                id: pill; side: Pill.Side.Right; place: 'right'; drawsSlab: false
                BarItem { id: audio; pinKey: 'audio'; stowed: true; Rectangle { implicitWidth: 60; implicitHeight: 20 } }
                BarItem { id: network; pinKey: 'network'; Rectangle { implicitWidth: 30; implicitHeight: 20 } }
                BarItem { id: launcher; Rectangle { implicitWidth: 40; implicitHeight: 20 } }
            }
        }
        TestCase {
            id: test; when: false
            function run() {
                const saved = JSON.stringify(ModulePlaces.right);
                for (let cycle = 0; cycle < 4; cycle++) {
                    const point = network.mapToItem(host, network.width / 2, 20);
                    mousePress(host, point.x, point.y);
                    audio.stowed = !audio.stowed; wait(30);
                    mouseMove(host, point.x + 20, point.y, 20);
                    mouseMove(host, point.x + 21, point.y, 20);
                    if (!pill.dragging || pill.dragSource !== network) throw Error('fold changed the pressed module');
                    mouseRelease(host, point.x + 21, point.y); wait(30);
                    if (JSON.stringify(ModulePlaces.right) !== saved) throw Error('fold reordered modules on a drop in the original slot');
                }
                const fixedPoint = launcher.mapToItem(host, launcher.width / 2, 20);
                mousePress(host, fixedPoint.x, fixedPoint.y);
                audio.stowed = false; wait(30);
                mouseMove(host, fixedPoint.x - 20, fixedPoint.y, 20);
                mouseMove(host, fixedPoint.x - 21, fixedPoint.y, 20);
                if (pill.dragging) throw Error('fold turned a fixed control into a drag source');
                mouseRelease(host, fixedPoint.x - 21, fixedPoint.y); wait(30);
                if (JSON.stringify(ModulePlaces.right) !== saved) throw Error('fixed control rewrote order');
                const absentPoint = network.mapToItem(host, network.width / 2, 20);
                mousePress(host, absentPoint.x, absentPoint.y);
                network.present = false; wait(30);
                mouseMove(host, absentPoint.x - 20, absentPoint.y, 20);
                mouseMove(host, absentPoint.x - 21, absentPoint.y, 20);
                if (pill.dragging) throw Error('absent pressed module started a drag');
                mouseRelease(host, absentPoint.x - 21, absentPoint.y); wait(30);
                if (JSON.stringify(ModulePlaces.right) !== saved) throw Error('absent source rewrote order');
                console.log('PASS: folding pill retains the pressed source; fixed and absent sources cannot reorder');
            }
        }
    }
    Timer { interval: 200; running: true; onTriggered: { try { test.run(); } catch(e) { console.log('FAIL: '+e); } Qt.quit(); } }
}
"""


def run_shell(target, source):
    (target / 'shell.qml').write_text(source)
    env = shell_env(target)
    for key in ('WAYLAND_DISPLAY', 'HYPRLAND_INSTANCE_SIGNATURE'):
        env.pop(key, None)
    result = subprocess.run(['qs', '-p', str(target), '--no-color'], env=env, capture_output=True, text=True, timeout=15)
    output = result.stdout + result.stderr
    print(output, end='')
    assert result.returncode == 0 and 'PASS:' in output and 'FAIL:' not in output, output
    for error in ('ReferenceError:', 'TypeError:', 'Binding loop', 'Failed to load configuration', 'Cannot assign', 'Unable to assign'):
        assert error not in output, output
    return output


def check_placement(target):
    # Real settings, saved placement, and night-mode module with a fake display service.
    (target / 'src/modules').mkdir(exist_ok=True)
    (target / 'src/services').mkdir(exist_ok=True)
    for name in ('src/core/Settings.qml', 'src/core/DrawerPins.qml', 'src/modules/NightMode.qml'):
        shutil.copyfile(ROOT / name, target / name)
    (target / 'settings.default.json').write_text('{}')
    (target / 'settings.json').write_text('{"src/modules":{"night":false,"audio":false}}')
    (target / 'src/components/DisplayPopup.qml').write_text('import QtQuick\nItem {}\n')
    (target / 'src/services/NightMode.qml').write_text("pragma Singleton\nimport QtQuick\nQtObject { property bool present: true; property bool on: false; property int brightness: on ? 70 : 100; property string icon: on ? 'on' : 'off'; property string tooltip: 'Night mode'; function toggle() { on = !on; } function nudge(up) {} }\n")
    run_shell(target, r"""import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import qs.src.core
import qs.src.bar
import qs.src.components
import qs.src.modules as Modules
import qs.src.services as Services
ShellRoot {
    id: root
    property bool drawerOpen: false
    function check(ok, message) { if (!ok) throw Error(message); }
    TestCase { id: test; when: false }
    Window {
        visible: true; width: 320; height: 100
        Modules.NightMode { id: night; pinKey: 'night'; stowed: !showsClosed && !root.drawerOpen }
        BarItem { id: audio; pinKey: 'audio'; quiet: true; stowed: !showsClosed && !root.drawerOpen }
        Item {
            id: host; y: 40; width: 320; height: 40
            Pill {
                id: pill; side: Pill.Side.Right; drawsSlab: false
                BarItem { id: mail; pinKey: 'email'; quiet: true; stowed: !showsClosed; Rectangle { implicitWidth: 20; implicitHeight: 20 } }
                BarItem { id: rest; Rectangle { implicitWidth: 20; implicitHeight: 20 } }
            }
        }
    }
    Timer { interval: 200; running: true; onTriggered: {
        try {
            root.check(night.here && audio.here, 'legacy false settings cannot remove modules');
            root.check(night.stowed && !night.visible, 'Auto folds night mode when off');
            root.drawerOpen = true;
            root.check(night.visible && audio.visible, 'drawer reveals quiet modules');
            root.drawerOpen = false;
            Services.NightMode.on = true;
            root.check(night.visible && !night.stowed, 'Auto shows night mode when on');
            DrawerPins.setMode('night', 'drawer');
            test.wait(30);
            root.check(night.here && night.stowed, 'Drawer keeps active night mode within reach');
            root.drawerOpen = true;
            root.check(night.visible, 'drawer reveals active night mode');
            root.drawerOpen = false;
            DrawerPins.setMode('night', 'pinned');
            test.wait(30);
            Services.NightMode.on = false;
            root.check(night.visible && !night.stowed, 'Pinned shows night mode even when off');
            night.present = false;
            root.check(!night.here && !night.visible, 'absence still overrides placement');
            night.listedAbsent = true;
            test.wait(30);
            root.check(night.here && night.stowed && !night.visible, 'an absent module, even pinned, stays off the closed bar');
            root.drawerOpen = true;
            test.wait(400);
            root.check(night.visible && !night.stowed, 'the open drawer lists an absent module');
            root.check(night.acceptedButtons === Qt.NoButton && night.pressAction === null, 'an absent module opens and runs nothing');
            root.drawerOpen = false;
            root.check(night.stowed, 'it folds away with the drawer');
            DrawerPins.setMode('email', 'hover');
            root.check(DrawerPins.mode('email') === 'auto', 'an unknown mode is Auto');
            console.log('PASS: legacy settings ignored; Auto, Pinned and Drawer preserve access; absent modules listed in the open drawer');
        } catch (e) { console.log('FAIL: ' + e); }
        Qt.quit();
    } }
}
""")


def main():
    subprocess.run(['node', '-e', LOGIC, str(ROOT / 'src/lib/ModulePlaces.js')], check=True)
    with tempfile.TemporaryDirectory(prefix='quickshell-right-pill-test-') as folder:
        target = fixture_root(folder)
        copy_shell(target)
        (target / 'src/components').mkdir(exist_ok=True)
        (target / 'state').mkdir(exist_ok=True)
        (target / 'runtime').mkdir(mode=0o700, exist_ok=True)
        for name, text in STUBS.items():
            (target / name).write_text(text)
        # Loading absent or malformed places must not repair them until a changed drop.
        state = target / 'settings.json'
        blank = state.read_text()
        load = """import QtQuick
import Quickshell
import qs.src.core
import qs.src.bar
ShellRoot { Timer { interval: 150; running: true; onTriggered: {
    if (ModulePlaces.right[0] !== 'audio' || ModulePlaces.right.length + ModulePlaces.centre.length !== 17 || ModulePlaces.right.includes('bell') || ModulePlaces.centre.includes('countdown')) console.log('FAIL: defaults');
    else if (ModulePlaces.move('audio', 'right', 'tasks', ['audio', 'tasks'])) console.log('FAIL: no-op');
    else console.log('PASS: defaults and no-op');
    Qt.quit();
} } }"""
        run_shell(target, load)
        assert state.read_text() == blank, 'missing places were written on load or no-op'
        for malformed in ('{"modulePlaces": "audio"}', '{"modulePlaces": {"right": "audio"}}'):
            state.write_text(malformed)
            run_shell(target, load)
            assert state.read_text() == malformed, 'malformed places were rewritten'
        state.write_text(blank)
        run_shell(target, MOVING_LAYOUT)
        run_shell(target, POINTER)
        saved = read_settings(target)['modulePlaces']['right']
        restart = """import QtQuick
import Quickshell
import qs.src.core
import qs.src.bar
ShellRoot { Timer { interval: 150; running: true; onTriggered: {
    console.log('ORDER:' + JSON.stringify(ModulePlaces.right));
    console.log('PASS: saved order reloaded'); Qt.quit();
} } }"""
        output = run_shell(target, restart)
        assert 'ORDER:' + json.dumps(saved, separators=(',', ':')) in output, output
        print('PASS: order survives a fresh shell process')
        # Keep a custom order on disk: the pointer checks above finish at defaults.
        save_volume = """import QtQuick
import Quickshell
import qs.src.core
import qs.src.bar
ShellRoot { Timer { interval: 150; running: true; onTriggered: {
    if (!ModulePlaces.move('audio', 'right', null, ['audio', 'network', 'language']))
        console.log('FAIL: volume did not move');
    else console.log('PASS: saved volume beside launcher');
    Qt.quit();
} } }"""
        run_shell(target, save_volume)
        saved = read_settings(target)['modulePlaces']['right']
        assert [key for key in saved if key in ('audio', 'network', 'language')][-1] == 'audio', 'fixture must save volume in the last visible slot'
        run_shell(target, RESTORED_LAYOUT.replace('EXPECTED_ORDER', json.dumps(saved)))
        assert read_settings(target)['modulePlaces']['right'] == saved, 'restoring the layout rewrote the order'
        check_placement(target)


if __name__ == '__main__':
    main()
