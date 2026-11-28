import QtQuick
import qs.src.core

// One kind's share of the timers: the countdowns, or the alarms. Each kind
// has its own pill and its own slot in the centre pill, and this is what
// either one reads. It shows whichever of its kind ends first; the tooltip
// lists the lot.
QtObject {
    id: root

    required property var service
    required property bool alarms

    readonly property var entries: root.alarms ? root.service.alarms : root.service.timers
    readonly property var ringing: root.service.ringing.filter(r => (r.kind === "alarm") === root.alarms)
    // The one this kind's pill shows: the next alarm, or the timer nearest
    // its end.
    readonly property var focus: root.alarms ? root.service.nextAlarm : root.service.focus
    readonly property bool loaded: root.ringing.length > 0 || root.focus !== null
    readonly property bool empty: root.entries.length === 0 && root.ringing.length === 0
    readonly property int activeCount: root.entries.filter(e => e.running
        && !root.ringing.some(r => r.id === e.id)).length + root.ringing.length

    // An alarm draws its outline over its last hour only.
    readonly property bool tracking: root.alarms && root.focus !== null
        && root.focus.endsAt - root.service.now <= root.service.alarmTrackMs

    // How far through the current run, for the pill's outline; -1 for none.
    readonly property real progress: {
        if (root.ringing.length > 0 || !root.focus)
            return -1;
        if (root.alarms)
            return root.tracking ? Math.max(0, Math.min(1,
                1 - (root.focus.endsAt - root.service.now) / root.service.alarmTrackMs)) : -1;
        return root.focus.total > 0 ? Math.max(0, Math.min(1,
            1 - root.service.remaining(root.focus) / root.focus.total)) : -1;
    }

    // Every face `glyph` can be, for the slot that holds it (Glyph.alternates).
    readonly property var glyphs: root.alarms ? [Theme.glyph.alarm]
        : [Theme.glyph.timer, Theme.glyph.timerPaused, Theme.glyph.timerRing]
    // A ringing alarm keeps its face and hops on the beat (Countdown's Bounce).
    readonly property string glyph: root.alarms ? Theme.glyph.alarm
        : root.ringing.length > 0 ? Theme.glyph.timerRing
        : root.focus && !root.focus.running ? Theme.glyph.timerPaused : Theme.glyph.timer

    readonly property string label: {
        if (root.ringing.length > 0)
            return root.service.ringTitle(root.ringing[0]);
        if (!root.focus)
            return "";
        return root.alarms ? root.service.hhmm(root.focus.hour, root.focus.minute)
            : root.service.clock(root.service.remaining(root.focus));
    }

    // Everything of this kind, in the order it goes off: anything ringing,
    // then what is running, then what is paused or off. A function, so the
    // list is only formatted where something asks for it.
    function tooltip(): string {
        const s = root.service;
        const lines = root.ringing.map(e => s.ringTitle(e) + " — click to dismiss");
        const live = root.entries.filter(e => e.running).sort((a, b) => a.endsAt - b.endsAt);
        for (const e of live.concat(root.entries.filter(e => !e.running)))
            lines.push(s.describe(e));
        return lines.length > 0 ? lines.join("\n") : root.alarms ? "No alarms" : "No timers";
    }

    // Answer this kind's rings and leave the other's going.
    function hush(): void {
        root.service.hushRings(root.ringing);
    }
}
