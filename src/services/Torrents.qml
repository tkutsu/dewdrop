pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray

// How far qBittorrent's downloads have come, for its tray magnet to fill by.
//
// The tray item tells only its speeds ("DL speed: 5.3 MiB/s\nUP speed: 0 B/s");
// sizes are behind the Web UI. That is asked every two seconds while something
// is coming down, every half minute while the magnet shows a fill without, and
// never while qBittorrent has the Web UI off.
Singleton {
    id: root

    // Bytes done over bytes wanted, across every torrent still downloading;
    // when none is, across the stopped ones not yet complete. 1 and
    // `complete` once every torrent is; -1 while qBittorrent has none.
    property real progress: -1
    property bool complete: false

    // Coming down faster than a trickle (1 Mbit/s), summed over every torrent.
    property bool fast: false
    readonly property real fastRate: 125000

    function clear(): void {
        root.progress = -1;
        root.complete = false;
        root.fast = false;
    }

    readonly property var item: SystemTray.items.values.find(item => item.id === "qBittorrent") ?? null
    readonly property bool downloading: root.movingIn(root.item?.tooltipTitle ?? "")

    // The first figure in the tooltip is the download rate, whatever language
    // its label is in: "0 B/s" while nothing is coming down.
    function movingIn(tooltip: string): bool {
        return /[1-9]/.test(tooltip.split("\n")[0].match(/\d[\d.,]*/)?.[0] ?? "");
    }

    // qBittorrent's own config: whether the Web UI is on, and where. Newer
    // versions keep it in a [WebUI] section, older ones as WebUI\ keys under
    // [Preferences]. A wildcard address is reached on loopback.
    property string conf: ""
    function key(name: string): string {
        let section = "";
        for (const line of root.conf.split("\n")) {
            const header = line.match(/^\s*\[(.*)\]\s*$/);
            if (header) {
                section = header[1];
                continue;
            }
            const at = line.indexOf("=");
            const field = line.slice(0, at).trim();
            if (at > 0 && (section === "WebUI" && field === name || section === "Preferences" && field === "WebUI\\" + name))
                return line.slice(at + 1).trim();
        }
        return "";
    }
    readonly property bool webUi: root.key("Enabled") === "true"
    readonly property string host: {
        const address = root.key("Address");
        if (["", "*", "0.0.0.0", "::"].includes(address))
            return "127.0.0.1";
        return address.includes(":") ? "[" + address + "]" : address;
    }
    readonly property string base: "http://" + root.host + ":" + (root.key("Port") || "8080")

    // A request that goes wrong (the Web UI wanting a login, or gone) stops
    // the polling until the download starts or stops, so the log hears of it
    // once rather than every two seconds.
    property bool refused: false
    property bool busy: false

    onDownloadingChanged: root.ask()
    onWebUiChanged: root.ask()
    onItemChanged: {
        if (root.item)
            root.ask();
        else
            root.clear();
    }

    function ask(): void {
        root.refused = false;
        if (root.item)
            root.fetch();
    }

    function fetch(): void {
        if (!root.webUi || root.busy)
            return;
        root.busy = true;
        Http.request("GET", root.base + "/api/v2/torrents/info", null, {}, 4000, reply => {
            root.busy = false;
            let torrents = null;
            try {
                torrents = reply.status === 200 ? JSON.parse(reply.responseText) : null;
            } catch (e) {}
            if (!Array.isArray(torrents)) {
                root.refused = true;
                root.clear();
                return;
            }
            // Downloading or waiting to. A stopped torrent ("paused" before
            // qBittorrent 5) counts only while nothing else is coming down, or
            // it would hold the magnet part full for good; a broken one never.
            const present = torrents.filter(t => !/^(error|missingFiles|unknown)$/.test(t.state));
            const active = present.filter(t => /^(downloading|allocating|(forced|meta|forcedMeta|stalled|queued|checking)DL)$/.test(t.state));
            const stopped = present.filter(t => /^(stopped|paused)DL$/.test(t.state));
            const counted = active.length > 0 ? active : stopped;
            const wanted = counted.reduce((sum, t) => sum + (t.size || 0), 0);
            const done = counted.reduce((sum, t) => sum + (t.size || 0) * (t.progress || 0), 0);
            root.fast = active.reduce((sum, t) => sum + (t.dlspeed || 0), 0) > root.fastRate;
            root.complete = present.length > 0 && counted.length === 0;
            root.progress = present.length === 0 ? -1 : root.complete ? 1 : wanted > 0 ? Math.min(1, done / wanted) : 0;
        }, () => {
            root.busy = false;
            root.refused = true;
            root.clear();
        });
    }

    // About as often as qBittorrent's own window redraws while downloading.
    // Without a rate, a torrent can still be added, resumed, removed or
    // finished checking, which the tooltip never tells.
    Timer {
        interval: root.downloading ? 2000 : 30000
        repeat: true
        running: root.item !== null && root.webUi && !root.refused && (root.downloading || root.progress >= 0)
        onTriggered: root.fetch()
    }

    FileView {
        id: config
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/qBittorrent/qBittorrent.conf"
        watchChanges: true
        printErrors: false
        onFileChanged: config.reload()
        onLoaded: root.conf = config.text()
        onLoadFailed: root.conf = ""
    }
}
