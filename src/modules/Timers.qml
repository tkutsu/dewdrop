import QtQuick
import QtQuick.Layouts
import qs.src.core
import qs.src.components
import qs.src.services as Services

// No slot while idle, like the media notes; active central timers or alarms
// open into their side pill. One of these for each kind (`side`). It has no
// popover: the whole list is the clock's.
BarItem {
    id: root

    // Services.Timers.timerSide or alarmSide.
    property Services.TimerSide side: Services.Timers.timerSide
    readonly property string restingGlyph: root.side.alarms ? Theme.glyph.alarm : Theme.glyph.timer

    name: root.side.alarms ? "Alarms" : "Timers"
    settingsKey: "countdown"
    quiet: !root.side.loaded
    tooltip: root.side.tooltip()

    property bool expanded: false
    property bool collapsed: false
    property real handoffProgress: 1
    property real handoffOffset: 0
    // The side pill is drawing its last icon back into this slot. It lands
    // here, with the glyph it left with, before an empty slot folds away.
    property bool landing: false
    property string landingGlyph: ""
    signal expandRequested()
    popupButton: Qt.NoButton
    actions: ({ [Qt.LeftButton]: () => root.expandRequested() })
    handedOver: root.handoffProgress < 1
    implicitWidth: Math.round(_fullWidth * _fold * root.handoffProgress)
    readonly property bool wantsExpansion: root.side.loaded && root.pill?.side === Pill.Side.Centre
    readonly property int activeCount: root.side.activeCount
    readonly property Item icon: timerIcon

    // The side pill carries the same indicator once its icon leaves this slot.
    BadgedGlyph {
        id: timerIcon
        Layout.fillHeight: true
        glyph: root.side.loaded ? root.side.glyph
            : (root.landing || root.stowed) && root.landingGlyph ? root.landingGlyph : root.restingGlyph
        alternates: root.side.glyphs
        badge: root.activeCount > 0 && Settings.badgeStyle("countdown") !== "hide" ? String(root.activeCount) : ""
        underdot: Settings.badgeStyle("countdown") === "underdot"
        opacity: root.expanded ? 0 : root.handoffProgress
        transform: [
            ModuleIconScale { icon: timerIcon },
            Translate { x: root.handoffOffset }
        ]
    }
}
