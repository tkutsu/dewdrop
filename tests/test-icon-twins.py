#!/usr/bin/env python3
"""A near twin dissolves in place; any other change of kind rolls.

Between two `twins` the faces neither move nor scale, one of them is always
at full strength (so the strokes they share never dim), and the change is
over in Theme.twinMs. A kind outside the twins still rolls over.
"""

import subprocess
import tempfile
from test_support import fixture_root

from test_support import copy_shell, shell_env

QML = r'''import QtQuick
import QtTest
import Quickshell
import qs.src.core
import qs.src.components
ShellRoot {
    FloatingWindow {
        implicitWidth: 200; implicitHeight: 60
        Row {
            RollingGlyph {
                id: icon
                property string state: "shut"
                text: state === "shut" ? "A" : state === "open" ? "B" : "C"
                kind: state
                alternates: ["A", "B", "C"]
                twins: ["shut", "open"]
            }
        }
    }
    TestCase { id: test; when: false }
    function check(ok, message) { if (!ok) throw Error(message); }
    Timer {
        interval: 300; running: true
        onTriggered: {
            try {
                const [now, old] = icon.children.filter(c => c.text !== undefined);
                icon.state = "open";
                test.wait(1);
                for (let i = 0; i < 5 && !icon.fading; i++) test.wait(5);
                check(icon.fading && icon.changing, "a change between twins dissolves");
                const start = Date.now();
                let sawOld = false;
                while (icon.rolling && Date.now() - start < 2000) {
                    check(now.y === 0 && old.y === 0 && now.scale === 1 && old.scale === 1,
                        "twins dissolve where they stand");
                    check(Math.max(now.opacity, old.opacity) >= 0.999,
                        "one face is always at full strength (" + now.opacity + ", " + old.opacity + ")");
                    sawOld = sawOld || (old.visible && old.opacity > 0 && old.text === "A");
                    test.wait(5);
                }
                const took = Date.now() - start;
                check(sawOld, "the old face stayed up through the first half");
                check(took < Theme.twinMs + 150, "the dissolve is over in twinMs (" + took + " ms)");
                check(icon.shown === "B" && !old.visible && now.opacity === 1, "settles on the new face");

                icon.state = "other";
                let moved = false;
                for (let i = 0; i < 40 && !moved; i++) {
                    test.wait(5);
                    moved = icon.rolling && !icon.fading && (now.y !== 0 || old.y !== 0);
                }
                check(moved, "a kind outside the twins still rolls");
                console.log("PASS: twins dissolve in place, other kinds roll");
            } catch (e) { console.log("FAIL: " + e); }
            Qt.quit();
        }
    }
}
'''


def main():
    with tempfile.TemporaryDirectory(prefix="qs-icon-twins-") as folder:
        target = fixture_root(folder)
        copy_shell(target)
        (target / "shell.qml").write_text(QML)
        result = subprocess.run(["qs", "-p", str(target), "--no-color"], env=shell_env(target),
                                capture_output=True, text=True, timeout=15)
        output = result.stdout + result.stderr
        errors = ("FAIL:", "ReferenceError:", "TypeError:", "Binding loop", "Unable to assign", "Cannot assign",
                  "Failed to load configuration")
        print("\n".join(line for line in output.splitlines() if "qml:" in line) if result.returncode == 0 else output)
        return 0 if result.returncode == 0 and "PASS: twins dissolve" in output \
            and not any(e in output for e in errors) else 1


if __name__ == "__main__":
    raise SystemExit(main())
