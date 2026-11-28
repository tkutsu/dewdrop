#!/usr/bin/env python3
"""The clock's world map: zones read, hover snapping, pin and unpin by map or name, wheeling through the day."""

import os
import subprocess
import tempfile

from test_support import copy_shell, fixture_root, shell_env

ZONES = """#!/bin/sh
cat <<'EOF'
local Europe/Athens
synced no
+3758+02343 Europe/Athens +0200
+3541+13946 Asia/Tokyo +0900
+5130-00007 Europe/London +0000
+4043-07400 America/New_York -0500
+2232+08822 Asia/Kolkata +0530
EOF
for zone in "$@"; do printf -- '- %s +0300\n' "$zone"; done
"""

QML = '''import QtQuick
import QtTest
import Quickshell
import qs.src.core
import qs.src.bar
import qs.src.components
import qs.src.modules
import qs.src.services
import "src/lib/Zones.js" as Lib
ShellRoot {
    FloatingWindow {
        id: bar
        implicitWidth: 1200; implicitHeight: 100
        QtObject { id: drawer; property bool out: false }
        Item { id: wallpaperImage }
        Pill {
            id: clockPill
            drawsSlab: false
            place: 'centre'
            Clock { id: clock; pinKey: "time" }
        }
        TestCase {
            id: test
            when: false
            function check(ok, why) { if (!ok) throw Error(why); }
            function find(item, test) {
                if (test(item))
                    return item;
                for (const child of Array.from(item.children ?? [])) {
                    const found = find(child, test);
                    if (found)
                        return found;
                }
                return null;
            }
            function run() {
                Settings.user = {timeFormat: 'HH:mm', worldClocks: ['Asia/Kolkata']};
                tryVerify(() => Zones.loaded, 5000);
                check(Zones.zones.length === 5 && Zones.local === 'Europe/Athens' && Zones.here?.city === 'Athens', 'zones and here are read');
                check(Zones.synced === false, 'an unsynced clock is noticed');
                check(Zones.zone('Asia/Kolkata').offset === 330 && Zones.zone('America/New_York').offset === -300, 'offsets are minutes east');
                check(Zones.pinned.length === 1 && Zones.pinned[0].city === 'Kolkata' && Zones.pinned[0].offset === 330, 'a tz name alone pins its own city');
                Settings.set('worldClocks', []);

                OpenPopup.set(clock); wait(450);
                const popup = clock.popupItem;
                check(popup?.opened, 'the clock opens');
                const map = find(popup.contentItem ?? popup, item => item.scrolled !== undefined && item.nearest !== undefined);
                check(map !== null && map.width === Theme.popupWideWidth && map.height === 160, 'the map is the wide width, 2.5:1');
                const note = find(popup.contentItem ?? popup, item => item.warn === true && item.visible && item.text.indexOf('not synced') >= 0);
                check(note !== null, 'the sync warning shows');

                const tokyo = Lib.spot(Zones.zone('Asia/Tokyo'));
                mouseMove(map, tokyo.x * map.width + 3, tokyo.y * map.height + 2); wait(50);
                check(map.hovered?.zone === 'Asia/Tokyo', 'pointing near Tokyo finds Tokyo');
                const caption = find(popup.contentItem ?? popup, item => typeof item.text === 'string' && item.text.indexOf('Tokyo · ') === 0);
                check(caption !== null && caption.text.indexOf('+7h') > 0 && caption.text.indexOf('Click to pin') > 0, 'the caption reads its time and gap: ' + caption?.text);
                mouseMove(map, map.width * 0.02, map.height * 0.9); wait(50);
                check(map.hovered === null, 'the open sea finds nothing');

                mouseClick(map, tokyo.x * map.width, tokyo.y * map.height); wait(50);
                check(Settings.worldClocks.length === 1 && Settings.worldClocks[0].city === 'Tokyo' && Settings.worldClocks[0].zone === 'Asia/Tokyo'
                    && Zones.pinned.length === 1, 'a click pins the city');
                const london = Lib.spot(Zones.zone('Europe/London'));
                mouseClick(map, london.x * map.width, london.y * map.height); wait(100);
                check(Settings.worldClocks.map(pin => pin.city).join(',') === 'Tokyo,London', 'pins keep their order');
                const unpin = popup.keyTargets().find(item => item.name === 'Unpin Tokyo');
                check(unpin !== undefined, 'each row can unpin its own city');
                check(clock.tooltip.indexOf('Tokyo · ') === 0 && clock.tooltip.indexOf('London · ') > 0, 'the module tooltip lists pinned cities');

                const start = popup.moment;
                mouseWheel(map, map.width / 2, map.height / 2, 0, 120); wait(50);
                check(popup.shift === 15 && popup.moment === start + 900000, 'a notch up is a quarter of an hour later');
                mouseWheel(map, map.width / 2, map.height / 2, 0, -360); wait(50);
                check(popup.shift === -30, 'down goes back: ' + popup.shift);
                const now = popup.keyTargets().find(item => item.name === 'Back to now');
                check(now !== undefined && now.visible, 'a wheeled map offers Now');
                now.tapped(); wait(450);
                check(popup.shift === 0, 'Now comes back to the present');
                mouseWheel(map, map.width / 2, map.height / 2, 0, 240); wait(50);
                check(popup.shift === 30, 'wheeled again');
                if (SHOT !== '') {
                    mouseMove(map, tokyo.x * map.width, tokyo.y * map.height); wait(100);
                    grabImage(popup.contentItem ?? popup).save(SHOT);
                }

                unpin.tapped(); wait(450);
                check(Settings.worldClocks.map(pin => pin.city).join(',') === 'London', 'the row unpins its city');

                popup.typed = 'Constantinople';
                tryVerify(() => popup.found.length > 0, 3000);
                check(popup.found[0].city === 'Istanbul' && popup.found[0].zone === 'Europe/Istanbul', 'an old name finds the city: ' + popup.found[0]?.city);
                popup.typed = 'Κωνσταντινούπολη';
                check(popup.found[0]?.city === 'Istanbul', 'so does its Greek name, accents and all');
                if (SHOT !== '') {
                    popup.typed = 'san';
                    wait(200);
                    grabImage(popup.contentItem ?? popup).save(SHOT.replace(/\\.png$/, '-search.png'));
                }
                popup.typed = 'Αθήνα';
                check(popup.found[0]?.city === 'Athens', 'Athens in Greek');
                popup.typed = 'Qwzxv';
                check(popup.found.length === 0, 'nothing for a name no city has');
                const field = find(popup.contentItem ?? popup, item => item.Accessible?.name === 'Add a city' && item.cursorDelegate !== undefined);
                check(field !== null, 'the clock has a city field');
                popup.typed = '';
                mouseClick(field, 10, field.height / 2); wait(50);
                check(field.focus && popup.keyInput === field, 'clicking the field takes the keys');
                // The bar forwards its keys to the field (Popup.keyInput); this
                // fixture has no bar, so the text goes in as typing would leave it.
                field.text = 'Bombay';
                field.textEdited();
                check(popup.typed === 'Bombay' && popup.found[0]?.city === 'Mumbai', 'typing finds Mumbai: ' + popup.typed);
                popup.pinFound(popup.found[0]); wait(50);
                check(Settings.worldClocks.map(pin => pin.city).join(',') === 'London,Mumbai' && popup.typed === '', 'Enter pins the first city and clears the field');
                const mumbai = Settings.worldClocks[1];
                check(mumbai.zone === 'Asia/Kolkata' && Math.abs(mumbai.lat - 19.07) < 0.1, 'the city keeps its own place, not the place of its zone');
                popup.typed = 'Constantinople';
                popup.pinFound(popup.found[0]);
                tryVerify(() => Zones.pinned.some(pin => pin.city === 'Istanbul'), 3000);
                check(Zones.pinned.find(pin => pin.city === 'Istanbul').offset === 180, 'a zone outside the table is read by name');
                // Up and Down from the field (stepResults, as its Keys handlers call it).
                popup.typed = 'san'; wait(50);
                const rows = popup.resultRows();
                check(rows.length > 2, 'san finds several cities');
                check(popup.stepResults(1) && popup.keyItem === rows[0], 'Down from the field starts at the first result');
                check(popup.stepResults(1) && popup.keyItem === rows[1], 'and steps through them');
                popup.setKey(null);
                check(popup.stepResults(-1) && popup.keyItem === rows[rows.length - 1], 'Up from the field starts at the last result');
                popup.setKey(rows[0]);
                check(popup.stepResults(-1) && popup.keyItem === null, 'Up off the first result goes back to the field');
                popup.setKey(rows[1]);
                const second = popup.found[1].city;
                popup.pinChosen(); wait(50);
                check(Zones.pinned.some(pin => pin.city === second) && popup.typed === '', 'Enter pins the result the keys are on: ' + second);
                check(!popup.stepResults(1), 'with nothing typed the keys travel as usual');
                const fieldBox = field.parent;
                check(fieldBox.x === 0 && fieldBox.width === map.width && field.x === Theme.popupInset, 'the field spans the body like the map, its text at the rows\\' inset');
                popup.typed = 'Paris';
                OpenPopup.dismiss(); wait(600);
                OpenPopup.set(clock); wait(450);
                check(clock.popupItem.typed === '', 'a half-typed city is gone when the clock opens again');
                OpenPopup.dismiss(); wait(600);
                OpenPopup.set(clock); wait(450);
                check(clock.popupItem?.opened && clock.popupItem.shift === 0, 'opening again comes back to now');
                OpenPopup.dismiss(); wait(300);

                const d = Lib.sun(Date.UTC(2026, 5, 21, 12));
                check(Math.abs(d.lat - 23.44) < 0.1 && Math.abs(d.lon) < 1, 'the sun is over the tropic at the June solstice noon');
                check(Lib.daylight({lat: 37.98, lon: 23.72}, Date.UTC(2026, 10, 28, 12)) && !Lib.daylight({lat: 37.98, lon: 23.72}, Date.UTC(2026, 10, 28, 22)), 'Athens is lit at noon and dark at midnight');
                console.log('PASS: world clock');
            }
        }
        Timer { interval: 200; running: true; onTriggered: {
            try { test.run(); } catch (error) { console.log('FAIL: ' + error + '\\n' + error.stack); }
            Qt.quit();
        } }
    }
}
'''


def main():
    with tempfile.TemporaryDirectory(prefix='qs-world-clock-') as folder:
        target = fixture_root(folder)
        copy_shell(target)
        script = target / 'scripts/zones.sh'
        script.write_text(ZONES)
        script.chmod(0o755)
        (target / 'src/core/Notify.qml').write_text('pragma Singleton\nimport QtQuick\nQtObject { function send(summary, body, options) {} }\n')
        shot = os.environ.get('WORLD_CLOCK_SHOT', '')
        (target / 'shell.qml').write_text(QML.replace('SHOT', repr(shot)))
        result = subprocess.run(['qs', '-p', str(target), '--no-color'], env=shell_env(target), capture_output=True, text=True, timeout=60)
        output = result.stdout + result.stderr
        print(output, end='')
        assert result.returncode == 0 and 'PASS: world clock' in output, output
        assert not any(error in output for error in ('FAIL:', 'ReferenceError:', 'TypeError:', 'Binding loop', 'Unable to assign', 'Cannot assign', 'Failed to load configuration')), output


if __name__ == '__main__':
    main()
