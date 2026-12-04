import QtQuick
import QtQuick.Layouts
import qs.src.core
import qs.src.components
import qs.src.services

// The laptop's battery in tenths, with a bolt while on the adapter, or a
// plug on a machine without one. In the drawer until pinned, and out on its
// own only while the battery runs low. Right click opens batteryCommand
// (Power Statistics) where there is a battery to graph, and the popup
// otherwise.
BarItem {
    id: root
    name: Energy.battery ? "Battery" : "Energy"

    settingsKey: "energy"
    quiet: !Energy.low
    tooltip: Energy.battery ? `Battery ${Energy.summary}` : Energy.hasModes ? `Energy mode: ${Energy.modeName}` : "Energy"
    popup: EnergyPopup {}

    // Plugging in or out rolls the bolt on or off; a tenth gone swaps in place.
    RollingGlyph {
        id: battery
        Layout.fillHeight: true
        text: !Energy.battery ? Theme.glyph.plug
            : (Energy.plugged ? Theme.glyph.batteryCharging : Theme.glyph.battery)[Math.round(Energy.percent / 10)]
        kind: !Energy.battery ? "mains" : Energy.plugged ? "plugged" : "battery"
        // The bolt comes and goes on the battery where it stands; the plug
        // and the battery are two pictures, and roll.
        twins: ["battery", "plugged"]
        // Every level, charging or not, in one width, so the pill does not
        // twitch as the battery runs down or the plug goes in.
        alternates: [Theme.glyph.plug].concat(Theme.glyph.battery, Theme.glyph.batteryCharging)
        color: Energy.low ? Theme.warn : Theme.fg

        // A tenth or less left: a "!" fades in inside the outline, over
        // the last tenth, and the battery itself stays where it stands.
        // The font's alert faces are other pictures (the mark beside the
        // battery, or a solid battery), so drawn: a stem and a dot, a
        // pixel clear of the outline's top and of the tenth below.
        // As big as the glyph's box, so it shrinks about the same middle
        // as the glyph does (ModuleIconScale).
        Item {
            id: bang
            readonly property color ink: Theme.barInk(bang, battery.color, true)
            readonly property real stemTop: Math.round(battery.height / 2) - 3
            width: battery.width
            height: battery.height
            transform: ModuleIconScale { icon: bang }
            opacity: Energy.battery && !Energy.plugged && Energy.percent <= 10 ? 1 : 0
            visible: opacity > 0

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.twinMs
                    easing.type: Easing.InOutQuad
                }
            }

            Rectangle {
                x: battery.footX - width / 2
                y: bang.stemTop
                width: 1.5
                height: 3.5
                radius: 0.4
                color: bang.ink
                antialiasing: true
            }
            Rectangle {
                x: battery.footX - width / 2
                y: bang.stemTop + 4.5
                width: 1.5
                height: 1.5
                radius: 0.4
                color: bang.ink
                antialiasing: true
            }
        }
    }

    actions: ({
            [Qt.RightButton]: () => root.openHelper(Energy.battery ? Settings.helper(Settings.batteryCommand, false) : [])
        })
}
