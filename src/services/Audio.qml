pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.src.core

// Output device state for the bar.
//
// Volume, mute and the active sink come straight from PipeWire, so they update
// without a poll and without a subprocess per change — that is the bulk of what
// taskbar-audio.sh was paying for.
//
// What PipeWire does not expose through Quickshell is *port availability*, and
// that is the whole point of the old script: an analog jack with nothing in it
// should read as disconnected rather than as "speakers". So one long-lived
// `pactl subscribe` supplies the events and a one-shot `pactl list`
// answers the port question for outputs and inputs when a device changes —
// not on every volume tick, which is what the shell version did.
Singleton {
    id: root

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property bool muted: sink?.audio?.muted ?? false
    readonly property int volume: Math.round((sink?.audio?.volume ?? 0) * 100)
    readonly property string description: sink?.description || "Audio output"

    // Bluetooth sinks have no jack to detect, and being connected is the whole
    // point of them, so they skip the availability check entirely.
    readonly property bool bluetooth: (sink?.properties?.["device.api"] ?? "") === "bluez5"

    property var devicePorts: ({})
    readonly property bool portAvailable: devicePorts[sink?.name]?.plugged ?? false

    readonly property bool connected: !!sink && sink.name !== "auto_null" && (bluetooth || portAvailable)
    // Muted output and zero volume are both silent.
    readonly property bool silent: muted || volume <= 0

    // The level as how far its waves have lit, and the same speaker whatever
    // it is playing through: which output is on is the popup's to say. It
    // used to be a headphones or a loudspeaker glyph for those ports, which
    // named the device and threw the level away.
    readonly property string icon: connected ? level(volume, muted) : Theme.glyph.audioOff

    // The same speaker for anything with a volume: the popup's rows for each
    // app draw theirs with it too, and so does the music popup. 0% is the
    // empty speaker, and each step after it is a sixth of the way to 100;
    // anything boosted past 100 is the last. Muted is the same level struck
    // through, so muting draws the slash over what was there.
    function level(percent: int, isMuted: bool): string {
        const steps = Theme.glyph.vol;
        const last = steps.length - 1;
        const step = steps[Math.max(0, Math.min(last, Math.ceil(percent * last / 100)))];
        return isMuted ? Theme.slashed(step) : step;
    }

    // Everything the machine could play through, for the popup to choose
    // between: what pavucontrol's output tab was opened for.
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.type === PwNodeType.AudioSink).sort((a, b) => (a.description || a.name).localeCompare(b.description || b.name))
    readonly property var availableSinks: sinks.filter(n => deviceAvailable(n)).sort((a, b) => deviceName(a).localeCompare(deviceName(b)))

    // A card that gives each of its jacks an output or input of its own, as
    // a motherboard's does, shows a jack only once something is plugged into
    // it, and names it by the jack rather than by the card. A device with one
    // of each, such as a USB headset, has no plug to wait for and keeps its
    // own name.
    function readPorts(snapshot): void {
        const ports = {};
        const card = entry => entry.properties?.["device.name"] ?? "";
        for (const entries of [snapshot.sinks, snapshot.sources]) {
            for (const entry of entries) {
                const port = entry.ports?.find(p => p.name === entry.active_port);
                const split = card(entry) !== "" && entries.filter(e => card(e) === card(entry)).length > 1;
                const prefix = (entry.properties?.["device.description"] ?? "") + " ";
                ports[entry.name] = {
                    available: split ? port?.availability === "available" : port?.availability !== "not available",
                    plugged: port?.availability === "available",
                    label: split && prefix.length > 1 && entry.description?.startsWith(prefix) ? entry.description.slice(prefix.length) : entry.description
                };
            }
        }
        root.devicePorts = ports;
    }

    function deviceAvailable(node): bool {
        return node.name !== "auto_null" && (devicePorts[node.name]?.available ?? false);
    }

    function deviceName(node): string {
        return devicePorts[node.name]?.label || node.description || node.name;
    }

    // Every app playing right now, each with its own volume. Picked by type
    // rather than by media.class, which like the rest of `properties` stays
    // empty until a node is tracked. A playing app counts as a sink here
    // (it is Audio | Stream | Sink), so `isSink` does not tell playback
    // from capture; the type does.
    readonly property var outStreams: Pipewire.nodes.values.filter(n => n.type === PwNodeType.AudioOutStream && n.audio)

    // The ones not paused. A browser keeps a stream open for every tab that
    // has made a sound, playing or not, and pipewire-pulse marks the idle
    // ones corked. Only these get a row; the popup still tracks all of
    // `outStreams`, or a stream's properties would empty out the moment it
    // was hidden and it could never read as playing again.
    readonly property var streams: outStreams.filter(n => String(n.properties?.["pulse.corked"]) !== "true")

    function appName(node): string {
        const props = node.properties ?? {};
        return props["application.name"] || node.description || node.name;
    }

    // One row per app rather than per stream: a game under Wine opens one
    // for its music and one for its effects, and two sliders both named
    // after it read as a mistake. Browsers stay apart, one row a tab, as
    // those are the sounds worth telling apart.
    readonly property bool groupApps: Settings.groupAppSound

    // By the binary that plays, which is the browser's own whatever it is
    // packaged as: the Firefox and Chromium families and WebKit's.
    readonly property var browserBinary: /^(firefox|librewolf|zen|floorp|waterfox|mullvad-browser|tor-browser|chrome|chromium|brave|vivaldi|opera|msedge|thorium|epiphany|webkitwebprocess)/i

    function isBrowser(node): bool {
        return root.browserBinary.test(String(node.properties?.["application.process.binary"] ?? ""));
    }

    // What a row is keyed by: the app when grouped, else the stream itself.
    // The app is its process as well as its name, so two copies of one app
    // keep a slider each. Keys rather than nodes, so a row keeps its place,
    // and its slider its drag, while the streams under it change.
    function appKey(node): string {
        if (!root.groupApps || root.isBrowser(node))
            return "stream:" + node.id;
        return "app:" + (node.properties?.["application.process.id"] ?? "") + "/" + root.appName(node);
    }

    readonly property var apps: [...new Set(streams.map(n => root.appKey(n)))]

    function appStreams(key: string): var {
        return root.streams.filter(n => root.appKey(n) === key);
    }

    // A browser's row goes by its tab's title, where it gives one: Firefox
    // names the stream after the tab, Chrome only calls it "Playback".
    function rowName(nodes): string {
        const node = nodes[0];
        if (!node)
            return "";
        const title = String(node.properties?.["media.name"] ?? "");
        return root.isBrowser(node) && title !== "" && title !== "Playback" ? title : root.appName(node);
    }

    // An app's streams read as their loudest, and are muted only when all
    // of them are; moving or muting the row sets every one alike.
    function groupVolume(nodes): int {
        return Math.round(Math.max(0, ...nodes.map(n => n.audio?.volume ?? 0)) * 100);
    }

    function groupMuted(nodes): bool {
        return nodes.length > 0 && nodes.every(n => n.audio?.muted ?? false);
    }

    function setGroupVolume(nodes, fraction: real): void {
        for (const n of nodes)
            if (n.audio)
                n.audio.volume = fraction;
    }

    function setGroupMuted(nodes, isMuted: bool): void {
        for (const n of nodes)
            if (n.audio)
                n.audio.muted = isMuted;
    }

    function toggleMute(): void {
        if (sink?.audio)
            sink.audio.muted = !sink.audio.muted;
    }

    function setDefault(node): void {
        Pipewire.preferredDefaultAudioSink = node;
    }

    // --- input -----------------------------------------------------------------
    // The microphone, for the popup's last section: which one, how loud, and
    // muted or not. Read from PipeWire like the output.
    readonly property PwNode source: Pipewire.defaultAudioSource
    readonly property var sources: Pipewire.nodes.values.filter(n => n.type === PwNodeType.AudioSource).sort((a, b) => (a.description || a.name).localeCompare(b.description || b.name))
    readonly property var availableSources: sources.filter(n => deviceAvailable(n)).sort((a, b) => deviceName(a).localeCompare(deviceName(b)))
    readonly property bool micMuted: source?.audio?.muted ?? false
    readonly property int micVolume: Math.round((source?.audio?.volume ?? 0) * 100)

    function setDefaultSource(node): void {
        Pipewire.preferredDefaultAudioSource = node;
    }

    function toggleMic(): void {
        if (source?.audio)
            source.audio.muted = !source.audio.muted;
    }

    // One notch of the wheel, up or down. Set on the node rather than through
    // a script: a fast flick is several notches in one event, and a
    // script per notch reads the volume before the last one has written it,
    // so steps were lost. The assignment lands at once, so notches add up.
    function step(up) {
        root.stepNode(root.sink, up);
    }

    // Up or down to the next multiple of five, unmuting on the way, for the
    // default sink and for any one app's stream. Never up past 100%; a level
    // already past it (boosted in pavucontrol) stays put going up rather
    // than dropping to 100, and comes down five at a time.
    function stepNode(node, up: bool): void {
        root.stepNodes(node ? [node] : [], up);
    }

    // The same for an app's streams together, stepping from the loudest.
    function stepNodes(nodes, up: bool): void {
        const live = nodes.filter(n => n?.audio);
        if (live.length === 0)
            return;
        const percent = root.groupVolume(live);
        const next = up ? (Math.floor(percent / 5) + 1) * 5 : Math.floor((percent - 1) / 5) * 5;
        root.setGroupMuted(live, false);
        root.setGroupVolume(live, Math.max(0, Math.min(Math.max(100, percent), next)) / 100);
    }

    function setVolume(fraction) {
        if (sink?.audio)
            sink.audio.volume = Math.max(0, Math.min(1, fraction));
    }

    // Keep the sink's bindings alive; without this `audio` and `description`
    // stay empty. Only the default one: nothing here reads any of the others.
    PwObjectTracker {
        objects: root.sink ? [root.sink] : []
    }

    // Say so when the sound moves to another device on its own: headphones
    // connecting or dropping out is otherwise only the icon changing. Not on
    // the first sink the shell sees, and not across a moment with none, which
    // a Bluetooth handover can pass through. The new sink's name only arrives
    // once the tracker below has bound it, so the move waits for that.
    property int lastSink: -1
    property bool sinkMoved: false

    onSinkChanged: {
        probe.reload();
        if (!sink)
            return;
        root.sinkMoved = root.lastSink >= 0 && root.lastSink !== sink.id;
        root.lastSink = sink.id;
        root.announceSink();
    }
    onDescriptionChanged: root.announceSink()

    function announceSink(): void {
        if (!root.sinkMoved || !sink?.description)
            return;
        root.sinkMoved = false;
        Notify.send("Sound output", sink.description, ["-e", "-u", "low", "-h", "string:x-canonical-private-synchronous:audio-output"]);
    }

    // pactl translates what it reads out, JSON values ("not available") and
    // subscribe's events alike, and both are matched in English here. C.UTF-8,
    // not C, as device names need not be ASCII; LANGUAGE too, as gettext
    // reads it before LC_ALL.
    readonly property var untranslated: ({ LC_ALL: "C.UTF-8", LANGUAGE: "C.UTF-8" })

    Process {
        id: probe
        command: ["pactl", "--format=json", "list"]
        environment: root.untranslated

        // A burst of pactl events can land while the probe is already out. The
        // debounce collapses those into one reload() that then finds `running`
        // still true and drops it, leaving the port state stale until some
        // unrelated sink event comes along — which, for a jack that was just
        // plugged in, is the one event that mattered. Remember the miss instead
        // and go again on the way out.
        property bool stale: false

        function reload() {
            if (running)
                stale = true;
            else
                running = true;
        }

        onExited: {
            if (stale) {
                stale = false;
                running = true;
            }
        }

        stdout: StdioCollector {
            onStreamFinished: {
                let snapshot;
                try {
                    snapshot = JSON.parse(text);
                } catch (e) {
                    return;
                }
                root.readPorts(snapshot);
            }
        }
    }

    // The event feed. pactl fires a burst per change, so the reload is debounced
    // rather than run once per line.
    Process {
        id: subscription
        running: true
        command: ["setpriv", "--pdeathsig", "TERM", "--", "pactl", "subscribe"]
        environment: root.untranslated
        // With no Pulse server answering it exits at once, and a retry a
        // second would spawn it (and a probe) for ever: the wait doubles
        // while it dies within moments, up to a minute, and is back to a
        // second once it has stayed up.
        property real startedAt: 0
        onRunningChanged: if (running)
            startedAt = Date.now()
        onExited: {
            subscriptionRetry.interval = Date.now() - startedAt > 10000 ? 1000 : Math.min(subscriptionRetry.interval * 2, 60000);
            subscriptionRetry.restart();
        }
        // A hot reload destroys this object but leaves the subprocess running,
        // reparented to init, and pulse only accepts so many clients before it
        // starts refusing them — at which point the bar loses the sink and
        // every volume command fails. Hand it back on the way out.
        Component.onDestruction: running = false

        stdout: SplitParser {
            onRead: function (line) {
                if (/ on (sink|source|server|card) /.test(line))
                    debounce.restart();
            }
        }
    }

    Timer {
        id: debounce
        interval: 50
        onTriggered: probe.reload()
    }

    Timer {
        id: subscriptionRetry
        interval: 500
        onTriggered: {
            subscription.running = true;
            probe.reload();
        }
    }

    Component.onCompleted: probe.reload()
}
