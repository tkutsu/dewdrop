#!/usr/bin/env python3
"""The open module's focus dot rises in under its ink's foot and cuts its gap in the icon, opened after load."""

import subprocess
import tempfile

from test_support import copy_shell, fixture_root, shell_env

SHELL = r'''import QtQuick
import QtQuick.Layouts
import QtTest
import Quickshell
import qs.src.core
import qs.src.components

ShellRoot {
    FloatingWindow {
        id: window
        visible: true
        implicitWidth: 200
        implicitHeight: 60
        color: "black"

        BarItem {
            id: item
            x: 40
            height: 60
            // White ink through the dot's line, so a gap shows as dark in it.
            Rectangle { id: ink; implicitWidth: 24; implicitHeight: 40; color: "white" }
        }

        // A cup, whose handle puts the middle of its box right of its base.
        BarItem {
            id: cup
            x: 120
            height: 60
            RollingGlyph {
                Layout.fillHeight: true
                text: Theme.glyph.idleOn
                alternates: [Theme.glyph.idleOn, Theme.glyph.idleOff]
                fontSize: Theme.glyphSizeLarge
            }
        }
    }

    TestCase {
        when: windowShown
        function check(ok, message) { console.log((ok ? "PASS: " : "FAIL: ") + message); }
        // Dark pixels inside the ink, a pixel in from its edges.
        function holes() {
            const image = grabImage(window.contentItem);
            const box = ink.mapToItem(window.contentItem, 0, 0, ink.width, ink.height);
            let dark = 0;
            for (let y = Math.ceil(box.y) + 1; y < Math.floor(box.y + box.height) - 1; y++)
                for (let x = Math.ceil(box.x) + 1; x < Math.floor(box.x + box.width) - 1; x++)
                    if (image.pixel(x, y).r < 0.5)
                        dark++;
            return dark;
        }

        // The middle of the lower half of the ink in the cup's box, first
        // column to last, as Ink measures it; and the columns an open popup
        // brightens, which are the dot's.
        function cupFoot(image) {
            const box = cup.mapToItem(window.contentItem, 0, 0, cup.width, cup.height);
            let top = -1, bottom = -1;
            for (let y = box.y; y < box.y + box.height; y++)
                for (let x = box.x; x < box.x + box.width; x++)
                    if (image.pixel(x, y).r > 0.1) {
                        if (top < 0) top = y;
                        bottom = y;
                    }
            let left = Infinity, right = -1;
            for (let y = top + Math.floor((bottom - top + 1) / 2); y <= bottom; y++)
                for (let x = box.x; x < box.x + box.width; x++)
                    if (image.pixel(x, y).r > 0.1) {
                        left = Math.min(left, x);
                        right = Math.max(right, x);
                    }
            return (left + right + 1) / 2;
        }
        function dotColumns(before, after) {
            const box = cup.mapToItem(window.contentItem, 0, 0, cup.width, cup.height);
            let left = Infinity, right = -1;
            for (let y = box.y; y < box.y + box.height; y++)
                for (let x = box.x; x < box.x + box.width; x++)
                    if (after.pixel(x, y).r - before.pixel(x, y).r > 0.3) {
                        left = Math.min(left, x);
                        right = Math.max(right, x);
                    }
            return {middle: (left + right + 1) / 2, width: right - left + 1};
        }

        function run() {
            OpenPopup.owner = item;
            wait(600);
            check(holes() === 0, "with the module dot off, as by default, an open popup cuts nothing");
            OpenPopup.owner = null;
            Settings.user = {moduleFocusDot: true};
            wait(1000);
            const closed = grabImage(window.contentItem);
            const foot = cupFoot(closed);
            const mark = cup.children.find(c => c.centreX !== undefined && c.grow !== undefined);
            OpenPopup.owner = cup;
            check(mark.grow === 0, "the dot is not all the way in for a frame before it rises");
            let low = false, peak = 0, lastY = Infinity, climbs = true;
            for (let i = 0; i < 32; i++) {
                if (mark.grow > 0 && mark.grow < 0.5 && mark.drop > 1)
                    low = true;
                if (mark.y > lastY + 0.01)
                    climbs = false;
                lastY = mark.y;
                peak = Math.max(peak, mark.grow);
                wait(15);
            }
            tryVerify(() => mark.grow === 1, 600);
            check(low && climbs && peak <= 1 && mark.scale === 1, "it fades in rising to its line, no swell: peak " + peak.toFixed(3));
            const rest = mark.y;
            check(rest === Math.round(rest), "and rests on a whole pixel: " + rest);
            const dot = dotColumns(closed, grabImage(window.contentItem));
            // Within half a pixel: the saucer's antialiased ends can add a
            // faint column here that Ink's own drawing of it leaves out.
            check(Math.abs(dot.middle - foot) <= 0.5, "the dot stands under the cup's base, not the middle of its box: dot " + dot.middle + ", foot " + foot);
            check(dot.width === Theme.focusDotSize, "one size across, as everywhere: " + dot.width);
            OpenPopup.owner = null;
            wait(80);
            check(mark.visible && mark.grow > 0 && mark.grow < 1 && mark.y > rest, "it sinks and fades out rather than blinking off: " + mark.grow.toFixed(2) + " at " + (mark.y - rest).toFixed(2) + " px down");
            wait(600);

            check(holes() === 0, "the icon is whole with no popup open");
            OpenPopup.owner = item;
            wait(600);
            const cut = holes();
            check(cut > 0, "the dot cuts its gap once the popup opens: " + cut + " px");
            OpenPopup.owner = null;
            wait(600);
            check(holes() === 0, "and the icon is whole again once it closes");
            console.log("DONE");
            Qt.quit();
        }

        Component.onCompleted: Qt.callLater(run)
    }
}
'''


def main():
    with tempfile.TemporaryDirectory(prefix="qs-focus-dot-cut-") as folder:
        target = fixture_root(folder)
        copy_shell(target)
        (target / "shell.qml").write_text(SHELL)
        # The software renderer draws no shader effects, the cut-out among them.
        env = shell_env(target, QT_QUICK_BACKEND="rhi", QSG_RHI_BACKEND="opengl")
        result = subprocess.run(["qs", "-p", str(target), "--no-color"], env=env,
                                capture_output=True, text=True, timeout=40)
        output = result.stdout + result.stderr
        errors = ("FAIL:", "ReferenceError:", "TypeError:", "Failed to load configuration", "Unable to assign")
        print("\n".join(line for line in output.splitlines() if "PASS:" in line or "DONE" in line or any(e in line for e in errors)))
        return 0 if "DONE" in output and not any(e in output for e in errors) else 1


if __name__ == "__main__":
    raise SystemExit(main())
