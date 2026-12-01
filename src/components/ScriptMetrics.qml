import QtQuick
import qs.src.core

// Where small text (two-thirds size, or `smallRatio`) goes beside full-size
// text in a box `height` tall: on the full text's baseline, as a small AM/PM
// stands. Whole pixels, because BarText draws on whole pixels.
QtObject {
    id: root

    property int fontSize: Theme.textSize
    property int weight: Theme.bodyWeight
    property real height: Theme.barHeight
    // How big the small runs are against the full text: the bar's two-thirds,
    // or less at a size where two-thirds reads as a second line of text.
    property real smallRatio: 2 / 3

    readonly property int smallFontSize: Math.max(1, Math.round(root.fontSize * root.smallRatio))

    readonly property FontMetrics full: FontMetrics {
        font.family: Theme.bodyFont
        font.pixelSize: root.fontSize
        font.weight: root.weight
    }

    readonly property FontMetrics small: FontMetrics {
        font.family: Theme.bodyFont
        font.pixelSize: root.smallFontSize
        font.weight: root.weight
    }

    // BarText puts a line's top at this, before its nudge.
    function top(metrics: FontMetrics): int {
        return Math.round((root.height + metrics.capitalHeight) / 2 - metrics.ascent);
    }

    // The small text's nudge.
    readonly property int onBaseline: Math.round(root.top(root.full) + root.full.ascent - (root.top(root.small) + root.small.ascent))
}
