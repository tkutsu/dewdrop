#!/usr/bin/env python3
"""Strike glyphs through in code: the slash draws across in place, a gap is cut clear of its upper side, and a keyed icon does not roll for it."""

from test_support import fixture_root
import json
import math
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

from test_support import copy_shell, shell_env


QML = '''import QtQuick
import QtTest
import Quickshell
import qs.src.core
import qs.src.components
ShellRoot {
    FloatingWindow {
        id: window
        visible: true; implicitWidth: 520; implicitHeight: 260
        color: "black"

        Rectangle {
            id: sheet
            width: 520; height: 150
            color: "black"

            // Each face plain, then struck, at the bar's size and a popup's.
            readonly property var faces: [Theme.glyph.mic, Theme.glyph.idleOn, Theme.glyph.bluetooth,
                Theme.glyph.repeatAll, Theme.glyph.vol[3]]
            Repeater {
                id: icons
                model: 20
                Glyph {
                    readonly property int faceIndex: Math.floor((index % 10) / 2)
                    x: 10 + (index % 10) * 50; y: index < 10 ? 10 : 80
                    height: 40
                    color: "white"
                    inkColor: "white"
                    fontSize: index < 10 ? Theme.glyphSize : Theme.popupTextSize
                    text: index % 2 ? Theme.slashed(sheet.faces[faceIndex]) : sheet.faces[faceIndex]
                }
            }
        }

        Glyph {
            id: drawn
            x: 10; y: 200
            color: "white"
            text: Theme.glyph.mic
        }

        RollingGlyph {
            id: rolled
            x: 100; y: 200
            text: Theme.glyph.bluetooth
            kind: text
            alternates: [Theme.glyph.bluetooth, Theme.glyph.bluetoothOff, Theme.glyph.bluetoothConnected]
        }

        // As the Network module keys it: the radio going off changes the
        // strength under the slash and the kind together.
        RollingGlyph {
            id: wifi
            x: 160; y: 200
            text: Theme.glyph.wifiStrength[4]
            kind: "wifi"
            alternates: [Theme.glyph.wifiStrength[4], Theme.glyph.wired]
        }

        TestCase {
            id: test
            when: false

            function check(ok, message) { if (!ok) throw Error(message); }

            // Where the slash runs in the sheet, for the pixels to be read.
            function geometry(icon) {
                const half = icon.slashStroke * Math.SQRT1_2 / 2;
                const start = icon.mapToItem(sheet, icon.slashCentre.x - icon.slashSide / 2 + half,
                    icon.slashCentre.y - icon.slashSide / 2 + half);
                return {start: [start.x, start.y], length: (icon.slashSide - 2 * half) * Math.SQRT2,
                    stroke: icon.slashStroke, gap: icon.slashGap, inset: icon._inset, text: icon.text};
            }

            function test_rest() {
                for (let index = 0; index < 20; index++) {
                    const icon = icons.itemAt(index);
                    const struck = index % 2 === 1;
                    check(icon.struck === struck && icon.strike === (struck ? 1 : 0),
                        'Made struck or not, at once: ' + icon.text + ' shown ' + icon.shown + ' strike ' + icon.strike);
                    check(icon.slashSide > 0, 'The face is measured: ' + icon.text);
                    if (struck)
                        check(icon.inkWidth >= Math.floor(icon.slashSide),
                            'The struck glyph is as wide as its slash: ' + icon.text);
                }
            }
        }

        property var steps: []
        function step(after, then) { steps.push({after, then}); }
        Timer {
            id: runner
            interval: 1
            onTriggered: {
                const next = window.steps.shift();
                if (!next) { Qt.quit(); return; }
                try { next.then(); } catch (error) { console.log('FAIL: ' + error); Qt.quit(); return; }
                if (window.steps.length) { interval = window.steps[0].after; start(); } else Qt.quit();
            }
        }

        Component.onCompleted: {
            step(400, () => {
                test.test_rest();
                const lines = [];
                for (let index = 1; index < 20; index += 2)
                    lines.push(test.geometry(icons.itemAt(index)));
                console.log('GEOMETRY ' + JSON.stringify(lines));
                sheet.grabToImage(result => result.saveToFile(Quickshell.env('SLASH_SHOTS') + '/rest.png'));
            });
            step(200, () => { drawn.text = Theme.glyph.micMuted; });
            step(200, () => {
                test.check(drawn.strike > 0.05 && drawn.strike < 0.98, 'The slash draws across, not at once: ' + drawn.strike);
            });
            step(500, () => {
                test.check(drawn.strike === 1, 'The slash settles drawn: ' + drawn.strike);
                drawn.text = Theme.glyph.mic;
            });
            step(200, () => {
                test.check(drawn.strike > 0.02 && drawn.strike < 0.95, 'The slash draws back off: ' + drawn.strike);
            });
            step(500, () => {
                test.check(drawn.strike === 0, 'The slash is gone: ' + drawn.strike);
                drawn.text = Theme.glyph.idleOff;
            });
            step(30, () => {
                test.check(drawn.strike === 1, 'A new face comes struck, not drawn: ' + drawn.strike);
                rolled.text = Theme.glyph.bluetoothOff;
            });
            step(200, () => {
                test.check(!rolled.rolling, 'Striking a keyed icon does not roll it');
                const now = rolled.children.find(child => child.text === Theme.glyph.bluetoothOff);
                test.check(now && now.strike > 0.05 && now.strike < 0.98, 'The keyed icon draws its slash: ' + (now && now.strike));
                rolled.text = Theme.glyph.bluetoothConnected;
            });
            step(40, () => {
                test.check(rolled.rolling, 'Another face still rolls');
                wifi.text = Theme.glyph.wifiOff;
                wifi.kind = "off";
            });
            step(200, () => {
                test.check(!wifi.rolling, 'Turning the Wi-Fi radio off does not roll');
                const now = wifi.children.find(child => child.text === Theme.glyph.wifiOff);
                test.check(now && now.strike > 0.05 && now.strike < 0.98, 'The fan draws its slash: ' + (now && now.strike));
                console.log('PASS: slash draws in place');
            });
            runner.interval = steps[0].after;
            runner.start();
        }
    }
}'''


# How far apart the plain face and the struck one stand in the sheet.
COLUMN = 50
# Drawn this many times over, so a pixel-wide gap is pixels wide in the shot.
SCALE = 4


def luminance(image, x, y):
    x, y = round(x * SCALE), round(y * SCALE)
    if not (0 <= x < image.width and 0 <= y < image.height):
        return 0
    r, g, b = image.getpixel((x, y))[:3]
    return (r + g + b) / 765


def check_pixels(shots, geometry):
    image = Image.open(shots / 'rest.png').convert('RGB')
    along, across = (math.sqrt(0.5), math.sqrt(0.5)), (math.sqrt(0.5), -math.sqrt(0.5))
    # Read at SCALE, where the gap is several pixels wide, so the one
    # nearest its middle is wholly inside it.
    lit, cut = [], []
    for struck in geometry:
        start, length = struck['start'], struck['length']
        # Down the slash's middle, short of its ends.
        for step in range(5, 16):
            t = length * step / 20
            lit.append(luminance(image, start[0] + t * along[0], start[1] + t * along[1]))
            assert lit[-1] > 0.8, (struck['text'], 'slash unlit at', t, lit[-1])
        # Down the gap's middle, wherever the plain face has ink: a column to
        # the left, short of the inset that centres the struck face under
        # its slash.
        offset = struck['stroke'] / 2 + struck['gap'] / 2
        for step in range(4, 17):
            t = length * step / 20
            x = start[0] + t * along[0] + offset * across[0]
            y = start[1] + t * along[1] + offset * across[1]
            if luminance(image, x - COLUMN - struck['inset'], y) > 0.6:
                cut.append(luminance(image, x, y))
                assert cut[-1] < 0.1, (struck['text'], 'gap lit at', t, cut[-1])
    assert len(cut) >= 5, 'The gap hardly crossed a face: ' + str(cut)
    print(f'slash {sum(lit) / len(lit):.2f} lit, gap {sum(cut) / len(cut):.2f} lit over {len(cut)} cut pixels')


def main():
    with tempfile.TemporaryDirectory(prefix='quickshell-slash-') as folder:
        target = fixture_root(folder)
        copy_shell(target)
        (target / 'shell.qml').write_text(QML)
        shots = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(folder) / 'shots'
        shots.mkdir(parents=True, exist_ok=True)
        result = subprocess.run(
            ['qs', '-p', folder, '--no-color'], env=shell_env(target, SLASH_SHOTS=str(shots), QT_QUICK_BACKEND='rhi', QSG_RHI_BACKEND='opengl',
                             QT_SCALE_FACTOR=str(SCALE)),
            capture_output=True, text=True, timeout=20,
        )
        output = result.stdout + result.stderr
        print(output, end='')
        assert result.returncode == 0 and 'PASS: slash draws in place' in output and 'FAIL:' not in output, output
        for error in ('ReferenceError:', 'TypeError:', 'Binding loop', 'Failed to load configuration',
                      'Cannot assign', 'Unable to assign'):
            assert error not in output, output
        geometry = json.loads(output.split('GEOMETRY ', 1)[1].split('\n', 1)[0])
        check_pixels(shots, geometry)
        print('PASS: slash pixels: lit along the slash, cut clear above it')


if __name__ == '__main__':
    main()
