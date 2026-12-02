#!/usr/bin/env python3
"""Badges spring in, shrink out, and the gap round a dot follows it; the open module's dot settles in."""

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
        visible: true
        implicitWidth: 200
        implicitHeight: 60

        Badge { id: count; x: 20; y: 10; text: "3"; shown: false }
        Badge { id: dot; x: 60; y: 10; dot: true; shown: false }
        BadgedGlyph { id: glyph; x: 100; glyph: "x"; dot: true; badge: "" }
        BadgedGlyph { id: peek; x: 150; glyph: "x"; dot: true; badge: "12" }
    }

    // Leaves the module the moment its figures are asked for.
    Connections {
        id: leaver
        target: null
        ignoreUnknownSignals: true
        function on_LegibleChanged() {
            if (leaver.target._legible)
                peek.dot = true;
        }
    }

    TestCase {
        when: windowShown
        function check(ok, message) { console.log((ok ? "PASS: " : "FAIL: ") + message); }
        function peak(badge) {
            let most = 0;
            for (let i = 0; i < 60; i++) {
                most = Math.max(most, badge.grow);
                wait(10);
            }
            return most;
        }

        function run() {
            check(!count.visible && !dot.visible, "a badge that is not shown is not there");
            count.shown = true;
            check(count.grow === 1, "in the first seconds after a start it comes in still");
            count.shown = false;
            wait(3100);

            count.shown = true;
            const countPeak = peak(count);
            dot.shown = true;
            const dotPeak = peak(dot);
            check(countPeak > 1.1, "a count springs in past its size: " + countPeak.toFixed(3));
            check(dotPeak > 1 && dotPeak < countPeak - 0.03, "a dot springs in with less overshoot: " + dotPeak.toFixed(3));
            check(count.grow === 1 && dot.grow === 1, "both settle at full size");

            dot.shown = false;
            wait(60);
            check(dot.visible && dot.grow > 0 && dot.grow < 1, "a dot shrinks out rather than blinking off");
            tryVerify(() => !dot.visible, 1000);
            check(dot.grow === 0, "and is gone once it has");

            glyph.badge = "2";
            wait(40);
            const badge = glyph.children.find(item => item.grow !== undefined);
            const hole = glyph.children.find(item => item.visible === false && item.children.length === 1 && item.children[0].radius !== undefined);
            const full = badge.width + Theme.focusDotClearance * 2;
            check(hole.children[0].width < full, "the gap round a dot grows with it");
            tryVerify(() => badge.grow === 1, 1000);
            check(Math.abs(hole.children[0].width - full) < 0.01, "and is whole once the dot is");
            glyph.badge = "";
            wait(60);
            check(badge.visible && hole.children[0].width < full && hole.children[0].width > 0, "the gap shrinks out with the dot");
            tryVerify(() => !badge.visible, 1000);
            check(!glyph.children[0].layer.enabled, "and the icon is whole again after");

            Settings.user = {badgeCount: "hover"};
            check(Settings.badgeDot(false) && !Settings.badgeDot(true), "a hover badge is a dot until the module is hovered");
            Settings.user = {};
            check(Settings.badgeDot(true) && Settings.badgeShown("email"), "a badge is a shown dot by default, hovered or not");
            Settings.user = {badgeCount: "always"};
            check(!Settings.badgeDot(false), "always is a count at rest");
            Settings.user = {emailBadge: false};
            check(!Settings.badgeShown("email") && Settings.badgeShown("tasks"), "each module switches its own badge off");
            Settings.user = {emailBadgeStyle: "hide", tasksBadgeStyle: "hover", bellBadgeStyle: "badge"};
            check(!Settings.badgeShown("email") && Settings.badgeShown("tasks") && Settings.badgeCount === "hover",
                "the old per-module styles still read: hide is off, the first shown one sets the style");
            Settings.user = {emailBadgeStyle: "hide", emailBadge: true, tasksBadgeStyle: "hover", badgeCount: "never"};
            check(Settings.badgeShown("email") && Settings.badgeCount === "never", "the new settings win over the old");
            Settings.user = {};

            const disc = peek.children.find(item => item.grow !== undefined);
            const shape = disc.children[0].children[0];
            const digits = shape.children[0];
            const cut = peek.children.find(item => item.visible === false && item.children.length === 1 && item.children[0].radius !== undefined).children[0];
            check(disc.width === Theme.badgeDotSize && peek.children[0].layer.enabled && !digits.visible, "a hover badge at rest is a cut-out dot");
            const dotX = disc.x, dotY = disc.y;

            peek.dot = false;
            wait(Theme.badgePeekMs - 60);
            peek.dot = true;
            wait(Theme.badgePeekMs + 60);
            check(disc.morph === 0, "a pointer passing over the module opens nothing");

            peek.dot = false;
            wait(Theme.badgePeekMs - 60);
            check(disc.morph === 0 && disc.tint === 0, "it waits for the pointer to rest");
            const columns = () => digits.children.filter(c => c.ch !== undefined && c.ch !== "");
            // Every frame until `done`, as the badge draws it.
            const film = done => {
                const frames = [];
                for (let i = 0; i < 250 && !done(); i++) {
                    wait(8);
                    const at = digits.mapToItem(peek, digits.width, 0);
                    const cols = columns();
                    frames.push({ morph: disc.morph, tint: disc.tint, width: disc.width, cut: cut.width, ink: digits.opacity,
                        right: at.x, y: at.y,
                        left: cols.find(c => c.index === 1), leftS: cols.find(c => c.index === 1)?.s ?? -1,
                        leftRolling: cols.find(c => c.index === 1)?.rolling ?? false,
                        leftY: cols.find(c => c.index === 1)?.children[0].y ?? 0,
                        leftX: cols.find(c => c.index === 1)?.mapToItem(peek, 0, 0).x ?? -1,
                        rightS: cols.find(c => c.index === 0)?.s ?? -1,
                        rightRolling: cols.find(c => c.index === 0)?.rolling ?? false });
                }
                return frames;
            };
            const opening = film(() => disc.morph === 1 && digits.opacity === 1 && columns().length === 2 && columns().every(c => !c.rolling));
            const rest = digits.mapToItem(peek, digits.width, 0);
            const moving = opening.filter(f => f.morph > 0.05 && f.morph < 0.95);
            check(opening.some(f => f.tint > 0.2 && f.tint < 0.8 && f.morph > 0), "the colour changes as it grows, not before");
            check(opening.filter(f => f.morph >= 0.35).every(f => f.tint === 1), "and is done by a third of the way");
            check(moving.length >= 4, "it grows over several frames: " + moving.length);
            const most = Math.max(...opening.map(f => f.morph));
            check(most <= 1.005, "on a spring that never runs past: " + most.toFixed(4));
            check(moving.every(f => f.cut < f.width + Theme.focusDotClearance * 2), "its gap closes as it grows");
            check(opening.filter(f => f.morph < disc.roomy).every(f => f.ink === 0), "the figures wait for the room to open");
            const leftStarts = opening.findIndex(f => f.leftRolling && f.leftS > 0);
            const rightStarts = opening.findIndex(f => f.rightRolling && f.rightS > 0);
            check(leftStarts >= 0 && rightStarts > leftStarts, "then roll in one by one, left first: frames " + leftStarts + ", " + rightStarts);
            check(opening.some(f => f.leftRolling && f.leftY > 0.5), "rolling up, from below");
            check(opening.filter(f => f.ink > 0).every(f => f.right === rest.x && f.y === rest.y), "the row stays put while its figures arrive");
            const leftRest = columns().find(c => c.index === 1).mapToItem(peek, 0, 0).x;
            check(opening.filter(f => f.ink > 0 && f.leftX >= 0).every(f => f.leftX === leftRest), "each figure rolls up in its own place, not pushed aside by the next");
            check(Number.isInteger(rest.x) && Number.isInteger(rest.y) && Number.isInteger(disc.x) && Number.isInteger(disc.y), "on whole pixels");
            check(disc.width === disc.countWidth && disc.height === Theme.badgeSize, "and settles as the whole count");
            check(peek.children[0].layer.enabled && shape.color.a === 0, "a disc of nothing: the pill, through a gap cut in the icon");
            check(cut.width === disc.width && cut.height === disc.height && cut.radius === disc.height / 2
                && cut.x === disc.x && cut.y === disc.y, "the gap is the two-digit capsule exactly");

            peek.dot = true;
            const closing = film(() => disc.morph === 0);
            check(closing.length > 0 && closing[0].morph === 1 && closing.some(f => f.ink > 0 && f.ink < 1 && f.morph === 1), "off hover the figures fade first");
            check(closing.filter(f => f.morph < 1).every(f => f.ink === 0), "and are gone before the disc shrinks");
            check(closing.filter(f => f.tint < 1).every(f => f.morph < 0.35), "it takes its ink again in the last third");
            check(disc.width === Theme.badgeDotSize && disc.x === dotX && disc.y === dotY && !digits.visible && disc.tint === 0, "into the dot where it was");

            // Leaving at any moment of the opening, the figures go with it:
            // one that only shut the disc left a figure that had just
            // started standing on the dot.
            const stuck = [];
            for (let after = 0; after <= 700; after += 50) {
                peek.dot = false;
                wait(Theme.badgePeekMs + after);
                peek.dot = true;
                tryVerify(() => disc.morph === 0 && !digits.visible, 2000);
                if (disc.morph !== 0 || digits.visible || disc._legible)
                    stuck.push(after);
            }
            // The very moment the figures are told to come.
            leaver.target = disc;
            peek.dot = false;
            tryVerify(() => peek.dot, 2000);
            leaver.target = null;
            tryVerify(() => disc.morph === 0, 2000);
            wait(300);
            if (digits.visible || disc._legible)
                stuck.push("as the figures start");
            check(stuck.length === 0, "leaving at any step takes the figures away: " + JSON.stringify(stuck));

            peek.dot = false;
            tryVerify(() => disc._legible && digits.opacity === 1, 2000);
            peek.dot = true;
            wait(30);
            peek.dot = false;
            tryVerify(() => disc.morph === 1 && digits.opacity === 1, 1000);
            check(disc._open, "back over it while it closes, it turns round");
            peek.dot = true;
            tryVerify(() => disc.morph === 0, 2000);

            Settings.user = {reduceMotion: true};
            peek.dot = false;
            wait(Theme.badgePeekMs + 30);
            check(disc.morph === 1 && digits.opacity > 0 && digits.opacity < 1, "under Reduce motion the size changes in place and the figures fade in");
            peek.dot = true;
            count.shown = false;
            wait(60);
            check(count.children[0].scale === 1 && count.children[0].opacity < 1, "under Reduce motion a badge only fades");
            console.log("DONE");
            Qt.quit();
        }

        Component.onCompleted: Qt.callLater(run)
    }
}
'''


def main():
    with tempfile.TemporaryDirectory(prefix="qs-badge-motion-") as folder:
        target = fixture_root(folder)
        copy_shell(target)
        (target / "shell.qml").write_text(SHELL)
        result = subprocess.run(["qs", "-p", str(target), "--no-color"], env=shell_env(target),
                                capture_output=True, text=True, timeout=120)
        output = result.stdout + result.stderr
        errors = ("FAIL:", "ReferenceError:", "TypeError:", "Failed to load configuration", "Unable to assign")
        print("\n".join(line for line in output.splitlines() if "PASS:" in line or "DONE" in line or any(e in line for e in errors)))
        return 0 if "DONE" in output and not any(e in output for e in errors) else 1


if __name__ == "__main__":
    raise SystemExit(main())
