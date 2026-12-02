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
            // Every frame until `done`, as the badge draws it.
            const film = done => {
                const frames = [];
                for (let i = 0; i < 200 && !done(); i++) {
                    wait(8);
                    const at = digits.mapToItem(peek, 0, 0);
                    frames.push({ morph: disc.morph, tint: disc.tint, width: disc.width, cut: cut.width, ink: digits.opacity, x: at.x, y: at.y });
                }
                return frames;
            };
            const opening = film(() => disc.morph === 1 && digits.opacity === 1);
            const rest = digits.mapToItem(peek, 0, 0);
            const moving = opening.filter(f => f.morph > 0.05 && f.morph < 0.95);
            check(opening.some(f => f.tint > 0.2 && f.tint < 0.8 && f.morph === 0), "first the dot changes colour where it sits");
            check(opening.filter(f => f.morph > 0).every(f => f.tint === 1), "then, with its colour changed, it grows");
            check(moving.length >= 4, "over several frames: " + moving.length);
            const most = Math.max(...opening.map(f => f.morph));
            check(most <= 1.005, "on a spring that never runs past: " + most.toFixed(4));
            check(moving.every(f => f.cut < f.width + Theme.focusDotClearance * 2), "its gap closes as it grows");
            check(opening.filter(f => f.morph < disc.roomy).every(f => f.ink === 0), "then the figure shows, once the room is open");
            check(opening.filter(f => f.ink > 0).every(f => f.x === rest.x && f.y === rest.y), "and fades in still, where it rests");
            check(Number.isInteger(rest.x) && Number.isInteger(rest.y) && Number.isInteger(disc.x) && Number.isInteger(disc.y), "on whole pixels");
            check(disc.width === disc.countWidth && disc.height === Theme.badgeSize, "and settles as the whole count");
            check(peek.children[0].layer.enabled && shape.color.a === 0, "a disc of nothing: the pill, through a gap cut in the icon");
            check(cut.width === disc.width && cut.height === disc.height && cut.radius === disc.height / 2
                && cut.x === disc.x && cut.y === disc.y, "the gap is the two-digit capsule exactly");

            peek.dot = true;
            const closing = film(() => disc.tint === 0);
            check(closing.length > 0 && closing[0].morph === 1 && closing.some(f => f.ink > 0 && f.ink < 1 && f.morph === 1), "off hover the figure fades first");
            check(closing.filter(f => f.morph < 1).every(f => f.ink === 0), "and is gone before the disc shrinks");
            check(closing.filter(f => f.tint < 1).every(f => f.morph <= 0.1), "which is a dot again before its colour goes back");
            tryVerify(() => disc.morph === 0, 1000);
            check(disc.width === Theme.badgeDotSize && disc.x === dotX && disc.y === dotY && !digits.visible && disc.tint === 0, "into the dot where it was");

            Settings.user = {reduceMotion: true};
            peek.dot = false;
            wait(Theme.badgePeekMs + 30);
            check(disc.morph === 0 && disc.tint > 0 && disc.tint < 1, "under Reduce motion the colour still fades");
            tryVerify(() => disc.tint === 1, 1000);
            wait(20);
            check(disc.morph === 1 && digits.opacity < 1, "and the size changes in place before the figure fades in");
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
                                capture_output=True, text=True, timeout=40)
        output = result.stdout + result.stderr
        errors = ("FAIL:", "ReferenceError:", "TypeError:", "Failed to load configuration", "Unable to assign")
        print("\n".join(line for line in output.splitlines() if "PASS:" in line or "DONE" in line or any(e in line for e in errors)))
        return 0 if "DONE" in output and not any(e in output for e in errors) else 1


if __name__ == "__main__":
    raise SystemExit(main())
