#!/usr/bin/env python3
"""Exercise the date and time modules, timer placement, visibility and badges."""

from pathlib import Path
from test_support import fixture_root
import json
import subprocess
import tempfile

from test_support import ROOT, copy_shell, shell_env


def block(source, marker, start):
    at = source.rindex(start, 0, source.index(marker))
    opening = source.index('{', at)
    depth, end = 1, opening + 1
    while depth:
        depth += (source[end] == '{') - (source[end] == '}')
        end += 1
    return source[at:end]


QML = '''import QtQuick
import QtTest
import Quickshell
import qs.src.core
import qs.src.bar
import qs.src.components
import qs.src.modules
import qs.src.services as Services
ShellRoot {
    FloatingWindow {
        id: bar
        implicitWidth: 1200; implicitHeight: 100
        readonly property real clockRight: clockPill.x + clockPill.width
        readonly property real alarmEdge: countdown.reveal > 0 ? countdownPill.x + countdownPill.width : clockRight
        QtObject { id: drawer; property bool out: false }
        Item { id: wallpaperImage }
        Pill {
            id: clockPill
            drawsSlab: false
            place: 'centre'
            Day { id: day; pinKey: "date" }
            Clock { id: clock; pinKey: "time" }
            TIMER_MODULE
            ALARM_MODULE
        }
        Pill { id: rightPill; side: Pill.Side.Right; drawsSlab: false; place: 'right' }
        COUNTDOWN_PILL
        ALARM_PILL
        TestCase {
            id: test
            when: false
            function check(ok, why) { if (!ok) throw Error(why); }
            function settle() { wait(Theme.dropMs + Theme.foldMs + 200); }
            function run() {
                Settings.user = {modulePlaces: Settings.user.modulePlaces, dateFormat: 'ddd d MMM', dateCase: 'uppercase', timeFormat: 'h:mm AP', timeCase: 'lowercase', reduceMotion: REDUCED};
                check(Settings.dateFormat === 'ddd d MMM' && Settings.dateCase === 'uppercase', 'date format and casing are read');
                check(Settings.timeFormat === 'h:mm AP' && Settings.timeCase === 'lowercase', 'time format and casing are read');
                const sample = new Date(2026, 10, 3, 14, 5);
                check(Settings.dateDisplay(sample).text === Qt.formatDate(sample, 'ddd d MMM').toLocaleUpperCase(), 'the date takes its own case');
                check(Settings.clockDisplay(sample).text === '2:05 pm', 'the time takes its own case');
                check(ModulePlaces.centre.join(',') === 'weather,time,email,privacy,date', 'saved centre order, missing fixed modules at its end');
                check(ModulePlaces.right[0] === 'network' && !ModulePlaces.right.includes('date') && !ModulePlaces.right.includes('time') && !ModulePlaces.right.includes('email'),
                    'a date saved in the right pill comes back to the centre, as the time does');
                Settings.setTwelveHour(false);
                check(Settings.timeFormat === 'HH:mm' &&!Settings.twelveHour && Settings.dateFormat === 'ddd d MMM', '24h toggle rewrites only the time');
                Settings.setTwelveHour(true);
                check(Settings.timeFormat === 'h:mm AP' && Settings.twelveHour, '12h toggle comes back');
                settle();
                check(day.settingsKey === 'date' && day.visible && clock.settingsKey === 'time' && clock.visible, 'date and time are two modules');
                mouseClick(day, day.width / 2, day.height / 2); wait(450);
                check(day.popupOpen && day.popupItem?.opened && day.popupItem.offset !== undefined, 'left click on the date opens the calendar');
                OpenPopup.dismiss(); settle();
                mouseClick(clock, clock.width / 2, clock.height / 2); wait(450);
                check(clock.popupOpen && clock.popupItem?.opened && clock.popupItem.moment !== undefined, 'left click on the time opens the clock');
                OpenPopup.dismiss(); settle();
                check(timerModule.quiet && timerModule.stowed && countdown.stowed, 'an idle timer has no slot');
                check(timerModule.pinKey === '', 'the timer has no pin or mode');
                drawer.out = true; settle();
                check(timerModule.stowed && !timerModule.visible && countdown.stowed, 'the open drawer leaves an idle timer out, like the media notes');
                drawer.out = false; settle();
                check(timerModule.popup === null && countdown.popup === null, 'neither timer control has a popover of its own');
                Services.Timers.countdown(600000, 'Tea'); settle();
                check(!countdown.stowed && countdown.reveal === 1 && timerModule.stowed, 'active central timer expands and replaces its icon');
                check(countdownPill.x >= bar.clockRight, 'timer pill sits to the right of centre');
                Settings.set('countdownBadge', true); Settings.set('badgeCount', 'always');
                check(countdown.runningCount === 1 && timerModule.icon.badge === '1', 'one active timer is counted');
                const beforeCollapse = JSON.stringify(Services.Timers.entries);
                const sideIcon = countdown.iconHandoff.source;
                mouseClick(sideIcon, sideIcon.width / 2, sideIcon.height / 2); settle();
                check(countdown.dismissed && countdown.stowed && countdown.reveal === 0, 'icon click collapses the side pill');
                check(timerModule.visible && !timerModule.stowed && timerModule.pill === clockPill, 'collapsed timer merges into its central slot');
                check(countdown.iconInCentre && timerModule.handoffProgress === 1 && timerModule.icon.opacity === 1, 'icon handoff lands completely in the central pill');
                check(timerModule.icon.badge === '1' && JSON.stringify(Services.Timers.entries) === beforeCollapse, 'collapse retains the badge and running timer');
                Services.Timers.tick(); settle();
                check(countdown.dismissed && countdown.stowed, 'ticks do not undo manual collapse');
                mouseClick(timerModule, timerModule.width / 2, timerModule.height / 2);
                let narrowest = timerModule.width;
                for (let elapsed = 0; elapsed < Theme.dropMs + Theme.foldMs + 200; elapsed += 16) {
                    wait(16);
                    check(timerModule.width <= narrowest + 1, 'the central slot stays shut once the icon leaves it: '
                        + timerModule.width + ' after ' + narrowest + ' at reveal ' + countdown.reveal.toFixed(2));
                    narrowest = Math.min(narrowest, timerModule.width);
                }
                check(!countdown.dismissed && !countdown.stowed && timerModule.stowed && OpenPopup.owner === null, 'central icon re-expands without opening anything');
                const findLabel = item => item.figures !== undefined ? item
                    : Array.from(item.children).map(findLabel).find(Boolean) ?? null;
                const label = findLabel(countdown);
                mouseClick(label, label.width / 2, label.height / 2); settle();
                check(countdown.dismissed && countdown.stowed && OpenPopup.owner === null, 'a click on the figures hides the pill too');
                mouseClick(timerModule, timerModule.width / 2, timerModule.height / 2); settle();
                check(!countdown.dismissed && !countdown.stowed, 'and the central icon shows it again');
                mouseClick(countdown, countdown.width / 2, countdown.height / 2, Qt.RightButton); settle();
                check(countdown.dismissed && timerModule.visible && JSON.stringify(Services.Timers.entries) === beforeCollapse, 'right click collapses and leaves timer state unchanged');
                mouseClick(timerModule, timerModule.width / 2, timerModule.height / 2); settle();
                const first = Services.Timers.entries[0];
                Services.Timers.toggle(first.id); settle();
                check(!countdown.stowed && timerModule.activeCount === 0, 'paused timer retains its controls without an active badge');
                Services.Timers.toggle(first.id);
                const dinner = {id: 'alarm', kind: 'alarm', hour: 20, minute: 5, label: 'Dinner', running: true, days: [], endsAt: Date.now() + 7200000};
                Services.Timers._commit([...Services.Timers.entries, dinner]); settle();
                check(timerModule.activeCount === 1 && countdown.runningCount === 1 && alarmModule.activeCount === 1 && alarm.runningCount === 1,
                    'timers and alarms each count their own');
                check(timerModule.pill === clockPill && timerModule.trailingControl && timerModule.settingsKey === '', 'timers are fused to the centre pill');
                check(alarmModule.pill === clockPill && alarmModule.trailingControl && alarmModule.settingsKey === '', 'alarms are fused to the centre pill');
                for (const shown of [false, true]) {
                    Settings.set('countdownBadge', shown); wait(20);
                    check(timerModule.icon.badge === (shown ? '1' : '') && alarmModule.icon.badge === timerModule.icon.badge, 'badge visibility: ' + shown);
                }
                for (const count of ['always', 'never', 'hover']) {
                    Settings.set('badgeCount', count); wait(20);
                    check(timerModule.icon.dot === (count !== 'always') && alarmModule.icon.dot === timerModule.icon.dot, 'badge shape: ' + count);
                }
                Settings.set('badgeCount', 'always');
                OpenPopup.dismiss(); drawer.out = false; settle();
                check(!countdown.stowed && timerModule.stowed && !alarm.stowed && alarmModule.stowed, 'active timers and alarms come out into their pills on their own');
                check(alarmPill.x >= countdownPill.x + countdownPill.width, 'the alarm pill sits right of the timer pill');
                check(countdown.shownGlyph === Theme.glyph.timer && alarm.shownGlyph === Theme.glyph.alarm && alarm.shownLabel.startsWith('8:05'),
                    'each pill shows its own kind');
                Services.Timers.countdown(60000, 'Eggs'); settle();
                check(countdown.target.label === 'Eggs', 'the timer pill shows the timer that ends first');
                const timerTip = countdown.tooltip.split('\n');
                check(timerTip.length === 2 && timerTip[0].includes('Eggs') && timerTip[1].includes('Tea') && !countdown.tooltip.includes('Dinner'),
                    'the timer tooltip lists every timer, soonest first: ' + countdown.tooltip);
                check(alarm.tooltip.includes('Dinner') && !alarm.tooltip.includes('Tea') && timerModule.tooltip === countdown.tooltip,
                    'the alarm tooltip lists the alarms');
                Services.Timers.cancel(Services.Timers.entries.find(e => e.label === 'Eggs').id); settle();
                Services.Timers.ringing = [{id: 'rang', kind: 'countdown', label: 'Tea', firedAt: Date.now()},
                    {id: dinner.id, kind: 'alarm', label: 'Dinner', firedAt: Date.now()}]; settle();
                alarm.dismiss(); settle();
                check(Services.Timers.ringing.length === 1 && Services.Timers.ringing[0].id === 'rang', 'dismissing the alarm leaves the timer ringing');
                Services.Timers.ringing = [];
                Services.Timers._commit([dinner]); settle();
                check(alarm.target.id === dinner.id && !alarm.stowed && countdown.stowed && timerModule.quiet, 'an alarm alone has only its own pill');
                alarm.collapse(); settle();
                Services.Timers.ringing = [{id: dinner.id, kind: 'alarm', label: 'Dinner', firedAt: Date.now()}]; settle();
                check(!alarm.dismissed && !alarm.stowed && countdown.stowed, 'ringing re-expands a manually collapsed alarm');
                check(alarmModule.activeCount === 1 && alarm.runningCount === 1, 'a ringing recurring alarm is counted once');
                Services.Timers.ringing = [];
                Services.Timers._commit([Object.assign({}, dinner, {running: false})]); settle();
                check(alarmModule.stowed && alarm.stowed, 'disabled alarms leave Auto quiet');
                Services.Timers._commit([]); settle();
                Services.Timers.countdown(600000, 'Landing'); settle();
                Services.Timers.toggle(Services.Timers.entries[0].id); settle();
                check(!countdown.stowed && timerModule.stowed, 'paused timer is open in its side pill');
                Services.Timers.cancel(Services.Timers.entries[0].id);
                let landed = false;
                for (let i = 0; i < 200 && countdown.reveal > 0; i++) {
                    wait(10);
                    landed = landed || (timerModule.visible && timerModule.icon.opacity > 0.99
                        && timerModule.icon.glyph === Theme.glyph.timerPaused);
                }
                // Reduce Motion retracts every side pill in one step, with no flight to land.
                check(landed || Theme.reduceMotion, 'the last timer lands in the central slot, as it was, before leaving');
                settle();
                check(timerModule.stowed && !timerModule.visible, 'the empty slot folds away after landing');
                Services.Timers.countdown(600000, 'Last Timer'); settle();
                OpenPopup.set(clock); wait(450);
                const cancel = clock.popupItem.keyTargets().find(item => item.name === 'Cancel Last Timer');
                check(cancel !== undefined, 'the clock lists the timer with its cancel button');
                cancel.tapped(); settle();
                check(countdown.stowed && Services.Timers.entries.length === 0, 'cancelling it from the clock retracts the side pill');
                check(clock.popupOpen, 'and the clock stays open on its world map');
                OpenPopup.dismiss(); settle();
                drawer.out = true; settle();
                check(!timerModule.visible && timerModule.stowed && countdown.stowed && !alarmModule.visible && alarm.stowed, 'an empty timer stays out of the open drawer');
                drawer.out = false;
                console.log('PASS: date and time modules, timer placement, visibility, counts and indicator styles');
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
    source = (ROOT / 'src/bar/Bar.qml').read_text()
    qml = QML.replace('TIMER_MODULE', block(source, 'id: timerModule', 'Timers {'))
    qml = qml.replace('COUNTDOWN_PILL', block(source, 'id: countdownPill', 'SidePill {'))
    qml = qml.replace('ALARM_MODULE', block(source, 'id: alarmModule', 'Timers {'))
    qml = qml.replace('ALARM_PILL', block(source, 'id: alarmPill', 'SidePill {'))
    for reduced in (False, True):
        with tempfile.TemporaryDirectory(prefix='qs-datetime-modules-') as folder:
            target = fixture_root(folder)
            copy_shell(target)
            (target / 'settings.json').write_text(json.dumps({'modulePlaces': {'centre': ['weather', 'time', 'email'], 'right': ['date', 'time', 'network', 'email']}}))
            service = target / 'src/services/Timers.qml'
            service.write_text(service.read_text().replace('["pw-play", root.alarmSound]', '["/usr/bin/true"]'))
            (target / 'src/core/Notify.qml').write_text('pragma Singleton\nimport QtQuick\nQtObject { function send(summary, body, options) {} }\n')
            (target / 'src/services/PhoneAlarms.qml').write_text('pragma Singleton\nimport QtQuick\nQtObject { property string phoneWarning: ""; signal failed(string reason); signal acknowledged(string id, double firedAt); signal finished(); function hasLive(id, firedAt) { return false; } function notifyPhone(title, body, entry) {} function dismiss() {} }\n')
            (target / 'shell.qml').write_text(qml.replace('REDUCED', str(reduced).lower()))
            result = subprocess.run(['qs', '-p', str(target), '--no-color'], env=shell_env(target), capture_output=True, text=True, timeout=60)
            output = result.stdout + result.stderr
            print(output, end='')
            assert result.returncode == 0 and 'PASS: date and time modules' in output, output
            assert not any(error in output for error in ('FAIL:', 'ReferenceError:', 'TypeError:', 'Binding loop', 'Unable to assign', 'Cannot assign', 'Failed to load configuration')), output


if __name__ == '__main__':
    main()
