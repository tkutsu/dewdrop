pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.src.core
import "../lib/Zones.js" as Lib

// The world the clock opens on: every time zone with its city's place and
// its offset right now (scripts/zones.sh), which of them are pinned
// (Settings.worldClocks), and whether this machine's clock is synced.
//
// Read once when first asked, and again when the clock opens after an hour,
// so an offset that moved for daylight saving is right within the hour.
Singleton {
    id: root

    property var zones: []
    property string local: ""
    // null until read, or when timedatectl cannot say.
    property var synced: null
    property double readAt: 0
    readonly property bool loaded: root.zones.length > 0

    readonly property var here: root.zones.find(zone => zone.zone === root.local) ?? null
    // The pinned zones this machine knows, in the order they were pinned.
    readonly property var pinned: Settings.worldClocks.map(name => root.zones.find(zone => zone.zone === name)).filter(Boolean)

    function ensure(): void {
        if (!probe.running && Date.now() - root.readAt > 3600000)
            probe.running = true;
    }

    function isPinned(name: string): bool {
        return Settings.worldClocks.includes(name);
    }

    function toggle(name: string): void {
        Settings.toggleIn("worldClocks", name);
    }

    function zone(name: string): var {
        return root.zones.find(zone => zone.zone === name) ?? null;
    }

    // The moment `ms` as a zone's clock reads it, to format with Qt.
    function at(name: string, ms: double): date {
        const zone = root.zone(name);
        return zone ? Lib.wall(ms, zone.offset) : new Date(ms);
    }

    Component.onCompleted: root.ensure()

    Process {
        id: probe
        command: [Quickshell.shellPath("scripts/zones.sh")]
        stdout: StdioCollector {}
        onExited: function (code) {
            const read = Lib.parse(probe.stdout.text);
            root.readAt = Date.now();
            root.local = read.local;
            root.synced = read.synced;
            if (read.zones.length > 0)
                root.zones = read.zones;
        }
    }
}
