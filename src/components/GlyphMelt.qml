import QtQuick

// A Glyph melting into its new face (Glyph.melt): the old face beside the
// new, both captured and drawn as one shape. Loaded by address and only
// while it runs, since it holds a Glyph itself.
Item {
    id: root

    required property var glyph
    readonly property Item canvas: root.glyph.canvas

    width: root.glyph.width
    height: root.glyph.height

    Glyph {
        id: old
        anchors.fill: parent
        still: true
        text: root.glyph.meltFrom
        fontSize: root.glyph.fontSize
        inkSize: root.glyph.inkSize
        alternates: root.glyph.alternates
        shifts: root.glyph.shifts
        nudge: root.glyph.nudge
        inkBase: root.glyph.inkBase
        inkColor: "white"
    }

    // Finer than the screen, as the badge's figures are: strokes this thin
    // go soft and dim when cut from a texture of their own size.
    component Face: ShaderEffectSource {
        hideSource: true
        visible: false
        smooth: true
        textureSize: Qt.size(root.canvas.width * 4, root.canvas.height * 4)
    }

    Face {
        id: from
        sourceItem: old
        sourceRect: Qt.rect(root.canvas.x, root.canvas.y, root.canvas.width, root.canvas.height)
    }

    Face {
        id: to
        sourceItem: root.canvas
    }

    ShaderEffect {
        x: root.canvas.x
        y: root.canvas.y
        width: root.canvas.width
        height: root.canvas.height

        readonly property var from: from
        readonly property var to: to
        readonly property real melt: root.glyph.melt
        readonly property real soft: root.glyph.fontSize * 0.09
        readonly property size span: Qt.size(width, height)
        readonly property color ink: root.glyph.inkColor
        fragmentShader: Qt.resolvedUrl("../../assets/shaders/melt.frag.qsb")
    }
}
