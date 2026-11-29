import QtQuick
import qs.src.core

// How far a pill has gone into the popover it turns into (Popup.morphs):
// 0 the pill, 1 gathered into a drop and partly sunk, 2 sunk out of the bar
// into the popover coming out under it. Bar.qml draws the pill's glass off
// it (Bar.morph). Opening, the pill goes first and the popover waits for it;
// closing, the popover goes back into the drop first and the pill waits for
// that before it takes the drop back and springs out to its width.
//
// A popover handed over from another one only fades (Popup.moves), leaving
// its pill in place. Reduce motion skips a direct opening's animation.
Item {
    id: root

    // The pill's popover is up.
    required property bool open
    property real value: 0
    // How much of its place in the row the pill keeps, 1 at rest: the pills
    // beyond it close the gap while it is gone. They come in as its drop
    // sinks, and are back out before the drop rises again.
    property real room: 1

    onOpenChanged: {
        gather.stop();
        release.stop();
        vacate.stop();
        refill.stop();
        if (root.open && OpenPopup.switched) {
            root.value = 0;
            root.room = 1;
            return;
        }
        if (Theme.reduceMotion) {
            root.value = root.open ? 2 : 0;
            root.room = root.open ? 0 : 1;
            return;
        }
        if (root.open) {
            gather.start();
            vacate.start();
            return;
        }
        if (root.value !== 0)
            release.start();
        if (root.room !== 1)
            refill.start();
    }

    SequentialAnimation {
        id: gather
        NumberAnimation { target: root; property: "value"; to: 1; duration: Theme.morphGatherMs; easing.type: Easing.InOutCubic }
        NumberAnimation { target: root; property: "value"; to: 2; duration: 90; easing.type: Easing.InQuad }
    }
    SequentialAnimation {
        id: release
        PauseAnimation { duration: Theme.morphCloseMs - 60 }
        NumberAnimation { target: root; property: "value"; to: 1; duration: 60; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "value"; to: 0; duration: 300; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
    }
    SequentialAnimation {
        id: vacate
        PauseAnimation { duration: Theme.morphGatherMs - 30 }
        NumberAnimation { target: root; property: "room"; to: 0; duration: Theme.foldMs; easing.type: Easing.InOutCubic }
    }
    // Over the time the popover takes going back into the drop.
    NumberAnimation {
        id: refill
        target: root
        property: "room"
        to: 1
        duration: Theme.morphCloseMs - 60
        easing.type: Easing.InOutCubic
    }
}
