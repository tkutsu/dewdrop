pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Whether the way out to the internet runs through a tunnel: what any VPN
// does, whichever app or tool set it up (Mullvad, a WireGuard or OpenVPN
// connection in NetworkManager, wg-quick). Asked of the kernel's routing
// rather than of each app, so one answer serves them all: the device a
// packet for the internet would leave by, and whether that device is a
// tunnel. Tailscale counts only with an exit node, when it carries that
// traffic too; a VM's bridge and taps carry no default route and never do.
// IPsec without a device of its own (strongSwan's policies) goes unseen.
Singleton {
    id: root

    readonly property bool up: kinds.includes(kind)
    // The tunnel's device ("wg0-mullvad"), or "" when none is in use.
    readonly property string device: up ? via : ""

    readonly property var kinds: ["wireguard", "tun"]
    property string via: ""
    property string kind: ""

    function refresh(): void {
        if (!probe.running)
            probe.running = true;
        else
            again.restart();
    }

    // The route first (none at all when offline), then every device with its
    // kind; one line of JSON each.
    Process {
        id: probe
        running: true
        command: ["sh", "-c", "ip -j route get 1.1.1.1 2>/dev/null || echo '[]'; ip -j -d link show"]
        stdout: StdioCollector {
            onStreamFinished: root.parse(text)
        }
    }

    function parse(text: string): void {
        try {
            const lines = text.trim().split("\n");
            const route = JSON.parse(lines[0])[0];
            const link = route ? JSON.parse(lines[1]).find(l => l.ifname === route.dev) : null;
            root.via = route?.dev ?? "";
            root.kind = link?.linkinfo?.info_kind ?? "";
        } catch (e) {
            root.via = "";
            root.kind = "";
        }
    }

    // Routes and devices coming and going, as they happen; a tunnel coming
    // up changes several at once, so look once they have settled.
    Process {
        id: monitor
        running: true
        command: ["setpriv", "--pdeathsig", "TERM", "--", "ip", "monitor", "route", "link"]
        onExited: monitorRetry.restart()
        // A hot reload destroys this object but not the subprocess (see Audio).
        Component.onDestruction: running = false
        stdout: SplitParser {
            onRead: settle.restart()
        }
    }

    Timer {
        id: monitorRetry
        interval: 5000
        onTriggered: monitor.running = true
    }

    Timer {
        id: settle
        interval: 300
        onTriggered: root.refresh()
    }

    // Asked again while a look was under way: once it ends.
    Timer {
        id: again
        interval: 100
        onTriggered: root.refresh()
    }
}
