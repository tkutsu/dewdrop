#!/usr/bin/env python3
"""Filter Launcher Results' Apps list with its own search field."""

from test_support import fixture_root
import subprocess
import tempfile

from test_support import copy_shell, shell_env

SHELL = '''import QtQuick
import QtTest
import Quickshell
import qs.src.core
import qs.src.modules
import qs.src.services
ShellRoot {
    SettingsMenu { id: menu }
    TestCase { id: test; when: false
        function check(ok, message) { if (!ok) throw Error(message); console.log('PASS: ' + message); }
        function press(key) {
            const host = test.parent;
            test.parent = menu.auditContent;
            try { keyClick(key, Qt.NoModifier, 0); }
            finally { test.parent = host; }
            wait(20);
        }
        function find(item, predicate) {
            if (predicate(item)) return item;
            for (const child of item.children ?? []) { const hit = find(child, predicate); if (hit) return hit; }
            return null;
        }
        function group(section) { return menu.entries.filter(e => e.section === section && e.setting?.id.startsWith('launcher:')).map(e => e.setting.title).join('|'); }
        function apps() { return ['Apps', 'Hidden', 'Shown'].map(group).filter(g => g).join('|').split('|').filter(t => t); }
        function headings() { return menu.entries.filter(e => e.heading !== undefined).map(e => e.section).join('|'); }
        function flip(id, on) { menu.entries.find(e => e.setting?.id === id).setting.set(on); wait(20); }
        function reopen() { const at = menu.page; menu.page = 0; menu.page = at; wait(50); }
        function shown(id) { return menu.entries.some(e => e.setting?.id === id); }
        function field() { return find(menu.auditList.contentItem, i => i.searchField === true); }
        function run() {
            Preferences.shown = true;
            menu.requestActivate();
            tryVerify(() => menu.active, 1000);
            tryVerify(() => DesktopEntries.applications.values.length === 3, 2000);
            menu.page = menu.pages.findIndex(p => p.title === 'Launcher Results');
            wait(50);
            check(headings() === 'Quick Controls|Power Commands|Apps|Hidden|Shown', 'a hidden app splits the list: ' + headings());
            check(group('Hidden') === 'Fireworks' && group('Shown') === 'Files|Firefox|Firefox · New Private Window', 'the hidden come first, each list sorted by name');
            const ids = menu.entries.map(e => e.setting?.id ?? e.id);
            check(ids.indexOf('showDesktopActions') + 1 === ids.indexOf('appSearch') && ids[ids.indexOf('appSearch') + 1] === '#Launcher Results/Hidden', 'the search sits over both lists');

            flip('launcher:files', false); flip('launcher:fireworks', true);
            check(Settings.hiddenApps.includes('files') && !Settings.hiddenApps.includes('fireworks') && group('Hidden') === 'Fireworks' && group('Shown') === 'Files|Firefox|Firefox · New Private Window', 'a flipped switch leaves its row where it is');
            reopen();
            check(group('Hidden') === 'Files' && group('Shown') === 'Firefox|Firefox · New Private Window|Fireworks', 'the lists sort again when the page comes up');

            menu.auditList.positionViewAtEnd();
            tryVerify(() => field() !== null, 1000);
            field().keyFocus();
            const input = menu.auditContent.Window.activeFocusItem;
            for (const c of 'fire') press(c);
            check(menu.appQuery === 'fire' && apps().join('|') === 'Firefox|Firefox · New Private Window|Fireworks', 'typing narrows the list as it goes');
            check(headings() === 'Quick Controls|Power Commands|Apps|Shown', 'a list with nothing found goes with its heading');
            check(menu.auditContent.Window.activeFocusItem === input, 'the field keeps the keys as rows leave the list');
            press(' '); press('p');
            check(apps().join('|') === 'Firefox · New Private Window', 'every word has to match');
            check(!shown('appSearchNone'), 'no empty note while something matches');

            press(Qt.Key_Escape);
            check(menu.appQuery === '' && apps().length === 4 && Preferences.shown, 'Escape clears the search and keeps the window');

            for (const c of 'zzz') press(c);
            check(apps().length === 0 && headings() === 'Quick Controls|Power Commands|Apps' && menu.live['Launcher Results/appSearchNone']?.setting.text === 'No results for “zzz”', 'nothing found says so');
            const clear = find(field(), i => i.Accessible.name === 'Clear');
            check(clear !== null && clear.visible, 'the clear button shows with something to clear');
            menu.appQuery = '';
            wait(20);
            check(!clear.visible && apps().length === 4, 'and leaves with the text');

            press('f'); press('i'); press('l');
            menu.setKey(null);
            input.forceActiveFocus();
            press(Qt.Key_Down);
            check(menu.keyItem?.setting?.id === 'launcher:files' && menu.auditContent.activeFocus, 'Down from a clicked field goes on to what it found');

            menu.query = 'files';
            check(menu.appQuery === '' && !shown('appSearch') && shown('launcher:files'), 'the sidebar search clears it and finds apps itself');
            menu.query = '';
            menu.appQuery = 'fire';
            menu.page = 0;
            check(menu.appQuery === '', 'a new page starts it over');

            menu.page = menu.pages.findIndex(p => p.title === 'Launcher Results');
            flip('launcher:files', true);
            reopen();
            check(headings() === 'Quick Controls|Power Commands|Apps' && group('Apps') === 'Files|Firefox|Firefox · New Private Window|Fireworks', 'with none hidden, one list under the search');
            console.log('PASS: settings app search complete');
        }
    }
    Timer { interval: 100; running: true; onTriggered: { try { test.run(); } catch (e) { console.log('FAIL: ' + e + '\\n' + e.stack); } Qt.quit(); } }
}'''


def main():
    with tempfile.TemporaryDirectory(prefix='quickshell-settings-app-search-') as folder:
        target = fixture_root(folder)
        copy_shell(target)
        applications = target / 'data/applications'
        applications.mkdir(parents=True)
        (applications / 'firefox.desktop').write_text('[Desktop Entry]\nType=Application\nName=Firefox\nExec=true\nActions=private;\n\n[Desktop Action private]\nName=New Private Window\nExec=true\n')
        (applications / 'fireworks.desktop').write_text('[Desktop Entry]\nType=Application\nName=Fireworks\nExec=true\n')
        (applications / 'files.desktop').write_text('[Desktop Entry]\nType=Application\nName=Files\nExec=true\n')
        (target / 'system-data').mkdir()
        (target / 'settings.json').write_text('{"showDesktopActions": true, "hiddenApps": ["fireworks"]}')
        menu = target / 'src/modules/SettingsMenu.qml'
        source = menu.read_text().replace('id: root', 'id: root\n    property alias auditContent: content\n    property alias auditList: list', 1)
        source = source.replace('layer.enabled: contentHeight + topMargin + bottomMargin > height', 'layer.enabled: false')
        menu.write_text(source)
        # Substitute the Wayland surface; keep the real menu, rows and controls.
        (target / 'src/components/OverlayWindow.qml').write_text('import QtQuick\nimport QtQuick.Window\nWindow { required property bool shown; required property string name; required property Item inputItem; property Item dropdown: null; signal dismissed; readonly property bool opened: shown; width: 1100; height: 800; visible: true }')
        (target / 'src/components/BackdropProbe.qml').write_text('import QtQuick\nItem { property var screen; property rect area; property bool active; property bool ringOnly: false; property real luma: 0.5 }')
        (target / 'src/components/HoverPopup.qml').write_text('import QtQuick\nItem { property Item anchorItem; property real anchorHeight; property bool hovered; property bool pressed; property string text; property var item: null }')
        (target / 'shell.qml').write_text(SHELL)
        result = subprocess.run(['qs', '-p', str(target), '--no-color'], env=shell_env(target, XDG_DATA_DIRS=str(target / 'system-data')),
                                capture_output=True, text=True, timeout=20)
        output = result.stdout + result.stderr
        print(output, end='')
        assert result.returncode == 0 and 'PASS: settings app search complete' in output and not any(
            error in output for error in ('FAIL:', 'TypeError:', 'ReferenceError:', 'Unable to assign', 'Binding loop')), output


if __name__ == '__main__':
    main()
