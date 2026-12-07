import QtQuick
import qs.src.core
import qs.src.services

// One text primitive for the whole bar, carrying the vertical nudge that puts
// each glyph on a shared optical baseline. It used to carry style.css's 1px
// drop shadow too; that went with the move to the system's own idiom, where a
// label is never shadowed and the material under it is what earns its
// contrast.
//
// Everything it reports is rounded to a whole pixel. A fractional width here
// pushes every module to its right onto a half pixel, and a glyph drawn on a
// half pixel is a blurred glyph.
Item {
    id: root

    property alias text: metrics.text
    property int fontSize: Theme.textSize
    property string family: Theme.bodyFont
    property int weight: Theme.bodyWeight
    property color color: Theme.fg
    property color inkColor: Theme.barInk(root, root.color)

    Behavior on inkColor {
        ColorAnimation { duration: Theme.fadeMs; easing.type: Easing.InOutQuad }
    }

    // config.jsonc nudged every icon with a hand-picked Pango `rise` because the
    // Material Design glyphs sit high in a font box sized for Latin text. QML
    // has no `rise`, so instead measure the glyph's ink and centre that. Same
    // intent, no magic number per icon, and it survives a font or size change.
    property bool opticalCentre: false
    property real nudge: 0

    // Measure the ink rather than the advance width. Nerd Font icons carry wildly
    // different side bearings, so laying them out by advance leaves invisible
    // padding that varies per icon — which is why the gaps between modules never
    // looked even. A rolling number trims only its two outside edges so the
    // spacing between its character columns stays unchanged.
    property bool tightWidth: false
    property bool trimLeft: tightWidth
    property bool trimRight: tightWidth

    // Where the ink really is. The font's tightBoundingRect is the outline's
    // box; the rasteriser then hints the strokes onto whole rows and columns,
    // and at bar sizes the pixels land a row or two from where the outline
    // said — which is why a row of glyphs each centred on its own metrics
    // still stepped up and down by a pixel. So the glyph is drawn and scanned
    // once (services/Ink.qml), and from then on it is placed by what the scan
    // found. Until the scan comes back it sits where the metrics put it,
    // which is within a pixel or two, so nothing jumps on load.
    //
    // Only for what is centred or measured on ink; text laid out on its
    // advance and cap height is left to the metrics, which are what a run of
    // text should be laid out on.
    readonly property bool probed: opticalCentre || trimLeft || trimRight
    readonly property string inkKey: Ink.keyOf(root.family, root.weight, root.fontSize, shown.text)
    readonly property var inked: probed ? Ink.boundsOf(inkKey) : null

    // Asked once per glyph the first time it shows anywhere; every other copy
    // reads the answer.
    readonly property bool _unmeasured: probed && inked === null && shown.text !== "" && visible
    on_UnmeasuredChanged: if (_unmeasured)
        Ink.measureGlyph(root.family, root.weight, root.fontSize, shown.text)
    Component.onCompleted: if (_unmeasured)
        Ink.measureGlyph(root.family, root.weight, root.fontSize, shown.text)

    // Room around the drawn text for ink that hangs outside the advance box —
    // a Nerd Font glyph with a negative side bearing, a descender past the
    // line box. Given to the Text as padding and taken back off its position,
    // so the ink lands exactly where it did before. The same padding Ink
    // measured with, so its rows and columns are this Text's.
    readonly property int inkPad: Ink.glyphPad

    // A ceiling, for the one kind of text on the bar that does not come from
    // the bar: a song title, which can be any length and arrives at whatever
    // one someone else chose. Past it the line elides instead of pushing its
    // neighbours along every time the track changes. 0 is no ceiling.
    property int maxWidth: 0

    readonly property int _inkLeft: inked ? inked.left - inkPad : _ink.width > 0 ? Math.round(_ink.x) : 0
    readonly property int _inkWidth: inked ? inked.right - inked.left + 1 : _ink.width > 0 ? Math.ceil(_ink.width) : Math.ceil(shown.advanceWidth)
    implicitWidth: Math.max(0, (trimRight ? _inkLeft + _inkWidth : Math.ceil(shown.advanceWidth)) - (trimLeft ? _inkLeft : 0))
    implicitHeight: Theme.barHeight
    baselineOffset: _y + fm.ascent

    TextMetrics {
        id: metrics
        font.family: root.family
        font.pixelSize: root.fontSize
        font.weight: root.weight
        // Tabular figures everywhere on the bar, so nothing that counts —
        // the clock, a timer, a song's position — changes width as it does.
        font.features: Theme.figures
        elide: root.maxWidth > 0 ? Text.ElideRight : Text.ElideNone
        elideWidth: root.maxWidth
    }

    // What is actually drawn, measured in its own right: an elided string is
    // shorter than the one it was cut from, and reserving the full ceiling for
    // it would leave a gap the width of everything that got cut.
    TextMetrics {
        id: shown
        font: metrics.font
        text: root.maxWidth > 0 ? metrics.elidedText : metrics.text
    }

    FontMetrics {
        id: fm
        font: metrics.font
    }

    readonly property rect _ink: metrics.tightBoundingRect
    readonly property real _x: root.trimLeft ? -root._inkLeft : 0
    // Both branches centre on ink rather than on the font box, which is what
    // the Pango `rise` values in config.jsonc were approximating by hand. Text
    // uses the cap height so a string does not hop about as its letters change;
    // glyphs measure their own ink, because a Material Design icon can sit
    // anywhere inside a font box sized for Latin text.
    // Where the text's top goes before the nudge.
    readonly property real _rest: {
        // Measured: put the ink's first row where a box of its height sits
        // centred in ours. Ceil rather than round, so an even ink in an odd
        // slab always lands the same half-pixel low rather than sometimes
        // high — one rule for the whole row, which is what makes it a row.
        if (root.opticalCentre && inked)
            return Math.ceil((root.height - (inked.bottom - inked.top + 1)) / 2) - inked.top + inkPad;
        return root.opticalCentre && _ink.height > 0
            // tightBoundingRect is relative to the baseline, which a Text item
            // puts at `ascent` below its own top — hence the shift back out.
            ? (root.height - _ink.height) / 2 - fm.ascent - _ink.y
            : (root.height + fm.capitalHeight) / 2 - fm.ascent;
    }
    readonly property real _y: root.opticalCentre && inked ? root._rest + root.nudge : Math.round(root._rest + root.nudge)

    // The edge under the ink's last row, before the nudge: what a caller
    // lining the ink up on something else nudges from.
    readonly property real restingInkBottom: inked ? root._rest - inkPad + inked.bottom + 1 : root._rest + fm.ascent + _ink.y + _ink.height

    // The middle of the ink as drawn, for a mark turning on the spot.
    readonly property point inkCentre: inked
        ? Qt.point(root._x - inkPad + (inked.left + inked.right + 1) / 2, root._y - inkPad + (inked.top + inked.bottom + 1) / 2)
        : Qt.point(root.width / 2, root.height / 2)

    // Across, the middle of the ink's foot (Ink): where a dot under it stands.
    readonly property real footX: inked
        ? root._x - inkPad + (inked.foot ?? (inked.left + inked.right + 1) / 2)
        : inkCentre.x

    // Spoken by what owns it: a bar module through ClickArea.shows, a
    // glyph or a count through its own name.
    Text {
        id: drawn
        Accessible.ignored: true

        x: root._x - root.inkPad
        y: root._y - root.inkPad
        padding: root.inkPad
        // A track or window title is whatever its app says it is.
        textFormat: Text.PlainText
        text: shown.text
        font: metrics.font
        color: root.inkColor
    }
}
