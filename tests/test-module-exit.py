#!/usr/bin/env python3
"""Keep a module's exit visible long enough to read as motion.

A pill folding its drawer folds a module under its closing edge, into the
drawer; anywhere else a module sinks, shrinks and fades in place before
its gap closes, without running past, and comes back the other way: the gap
opens, then the icon rises into it. The
centre pill's edge on that side of the clock holds while the module slides
out into it or in from it.
"""

import subprocess
import tempfile
from pathlib import Path
from test_support import fixture_root

from test_support import copy_shell, shell_env

QML = '''import QtQuick
import QtQuick.Layouts
import QtTest
import Quickshell
import qs.src.core
import qs.src.components
ShellRoot {
    FloatingWindow {
        implicitWidth: 500; implicitHeight: 100
        Column {
            Pill {
                side: Pill.Side.Right
                drawsSlab: false
                foldsUnder: true
                BarItem {
                    id: folding; _started: true
                    Glyph { id: foldIcon; Layout.fillHeight: true; text: "X" }
                }
            }
            Pill {
                drawsSlab: false
                BarItem {
                    id: leaving; _started: true
                    Glyph { id: leaveIcon; Layout.fillHeight: true; text: "X" }
                }
            }
            Pill {
                drawsSlab: false
                BarItem {
                    id: turning; _started: true
                    property bool on: true
                    stowed: !on
                    RollingGlyph { id: turnIcon; Layout.fillHeight: true; text: turning.on ? "A" : "B"; kind: text; alternates: ["A", "B"] }
                }
            }
        }
        Item {
            id: bar; y: 60; width: 500; height: 40
            Pill {
                id: pinned
                drawsSlab: false
                animatePosition: true
                _positionReady: true
                centreOn: clock.keyBox
                BarItem { id: before; _started: true; Glyph { id: beforeIcon; Layout.fillHeight: true; text: "X" } }
                BarItem { id: clock; _started: true; Glyph { Layout.fillHeight: true; text: "12:00" } }
                BarItem { id: after; _started: true; Glyph { id: afterIcon; Layout.fillHeight: true; text: "X" } }
            }
        }
        TestCase {
            id: test; when: false
            function finish(module, name) {
                for (let i = 0; i < 160 && module.animating; i++) wait(10);
                if (module.visible || module.animating)
                    throw Error(name + " did not finish exiting");
            }
            function run() {
                folding.stowed = true;
                wait(120);
                const alpha = folding.keyBox.opacity;
                if (!folding.visible)
                    throw Error("folding module was hidden during its fade");
                const bounds = foldIcon.mapToItem(folding, 0, 0, foldIcon.width, foldIcon.height);
                if (bounds.width <= 0 || bounds.width > foldIcon.width)
                    throw Error("icon lost its geometry during exit");
                if (alpha < 0.35)
                    throw Error("folding icon is almost gone after 120 ms (opacity=" + alpha.toFixed(3) + ")");
                if (bounds.width / foldIcon.width > 0.96)
                    throw Error("folding icon has not visibly shrunk at 120 ms");
                if (!folding.clip || folding.reveal <= 0 || folding.reveal >= 1 || folding.keyBox.x >= 0)
                    throw Error("right pill contents did not slide behind a clipped edge");
                finish(folding, "folding module");

                const start = leaving.width;
                leaving.stowed = true;
                let overran = false, centred = true;
                for (let i = 0; i < 120 && leaving.animating; i++) {
                    wait(5);
                    if (leaving._sprung < -0.001)
                        overran = true;
                    const box = leaving.keyBox;
                    const middle = box.x + box.width / 2;
                    if (leaving.width > 4 && Math.abs(middle - leaving.width / 2) > 1.5)
                        centred = false;
                    if (i === 25) {
                        if (leaving.clip)
                            throw Error("centre module clipped its icon on the way out");
                        if (leaving.keyBox.opacity >= 1 || leaving.keyBox.opacity <= 0)
                            throw Error("centre icon is not fading at 125 ms");
                        if (leaving.appearanceScale >= 1)
                            throw Error("centre icon is not shrinking at 125 ms");
                        if (leaving._sink <= 0)
                            throw Error("centre icon is not sinking at 125 ms");
                        if (leaving.width !== start)
                            throw Error("centre gap closed before its icon had gone");
                    }
                }
                if (leaving._ink > 0)
                    throw Error("centre icon is still inked after the quick fade");
                if (!centred)
                    throw Error("centre icon left the middle of its slot");
                if (overran)
                    throw Error("centre gap ran past shut");
                finish(leaving, "centre module");

                leaving.stowed = false;
                let rose = false;
                for (let i = 0; i < 120 && leaving.animating; i++) {
                    wait(5);
                    if (i === 10 && leaving._ink > 0)
                        throw Error("arriving icon came in before its gap opened");
                    rose = rose || leaving._sink > 0 && leaving._ink > 0;
                    const box = leaving.keyBox;
                    if (leaving.width > 4 && Math.abs(box.x + box.width / 2 - leaving.width / 2) > 1.5)
                        throw Error("arriving icon left the middle of its slot");
                    if (leaving.clip)
                        throw Error("arriving icon was clipped");
                    if (leaving._sprung > 1.001)
                        throw Error("arriving gap ran past open");
                }
                for (let i = 0; i < 100 && leaving.animating; i++) wait(10);
                if (leaving.reveal !== 1 || leaving._ink !== 1 || leaving._sink !== 0)
                    throw Error("arriving module did not settle open");
                if (!rose)
                    throw Error("arriving icon did not rise into place");

                // Going quiet and turning its icon at once, a module shows
                // the new face before it leaves.
                const open = turning.implicitWidth;
                turning.on = false;
                let rolled = false;
                for (let i = 0; i < 600 && turning.animating; i++) {
                    wait(5);
                    if (turnIcon.rolling) {
                        rolled = true;
                        if (turning._ink < 1)
                            throw Error("module began leaving while its icon was still rolling");
                        if (turning.implicitWidth !== open)
                            throw Error("gap closed round an icon still rolling (" + open + " -> " + turning.implicitWidth + ")");
                    }
                }
                if (!rolled)
                    throw Error("icon did not roll as its module went quiet");
                if (turnIcon.shown !== "B")
                    throw Error("icon did not land on its new face");
                if (turning.visible || turning._ink > 0)
                    throw Error("module did not leave once its icon had rolled");

                for (const [module, icon, side] of [[before, beforeIcon, -1], [after, afterIcon, 1]]) {
                    const edge = () => side < 0 ? pinned.x : pinned.x + pinned.width;
                    const middle = () => icon.mapToItem(bar, icon.width / 2, 0).x;
                    const [held, from] = [edge(), middle()];
                    module.stowed = true;
                    wait(Theme.moduleExitMs + 75);
                    if (Math.abs(edge() - held) > 1)
                        throw Error("pill edge beside a leaving module moved (" + held + " -> " + edge() + ")");
                    if ((middle() - from) * side <= 0)
                        throw Error("leaving module did not slide out into its edge");
                    finish(module, "pinned module");
                    for (let i = 0; i < 80 && pinned.animating; i++) wait(10);

                    const [kept, at] = [edge(), middle()];
                    module.stowed = false;
                    wait(75);
                    if (Math.abs(edge() - kept) > 1)
                        throw Error("pill edge beside an arriving module moved (" + kept + " -> " + edge() + ")");
                    if ((middle() - at) * side >= 0)
                        throw Error("arriving module did not come in from its edge");
                    for (let i = 0; i < 80 && (module.animating || pinned.animating); i++) wait(10);
                }
                console.log("PASS: module exit folds into a drawer and comes and goes in place elsewhere, under its edge");
            }
        }
        Timer { interval: 300; running: true; onTriggered: {
            try { test.run(); } catch(e) { console.log("FAIL: " + e); }
            Qt.quit();
        } }
    }
}
'''


def main():
    with tempfile.TemporaryDirectory(prefix="qs-module-exit-") as folder:
        target = fixture_root(folder)
        copy_shell(target)
        (target / "shell.qml").write_text(QML)
        result = subprocess.run(["qs", "-p", str(target), "--no-color"], env=shell_env(target),
                                capture_output=True, text=True, timeout=10)
        output = result.stdout + result.stderr
        errors = ("FAIL:", "ReferenceError:", "TypeError:", "Binding loop", "Unable to assign", "Cannot assign", "Failed to load configuration")
        ok = result.returncode == 0 and "PASS: module exit" in output and not any(e in output for e in errors)
        print("\n".join(line for line in output.splitlines() if "qml:" in line) if result.returncode == 0 else output)
        return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
