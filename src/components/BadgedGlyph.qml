import QtQuick
import QtQuick.Layouts
import qs.src.core

// A module's icon with a count on its corner, or a dot in its place.
Item {
    id: root
    transform: ModuleIconScale { icon: root }

    property string glyph
    property int glyphSize: Theme.glyphSize
    // Every glyph the icon can turn into, which it keeps room for (Glyph.alternates).
    property alias alternates: icon.alternates
    // Faces that dissolve into each other rather than roll (RollingGlyph.twins).
    property alias twins: icon.twins
    // The icon turned under the badge, which stands still (Glyph.turn).
    property alias turn: icon.turn
    property alias turnsFromTop: icon.turnsFromTop
    property string badge: ""
    property bool dot: false
    // Passed through for the handful of glyphs whose ink box misreports.
    property real nudge: 0
    // What the icon says, for one that rolls from face to face
    // (RollingGlyph.kind); empty, it swaps in place.
    property string kind: ""

    // Room either side of the slot for ink that leaves it for a moment (the
    // bell's waves, and its swing), drawn into the gap rather than kept
    // open on the bar for good, and not cut off at the slot's edge.
    property int overhang: 0

    readonly property bool badged: badge !== ""

    // The icon's width, badge or no badge: the badge floats in the gap to the
    // next module instead of pushing it along, so every icon on the bar sits the
    // same distance from the next one whether it is counting something or not.
    implicitWidth: icon.implicitWidth
    implicitHeight: Theme.barHeight
    readonly property real footX: icon.x + icon.footX
    // The icon rolling, or its count shrinking out: a module going quiet
    // as its count reaches nought lets the count go first (BarItem).
    readonly property bool changing: icon.changing || count.leaving

    RollingGlyph {
        id: icon
        x: -root.overhang
        width: implicitWidth + 2 * root.overhang
        height: root.height
        text: root.glyph
        kind: root.kind
        animate: root.kind !== ""
        fontSize: root.glyphSize
        nudge: root.nudge
        layer.enabled: root.cutting
        layer.effect: CutOut {
            maskSource: hole
        }
    }

    // A count turning up from nothing springs in, and one going away
    // shrinks out (Badge.shown). Not gated on being seen: a module that
    // waits in the drawer at nought unfolds in the same moment, and the
    // badge springs in as it does. The last count stays on the disc while
    // it goes.
    property string _lastBadge: badge
    onBadgeChanged: if (badge !== "")
        _lastBadge = badge

    Badge {
        id: count

        shown: root.badged
        text: root._lastBadge
        dot: root.dot
        // The pill shows through the gap cut for it below.
        clear: true
        // Overlapping the icon's right edge by half the badge keeps the icon
        // recognisable underneath and stops a wide pill from swallowing it.
        // A two-digit capsule grows rightwards into the gap, so it steps back
        // 2px to keep from crowding the next icon.
        // Off the ink's right edge, which in a slot kept for a wider icon
        // stands in from the box's.
        // A dot sits in the count's disc, at its middle and foot, as the
        // workspace group dot does; one opening into its count moves from
        // the one place to the other as it grows, and its figure waits
        // where the count will rest (Badge.settle).
        x: root._discLeft + (1 - morph) * (Theme.badgeDotInset - (width - Theme.badgeDotSize) / 2) + morph * (root._countLeft - root._discLeft)
        y: root._discTop + (1 - morph) * (Theme.badgeSize - height - Theme.badgeDotLift)
        settle: Qt.point(root._countLeft - x, root._discTop - y)
    }
    // Held where it stood while a face that only flashes by is on show and
    // going (the bell ringing, whose waves widen its ink), so the count
    // does not step aside and back. Read as the hold begins, before the
    // icon has taken the new face.
    property bool holdBadge: false
    property real _heldInk: 0
    onHoldBadgeChanged: if (holdBadge)
        _heldInk = icon.inkWidth
    readonly property real _badgeInk: holdBadge ? _heldInk : icon.inkWidth
    readonly property int _discLeft: Math.round(Math.floor((icon.implicitWidth + _badgeInk) / 2) - Theme.badgeSize / 2)
    readonly property int _countLeft: _discLeft + (_lastBadge.length > 1 ? -2 : 0)
    // A fixed line rather than the icon's own top, so every badge on the
    // bar sits at the same height whatever size its icon is — measured
    // from the top of the pill, since this box reaches up into the margin
    // the pill claims, and raised from there onto the pill's edge.
    readonly property int _discTop: Math.round(Theme.pillTop(root.height) + Theme.badgeLine - Theme.badgeRise - Theme.badgeSize / 2)

    // Cut a gap out of the icon round the dot, as the workspace group dot
    // does, and the count's disc itself out of it, so the figure stands on
    // the pill. The dot's clearance closes as it opens into the count: the
    // count's gap is its disc exactly, as the opaque disc covered it.
    readonly property bool cutting: count.visible

    // As big as the icon and where it is, since it is the icon's mask.
    Item {
        id: hole
        x: icon.x
        width: icon.width
        height: root.height
        visible: false
        layer.enabled: root.cutting

        DotCut {
            around: Qt.rect(count.x - hole.x, count.y, count.width, count.height)
            grow: count.grow
            clearance: Theme.focusDotClearance * Math.max(0, 1 - count.morph)
        }
    }
}
