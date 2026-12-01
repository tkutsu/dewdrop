#!/usr/bin/env python3
"""A pill's mark grows out of the middle of the open or pressed module and draws back into it."""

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
        }

        Pill {
            id: quiet
            x: 200
            side: Pill.Side.Left
            marksPresses: false
            Item { id: three; Layout.preferredWidth: 30; Layout.fillHeight: true; property bool keyOpens: true; property Item pill: quiet }
        }
    }

    TestCase {
        id: test
        when: windowShown
        function check(ok, message) { console.log((ok ? "PASS: " : "FAIL: ") + message); }
        function middleOf(item) { return item.mapToItem(pill, item.width / 2, 0).x; }

        function run() {
            const mark = pill.markItem;
            wait(300);
            check(!mark.visible && mark.gone, "no mark while nothing is open or pressed");

            OpenPopup.set(one);
            wait(50);
            const centre = (mark.frontLeft + mark.frontRight) / 2;
            check(mark.visible && mark.surfacing && mark.slabTop > mark.baseTop + 2
                  && mark.frontRight - mark.frontLeft <= mark.thickness + 0.5
                  && Math.abs(centre - middleOf(one)) < 2, "the mark rises as a drop from below the open module");
            let wide = 0;
            for (let i = 0; i < 60 && mark.surfacing; i++) {
                wait(10);
                wide = Math.max(wide, mark.frontRight - mark.frontLeft);
            }
            check(wide > mark.baseRight - mark.baseLeft + 0.5, "it springs out a little past its width");
            tryVerify(() => !mark.surfacing, 1500);
            check(Math.abs(mark.frontLeft - mark.baseLeft) < 0.5 && Math.abs(mark.frontRight - mark.baseRight) < 0.5
                  && mark.slabTop === mark.baseTop && mark.baseLeft < middleOf(one) - 10 && mark.baseRight > middleOf(one) + 10,
                  "it settles round the module");

            OpenPopup.set(two);
            tryVerify(() => !mark.animating, 1500);
            check(mark.baseLeft < middleOf(two) && mark.baseRight > middleOf(two) && mark.surface === 0,
                  "it flows to the next open module without shrinking");

            OpenPopup.set(null);
            wait(40);
            check(mark.visible && mark.surfacing, "closing sinks it rather than cutting it");
            tryVerify(() => !mark.visible, 1500);
            check(mark.gone && mark.slabTop >= mark.baseTop + mark.thickness, "it is gone once sunk below the pill");

            GlassPress.press(two, two.mapToItem(null, 15, 10));
            wait(40);
            check(mark.visible, "a held press marks the pressed item too");
            GlassPress.release(two);
            tryVerify(() => !mark.visible, 2000);
            check(true, "and lets it go after the press");

            OpenPopup.set(three);
            wait(200);
            check(!quiet.markItem.visible, "a pill that does not mark presses ignores its open module");
            OpenPopup.set(null);

            OpenPopup.set(one);
            mouseWheel(pill, 20, 20, 0, -120);
            check(OpenPopup.owner === two && OpenPopup.browseHeld, "scrolling down steps to the next module's popover");
            mouseWheel(pill, 20, 20, 0, -120);
            check(OpenPopup.owner === two, "it stops at the last one, past which only the unmarked pill is");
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

            check(Theme.barInk(one, Qt.rgba(0.5, 0.5, 0.5, 1)) === Qt.rgba(0.5, 0.5, 0.5, 1), "barInk leaves unlit items alone");
            const dark = Qt.rgba(0.1, 0.1, 0.12, 1);
            const luma = c => 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
            const overLight = Theme.markGlass(dark, Qt.rgba(0.95, 0.9, 0.85, 1));
            check(luma(overLight) <= luma(dark) + Theme.markLift + 0.05, "the mark's glass stays a step over the pill on a light wallpaper");
            const overDark = Theme.markGlass(dark, Qt.rgba(0.15, 0.12, 0.14, 1));
            check(luma(overDark) > luma(dark), "and is still lighter than the pill on a dark one");
            console.log("DONE");
            Qt.quit();
        }

        Component.onCompleted: Qt.callLater(run)
    }
}
'''


def main():
    with tempfile.TemporaryDirectory(prefix="qs-pill-mark-") as folder:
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
