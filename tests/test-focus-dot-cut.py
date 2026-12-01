#!/usr/bin/env python3
"""The open module's focus dot cuts its gap in the icon, opened after the bar has loaded."""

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
        implicitWidth: 120
        implicitHeight: 60
        color: "black"

        BarItem {
            id: item
            x: 40
            height: 60
            // White ink through the dot's line, so a gap shows as dark in it.
            Rectangle { id: ink; implicitWidth: 24; implicitHeight: 40; color: "white" }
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

        function run() {
            wait(200);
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
