#!/usr/bin/env python3
"""With the lock screen off in Settings nothing locks: not Lock, the IPC call
hypridle's lock_cmd makes, nor sleep, which goes at once with no cover. Power
offers no Lock row. The real Lock and Power, with PAM faked as in
test-sleep-covers-first."""

import json
import subprocess
import tempfile

from test_support import copy_shell, fixture_root, shell_env

FAKE_PAM = '''import QtQuick
QtObject {
    property string config
    property bool active: false
    property bool responseRequired: false
    property string message: ""
    property bool messageIsError: false
    signal completed(int result)
    signal error(int error)
    signal pamMessage
    function start() { return true; }
    function respond(text) {}
    function abort() {}
}
'''

SHELL = '''import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import qs.src.core
import qs.src.services
ShellRoot {
    FloatingWindow {
        implicitWidth: 100; implicitHeight: 100
        FileView { id: marker; path: Quickshell.shellPath("marker"); blockLoading: true; printErrors: false }
        TestCase { id: test; when: false
            function check(ok, message) { if (!ok) throw Error(message); console.log("PASS: " + message); }
            function sleeps() { marker.reload(); return marker.text().split("\\n").filter(l => l === "--suspend").length; }
            function run() {
                wait(300);
                check(!Settings.lockEnabled, "the setting reads off");
                check(!Power.actions.some(a => a.key === "lock") && Power.actions.some(a => a.key === "suspend"), "no Lock among the power rows");
                Lock.lock();
                Power.run("--lock");
                check(Lock.phase === "" && !Lock.held, "Lock does nothing");
                Power.run("--suspend");
                check(Lock.phase === "" && !Lock.sleeping, "sleep puts up no cover");
                tryVerify(() => sleeps() === 1, 500);
                check(true, "and sleeps at once");
            }
        }
        Timer { interval: 100; running: true; onTriggered: { try { test.run(); } catch (e) { console.log("FAIL: " + e + "\\n" + e.stack); } Qt.quit(); } }
    }
}'''

# Writes down what it was asked, and nothing else.
POWER = '#!/bin/sh\necho "$1" >> "$(dirname "$0")/../marker"\n'


def main():
    with tempfile.TemporaryDirectory(prefix="quickshell-lock-off-", ignore_cleanup_errors=True) as folder:
        target = fixture_root(folder)
        copy_shell(target)
        (target / "src/services/FakePam.qml").write_text(FAKE_PAM)
        lock = target / "src/services/Lock.qml"
        src = lock.read_text()
        assert src.count("    PamContext {") == 1
        lock.write_text(src.replace("    PamContext {", "    FakePam {", 1))
        (target / "scripts/power.sh").write_text(POWER)
        (target / "settings.json").write_text(json.dumps({"lockEnabled": False}))
        (target / "shell.qml").write_text(SHELL)
        result = subprocess.run(['qs', '-p', str(target), '--no-color'], env=shell_env(target), capture_output=True, text=True, timeout=30)
        output = result.stdout + result.stderr
        print(output, end='')
        assert output.count('PASS:') == 5 and not any(error in output for error in (
            'FAIL:', 'TypeError:', 'ReferenceError:', 'Unable to assign', 'Binding loop')), output


if __name__ == '__main__':
    main()
