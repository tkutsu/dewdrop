#!/usr/bin/env python3
"""Jobs the bar can leave to another app: Rivals finds the other app from ps
and hypridle's commands, and Settings puts a grey card under each job's
switch naming it, worded by whether the switch is on. With nothing else found,
a job turned off warns where nobody would notice it (notifications, polkit)
or keeps its old warning (lock). Polkit registers no agent while it is off."""

import json
import subprocess
import tempfile

from test_support import copy_shell, fixture_root, shell_env

OTHERS = ("/usr/bin/hyprpaper\\nmako --config x\\n/usr/lib/polkit-kde-authentication-agent-1\\n-bash\\n"
          "--- hypridle\\n pidof hyprlock || hyprlock\\n loginctl lock-session\\n")
NONE = "qs -p dewdrop\\n--- hypridle\\n qs ipc call lock lock   # was hyprlock\\n"

QML = '''import QtQuick
import QtTest
import Quickshell
import qs.src.core
import qs.src.modules
import qs.src.services
ShellRoot {
    SettingsMenu { id: menu }
    TestCase {
        id: test
        when: false
        function check(ok, message) { if (!ok) throw Error(message); console.log("PASS: " + message); }
        function rows() { return menu.pages.reduce((out, p) => out.concat(...p.sections.map(s => s.rows)), []); }
        function card(id) { return rows().find(r => r.id === id) ?? null; }
        function title(id) { return card(id)?.title ?? ""; }
        function run() {
            check(!Rivals.ready && card("wallpaperOther") === null && card("notificationsOffRisk") === null, "nothing is said before the look answers");

            Rivals.read("OTHERS");
            check(Rivals.wallpaper === "hyprpaper" && Rivals.notifications === "mako" && Rivals.polkit === "polkit-kde" && Rivals.lock === "hyprlock",
                "others are found by program and by hypridle's lock command: " + [Rivals.wallpaper, Rivals.notifications, Rivals.polkit, Rivals.lock]);
            Rivals.read("NONE");
            check(Rivals.wallpaper + Rivals.notifications + Rivals.polkit + Rivals.lock === "", "the bar and a commented-out locker are not others");

            // Every job left to others.
            Rivals.read("OTHERS");
            check(title("wallpaperOther") === "hyprpaper Draws the Desktop" && card("wallpaperOther").tone === "info", "wallpaper: " + title("wallpaperOther"));
            check(title("lockOther") === "hyprlock Locks the Screen" && card("lockOffRisk") === null, "lock: the other locker replaces the risk: " + title("lockOther"));
            check(title("notificationsOther") === "mako Shows Notifications", "notifications: " + title("notificationsOther"));
            check(title("polkitOther") === "polkit-kde Asks for Passwords", "polkit: " + title("polkitOther"));
            check(!card("wallpaperParallax").enabled && !card("ephemeralNotificationApps").enabled && !card("lockNotifications").enabled,
                "rows for a job left to another app are dimmed");
            check(Polkit.starts === 0, "no agent while polkit is left to another app");

            // Left to nobody.
            Rivals.read("NONE");
            check(card("wallpaperOther") === null && card("lockOffRisk") !== null && card("notificationsOffRisk") !== null && card("polkitOffRisk") !== null,
                "with nobody else doing them, the unseen jobs warn");

            // Both doing each.
            for (const key of ["wallpaperEnabled", "notificationsEnabled", "polkitEnabled", "lockEnabled"])
                Settings.set(key, true);
            Rivals.read("OTHERS");
            check(title("wallpaperOther") === "hyprpaper Is Drawing It Too", "wallpaper on: " + title("wallpaperOther"));
            check(title("lockOther") === "hypridle Locks with hyprlock", "lock on: " + title("lockOther"));
            check(title("notificationsOther") === "mako Has Them", "notifications on: " + title("notificationsOther"));
            check(title("polkitOther") === (Polkit.registered ? "polkit-kde Is Running Too" : "polkit-kde Asks for Passwords"), "polkit on: " + title("polkitOther"));
            check(card("notificationsOffRisk") === null && card("polkitOffRisk") === null && card("wallpaperParallax").enabled, "and nothing warns or dims");

            // An agent that lost the job at startup, to one Settings never saw.
            Rivals.read("NONE");
            const starts = Polkit.starts;
            Rivals.read("NONE");
            check(Polkit.starts === starts + 1, "an unregistered agent starts afresh whenever nobody else is found");
            Rivals.read("OTHERS");
            check(Polkit.starts === starts + 1, "and not while another has the job");
            console.log("PASS: rivals complete");
            Qt.quit();
        }
    }
    Timer { interval: 150; running: true; onTriggered: { try { test.run(); } catch(e) { console.log("FAIL: " + e + "\\n" + e.stack); Qt.quit(); } } }
}'''


def main():
    with tempfile.TemporaryDirectory(prefix="qs-rivals-") as folder:
        target = fixture_root(folder)
        copy_shell(target)
        # The test says what is running; the real look would answer late.
        rivals = target / "src/services/Rivals.qml"
        source = rivals.read_text()
        assert source.count("        look.running = true;") == 1
        rivals.write_text(source.replace("        look.running = true;", "", 1))
        # An agent that never gets the job, and counts its starts.
        polkit = target / "src/services/Polkit.qml"
        source = polkit.read_text()
        assert source.count("        PolkitAgent {}") == 1 and source.count("    id: root\n") == 1
        polkit.write_text(source.replace("        PolkitAgent {}", """        QtObject {
            property var flow: null
            property bool isActive: false
            property bool isRegistered: false
            Component.onCompleted: root.starts++
        }""").replace("    id: root\n", "    id: root\n    property int starts: 0\n"))
        menu = target / "src/modules/SettingsMenu.qml"
        menu.write_text(menu.read_text().replace('layer.enabled: contentHeight + topMargin + bottomMargin > height', 'layer.enabled: false'))
        (target / "src/components/OverlayWindow.qml").write_text('import QtQuick\nimport QtQuick.Window\nWindow { required property bool shown; required property string name; required property Item inputItem; signal dismissed; readonly property bool opened: shown; width: 1100; height: 800; visible: true }')
        (target / "src/components/BackdropProbe.qml").write_text('import QtQuick\nItem { property var screen; property rect area; property bool active; property bool ringOnly: false; property real luma: 0.5 }')
        (target / "src/services/Power.qml").write_text('pragma Singleton\nimport QtQuick\nQtObject { property var actions: [] }')
        (target / "settings.json").write_text(json.dumps({"wallpaperEnabled": False, "notificationsEnabled": False, "polkitEnabled": False, "lockEnabled": False}))
        (target / "shell.qml").write_text(QML.replace("OTHERS", OTHERS).replace("NONE", NONE))
        result = subprocess.run(["qs", "-p", str(target), "--no-color"], env=shell_env(target), capture_output=True, text=True, timeout=20)
        output = result.stdout + result.stderr
        print(output, end="")
        assert result.returncode == 0 and "PASS: rivals complete" in output and not any(
            error in output for error in ("FAIL:", "TypeError:", "ReferenceError:", "Unable to assign", "Binding loop")), output


if __name__ == "__main__":
    main()
