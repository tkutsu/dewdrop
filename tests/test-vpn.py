#!/usr/bin/env python3
"""The VPN lock follows the route out: shut while it runs through a tunnel, whichever made it."""

import json
import os
import subprocess
import tempfile

from test_support import copy_shell, fixture_root, shell_env

# Answers `ip` as the kernel would for the device in route.json: the route
# out (or none, offline) and every device with its kind. `ip monitor`
# waits, as the real one does between changes.
IP = r'''#!/usr/bin/env python3
import json, sys, time
from pathlib import Path
args = sys.argv[1:]
if args[:1] == ['monitor']:
    time.sleep(3600)
state = json.loads((Path(__file__).parent / 'route.json').read_text())
if 'route' in args:
    if not state['dev']:
        print('RTNETLINK answers: Network is unreachable', file=sys.stderr)
        sys.exit(2)
    print(json.dumps([{'dst': '1.1.1.1', 'dev': state['dev'], 'flags': []}]))
else:
    links = [{'ifname': 'lo', 'link_type': 'loopback'},
             {'ifname': 'wlp9s0', 'link_type': 'ether'},
             {'ifname': 'virbr0', 'link_type': 'ether', 'linkinfo': {'info_kind': 'bridge'}},
             {'ifname': 'wg0-mullvad', 'link_type': 'none', 'linkinfo': {'info_kind': 'wireguard'}},
             {'ifname': 'tun0', 'link_type': 'none', 'linkinfo': {'info_kind': 'tun'}}]
    print(json.dumps(links))
'''

SHELL = r'''import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import qs.src.services
ShellRoot {
    TestCase { id: test; when: false }
    FileView { id: route; path: Quickshell.shellPath('route.json'); printErrors: false }
    function check(ok, message) {
        if (!ok) throw Error(message);
        console.log('PASS: ' + message);
    }
    function via(dev) {
        route.setText(JSON.stringify({dev: dev}));
        route.waitForJob();
        Vpn.refresh();
    }
    Timer {
        interval: 100; running: true
        onTriggered: {
            try {
                test.tryVerify(() => Vpn.via === 'wlp9s0', 2000);
                check(!Vpn.up && Vpn.device === '', 'the Wi-Fi card is no tunnel');
                via('wg0-mullvad');
                test.tryVerify(() => Vpn.up, 2000);
                check(Vpn.device === 'wg0-mullvad', 'a WireGuard device carrying the route is a VPN');
                via('tun0');
                test.tryVerify(() => Vpn.device === 'tun0', 2000);
                check(Vpn.up, 'a tun device carrying the route is a VPN (OpenVPN, userspace WireGuard)');
                via('virbr0');
                test.tryVerify(() => !Vpn.up, 2000);
                check(Vpn.device === '', 'a bridge is no VPN');
                via('');
                test.tryVerify(() => Vpn.via === '', 2000);
                check(!Vpn.up, 'offline is no VPN');
                console.log('PASS: VPN follows the route');
            } catch (error) { console.log('FAIL: ' + error); }
            Qt.quit();
        }
    }
}'''


def main():
    with tempfile.TemporaryDirectory(prefix='quickshell-vpn-') as folder:
        target = fixture_root(folder)
        copy_shell(target)
        (target / 'route.json').write_text(json.dumps({'dev': 'wlp9s0'}))
        (target / 'ip').write_text(IP)
        (target / 'ip').chmod(0o700)
        (target / 'shell.qml').write_text(SHELL)
        env = shell_env(target, PATH=str(target) + os.pathsep + os.environ['PATH'])
        result = subprocess.run(['qs', '-p', str(target), '--no-color'], env=env,
                                capture_output=True, text=True, timeout=30)
        output = result.stdout + result.stderr
        print(output, end='')
        errors = ('FAIL:', 'ReferenceError:', 'TypeError:', 'Binding loop', 'Failed to load configuration')
        ok = 'PASS: VPN follows the route' in output and not any(error in output for error in errors)
        return 0 if ok else 1


if __name__ == '__main__':
    raise SystemExit(main())
