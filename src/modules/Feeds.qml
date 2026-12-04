import QtQuick
import QtQuick.Layouts
import qs.src.core
import qs.src.components
import qs.src.services

// New videos and stories (services/Feeds.qml), listed in the popup. A right
// click opens the YouTube subscriptions page.
BarItem {
    id: root
    name: "Feeds"

    tooltip: Feeds.tooltip
    popup: FeedsPopup {}
    quiet: Feeds.count === 0

    // Dimmed until the first read has answered, as mail and tasks are.
    opacity: Feeds.stale ? Theme.dimOpacity : 1

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.fadeMs
        }
    }

    // All seen is a check, as a clear task list is (Tasks).
    BadgedGlyph {
        Layout.fillHeight: true
        glyph: Feeds.loaded && Feeds.count === 0 ? Theme.glyph.checkAll : Feeds.icon
        kind: glyph
        alternates: [Feeds.icon, Theme.glyph.checkAll]
        glyphSize: Theme.glyphSizeLarge
        badge: Settings.badgeShown("feeds") ? Feeds.label : ""
        dot: Settings.badgeDot(root.containsMouse)
    }

    // Left is the popup (BarItem.popupButton).
    actions: ({
            [Qt.RightButton]: () => Feeds.openApp()
        })
}
