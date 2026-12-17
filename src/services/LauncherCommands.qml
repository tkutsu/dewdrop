pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.src.core
import "../lib/Fuzzy.js" as Fuzzy
import "../lib/HyprExec.js" as HyprExec

// Commands for the launcher: the line as typed, then the closest ones from the
// shell's history and the programs installed, run in a terminal.
Singleton {
    id: root

    // The login shell. Its history is in its own syntax, so it runs them too.
    readonly property string shell: Quickshell.env("SHELL") || "sh"

    // [{ command, fields, program }], newest first, then the programs by name.
    // Read each time the mode opens, so what was just run in a terminal is
    // there.
    property var entries: []

    function commandRow(command, typed) {
        return { kind: "command", glyph: Theme.glyph.launcherCommand, title: command, typed: typed };
    }

    // The typed line is always first, so Enter never runs anything else
    // unasked. Under it the matches, those that start the way the line does
    // ahead of the rest, then by how often they were run from here and how
    // recently anywhere.
    function results(query) {
        if (!Tools.hasTerminal)
            return [Launcher.needsRow(Theme.glyph.launcherCommand, "No terminal", Tools.terminal)];

        const terms = Fuzzy.prepTerms(query);
        const start = Fuzzy.prepQuery(query);
        const scored = [];
        root.entries.forEach((e, i) => {
            const starts = e.fields[0][1].startsWith(start);
            // A program's name is only ever the start of a line. Leaving the
            // rest out also halves the matching, which is most of a keystroke.
            if (e.program && !starts)
                return;
            const m = Fuzzy.matchPrepped(terms, e.fields);
            if (m === null || e.command === query)
                return;
            scored.push({ s: m + (starts ? 40 : 0) + Launcher.frecencyWeight * Math.log2(1 + Launcher.frecency("command:" + e.command)) - i * 1e-3, command: e.command });
        });
        scored.sort((a, b) => b.s - a.s);
        const rows = scored.slice(0, Launcher.maxResults).map(x => root.commandRow(x.command, false));
        return query ? [root.commandRow(query, true)].concat(rows) : rows;
    }

    // Read on the way into the mode rather than on every keystroke in it.
    property bool inMode: false

    function route(inMode, text): void {
        if (inMode && !root.inMode)
            reader.running = true;
        root.inMode = inMode;
    }

    function cancel(): void {
        root.inMode = false;
    }

    // The shell that runs the command and then prompts, as though it had been
    // typed there: a cd holds, and an error or a Ctrl+C still ends at the
    // prompt. Only fish takes a command to run first. The others run it and
    // become a fresh shell; the trap keeps a Ctrl+C from ending them before.
    function shellRunning(command: string): var {
        if (root.shell.endsWith("/fish"))
            return [root.shell, "-C", command];
        return [root.shell, "-ic", 'trap : INT; eval "$1"; exec "$0" -i', root.shell, command];
    }

    // An ordinary terminal, with no title of its own, so the shell names it and
    // it tiles like any other. Hyprland starts it, for the session's
    // environment rather than the bar's own.
    function activate(r, mode): bool {
        if (r?.kind !== "command")
            return false;
        const run = Settings.inTerminal(root.shellRunning(r.title), "", false);
        Hyprland.dispatch(HyprExec.dispatch(run, "{}", Settings.home));
        // Counted after the box has gone, so the list does not re-rank under
        // the exit.
        Launcher.heldBumps.push("command:" + r.title);
        return true;
    }

    Process {
        id: reader

        // Each command ends in a NUL, and a record separator divides the
        // history from the programs. fish keeps its history in a format of
        // its own and prints it newest first; the others append to a file.
        command: ["sh", "-c", `
            case "$SHELL" in
                */fish) fish -c 'history --null' ;;
                */zsh) tac ~/.zsh_history | sed 's/^: [0-9]*:[0-9]*;//' | tr '\\n' '\\0' ;;
                *) tac ~/.bash_history | grep -v '^#[0-9]*$' | tr '\\n' '\\0' ;;
            esac
            printf '\\036'
            IFS=:
            find -L $PATH -maxdepth 1 -type f -executable -printf '%f\\0' | sort -z`]
        property string last: ""

        stdout: StdioCollector {
            onStreamFinished: {
                // What was run from here is in no shell's history.
                const ran = Object.keys(Launcher.db).filter(k => k.startsWith("command:")).map(k => k.slice(8) + "\0").join("");
                const read = ran + text;
                // The same list again rebuilds nothing.
                if (read === reader.last)
                    return;
                reader.last = read;
                // A command of several lines does not fit a row.
                const [history, programs] = read.split("\x1e").map(part => part.split("\0").map(c => c.trim()).filter(c => c && !c.includes("\n")));
                const typed = new Set(history);
                root.entries = Array.from(new Set([...typed, ...programs])).map(c => ({ command: c, fields: Fuzzy.prepFields([[c, 1]]), program: !typed.has(c) }));
            }
        }
    }
}
