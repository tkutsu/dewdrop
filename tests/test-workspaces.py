#!/usr/bin/env python3
"""Replay workspace transitions with the real layout and mocked compositor and artwork."""
from pathlib import Path
from test_support import fixture_root
import os
import subprocess
import sys
import tempfile

from test_support import offscreen_meters
root=Path(__file__).resolve().parents[1]
folder=tempfile.TemporaryDirectory(prefix='workspace-test-')
target=fixture_root(folder.name)
(target/'src/services').mkdir(parents=True, exist_ok=True)
(target/'src/components').mkdir(parents=True, exist_ok=True)
(target/'runtime').mkdir(mode=0o700)
(target/'src/core/Theme.qml').write_text((root/'src/core/Theme.qml').read_text())
(target/'src/core/Settings.qml').write_text('pragma Singleton\nimport QtQuick\nQtObject { property bool groupWindows: true; property string groupWindowBadgeStyle: "hide"; property bool reduceMotion: false; property bool reduceTransparency: false; property string font: "sans"; property string monoFont: "monospace" }')
(target/'src/services/Hyprland.qml').write_text('''pragma Singleton
import QtQuick
import Quickshell
Singleton {
 property QtObject workspaces: QtObject { property var values: [] }
 property QtObject toplevels: QtObject { property var values: [] }
 property var focusedWorkspace: null
 property var focusedMonitor: null
 property var activeToplevel: null
 function monitorFor(screen) { return null; }
 signal rawEvent(var event)
 property var commands: []
 function dispatch(cmd) { commands = [...commands, cmd]; console.log("dispatch", cmd); }
 function refreshWorkspaces() {}
 function refreshToplevels() {}
 function refreshMonitors() {}
}''')
(target/'src/services/WorkspaceSync.qml').write_text('pragma Singleton\nimport QtQuick\nQtObject { property bool settled: true }')
(target/'src/components/BarItem.qml').write_text('''import QtQuick
import QtQuick.Layouts
Item { id: root; default property alias content: layout.data
property bool contentAnimating: false; property bool _started: true; property real appearanceScale: 1
property int padLeft: 0; property int padRight: 0; property string name; property bool scrolls
signal clicked; signal scrollUp; signal scrollDown
implicitWidth: layout.implicitWidth; width: implicitWidth
RowLayout { id: layout; height: root.height }
}''')
(target/'src/components/AppIcon.qml').write_text('''import QtQuick
Item { property string windowClass; property bool focused; property bool urgent; property bool pressed
property real inkOpacity; property rect cornerDot: Qt.rect(0, 0, 0, 0); property real cornerDotGrow: 1; readonly property real shift: 0
readonly property real inkLeft: 0; readonly property real inkWidth: width
property var entry: null; property real token: Math.random()
implicitWidth: 16; implicitHeight: 30 }
''')
(target/'src/components/Badge.qml').write_text('import QtQuick\nItem { property string text; property bool dot; property color fill; property bool shown: true; visible: shown; property real grow: shown ? 1 : 0; implicitWidth: 13; implicitHeight: 13 }')
(target/'src/components/HoverPopup.qml').write_text('import QtQuick\nItem { property Item anchorItem; property bool hovered; property bool pressed; property bool open; property Component popup; property var item: null; property string text }')
(target/'src/core/OpenPopup.qml').write_text('pragma Singleton\nimport QtQuick\nQtObject { property var selected: null; property var owner: null; function toggle(owner) {} function browse(owner, hovered) {} }')
(target/'src/components/FlowMark.qml').write_text('''import QtQuick
import qs.src.core
Item { property bool held; property real slabY; property real slabHeight; property bool atFirst; property bool atLast
property real wallLeft; property real wallRight; property real wantLeft; property real wantRight; property bool resizing
readonly property real frontLeft: wantLeft; readonly property real frontRight: wantRight
property real spring; property real damping; property int inset: Theme.markInset; property int verticalInset: inset; property bool animating: false }''')
if '--marks' in sys.argv or '--mark-input' in sys.argv or '--mark-ink' in sys.argv:
    (target/'src/components/FlowMark.qml').write_text((root/'src/components/FlowMark.qml').read_text())
    # Inspect the real animation's shader geometry without requiring a GPU.
    (target/'src/components/Liquid.qml').write_text('''import QtQuick
Item {
 property vector4d box0; property vector4d box1; property vector4d box2; property vector4d box3
 property real reach; property vector4d reaches; property vector4d fill; property vector4d rimTop
 property real rimFrom; property real rimTo
}''')
(target/'src/components/BarText.qml').write_text('import QtQuick\nText { property bool tightWidth; property int fontSize }')
(target/'src/components/Bounce.qml').write_text((root/'src/components/Bounce.qml').read_text())
(target/'src/components/DropLine.qml').write_text((root/'src/components/DropLine.qml').read_text())
if '--real-icons' in sys.argv or '--app-names' in sys.argv:
    for name in ('AppIcon', 'FittedIcon', 'Glyph', 'GlyphRulers', 'BarText', 'Badge', 'RollingText', 'ScriptMetrics', 'Rim', 'ModuleIconScale'):
        source=(root/f'src/components/{name}.qml').read_text()
        if name == 'AppIcon':
            source=source.replace('id: root', 'id: root\n    property real token: Math.random()', 1)
        (target/f'src/components/{name}.qml').write_text(source)
    (target/'src/components/BadgedGlyph.qml').write_text('import QtQuick\nItem {}')
    for name in ('AppIcons', 'Ink'):
        (target/f'src/services/{name}.qml').write_text((root/f'src/services/{name}.qml').read_text())
    (target/'src/components/RollingSpring.js').write_text((root/'src/components/RollingSpring.js').read_text())
    (target/'src/core/Paths.qml').write_text((root/'src/core/Paths.qml').read_text())
    offscreen_meters(target)
    (target/'assets').symlink_to(root/'assets', target_is_directory=True)
if '--real-bar' in sys.argv:
    (target/'src/components/GlassPress.qml').write_text((root/'src/components/GlassPress.qml').read_text())
    for name in ('BarItem', 'ClickArea', 'Rim', 'Badge', 'PressGlass'):
        (target/f'src/components/{name}.qml').write_text((root/f'src/components/{name}.qml').read_text())
    (target/'src/components/Pill.qml').write_text('import QtQuick\nItem { property bool dragging: false; property Item dragSource: null }')
    (target/'src/core/DrawerPins.qml').write_text('pragma Singleton\nimport QtQuick\nQtObject { function pinned(key) { return false; } function kept(key) { return false; } function toggle(key) {} }')
workspaces_source=Path(sys.argv[sys.argv.index('--workspaces')+1]) if '--workspaces' in sys.argv else root/'src/modules/Workspaces.qml'
src=workspaces_source.read_text().replace('import Quickshell.Hyprland','').replace('event: HyprlandEvent','event')
src=src.replace('id: root','''id: root
    property alias auditStrip: strip
    property alias auditButtons: buttons
    property alias auditWorkspaces: workspaces
    property alias auditGhost: ghost
    property alias auditNewWorkspace: newWorkspace''',1)
if '--marks' in sys.argv or '--mark-input' in sys.argv or '--mark-ink' in sys.argv:
    src=src.replace('id: root', 'id: root\n    property alias auditMark: mark', 1)
src=src.replace('id: button\n','id: button\n                    property alias auditRow: row\n',1)
if '--badge-alignment' in sys.argv:
    src=src.replace('id: app\n', 'id: app\n                                property alias auditBadge: groupCount\n', 1)
(target/'Workspaces.qml').write_text(src)

shell_source=r"""import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import qs.src.core
import qs.src.services
ShellRoot {
 id: suite
 property var failures: []
 Component { id: workspace; QtObject { property int id; property string name; property bool active: false; property bool urgent: false; property var lastIpcObject: ({}); property var monitor: null } }
 Component { id: toplevel; QtObject { property string address; property var workspace; property var wayland; property var lastIpcObject: ({}); property bool urgent: false } }
 Window { id: scene; visible: true; width: 800; height: 100; Workspaces { id: pill; width: implicitWidth; height: 38 } }
 TestCase { id: test; when: false }
 function check(ok,message) { if (!ok) { failures.push(message); console.log('FAIL: '+message); } }
 function ws(id) { return workspace.createObject(suite,{id:id,name:String(id),active:id===1}); }
 function win(address,ws,cls) { return toplevel.createObject(suite,{address:address,workspace:ws,wayland:{appId:cls}}); }
 function move(window,destination) { Hyprland.rawEvent({name:'movewindowv2',data:window.address+','+destination.id+','+destination.name});window.workspace=destination; }
 function button(id) { for (let i=0;i<pill.auditWorkspaces.count;i++) { const b=pill.auditWorkspaces.itemAt(i);if(b.workspaceInfo.id===id)return b; } return null; }
 function icons(button) { return button.auditRow.children.filter(c=>c.icon!==undefined); }
 function icon(button,address) { return icons(button).find(c=>c.modelData===address); }
 function instant(app,message) { check(app && app.opacity===1 && app.shift===0 && !pill.auditGhost.visible,message); }
 function left(item) { return item.mapToItem(pill.auditStrip,0,0).x; }
 function reset(windows,workspaces) { Hyprland.workspaces.values=workspaces;Hyprland.focusedWorkspace=workspaces[0];Hyprland.toplevels.values=windows;test.wait(1200); }
 Timer { interval:100;running:true;onTriggered:{
 try {
 test.tryCompare(pill,'_started',true,Theme.startMs+500);
 const w1=ws(1),w2=ws(2),w3=ws(3);
 const a=win('a',w2,'incoming'),b=win('b',w3,'existing'),c=win('c',w1,'other');
 reset([b,c,a],[w1,w2,w3]);
 const oldB=left(icon(button(3),'b'));
 move(a,w3);test.wait(35);
 const dest=button(3);
 check(Math.abs(left(icon(dest,'b'))-oldB)<Theme.workspaceGap,'surviving icon stays near its old position as collapse begins');
 const rightEdge=pill.auditStrip.mapFromItem(pill,pill.width-2,19).x;
 const hitPoint=Qt.point(Math.min(rightEdge,left(dest)+dest.width-4),19);
 check(pill.buttonAt(hitPoint)===dest,'drop target covers the drawn workspace');
 check(pill.buttonAt(Qt.point(dest.x+2,19))!==dest,'drop target rejects vacated workspace area');
 instant(icon(dest,'a'),'compositor transfer immediately shows the destination without a ghost or animation');
 test.wait(185);
 instant(icon(dest,'a'),'compositor transfer remains visible without a delayed animation');
 test.wait(1500);
 check(Math.abs(left(dest)-dest.x)<1,'workspace settles to its layout position');
 check(Math.abs(left(icon(dest,'a'))-(dest.x+icon(dest,'a').x))<1,'moved icon settles in destination slot');
 const atRest=pill.lastWhole;test.wait(1500);check(pill.lastWhole===atRest,'placement snapshot stays unchanged at rest');

 // Steam's dropdowns are override-redirect X11 windows: Hyprland reports them, but with no Wayland handle.
 const menu=toplevel.createObject(suite,{address:'menu',workspace:w3});
 Hyprland.toplevels.values=[b,c,a,menu];test.wait(100);
 check(!icon(dest,'menu') && icons(dest).length===2,'a menu window without a Wayland handle draws no icon');
 Hyprland.toplevels.values=[b,c,a];test.wait(100);

 // The bar pops the pill away while the strip has nothing to show.
 check(pill.occupied && pill.pop===1,'windows keep the pill out');
 const lastOnly=win('last',w1,'other'),menuWin=toplevel.createObject(suite,{address:'menuwin',workspace:w1});
 reset([lastOnly],[w1]);
 check(pill.occupied && pill.pop===1,'one window keeps the pill out');
 const leaving=icon(button(1),'last'),leavingAt=left(leaving);
 Hyprland.toplevels.values=[];test.wait(20);
 check(leaving.closing && Math.abs(left(leaving)-leavingAt)<0.5,'the last icon fades where it stands, moved '+(left(leaving)-leavingAt));
 check(!pill.occupied && pill.pop>0,'the pill does not vanish at once as the last window closes: occupied='+pill.occupied+' pop='+pill.pop+' burst='+pill.burst);
 check(pill.burst>0,'the pill bursts as the last window closes');
 test.tryCompare(pill,'pop',0,400);
 test.tryCompare(button(1),'width',pill.emptyWidth,1500);
 let rebound=0;for(let i=0;i<20;i++){test.wait(16);rebound=Math.max(rebound,pill.pop);}
 check(rebound===0,'a pill that has gone stays gone, came back to '+rebound);
 Hyprland.toplevels.values=[menuWin];test.wait(50);
 check(!pill.occupied,'a window the strip draws no icon for does not bring the pill out');
 const hidden=workspace.createObject(suite,{id:-98,name:'special:dolphin'}),dolphin=win('dolphin',hidden,'org.kde.dolphin');
 Hyprland.workspaces.values=[w1,hidden];Hyprland.toplevels.values=[dolphin];test.wait(50);
 check(!pill.occupied && pill.pop===0,'a window on a special workspace does not bring the pill out');
 // A terminal swallowed by the app it launched is hidden, and so is its workspace.
 const swallowed=win('swallowed',w2,'kitty');swallowed.lastIpcObject={hidden:true};
 Hyprland.workspaces.values=[w1,w2];Hyprland.toplevels.values=[swallowed];test.wait(50);
 check(!pill.occupied && !pill.shownWorkspaces.some(w=>w.id===2),'a hidden window shows no icon and keeps no workspace');
 swallowed.lastIpcObject={hidden:false};test.wait(50);
 check(pill.occupied && pill.shownWorkspaces.some(w=>w.id===2),'a window given back comes back to the strip');
 // A second monitor's bar: that monitor's workspaces, and the mark on the one it shows.
 const west={name:'west'},east={name:'east',activeWorkspace:w2};
 w1.monitor=west;w2.monitor=east;Hyprland.focusedMonitor=west;Hyprland.focusedWorkspace=w1;
 const keep=win('keep',w1,'kitty');keep.lastIpcObject={};swallowed.lastIpcObject={};
 Hyprland.workspaces.values=[w1,w2];Hyprland.toplevels.values=[keep,swallowed];pill.monitor=east;test.wait(50);
 check(pill.shownWorkspaces.map(w=>w.id).join()==='2' && pill.focusedId===2,
       'the east monitor shows its own workspace, marked, while the west has focus: '+pill.shownWorkspaces.map(w=>w.id)+' at '+pill.focusedId);
 pill.monitor=west;test.wait(50);
 check(pill.shownWorkspaces.map(w=>w.id).join()==='1' && pill.focusedId===1,'the focused monitor shows its own, as ever');
 pill.monitor=null;w1.monitor=null;w2.monitor=null;Hyprland.focusedMonitor=null;Hyprland.focusedWorkspace=null;
 Hyprland.workspaces.values=[w1];Hyprland.toplevels.values=[];test.tryCompare(pill,'pop',0,1500);
 w1.urgent=true;Hyprland.workspaces.values=[w1];test.wait(50);
 check(pill.occupied,'a shouting workspace keeps its marker in view');
 w1.urgent=false;Hyprland.workspaces.values=[w1];Hyprland.toplevels.values=[];test.tryCompare(pill,'pop',0,1500);
 Hyprland.toplevels.values=[lastOnly];
 test.wait(50);check(pill.pop>0 && pill.pop<1,'the pill blows up rather than appearing, at '+pill.pop);
 let peak=0;for(let i=0;i<40;i++){test.wait(16);peak=Math.max(peak,pill.pop);}
 check(pill.occupied && peak>1,'the pill comes in past its size, peaked at '+peak);
 test.tryCompare(pill,'pop',1,4000);

 a.workspace=w2;a.wayland={appId:'same'};b.wayland={appId:'same'};
 reset([b,c,a],[w1,w2,w3]);
 const group=button(3);
 check(Math.abs(group.slotX('same','a')-(icon(group,'b').x+icon(group,'b').width/2))<1,'grouped drop points at the existing application icon');
 move(a,w3);test.wait(220);
 check(icon(group,'a').icon.folded,'grouped arrival uses the existing representative');
 instant(icon(group,'b'),'grouped arrival leaves its representative visible and still');
 const groupBadge=app=>app.children.find(c=>c.text!==undefined && c.fill!==undefined);
 check(!groupBadge(icon(group,'b')).visible,'group counts are opt-in');
 Settings.groupWindowBadgeStyle='dot';test.wait(30);
 check(groupBadge(icon(group,'b')).visible && groupBadge(icon(group,'b')).dot,'collapsed groups can use a dot');
 check(icon(group,'b').cornerDot.width===groupBadge(icon(group,'b')).width,'group dot supplies its bounds to the artwork mask');
 check(!groupBadge(icon(button(1),'c')).visible,'single windows have no group dot');
 pill.expand(w3,'same');test.wait(300);
 check(!groupBadge(icon(group,'a')).visible && !groupBadge(icon(group,'b')).visible,'expanded groups have no dot');
 check(icon(group,'a').cornerDot.width===0 && icon(group,'b').cornerDot.width===0,'expanded groups remove the corner cutout');
 pill.collapse();test.wait(300);
 Settings.groupWindowBadgeStyle='badge';test.wait(30);
 check(!groupBadge(icon(group,'b')).dot,'count mode replaces the dot');
 check(icon(group,'b').cornerDot.width===0,'count mode removes the corner cutout');
 check(groupBadge(icon(group,'b')).visible && groupBadge(icon(group,'b')).text==='2','collapsed group counts its two windows');
 check(!groupBadge(icon(button(1),'c')).visible,'single windows have no count badge');
 const extra=win('extra',w3,'same');Hyprland.toplevels.values=[b,c,a,extra];test.wait(50);
 check(groupBadge(icon(group,'b')).text==='3','group count follows a newly opened window');
 Hyprland.toplevels.values=[a,b,c];test.wait(1500);
 const tokenA=icon(group,'a').token,tokenB=icon(group,'b').token;
 pill.expand(w3,'same');test.wait(100);
 check(!groupBadge(icon(group,'a')).visible && !groupBadge(icon(group,'b')).visible,'expanded windows have no group count');
 check(icon(group,'b').reveal>0 && icon(group,'b').reveal<1,'group expansion animates');
 test.wait(300);pill.collapse();test.wait(300);
 check(icon(group,'b').reveal===0 && icon(group,'a').token===tokenA && icon(group,'b').token===tokenB,'group folding preserves delegates');
 check(groupBadge(icon(group,'a')).visible && groupBadge(icon(group,'a')).text==='2','collapse restores the current group total');
 Settings.groupWindows=false;test.wait(300);
 check(!groupBadge(icon(group,'a')).visible && !groupBadge(icon(group,'b')).visible,'ungrouped windows have no group count');
 Settings.groupWindows=true;test.wait(300);
 Settings.groupWindowBadgeStyle='hide';test.wait(30);
 check(!groupBadge(icon(group,'a')).visible,'group counts can be disabled');
 pill.expand(w3,'same');test.wait(300);
 WorkspaceSync.settled=false;
 w3.id=2;test.wait(40);
 check(pill.expandedWorkspace===3,'frozen expansion keeps its original workspace ID');
 check(button(3)!==null && icon(button(3),'a')!==undefined,'frozen IDs retain their icons through renumbering');
 WorkspaceSync.settled=true;test.wait(1500);
 check(button(2)!==null && button(3)===null && icon(button(2),'a')!==undefined,'settled snapshot reflects new workspace IDs');

 // Exercise release while compositor acknowledgement is delayed.
 a.workspace=w2;w2.id=3;w2.name='3';a.wayland={appId:'dragged'};b.wayland={appId:'existing'};
 reset([b,c,a],[w1,w3,w2]);
 const source=button(3),destination=button(2),dragged=icon(source,'a');
 pill.dragSource=dragged;pill.dragAddress='a';pill.dragWorkspace=w2;pill.dragWorkspaceId=3;
 pill.dragPoint=Qt.point(left(destination)+destination.width/2,19);pill.dragging=true;
 pill.finishDrag(pill.dragPoint);
 check(!pill.dragging && !pill.auditGhost.visible,'release immediately removes the drag preview');
 test.wait(60);
 instant(icon(button(3),'a'),'source remains visible while compositor acknowledgement is pending');
 move(a,w3);test.wait(35);
 instant(icon(button(2),'a'),'acknowledgement immediately shows the destination icon');
 check(button(3)===null || icon(button(3),'a')===undefined,'acknowledgement removes the source icon');
 test.wait(400);
 instant(icon(button(2),'a'),'transfer stays still after acknowledgement');

 Settings.reduceMotion=true;move(a,w2);test.wait(35);
 instant(icon(button(3),'a'),'reduced motion transfer is immediately visible and still');
 test.wait(700);
 instant(icon(button(3),'a'),'reduced motion transfer has no delayed pulse');
 Settings.reduceMotion=false;

 // Append a workspace through the empty drag slot.
 a.workspace=w2;reset([b,c,a],[w1,w3,w2]);
 pill.dragSource=icon(button(3),'a');pill.dragAddress='a';pill.dragWorkspace=w2;pill.dragWorkspaceId=3;
 pill.dragPoint=Qt.point(0,19);pill.dragging=true;test.wait(1200);
 const freshSlot=pill.auditNewWorkspace;
 check(freshSlot.visible && pill.nextWorkspaceId()===4,'drag offers the next workspace ID');
 pill.dragPoint=Qt.point(Math.min(pill.width-2,freshSlot.x+freshSlot.width/2),19);
 pill.finishDrag(pill.dragPoint);
 check(!pill.auditGhost.visible,'append release immediately removes the drag preview');
 const fourth=ws(4);Hyprland.workspaces.values=[w1,w3,w2,fourth];move(a,fourth);
 test.wait(35);
 check(button(4)!==null && icon(button(4),'a')!==undefined,'appended workspace receives the icon');
 instant(icon(button(4),'a'),'appended workspace immediately shows its icon');
 test.wait(465);
 test.wait(1200);

 // Insert into a gap while the existing workspaces are renumbered.
 pill.dragSource=icon(button(4),'a');pill.dragAddress='a';pill.dragWorkspace=fourth;pill.dragWorkspaceId=4;
 pill.dragPoint=Qt.point((left(button(1))+button(1).width+left(button(2)))/2,19);pill.dragging=true;
 test.wait(300);
 check(pill.insertAt===1 && button(2).gapBefore>0,'hover opens the insertion gap');
 pill.finishDrag(pill.dragPoint);WorkspaceSync.settled=false;
 Hyprland.rawEvent({name:'changeworkspaceid',data:'4,5'});Hyprland.rawEvent({name:'changeworkspaceid',data:'2,3'});
 w3.id=3;w3.name='3';fourth.id=5;fourth.name='5';
 const inserted=ws(2);Hyprland.workspaces.values=[w1,inserted,w3,fourth];move(a,inserted);
 test.wait(40);
 check(icon(button(4),'a')!==undefined && !pill.auditGhost.visible,'insertion freezes the old placement without a ghost');
 WorkspaceSync.settled=true;test.wait(600);
 check(button(2)!==null && icon(button(2),'a')!==undefined && icon(button(3),'b')!==undefined && button(4)===null,'insertion remaps icons to their new workspace IDs');
 instant(icon(button(2),'a'),'inserted workspace shows its icon without an arrival effect');

 // Freeze after the IPC models have already started to disagree.
 test.wait(1500);
 const placeholder=ws(-1);a.workspace=placeholder;WorkspaceSync.settled=false;
 test.wait(40);
 check(pill.frozen.placement.a===2 && icon(button(2),'a')!==undefined,'late freeze restores the last drawn placement instead of capturing a placeholder');
 a.workspace=inserted;WorkspaceSync.settled=true;test.wait(300);

 console.log(failures.length ? 'FAIL: '+failures.length+' workspace checks' : 'PASS: workspace checks');
 }catch(e){console.log('FAIL: '+e);}
 Qt.quit();
 } }
}
"""
if '--window-input' in sys.argv:
    start = shell_source.index(' const w1=ws(1)')
    end = shell_source.index(" console.log(failures.length", start)
    shell_source = shell_source[:start] + r"""
 const w1=ws(1),w2=ws(2);
 const a=win('a',w2,'same'),b=win('b',w2,'same'),c=win('c',w1,'single');
 let closed=[];
 for (const window of [a,b,c])
   window.wayland={appId:window.wayland.appId,close:()=>closed.push(window.address)};
 reset([a,b,c],[w1,w2]);Hyprland.commands=[];
 function click(app,which) { test.mouseClick(app,app.width/2,app.height/2,which);test.wait(300); }
 click(icon(button(1),'c'),Qt.RightButton);
 check(closed.join(',')==='c' && Hyprland.commands.length===0,'right-click requests only the individual window close without focusing');
 check(icon(button(1),'c').enabled && !icon(button(1),'c').closing,'close request waits for the application to actually close');
 click(icon(button(2),'a'),Qt.RightButton);
 check(pill.expandedWorkspace===2 && !icon(button(2),'b').icon.folded,'right-click expands a collapsed group');
 check(closed.join(',')==='c' && Hyprland.commands.length===0,'opening a group neither closes nor focuses a window');
 click(icon(button(2),'b'),Qt.RightButton);
 check(closed.join(',')==='c,b','right-click closes only the selected expanded window');
 Settings.groupWindows=false;test.wait(300);
 click(icon(button(2),'a'),Qt.RightButton);
 check(closed.join(',')==='c,b,a','right-click closes individual windows when grouping is disabled');

 const single=icon(button(1),'c');
 test.mousePress(single,single.width/2,single.height/2,Qt.RightButton);
 test.mouseMove(pill,-40,80,30);test.wait(30);
 check(!pill.dragging,'right-button movement never starts a window drag');
 test.mouseRelease(pill,-40,80,Qt.RightButton);test.wait(30);
 check(closed.join(',')==='c,b,a','right-button release outside the icon cancels close');
 click(single,Qt.LeftButton);
 check(Hyprland.commands.length===1 && Hyprland.commands[0]==='hl.dsp.focus({ window = "address:0xc" })','left-click still focuses an individual window');
 Settings.groupWindows=true;test.wait(300);Hyprland.commands=[];
 click(icon(button(2),'a'),Qt.LeftButton);
 check(pill.expandedWorkspace===2 && Hyprland.commands[0]==='hl.dsp.focus({ window = "address:0xa" })','left-click still expands and focuses a group');
 WorkspaceSync.settled=false;test.wait(30);
 click(icon(button(1),'c'),Qt.RightButton);
 check(closed.join(',')==='c,b,a','workspace renumbering blocks right-click close');
 WorkspaceSync.settled=true;
 Hyprland.commands=[];
 click(icon(button(1),'c'),Qt.MiddleButton);
 check(closed.join(',')==='c,b,a' && Hyprland.commands.join('|')==='hl.dsp.focus({ window = "address:0xc" })|hl.dsp.window.float({ action = "toggle", window = "address:0xc" })','middle-click focuses the window and floats or tiles it');
 Hyprland.commands=[];
 click(icon(button(2),'a'),Qt.MiddleButton);
 check(Hyprland.commands[1]==='hl.dsp.window.float({ action = "toggle", window = "address:0xa" })','middle-click on a group floats or tiles its first window');
""" + shell_source[end:]
if '--lifecycle' in sys.argv:
    start = shell_source.index(' const w1=ws(1)')
    end = shell_source.index(" console.log(failures.length", start)
    shell_source = shell_source[:start] + r"""
 const w1=ws(1),w2=ws(2);
 const a=win('a',w1,'first');
 reset([a],[w1,w2]);
 const b=win('b',w1,'second');
 Hyprland.toplevels.values=[a,b];test.wait(30);
 const entering=icon(button(1),'b');
 check(entering && entering.opacity>0 && entering.opacity<1 && entering.scale<1,'new app fades and scales into the left pill');
 test.wait(350);
 const exiting=icon(button(1),'b');
 Hyprland.toplevels.values=[a];test.wait(75);
 check(icon(button(1),'b')===exiting && exiting.opacity>=0.35 && exiting.scale<0.96 && exiting.transformOrigin===Item.Center,'closing app shrinks in place, still visible at 75 ms');
 let appLow=Infinity;for(let i=0;i<80;i++){test.wait(10);appLow=Math.min(appLow,pill.auditStrip.implicitWidth);}
 check(!icon(button(1),'b'),'closing app delegate retires after its exit');
 check(appLow>=pill.auditStrip.implicitWidth-0.5,'pill end follows a closing app without running past');
 const c=win('c',w2,'third');Hyprland.toplevels.values=[a,c];test.wait(400);
 Hyprland.toplevels.values=[a];test.wait(75);
 check(button(2)!==null && icon(button(2),'c') && icon(button(2),'c').opacity>=0.35,'last app exits before its workspace disappears');
 let wsLow=Infinity;for(let i=0;i<120;i++){test.wait(10);wsLow=Math.min(wsLow,pill.auditStrip.implicitWidth);}
 check(button(2)===null,'empty workspace retires after the last app exits');
 check(wsLow<pill.auditStrip.implicitWidth-1,'pill end bounces in past a lost workspace');
 Hyprland.toplevels.values=[a,b];test.wait(400);
 move(b,w2);test.wait(35);
 instant(icon(button(2),'b'),'workspace transfer remains immediate');
 check(!icon(button(1),'b'),'workspace transfer leaves no departing copy');
 Settings.reduceMotion=true;
 const d=win('d',w1,'fourth');Hyprland.toplevels.values=[a,b,d];test.wait(100);
 check(icon(button(1),'d').scale===1,'reduced motion has no entrance scaling');
 Hyprland.toplevels.values=[a,b];test.wait(120);
 check(icon(button(1),'d') && icon(button(1),'d').scale===1 && icon(button(1),'d').opacity>0,'reduced motion keeps the exit fade');
 test.wait(400);check(!icon(button(1),'d'),'reduced motion cleans up the closing delegate');
""" + shell_source[end:]

if '--snapshots' in sys.argv:
    start = shell_source.index(' const w1=ws(1)')
    end = shell_source.index(" console.log(failures.length", start)
    shell_source = shell_source[:start] + r"""
 const w1=ws(1),w2=ws(2),w3=ws(3);
 const a=win('a',w2,'incoming'),b=win('b',w3,'existing'),c=win('c',w1,'other'),d=win('d',w2,'spare');
 reset([b,c,a,d],[w1,w2,w3]);
 const beforeDrag=pill.lastWhole;
 pill.dragSource=icon(button(2),'a');pill.dragAddress='a';pill.dragWorkspace=w2;pill.dragWorkspaceId=2;pill.dragging=true;
 test.wait(100);
 check(pill.lastWhole===beforeDrag,'drag frames do not rebuild unchanged workspace placement');
 pill.cancelDrag();
 move(a,w3);test.wait(40);
 check(pill.lastWhole.placement.a===3 && pill.lastWhole.focused===1,'placement changes update the snapshot with unchanged workspace IDs and focus');
 Hyprland.focusedWorkspace=w3;test.wait(40);
 check(pill.lastWhole.focused===3,'focus changes update the snapshot');
 const beforeFreeze=pill.lastWhole;
 WorkspaceSync.settled=false;a.workspace=w1;Hyprland.focusedWorkspace=w1;test.wait(40);
 check(pill.lastWhole===beforeFreeze && pill.frozen.placement.a===3,'unsettled models retain the last consistent snapshot');
 WorkspaceSync.settled=true;test.wait(40);
 check(pill.lastWhole.placement.a===1 && pill.lastWhole.focused===1 && pill.frozen===null,'settling publishes the current placement and focus');
 Hyprland.toplevels.values=[b,c,d];test.wait(40);
 check(pill.lastWhole.placement.a===undefined,'closed windows leave the current snapshot');
 const atRest=pill.lastWhole;test.wait(100);
 check(pill.lastWhole===atRest,'unchanged models retain the same snapshot');
""" + shell_source[end:]

if '--mark-ink' in sys.argv:
    (target / 'assets/icons').mkdir(parents=True, exist_ok=True)
    (target / 'assets/icons/power-lock.svg').symlink_to(root / 'assets/icons/power-lock.svg')
    start = shell_source.index(' const w1=ws(1)')
    end = shell_source.index(' console.log(failures.length', start)
    shell_source = shell_source[:start] + r'''
 const w1=ws(1),w2=ws(2),w3=ws(3);
 const a=win('a',w1,'first'),b=win('b',w2,'second');
 const c=win('c',w3,'third'),d=win('d',w3,'fourth');
 reset([a,b,c,d],[w1,w2,w3]);
 const mark=pill.auditMark;
 const apps=[icon(button(1),'a'),icon(button(2),'b'),icon(button(3),'c'),icon(button(3),'d')];
 const artworkApp=apps[3];
 if (artworkApp.source!==undefined) {
   artworkApp.source=Qt.resolvedUrl('assets/icons/power-lock.svg');test.wait(600);
   check(artworkApp.hasIcon,'real artwork loads alongside fallback glyphs');
 }
 function artwork(item) {
   if (item.fitsInk!==undefined) return item;
   for (const child of item.children) { const found=artwork(child);if(found)return found; }
   return null;
 }
 function coverage(app) {
   const x=app.mapToItem(pill.auditStrip,app.inkLeft,0).x;
   const right=app.mapToItem(pill.auditStrip,app.inkLeft+app.inkWidth,0).x;
   return Math.max(0,Math.min(right,mark.x+mark.frontRight)-Math.max(x,mark.x+mark.frontLeft))/(right-x);
 }
 let partial=0,passing=0,separate=0,maxError=0,artError=0;
 function sample() {
   for (const app of apps) {
     const covered=coverage(app);
     const expected=Theme.restOpacity+(1-Theme.restOpacity)*covered*covered*(3-2*covered);
     maxError=Math.max(maxError,Math.abs(app.inkOpacity-expected));
     if(app.inkOpacity>Theme.restOpacity+0.001 && app.inkOpacity<0.999)partial++;
   }
   if(apps[1].inkOpacity>Theme.restOpacity+0.001)passing++;
   if(Math.abs(apps[2].inkOpacity-apps[3].inkOpacity)>0.01)separate++;
   const art=artwork(artworkApp);
   if(art)artError=Math.max(artError,Math.abs(art.opacity-artworkApp.inkOpacity));
 }
 check(apps[0].inkOpacity===1 && apps.slice(1).every(app=>app.inkOpacity===Theme.restOpacity),
   'icons start fully lit only inside the mark');
 Hyprland.focusedWorkspace=w3;
 check(apps[0].inkOpacity===1 && apps[2].inkOpacity===Theme.restOpacity,
   'focus alone does not light the destination before the mark arrives');
 for(let ms=0;ms<600;ms+=10){test.wait(10);sample();}
 check(maxError<0.001,'brightness follows the drawn mark on every sampled frame');
 check(partial>0 && separate>0,'icons brighten smoothly and individually as the edge crosses them');
 check(passing>0,'icons on an intermediate workspace light as the mark passes');
 check(artError<0.001,'loaded artwork follows coverage without an extra opacity fade');
 check(apps[0].inkOpacity===Theme.restOpacity && apps[2].inkOpacity===1 && apps[3].inkOpacity===1,
   'destination icons finish at full opacity and the source dims');
 Hyprland.focusedWorkspace=w1;test.wait(60);sample();
 Hyprland.focusedWorkspace=w3;
 for(let ms=0;ms<500;ms+=10){test.wait(10);sample();}
 check(maxError<0.001 && artError<0.001,'interrupted switches retain coverage without a trailing fade');
 OpenPopup.selected=button(2);test.wait(500);
 check(apps[1].inkOpacity===1 && apps[2].inkOpacity===Theme.restOpacity,
   'keyboard selection lights the icons under its mark');
 OpenPopup.selected=null;test.wait(500);
 Settings.reduceMotion=true;Hyprland.focusedWorkspace=w1;test.wait(400);
 check(apps[0].inkOpacity===1 && apps.slice(1).every(app=>app.inkOpacity===Theme.restOpacity),
   'reduced motion retains full and resting opacity at the mark destination');
 console.log(failures.length?'FAIL: '+failures.length+' mark lighting checks':'PASS: workspace mark lighting');
 Qt.quit();return;
''' + shell_source[end:]

if '--marks' in sys.argv:
    shell_source=shell_source.replace('import qs.src.services', 'import qs.src.services\nimport qs.src.components', 1)
    shell_source=shell_source.replace(' property var failures: []', ''' property var failures: []
 Component { id: sharedMark; FlowMark { width: 600; height: 38; slabHeight: Theme.barHeight; wallLeft: 0; wallRight: 600; wantLeft: 30; wantRight: 60 } }
''', 1)
    start=shell_source.index(" const w1=ws(1)")
    end=shell_source.index(" console.log(failures.length", start)
    shell_source=shell_source[:start]+r'''
 const w1=ws(1),w2=ws(2),w3=ws(3),empty=ws(4);
 const a=win('a',w1,'first'),b=win('b',w2,'second'),c=win('c',w3,'third');
 reset([a,b,c],[w1,w2,w3]);
 const mark=pill.auditMark;
 check(mark.thickness===Theme.barHeight-8 && mark.slabTop===mark.slabY+4,'workspace mark gains 2px vertically and stays centred');
 check(mark.inset===Theme.markInset+3,'workspace mark retains its horizontal inset');
 empty.active=true;w1.active=false;
 Hyprland.workspaces.values=[w1,w2,w3,empty];Hyprland.focusedWorkspace=empty;
 let extraMarks=0,maxError=0;
 for(let ms=0;ms<800;ms+=10) {
   test.wait(10);
   if(mark.box2.z!==0 || mark.box3.z!==0 || Math.abs(mark.box0.x-mark.frontLeft)>0.001 || Math.abs(mark.box1.z-mark.bulbWidth)>0.001) extraMarks++;
   if(ms===140) check(Math.abs(mark.headLeft-mark.wantLeft)>2,'slower workspace mark is still travelling after 150ms');
   if(ms>=350) maxError=Math.max(maxError,Math.abs(mark.headLeft-mark.wantLeft),Math.abs(mark.headRight-mark.wantRight));
 }
 console.log('TRACE: new empty workspace: extra mark samples='+extraMarks+', error after 350ms='+maxError.toFixed(2));
 check(extraMarks===0,'first-to-last jump draws only the active mark and wall bulge');
 check(maxError<1,'workspace mark settles within 350ms');
 check(mark.placedOn===button(4),'new empty workspace receives the mark');

 // Adjacent moves and interrupted reversals retain spring motion.
 empty.active=false;w3.active=true;Hyprland.focusedWorkspace=w3;test.wait(60);
 check(mark.animating,'adjacent workspace change retains spring motion');
 check(mark.box2.z===0 && mark.box3.z===0,'adjacent workspace change has no trailing mark or connector');
 test.wait(300);
 check(Math.abs(mark.headLeft-mark.wantLeft)<1 && Math.abs(mark.headRight-mark.wantRight)<1,'mark follows layout after removing the empty slot');
 empty.active=true;w3.active=false;Hyprland.focusedWorkspace=empty;test.wait(60);
 w3.active=true;empty.active=false;Hyprland.focusedWorkspace=w3;test.wait(300);
 check(Math.abs(mark.headRight-mark.wantRight)<1 && Math.abs(mark.headLeft-mark.wantLeft)<1,'interrupted adjacent move settles promptly');
 Settings.reduceMotion=true;Hyprland.focusedWorkspace=w1;test.wait(300);
 check(Math.abs(mark.headLeft-mark.wantLeft)<1 && Math.abs(mark.headRight-mark.wantRight)<1,'reduced motion reaches its destination promptly');
 Settings.reduceMotion=false;
 const power=sharedMark.createObject(scene),keys=sharedMark.createObject(scene,{curve:Theme.smooth});
 test.wait(50);power.placed=true;keys.placed=true;
 power.wantLeft=160;power.wantRight=190;keys.wantLeft=160;keys.wantRight=190;
 test.wait(280);
 check(Math.abs(power.headLeft-power.wantLeft)<1 && Math.abs(power.headRight-power.wantRight)<1,'shared power selector motion settles promptly');
 check(Math.abs(keys.headLeft-keys.wantLeft)<1 && Math.abs(keys.headRight-keys.wantRight)<1,'keyboard selection motion settles promptly');

 // Overshoot still compresses the mark against the pill's ends.
 const edge=sharedMark.createObject(scene,{atLast:true,wallRight:190});test.wait(50);
 edge.placed=true;
 edge.wantLeft=160;edge.wantRight=190;
 let peakPress=0,escaped=false;
 for(let ms=0;ms<300;ms+=10) {
   test.wait(10);peakPress=Math.max(peakPress,edge.press);
   escaped=escaped || edge.frontRight>edge.wallRight;
 }
 check(peakPress>0 && !escaped,'spring overshoot keeps the right-wall bounce inside the pill');
 edge.atLast=false;edge.atFirst=true;edge.wantLeft=0;edge.wantRight=30;
 peakPress=0;escaped=false;
 for(let ms=0;ms<300;ms+=10) {
   test.wait(10);peakPress=Math.max(peakPress,edge.press);
   escaped=escaped || edge.frontLeft<edge.wallLeft;
 }
 check(peakPress>0 && !escaped,'spring overshoot keeps the left-wall bounce inside the pill');
 console.log(failures.length ? 'FAIL: '+failures.length+' mark checks' : 'PASS: workspace mark geometry and timing');
 Qt.quit();return;
''' + shell_source[end:]
if '--mark-input' in sys.argv:
    start=shell_source.index(" const w1=ws(1)")
    end=shell_source.index(" console.log(failures.length", start)
    shell_source=shell_source[:start]+r'''
 const w1=ws(1),w2=ws(2),w3=ws(3);
 const a=win('a',w1,'first'),b=win('b',w2,'second'),c=win('c',w3,'third');
 reset([a,b,c],[w1,w2,w3]);
 const mark=pill.auditMark;
 function background(id) { const item=button(id); return left(item)+item.width+4; }
 function pressBackground(id) { test.mousePress(pill,background(id),19); test.wait(20); }
 let x=background(1);
 test.mouseClick(pill,x,19);test.wait(20);
 check(Hyprland.commands.length===0,'background click on the current workspace remains a click');
 const originalLeft=mark.wantLeft,originalRight=mark.wantRight;
 pressBackground(1);
 test.mouseMove(pill,x+2,19,20);
 test.mouseMove(pill,x+40,19,20);test.wait(20);
 check(mark.wantLeft===originalLeft && mark.wantRight===originalRight && mark.placedOn===button(1),
   'dragging the workspace background does not move the selection mark');
 check(!pill.dragging && Hyprland.commands.length===0,'background gesture neither drags windows nor switches workspaces');
 test.mouseRelease(pill,-40,19);test.wait(500);
 check(Hyprland.commands.length===0 && mark.placedOn===button(1),'release outside the pill keeps the focused workspace');

 test.mouseClick(pill,background(2),19);test.wait(30);
 check(Hyprland.commands.length===1 && Hyprland.commands[0]==='hl.dsp.focus({ workspace = 2 })',
   'background click on another workspace still requests one focus switch');
 check(mark.placedOn===button(1),'mark follows compositor focus rather than the pointer');
 w1.active=false;w2.active=true;Hyprland.focusedWorkspace=w2;test.wait(500);
 check(mark.placedOn===button(2),'compositor focus moves the selection mark');
 OpenPopup.selected=button(3);test.wait(500);
 check(mark.placedOn===button(3),'keyboard selection still moves the mark');
 OpenPopup.selected=null;test.wait(500);
 check(mark.placedOn===button(2),'leaving keyboard selection restores the focused mark');

 Hyprland.commands=[];
 pressBackground(2);test.mouseMove(pill,background(3),19,20);test.wait(20);
 WorkspaceSync.settled=false;test.wait(20);
 test.mouseRelease(pill,background(3),19);WorkspaceSync.settled=true;test.wait(500);
 check(Hyprland.commands.length===0,'workspace renumbering cancels background input without switching focus');

 const app=icon(button(2),'b');
 test.mousePress(app,app.width/2,19);
 test.mouseMove(pill,left(app)+app.width/2+30,19,20);test.wait(30);
 check(pill.dragging,'icon gesture still drags its window');
 test.mouseRelease(pill,-40,80);test.wait(30);
 check(!pill.dragging,'window drag still releases normally');
 console.log(failures.length ? 'FAIL: '+failures.length+' mark input checks' : 'PASS: fixed mark, workspace clicks, keyboard selection and window dragging');
 Qt.quit();return;
''' + shell_source[end:]
if '--regressions' in sys.argv:
    shell_source=shell_source.replace(' property var failures: []', ''' property var failures: []
 property string captureAddress: ""
 property var samples: []
 property var frameUpdate: null
 FrameAnimation { running: suite.frameUpdate !== null; onTriggered: {
   const update=suite.frameUpdate;suite.frameUpdate=null;update();
 } }
 FrameAnimation { running: suite.captureAddress !== "" }
 Connections { target: scene; function onFrameSwapped() {
   if (!suite.captureAddress) return;
   for (let i=0;i<pill.auditWorkspaces.count;i++) {
     const b=pill.auditWorkspaces.itemAt(i),app=icon(b,suite.captureAddress);
     const before=pill.auditWorkspaces.itemAt(i-1);
     if (app && app.visible) suite.samples.push({x:left(app),width:app.width,right:pill.auditStrip.implicitWidth,beforeEnd:before?left(before)+before.width:0,offset:app.shift,opacity:app.opacity,ghost:pill.auditGhost.visible,workspace:b.workspaceInfo.id});
   }
 } }
''')
    start=shell_source.index(" const w1=ws(1)")
    end=shell_source.index(" console.log(failures.length", start)
    shell_source=shell_source[:start]+r'''
 const w1=ws(1),w2=ws(2),w3=ws(3);
 const a=win('a',w2,'incoming'),b=win('b',w3,'existing'),c=win('c',w1,'other');
 reset([b,c,a],[w1,w2,w3]);suite.samples=[];suite.captureAddress='a';
 move(a,w3);test.wait(30);
 WorkspaceSync.settled=false;
 Hyprland.rawEvent({name:'changeworkspaceid',data:'3,2'});
 const compacted=ws(2);Hyprland.workspaces.values=[w1,compacted];
 a.workspace=compacted;b.workspace=compacted;test.wait(35);
 WorkspaceSync.settled=true;test.wait(200);
 test.wait(800);suite.captureAddress='';
 check(suite.samples.length>0 && suite.samples.every(s=>s.offset===0 && s.opacity===1 && !s.ghost),'move and compaction never bounce, fade or retain a ghost');
 instant(icon(button(2),'b'),'compaction leaves the surviving icon still');

 // Use separate, contiguous source and destination IDs for a newly appended workspace.
 a.workspace=w2;w2.id=3;w2.name='3';reset([b,c,a],[w1,compacted,w2]);
 pill.dragSource=icon(button(3),'a');pill.dragAddress='a';pill.dragWorkspace=w2;pill.dragWorkspaceId=3;
 pill.dragPoint=Qt.point(0,19);pill.dragging=true;test.wait(300);
 const slot=pill.auditNewWorkspace;
 pill.dragPoint=Qt.point(Math.min(pill.width-2,slot.x+slot.width/2),19);pill.finishDrag(pill.dragPoint);
 suite.samples=[];suite.captureAddress='a';
 const appended=ws(4);suite.frameUpdate=()=>{
   Hyprland.workspaces.values=[w1,compacted,w2,appended];a.workspace=appended;
   // Exercise snapshotting before Qt polishes newly created delegates.
   pill.snapshot();
 };
 test.wait(900);suite.captureAddress='';
 const endIcon=icon(button(4),'a'),endX=left(endIcon);
 const destinationSamples=suite.samples.filter(s=>s.workspace===4);
 console.log('TRACE: appended icon first frames: '+JSON.stringify(destinationSamples.slice(0,8))+'; settled x='+endX);
 check(destinationSamples.length>0 && destinationSamples.every(s=>s.x>=s.beforeEnd),'an appended icon never crosses earlier workspaces from the beginning of the strip');
 check(destinationSamples.every(s=>s.x+s.width<=s.right+2),'an appended icon stays inside the drawn strip');
 check(destinationSamples.every(s=>s.offset===0 && s.opacity===1 && !s.ghost),'appended icon is fully visible without a bounce, fade or ghost in every rendered frame');
''' + shell_source[end:]
    if '--real-icons' in sys.argv:
        shell_source=shell_source.replace("win('a',w2,'incoming'),b=win('b',w3,'existing'),c=win('c',w1,'other')", "win('a',w2,'kitty'),b=win('b',w3,'firefox'),c=win('c',w1,'thunar')")
if '--badge-alignment' in sys.argv:
    shell_source=shell_source.replace('height: 38 } }', 'height: 38; badgeLayer: badgeOverlay } Item { id: badgeOverlay; anchors.fill: parent } }', 1)
    start=shell_source.index(" const w1=ws(1)")
    end=shell_source.index(" console.log(failures.length", start)
    shell_source=shell_source[:start]+r'''
 Settings.groupWindowBadgeStyle='dot';
 const w1=ws(1),w2=ws(2);
 const a=win('a',w2,'kitty'),b=win('b',w2,'kitty');
 reset([a,b],[w1,w2]);
 const app=icon(button(2),'a'),badge=app.auditBadge;
 function aligned(why) {
   const expected=app.mapToItem(badge.parent,badge.localAt.x,badge.localAt.y);
   check(Math.abs(badge.y-expected.y)<0.01,
     why+': badge y='+badge.y+', expected='+expected.y);
 }
 aligned('startup group');
 // A bar-height change recentres icons without changing their horizontal slots.
 pill.height+=8;test.wait(100);
 aligned('group after vertical relayout');
 Settings.groupWindowBadgeStyle='badge';test.wait(100);
 aligned('count after vertical relayout');
''' + shell_source[end:]
if '--app-names' in sys.argv:
    applications = target / 'data/applications'
    applications.mkdir(parents=True, exist_ok=True)
    (applications / 'obsidian.desktop').write_text('[Desktop Entry]\nType=Application\nName=Obsidian\nExec=obsidian\nIcon=obsidian\nStartupWMClass=obsidian\n')
    (applications / 'org.example.Editor.desktop').write_text('[Desktop Entry]\nType=Application\nName=Full ID Editor\nExec=editor\n')
    (applications / 'editor.desktop').write_text('[Desktop Entry]\nType=Application\nName=Short ID Editor\nExec=editor\n')
    (applications / 'steam.desktop').write_text('[Desktop Entry]\nType=Application\nName=Steam\nExec=steam\nIcon=steam\nStartupWMClass=steam\n')
    hicolor = target / 'data/icons/hicolor'
    (hicolor / 'scalable/apps').mkdir(parents=True)
    (hicolor / 'index.theme').write_text('[Icon Theme]\nName=Hicolor\nDirectories=scalable/apps\n\n[scalable/apps]\nSize=16\nMinSize=8\nMaxSize=512\nType=Scalable\n')
    (hicolor / 'scalable/apps/steam_icon_440.svg').write_text('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16"><rect width="16" height="16"/></svg>')
    start = shell_source.index(' const w1=ws(1)')
    end = shell_source.index(" console.log(failures.length", start)
    shell_source = shell_source[:start] + r'''
 const w1=ws(1);
 const a=win('a',w1,'md.obsidian.Obsidian');
 reset([a],[w1]);
 function label(app) { return app.children.find(c=>c.anchorItem===app && c.text!==undefined).text; }
 const app=icon(button(1),'a');
 check(label(app)==='Obsidian','Obsidian tooltip uses its desktop name for a reverse-domain app ID');
 check(app.iconName==='obsidian','reverse-domain lookup also resolves the desktop icon');
 a.wayland={appId:'obsidian'};test.wait(100);
 check(label(icon(button(1),'a'))==='Obsidian','short app IDs keep their desktop names');
 a.wayland={appId:'org.example.Editor'};test.wait(100);
 check(label(icon(button(1),'a'))==='Full ID Editor','full app ID match takes precedence over the short ID');
 a.wayland={appId:'org.example.UnknownApp'};test.wait(100);
 check(label(icon(button(1),'a'))==='org.example.UnknownApp','unmatched app IDs retain their original fallback');
 for (const game of ['steam_app_3175395258','gamescope','P5R.exe']) {
   a.wayland={appId:game};test.wait(100);
   check(icon(button(1),'a').iconName===Theme.gameIcon,'a game draws the gamepad: '+game);
 }
 a.wayland={appId:'steam_app_440'};test.wait(100);
 check(icon(button(1),'a').iconName==='steam_icon_440','a Steam game with its own drawing draws that');
 a.wayland={appId:'steam'};test.wait(100);
 check(icon(button(1),'a').iconName==='steam','Steam itself keeps its own icon');
''' + shell_source[end:]
(target/'shell.qml').write_text(shell_source)
env=dict(os.environ,QT_QPA_PLATFORM='offscreen',QT_QUICK_BACKEND='software',XDG_RUNTIME_DIR=str(target/'runtime'),XDG_CACHE_HOME=str(target/'cache'))
if '--app-names' in sys.argv:
    env.update(XDG_DATA_HOME=str(target/'data'), XDG_DATA_DIRS=str(target/'system-data'))
for key in ('WAYLAND_DISPLAY','HYPRLAND_INSTANCE_SIGNATURE'):env.pop(key,None)
res=subprocess.run(['quickshell','-p',str(target),'--no-color'],env=env,capture_output=True,text=True,timeout=30)
out=res.stdout+res.stderr
print(out,end='')
folder.cleanup()
errors=('ReferenceError:', 'TypeError:', 'Binding loop', 'Cannot assign', 'Unable to assign', 'Failed to load configuration')
raise SystemExit(0 if res.returncode==0 and 'PASS:' in out and 'FAIL:' not in out and not any(error in out for error in errors) else 1)
