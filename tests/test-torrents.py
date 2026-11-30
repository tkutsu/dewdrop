#!/usr/bin/env python3
"""qBittorrent's progress comes from its Web UI, read from its own config."""

from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import subprocess
import tempfile
import threading

from test_support import fixture_root, copy_shell, shell_env

TORRENTS = [
    {"state": "downloading", "size": 300, "progress": 0.5},
    {"state": "stalledDL", "size": 100, "progress": 0.0},
    {"state": "stoppedDL", "size": 900, "progress": 0.1},
    {"state": "uploading", "size": 500, "progress": 1.0},
    {"state": "error", "size": 1000, "progress": 0.5},
]
# The second request finds every download stopped, one of them under
# qBittorrent 4's name for it.
HALTED = [
    {"state": "stoppedDL", "size": 900, "progress": 0.1},
    {"state": "pausedDL", "size": 200, "progress": 0.25},
    {"state": "uploading", "size": 500, "progress": 1.0},
]
REPLIES = [TORRENTS, HALTED]

QML = r'''import QtQuick
import QtTest
import Quickshell
import qs.src.services
ShellRoot {
    TestCase { id: test; when: false }
    function check(ok, why) { console.log((ok ? "PASS: " : "FAIL: ") + why); }
    Timer {
        interval: 100; running: true
        onTriggered: {
            check(Torrents.movingIn("DL speed: 5.3 MiB/s\nUP speed: 0 B/s"), "a download rate counts as downloading");
            check(!Torrents.movingIn("DL speed: 0 B/s\nUP speed: 12 KiB/s"), "an upload alone does not");
            check(!Torrents.movingIn(""), "no tooltip is not downloading");

            test.tryVerify(() => Torrents.webUi, 2000);
            check(Torrents.base === "http://127.0.0.1:PORT", "the address comes from qBittorrent's config");

            Torrents.fetch();
            test.tryVerify(() => Torrents.progress >= 0, 4000);
            check(Math.abs(Torrents.progress - 740 / 1800) < 1e-9 && !Torrents.halted, "progress covers every torrent but a broken one: " + Torrents.progress);

            Torrents.progress = -1;
            Torrents.fetch();
            test.tryVerify(() => Torrents.progress >= 0, 4000);
            check(Torrents.halted && Math.abs(Torrents.progress - 640 / 1600) < 1e-9, "with every download stopped or paused, the fill stays, halted: " + Torrents.progress);

            Torrents.progress = -1;
            Torrents.conf = Torrents.conf.replace("PORT", "1");
            Torrents.fetch();
            test.tryVerify(() => Torrents.refused, 4000);
            check(Torrents.progress === -1, "an unreachable Web UI leaves the magnet empty");

            Torrents.conf = "[Preferences]\nWebUI\\Enabled=true\nWebUI\\Port=9\n";
            check(Torrents.webUi && Torrents.base === "http://127.0.0.1:9", "older versions' WebUI keys under [Preferences] count too");

            Torrents.conf = "[AddNewTorrentDialog]\nEnabled=true\n[Preferences]\n";
            check(!Torrents.webUi, "another section's Enabled is not the Web UI's");
            Qt.quit();
        }
    }
}
'''


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        reply = REPLIES.pop(0) if len(REPLIES) > 1 else REPLIES[0]
        body = json.dumps(reply).encode() if self.path == "/api/v2/torrents/info" else b"Forbidden"
        self.send_response(200 if body != b"Forbidden" else 403)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


def main():
    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    port = server.server_address[1]
    threading.Thread(target=server.serve_forever, daemon=True).start()
    try:
        with tempfile.TemporaryDirectory(prefix="qs-torrents-") as folder:
            target = fixture_root(folder)
            copy_shell(target)
            conf = target / "config" / "qBittorrent" / "qBittorrent.conf"
            conf.parent.mkdir(parents=True, exist_ok=True)
            conf.write_text(f"[AddNewTorrentDialog]\nEnabled=false\n\n[WebUI]\nAddress=127.0.0.1\nEnabled=true\nPort={port}\n")
            (target / "shell.qml").write_text(QML.replace("PORT", str(port)))
            result = subprocess.run(["qs", "-p", str(target), "--no-color"], env=shell_env(target),
                                    capture_output=True, text=True, timeout=30)
            output = result.stdout + result.stderr
            print("\n".join(line for line in output.splitlines() if "qml:" in line or "rror" in line))
            assert output.count("PASS:") == 9 and "FAIL:" not in output, output
    finally:
        server.shutdown()


if __name__ == "__main__":
    main()
