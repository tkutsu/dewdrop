import QtQuick
import Quickshell
import qs.src.core
import qs.src.components
import qs.src.services

// The thermometer's popup: the whole machine in three sections — the CPU and
// the memory it is working in, and then the card, which is its own machine.
// Each one is a heading carrying its headline figure, and rows of detail under
// it.
//
// While this is on screen the service polls for the parts only shown here (top
// processes, nvidia-smi); the counter is what tells it to.
Popup {
    id: root

    // The figures sit at the rows' inset; the header is at the top edge every
    // popup's is.
    hPadding: Theme.popupPadding + Theme.popupInset
    spacing: 9

    // A fixed width, and every figure in a mono face. The contents are replaced
    // once a second and a popup that took its width from them would breathe in
    // and out under the pointer; 302 is what the core strip divides into evenly
    // (see cores below).
    readonly property int w: 302
    // One below the rest of the popups rather than at their size: this one is
    // three sections of figures where they are a line or two, and it is the
    // only place where a whole machine has to fit under a pointer. The caption
    // size rather than a number of its own, so it moves when that does.
    readonly property int fontSize: Theme.captionSize
    readonly property int rows: 7

    // The service only samples processes and the card while someone is
    // looking. Counted in as the popup opens: the first detail sample is
    // ~30 ms of /proc in its own processes and ~4 ms of parsing here, so the
    // slide-in has nothing to gain from waiting for it.
    Component.onCompleted: Sys.watchers++
    Component.onDestruction: Sys.watchers--

    function gib(kb) {
        return (kb / 1048576).toFixed(1);
    }

    function mib(mb) {
        return (mb / 1024).toFixed(1);
    }

    // Anything nvidia-smi could not answer for, and a drive with no sensor.
    function num(v, digits) {
        return isNaN(v) ? "—" : v.toFixed(digits ?? 0);
    }

    // A pair of byte counts in one unit, chosen off the larger of the two so
    // "1.0 / 1.8 TiB" does not come back as a four-figure number of gibibytes.
    function space(part, whole) {
        const tib = whole >= 1099511627776;
        const div = tib ? 1099511627776 : 1073741824;
        return `${(part / div).toFixed(1)} / ${(whole / div).toFixed(1)} ${tib ? "TiB" : "GiB"}`;
    }

    function rate(bytes) {
        return (bytes / 1048576).toFixed(1);
    }

    // --- the three shapes every section is built from ------------------------
    component Head: Item {
        id: head

        property string glyph
        property string title
        property string value

        width: root.w
        implicitHeight: name.implicitHeight

        Glyph {
            id: mark
            text: head.glyph
            fontSize: root.fontSize + 2
            implicitHeight: head.height
        }

        PopupText {
            id: name
            x: mark.implicitWidth + 7
            text: head.title
            font.pixelSize: root.fontSize
            font.weight: Font.DemiBold
            // Whatever the figure on the right does not need, less a gap: the
            // left hand side is the part worth cutting, and the only one of the
            // two that can be.
            width: root.w - x - figure.implicitWidth - 10
            elide: Text.ElideRight
        }

        PopupText {
            id: figure
            anchors.right: parent.right
            anchors.baseline: name.baseline
            text: head.value
            font.pixelSize: root.fontSize
            font.weight: Font.DemiBold
        }
    }

    component Line: Item {
        id: line

        property string label
        property string value

        width: root.w
        implicitHeight: key.implicitHeight

        PopupText {
            id: key
            text: line.label
            font.pixelSize: root.fontSize
            color: Theme.label2
            // As above: the figure is measured and the label takes the rest.
            width: root.w - figure.implicitWidth - 10
            elide: Text.ElideRight
        }

        PopupText {
            id: figure
            anchors.right: parent.right
            anchors.baseline: key.baseline
            text: line.value
            font.pixelSize: root.fontSize
        }
    }

    // How full something is, for the two numbers that are a fraction of a fixed
    // total. The track is the pill outline's idea: enough to show what the bar
    // is a part of, quiet enough that an empty one is not a bright line.
    component Meter: Rectangle {
        id: meter

        property real value: 0

        width: root.w
        height: 3
        color: Theme.meterTrack

        Rectangle {
            width: Math.round(meter.width * Math.max(0, Math.min(1, meter.value)))
            height: meter.height
            color: Theme.fg
        }
    }

    // Always `rows` rows, filled or not: the list is rebuilt every second and a
    // popup that grew and shrank a row at a time as processes came and went
    // would move the things under the pointer while it was being read.
    //
    // Each program keeps its own row from one sample to the next, so a change
    // of rank is that row sliding to its new slot. One that drops out of the
    // list fades where it stood, and one that comes in fades in once the slot
    // has cleared, so two names are never drawn over each other.
    component Procs: Item {
        id: procs

        property var model: []
        property bool byCpu: false

        readonly property real step: probe.implicitHeight + 1

        width: root.w
        implicitHeight: root.rows * step - 1

        onModelChanged: sync()

        // `shown` is in no particular order — `rank` places each row — and
        // still holds the rows fading out, until they are gone.
        function sync() {
            const top = procs.model.slice(0, root.rows);
            // Rows of the first fill have no slot to wait for.
            const waits = shown.count > 0;
            const kept = {};
            for (let i = 0; i < shown.count; i++) {
                const name = shown.get(i).name;
                const rank = top.findIndex(p => p.name === name);
                if (rank < 0) {
                    shown.setProperty(i, "gone", true);
                } else {
                    shown.set(i, Object.assign({}, top[rank], { rank: rank, gone: false }));
                    kept[name] = true;
                }
            }
            top.forEach((p, rank) => {
                if (!kept[p.name])
                    shown.append(Object.assign({}, p, { rank: rank, gone: false, waits: waits }));
            });
        }

        function drop(name) {
            for (let i = 0; i < shown.count; i++) {
                if (shown.get(i).name === name && shown.get(i).gone) {
                    shown.remove(i);
                    return;
                }
            }
        }

        ListModel {
            id: shown
        }

        // A row's height, read off an empty one.
        Line {
            id: probe
            visible: false
        }

        Repeater {
            model: shown

            delegate: Line {
                id: row

                required property string name
                required property int n
                required property real cpu
                required property real rss
                required property int rank
                required property bool gone
                required property bool waits

                property bool arrived: false

                y: rank * procs.step
                opacity: arrived && !gone ? 0.9 : 0

                // Placed, not slid, until it shows: the rows are built before
                // the probe has a height, and a step that grew from 1 under
                // them slid the whole list down from the top as it opened.
                Behavior on y {
                    enabled: row.arrived

                    NumberAnimation {
                        duration: Theme.foldMs
                        easing.type: Easing.InOutCubic
                    }
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.fadeMs
                    }
                }

                // Held back for as long as whatever stood here takes to fade.
                Timer {
                    running: true
                    interval: row.waits ? Theme.fadeMs : 0
                    onTriggered: row.arrived = true
                }

                Timer {
                    running: row.gone
                    interval: Theme.fadeMs
                    onTriggered: procs.drop(row.name)
                }

                // A bullet in front of the name, because these rows are the
                // one part of the popup that is not a measurement: every other
                // line pairs a thing with its reading, and these pair a name
                // with whatever that program happens to be holding at the
                // moment. Set the same way round as the rest of the section so
                // the names still line up under each other.
                //
                // A dozen web content processes are one entry with a count on
                // it, so the name has to say how many it stands for.
                label: "• " + (n > 1 ? `${name} ×${n}` : name)
                // A decimal under ten per cent: the bottom of this list is
                // made of small numbers, and rounded to whole ones they are all
                // the same number in a different order.
                value: procs.byCpu ? `${root.num(cpu * 100, cpu < 0.1 ? 1 : 0)} %` : `${root.gib(rss / 1024)} GiB`
            }
        }
    }

    // The title, and the way out to btop (as the bar's right click opens it).
    // Out to the box's inset rather than the figures', as every popup's
    // header is: hung past the edges of a strip the figures' width, so the
    // popup keeps the width the cores divide into.
    Item {
        width: root.w
        height: header.height

        PopupHeader {
            id: header

            x: -Theme.popupInset
            width: root.w + Theme.popupInset * 2
            title: "System Monitor"

            SettingsGear {
                page: "Media & System"
                section: "Thermometer"
            }

            PopupButton {
                readonly property var command: Settings.helper(Settings.monitorCommand, true)

                visible: command.length > 0
                framed: true
                glyph: Theme.glyph.openApp
                name: "Open " + Settings.program(Settings.monitorCommand).split("/").pop()
                onTapped: {
                    OpenPopup.dismiss();
                    Quickshell.execDetached(command);
                }
            }
        }
    }

    NeedsNote {
        x: -Theme.popupInset
        width: root.w + Theme.popupInset * 2
        feature: "System Monitor"
        programs: Settings.monitorCommand ? [Settings.program(Settings.monitorCommand), Tools.terminal] : []
    }

    // --- CPU -----------------------------------------------------------------
    Column {
        spacing: 3

        // Temperatures first and the load beside them, the same way round as
        // the card's heading below. Which sensor is which is in the order, not
        // in a label: Tctl, Tdie, package, then CPU, when available.
        Head {
            glyph: Theme.glyph.cpu
            title: Sys.cpuModel
            value: `${Sys.cpuTemps.map(t => Math.round(t.value) + "°").join(" / ")}   ${Math.round(Sys.cpuUse * 100)} %`
        }

        // One bar per thread. The load a machine is under is not one number —
        // a single thread pinned and every thread pinned are the same 6 % and
        // 100 % apart in what they mean — and sixteen bars say which it is
        // without a legend.
        Row {
            id: cores

            readonly property int count: Math.max(1, Sys.coreUse.length)
            readonly property int gap: 2
            // Integer widths, so sixteen bars are sixteen crisp bars rather
            // than a grey smear on half pixels.
            readonly property int barWidth: Math.floor((root.w - (count - 1) * gap) / count)

            spacing: gap
            visible: Sys.coreUse.length > 0
            bottomPadding: 2
            topPadding: 1

            Repeater {
                model: Sys.coreUse.length

                delegate: Rectangle {
                    required property int index
                    readonly property real modelData: Sys.coreUse[index] ?? 0

                    width: cores.barWidth
                    height: 11
                    color: Theme.meterTrack

                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: Math.round(parent.height * Math.max(0, Math.min(1, parent.modelData)))
                        color: Theme.fg
                        opacity: 0.85
                    }
                }
            }
        }

        Line {
            label: "Clock"
            value: `${Sys.cpuMhz} MHz`
        }

        // The case fans, in the order the board lists them. The card's own fan
        // is in its own section and in per cent, because that is the only way
        // nvidia-smi will say it.
        Line {
            visible: Sys.fans.length > 0
            label: "Fans"
            value: `${Sys.fans.map(f => f.rpm).join(" / ")} rpm`
        }

        Item {
            width: 1
            height: 2
        }

        Procs {
            model: Sys.topCpu
            byCpu: true
        }
    }

    // --- memory --------------------------------------------------------------
    Column {
        spacing: 3

        Head {
            glyph: Theme.glyph.ram
            title: "RAM"
            value: `${root.gib(Sys.memUsed)} / ${root.gib(Sys.memTotal)} GiB`
        }

        Meter {
            value: Sys.memTotal > 0 ? Sys.memUsed / Sys.memTotal : 0
        }

        Line {
            label: `Cache ${root.gib(Sys.memCache)} GiB`
            value: Sys.swapTotal > 0 ? `Swap ${root.gib(Sys.swapUsed)} / ${root.gib(Sys.swapTotal)}` : ""
        }

        Item {
            width: 1
            height: 2
        }

        Procs {
            model: Sys.topMem
        }
    }

    // --- GPU -----------------------------------------------------------------
    Column {
        id: gpuSection

        spacing: 3
        visible: Sys.gpu !== null

        // Stood in for while it is null so the bindings below have something to
        // read; the section is not on screen until it is real.
        readonly property var gpu: Sys.gpu ?? ({})

        Head {
            glyph: Theme.glyph.gpu
            title: gpuSection.gpu.name ?? ""
            value: `${root.num(gpuSection.gpu.temp)}°   ${root.num(gpuSection.gpu.util)} %`
        }

        // A meter under the heading, the way the other two sections have one:
        // the CPU's is its cores and RAM's is how much of it is gone. The
        // card's is its clock against the ceiling it is allowed — what a GPU
        // is doing is how hard it is being run, and its vram is mostly a
        // number that was claimed once and stays claimed. The figure the bar
        // is drawn from leads the lines under it, as in the other two.
        Meter {
            value: gpuSection.gpu.clockMax > 0 ? gpuSection.gpu.clock / gpuSection.gpu.clockMax : 0
        }

        Line {
            label: "Clock"
            value: `${root.num(gpuSection.gpu.clock)} / ${root.num(gpuSection.gpu.clockMax)} MHz`
        }

        Line {
            label: "Memory Clock"
            value: `${root.num(gpuSection.gpu.memClock)} MHz`
        }

        Line {
            label: "VRAM"
            value: `${root.mib(gpuSection.gpu.memUsed)} / ${root.mib(gpuSection.gpu.memTotal)} GiB`
        }

        Line {
            label: `Fan ${root.num(gpuSection.gpu.fan)} %`
            value: `${root.num(gpuSection.gpu.power, 1)} / ${root.num(gpuSection.gpu.powerMax)} W`
        }
    }

    // --- the disks -----------------------------------------------------------
    // One block per drive rather than one section for all of them: a disk is a
    // piece of hardware with its own temperature and its own load, the same way
    // the card above is, and two drives in one list would need a column of
    // names to say which figure belonged to which.
    //
    // The heading carries what the other headings carry — how warm it is and
    // how hard it is being worked — and the meter below is the one thing a disk
    // has that nothing else here does: how much of it is already spent. That is
    // the figure worth a bar, because it is the one that only ever goes one way.
    Repeater {
        model: Sys.drives.length

        delegate: Column {
            id: drive

            required property int index
            readonly property var modelData: Sys.drives[index] ?? ({})

            spacing: 3

            Head {
                glyph: Theme.glyph.disk
                title: drive.modelData.model
                value: `${root.num(drive.modelData.temp)}°   ${Math.round(drive.modelData.util * 100)} %`
            }

            // A disk with nothing mounted off it — an empty one, or one whose
            // filesystems this user cannot see — has a size and no answer about
            // what is on it. Its heading and its traffic are still worth having.
            Meter {
                visible: drive.modelData.total > 0
                value: drive.modelData.total > 0 ? (drive.modelData.total - drive.modelData.free) / drive.modelData.total : 0
            }

            Line {
                visible: drive.modelData.total > 0
                label: "Free"
                value: root.space(drive.modelData.free, drive.modelData.total)
            }

            Line {
                label: "Read / Write"
                value: `${root.rate(drive.modelData.read)} / ${root.rate(drive.modelData.write)} MiB/s`
            }
        }
    }
}
