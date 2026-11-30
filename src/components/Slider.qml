import QtQuick
import qs.src.core

// A flat drag-and-click track. Hand-built rather than QtQuick.Controls because
// everything about the bar's look is defined here and a styled Controls slider
// would be more code, not less.
Item {
    id: root

    property real value: 0      // 0..1
    property string name: ""
    property real trackHeight: 4
    // A track painted with the range it covers — a rainbow, a black-to-white
    // ramp. There is no "how much" on one of those, only "which", so the grown
    // fill gives way to a marker and the track takes the full height.
    property Gradient trackGradient: null
    // A scrubber rather than a slider, for a position: it is
    // read far more often than it is set, so it goes without a knob and only
    // says it can be taken hold of once the pointer is on it, by swelling.
    // Flat: the fill in its colour, the rest of the track
    // the same grey every slider's is.
    property bool knob: true
    property color fill: Theme.label
    // A song's envelope keeps its shape as the played colour advances.
    property bool wave: false
    property var waveSamples: []
    property real waveBass: 0
    property real waveMid: 0
    property real waveTreble: 0
    property real waveAmount: wave ? 1 : 0
    Behavior on waveAmount {
        NumberAnimation {
            duration: Theme.reduceMotion ? 0 : Theme.fadeMs
            easing.type: Easing.InOutQuad
        }
    }
    readonly property bool waving: waveAmount > 0.001 && !knob && !trackGradient
    // How far one notch of the wheel moves the value. Zero leaves the wheel
    // to whatever is underneath — the sound popup has one handler for all
    // its rows, which a slider taking the wheel for itself would cut short.
    // Up increases the value, whether the track is horizontal or rotated.
    property real wheelStep: 0
    property bool wheelSnap: false
    readonly property bool pressed: area.pressed
    property real _wheelAcc: 0
    signal moved(real value)

    // Left and Right once the keys are on it (Popup.qml), a step at a time.
    function keyStep(dir: int): void {
        root.moved(accessibleValue.clamp(root.value + dir * accessibleValue.stepSize));
    }

    implicitWidth: 140
    implicitHeight: 14

    // Qt's Value interface reads these properties by name and writes `value`.
    // Writing the proxy instead of root keeps root's binding to its model;
    // a write is passed on as `moved` and the proxy goes back to following.
    Item {
        id: accessibleValue
        objectName: "accessibleValue"
        anchors.fill: parent

        property real value: root.value
        readonly property real minimumValue: 0
        readonly property real maximumValue: 1
        readonly property real stepSize: root.wheelStep > 0 ? root.wheelStep : 0.05

        function clamp(v: real): real {
            return Math.max(minimumValue, Math.min(maximumValue, v));
        }

        onValueChanged: {
            if (value === root.value)
                return;
            if (root.enabled && root.visible)
                root.moved(clamp(value));
            value = Qt.binding(() => root.value);
        }

        Accessible.role: Accessible.Slider
        Accessible.name: root.name
        Accessible.focusable: true
        Accessible.onIncreaseAction: if (root.enabled && root.visible)
            root.moved(accessibleValue.clamp(root.value + accessibleValue.stepSize))
        Accessible.onDecreaseAction: if (root.enabled && root.visible)
            root.moved(accessibleValue.clamp(root.value - accessibleValue.stepSize))
    }

    // --- the bead -----------------------------------------------------------
    // Held, the knob turns into a bead of glass the track shows through, bent
    // hard round its rim (shaders/bead.frag), and back into the knob when let
    // go. Under Reduce motion it grows without running past; under Reduce
    // transparency there is no glass, only the knob.
    readonly property bool beads: knob && !trackGradient && !Theme.reduceTransparency
    readonly property int knobSize: height - 2
    readonly property int beadSize: 22
    // Room beyond the track ends for the bead and its spring overshoot.
    readonly property int room: Math.max(beadSize, knobSize)
    readonly property real knobX: Math.max(0, Math.min(1, value)) * width

    property real beadR: area.pressed && beads ? beadSize / 2 : knobSize / 2
    Behavior on beadR {
        SpringAnimation {
            spring: Theme.snappy.spring
            damping: Theme.snappy.damping
            epsilon: 0.02
        }
    }
    property real clear: area.pressed && beads ? 1 : 0
    Behavior on clear {
        NumberAnimation {
            duration: area.pressed ? 140 : 200
            easing.type: Easing.OutQuad
        }
    }
    // Drawn by the shader only while there is glass to draw; at rest the
    // track and knob below are the slider.
    readonly property bool glassy: beads && (clear > 0.001 || Math.abs(beadR - knobSize / 2) > 0.05)

    ShaderEffectSource {
        id: trackTexture

        sourceItem: trackLayer
        hideSource: root.glassy
        live: root.glassy
        visible: false
    }

    ShaderEffect {
        visible: root.glassy
        x: trackLayer.x
        y: trackLayer.y
        width: trackLayer.width
        height: trackLayer.height

        property var source: trackTexture
        readonly property size size: Qt.size(width, height)
        readonly property vector4d head: Qt.vector4d(root.room + root.knobX, height / 2, root.beadR, 0)
        readonly property real clear: root.clear
        readonly property real bend: 11 * root.clear
        readonly property real depth: 0.4
        readonly property real steep: 1.5
        readonly property real dispersion: Theme.glassDispersion
        readonly property vector4d knob: Qt.vector4d(Theme.fg.r, Theme.fg.g, Theme.fg.b, Theme.fg.a)
        readonly property vector4d knobEdge: Qt.vector4d(Theme.knobEdge.r, Theme.knobEdge.g, Theme.knobEdge.b, Theme.knobEdge.a)

        fragmentShader: Qt.resolvedUrl("../../assets/shaders/bead.frag.qsb")
    }

    // The track, in a layer as big as the bead can reach, for the shader to
    // draw through it.
    Item {
        id: trackLayer

        x: -root.room
        y: -root.room
        width: root.width + 2 * root.room
        height: root.height + 2 * root.room

        Rectangle {
            id: track

            readonly property bool swollen: !root.knob && (hover.hovered || area.pressed)

            visible: !root.waving
            x: root.room
            anchors.verticalCenter: parent.verticalCenter
            width: root.width
            height: root.trackGradient ? root.height : swollen ? 2 * root.trackHeight : root.trackHeight
            radius: height / 2
            color: root.trackGradient ? "transparent" : Theme.sliderTrack
            gradient: root.trackGradient

            Behavior on height {
                NumberAnimation {
                    duration: Theme.fadeMs
                    easing.type: Easing.InOutQuad
                }
            }

            // Cut off square where the value is rather than rounded there, so
            // the end of the fill is the value and not half a cap past it.
            Item {
                visible: !root.trackGradient
                width: track.width * Math.max(0, Math.min(1, root.value))
                height: parent.height
                clip: true

                Rectangle {
                    width: track.width
                    height: parent.height
                    radius: track.radius
                    color: root.fill
                }
            }
        }

        Canvas {
            id: ripple

            smooth: false
            x: root.room
            anchors.verticalCenter: parent.verticalCenter
            width: root.width
            height: root.height
            visible: root.waving
            readonly property real end: width * Math.max(0, Math.min(1, root.value))
            readonly property real hoverEnd: Math.max(0, Math.min(width, hover.point.position.x))
            property real hoverAmount: hover.hovered ? 1 : 0
            Behavior on hoverAmount {
                NumberAnimation {
                    duration: Theme.reduceMotion ? 0 : Theme.fadeMs
                    easing.type: Easing.InOutQuad
                }
            }
            property var fromSamples: []
            property var toSamples: []
            property real blend: 1
            property bool ready: false
            readonly property var incomingSamples: root.waveSamples
            onIncomingSamplesChanged: if (ready)
                replaceSamples(incomingSamples)
            Component.onCompleted: {
                ready = true;
                replaceSamples(incomingSamples);
            }

            // Continue from the visible shape if another song arrives mid-blend.
            function replaceSamples(next): void {
                morph.stop();
                fromSamples = toSamples.map((value, index) => {
                    const start = fromSamples[index] ?? value;
                    return start + (value - start) * blend;
                });
                toSamples = next;
                blend = fromSamples.length && toSamples.length && !Theme.reduceMotion ? 0 : 1;
                if (blend === 0)
                    morph.restart();
            }

            NumberAnimation {
                id: morph
                target: ripple
                property: "blend"
                to: 1
                duration: Theme.fadeMs + 80
                easing.type: Easing.InOutQuad
            }

            readonly property var paintInputs: [width, height, end, hoverEnd, hoverAmount, blend, fromSamples, toSamples, root.waveAmount, root.waveBass, root.waveMid, root.waveTreble, root.fill, Theme.sliderTrack, visible]
            onPaintInputsChanged: requestPaint()

            // Bars span the whole song and fill as whole units at their centers.
            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                const count = Math.max(1, Math.floor(width / 3));
                const step = 3;
                const left = Math.floor((width - count * step) / 2);
                for (let index = 0; index < count; index++) {
                    const first = Math.floor(index * toSamples.length / count);
                    const last = Math.max(first + 1, Math.floor((index + 1) * toSamples.length / count));
                    let sample = 0;
                    for (let i = first; i < last; i++) {
                        const a = fromSamples[i] ?? toSamples[i] ?? 0;
                        const b = toSamples[i] ?? 0;
                        sample = Math.max(sample, a + (b - a) * blend);
                    }
                    // Bass swells the whole shape; mids and treble accent finer groups.
                    const reaction = Theme.reduceMotion ? 0 : 6 * root.waveBass
                        + 3 * root.waveMid * (index % 5 < 3 ? 1 : 0.3)
                        + 4 * root.waveTreble * (index % 3 === 0 ? 1 : 0.15);
                    // Mirror each bar around the midline, leaving a pixel at each edge.
                    const halfHeight = Math.round(Math.min(Math.floor(height / 2) - 1,
                        1 + (10 * sample * sample + reaction * (0.25 + 0.75 * sample)) * root.waveAmount));
                    const barHeight = 2 * halfHeight;
                    const x = left + index * step;
                    const y = (height - barHeight) / 2;
                    const barWidth = Math.min(2, step - 1);
                    const center = x + barWidth / 2;
                    const played = center <= end;
                    ctx.fillStyle = played ? root.fill : Theme.sliderTrack;
                    ctx.fillRect(x, y, barWidth, barHeight);
                    if (!played && center <= hoverEnd && hoverAmount > 0) {
                        ctx.fillStyle = Qt.rgba(Theme.sliderTrack.r, Theme.sliderTrack.g, Theme.sliderTrack.b, 0.14 * hoverAmount);
                        ctx.fillRect(x, y, barWidth, barHeight);
                    }
                }
            }
        }
    }

    // The knob. A system slider always has one — the fill alone says how
    // much, the knob says where to take hold. The bead draws it while there
    // is glass.
    Rectangle {
        visible: root.knob && !root.trackGradient && !root.glassy
        anchors.verticalCenter: parent.verticalCenter
        width: root.height - 2
        height: width
        radius: width / 2
        x: root.knobX - width / 2
        color: Theme.fg
        border.width: Theme.pillBorder
        border.color: Theme.knobEdge
    }

    Rectangle {
        visible: root.trackGradient !== null
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: track.height
        // Held inside the track at both ends, so the marker at either extreme
        // is as readable as the ones in the middle.
        x: Math.max(0, Math.min(root.width - width, root.value * root.width - width / 2))
        color: Theme.fg
        border.width: 1
        border.color: Theme.markerEdge
    }

    // A handler rather than hover on the MouseArea, which would take the
    // hover from anything under it.
    HoverHandler {
        id: hover
    }

    MouseArea {
        id: area

        anchors.fill: parent
        cursorShape: Qt.ArrowCursor
        // A held knob keeps the drag, even one that runs up and down (the
        // wallpaper's zoom): a list or page under it never scrolls instead.
        preventStealing: true

        function seek(x) {
            root.moved(Math.max(0, Math.min(1, x / root.width)));
        }

        onPressed: function (mouse) {
            seek(mouse.x);
        }
        onPositionChanged: function (mouse) {
            if (pressed)
                seek(mouse.x);
        }
        // Accumulated the way BarItem does it, so a touchpad's fractions add
        // up to notches instead of each one being a step.
        onWheel: function (wheel) {
            if (root.wheelStep === 0) {
                wheel.accepted = false;
                return;
            }
            root._wheelAcc += wheel.angleDelta.y;
            const notches = Math.trunc(root._wheelAcc / 120);
            if (notches === 0)
                return;
            root._wheelAcc -= notches * 120;
            let next = root.value + notches * root.wheelStep;
            if (root.wheelSnap) {
                // Round away from the current step, tolerating floating-point drift.
                const step = root.value / root.wheelStep;
                next = ((notches > 0 ? Math.floor(step + 1e-6) : Math.ceil(step - 1e-6)) + notches) * root.wheelStep;
            }
            root.moved(Math.max(0, Math.min(1, next)));
        }
    }
}
