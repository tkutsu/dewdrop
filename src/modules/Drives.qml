import QtQuick
import QtQuick.Layouts
import qs.src.core
import qs.src.components
import qs.src.services

// Removable disks, and wired things with a battery, where udiskie's tray
// icon was: out on the bar while something is plugged in, and in the drawer
// otherwise. The popup says how full each disk is and takes it out safely;
// right click is disksCommand (Disk Utility), for formatting and the rest.
BarItem {
    id: root
    name: "Disks"

    settingsKey: "drives"
    quiet: !Drives.present
    tooltip: {
        const drives = Drives.drives;
        if (drives.length === 1)
            return drives[0].name;
        if (drives.length > 1)
            return `${drives.length} disks`;
        if (Drives.batteries.length > 0)
            return Drives.batteries.map(d => `${d.model || "Battery"} ${Math.round(d.percentage * 100)}%`).join(", ");
        return "No external disks";
    }
    popup: DrivesPopup {}

    // The USB mark rolls to eject while a disk is being taken out, and
    // keeps that face as the last one leaves the bar, so the roll says why
    // it goes. The service lets go of a disk only once it has left the
    // list (Drives.ejecting); the hold carries the face through the exit.
    readonly property bool _busy: Object.keys(Drives.ejecting).length > 0
    on_BusyChanged: if (!_busy && !Drives.present)
        held.restart()
    Timer {
        id: held
        interval: 1000
    }

    RollingGlyph {
        Layout.fillHeight: true
        text: root._busy || held.running ? Theme.glyph.eject : Theme.glyph.drive
        kind: text
        alternates: [Theme.glyph.drive, Theme.glyph.eject]
        fontSize: Theme.trayGlyphSize - 1
        nudge: -1
    }

    // Left is the popup (BarItem.popupButton); right is disksCommand, or the
    // popup again when that is missing, where it says so.
    actions: ({
            [Qt.RightButton]: () => root.openHelper(Settings.helper(Settings.disksCommand, false))
        })
}
