#!/usr/bin/env python3
"""Reading the last mail rolls the envelope open before the Mail module leaves."""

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
            Email { id: mail; pinKey: "email"; _started: true; stowed: !showsClosed }
        }
    }
    TestCase { id: test; when: false }
    function check(ok, message) { if (!ok) throw Error(message); }
    Timer {
        interval: 300; running: true
        onTriggered: {
            try {
                Email.loaded = true;
                Email.total = 3;
                for (let i = 0; i < 200 && (mail.animating || !mail.visible); i++) test.wait(10);
                check(mail.visible && mail._ink === 1, "mail with unread is out on the bar");
                const icon = mail._icon;
                check(icon.changing === false, "envelope is still before the last mail is read");
                Email.total = 0;
                let rolled = false;
                for (let i = 0; i < 400 && (mail.visible || !rolled); i++) {
                    test.wait(5);
                    rolled = rolled || icon.changing;
                    if (mail._ink < 1 && icon.changing)
                        throw Error("mail began leaving while its envelope was still rolling");
                }
                check(rolled, "envelope rolled as the last mail was read");
                check(!mail.visible, "mail left once its envelope had rolled");
                console.log("PASS: mail exit waits for the envelope");
            } catch (e) { console.log("FAIL: " + e); }
            Qt.quit();
        }
    }
}
'''


def main():
    with tempfile.TemporaryDirectory(prefix="qs-email-exit-") as folder:
        target = fixture_root(folder)
        copy_shell(target)
        (target / "shell.qml").write_text(QML)
        result = subprocess.run(["qs", "-p", str(target), "--no-color"], env=shell_env(target),
                                capture_output=True, text=True, timeout=15)
        output = result.stdout + result.stderr
        errors = ("FAIL:", "ReferenceError:", "TypeError:", "Binding loop", "Unable to assign", "Cannot assign",
                  "Failed to load configuration")
        print("\n".join(line for line in output.splitlines() if "qml:" in line) if result.returncode == 0 else output)
        return 0 if result.returncode == 0 and "PASS: mail exit" in output \
            and not any(e in output for e in errors) else 1


if __name__ == "__main__":
    raise SystemExit(main())
