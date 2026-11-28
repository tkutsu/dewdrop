pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.src.core
import "../lib/Zones.js" as Lib

// The world the clock opens on: every time zone with its city's place and
// its offset right now (scripts/zones.sh), the cities pinned to it
// (Settings.worldClocks), and whether this machine's clock is synced.
//
// Read once when first asked, and again when the clock opens after an hour,
// so an offset that moved for daylight saving is right within the hour. A
// pinned city whose zone zone1970.tab does not list (GeoNames knows a few
// more) is asked after by name.
//
// The city list a typed name is looked up in (assets/map/cities.tsv, two
// megabytes) is read the first time anyone types one.
Singleton {
    id: root

    property var zones: []
    // Offsets for pinned zones outside the table, by name.
    property var extra: ({})
    property string local: ""
    // null until read, or when timedatectl cannot say.
    property var synced: null
    property double readAt: 0
    readonly property bool loaded: root.zones.length > 0

    readonly property var here: root.zones.find(zone => zone.zone === root.local) ?? null
    // The pinned cities, in the order they were pinned, each with its
    // zone's offset; one whose offset is not known yet waits for it.
    readonly property var pinned: Settings.worldClocks
        .map(saved => Lib.pin(saved, root.zones)).filter(Boolean)
        .map(place => Object.assign(place, { offset: root.offsetOf(place.zone) }))
        .filter(place => place.offset !== null)
    // Zones pinned but not read yet: asked for as soon as they appear.
    readonly property var missing: root.loaded ? Settings.worldClocks
        .map(saved => Lib.pin(saved, root.zones)).filter(Boolean)
        .map(place => place.zone).filter(zone => root.offsetOf(zone) === null && root.asked.indexOf(zone) < 0) : []
    property var asked: []
    // Later, not from inside the binding: reading marks them asked.
    onMissingChanged: if (root.missing.length > 0)
        Qt.callLater(root.read)

    property bool wantsCities: false
    readonly property var cities: root.wantsCities ? Lib.cities(cityFile.text()) : []

    function ensure(): void {
        if (Date.now() - root.readAt > 3600000)
            root.read();
    }

    function read(): void {
        if (probe.running)
            return;
        root.asked = [...root.asked, ...root.missing];
        const wanted = Settings.worldClocks.map(saved => Lib.pin(saved, root.zones)).filter(Boolean)
            .map(place => place.zone).filter(zone => !root.zones.some(z => z.zone === zone));
        probe.command = [Quickshell.shellPath("scripts/zones.sh"), ...new Set(wanted)];
        probe.running = true;
    }

    function offsetOf(name: string): var {
        const zone = root.zones.find(z => z.zone === name);
        return zone ? zone.offset : root.extra[name] ?? null;
    }

    function zone(name: string): var {
        return root.zones.find(zone => zone.zone === name) ?? null;
    }

    // The cities a typed name could mean, best first.
    function search(typed: string): var {
        root.wantsCities = true;
        return Lib.search(root.cities, typed, 5);
    }

    function isPinned(place: var): bool {
        return root.pinned.some(pin => Lib.same(pin, place));
    }

    // Pin a city, or unpin it when it is pinned.
    function toggle(place: var): void {
        const kept = Settings.worldClocks.filter(saved => {
            const pin = Lib.pin(saved, root.zones);
            return !pin || !Lib.same(pin, place);
        });
        if (kept.length === Settings.worldClocks.length)
            kept.push({ city: place.city, zone: place.zone, lat: place.lat, lon: place.lon });
        Settings.set("worldClocks", kept);
    }

    // The moment `ms` as a pinned city's clock reads it, to format with Qt.
    function at(place: var, ms: double): date {
        return Lib.wall(ms, place.offset ?? root.offsetOf(place.zone) ?? -new Date(ms).getTimezoneOffset());
    }

    Component.onCompleted: root.ensure()

    FileView {
        id: cityFile
        path: root.wantsCities ? Quickshell.shellPath("assets/map/cities.tsv") : ""
        blockLoading: true
        printErrors: false
    }

    Process {
        id: probe
        stdout: StdioCollector {}
        onExited: function (code) {
            const read = Lib.parse(probe.stdout.text);
            root.readAt = Date.now();
            root.local = read.local;
            root.synced = read.synced;
            root.extra = Object.assign({}, root.extra, read.extra);
            if (read.zones.length > 0)
                root.zones = read.zones;
            // A city pinned while this ran.
            if (root.missing.length > 0)
                Qt.callLater(root.read);
        }
    }
}
