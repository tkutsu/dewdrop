import QtQuick
import QtQuick.Layouts
import Quickshell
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
        Layout.fillHeight: true
        text: !Energy.battery ? Theme.glyph.plug
            : (Energy.plugged ? Theme.glyph.batteryCharging : Theme.glyph.battery)[Math.round(Energy.percent / 10)]
        kind: !Energy.battery ? "mains" : Energy.plugged ? "plugged" : "battery"
        // Every level, charging or not, in one width, so the pill does not
        // twitch as the battery runs down or the plug goes in.
        alternates: [Theme.glyph.plug].concat(Theme.glyph.battery, Theme.glyph.batteryCharging)
        color: Energy.low ? Theme.warn : Theme.fg
    }

    actions: ({
            [Qt.RightButton]: () => {
                const command = Energy.battery ? Settings.helper(Settings.batteryCommand, false) : [];
                if (command.length === 0)
                    return root.togglePopup();
                OpenPopup.dismiss();
                Quickshell.execDetached(command);
            }
        })
}
