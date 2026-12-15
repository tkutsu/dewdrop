#!/usr/bin/env python3
"""A hover badge's dot turns into its count as one solid shape, as rendered: never see-through, nothing left over."""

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
        implicitWidth: 80
        implicitHeight: 60
        color: "black"

        Badge { id: badge; x: 30; y: 20; text: "12"; dot: true; clear: true; dotColor: "white" }
    }

    TestCase {
        when: windowShown
        function check(ok, message) { console.log((ok ? "PASS: " : "FAIL: ") + message); }
        // The badge held part way: its brightest pixel, how many are lit,
        // and how many are lit outside its box.
        function at(morph) {
            if (morph !== undefined) {
                badge.morph = morph;
                tryVerify(() => badge.morph === morph, 2000);
            }
            wait(60);
            const image = grabImage(window.contentItem);
            const seen = {brightest: 0, lit: 0, stray: 0};
            for (let y = 0; y < 60; y++)
                for (let x = 0; x < 80; x++) {
                    const light = image.pixel(x, y).r;
                    seen.brightest = Math.max(seen.brightest, light);
                    seen.lit += light;
                    if (light > 0.1 && (x < badge.x - 2 || x > badge.x + badge.width + 2 || y < badge.y - 2 || y > badge.y + badge.height + 2))
                        seen.stray++;
                }
            return seen;
        }

        function run() {
            wait(300);
            const dot = at();
            const steps = [0.2, 0.4, 0.5, 0.6, 0.8, 0.95].map(at);
            const count = at(1);
            check(dot.brightest > 0.95 && dot.lit > 10, "the dot is there at rest");
            check(steps.every(s => s.brightest > 0.95), "solid all the way: " + steps.map(s => s.brightest.toFixed(2)));
            check(steps.every(s => s.lit > dot.lit * 0.9), "never thinner than the dot it came from: " + steps.map(s => s.lit.toFixed(0)) + " from " + dot.lit.toFixed(0));
            check(steps.every(s => s.stray === 0), "and never outside the badge: " + steps.map(s => s.stray));
            const last = steps[steps.length - 1];
            check(Math.abs(last.lit - count.lit) < count.lit * 0.2, "it lands at the weight of the plain figures: " + last.lit.toFixed(1) + ", " + count.lit.toFixed(1));
            console.log("DONE");
            Qt.quit();
        }

        Component.onCompleted: Qt.callLater(run)
    }
}
'''


def main():
    with tempfile.TemporaryDirectory(prefix="qs-badge-morph-") as folder:
        target = fixture_root(folder)
        copy_shell(target)
        (target / "shell.qml").write_text(SHELL)
        # The software renderer draws no shader effects, the morph among them.
        env = shell_env(target, QT_QUICK_BACKEND="rhi", QSG_RHI_BACKEND="opengl")
        result = subprocess.run(["qs", "-p", str(target), "--no-color"], env=env,
                                capture_output=True, text=True, timeout=60)
        output = result.stdout + result.stderr
        errors = ("FAIL:", "ReferenceError:", "TypeError:", "Failed to load configuration", "Unable to assign")
        print("\n".join(line for line in output.splitlines() if "PASS:" in line or "DONE" in line or any(e in line for e in errors)))
        return 0 if "DONE" in output and not any(e in output for e in errors) else 1


if __name__ == "__main__":
    raise SystemExit(main())
