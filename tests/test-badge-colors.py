#!/usr/bin/env python3
"""Module badges: a dot in its icon's ink, a count clear over a gap cut in the icon, through layout moves."""

from pathlib import Path
from test_support import fixture_root
import re
import subprocess
import tempfile

from test_support import ROOT, copy_shell, shell_env


SCENARIO = r"""
import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import qs.src.core
import qs.src.components
import qs.src.services
ShellRoot {
    id: root
    property int failures: 0
    QtObject {
        id: picture
        property string path: 'fixture.png'
        property bool glass: true
        property real zoom: 1.2
        property real offsetX: 0
        property real offsetY: 0
        property size natural: Qt.size(0, 0)
        property color average: '#808080'
        property real opacity: 1
    }
    QtObject {
        id: renderer
        property var wallpaperLayers: [picture, picture]
        property var front: picture
        property var back: picture
        property real progress: 0
        function startFade() {}
    }
    Window {
        visible: true; width: 400; height: 200
        WallpaperStrip {
            id: strip
            screen: ({name: 'badge-fixture', width: 400, height: 200})
            width: 400; height: 40
        }
        Pill {
            id: first
            side: Pill.Side.Left; edges: false; backdrop: strip
            order: ['count', 'spacer']
            BarItem {
                id: module
                settingsKey: 'count'
                BadgedGlyph { id: glyph; glyph: 'M'; badge: '2' }
            }
            BarItem {
                settingsKey: 'spacer'
                Item { implicitWidth: 120; implicitHeight: Theme.barHeight }
            }
        }
        Pill {
            id: second
            side: Pill.Side.Right; edges: false; backdrop: strip
            order: ['count', 'other']
            BarItem {
                settingsKey: 'other'
                Item { implicitWidth: 100; implicitHeight: Theme.barHeight }
            }
        }
        TestCase {
            id: test
            when: false
            function check(ok, message) {
                console.log((ok ? 'PASS: ' : 'FAIL: ') + message);
                if (!ok) root.failures++;
            }
            function same(a, b) {
                return Math.abs(a.r - b.r) < 0.002 && Math.abs(a.g - b.g) < 0.002 && Math.abs(a.b - b.b) < 0.002;
            }
            function badge() { return glyph.children.find(child => child instanceof Badge); }
            function run() {
                Wallpaper.registerBackdrop('badge-fixture', renderer);
                wait(30);
                // Deterministic cached samples; no image decoding or subprocesses.
                const cells = [];
                for (let y = 0; y < 20; y++)
                    for (let x = 0; x < 60; x++)
                        cells.push(Qt.rgba(x / 59, y / 19, 1 - x / 59, 1));
                strip.stripFor(picture).children[0].grid = {nx: 60, cells};
                wait(30);
                check(strip.sampled, 'wallpaper colour grid is ready');
                const icon = glyph.children[0];
                // The mask stands where the icon does, which reaches into the
                // gaps when it has an overhang (the bell's), so the cut is
                // compared in the badge's own frame.
                const mask = () => glyph.children.find(item => item.visible === false && item.children.length === 1);
                const hole = () => mask().children[0];
                const disc = badge().children[0].children[0];
                const cutIsDisc = () => hole().width === badge().width + 2 * Theme.badgeClearance && hole().height === badge().height + 2 * Theme.badgeClearance
                    && mask().x + hole().x === badge().x - Theme.badgeClearance && hole().y === badge().y - Theme.badgeClearance
                    && hole().radius === hole().height / 2;
                // Counts by default are dots now: show the figure.
                Settings.user = {badgeCount: 'always'};
                tryVerify(() => badge().morph === 1, 1500);
                check(disc.color.a === 0, 'a count has no disc of its own');
                check(icon.layer.enabled && cutIsDisc(), 'its disc is cut out of the icon, so the pill shows behind the figure');
                glyph.badge = '12';
                tryVerify(() => badge().width > Theme.badgeSize && cutIsDisc(), 1500);
                check(badge().width > Theme.badgeSize && cutIsDisc(), 'a two-digit count cuts its capsule');
                glyph.badge = '2';
                tryVerify(() => badge().width === Theme.badgeSize, 1500);
                const iconWidth = glyph.implicitWidth;
                glyph.dot = true;
                tryVerify(() => badge().morph === 0, 1000);
                check(icon.layer.enabled, 'the dot cuts a clear gap out of the icon');
                check(hole().width === badge().width + Theme.focusDotClearance * 2
                    && mask().x + hole().x + hole().width / 2 === badge().x + badge().width / 2
                    && hole().y + hole().height / 2 === badge().y + badge().height / 2,
                    'the cutout follows the dot with the left pill clearance');
                const ink = () => icon.children.find(child => child instanceof Glyph).inkColor;
                check(same(disc.color, ink()) && Math.abs(disc.color.a - ink().a) < 0.002,
                    'dots are drawn in their icon\'s ink');
                first.order = ['spacer', 'count']; wait(40);
                check(same(disc.color, ink()) && Math.abs(disc.color.a - ink().a) < 0.002,
                    'dots keep their icon\'s ink after reordering');
                module.parent = second.moduleHost; wait(40);
                picture.offsetX = -50; picture.offsetY = 15; wait(40);
                check(same(disc.color, ink()) && Math.abs(disc.color.a - ink().a) < 0.002,
                    'and after moving pills and under parallax');
                check(badge().width === Theme.badgeDotSize && badge().height === Theme.badgeDotSize, 'the dot is the corner dot size');
                const discLeft = Math.round(Math.floor((icon.implicitWidth + icon.inkWidth) / 2) - Theme.badgeSize / 2);
                check(badge().x === discLeft + Theme.badgeDotInset, 'the dot sits in the middle of where the count would be, on whole pixels');
                check(badge().y === Math.round(Theme.pillTop(glyph.height) + Theme.badgeLine - Theme.badgeRise - Theme.badgeSize / 2) + Theme.badgeSize - badge().height - Theme.badgeDotLift,
                    'the dot sits at the foot of the count, as the workspace group dot does');
                check(glyph.implicitWidth === iconWidth, 'changing indicator style preserves icon spacing');
                const label = glyph.badge;
                glyph.badge = ''; wait(20);
                check(!badge().visible && !icon.layer.enabled, 'empty count removes the dot and its cutout');
                glyph.badge = label; glyph.dot = false;
                tryVerify(() => badge().morph === 1, 1000);
                check(badge().visible && !badge().dot && badge().height === Theme.badgeSize, 'switching back restores the count badge');
                check(icon.layer.enabled && cutIsDisc() && disc.color.a === 0, 'clear again, over its own gap');
            }
        }
        Timer {
            interval: 100; running: true
            onTriggered: {
                try { test.run(); } catch (e) { root.failures++; console.log('FAIL: ' + e); }
                console.log('RESULT: ' + root.failures + ' failures');
                Qt.quit();
            }
        }
    }
}
"""


def main():
    with tempfile.TemporaryDirectory(prefix='quickshell-badge-colors-') as folder:
        target = fixture_root(folder)
        copy_shell(target)
        def run(scenario):
            (target / 'shell.qml').write_text(scenario)
            result = subprocess.run(['qs', '-p', str(target), '--no-color'],
                                    env=shell_env(target), capture_output=True, text=True, timeout=15)
            output = result.stdout + result.stderr
            print(output, end='')
            return result.returncode == 0 and 'RESULT: 0 failures' in output and 'FAIL:' not in output

        generic_ok = run(SCENARIO)
        # Use the real bell with a retained count, without taking over desktop notifications.
        (target / 'src/services/Notifications.qml').write_text('''pragma Singleton
import QtQuick
QtObject {
    property int waiting: 2
    property int count: 2
    property string label: '2'
    property string tooltip: '2 notifications'
    property string icon: 'M'
    signal centreRequested(bool toggle)
    function clearAll() {}
}
''')
        bell = SCENARIO.replace('import qs.src.components', 'import qs.src.components\nimport qs.src.modules')
        bell = bell.replace('    property int failures: 0', '''    property int failures: 0
    readonly property var glyph: module.keyBox.children.find(child => child instanceof BadgedGlyph)''')
        bell = bell.replace('''            BarItem {
                id: module
                settingsKey: 'count'
                BadgedGlyph { id: glyph; glyph: 'M'; badge: '2' }
            }''', '''            NotificationBell { id: module; settingsKey: 'count' }''')
        # Carry over the centre pill's actual wallpaper wiring from the bar.
        central_header = (ROOT / 'src/bar/Bar.qml').read_text().split('        id: clockPill', 1)[1].split('        // Paused', 1)[0]
        backdrop = re.search(r'^        backdrop: (.+)$', central_header, re.M)
        central_backdrop = 'backdrop: strip' if backdrop and backdrop[1] == 'wallpaperImage' else ''
        bell = bell.replace('side: Pill.Side.Left; edges: false; backdrop: strip',
                            'side: Pill.Side.Centre; drawsSlab: false; edges: false; ' + central_backdrop)
        print('Checking the real notification bell in the centre pill:')
        bell_ok = run(bell)
        return 0 if generic_ok and bell_ok else 1


if __name__ == '__main__':
    raise SystemExit(main())
