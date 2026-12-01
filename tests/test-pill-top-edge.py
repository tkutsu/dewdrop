#!/usr/bin/env python3
"""Click the real music popup target and the timer's label through their press animation, up to the top edge."""

import os
from pathlib import Path
from test_support import fixture_root
import shutil
import subprocess
import tempfile

from test_support import offscreen_meters

ROOT = Path(__file__).resolve().parents[1]
STUBS = {
    'src/services/Mpd.qml': '''pragma Singleton
import QtQuick
QtObject {
    property bool connected: true
    property bool loaded: true
    property string label: "A track title"; property string cover: ""; property string state: "play"
    property real duration: 120; property real elapsed: 30
    property int toggles: 0; property int previous: 0; property int following: 0
    function toggle() { toggles++; if (state === "pause") state = "play"; }
    function prev() { previous++; } function next() { following++; }
    function seek(amount) {}
}
''',
    'src/services/TimerSide.qml': '''import QtQuick
QtObject {
    required property var service
    property bool alarms: false; readonly property bool loaded: true
    readonly property var ringing: service.ringing; readonly property var focus: service.focus
    readonly property string glyph: service.glyph; readonly property string label: service.label
    readonly property real progress: service.progress; property var glyphs: []
    readonly property int activeCount: 0
    function tooltip() { return ""; }
    function hush() { service.hush(); }
}
''',
    'src/services/Timers.qml': '''pragma Singleton
import QtQuick
QtObject {
    id: root
    property TimerSide timerSide: TimerSide { service: root }
    property bool loaded: true; property var entries: []; property var ringing: []
    property var focus: ({id: "tea", label: "Tea", total: 30000, running: true})
    property var nextAlarm: null; property real progress: 0.5; property int beatMs: 1000
    property string glyph: "T"; property string label: "00:30"; property var glyphs: []; property real alarmTrackMs: 3600000
    function alarmDisplay(hour, minute) { return {text: "", smallRanges: []}; }
    property int hushes: 0; property int toggles: 0; property int cancellations: 0
    function hush() { hushes++; ringing = []; } function toggle(id) { toggles++; }
    function cancel(id) { cancellations++; } function bump(id, amount) {}
}
''',
    'src/services/Launcher.qml': 'pragma Singleton\nimport QtQuick\nQtObject { property string taskPrefix: ""; function openWith(prefix) {} }\n',
    'src/components/MusicPopup.qml': 'import QtQuick\nItem { property bool morphs }\n',
    'src/components/HoverPopup.qml': 'import QtQuick\nItem { property Item anchorItem; property bool hovered; property bool pressed; property bool open; property string text; property Component popup; property var item: null }\n',
}
SHELL = '''import QtQuick
import QtQuick.Layouts
import QtTest
import Quickshell
import qs.src.core
import qs.src.components
import qs.src.modules
import qs.src.services
import qs.src.services as Services
ShellRoot {
    id: bar
    function openFromClock(item) {}
    FloatingWindow {
        id: window; implicitWidth: 1500; implicitHeight: 100
        SidePill {
            id: musicPill; control: music; side: Pill.Side.Right; edgeOffset: 30; slidesContent: true
            Music { id: music; mergedIcon: musicNote.keyBox.children[0]; objectName: "music"; foldDuration: Theme.dropMs; foldEasing: Easing.Linear }
        }
        Pill { id: timerPill; side: Pill.Side.Left; edgeOffset: 400; drawsSlab: false; Countdown { id: countdown; objectName: "timer" } }
        Pill {
            id: centrePill; side: Pill.Side.Centre; centreOn: centreAnchor; drawsSlab: false
            MUSIC_NOTE
            BarItem { id: centreAnchor; BarText { text: "Clock" } }
        }
        TestCase {
            id: test; when: false
            property int failures: 0
            function check(ok, message) {
                console.log((ok ? "PASS: " : "FAIL: ") + message);
                if (!ok) failures++;
            }
            function named(item, name) {
                if (item.objectName === name) return item;
                for (const child of item.children || []) {
                    const found = named(child, name);
                    if (found) return found;
                }
                return null;
            }
            function click(item, target, y, delay) {
                OpenPopup.dismiss(); mouseMove(window.contentItem, 850, 80); wait(500);
                const center = target.mapToItem(item, target.width / 2, target.height / 2);
                mouseMove(item, center.x, y); wait(500);
                const x = target.mapToItem(item, target.width / 2, 0).x;
                mousePress(item, x, y); wait(delay);
                check(target.scale === 1 && GlassPress.down, item.objectName + " target presses without shrinking");
                mouseRelease(item, x, y); wait(30);
                if (item === countdown) {
                    // The timer has no popover: its label hides the pill.
                    check(countdown.dismissed && OpenPopup.owner === null, "timer label hides the pill at y=" + y + " after " + delay + "ms press");
                    countdown.expand();
                } else
                    check(OpenPopup.owner === item, item.objectName + " popup opens at y=" + y + " after " + delay + "ms press");
            }
            function run() {
                mouseMove(window.contentItem, 850, 80); wait(500);
                for (const name of ["prev", "next"]) {
                    const control = named(music, name);
                    check(control.Accessible.ignored || !control.visible,
                          "folded MPD " + name + " stays out of accessibility");
                }
                for (const item of [music, countdown]) {
                    const target = named(item, item === music ? "titleRoom" : "labelBox");
                    for (const y of [item.height / 2, 0, 1, Theme.barInset])
                        click(item, target, y, 200);
                }
                OpenPopup.dismiss(); mouseMove(music, music.width / 2, music.height / 2); wait(500);
                const travellingNote = named(music, "note");
                check(travellingNote.opacity === 0, "music note yields to previous and next on hover");
                const next = named(music, "next");
                check(next.visible && !next.Accessible.ignored, "revealed MPD next is accessible");
                mouseClick(next, next.width / 2, next.height / 2); wait(30);
                check(Mpd.following === 1 && OpenPopup.owner === null, "next control acts once without opening popup");
                mouseClick(next, next.width - 1, next.height / 2); wait(30);
                check(Mpd.following === 2 && OpenPopup.owner === null, "next control's edge does not open popup");
                const play = named(music, "slot");
                mouseClick(play, play.width / 2, play.height / 2); wait(30);
                check(Mpd.toggles === 1 && OpenPopup.owner === null, "play control acts once without opening popup");
                // The × comes out beside the label while the pointer is on the pill.
                mouseMove(countdown, countdown.width / 2, countdown.height / 2); wait(500);
                const cancel = named(countdown, "cancelBox");
                check(cancel.width > 0, "hovering the timer pill brings out its cancel mark");
                mouseClick(cancel, cancel.width - 4, cancel.height / 2); wait(30);
                check(Timers.cancellations === 1 && OpenPopup.owner === null, "cancel control acts once without opening popup");
                Timers.ringing = [{id: "done", label: "Tea"}]; countdown.sync(); wait(500);
                const label = named(countdown, "labelBox");
                mouseClick(label, label.width / 2, label.height / 2); wait(30);
                check(Timers.hushes === 1 && OpenPopup.owner === null, "ringing timer label dismisses without opening popup");

                const centreX = centreAnchor.mapToItem(window.contentItem, centreAnchor.width / 2, 0).x;
                OpenPopup.set(music);
                Mpd.state = "pause"; wait(80);
                check(music.stowed && music.reveal > 0 && music.reveal < 1, "pause animates the music pill into its neighbour");
                check(musicNote.stowed && !musicNote.visible, "music note stays hidden early in the collapse");
                check(travellingNote.opacity === 1 && travellingNote.visible,
                      "full-size music note returns as collapse starts");
                check(OpenPopup.owner === null, "pause closes the music popup before its anchor disappears");
                let frames = 0;
                let stayedHidden = true;
                while (!music.iconInCentre && frames++ < 200) {
                    stayedHidden = stayedHidden && musicNote.stowed && !musicNote.visible;
                    wait(10);
                }
                check(stayedHidden, "music note waits until the handoff begins");
                check(music.iconInCentre && !musicNote.stowed, "central music note joins the continuous handoff");
                let handoffFrames = 0;
                const centralNote = musicNote.keyBox.children[0];
                while (music.iconHandoff.progress > 0 && music.iconHandoff.progress < 1 && handoffFrames++ < 100) {
                    const from = travellingNote.mapToItem(window.contentItem, 0, 0);
                    const to = centralNote.mapToItem(window.contentItem, 0, 0);
                    check(Math.abs(from.x - to.x) < 0.1 && Math.abs(from.y - to.y) < 0.1,
                          "icon copies coincide throughout the handoff");
                    check(Math.abs(travellingNote.opacity + centralNote.opacity - 1) < 0.001,
                          "crossfade preserves the icon through the merge");
                    check(travellingNote.scale === 1, "travelling icon keeps its size");
                    wait(10);
                }
                check(handoffFrames > 2, "sampled the continuous icon handoff");
                check(musicNote.reveal === 1, "central music note takes over without a second fade");
                wait(1000);
                check(!musicPill.visible && musicNote.visible && musicNote.reveal === 1, "paused music leaves only the central note");
                check(musicNote.x < centreAnchor.x && Math.abs(centreAnchor.mapToItem(window.contentItem, centreAnchor.width / 2, 0).x - centreX) <= 1,
                      "note sits left of the central anchor without moving it");
                const toggles = Mpd.toggles;
                mouseClick(musicNote, musicNote.width / 2, 0); wait(1100);
                check(music.reveal === 1 && musicPill.visible && musicPill.enabled && !musicNote.visible,
                      "clicking the note at the top edge restores the music controls");
                check(Mpd.state === "pause" && Mpd.toggles === toggles && OpenPopup.owner === null,
                      "expanding leaves mpd paused and the popup closed");
                music.expand();
                check(Mpd.state === "pause" && Mpd.toggles === toggles, "repeated expansion leaves mpd playback alone");
                Mpd.state = "play"; wait(50);
                Mpd.state = "pause"; wait(1100);
                check(music.stowed && !music.expanded && musicNote.visible, "the next pause collapses manually expanded music again");
                Mpd.state = "play"; wait(1100);
                check(music.reveal === 1 && !musicNote.visible, "resuming playback automatically restores the music pill");
                Mpd.state = "pause"; wait(80);
                Mpd.state = "play"; wait(1100);
                check(music.reveal === 1 && !musicNote.visible, "a quick pause and resume settles on the playing pill");
                OpenPopup.set(music); wait(100);
                const beforeHide = Mpd.toggles;
                const musicTitle = named(music, "titleRoom");
                mouseClick(musicTitle, musicTitle.width / 2, 0, Qt.RightButton); wait(1100);
                check(!musicPill.visible && musicNote.visible && Mpd.state === "play" && Mpd.toggles === beforeHide,
                      "right-click hides the playing MPD pill without changing playback");
                check(OpenPopup.owner === null, "hiding MPD closes its popup");
                Mpd.state = "pause"; Mpd.state = "play"; wait(100);
                check(!musicPill.visible && musicNote.visible, "manually hidden MPD stays hidden through playback changes");
                mouseClick(musicNote, musicNote.width / 2, 0); wait(1100);
                check(music.reveal === 1 && !musicNote.visible && Mpd.state === "play",
                      "central note reopens a manually hidden playing MPD pill");
                Mpd.state = "pause"; music.expand(); wait(1100);
                mouseClick(musicTitle, musicTitle.width / 2, 0, Qt.RightButton); wait(1100);
                check(!musicPill.visible && musicNote.visible && Mpd.state === "pause" && Mpd.toggles === beforeHide,
                      "right-click hides expanded paused MPD controls without toggling playback");
                mouseClick(musicNote, musicNote.width / 2, 0); wait(1100);
                check(music.reveal === 1 && Mpd.state === "pause", "central note can reopen paused MPD after dismissal");
                Mpd.state = "pause"; wait(1100);
                Mpd.loaded = false; Mpd.label = "Unknown"; Mpd.duration = 0; Mpd.elapsed = 0; Mpd.state = "stop"; wait(1100);
                check(!musicPill.visible && music.stowed && musicNote.visible,
                      "an empty queue leaves the connected MPD note in the central pill");
                check(music.shownLabel === "Music" && music.progress === 0,
                      "an empty queue clears the old track label and progress");
                Mpd.connected = false; wait(1100);
                check(!musicPill.visible && !musicNote.visible, "disconnecting hides the music pill and its note");
                console.log("DONE: " + failures + " failures");
            }
        }
    }
    Timer { interval: 300; running: true; onTriggered: {
        try { test.run(); } catch (error) { console.log("FAIL: " + error + "\\n" + error.stack); }
        Qt.quit();
    } }
}
'''


def main():
    with tempfile.TemporaryDirectory(prefix='qs-topedge-') as folder:
        target = fixture_root(folder)
        files = subprocess.check_output(['git', '-C', str(ROOT), 'ls-files', '--cached', '--others', '--exclude-standard'], text=True)
        for name in files.splitlines():
            if not (ROOT / name).is_file():
                continue
            destination = target / name
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / name, destination)
        step = target / "src/components/MediaStep.qml"
        step.write_text(step.read_text().replace('id: icon\n', 'id: icon\n        objectName: root.previous ? "prev" : "next"\n'))
        for module, names in [('Music', ['titleRoom', 'slot', 'next', 'note']), ('Countdown', ['labelBox', 'cancelBox'])]:
            path = target / 'src/modules' / (module + '.qml')
            source = path.read_text()
            for name in names:
                source = source.replace('id: ' + name + '\n', 'id: ' + name + '\n            objectName: "' + name + '"\n')
            path.write_text(source)
        for name, source in STUBS.items():
            (target / name).write_text(source)
        (target / 'settings.json').write_text('{}\n')
        offscreen_meters(target)
        bar = (ROOT / 'src/bar/Bar.qml').read_text()
        note = bar[bar.rfind('        BarItem {', 0, bar.index('id: musicNote')):bar.index('        Day {')]
        (target / 'shell.qml').write_text(SHELL.replace('MUSIC_NOTE', note))
        runtime = target / 'runtime'
        runtime.mkdir(mode=0o700)
        env = dict(os.environ, QT_QPA_PLATFORM='offscreen', QT_QUICK_BACKEND='software',
                   XDG_RUNTIME_DIR=str(runtime), XDG_STATE_HOME=str(target / 'state'),
                   XDG_DATA_HOME=str(target / 'data'), XDG_CACHE_HOME=str(target / 'cache'))
        for key in ['WAYLAND_DISPLAY', 'HYPRLAND_INSTANCE_SIGNATURE']:
            env.pop(key, None)
        result = subprocess.run(['qs', '-p', str(target), '--no-color'], env=env, capture_output=True, text=True, timeout=45)
        output = result.stdout + result.stderr
        print('\n'.join(line for line in output.splitlines() if 'qml:' in line or 'ERROR' in line))
        ok = result.returncode == 0 and 'DONE: 0 failures' in output and 'FAIL:' not in output
        for error in ('ReferenceError:', 'TypeError:', 'Binding loop', 'Unable to assign', 'Cannot assign', 'Failed to load configuration'):
            ok = ok and error not in output
        if not ok:
            print(output)
        return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
