#!/usr/bin/env python3
"""The last update going in opens the box, then the module leaves.

At nought the box rolls open and the count shrinks out, and the module
waits for both (BadgedGlyph.changing).
"""

import os
import subprocess
import tempfile
from test_support import fixture_root

from test_support import copy_shell, shell_env

QML = r'''import QtQuick
import QtTest
import Quickshell
import qs.src.core
import qs.src.components
import qs.src.services
import qs.src.modules
ShellRoot {
    FloatingWindow {
        implicitWidth: 300; implicitHeight: 60
        Pill {
            drawsSlab: false
            Updater { id: updates; pinKey: "updater"; present: true; _started: true; stowed: !showsClosed }
        }
    }
    TestCase { id: test; when: false }
    function check(ok, message) { if (!ok) throw Error(message); }
    Timer {
        interval: 300; running: true
        onTriggered: {
            try {
                for (let i = 0; i < 300 && (!Updates.loaded || Updates.loading); i++) test.wait(10);
                check(Updates.loaded && !Updates.loading, "the stubbed checks answered");
                Updates.official = 4;
                // Badges come and go without motion in the first seconds.
                test.wait(3200);
                for (let i = 0; i < 200 && (updates.animating || !updates.visible); i++) test.wait(10);
                check(updates.visible && updates._ink === 1, "pending updates are out on the bar");
                const badge = updates._icon.children.find(c => c.grow !== undefined && c.dotSize !== undefined);
                const box = updates._icon.children.find(c => c.rolling !== undefined);
                check(badge && badge.grow === 1, "the count is up on the icon");
                check(box.shown === Theme.glyph.update, "the box is closed while updates wait");
                Updates.official = 0;
                let leaving = false, rolled = false;
                for (let i = 0; i < 400 && updates.visible; i++) {
                    test.wait(5);
                    leaving = leaving || badge.grow < 1;
                    rolled = rolled || box.rolling;
                    if (updates._ink < 1 && badge.grow > 0)
                        throw Error("updates began leaving while the count was still shrinking");
                    if (updates._ink < 1 && box.rolling)
                        throw Error("updates began leaving while the box was still opening");
                }
                check(leaving, "the count shrank out as updates reached nought");
                check(rolled && box.shown === Theme.glyph.upToDate, "the box rolled open");
                check(!updates.visible, "updates left once the count had gone");
                console.log("PASS: updates exit waits for the box and the count");
            } catch (e) { console.log("FAIL: " + e); }
            Qt.quit();
        }
    }
}
'''


def main():
    with tempfile.TemporaryDirectory(prefix="qs-updates-exit-") as folder:
        target = fixture_root(folder)
        copy_shell(target)
        bin_dir = target / "bin"
        bin_dir.mkdir()
        # Nothing pending from either check: checkupdates exits 2 for that.
        (bin_dir / "checkupdates").write_text("#!/bin/sh\nexit 2\n")
        (bin_dir / "yay").write_text("#!/bin/sh\nexit 0\n")
        for name in ("checkupdates", "yay"):
            (bin_dir / name).chmod(0o700)
        (target / "shell.qml").write_text(QML)
        result = subprocess.run(["qs", "-p", str(target), "--no-color"],
                                env=shell_env(target, PATH=str(bin_dir) + os.pathsep + os.environ["PATH"]),
                                capture_output=True, text=True, timeout=20)
        output = result.stdout + result.stderr
        errors = ("FAIL:", "ReferenceError:", "TypeError:", "Binding loop", "Unable to assign", "Cannot assign",
                  "Failed to load configuration")
        print("\n".join(line for line in output.splitlines() if "qml:" in line) if result.returncode == 0 else output)
        return 0 if result.returncode == 0 and "PASS: updates exit waits" in output \
            and not any(e in output for e in errors) else 1


if __name__ == "__main__":
    raise SystemExit(main())
