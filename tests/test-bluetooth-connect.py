#!/usr/bin/env python3
"""Verify one click to connect a Bluetooth device: busy refusals are retried, failures shown."""

import os
import subprocess
import tempfile

from test_support import copy_shell, fixture_root, shell_env


SHELL = r'''import QtQuick
import QtTest
import Quickshell
import Quickshell.Bluetooth as BlueZ
import qs.src.services
ShellRoot {
    id: root
    TestCase { id: test; when: false }
    QtObject {
        id: headphones
        property string address: "AA:BB:CC:DD:EE:01"
        property string name: "Headphones"
        property bool paired: true
        property bool connected: false
        property bool pairing: false
        property bool trusted: false
        property int state: BlueZ.BluetoothDeviceState.Disconnected
        // BlueZ still paging from an earlier try refuses at once.
        property bool busy: false
        property int calls: 0
        function connect() {
            calls++;
            state = BlueZ.BluetoothDeviceState.Connecting;
            if (busy) state = BlueZ.BluetoothDeviceState.Disconnected;
        }
        function disconnect() { connected = false; state = BlueZ.BluetoothDeviceState.Disconnected; }
        function pair() { pairing = true; }
        function cancelPair() { pairing = false; }
    }
    QtObject {
        id: adapter
        property string dbusPath: "/org/bluez/hci9"
        property bool enabled: true
        property bool discovering: false
        property QtObject devices: QtObject { property var values: [headphones] }
    }
    function check(ok, message) {
        if (!ok) throw Error(message);
        console.log("PASS: " + message);
    }
    function until(predicate, message) {
        test.tryVerify(predicate, 2000, message);
        console.log("PASS: " + message);
    }
    function reset() {
        headphones.busy = false;
        headphones.connected = false;
        headphones.state = BlueZ.BluetoothDeviceState.Disconnected;
        until(() => !Bluetooth.connecting(headphones), "idle again");
        Bluetooth.failed = ({});
        headphones.calls = 0;
    }
    Timer {
        interval: 50; running: true
        onTriggered: {
            try {
                Mock.MockBluetooth.defaultAdapter = adapter;
                Bluetooth.powered = true;
                Bluetooth.refusedMs = 200;
                Bluetooth.retryMs = 50;
                Bluetooth.connectWindowMs = 600;

                Bluetooth.activate(headphones);
                check(headphones.calls === 1 && Bluetooth.connecting(headphones) && !Bluetooth.connectFailed(headphones), "connecting is not a failure");
                Bluetooth.activate(headphones);
                check(headphones.calls === 1, "a click while connecting joins the attempt");
                test.wait(250);
                headphones.state = BlueZ.BluetoothDeviceState.Disconnected;
                check(Bluetooth.connectFailed(headphones) && !Bluetooth.connecting(headphones), "a connect that times out fails without retrying");
                test.wait(100);
                check(headphones.calls === 1, "a timed-out connect is not tried again");
                reset();

                headphones.busy = true;
                Bluetooth.activate(headphones);
                check(Bluetooth.connecting(headphones) && !Bluetooth.connectFailed(headphones), "a busy refusal still reads as connecting");
                until(() => headphones.calls >= 3, "a busy refusal is tried again");
                check(Bluetooth.connecting(headphones), "connecting holds across retries");
                const calls = headphones.calls;
                Bluetooth.activate(headphones);
                check(headphones.calls === calls, "a click while retrying joins the attempt");
                headphones.busy = false;
                until(() => headphones.state === BlueZ.BluetoothDeviceState.Connecting, "the retry reaches BlueZ once it is free");
                headphones.connected = true;
                headphones.state = BlueZ.BluetoothDeviceState.Connected;
                check(!Bluetooth.connecting(headphones) && !Bluetooth.connectFailed(headphones), "a retried connect that lands is not a failure");
                headphones.disconnect();
                check(!Bluetooth.connectFailed(headphones), "a later drop is not blamed on the connect");
                reset();

                headphones.busy = true;
                Bluetooth.activate(headphones);
                until(() => Bluetooth.connectFailed(headphones), "refusals past the window fail");
                check(!Bluetooth.connecting(headphones), "a failed click stops retrying");
                const last = headphones.calls;
                test.wait(150);
                check(headphones.calls === last, "no retries after the window");
                Bluetooth.activate(headphones);
                check(headphones.calls === last + 1 && !Bluetooth.connectFailed(headphones), "clicking again starts a fresh attempt");
                until(() => headphones.calls >= last + 2, "the fresh attempt retries too");
                headphones.connected = true;
                headphones.state = BlueZ.BluetoothDeviceState.Connected;
                test.wait(150);
                check(!Bluetooth.connecting(headphones) && !Bluetooth.connectFailed(headphones), "a device that connects by itself ends the retries");
                reset();

                headphones.busy = true;
                Bluetooth.activate(headphones);
                Bluetooth.powered = false;
                until(() => !Bluetooth.connecting(headphones), "turning Bluetooth off ends the retries");
                check(!Bluetooth.connectFailed(headphones), "turning Bluetooth off is not a failure");
                Bluetooth.powered = true;
                reset();

                headphones.paired = false;
                Bluetooth.activate(headphones);
                check(headphones.pairing && !Bluetooth.connectFailed(headphones), "pairing is not a failure");
                headphones.pairing = false;
                check(Bluetooth.connectFailed(headphones), "a pairing that ends unpaired fails");
                Bluetooth.activate(headphones);
                check(headphones.pairing && !Bluetooth.connectFailed(headphones), "clicking again pairs afresh");
                Bluetooth.activate(headphones);
                check(!headphones.pairing && !Bluetooth.connectFailed(headphones), "calling a pairing off is not a failure");
                Bluetooth.activate(headphones);
                headphones.paired = true;
                check(headphones.trusted && headphones.calls === 1 && Bluetooth.connecting(headphones), "a paired device connects");
                headphones.pairing = false;
                headphones.state = BlueZ.BluetoothDeviceState.Disconnected;
                headphones.busy = true;
                until(() => Bluetooth.connectFailed(headphones), "a connect after pairing that comes to nothing fails");
                console.log("PASS: Bluetooth connect attempts");
            } catch (error) { console.log("FAIL: " + error + "\n" + error.stack); }
            Mock.MockBluetooth.defaultAdapter = null;
            test.wait(50);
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
        (target / 'shell.qml').write_text(SHELL.replace('import qs.src.services\n', 'import qs.src.services\nimport qs.src.services as Mock\n', 1))
        # Power probes go to a busctl that knows nothing, so the test's own
        # `powered` stands.
        (target / 'busctl').write_text('#!/bin/sh\nexit 1\n')
        (target / 'busctl').chmod(0o700)
        env = shell_env(target, PATH=str(target) + os.pathsep + os.environ['PATH'])
        result = subprocess.run(['qs', '-p', str(target), '--no-color'], env=env,
                                capture_output=True, text=True, timeout=20)
        output = result.stdout + result.stderr
        print(output, end='')
        errors = ('FAIL:', 'ReferenceError:', 'TypeError:', 'Binding loop', 'Unable to assign', 'used before its declaration', 'Failed to load configuration')
        ok = result.returncode == 0 and 'PASS: Bluetooth connect attempts' in output \
            and not any(error in output for error in errors)
        return 0 if ok else 1


if __name__ == '__main__':
    raise SystemExit(main())
