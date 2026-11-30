import QtQuick
import QtQuick.Layouts
import qs.src.core
import qs.src.components
import qs.src.services

// The recording indicator: while an app is using a microphone or
// sharing the screen (services/Privacy.qml), a pill of its own comes out of
// the centre pill with a red dot breathing on it, and what is live beside the
// dot. Click it for who, and to mute or stop them (PrivacyPopup).
//
// Comes out of the centre pill and is drawn back into it; the bar draws the
// pill off `reveal` (Bar.drop), and nothing folds. Silent captures return to
// the central icon once their controls are closed.
BarItem {
    id: root
    name: "Recording"

    stowed: !Privacy.recording && !popupOpen
    folds: false
    tooltip: Privacy.summary
    popup: PrivacyPopup { morphs: true }

    // Hold the departing symbols after capture ends, just as media keeps its title.
    readonly property var current: Privacy.active ? {
        listening: Privacy.listening, sharing: Privacy.sharing,
        muted: Privacy.microphonesMuted, recording: Privacy.recording
    } : null
    property var kept: ({listening: false, sharing: false, muted: false, recording: false})
    onCurrentChanged: if (current) kept = current

    // Every app capturing now, and the ones named last: an app that leaves
    // and comes back is news again.
    readonly property var apps: Privacy.mics.map(m => m.app).concat(...Privacy.shares.map(s => s.apps))
    property var known: []
    property string newcomers: ""
    onAppsChanged: {
        const fresh = apps.filter(app => !known.includes(app));
        known = apps;
        if (fresh.length === 0)
            return;
        newcomers = Privacy.names(fresh);
        if (Theme.reduceMotion)
            return;
        introduce.restart();
    }

    SequentialAnimation {
        id: introduce
        // Once the pill is out of the centre, so the name is not spent inside it.
        PauseAnimation { duration: Theme.foldMs }
        NumberAnimation { target: introduction; property: "open"; to: 1; duration: 320; easing.type: Easing.OutCubic }
        PauseAnimation { duration: 2200 }
        NumberAnimation { target: introduction; property: "open"; to: 0; duration: 360; easing.type: Easing.InOutCubic }
    }

    readonly property bool sliding: pill?.slidesContent ?? false
    readonly property real glassWidth: sliding ? pill.foldBox.z : width
    readonly property real glassLeft: sliding ? pill.foldBox.x : 0
    readonly property real iconInset: Math.min(padLeft, Math.max(0, (glassWidth - microphone.width) / 2))
    readonly property real contentLoss: sliding ? Math.max(0, pill.width - glassWidth) : 0
    // Move and crossfade into the central icon as the glass joins it, the
    // same path the media pills take.
    property Item mergedIcon: null
    readonly property MediaIconHandoff iconHandoff: MediaIconHandoff {
        source: microphone
        target: root.mergedIcon
        reveal: root.reveal
        restingX: root.sliding ? root.glassLeft + root.iconInset - root.padLeft : 0
    }
    readonly property bool iconInCentre: iconHandoff.progress > 0

    // Muted, live and sharing the screen roll from one to the next.
    RollingGlyph {
        id: microphone
        scale: root.sliding ? root.pill.iconScale : 1
        Layout.fillHeight: true
        visible: root.kept.listening || root.kept.sharing
        opacity: 1 - root.iconHandoff.progress
        text: root.kept.listening ? (root.kept.muted ? Theme.glyph.micMuted : Theme.glyph.mic) : Theme.glyph.screenShare
        kind: text
        alternates: [Theme.glyph.mic, Theme.glyph.micMuted, Theme.glyph.screenShare]
        transform: Translate { x: root.iconHandoff.sourceX }
    }

    Item {
        id: details
        Layout.fillHeight: true
        implicitWidth: parts.implicitWidth
        visible: root.kept.recording || (root.kept.listening && root.kept.sharing)
        transform: Translate { x: root.sliding ? root.glassLeft + root.iconInset - root.padLeft : 0 }

        Marquee {
            width: Math.max(0, details.width - root.contentLoss)
            height: parent.height
            contentWidth: parts.implicitWidth
            active: true
            paused: true
            travel: root.contentLoss

            RowLayout {
                id: parts
                width: implicitWidth
                height: parent.height
                spacing: root.spacing

                // Who it is, for a moment: an app that starts listening or
                // sharing is named beside the microphone, and the name draws
                // back into the pill after a breath, leaving the light.
                Item {
                    id: introduction
                    property real open: 0
                    Layout.fillHeight: true
                    implicitWidth: Math.round(who.implicitWidth * open)
                    visible: open > 0
                    clip: true

                    BarText {
                        id: who
                        height: parent.height
                        text: root.newcomers
                        opacity: introduction.open
                    }
                }

                Glyph {
                    scale: root.sliding ? root.pill.iconScale : 1
                    Layout.fillHeight: true
                    visible: root.kept.listening && root.kept.sharing
                    text: Theme.glyph.screenShare
                }

                // A dot, not a glyph: it is a light, and a light is round at any size.
                // It breathes rather than blinks, and dims rather than goes out, so it
                // reads as "on" from across the room and is not something flashing at you.
                Rectangle {
                    id: dot

                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 8
                    implicitHeight: 8
                    radius: 4
                    color: Theme.recording
                    visible: root.kept.recording

                    SequentialAnimation on opacity {
                        running: Privacy.recording && !Theme.reduceMotion
                        loops: Animation.Infinite
                        onRunningChanged: if (!running) dot.opacity = 1

                        NumberAnimation {
                            to: 0.4
                            duration: 900
                            easing.type: Easing.InOutSine
                        }
                        NumberAnimation {
                            to: 1
                            duration: 900
                            easing.type: Easing.InOutSine
                        }
                    }
                }
            }
        }
    }
}
