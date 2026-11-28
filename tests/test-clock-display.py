#!/usr/bin/env python3
"""Check clock and date casing, AM/PM and ^[…]/_[…] sizing, spacing and rendered baselines."""

from pathlib import Path
from test_support import fixture_root
import subprocess
import tempfile

from test_support import copy_shell, shell_env


QML = '''import QtQuick
import Quickshell
import qs.src.core
import qs.src.components
import qs.src.modules
ShellRoot {
    id: test
    readonly property date stamp: new Date(2026, 9, 13, 20, 5, 9)
    property int phase: 0
    function check(ok, why) { if (!ok) throw Error(why); }
    function display(format, mode, small) {
        Settings.user = { timeFormat: format, timeCase: mode, smallAmPm: small, reduceMotion: true };
        return Settings.clockDisplay(test.stamp);
    }
    FontMetrics { id: fullMetrics; font.family: Theme.bodyFont; font.pixelSize: clock.fontSize; font.weight: Theme.bodyWeight }
    FontMetrics { id: smallMetrics; font.family: Theme.bodyFont; font.pixelSize: Math.round(clock.fontSize * 2 / 3); font.weight: Theme.bodyWeight }
    FloatingWindow {
        implicitWidth: 240; implicitHeight: 60
        Clock { id: timeLabel; y: 30; height: 30 }
        Day { id: dayLabel; x: 120; y: 30; height: 30 }
        RollingText {
            id: clock
            height: 30
            tightWidth: true
            fontSize: Theme.textSize
            readonly property var display: Settings.clockDisplay(test.stamp)
            text: display.text
            smallRanges: display.smallRanges
        }
    }
    Timer {
        interval: 150; running: true; repeat: true
        onTriggered: {
            try {
                if (test.phase === 0) {
                    check(Settings.timeCase === "normal" && Settings.dateCase === "normal" && !Settings.smallAmPm, "default case and size");
                    for (const [mode, expected] of [
                        ["normal", "tue 13 OCT"], ["capitalize", "Tue 13 Oct"],
                        ["uppercase", "TUE 13 OCT"], ["lowercase", "tue 13 oct"]
                    ]) check(Settings.applyCase("tue 13 OCT", mode) === expected, "case: " + mode);
                    check(Settings.applyCase("τρίτη 13 οκτωβρίου", "capitalize") === "Τρίτη 13 Οκτωβρίου", "Unicode capitalization");
                    check(Settings.applyCase("Tue", "unknown") === "Tue", "unknown case preserves text");
                    for (const [format, mode, small, expected, ranges] of [
                        ["h:mm AP", "normal", false, "8:05 PM", []],
                        ["h:mm ap", "lowercase", true, "8:05pm", [{start: 4, end: 6}]],
                        ["h:mm AP", "lowercase", true, "8:05pm", [{start: 4, end: 6}]],
                        ["h:mm ap", "uppercase", true, "8:05PM", [{start: 4, end: 6}]],
                        ["h:mm AP", "capitalize", true, "8:05PM", [{start: 4, end: 6}]],
                        ["h:mm:ss AP", "normal", true, "8:05:09PM", [{start: 7, end: 9}]],
                        ["hh:mmAP", "normal", true, "08:05PM", [{start: 5, end: 7}]],
                        ["AP h:mm", "normal", true, "PM 8:05", [{start: 0, end: 2}]],
                        ["h:mm 'AP' ap", "uppercase", true, "8:05 APPM", [{start: 7, end: 9}]],
                        ["h:mm AP 'and' ap", "uppercase", true, "8:05PM ANDPM", [{start: 4, end: 6}, {start: 10, end: 12}]],
                        ["'straße' h:mm AP", "uppercase", true, "STRASSE 8:05PM", [{start: 12, end: 14}]],
                        ["HH:mm 'AP'", "normal", true, "20:05 AP", []],
                        ["yyyy-MM-dd HH:mm:ss", "normal", false, "2026-10-13 20:05:09", []],
                        ["ddd d MMM h:mm ap 'MiXeD'", "normal", false, "Tue 13 Oct 8:05 pm MiXeD", []],
                        ["ddd d MMM h:mm ap 'MiXeD'", "normal", true, "Tue 13 Oct 8:05pm MiXeD", [{start: 15, end: 17}]],
                        ["ddd d MMM h:mm AP", "lowercase", true, "tue 13 oct 8:05pm", [{start: 15, end: 17}]],
                        ["HH:mm", "normal", true, "20:05", []],
                        ["HH:mm^[ss]", "normal", false, "20:0509", [{start: 5, end: 7, shift: "sup"}]],
                        ["HH:mm _[ss]", "normal", false, "20:05 09", [{start: 6, end: 8, shift: "sub"}]],
                        ["h:mm^[AP]", "lowercase", true, "8:05pm", [{start: 4, end: 6, shift: "sup"}]],
                        ["'straße' ^[h:mm] AP", "uppercase", true, "STRASSE 8:05PM", [{start: 8, end: 12, shift: "sup"}, {start: 12, end: 14}]],
                        ["HH^[mm", "normal", false, "2005", [{start: 2, end: 4, shift: "sup"}]],
                        ["'^[x]' HH:mm]", "normal", false, "^[x] 20:05]", []],
                        ["^[HH^[mm]]", "normal", false, "20^[05]", [{start: 0, end: 6, shift: "sup"}]]
                    ]) {
                        const result = test.display(format, mode, small);
                        check(result.text === expected, format + " / " + mode + ": " + result.text);
                        check(JSON.stringify(result.smallRanges) === JSON.stringify(ranges), "AM/PM ranges: " + format);
                    }
                    Settings.set("timeCase", "lowercase");
                    Settings.set("smallAmPm", true);
                    Settings.set("timeFormat", "h:mm AP");
                    Settings.set("dateFormat", "ddd d MMM");
                    Settings.set("dateCase", "uppercase");
                } else if (test.phase === 1 || test.phase === 2) {
                    check(clock.text === "8:05pm", "clock binding updates");
                    check(timeLabel.shows === Settings.clockDisplay(timeLabel.testDate).text, "time binding updates");
                    check(dayLabel.shows === Qt.formatDate(dayLabel.testDate, "ddd d MMM").toLocaleUpperCase(), "the date takes its own format and case: " + dayLabel.shows);
                    check(timeLabel.testPrecision === SystemClock.Minutes && dayLabel.testPrecision === SystemClock.Minutes, "minute precision by default");
                    const columns = clock.children.find(child => typeof child.itemAt === "function");
                    const label = index => columns.itemAt(index).children.find(child => child.fontSize !== undefined);
                    const full = label(2);
                    for (const index of [0, 1]) {
                        const small = label(index);
                        check(small.fontSize === Math.round(clock.fontSize * 2 / 3), "two-thirds-size AM/PM");
                        check(Math.abs(small.baselineOffset - full.baselineOffset) <= 0.5, "AM/PM baseline: " + small.baselineOffset + " vs " + full.baselineOffset);
                    }
                    check(full.fontSize === clock.fontSize, "digits remain full size");
                    check(columns.itemAt(2).x + columns.itemAt(2).width === columns.itemAt(1).x, "AM/PM touches the preceding character column");
                    if (test.phase === 1) clock.fontSize = 16;
                    else Settings.set("smallAmPm", false);
                } else if (test.phase === 3) {
                    check(clock.text === "8:05 pm" && clock.smallRanges.length === 0, "turning option off restores original spacing and size");
                    Settings.set("timeFormat", "HH:mm^[ss]_[ss]");
                } else if (test.phase === 4) {
                    check(clock.text === "20:050909", "raised and lowered runs: " + clock.text);
                    const columns = clock.children.find(child => typeof child.itemAt === "function");
                    const label = index => columns.itemAt(index).children.find(child => child.fontSize !== undefined);
                    const full = label(4);
                    const capTop = (item, metrics) => item.baselineOffset - metrics.capitalHeight;
                    for (const index of [0, 1, 2, 3])
                        check(label(index).fontSize === Math.round(clock.fontSize * 2 / 3), "scripts take AM/PM's two-thirds size");
                    for (const index of [2, 3])
                        check(Math.abs(capTop(label(index), smallMetrics) - capTop(full, fullMetrics)) <= 1, "superscript tops meet the capitals: " + capTop(label(index), smallMetrics) + " vs " + capTop(full, fullMetrics));
                    for (const index of [0, 1])
                        check(Math.abs(label(index).baselineOffset - full.baselineOffset) <= 0.5, "subscript stands on the baseline as AM/PM does: " + label(index).baselineOffset + " vs " + full.baselineOffset);
                    Settings.set("timeFormat", "yyyy-MM-dd HH:mm:ss");
                    Settings.set("dateFormat", "d MMM ss");
                } else if (test.phase === 5) {
                    check(timeLabel.shows === Qt.formatDateTime(timeLabel.testDate, "yyyy-MM-dd HH:mm:ss"), "the time renders date tokens");
                    check(timeLabel.testPrecision === SystemClock.Seconds, "seconds in the time update every second");
                    check(dayLabel.testPrecision === SystemClock.Seconds, "seconds in the date update it every second too");
                    Settings.set("timeFormat", "ddd d MMM h:mm AP 'HH:mm'");
                    Settings.set("dateFormat", "d MMM 'ss'");
                } else if (test.phase === 6) {
                    check(timeLabel.shows === Settings.clockDisplay(timeLabel.testDate).text, "mixed time preserves casing and quoted literals");
                    check(timeLabel.testPrecision === SystemClock.Minutes && dayLabel.testPrecision === SystemClock.Minutes, "quoted format literals do not force second ticks");
                    Settings.set("timeFormat", "HH:mm");
                } else {
                    check(timeLabel.testPrecision === SystemClock.Minutes, "removing seconds restores minute precision");
                    console.log("PASS: clock casing, token ranges, two-thirds-size AM/PM and baselines");
                    Qt.quit();
                }
                test.phase++;
            } catch (error) {
                console.log("FAIL: " + error + "\\n" + error.stack);
                Qt.quit();
            }
        }
    }
}
'''


def main():
    with tempfile.TemporaryDirectory(prefix="qs-clock-display-") as folder:
        target = fixture_root(folder)
        copy_shell(target)
        for name in ("Clock", "Day"):
            module = target / f"src/modules/{name}.qml"
            module.write_text(module.read_text().replace("id: root\n", "id: root\n    readonly property int testPrecision: clock.precision\n    readonly property date testDate: clock.date\n", 1))
        (target / "shell.qml").write_text(QML)
        result = subprocess.run(
            ["qs", "-p", str(target), "--no-color"],
            env=shell_env(target, LC_ALL="C.UTF-8"),
            capture_output=True, text=True, timeout=10,
        )
        output = result.stdout + result.stderr
        print(output)
        errors = ("FAIL:", "ReferenceError:", "TypeError:", "Binding loop", "Unable to assign")
        assert result.returncode == 0 and "PASS: clock casing" in output
        assert not any(error in output for error in errors)


if __name__ == "__main__":
    main()
