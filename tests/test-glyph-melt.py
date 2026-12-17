#!/usr/bin/env python3
"""Play and pause, the cross and the tick, the arrows and the tick melt into each other as one solid shape; other icons keep their own change."""

import subprocess
import tempfile

from test_support import copy_shell, fixture_root, shell_env

SHELL = r'''import QtQuick
import QtTest
import Quickshell
import qs.src.core
import qs.src.components

ShellRoot {
    FloatingWindow {
        id: window
        visible: true
        implicitWidth: 240
        implicitHeight: 40
        color: "black"

        RollingGlyph { id: play; x: 20; height: 40; text: Theme.glyph.playing; kind: text; alternates: [Theme.glyph.playing, Theme.glyph.paused] }
        RollingGlyph { id: mic; x: 70; height: 40; text: Theme.glyph.mic; kind: text; alternates: [Theme.glyph.mic, Theme.glyph.screenShare] }
        PopupButton { id: button; x: 120; y: 10; framed: true; glyph: Theme.glyph.refresh; alternates: [Theme.glyph.check] }
        Glyph { id: loose; x: 170; height: 40; text: Theme.glyph.close }
        // What play looks like once it is pause, never having been play.
        RollingGlyph { id: plain; x: 200; height: 40; text: Theme.glyph.paused; kind: text; alternates: [Theme.glyph.playing, Theme.glyph.paused] }
    }

    TestCase {
        when: windowShown
        function check(ok, message) { console.log((ok ? "PASS: " : "FAIL: ") + message); }
        function find(item, wanted) {
            if (wanted(item))
                return item;
            for (const child of item.children) {
                const found = find(child, wanted);
                if (found)
                    return found;
            }
            return null;
        }
        readonly property var face: item => item.melt !== undefined && item.meltFrom !== undefined
        function brightest(item) {
            const image = grabImage(item);
            let most = 0;
            for (let y = 0; y < image.height; y++)
                for (let x = 0; x < image.width; x++)
                    most = Math.max(most, image.pixel(x, y).r);
            return most;
        }
        // Pixel for pixel but for how the edges are smoothed: offscreen, text
        // is smoothed by the subpixel until it has once been in a layer, and
        // in grey from then on. The bar's windows are see-through, so theirs
        // is grey from the start.
        function same(a, b) {
            const one = grabImage(a), two = grabImage(b);
            const light = p => (p.r + p.g + p.b) / 3;
            for (let y = 0; y < one.height; y++)
                for (let x = 0; x < one.width; x++)
                    if (Math.abs(light(one.pixel(x, y)) - light(two.pixel(x, y))) > 0.15)
                        return false;
            return one.width === two.width;
        }

        function run() {
            wait(600);
            const glyph = find(play, face);
            const rest = brightest(play);
            check(!glyph.melting && rest > 0.8, "an icon comes in as itself");

            play.text = Theme.glyph.paused;
            tryVerify(() => glyph.melting, 500);
            check(!play.rolling, "play melts into pause rather than rolling");
            const seen = [];
            for (let i = 0; i < 60 && glyph.melting; i++) {
                seen.push({melt: glyph.melt, light: brightest(play)});
                wait(8);
            }
            check(seen.length >= 4 && seen.every((s, i) => i === 0 || s.melt >= seen[i - 1].melt), "over several frames: " + seen.length);
            check(seen.every(s => s.light > rest * 0.95), "solid all the way: " + seen.map(s => s.light.toFixed(2)));
            tryVerify(() => !glyph.melting, 1000);
            wait(50);
            check(same(play, plain), "and ends as pause is drawn");

            play.text = Theme.glyph.playing;
            tryVerify(() => glyph.melt > 0.3 && glyph.melt < 0.9, 1000);
            const before = glyph.melt;
            play.text = Theme.glyph.paused;
            tryVerify(() => glyph.shown === Theme.glyph.paused, 500);
            check(Math.abs(glyph.melt - (1 - before)) < 0.35 && glyph.melting && glyph.melt > 0.05,
                "turned back on its way, it carries on from its shape: " + before.toFixed(2) + " to " + glyph.melt.toFixed(2));
            tryVerify(() => !glyph.melting, 1000);
            check(glyph.shown === Theme.glyph.paused, "to the face asked for last");

            mic.text = Theme.glyph.screenShare;
            tryVerify(() => mic.rolling, 500);
            check(!find(mic, face).melting, "a finer drawing rolls as before");

            const mark = find(button, face);
            const width = button.width;
            button.confirm();
            check(mark.melting, "a button's arrows melt into the tick");
            tryVerify(() => !mark.melting, 1000);
            check(button.width === width, "and the button keeps its width");
            tryVerify(() => mark.melting, 2000);
            tryVerify(() => !mark.melting, 1000);
            check(mark.shown === Theme.glyph.refresh, "and back again after");

            loose.text = Theme.glyph.check;
            check(!loose.melting, "one with no room kept for both swaps");
            play.visible = false;
            play.text = Theme.glyph.playing;
            wait(30);
            check(!glyph.melting && glyph.shown === Theme.glyph.playing, "and so does one out of sight");
            console.log("DONE");
            Qt.quit();
        }

        Component.onCompleted: Qt.callLater(run)
    }
}
'''


def main():
    with tempfile.TemporaryDirectory(prefix="qs-glyph-melt-") as folder:
        target = fixture_root(folder)
        copy_shell(target)
        (target / "shell.qml").write_text(SHELL)
        # The software renderer draws no shader effects, the melt among them.
        env = shell_env(target, QT_QUICK_BACKEND="rhi", QSG_RHI_BACKEND="opengl")
        result = subprocess.run(["qs", "-p", str(target), "--no-color"], env=env,
                                capture_output=True, text=True, timeout=60)
        output = result.stdout + result.stderr
        errors = ("FAIL:", "ReferenceError:", "TypeError:", "Failed to load configuration", "Unable to assign")
        print("\n".join(line for line in output.splitlines() if "PASS:" in line or "DONE" in line or any(e in line for e in errors)))
        return 0 if "DONE" in output and not any(e in output for e in errors) else 1


if __name__ == "__main__":
    raise SystemExit(main())
