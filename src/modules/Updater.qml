import QtQuick
import QtQuick.Layouts
import qs.src.core
import qs.src.components
import qs.src.services

// custom/updater. The upgrade itself is the popup's button, which runs
// settings.json's updateCommand.
BarItem {
    id: root
    name: "Updates"
    present: Updates.present

    tooltip: {
        if (Updates.trouble !== "")
            return Updates.trouble;
        if (!Updates.loaded || Updates.loading)
            return "Checking for updates…";
        const n = Updates.pending;
        return n === 0 ? "Up to date" : n === 1 ? "1 update" : `${n} updates`;
    }
    popup: UpdatesPopup {}
    quiet: Updates.pending === 0

    // Dimmed until the first check has answered, and again while a refresh
    // is out — same treatment as mail and tasks.
    opacity: Updates.loaded && !Updates.loading ? 1 : Theme.dimOpacity

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.fadeMs
        }
    }

    // The box opens where it stands as the last update goes in
    // (RollingGlyph.twins), and the module leaves once it has (BarItem
    // waits for it).
    BadgedGlyph {
        Layout.fillHeight: true
        glyph: Updates.icon
        kind: Updates.icon
        alternates: [Theme.glyph.update, Theme.glyph.upToDate]
        twins: alternates
        glyphSize: Theme.glyphSizeLarge
        badge: Settings.badgeShown("updater") ? Updates.label : ""
        dot: Settings.badgeDot(root.containsMouse)
    }

    // Left is the popup (BarItem.popupButton), whose header checks again and
    // cleans up; neither is a click on the bar.
}
