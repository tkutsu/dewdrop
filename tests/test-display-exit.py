#!/usr/bin/env python3
"""Turning night mode off leaves the Display module only after its bulb turns.

display.sh writes full brightness first and clears the night flag after it,
and the bar reads the two files apart. The module must not start leaving
while the dim bulb is still showing. The service's two readings are set
here directly, in that order; its files and helper are stubbed out.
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
import qs.src.services
import qs.src.modules
ShellRoot {
    FloatingWindow {
        implicitWidth: 300; implicitHeight: 60
        Pill {
            drawsSlab: false
            NightMode { id: display; pinKey: "night"; present: true; _started: true; stowed: !showsClosed }
        }
    }
    TestCase { id: test; when: false }
    function check(ok, message) { if (!ok) throw Error(message); }
    Timer {
        interval: 300; running: true
        onTriggered: {
            try {
                NightMode.brightness = 0;
                NightMode.on = true;
                for (let i = 0; i < 200 && display.animating; i++) test.wait(10);
                check(display.visible && display._ink === 1, "dimmed display is out on the bar");
                const icon = display._icon;
                // The order display.sh writes them in, with a gap the bar can see.
                NightMode.brightness = 100;
                for (let i = 0; i < 30; i++) {
                    test.wait(5);
                    if (display._ink < 1)
                        throw Error("display began leaving while night mode was still on");
                }
                NightMode.on = false;
                let rolled = false;
                for (let i = 0; i < 300 && (display.visible || !rolled); i++) {
                    test.wait(5);
                    rolled = rolled || icon.rolling;
                    if (display._ink < 1 && icon.shown !== Theme.glyph.nightOff)
                        throw Error("display began leaving before its bulb turned");
                }
                check(rolled, "bulb rolled as night mode ended");
                check(!display.visible, "display left once its bulb had turned");
                console.log("PASS: display exit waits for night mode to end");
            } catch (e) { console.log("FAIL: " + e); }
            Qt.quit();
        }
    }
}
'''


def main():
    with tempfile.TemporaryDirectory(prefix="qs-display-exit-") as folder:
        target = fixture_root(folder)
        copy_shell(target)
        service = target / "src/services/NightMode.qml"
        service.write_text(service.read_text().replace('Paths.runtime("brightness")', f'"{target}/brightness"')
                           .replace('Paths.runtime("night-mode")', f'"{target}/night-mode"')
                           .replace('Quickshell.shellPath("scripts/display.sh")', '"/bin/false"'))
        (target / "shell.qml").write_text(QML)
        result = subprocess.run(["qs", "-p", str(target), "--no-color"], env=shell_env(target),
                                capture_output=True, text=True, timeout=15)
        output = result.stdout + result.stderr
        errors = ("FAIL:", "ReferenceError:", "TypeError:", "Binding loop", "Unable to assign", "Cannot assign",
                  "Failed to load configuration")
        print("\n".join(line for line in output.splitlines() if "qml:" in line) if result.returncode == 0 else output)
        return 0 if result.returncode == 0 and "PASS: display exit" in output \
            and not any(e in output for e in errors) else 1


if __name__ == "__main__":
    raise SystemExit(main())
