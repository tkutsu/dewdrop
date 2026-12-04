import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import qs.src.core
import qs.src.components
import qs.src.services

// The bell: whether notifications are waiting, and the way into them. Its
// popup is the notification centre.
BarItem {
    id: root
    name: "Notifications"

    tooltip: Notifications.tooltip
    popup: NotificationsPopup {}
    property bool noticeMerging: false
    property bool handingOff: false
    property real handoffProgress: 1
    property real handoffX: 0
    folds: !handingOff
    foldDuration: handingOff ? 0 : Theme.foldMs
    implicitWidth: Math.round(_fullWidth * _fold * handoffProgress + _dither)
    // An empty bell goes in the drawer unless its popup is open. A notice
    // belongs to the bell only after its bead has crossed into its neighbour.
    readonly property int mergingCount: noticeMerging && Notifications.list.includes(Notifications.latest) ? 1 : 0
    // Under Do Not Disturb the sleeping bell stays out, so it is plain that
    // arrivals are being held, as a Focus shows in the menu bar.
    quiet: Notifications.waiting <= mergingCount && !root.popupOpen && !Notifications.doNotDisturb

    // The count going up is a notice folding in, or one held under Do Not
    // Disturb: the first rings the bell once, a swing from its hanger with
    // its ringing face showing; the second is quiet. Not at start, when the
    // count comes back from before.
    property bool ringing: false
    property int _waited: Notifications.waiting
    property bool _armed: false
    Timer {
        interval: 1000
        running: true
        onTriggered: root._armed = true
    }
    Connections {
        target: Notifications

        function onWaitingChanged(): void {
            if (root._armed && Notifications.waiting > root._waited && !Notifications.doNotDisturb && root.visible) {
                root.ringing = true;
                ring.restart();
                swing.restart();
            }
            root._waited = Notifications.waiting;
        }
    }
    Timer {
        id: ring
        interval: 900
        onTriggered: root.ringing = false
    }
    // Out to one side and back, each way shorter, the way a struck bell
    // settles; under a second, and once per arrival.
    SequentialAnimation {
        id: swing
        NumberAnimation { target: bellGlyph; property: "turn"; to: 16; duration: 90; easing.type: Easing.OutSine }
        NumberAnimation { target: bellGlyph; property: "turn"; to: -12; duration: 150; easing.type: Easing.InOutSine }
        NumberAnimation { target: bellGlyph; property: "turn"; to: 7; duration: 140; easing.type: Easing.InOutSine }
        NumberAnimation { target: bellGlyph; property: "turn"; to: -3; duration: 130; easing.type: Easing.InOutSine }
        NumberAnimation { target: bellGlyph; property: "turn"; to: 0; duration: 120; easing.type: Easing.InOutSine }
    }

    BadgedGlyph {
        id: bellGlyph
        Layout.fillHeight: true
        opacity: root.handoffProgress
        transform: [
            ModuleIconScale { icon: bellGlyph },
            Translate { x: root.handoffX }
        ]
        glyph: Notifications.doNotDisturb ? Theme.glyph.notifSleep : root.ringing ? Theme.glyph.notifRing : Notifications.icon
        kind: Notifications.doNotDisturb ? "asleep" : root.ringing ? "ringing" : "bell"
        twins: ["bell", "ringing", "asleep"]
        // The ringing bell's waves, and its swing, reach into the gaps
        // either side for that moment rather than widening the module for
        // good; the count stays put through the ring.
        alternates: [Notifications.icon, Theme.glyph.notifSleep]
        overhang: 5
        turnsFromTop: true
        holdBadge: root.ringing || bellGlyph.changing
        badge: Settings.badgeShown("bell") ? Notifications.label : ""
        dot: Settings.badgeDot(root.containsMouse)
    }

    // The centre asked for from elsewhere: the notice beside the clock, or
    // `qs ipc call notifications toggle|latest`. One bell per bar, so the one
    // on the focused screen answers.
    Connections {
        target: Notifications

        function onCentreRequested(toggle: bool): void {
            if (root.QsWindow.window?.screen?.name !== Hyprland.focusedMonitor?.name)
                return;
            if (toggle)
                root.togglePopup();
            else
                OpenPopup.set(root);
        }
    }

    // Left is the popup (BarItem.popupButton), and right clears everything.
    // Middle pins the bell (BarItem.pinKey).
    actions: ({
            [Qt.RightButton]: () => {
                Notifications.clearAll();
                if (Notifications.count === 0)
                    OpenPopup.close(root);
            }
        })
}
