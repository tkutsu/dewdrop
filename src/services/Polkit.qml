pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Polkit
import qs.src.core

// The session's polkit agent: whatever asks for a password to act as an
// administrator (pkexec, a package manager, mounting a disk) asks here, and
// modules/AuthDialog.qml is the window it asks in, loaded by shell.qml while
// a request is up.
//
// One agent per session, so another one already running (polkit-kde, lxpolkit)
// keeps the job and this stays unregistered: nothing shows, nothing breaks.
// None at all while Settings leaves the job to another. Whenever Settings looks
// and finds no other, an unregistered agent starts afresh to take the job.
// Requests that arrive while one is up wait their turn.
Singleton {
    id: root

    // The request being answered, or null.
    readonly property AuthFlow flow: agent.item?.flow ?? null
    readonly property bool shown: agent.item?.isActive ?? false
    readonly property bool registered: agent.item?.isRegistered ?? false

    LazyLoader {
        id: agent

        active: Settings.polkitEnabled

        PolkitAgent {}
    }
    Connections {
        target: Rivals

        function onLooked() {
            if (Rivals.polkit === "" && agent.active && !root.registered) {
                agent.active = false;
                agent.active = Qt.binding(() => Settings.polkitEnabled);
            }
        }
    }
}
