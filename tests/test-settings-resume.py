#!/usr/bin/env python3
"""Reopen settings on the page and scroll it was closed on; a gear's section wins."""

import subprocess
import tempfile

from test_support import copy_shell, fixture_root, shell_env


QML = '''import QtQuick
import QtTest
import Quickshell
import qs.src.modules
import qs.src.services
ShellRoot {
    Loader { id: loader; active: false; sourceComponent: SettingsMenu {} }
    TestCase {
        id: test
        when: false
        function check(ok, message) { if (!ok) throw Error(message); console.log("PASS: " + message); }
        function reopen() {
            Preferences.shown = false; wait(50);
            loader.active = false; wait(50);
            Preferences.shown = true;
            loader.active = true; wait(400);
            return loader.item;
        }
        function offset(view) { return view.contentY - view.originY + view.topMargin; }
        function run() {
            Preferences.shown = true;
            loader.active = true; wait(300);
            let menu = loader.item;
            check(menu.page === 0, "first opening starts on the first page");
            const long = menu.pages.findIndex(p => p.title === "Launcher Results");
            menu.page = long; wait(350);
            let view = menu.auditList;
            view.contentY = view.originY - view.topMargin + 240; wait(30);

            menu = test.reopen(); view = menu.auditList;
            check(menu.pages[menu.page].title === "Launcher Results", "reopens on the page it was closed on");
            check(Math.abs(test.offset(view) - 240) <= 1, "reopens at the scroll it was closed at (" + test.offset(view) + ")");
            check(menu.query === "", "the search starts empty");

            menu.query = "mail"; wait(100);
            menu = test.reopen(); view = menu.auditList;
            check(menu.pages[menu.page].title === "Launcher Results" && test.offset(view) <= 1, "closed mid-search, it reopens at the page's top");

            Preferences.shown = false; wait(50);
            loader.active = false; wait(50);
            Preferences.open("Appearance", "", "");
            loader.active = true; wait(400);
            menu = loader.item;
            check(menu.pages[menu.page].title === "Appearance", "a gear's page wins over the last one");
            console.log("PASS: settings resume complete");
        }
    }
    Timer { interval: 150; running: true; onTriggered: {
        try { test.run(); } catch(e) { console.log("FAIL: " + e + "\\n" + e.stack); }
        Qt.quit();
    } }
}'''


def main():
    with tempfile.TemporaryDirectory(prefix="qs-settings-resume-") as folder:
        target = fixture_root(folder)
        copy_shell(target)
        menu = target / "src/modules/SettingsMenu.qml"
        source = menu.read_text().replace("    id: root", "    id: root\n    property alias auditList: list", 1)
        source = source.replace("layer.enabled: contentHeight + topMargin + bottomMargin > height", "layer.enabled: false")
        menu.write_text(source)
        (target / "src/components/OverlayWindow.qml").write_text('import QtQuick\nimport QtQuick.Window\nWindow { required property bool shown; required property string name; required property Item inputItem; signal dismissed; readonly property bool opened: shown; width: 1100; height: 800; visible: true }')
        (target / "src/components/BackdropProbe.qml").write_text('import QtQuick\nItem { property var screen; property rect area; property bool active; property bool ringOnly: false; property real luma: 0.5 }')
        (target / "src/services/Keyboard.qml").write_text('pragma Singleton\nimport QtQuick\nQtObject { property var layouts: [{name: "Greek"}, {name: "English (US)"}] }')
        (target / "src/services/Tasks.qml").write_text('pragma Singleton\nimport QtQuick\nQtObject { property var lists: []; property var defaultList: ({id: ""}) }')
        (target / "shell.qml").write_text(QML)
        result = subprocess.run(["qs", "-p", str(target), "--no-color"], env=shell_env(target), capture_output=True, text=True, timeout=30)
        output = result.stdout + result.stderr
        print(output, end="")
        assert result.returncode == 0 and "PASS: settings resume complete" in output and not any(
            error in output for error in ("FAIL:", "TypeError:", "ReferenceError:", "Unable to assign", "Binding loop")), output


if __name__ == "__main__":
    main()
