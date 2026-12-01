import QtQuick
import Quickshell.Widgets
import qs.src.core
import qs.src.services

// Fit artwork to its visible ink and expose the measured dimensions.

Item {
    id: root

    property alias source: image.source
    property alias status: image.status
    // Fading variants share one reference so opacity never changes their geometry.
    property string layoutSource: image.source
    // How large the artwork is asked to be drawn...
    property int size: Theme.iconSize
    // ...and how much room the item takes, which stays put so a row of icons
    // keeps its rhythm even when one of them is drawn smaller than the rest.
    property int box: Theme.iconSize

    // How tall an icon's ink should come out, as a fraction of that. Set it and
    // the size above becomes a ceiling rather than the answer: an icon carrying
    // less headroom than the theme's convention is drawn smaller so it stands
    // the same height as everything beside it. Zero turns the whole thing off.
    property real ink: 0
    // Off for artwork already drawn at its size (a cut from the icon font):
    // the ink is still measured for layout, but never resizes it. A set whose
    // parts fade in, like the volume speaker's waves, would otherwise measure
    // taller once a wave was bright enough to count, and come out smaller.
    property bool fitsInk: true

    // A new icon is a new question, and an icon seen before is not a question
    // at all. Nothing else restarts it — the answer resizes the thing it was
    // measured from, so a probe that re-ran on every change would chase its own
    // tail down to nothing.
    readonly property string measureKey: root.ink > 0 ? root.layoutSource : ""
    readonly property real extent: root.measureKey ? Ink.extentOf(root.measureKey) : 0

    // Measured on a copy in Ink's own window, at the size it is asked for here
    // (before any shrink), so this item can come and go mid-measurement.
    onMeasureKeyChanged: Ink.measureIcon(root.measureKey, root.size)
    Component.onCompleted: Ink.measureIcon(root.measureKey, root.size)

    // Where the ink sits across the item, in whole pixels: its first column
    // from the item's left edge, and how many columns it spans. The whole box
    // until it has been measured, so a caller laying the icon out on its ink
    // starts from exactly where it would have been without.
    readonly property var span: root.measureKey ? Ink.spanOf(root.measureKey) : null
    readonly property int inkX: span ? artwork.x + Math.round(root.drawn * span.left) : 0
    readonly property int inkWidth: span ? artwork.x + Math.round(root.drawn * span.right) - inkX : box
    // Across, the middle of the ink's foot (Ink), where a dot under it stands.
    readonly property real footX: span ? artwork.x + root.drawn * span.foot : box / 2
    // The edges over the ink's first row and under its last, from the
    // item's top.
    readonly property int inkTop: artwork.y + Math.round(root.drawn * (span?.top ?? 0))
    readonly property int inkBottom: artwork.y + Math.round(root.drawn * (span?.bottom ?? 1))

    // Shrink only. Ink cannot be taller than the box holding it, so the target
    // is a floor as well as a target: nothing comes out under it, and the cap
    // is what stops an icon drawn with headroom to spare from being blown up
    // past its own pixel grid — which costs more in a soft icon than the
    // evenness buys back, and would stretch a deliberately short, wide icon
    // into its neighbours.
    readonly property int drawn: {
        if (!root.fitsInk || root.ink <= 0 || root.extent <= 0)
            return root.size;
        return Math.min(root.size, Math.round(root.size * root.ink / root.extent));
    }

    // How many times its drawn size to rasterise the artwork, for an icon
    // that gets seen larger than it is laid out.
    property real detail: 1

    implicitWidth: box
    implicitHeight: box

    // Keep artwork separate from the measurements exposed by this item.
    Item {
        id: artwork

        // Placed by hand rather than by anchors: centring a 13px icon in a 17px
        // box gives a half pixel, and half a pixel is a blurred icon.
        x: Math.floor((root.implicitWidth - root.drawn) / 2)
        y: Math.floor((root.implicitHeight - root.drawn) / 2)
        width: root.drawn
        height: root.drawn

        IconImage {
            id: image
            anchors.fill: parent
        }

        Binding {
            when: root.detail > 1
            target: image.backer
            property: "sourceSize"
            value: Qt.size(root.drawn * root.detail, root.drawn * root.detail)
        }
    }
}
