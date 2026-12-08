#!/usr/bin/env python3
"""Verify a Bluetooth connect that ends unconnected is remembered and shown."""

import subprocess
import tempfile

from test_support import copy_shell, fixture_root, shell_env


SHELL = r'''import QtQuick
import Quickshell
import Quickshell.Bluetooth as BlueZ
import qs.src.services
ShellRoot {
    QtObject {
        id: headphones
        property string address: "AA:BB:CC:DD:EE:01"
        property bool paired: true
        property bool connected: false
        property bool pairing: false
        property int state: BlueZ.BluetoothDeviceState.Disconnected
        property bool busy: false
        property int calls: 0
        function connect() {
            calls++;
            state = BlueZ.BluetoothDeviceState.Connecting;
            // BlueZ still paging from the last try refuses at once.
            if (busy) state = BlueZ.BluetoothDeviceState.Disconnected;
        }
        function disconnect() { connected = false; state = BlueZ.BluetoothDeviceState.Disconnected; }
    }
    function check(ok, message) {
        if (!ok) throw Error(message);
        console.log("PASS: " + message);
    }
    Timer {
        interval: 50; running: true
        onTriggered: {
            try {
                Bluetooth.activate(headphones);
                check(headphones.calls === 1 && !Bluetooth.connectFailed(headphones), "connecting is not a failure");
                headphones.state = BlueZ.BluetoothDeviceState.Disconnected;
                check(Bluetooth.connectFailed(headphones), "a connect that times out is remembered");

                headphones.busy = true;
                Bluetooth.activate(headphones);
                check(headphones.calls === 2 && Bluetooth.connectFailed(headphones), "a connect refused at once is remembered");

                headphones.busy = false;
                Bluetooth.activate(headphones);
                check(!Bluetooth.connectFailed(headphones), "trying again clears the failure");
                headphones.connected = true;
                headphones.state = BlueZ.BluetoothDeviceState.Connected;
                check(!Bluetooth.connectFailed(headphones), "a connect that lands is not a failure");

                headphones.state = BlueZ.BluetoothDeviceState.Disconnected;
                headphones.connected = false;
                check(!Bluetooth.connectFailed(headphones), "a later drop is not blamed on the connect");
                console.log("PASS: Bluetooth connect failures");
            } catch (error) { console.log("FAIL: " + error + "\n" + error.stack); }
            Qt.quit();
        }
    }
}'''


def main():
    with tempfile.TemporaryDirectory(prefix='quickshell-bluetooth-connect-') as folder:
        target = fixture_root(folder)
        copy_shell(target)
        service = target / 'src/services/Bluetooth.qml'
        source = service.read_text()
        source = source.replace('import Quickshell.Io', 'import Quickshell.Io\nimport qs.src.services as Mock', 1)
        source = source.replace('BlueZ.Bluetooth.defaultAdapter', 'Mock.MockBluetooth.defaultAdapter')
        service.write_text(source)
        (target / 'src/services/MockBluetooth.qml').write_text(
            'pragma Singleton\nimport QtQuick\nQtObject { property var defaultAdapter: null }\n')
        (target / 'shell.qml').write_text(SHELL)
        result = subprocess.run(['qs', '-p', str(target), '--no-color'], env=shell_env(target),
                                capture_output=True, text=True, timeout=15)
        output = result.stdout + result.stderr
        print(output, end='')
        errors = ('FAIL:', 'ReferenceError:', 'TypeError:', 'Binding loop', 'Failed to load configuration')
        ok = result.returncode == 0 and 'PASS: Bluetooth connect failures' in output \
            and not any(error in output for error in errors)
        return 0 if ok else 1


if __name__ == '__main__':
    raise SystemExit(main())
