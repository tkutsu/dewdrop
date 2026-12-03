pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.src.core

// Pending package updates. On Arch they come from checkupdates and yay; any
// other system names a command in updateCheckCommand that prints one pending
// update per line. The 6-hour cycle, the counting and the tooltip are the same
// for both.
Singleton {
    id: root

    property int official: 0
    property int aur: 0
    // checkupdates already prints "name old -> new" per line; keeping the lines
    // costs nothing and turns the tooltip into something worth reading.
    property var officialList: []
    property var aurList: []

    readonly property int pending: official + aur
    // The setting's command, which replaces checkupdates and yay both.
    readonly property string checkCommand: Settings.updateCheckCommand
    // False once the check turns out not to be installed: checkupdates on a
    // machine without pacman-contrib, or a command that is not there.
    property bool present: true
    // The box opens once nothing is waiting.
    readonly property string icon: pending > 0 ? Theme.glyph.update : Theme.glyph.upToDate
    // Held at 99 rather than spilling into "99+": the badge is for noticing
    // there is a pile, not for counting it.
    readonly property string label: pending === 0 ? "" : String(Math.min(pending, 99))

    // Nothing has come back yet, or the check is out again: the module dims
    // for both, the way the mail and tasks modules do, so a count of zero
    // is not mistaken for an up-to-date machine.
    property bool loaded: false
    // When both checks last came back clean, in seconds (RefreshStamp).
    property double updatedAt: 0
    property int checksRemaining: 0
    property string officialTrouble: ""
    property string aurTrouble: ""
    readonly property string trouble: [officialTrouble, aurTrouble].filter(s => s !== "").join(" · ")
    readonly property bool loading: checksRemaining > 0 || checkOfficial.running || checkAur.running
    property bool refreshQueued: false

    onLoadingChanged: if (!root.loading && root.refreshQueued) Qt.callLater(root.flushRefresh)

    function flushRefresh(): void {
        if (root.loading || !root.refreshQueued)
            return;
        root.refreshQueued = false;
        root.refresh();
    }

    Retry {
        id: recovery
        active: !root.loading
        onTriggered: root.refresh()
    }

    function refresh() {
        if (root.loading) {
            root.refreshQueued = true;
            return;
        }
        recovery.cancel();
        const checks = root.checkCommand ? [checkOfficial] : [checkOfficial, checkAur];
        root.checksRemaining = checks.length;
        for (const p of checks)
            if (!p.running)
                p.running = true;
    }

    // A new command counts from nothing: the AUR's share was yay's.
    onCheckCommandChanged: {
        root.aur = 0;
        root.aurList = [];
        root.aurTrouble = "";
        root.refresh();
    }

    function retryNow(): void {
        recovery.retryNow();
    }

    // Only transport failures are retried; a broken tool still needs fixing.
    function failedCheck(source: string, exitCode: int, stderr: string): string {
        if (exitCode === 124 || /could not resolve|connection|network|timed? out|timeout|temporary failure|TLS|SSL|failed to synchronize|failed to download|error.*(?:request|download)|RPC.*(?:failed|error)/i.test(stderr))
            recovery.schedule();
        return `${source} check failed${exitCode === 124 ? " (timed out)" : ""}`;
    }

    function finishCheck(): void {
        root.checksRemaining--;
        if (root.checksRemaining === 0 && root.trouble === "") {
            root.updatedAt = Date.now() / 1000;
            recovery.reset();
        }
    }

    function lines(text) {
        return text.split("\n").filter(l => l.trim() !== "");
    }

    // checkupdates keeps 2 for "nothing to do" and 1 for a failure it could
    // not work around — most often a database sync with no network behind it.
    // Both come back with nothing on stdout, so the exit code is the only
    // thing that tells them apart, and without it a failed check reads as a
    // clean machine: the badge clears and the icon says up to date. A command
    // of the user's own has only 0 for success.
    //
    // The collector runs before the exit is known (checked against this
    // build), so the text is held and committed once the code is in.
    Process {
        id: checkOfficial

        property string out: ""
        property string err: ""

        command: root.checkCommand ? ["timeout", "90s", "sh", "-c", root.checkCommand] : ["timeout", "90s", "checkupdates"]
        stdout: StdioCollector {
            onStreamFinished: checkOfficial.out = text
        }
        stderr: StdioCollector {
            onStreamFinished: checkOfficial.err = text
        }

        // timeout exits 127 when it cannot find the program it was asked to
        // run, and so does sh. Installed since (Install, then pacman.log's
        // refresh), the module is back.
        onExited: function (exitCode) {
            root.present = exitCode !== 127;
            if (exitCode === 127) {
                root.finishCheck();
                return;
            }
            if (exitCode !== 0 && (exitCode !== 2 || root.checkCommand)) {
                root.officialTrouble = root.failedCheck(root.checkCommand ? "Update" : "Official update", exitCode, checkOfficial.err);
            } else {
                root.officialTrouble = "";
                root.officialList = root.lines(checkOfficial.out);
                root.official = root.officialList.length;
                root.loaded = true;
            }
            root.finishCheck();
        }
    }

    // yay uses 1 both for no updates and a failed RPC. Its stderr distinguishes
    // the failed call, which must preserve the previous count and retry. No yay
    // at all (127) is a machine on plain pacman, with no AUR to count.
    Process {
        id: checkAur

        property string out: ""
        property string err: ""

        command: ["timeout", "90s", "yay", "-Qua"]
        stdout: StdioCollector {
            onStreamFinished: checkAur.out = text
        }
        stderr: StdioCollector {
            onStreamFinished: checkAur.err = text
        }

        onExited: function (exitCode) {
            // A check command set while yay ran owns the count now.
            if (!root.checkCommand)
                root.takeAur(exitCode);
            root.finishCheck();
        }
    }

    function takeAur(exitCode: int): void {
        if (exitCode !== 0 && exitCode !== 127 && (exitCode !== 1 || checkAur.err.trim() !== "")) {
            root.aurTrouble = root.failedCheck("AUR update", exitCode, checkAur.err);
        } else {
            root.aurTrouble = "";
            root.aurList = root.lines(checkAur.out);
            root.aur = root.aurList.length;
        }
    }

    // A recount by hand: qs ipc call updates refresh. On Arch upgrades need
    // none, the pacman.log watch below catches them; elsewhere the next check
    // or a wake does.
    IpcHandler {
        target: "updates"

        function refresh(): void {
            root.refresh();
        }
    }

    Connections {
        target: WallClock
        function onWokeUp(): void {
            root.refresh();
        }
    }

    // External pacman/yay transactions also change what is pending. Watched,
    // never read: the log runs to megabytes and only the change matters.
    // Without pacman there is no file and nothing fires.
    FileView {
        path: "/var/log/pacman.log"
        preload: false
        watchChanges: true
        printErrors: false
        onFileChanged: packageChange.restart()
    }

    Timer {
        id: packageChange
        interval: 10000
        onTriggered: {
            root.refresh();
            Tools.refresh();
        }
    }

    Timer {
        interval: 6 * 60 * 60 * 1000
        running: !root.loading && !recovery.pending
        repeat: true
        onTriggered: root.refresh()
    }

    Component.onCompleted: root.refresh()
}
