import QtQuick
import QtQuick.Layouts
import qs.src.core
import qs.src.components
import qs.src.services

// custom/nightmode: left click opens the brightness popup, right click
// toggles the mode, scroll steps the backlight.
BarItem {
    id: root
    name: "Display"
    present: NightMode.present
    tooltip: NightMode.tooltip
    tooltipEnabled: !root.feedbackVisible
    popup: DisplayPopup {}
    // Keep reduced brightness visible; full brightness can stay in the drawer.
    quiet: NightMode.brightness === 100
    trimLeft: 2
    trimRight: 2

    // One slot for both bulbs, so the narrower dim one cannot resize the bar.
    // Switching rolls one bulb out and the other in.
    RollingGlyph {
        Layout.fillHeight: true
        text: NightMode.icon
        kind: NightMode.icon
        alternates: [Theme.glyph.nightOn, Theme.glyph.nightOff]
        fontSize: Theme.glyphSize - 1
        nudge: -1
    }

    actions: ({
            [Qt.RightButton]: () => NightMode.toggle()
        })

    scrolls: true
    Accessible.onScrollUpAction: scrollUp()
    Accessible.onScrollDownAction: scrollDown()
    onScrollUp: root.adjustBrightness(true)
    onScrollDown: root.adjustBrightness(false)

    property bool feedbackVisible: false

    // Extend the readout without closing and reopening its surface.
    function adjustBrightness(up: bool): void {
        NightMode.nudge(up);
        if (OpenPopup.owner === null && !root.pillDragging) {
            root.feedbackVisible = true;
            feedback.restart();
        }
    }

    Timer {
        id: feedback
        interval: 1200
        onTriggered: root.feedbackVisible = false
    }

    Connections {
        target: OpenPopup
        function onOwnerChanged(): void {
            if (OpenPopup.owner !== null) {
                root.feedbackVisible = false;
                feedback.stop();
            }
        }
    }

    HoverPopup {
        parent: root
        anchorItem: root
        open: root.feedbackVisible && root.visible && !root.pillDragging && !Tooltips.blocked
        popup: BrightnessLevelPopup {}
    }
}
