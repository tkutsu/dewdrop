import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import qs.src.core

// A module's icon with a count on its corner, or a small dot under it.
Item {
    id: root
    transform: ModuleIconScale { icon: root }

    property string glyph
    property int glyphSize: Theme.glyphSize
    // Every glyph the icon can turn into, which it keeps room for (Glyph.alternates).
    property alias alternates: icon.alternates
    property string badge: ""
    property bool underdot: false
    // Passed through for the handful of glyphs whose ink box misreports.
    property real nudge: 0
    // What the icon says, for one that rolls from face to face
    // (RollingGlyph.kind); empty, it swaps in place.
    property string kind: ""

    readonly property bool badged: badge !== ""

    // The icon's width, badge or no badge: the badge floats in the gap to the
    // next module instead of pushing it along, so every icon on the bar sits the
    // same distance from the next one whether it is counting something or not.
    implicitWidth: icon.implicitWidth
    implicitHeight: Theme.barHeight

    RollingGlyph {
        id: icon
        height: root.height
        text: root.glyph
        kind: root.kind
        animate: root.kind !== ""
        fontSize: root.glyphSize
        nudge: root.nudge
        layer.enabled: root.underdot && root.badged
        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            maskEnabled: true
            maskInverted: true
            maskSource: hole
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }
    }

    // A count turning up from nothing springs in, once: something is here
    // that was not. The next one along only rolls its figure (Badge), and
    // the first answers after a start come in still, or every badge on the
    // bar would pop at once on a restart. Not gated on being seen: a module
    // that waits in the drawer at nought unfolds in the same moment, and the
    // badge springs in as it does.
    property bool _settled: false
    Timer {
        interval: 3000
        running: true
        onTriggered: root._settled = true
    }
    onBadgedChanged: if (badged && _settled && !Theme.reduceMotion)
        arrival.restart()

    NumberAnimation {
        id: arrival
        target: count
        property: "scale"
        from: 0
        to: 1
        duration: 420
        easing.type: Easing.OutBack
        easing.overshoot: 2.2
    }

    Badge {
        id: count

        visible: root.badged
        text: root.badge
        dot: root.underdot
        dotSize: Theme.focusDotSize
        // Sample the icon's box, centred vertically, rather than the pill.
        fill: Theme.badgeBg(icon, Qt.rect(0, Math.floor((icon.height - root.glyphSize) / 2) + root.nudge, icon.width, root.glyphSize))
        // Overlapping the icon's right edge by half the badge keeps the icon
        // recognisable underneath and stops a wide pill from swallowing it.
        // A two-digit capsule grows rightwards into the gap, so it steps back
        // 2px further than a single digit's 1px to keep from crowding the
        // next icon.
        // Off the ink's right edge, which in a slot kept for a wider icon
        // stands in from the box's.
        x: root.underdot ? (icon.implicitWidth - width) / 2
            : Math.round(Math.floor((icon.implicitWidth + icon.inkWidth) / 2) - Theme.badgeSize / 2)
                + (root.badge.length > 1 ? -3 : -1)
        // A fixed line rather than the icon's own top, so every badge on the
        // bar sits at the same height whatever size its icon is — measured
        // from the top of the pill, since this box reaches up into the margin
        // the pill claims, and raised from there onto the pill's edge.
        y: root.underdot ? Math.round(Theme.pillTop(root.height) + Theme.focusDotLine - height / 2)
            : Math.round(Theme.pillTop(root.height) + Theme.badgeLine - Theme.badgeRise - Theme.badgeSize / 2)
    }

    // Match the left pill's clearance around the dot.
    Item {
        id: hole
        width: root.width
        height: root.height
        visible: false
        layer.enabled: root.underdot && root.badged

        Rectangle {
            width: count.width + Theme.focusDotClearance * 2
            height: width
            radius: width / 2
            x: count.x + count.width / 2 - width / 2
            y: count.y + count.height / 2 - height / 2
        }
    }
}
