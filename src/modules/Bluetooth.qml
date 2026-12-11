import QtQuick
import QtQuick.Layouts
import qs.src.core
import qs.src.components
import qs.src.services

// Bluetooth, where blueman-applet's tray icon was: the rune, struck through
// and dimmed while the radio is off, with the devices and the radio in the
// popup. Right click is blueman's manager, for what the popup cannot do (a
// PIN, a device's own settings) and for when it gets something wrong; opening
// it brings blueman's agent back over D-Bus, and the tray keeps that one's
// icon out of the row.
BarItem {
    id: root
    name: "Bluetooth"

    settingsKey: "bluetooth"
    present: Bluetooth.present
    tooltip: {
        if (!Bluetooth.on)
            return "Bluetooth off";
        const devices = Bluetooth.connected;
        if (devices.length === 0)
            return "Bluetooth on";
        return devices.length === 1 ? devices[0].name : `${devices.length} devices`;
    }
    popup: BluetoothPopup {}

    opacity: Bluetooth.on ? 1 : Theme.dimOpacity

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.fadeMs
        }
    }

    // The tray's size for the glyphs it drew in place of an applet's
    // artwork, so the rune is the one it replaces to the pixel. Room is kept
    // for the connected rune's dots, so a device coming and going never
    // moves the modules beside it. The radio going off draws the slash
    // across it; a device connecting dissolves it into the font's connected
    // rune, the plain one shifted onto the connected one's rune so only the
    // dots change.
    RollingGlyph {
        Layout.fillHeight: true
        text: Bluetooth.icon
        kind: Bluetooth.icon
        alternates: [Theme.glyph.bluetooth, Theme.glyph.bluetoothOff, Theme.glyph.bluetoothConnected]
        twins: alternates
        shifts: ({ [Theme.glyph.bluetooth]: 0.35 })
        fontSize: Theme.trayGlyphSize
    }

    // Left is the popup (BarItem.popupButton); right is bluetoothCommand, or
    // the popup again when that is missing, where it says so.
    actions: ({
            [Qt.RightButton]: () => root.openHelper(Settings.helper(Settings.bluetoothCommand, false))
        })
}
