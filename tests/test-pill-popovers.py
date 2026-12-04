#!/usr/bin/env python3
"""The wheel walks a pill's popovers, the open module wears the dot, and a press brightens its ink."""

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
        implicitWidth: 400
        implicitHeight: 60
        // As Bar.stops: what the wheel walks, left to right.
        function stops() { return [one, two, three]; }

        Pill {
            id: pill
            side: Pill.Side.Right
            Item { id: one; Layout.preferredWidth: 30; Layout.fillHeight: true; property bool keyOpens: true; property Item pill: pill }
            Item { id: two; Layout.preferredWidth: 30; Layout.fillHeight: true; property bool keyOpens: true; property Item pill: pill }
            BarItem {
                id: module
                popup: Component { Item {} }
                Text { text: "M" }
            }
            BarItem {
                id: words
                textual: true
                popup: Component { Item {} }
                Text { text: "Tue 01 Dec" }
            }
        }

        Pill {
            id: quiet
            x: 250
            side: Pill.Side.Left
            walksPopovers: false
            Item { id: three; Layout.preferredWidth: 30; Layout.fillHeight: true; property bool keyOpens: true; property Item pill: quiet }
        }
    }

    TestCase {
        id: test
        when: windowShown
        function check(ok, message) { console.log((ok ? "PASS: " : "FAIL: ") + message); }

        function run() {
            wait(300);
            OpenPopup.set(one);
            mouseWheel(pill, 20, 20, 0, -120);
            check(OpenPopup.owner === two && OpenPopup.browseHeld, "scrolling down steps to the next module's popover");
            mouseWheel(pill, 20, 20, 0, -120);
            check(OpenPopup.owner === two, "it stops at the last one, past which only a pill that does not walk is");
            OpenPopup.browse(one, true);
            wait(OpenPopup.browseDelayMs + 100);
            check(OpenPopup.owner === two, "resting on another module does not take the popover back after a scroll");
            mouseWheel(pill, 20, 20, 0, 60);
            check(OpenPopup.owner === two, "half a notch does nothing");
            mouseWheel(pill, 20, 20, 0, 60);
            check(OpenPopup.owner === one, "a whole notch up steps back");
            OpenPopup.set(null);
            check(!OpenPopup.browseHeld, "closing the popover lets browsing go again");
            mouseWheel(pill, 20, 20, 0, -120);
            check(OpenPopup.owner === null, "with nothing open the wheel opens nothing");

            const dot = module.children.find(item => item.color !== undefined && item.width === Theme.focusDotSize && item.radius === Theme.focusDotSize / 2);
            check(dot && dot.opacity === 0, "a module with no popup open has no dot");
            OpenPopup.set(module);
            wait(600);
            check(dot.opacity === 0, "nor one with its popup open while the module dot is off, as by default");
            OpenPopup.set(null);
            Settings.user = {moduleFocusDot: true};
            OpenPopup.set(module);
            tryVerify(() => dot.opacity === 1, 1000);
            check(dot.y === Math.round(Theme.pillTop(module.height) + Theme.focusDotLine - dot.height / 2),
                  "the open module wears the dot on the left pill's line");
            OpenPopup.set(null);
            tryVerify(() => dot.opacity === 0, 1000);
            check(true, "and it fades when the popup closes");

            const label = words.children[0];
            const restInk = Theme.barInk(label, Qt.rgba(0.5, 0.5, 0.5, 1));
            OpenPopup.set(words);
            const wordDot = words.children.find(item => item.color !== undefined && item.width === Theme.focusDotSize && item.radius === Theme.focusDotSize / 2);
            tryVerify(() => words.openLift === 1, 1000);
            check(!wordDot.visible, "a text module wears no dot under its words");
            check(Theme.barInk(label, Qt.rgba(0.5, 0.5, 0.5, 1)).r === 1 && restInk.r < 1, "its text stays lit white while its popup is open");
            OpenPopup.set(null);
            tryVerify(() => words.openLift === 0, 1500);
            check(Theme.barInk(label, Qt.rgba(0.5, 0.5, 0.5, 1)).r === restInk.r, "and settles back once it closes");

            check(Theme.barInk(one, Qt.rgba(0.5, 0.5, 0.5, 1)) === Qt.rgba(0.5, 0.5, 0.5, 1), "barInk leaves unlit items alone");
            const rest = Theme.barInk(module.children[0], Qt.rgba(0.5, 0.5, 0.5, 1));
            Theme.pressedInk = module.children[0];
            Theme.pressedLift = 1;
            const lit = Theme.barInk(module.children[0], Qt.rgba(0.5, 0.5, 0.5, 1));
            Theme.pressedInk = null;
            Theme.pressedLift = 0;
            check(lit.r === 1 && rest.r < 1, "a held press takes the pressed item's ink to white");
            console.log("DONE");
            Qt.quit();
        }

        Component.onCompleted: Qt.callLater(run)
    }
}
'''


def main():
    with tempfile.TemporaryDirectory(prefix="qs-pill-popovers-") as folder:
        target = fixture_root(folder)
        copy_shell(target)
        (target / "shell.qml").write_text(SHELL)
        result = subprocess.run(["qs", "-p", str(target), "--no-color"], env=shell_env(target),
                                capture_output=True, text=True, timeout=30)
        output = result.stdout + result.stderr
        errors = ("FAIL:", "ReferenceError:", "TypeError:", "Failed to load configuration")
        print("\n".join(line for line in output.splitlines() if "PASS:" in line or "DONE" in line or any(e in line for e in errors)))
        return 0 if "DONE" in output and not any(e in output for e in errors) else 1


if __name__ == "__main__":
    raise SystemExit(main())
