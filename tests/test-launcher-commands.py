#!/usr/bin/env python3
"""List the closest commands from a shell's history in the > mode, and run one."""

import json
import shutil
import subprocess
import tempfile
from pathlib import Path

from test_support import copy_shell, shell_env


QML = r'''import QtQuick
import Quickshell
import qs.src.core
import qs.src.services
ShellRoot {
    function check(ok, message) { if (!ok) throw Error(message); console.log("PASS: " + message); }
    function titles(q) { Launcher.query = q; return Launcher.results.map(r => r.title); }
    property int step: 0
    property bool ran: false
    Timer {
        id: steps
        interval: 100; running: true; repeat: true
        onTriggered: { try {
            if (step++ === 0) {
                Launcher.show();
                Launcher.query = ">";
                check(Launcher.classification.mode === ">" && Launcher.queryIcon === Theme.glyph.launcherCommand, "> starts the run mode, with its glyph");
                return;
            }
            if (!Launcher.results.length && step < 30) return;
            if (ran) {
                if (titles(">")[0] !== "echo 'a b'" && step < 60) return;
                check(titles(">")[0] === "echo 'a b'", "what was run from here heads the next bare list");
                console.log("PASS: commands complete"); steps.stop(); Qt.quit();
                return;
            }
            check(titles(">").slice(0, 3).join("|") === "git checkout main|echo one && echo two|git commit -m 'Καφές'", "a bare > lists the history, newest first, each command once");
            check(!titles(">").some(t => t.includes("for x")), "a command of several lines is left out");

            check(titles(">git ch")[0] === "git ch" && titles(">git ch")[1] === "git checkout main", "the typed line first, then the closest");
            check(titles(">git comit")[1].startsWith("git commit"), "a dropped letter still finds it");
            check(titles(">zzfix").join() === "zzfix,zzfixture-program", "a program never run is listed");
            check(titles(">git status").filter(t => t === "git status").length === 1, "the typed line is not listed twice");
            check(titles(">no such thing at all").length === 1, "with nothing close, the typed line alone");

            Launcher.query = ">git ch";
            check(Launcher.rowActions.filter(a => a.live).map(a => a.label).join() === "Run", "the typed line only runs");
            Launcher.index = 1;
            Launcher.runs["complete-command"]();
            check(Launcher.query === ">git checkout main" && Launcher.index === 0 && Launcher.shown, "completing puts the command in the query");

            console.log("ARGV: " + JSON.stringify(LauncherCommands.shellRunning("cd /usr/share")));
            Launcher.query = ">echo 'a b'";
            Launcher.runAction(Launcher.actionIndex);
            check(!Launcher.shown && Launcher.frecency("command:echo 'a b'") > 0, "Enter runs, closes and remembers");
            ran = true;
            Launcher.show();
            Launcher.query = ">";
        } catch (e) { console.log("FAIL: " + e + "\n" + e.stack); Qt.quit(); } }
    }
}'''

FISH = """- cmd: git commit -m 'Καφές'
  when: 1
- cmd: git checkout main
  when: 2
- cmd: for x in a\\n  echo $x\\nend
  when: 3
- cmd: echo one && echo two
  when: 4
- cmd: git checkout main
  when: 5
"""
BASH = "git commit -m 'Καφές'\n#1700000000\necho one && echo two\ngit checkout main\n"
ZSH = ": 1:0;git commit -m 'Καφές'\n: 2:0;echo one && echo two\n: 3:0;git checkout main\n"


def run(shell):
    with tempfile.TemporaryDirectory(prefix="qs-launcher-commands-") as folder:
        target = Path(folder)
        copy_shell(target)
        (target / "shell.qml").write_text(QML)
        bin_dir = target / "bin"
        bin_dir.mkdir()
        (bin_dir / "zzfixture-program").write_text("#!/bin/sh\n")
        (bin_dir / "zzfixture-program").chmod(0o755)
        env = shell_env(target)
        home = target / "shell-home"
        (home / ".local/share/fish").mkdir(parents=True)
        (home / ".local/share/fish/fish_history").write_text(FISH)
        (home / ".bash_history").write_text(BASH)
        (home / ".zsh_history").write_text(ZSH)
        env.update(HOME=str(home), SHELL=f"/usr/bin/{shell}", PATH=f"{bin_dir}:{env['PATH']}",
                   XDG_DATA_HOME=str(home / ".local/share"))
        result = subprocess.run(["qs", "-p", str(target), "--no-color"], env=env,
                                capture_output=True, text=True, timeout=20)
        output = result.stdout + result.stderr
        print(shell, output, sep="\n", end="")
        errors = ("FAIL:", "TypeError:", "ReferenceError:", "Unable to assign", "Binding loop")
        assert result.returncode == 0 and "PASS: commands complete" in output and not any(e in output for e in errors), output

        # The shell outlives the command, where the command left it.
        if shutil.which(shell):
            argv = json.loads(output.split("ARGV: ")[1].splitlines()[0])
            left = subprocess.run(argv, env=env, input="pwd\n", capture_output=True, text=True, timeout=20)
            assert "/usr/share\n" in left.stdout, left
            print(f"PASS: {shell} prompts where the command left it")


if __name__ == "__main__":
    for shell in ("fish", "bash", "zsh"):
        # Only fish has to be there for its history to be read.
        if shell != "fish" or shutil.which("fish"):
            run(shell)
