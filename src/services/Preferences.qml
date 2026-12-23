pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.src.components

// Whether the settings window is up. The window itself is SettingsMenu
// (modules/), loaded by shell.qml while `active`; what it changes is
// Settings, through Settings.set().
Singleton {
    id: root

    property bool shown: false

    // Where a popup's gear (SettingsGear) asked the window to open: a page by
    // its title and one of its sections, or "" for all of them, and a row's
    // id in that section, or "" for the whole section. The window takes it,
    // opens there, flashes it, and clears it.
    property var target: null

    // Where the window was left: its page by title, and how far down that
    // page it was scrolled. It opens there again, as System Settings does,
    // unless a gear asks for somewhere else. The search starts empty.
    property string page: ""
    property real scroll: 0

    // Up, or only just gone (Linger).
    readonly property bool active: linger.active

    Linger {
        id: linger

        shown: root.shown
    }

    // Not over the lock, as the launcher is not (Launcher.show).
    function toggle(): void {
        root.shown = !root.shown && !Lock.guarded;
    }

    function open(page: string, section: string, row: string): void {
        root.target = { page, section, row };
        root.shown = true;
    }

    function hide(): void {
        root.shown = false;
    }

    IpcHandler {
        target: "settings"

        function toggle(): void {
            root.toggle();
        }

        // Close if open, and say whether there was anything to close, as
        // the launcher's does: a close shortcut stops here on true, and goes
        // on to close a window on false.
        function dismiss(): bool {
            const was = root.shown;
            root.hide();
            return was;
        }
    }
}
