import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.src.core
import qs.src.components
import qs.src.services

// What is on the list and what is late, as a count on the right pill.
//
// The badge counts incomplete tasks due today, overdue, or undated.
// Future-dated tasks remain available in the popup.
//
// Hidden entirely until Google Tasks is connected: a machine that has never run
// gtasks-auth is not a machine with an empty task list, and an icon for
// something that was never set up is one more thing to wonder about.
BarItem {
    id: root
    name: "Tasks"

    present: Tasks.configured
    quiet: Tasks.count === 0

    tooltip: Tasks.tooltip
    popup: TasksPopup {}

    // Same treatment the mail module gets, and for the same reason: a count of
    // zero because nothing has come back yet must not read as a clear list.
    opacity: Tasks.stale ? Theme.dimOpacity : 1

    // A clear list is a check: ticking off the last one rolls the list to
    // it, which says why the module goes (BarItem waits for the roll).
    BadgedGlyph {
        Layout.fillHeight: true
        glyph: Tasks.loaded && Tasks.count === 0 ? Theme.glyph.checkAll : Tasks.icon
        kind: glyph
        alternates: [Tasks.icon, Theme.glyph.checkAll]
        glyphSize: Theme.glyphSizeLarge
        badge: Settings.badgeShown("tasks") ? Tasks.label : ""
        dot: Settings.badgeDot(root.containsMouse)
    }

    // Left is the popup (BarItem.popupButton).
    actions: ({
            [Qt.RightButton]: () => Tasks.openApp()
        })
}
