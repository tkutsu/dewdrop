pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.src.core

// What is plugged in that can be taken out again: USB sticks, card readers,
// an e-reader, a phone that mounts as a disk. And the batteries of wired
// things that report one (a Logitech receiver's mouse, a phone UPower knows);
// the Bluetooth popup already has the wireless ones.
//
// udiskie still runs, trayless, to mount what arrives. This only reads lsblk
// and hands safe removal to udisksctl, which unmounts every filesystem on the
// drive and then powers it down, so it can be pulled out without a write cut
// short.
Singleton {
    id: root

    // [{ disk, name, size, used, total, volumes: [{ path, mounted, mountpoint }], unlocked: [path] }]
    property var drives: []
    // The disks being taken out, by path, for the row's spinner and the
    // bar's eject face. One powered off stays here until it has left the
    // list (or a few seconds pass), so it is never shown back as in.
    property var ejecting: ({})
    property var _powered: []

    readonly property var batteries: UPower.devices.values.filter(d => d.isPresent && !d.isLaptopBattery && d.type !== UPowerDeviceType.LinePower && !d.nativePath.includes("bluez"))

    readonly property bool present: drives.length > 0 || batteries.length > 0

    function eject(drive): void {
        if (root.ejecting[drive.disk])
            return;
        root.ejecting = Object.assign({}, root.ejecting, { [drive.disk]: true });
        ejector.createObject(root, { drive }).running = true;
    }

    // Into the file manager, or mounted first when nothing on it is.
    function open(drive): void {
        const mounted = drive.volumes.find(v => v.mounted);
        if (mounted)
            Quickshell.execDetached(Settings.inFileManager(mounted.mountpoint));
        else
            root.mount(drive);
    }

    // An unmounted volume on a drive that udiskie left alone (one it could
    // not mount, or one unmounted by hand).
    function mount(drive): void {
        for (const v of drive.volumes)
            if (!v.mounted)
                Quickshell.execDetached(["udisksctl", "mount", "--no-user-interaction", "-b", v.path]);
        settle.restart();
    }

    function notify(title: string, body: string): void {
        Notify.send(title, body, ["-i", "drive-removable-media"]);
    }

    // Every filesystem off it, then the power: one script so that a busy
    // volume stops the power-off rather than racing it.
    Component {
        id: ejector

        Process {
            id: proc

            required property var drive

            // An open container holds its partition busy, so it is locked
            // again once its filesystem is off: "lock:" marks those.
            command: ["sh", "-c", 'disk=$1; shift; for v; do case $v in lock:*) udisksctl lock --no-user-interaction -b "${v#lock:}" || exit 1 ;; *) udisksctl unmount --no-user-interaction -b "$v" || exit 1 ;; esac; done; udisksctl power-off --no-user-interaction -b "$disk"', "sh", drive.disk]
                .concat(drive.volumes.filter(v => v.mounted).map(v => v.path), (drive.unlocked ?? []).slice().reverse().map(p => "lock:" + p))
            stderr: StdioCollector {
                id: err
            }
            onExited: function (code) {
                if (code === 0) {
                    root.notify(`${proc.drive.name} can be unplugged`, "");
                    root._powered = root._powered.concat(proc.drive.disk);
                    lingering.restart();
                } else {
                    root.notify(`Could not remove ${proc.drive.name}`, err.text.trim().split(": ").pop());
                    root.release([proc.drive.disk]);
                }
                root.refresh();
                proc.destroy();
            }
        }
    }

    function release(disks): void {
        if (disks.length === 0)
            return;
        const next = Object.assign({}, root.ejecting);
        for (const disk of disks)
            delete next[disk];
        root.ejecting = next;
        root._powered = root._powered.filter(d => !disks.includes(d));
    }

    // A drive that stays listed once powered off (some readers do).
    Timer {
        id: lingering
        interval: 4000
        onTriggered: root.release(root._powered)
    }

    function refresh(): void {
        if (!lsblk.running)
            lsblk.running = true;
    }

    Process {
        id: lsblk

        // --tree, or the partitions come as a flat list beside their disk:
        // lsblk only nests them by itself when NAME is one of the columns.
        command: ["lsblk", "-J", "--tree", "-b", "-o", "PATH,TYPE,TRAN,RM,HOTPLUG,SIZE,LABEL,VENDOR,MODEL,FSTYPE,FSSIZE,FSUSED,MOUNTPOINT"]
        running: true
        stdout: StdioCollector {
            // The list first, then the disks gone from it, so the bar
            // sees the last one leave while it still reads as ejecting.
            onStreamFinished: {
                root.drives = root.parse(text);
                root.release(root._powered.filter(disk => !root.drives.some(d => d.disk === disk)));
            }
        }
    }

    // A disk that can be taken out, and every filesystem on it: the disk
    // itself when it has no partition table (a Kobo, most cameras), or its
    // partitions. An empty card reader is size 0 and is left out.
    function parse(text: string): var {
        let devices;
        try {
            devices = JSON.parse(text).blockdevices;
        } catch (e) {
            return root.drives;
        }
        return devices.filter(d => d.type === "disk" && d.size > 0 && (d.tran === "usb" || d.rm || d.hotplug)).map(d => {
            // A hybrid ISO stick reads as iso9660 on the disk and on its first
            // partition alike; only the partition is the one to mount.
            // A locked container is no filesystem yet (udiskie asks for its
            // passphrase); unlocked, the filesystem is the device inside it.
            const volumes = root.leaves(d).filter(v => v.fstype && v.fstype !== "swap" && v.fstype !== "crypto_LUKS");
            const mounted = volumes.filter(v => v.mountpoint);
            const label = volumes.map(v => v.label).find(l => l);
            const model = [d.vendor, d.model].filter(s => s).map(s => s.trim()).join(" ");
            return {
                disk: d.path,
                name: label || model || d.path,
                size: d.size,
                used: mounted.reduce((sum, v) => sum + (v.fsused ?? 0), 0),
                total: mounted.reduce((sum, v) => sum + (v.fssize ?? 0), 0),
                volumes: volumes.map(v => ({ path: v.path, mounted: !!v.mountpoint, mountpoint: v.mountpoint ?? "" })),
                unlocked: root.unlocked(d)
            };
        });
    }

    // What holds the filesystems: the device itself, or whatever is at the
    // bottom of its partitions and the containers unlocked on them.
    function leaves(device) {
        const children = device.children ?? [];
        return children.length ? children.reduce((all, child) => all.concat(root.leaves(child)), []) : [device];
    }

    // The encrypted containers on a device that are open, innermost last.
    function unlocked(device) {
        const children = device.children ?? [];
        const open = device.fstype === "crypto_LUKS" && children.length ? [device.path] : [];
        return children.reduce((all, child) => all.concat(root.unlocked(child)), open);
    }

    // A drive arriving or leaving is a block uevent; a beat after one, once
    // the partitions have turned up and udiskie has mounted them, look again.
    Process {
        id: monitor
        running: true
        command: ["setpriv", "--pdeathsig", "TERM", "--", "udevadm", "monitor", "--udev", "--subsystem-match=block"]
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
        interval: 800
        onTriggered: root.refresh()
    }

    // Mounting and filling a drive raise no uevent; refresh its usage while
    // the Devices popup is open, including immediately on opening.
    Timer {
        interval: 5000
        repeat: true
        triggeredOnStart: true
        running: root.drives.length > 0 && OpenPopup.owner?.settingsKey === "drives"
        onTriggered: root.refresh()
    }
}
