pragma Singleton

import QtQuick
import Quickshell
import qs.src.core
import "../lib/ModulePlaces.js" as Places

// Which pill each ordered module sits in, and in what order, saved as
// settings.json's modulePlaces: dragging a module within or between the pills
// writes it. A hidden module keeps its slot.
Singleton {
    id: root

    readonly property var fixedCentre: Places.fixedCentre
    // The modules a drag may carry between the pills.
    readonly property var movable: Places.keys.filter(key => !Places.fixedCentre.includes(key))
    readonly property var places: Places.normalise(Settings.modulePlaces)
    readonly property var centre: root.places.centre
    readonly property var right: root.places.right

    // Whether the drop changed anything; only a change is saved.
    function move(key: string, pill: string, beforeKey: var, visibleKeys: var): bool {
        const next = Places.move(root.places, key, pill, beforeKey, visibleKeys);
        if (JSON.stringify(next) === JSON.stringify(root.places))
            return false;
        Settings.set("modulePlaces", { centre: next.centre, right: next.right });
        return true;
    }
}
