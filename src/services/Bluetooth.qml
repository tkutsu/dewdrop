pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Bluetooth as BlueZ
import Quickshell.Io
import qs.src.core

// The Bluetooth radio and the devices it knows, straight from BlueZ over
// D-Bus: what blueman-applet ran a whole tray app to say.
//
// Qualified, because this file is itself called Bluetooth and so is the
// module's singleton.
//
// Nothing here can pair a device that asks for a PIN. That needs an agent to
// type it into, and blueman's was the one this machine had. Headphones, pads
// and mice pair without one; for the rest there is bluetoothctl.
Singleton {
    id: root

    readonly property var adapter: BlueZ.Bluetooth.defaultAdapter
    readonly property bool present: !!adapter
    readonly property bool on: !!adapter && (powered ?? adapter.enabled)
    readonly property bool scanning: adapter?.discovering ?? false

    // Adapter recreation on resume can leave Quickshell's enabled cache stale.
    // Read BlueZ directly, including while off, so external toggles recover too.
    property var powered: null
    property bool powerRefreshPending: false

    onAdapterChanged: {
        powered = null;
        Qt.callLater(root.refreshPower);
    }
    Component.onCompleted: refreshPower()

    // Coalesce changes during a probe so its old reply cannot swallow a newer power state.
    function refreshPower(): void {
        if (!adapter)
            return;
        if (powerProbe.running) {
            root.powerRefreshPending = true;
            return;
        }
        root.powerRefreshPending = false;
        powerProbe.queriedAdapter = adapter;
        powerProbe.command = ["busctl", "--system", "--timeout=2", "get-property", "org.bluez", adapter.dbusPath, "org.bluez.Adapter1", "Powered"];
        powerProbe.running = true;
    }

    Connections {
        target: WallClock
        function onWokeUp() { root.refreshPower(); }
    }

    Connections {
        target: root.adapter
        function onEnabledChanged() { root.refreshPower(); }
    }

    Process {
        id: powerProbe
        property var queriedAdapter: null
        stdout: StdioCollector {}
        onExited: function (code) {
            const refreshAgain = root.powerRefreshPending || queriedAdapter !== root.adapter;
            root.powerRefreshPending = false;
            if (refreshAgain) {
                Qt.callLater(root.refreshPower);
                return;
            }
            const value = stdout.text.trim();
            if (code === 0 && (value === "b true" || value === "b false"))
                root.powered = value === "b true";
        }
    }

    Process {
        id: powerSetter
        onExited: function (code) {
            if (code !== 0)
                console.warn("Could not set Bluetooth power:", code);
            root.refreshPower();
        }
    }

    // Paired devices always, and the ones only seen while scanning once they
    // have a name: an address alone is nothing anyone recognises. Connected
    // first and then by name, so the list only reorders when something
    // connects or pairs, never under the pointer for no reason.
    readonly property var devices: (adapter?.devices.values ?? []).filter(d => d.paired || (root.scanning && d.deviceName !== "")).sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || a.name.localeCompare(b.name))

    readonly property var connected: devices.filter(d => d.connected)

    // Off, on, or on with something connected: whether the headphones are
    // there is worth a glance, and which device it is stays the popup's.
    readonly property string icon: !on ? Theme.glyph.bluetoothOff
        : connected.length > 0 ? Theme.glyph.bluetoothConnected : Theme.glyph.bluetooth

    function toggle(): void {
        if (adapter && !powerSetter.running) {
            // Bypass enabled's cached-value no-op when it disagrees with BlueZ.
            powerSetter.command = ["busctl", "--system", "--timeout=2", "set-property", "org.bluez", adapter.dbusPath, "org.bluez.Adapter1", "Powered", "b", on ? "false" : "true"];
            powerSetter.running = true;
        }
    }

    function scan(wanted: bool): void {
        if (adapter && (root.on || !wanted))
            adapter.discovering = wanted;
    }

    // One click does whatever the row is waiting for: drop it, bring it
    // back, stop a pairing that is going nowhere, or pair it.
    function activate(device): void {
        root.markFailed(device.address, false);
        if (device.connected)
            device.disconnect();
        else if (device.paired)
            connect(device);
        else if (device.pairing)
            device.cancelPair();
        else
            pair(device);
    }

    // Addresses whose last connect ended without a connection: headphones
    // still in their case, or held by a phone. Quickshell only logs why, and
    // a row that quietly goes back to Connect reads as nothing having
    // happened. A device that turns up connected after all wins over it.
    property var failed: ({})

    function connectFailed(device): bool {
        return !device.connected && !!root.failed[device.address];
    }

    function markFailed(address: string, value: bool): void {
        if (!!root.failed[address] === value)
            return;
        const next = Object.assign({}, root.failed);
        if (value)
            next[address] = true;
        else
            delete next[address];
        root.failed = next;
    }

    // Connecting while BlueZ pages the device, then back to Disconnected
    // if it never answered (25 s) or BlueZ was still busy with the last try.
    function connect(device): void {
        const address = device.address;
        root.markFailed(address, false);
        const settle = () => {
            if (device.state === BlueZ.BluetoothDeviceState.Connecting)
                return;
            device.stateChanged.disconnect(settle);
            root.markFailed(address, !device.connected);
        };
        device.stateChanged.connect(settle);
        device.connect();
        settle();
    }

    // Paired is not connected, and a device that has just been paired is
    // one somebody wants to use. Trusted too, so it can reconnect on its
    // own next time rather than waiting for this popup.
    property var pairCleanup: ({})

    function pair(device): void {
        const key = device.address;
        if (root.pairCleanup[key])
            root.pairCleanup[key]();
        let done;
        const cleanup = () => {
            device.pairedChanged.disconnect(done);
            device.pairingChanged.disconnect(done);
            delete root.pairCleanup[key];
        };
        done = () => {
            if (device.paired) {
                cleanup();
                device.trusted = true;
                device.connect();
            } else if (!device.pairing) {
                cleanup();
            }
        };
        root.pairCleanup[key] = cleanup;
        device.pairedChanged.connect(done);
        device.pairingChanged.connect(done);
        device.pair();
    }

    // 0..100, or -1 for a device that does not report one.
    function battery(device): int {
        return device.batteryAvailable ? Math.round(device.battery * 100) : -1;
    }
}
