import QtQuick
import QtQuick.Layouts
import qs.src.core
import qs.src.components
import qs.src.services

// The connection, where nm-applet's tray icon was: the Wi-Fi fan lighting
// with the signal, or the cable, dimmed with neither. The networks and the radio are in
// the popup. Right click is NetworkManager's connection editor, for what the
// popup cannot do (enterprise Wi-Fi, static addresses, VPNs).
BarItem {
    id: root
    name: "Network"

    settingsKey: "network"
    // Without NetworkManager there is nothing to show; Settings says why.
    present: Network.present
    tooltip: {
        if (Network.wiredUp)
            return Network.limited ? "Ethernet, no internet" : "Ethernet";
        if (Network.current)
            return Network.limited ? `${Network.current.name}, no internet` : Network.current.name;
        if (Network.joining)
            return "Joining…";
        return Network.wifiOn ? "Not connected" : "Wi-Fi off";
    }
    popup: NetworkPopup {}

    opacity: Network.online ? 1 : Theme.dimOpacity

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.fadeMs
        }
    }

    // A pixel less air either side of the cone than the row gives: it is
    // widest at its top edge and a point at the bottom, so most of its
    // height stands well in from the ink box, and at the full gap it read as
    // set apart from both neighbours. Kept from the tray, which measured it.
    // The cable is the narrower drawing and stands in the cone's room, so it
    // takes the same trim and the module is one width with either.
    readonly property bool cone: !Network.wiredUp
    trimLeft: 1
    trimRight: 1

    // A change of kind rolls (onto the cable, off it), except the radio
    // going off, which draws a slash across the fan where it stands; the
    // signal lighting the fan's arcs a step at a time swaps in place.
    // While joining, the arcs light one after another from the dot out, the
    // bar's one looping motion, and only for as long as the join takes;
    // each step is the same kind, so it swaps in place.
    readonly property bool sweeping: Network.joining && Network.wifiOn && !Network.wiredUp
    property int sweep: 1
    Timer {
        interval: 280
        repeat: true
        running: root.sweeping
        onRunningChanged: root.sweep = 1
        onTriggered: root.sweep = root.sweep % 4 + 1
    }

    // A change of kind rolls (onto the cable, off it), except the radio
    // going off, which draws a slash across the fan where it stands; the
    // signal lighting the fan's arcs a step at a time swaps in place.
    // Joined with no way out, it turns the warning colour, as a low
    // battery does.
    RollingGlyph {
        Layout.fillHeight: true
        text: root.sweeping ? Theme.glyph.wifiStrength[root.sweep] : Network.icon
        kind: Network.wiredUp ? "wired" : Network.wifiOn ? "wifi" : "off"
        alternates: [Theme.glyph.wifiStrength[4], Theme.glyph.wired]
        fontSize: Theme.trayGlyphSize
        nudge: root.cone ? -1 : 0
        color: Network.limited ? Theme.warn : Theme.fg

        Behavior on color {
            ColorAnimation {
                duration: Theme.fadeMs
            }
        }
    }

    // Left is the popup (BarItem.popupButton); right is networkCommand, or
    // the popup again when that is missing, where it says so.
    actions: ({
            [Qt.RightButton]: () => root.openHelper(Settings.helper(Settings.networkCommand, false))
        })
}
