import Quickshell
import Quickshell.Wayland
import QtQuick

// the top bar; keeps windows below it and opens the pull down sheet
PanelWindow {
    id: root

    anchors { top: true; left: true; right: true }
    // landscape: over the app, gone after 5 s, back with a tap on the thin strip left at the top
    readonly property bool side: Dyn.sideways
    property bool shown: !side
    onSideChanged: { shown = true; hideTimer.restart(); }
    Timer { id: hideTimer; interval: 5000; onTriggered: if (root.side && !Status.barHeld && !Status.dragging) root.shown = false; }
    implicitHeight: shown ? Status.barHeight : 10
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: side ? 0 : Status.barHeight
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "phone-statusbar"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    BarRow {
        id: row
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: Status.barHeight
        glass: root.side
        opacity: root.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Phone.conf.animations !== "off" ? 150 : 0 } }
    }
    Binding { target: Dyn; property: "iconsLeft"; value: row.iconsLeft }

    // left half notifications, right half quick settings; the camera hole is in the left half
    MouseArea {
        anchors.fill: parent
        property real startY: 0
        property real startT: 0
        onPressed: mouse => {
            if (root.side) {
                hideTimer.restart();
                if (!root.shown) {
                    root.shown = true;
                    mouse.accepted = false;
                    return;
                }
            }
            startY = mouse.y;
            startT = Date.now();
            Status.barHeld = true;
            Status.side = mouse.x < root.width / 2 ? 0 : 1;
        }
        onPositionChanged: mouse => {
            const dy = mouse.y - startY;
            if (!Status.dragging && dy <= 0)
                return;
            Status.grab(startT);
            Status.track(dy);
            Status.pull = Math.max(0.001, Math.min(1, dy / root.screen.height));
        }
        onReleased: {
            Status.barHeld = false;
            if (root.side)
                hideTimer.restart();
            if (Status.dragging)
                Status.releasePull(root.screen.height, 0.3);
        }
        onCanceled: {
            Status.barHeld = false;
            if (Status.dragging)
                Status.settleTo(0);
        }
    }
}
