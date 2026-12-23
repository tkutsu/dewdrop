#!/usr/bin/env python3
"""The bar quits cleanly after a hot reload that failed.

Quickshell then closes its Wayland connection before it destroys the idle
monitors, which crashed it, and its crash handler started the bar again. Needs
a compositor with ext-idle-notify; maps no window.
"""

import os
import re
import subprocess
import tempfile
import time
from pathlib import Path

from test_support import copy_shell, require_live, shell_env

SHELL = '''import QtQuick
import Quickshell
import qs.src.services
ShellRoot {
    Component.onCompleted: console.log("UP " + Energy.quitting)
}
'''


def wait_for(log, text):
    for _ in range(100):
        if text in log.read_text():
            return
        time.sleep(0.1)
    raise SystemExit(f"FAIL: no {text!r} in:\n{log.read_text()}")


def main():
    require_live()
    display = str(Path(os.environ["XDG_RUNTIME_DIR"]) / os.environ["WAYLAND_DISPLAY"])
    with tempfile.TemporaryDirectory(prefix="qs-quit-") as folder:
        target = Path(folder)
        copy_shell(target)
        # Far enough off that neither ever fires here.
        (target / "settings.json").write_text('{"displayOffMinutes": 1000, "sleepMinutes": 1000}')
        shell = target / "shell.qml"
        shell.write_text(SHELL)
        log = target / "log"
        env = shell_env(target, QT_QPA_PLATFORM="wayland", WAYLAND_DISPLAY=display,
                        WAYLAND_DEBUG="1", QS_DISABLE_CRASH_HANDLER="1")
        with log.open("w") as out:
            bar = subprocess.Popen(["qs", "-p", str(target), "--no-color"], env=env, stdout=out, stderr=out)
        try:
            wait_for(log, "UP false")
            wait_for(log, "get_idle_notification")
            shell.write_text(SHELL + "} nonsense\n")
            wait_for(log, "Failed to load configuration")
            subprocess.run(["qs", "kill", "--pid", str(bar.pid)], env=env, check=True, capture_output=True)
            code = bar.wait(timeout=10)
        finally:
            bar.kill()
        made = len(re.findall(r"get_idle_notification", log.read_text()))
        gone = len(re.findall(r"ext_idle_notification_v1#\d+\.destroy", log.read_text()))
        assert made == 2 and gone == 2, f"{made} idle monitors made, {gone} destroyed"
        assert code == 0, f"quit with {code}"
        print("PASS: quits cleanly after a failed reload, both idle monitors gone first")


if __name__ == "__main__":
    main()
