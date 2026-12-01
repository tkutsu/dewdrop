import QtQuick
import qs.src.core
import qs.src.components

// The small level readout under a module while its wheel turns: up on a
// notch, gone 1.2 s after the last one, and put away when a popup opens.
// `show()` again keeps the same surface up rather than reopening it.
HoverPopup {
    id: root

    property bool shown: false
    // Whatever else keeps it down, such as the pill being dragged.
    property bool held: false

    function show(): void {
        if (OpenPopup.owner !== null || root.held)
            return;
        root.shown = true;
        hide.restart();
    }

    open: root.shown && root.anchorItem.visible && !root.held && !Tooltips.blocked

    Timer {
        id: hide
        interval: 1200
        onTriggered: root.shown = false
    }

    Connections {
        target: OpenPopup
        function onOwnerChanged(): void {
            if (OpenPopup.owner !== null) {
                root.shown = false;
                hide.stop();
            }
        }
    }
}
