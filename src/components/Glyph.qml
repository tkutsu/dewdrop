import QtQuick
import qs.src.core
import qs.src.services

// A BarText preset for Nerd Font icons: symbol font, optically centred, laid
// out on its ink, and unweighted (the icon fonts have a single weight, so
// Medium only blurs them).
//
// Or a drawing, when Theme.glyph holds a file rather than a codepoint (see
// Theme.panel), or a mark drawn in code, when it holds "wifi:<bars>" (see
// WifiMark), "volume:<level>" (see VolumeMark) or "search:" (see
// SearchMark); and any of them struck through, when it holds "slash:" and
// the face (Theme.slashed). Every caller passes whatever the table holds,
// so which a slot shows is decided there once rather than at each of them.
Item {
    id: root
    transform: ModuleIconScale { icon: root }

    property string text
    // Optional shared geometry for drawings whose parts differ only in opacity.
    property string layoutSource: ""
    property int fontSize: Theme.glyphSize
    // Optional visible extent, shared by font glyphs and artwork in a fixed slot.
    property int inkSize: 0
    property color color: Theme.fg
    property color inkColor: Theme.barInk(root, root.color, true)

    Behavior on inkColor {
        ColorAnimation { duration: Theme.fadeMs; easing.type: Easing.InOutQuad }
    }
    property real nudge: 0
    // Across, by face: how far a font glyph is drawn off its ink-centred
    // place, for a face whose axis the font puts off the pixel grid its
    // twin stands on (NightMode's dim bulb). The dot follows (footX).
    property var shifts: ({})
    // Degrees turned about the ink's own middle rather than the box's, so a
    // mark standing on a word's baseline spins in place. Font glyphs only.
    property real turn: 0
    // Turned about the middle of the ink's top instead: a bell swings from
    // its hanger.
    property bool turnsFromTop: false
    property bool tightWidth: true
    // A y in this item for the ink's foot to stand on, as a word's letters
    // stand on its baseline; NaN leaves the ink centred.
    property real inkBase: NaN
    // A drawing takes it as a Translate of its own rather than in its
    // Loader's y: the lift reads the Loader's size, and a y bound to it looped
    // whenever the Loader made its drawing (a popup made again, its icons
    // already measured).
    readonly property int _lift: isNaN(root.inkBase) ? 0
        : root.shownMark ? Math.round(root.inkBase - mark.restY - mark.height)
        : !root.shownDrawing ? Math.round(root.inkBase - label.restingInkBottom)
        : art.item ? Math.round(root.inkBase - art.restY - art.item.inkBottom) : 0

    // Every glyph this one can turn into. Each is laid out on its own ink,
    // which need not span what the next one's does, so an icon that changed
    // with its state changed width too and moved everything beside it. Given
    // the list, the glyph keeps the widest one's room whichever it shows,
    // and shows it in the middle.
    property var alternates: []
    readonly property bool slotted: inkSize > 0 || alternates.length > 0

    readonly property bool drawing: Theme.unslashed(text).startsWith("file:")
    // What is drawn under the slash, or without one.
    readonly property string face: Theme.unslashed(shown)
    readonly property bool struck: shown !== face
    readonly property bool fontCut: face.endsWith("#em")
    readonly property bool shownDrawing: face.startsWith("file:")
    readonly property bool shownMark: /^(wifi|volume|search):/.test(face)

    // What is on screen, which is `text` except while a drawing the bar has
    // never measured is being measured. Shown straight away, it came in at
    // its whole box and shrank onto its ink a frame later, a zoom and a jolt
    // of the pill the first time a drawing came on, such as the music
    // popup's shuffle. So the old picture stays until Ink has the new one's
    // size.
    property string shown

    // Off `text` itself rather than `drawing`: this runs from onTextChanged,
    // which can come before that binding has heard of the new text.
    function settle() {
        const face = Theme.unslashed(root.text);
        const source = root.layoutSource || face;
        if (!face.startsWith("file:") || Ink.extentOf(source) > 0)
            root.shown = root.text;
        else
            Ink.measureIcon(source, face.endsWith("#em") ? root.fontSize : Math.round(root.fontSize * Theme.iconSize / Theme.glyphSize));
    }

    onTextChanged: settle()
    onLayoutSourceChanged: settle()
    Component.onCompleted: settle()

    Connections {
        target: Ink
        enabled: root.shown !== root.text

        function onRevisionChanged() {
            root.settle();
        }
    }

    // A drawing is laid out on its ink too, like the font's glyphs, rather
    // than on the square box it is drawn in: the launcher's 12px magnifier
    // sat in 18px of box and stood three pixels further from its neighbours
    // than the glyphs between them stood from each other.
    readonly property real faceWidth: shownMark ? mark.width
        : !shownDrawing ? label.implicitWidth : tightWidth ? (art.item?.inkWidth ?? 0) : art.implicitWidth
    readonly property real inkWidth: struck ? Math.max(faceWidth, slashSide) : faceWidth
    implicitWidth: Math.max(inkWidth, rulers.implicitWidth)
    // Where a face narrower than its slash stands, so the slash spans the
    // glyph's width; a slot centres it by itself.
    readonly property int _inset: slotted ? 0 : Math.floor((inkWidth - faceWidth) / 2)
    implicitHeight: Theme.barHeight

    // Across, the middle of the ink's foot, where a dot under the icon
    // stands (BarItem's focus dot). A mark keeps the middle of its box: the
    // speaker's waves are part of what it says, not something beside it;
    // and so do the glyphs in Theme.dotUnderWhole.
    // A struck glyph ends on its slash, off to one side, so its dot stands
    // under the middle of the slash.
    readonly property real footX: struck ? slashCentre.x
        : shownMark ? mark.x + mark.width / 2
        : shownDrawing ? art.x + (art.item?.footX ?? 0)
        : label.x + (Theme.dotUnderWhole.includes(root.shown) ? label.inkCentre.x : label.footX)
    baselineOffset: label.baselineOffset


    TextMetrics {
        id: fontBounds
        text: root.inkSize > 0 && !root.shownDrawing ? root.face : ""
        font.family: Theme.glyphFont
        font.weight: Font.Normal
        font.pixelSize: root.fontSize
    }

    // The slash: as long as the face's ink is wide or tall, at 45° corner to
    // corner of that square about the ink's middle, its square ends just
    // inside the square's corners. As heavy as the font's own *_off strikes
    // (2 of Material's 24 units), with VolumeMark's gap clear of its upper
    // side. Sizes only here and the middle below, since where the face
    // stands depends on how wide the slash is.
    readonly property size faceInk: {
        if (shownMark)
            return Qt.size(mark.width, mark.height);
        if (shownDrawing)
            return art.item ? Qt.size(art.item.inkWidth, art.item.inkBottom - art.item.inkTop) : Qt.size(0, 0);
        const inked = label.inked;
        return inked ? Qt.size(inked.right - inked.left + 1, inked.bottom - inked.top + 1) : Qt.size(0, 0);
    }
    readonly property real slashSide: Math.max(faceInk.width, faceInk.height)
    readonly property real slashStroke: fontSize / 12
    readonly property real slashGap: fontSize * 3 / 40
    readonly property point slashCentre: shownMark ? Qt.point(mark.x + mark.width / 2, mark.y + mark.height / 2)
        : shownDrawing ? Qt.point(art.x + (art.item?.inkX ?? 0) + faceInk.width / 2,
            art.y + _lift + (art.item?.inkTop ?? 0) + faceInk.height / 2)
        : Qt.point(label.x + label.inkCentre.x, label.inkCentre.y)

    // How far the slash has drawn across, 0 to 1. Striking the face on show,
    // or lifting the slash off it, draws it in from the upper left or back
    // there, as SF Symbols' slash draws on (Theme.slashMs); a new face
    // comes with its slash already there or gone, as a different icon would.
    property real strike: 0
    property string _strikeFace: ""
    property bool _drawsStrike: false
    Behavior on strike {
        enabled: root._drawsStrike
        NumberAnimation {
            duration: Theme.slashMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeInOut
        }
    }

    // How far a new face has melted out of the old one, 0 to 1: the two are
    // drawn as one solid shape (GlyphMelt) where the glyph stands, for a pair
    // that melts (Theme.melts) in a slot with room for both. Turned back on
    // its way, it carries on from the shape it has.
    property real melt: 1
    // Never melts: the old face in a melt, which changes when it turns back.
    property bool still: false
    property string meltFrom: ""
    property string _was: ""
    readonly property bool melting: melt < 1
    onMeltingChanged: pour.setSource(root.melting ? Qt.resolvedUrl("GlyphMelt.qml") : "", { glyph: root })

    function _pour(): void {
        pouring.stop();
        if (!root.still && root.slotted && root.visible && Theme.melts(root._was, root.shown)) {
            const back = root.melting && root.meltFrom === root.shown;
            root.meltFrom = root._was;
            root.melt = back ? 1 - root.melt : 0;
            pouring.start();
        } else {
            root.melt = 1;
        }
        root._was = root.shown;
    }

    SpringAnimation {
        id: pouring
        target: root
        property: "melt"
        to: 1
        spring: Theme.smooth.spring
        damping: Theme.smooth.damping
        epsilon: 0.002
    }

    // Off `shown` itself: `face` has not heard of it yet when this runs.
    onShownChanged: {
        root._pour();
        const face = Theme.strikeFace(root.shown);
        root._drawsStrike = face === root._strikeFace && root.visible;
        root._strikeFace = face;
        root.strike = root.shown.startsWith("slash:") ? 1 : 0;
    }

    // Everything on show is drawn in solid ink and faded as one, so the
    // slash can lie over the face without the two adding up where they
    // cross. Padded past the glyph on every side, since the layer the slash
    // is drawn in keeps only what is inside it: the slash still drawing back
    // off a face that has already given its room back, ink hanging past the
    // box.
    readonly property alias canvas: canvas
    readonly property color _solid: Qt.rgba(inkColor.r, inkColor.g, inkColor.b, 1)
    Item {
        id: canvas
        readonly property int pad: Math.ceil(root.slashSide / 2) + 2
        x: -pad
        y: -pad
        width: root.width + 2 * pad
        height: root.height + 2 * pad
        opacity: root.inkColor.a

        layer.enabled: root.strike > 0 && root.slashSide > 0
        layer.smooth: true
        layer.effect: ShaderEffect {
            readonly property point span: Qt.point(width, height)
            readonly property real half: root.slashStroke * Math.SQRT1_2 / 2
            readonly property point start: Qt.point(canvas.pad + root.slashCentre.x - root.slashSide / 2 + half,
                canvas.pad + root.slashCentre.y - root.slashSide / 2 + half)
            readonly property real reach: (root.slashSide - 2 * half) * Math.SQRT2 * root.strike
            readonly property real stroke: root.slashStroke
            readonly property real gap: root.slashGap
            readonly property color ink: root._solid
            fragmentShader: Qt.resolvedUrl("../../assets/shaders/slash.frag.qsb")
        }

        Item {
            x: canvas.pad
            y: canvas.pad
            width: root.width
            height: root.height

            BarText {
                id: label
                visible: !root.shownDrawing && !root.shownMark
                x: (root.slotted ? Math.floor((root.width - width) / 2) : root._inset) + (root.shifts[root.face] ?? 0)
                width: implicitWidth
                height: parent.height
                text: root.shownDrawing || root.shownMark ? "" : root.face
                family: Theme.glyphFont
                weight: Font.Normal
                opticalCentre: true
                tightWidth: root.tightWidth
                fontSize: {
                    const bounds = fontBounds.tightBoundingRect;
                    const extent = Math.max(bounds.width, bounds.height);
                    return root.inkSize > 0 && extent > 0
                        ? Math.max(1, Math.round(root.fontSize * root.inkSize / extent)) : root.fontSize;
                }
                color: root.color
                inkColor: root._solid
                nudge: root.nudge + root._lift
                transform: Rotation {
                    origin.x: label.inkCentre.x
                    origin.y: label.inkCentre.y - (root.turnsFromTop ? root.faceInk.height / 2 : 0)
                    angle: root.turn
                }
            }

            // Scaled with the font size it stands in for, so a popup's smaller
            // glyphs get smaller drawings. An SVG cannot take the colour, but
            // every colour a glyph is given is white at some alpha, so the
            // alpha is what carries over, on the canvas.
            Loader {
                id: art
                active: root.shownDrawing
                x: root.slotted
                    ? Math.floor((root.width - (item?.inkWidth ?? 0)) / 2) - (item?.inkX ?? 0)
                    : root._inset + (root.tightWidth ? -(item?.inkX ?? 0) : 0)
                readonly property int restY: Math.floor((root.height - height) / 2)

                y: restY + root.nudge

                sourceComponent: FittedIcon {
                    transform: Translate { y: root._lift }
                    source: root.shownDrawing ? root.face : ""
                    layoutSource: root.layoutSource || source
                    // A visible target overrides source margins; otherwise keep the usual sizing.
                    size: {
                        if (root.inkSize > 0) {
                            const span = Ink.spanOf(layoutSource);
                            const extent = Math.max(Ink.extentOf(layoutSource), span ? span.right - span.left : 0);
                            if (extent > 0)
                                return Math.max(1, Math.round(root.inkSize / extent));
                        }
                        return root.fontCut ? root.fontSize : Math.round(root.fontSize * Theme.iconSize / Theme.glyphSize);
                    }
                    box: size
                    ink: root.inkSize > 0 ? 0 : Theme.glyphInk
                    fitsInk: !root.fontCut
                }
            }

            // A mark's box is its ink, and every state of it has the same box,
            // so nothing needs measuring.
            Loader {
                id: mark
                active: root.shownMark
                x: root.slotted ? Math.floor((root.width - width) / 2) : root._inset
                readonly property int restY: Math.floor((root.height - height) / 2)

                y: restY + root.nudge + root._lift
                sourceComponent: root.face.startsWith("volume:") ? volumeMark
                    : root.face.startsWith("search:") ? searchMark : wifiMark
            }
        }
    }

    Loader {
        id: pour
    }

    // The mark on show, for a caller that animates it (SearchMark.bead).
    readonly property Item markItem: mark.item

    // At the height a drawing's ink comes to at this font size, so it stands
    // as tall as the SVG it replaced.
    Component {
        id: wifiMark

        WifiMark {
            bars: root.face === "wifi:off" ? -1 : Number(root.face.slice(5))
            size: root.inkSize > 0 ? root.inkSize
                : Math.round(root.fontSize * Theme.iconSize / Theme.glyphSize * Theme.glyphInk)
            color: root._solid
        }
    }

    // As tall as the font's speaker it took over from: 1496 units of the
    // em's 2048.
    Component {
        id: volumeMark

        VolumeMark {
            level: Number(root.face.slice(7))
            size: root.inkSize > 0 ? root.inkSize : Math.round(root.fontSize * 1496 / 2048)
            color: root._solid
        }
    }

    // At the Wi-Fi mark's height: 13px on the bar, about where the drawing
    // it replaced came out once fitted to its ink.
    Component {
        id: searchMark

        SearchMark {
            size: root.inkSize > 0 ? root.inkSize
                : Math.round(root.fontSize * Theme.iconSize / Theme.glyphSize * Theme.glyphInk)
            color: root._solid
        }
    }

    // After the glyph and its drawing, which are what is on show.
    Loader {
        id: rulers
        active: root.alternates.length > 0

        sourceComponent: GlyphRulers {
            glyphs: root.alternates
            fontSize: root.fontSize
            tightWidth: root.tightWidth
        }
    }
}
