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
    tooltipEnabled: !feedback.shown
    popup: DisplayPopup {}
    // Keep reduced brightness visible; full brightness can stay in the drawer.
    // Night mode too: display.sh writes full brightness before it clears the
    // night flag, and the module waits for that, so it leaves with the bulb lit.
    quiet: NightMode.brightness === 100 && !NightMode.on
    trimLeft: 2
    trimRight: 2

    // One slot for both bulbs, so the narrower dim one cannot resize the bar.
    // Switching lights the bulb where it stands (RollingGlyph.twins).
    RollingGlyph {
        Layout.fillHeight: true
        text: NightMode.icon
        kind: NightMode.icon
        alternates: [Theme.glyph.nightOn, Theme.glyph.nightOff]
        twins: alternates
        fontSize: Theme.glyphSize - 1
        nudge: -1
        // At this size the font puts the dim bulb's axis on a pixel's middle
        // and the lit one's on a pixel edge, so the dim bulb stood half a
        // pixel left of the lit one and of the dot under it.
        shifts: ({ [Theme.glyph.nightOn]: 0.5 })
    }

    actions: ({
            [Qt.RightButton]: () => NightMode.toggle()
        })

    scrolls: true
    Accessible.onScrollUpAction: scrollUp()
    Accessible.onScrollDownAction: scrollDown()
    onScrollUp: root.adjustBrightness(true)
    onScrollDown: root.adjustBrightness(false)

    function adjustBrightness(up: bool): void {
        NightMode.nudge(up);
        feedback.show();
    }

    LevelFeedback {
        id: feedback
        parent: root
        anchorItem: root
        held: root.pillDragging
        popup: BrightnessLevelPopup {}
    }
}
