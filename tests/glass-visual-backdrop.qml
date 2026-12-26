// Synthetic content rendered by a separate Wayland client, never supplied to
// Fenestra as an image or wallpaper. Background layer covers bar reservations;
// the normal application window is the source behind Settings/Launcher.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

ShellRoot {
    id: harness
    property int phase: 0
    property bool opticalMode: false
    property bool edgeMode: false
    property int presses: 0
    property point lastPress: Qt.point(-1, -1)

    component Pattern: Item {
        required property int phase
        required property bool opticalMode
        Rectangle { anchors.fill: parent; color: "#172134" }
        // Large bright/dark cells with an 8px contrasting stripe on each.
        // Inverting the phase changes every cell without moving the client.
        Repeater {
            model: parent.opticalMode ? 0 : Math.ceil(parent.width / 48) * Math.ceil(parent.height / 48)
            delegate: Rectangle {
                required property int index
                readonly property int columns: Math.max(1, Math.ceil(parent.width / 48))
                readonly property bool bright: ((index % columns + Math.floor(index / columns) + parent.phase) % 2) === 0
                x: (index % columns) * 48
                y: Math.floor(index / columns) * 48
                width: 48; height: 48
                color: bright ? "#fafbff" : "#101826"
                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 8
                    color: parent.bright ? "#147bb2" : "#c65886"
                }
            }
        }
        // Smooth horizontal cycles allow phase/correlation measurement of
        // spatial refraction in a bare, independent compositor lens.
        Repeater {
            model: parent.opticalMode ? (Math.ceil(parent.height / 48) + 1)
                * (harness.edgeMode ? Math.ceil(parent.width / 80) : 1) : 0
            delegate: Rectangle {
                required property int index
                // For arbitrary edge positions, stagger adjacent columns
                // by a quarter period. A straight ramp on its own cannot
                // distinguish translation from a brightness change.
                readonly property int rows: Math.ceil(parent.height / 48) + 1
                readonly property int column: Math.floor(index / rows)
                x: column * 80
                y: (index % rows) * 48 - (column % 4) * 12
                width: harness.edgeMode ? 80 : parent.width
                height: 48
                id: ramp
                readonly property bool reverse: parent.phase % 2 !== 0
                gradient: Gradient {
                    GradientStop { position: 0; color: ramp.reverse ? "#f5f5f5" : "#101010" }
                    GradientStop { position: .5; color: ramp.reverse ? "#101010" : "#f5f5f5" }
                    GradientStop { position: 1; color: ramp.reverse ? "#f5f5f5" : "#101010" }
                }
            }
        }
        // Keep the witness recognizable in full screenshots.
        Text {
            anchors.centerIn: parent
            visible: !parent.opticalMode
            text: "Independent application · fixture " + parent.phase
            color: "#fed56a"; font.pixelSize: 24
            style: Text.Outline; styleColor: "#101010"
        }
    }

    PanelWindow {
        id: backdrop
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "fenestra-qa-pattern"
        WlrLayershell.layer: WlrLayer.Background
        mask: Region {}
        color: "transparent"
        Pattern {
            anchors.fill: parent
            phase: app.visible ? 0 : harness.phase
            opticalMode: false
        }
    }

    FloatingWindow {
        id: app
        visible: false
        // Ordinary maximized xdg-toplevel, not fullscreen: top/overlay
        // layers must remain visible and native optical samples must never
        // fall onto the unchanged synthetic wallpaper in a half-width tile.
        maximized: true
        title: "Fenestra independent optical witness"
        implicitWidth: 1200; implicitHeight: 760
        color: "transparent"
        Pattern { anchors.fill: parent; phase: harness.phase; opticalMode: harness.opticalMode }
        MouseArea {
            anchors.fill: parent
            onClicked: mouse => {
                harness.lastPress = Qt.point(mouse.x, mouse.y)
                harness.presses++
            }
        }
    }

    IpcHandler {
        target: "opticalWitness"
        function edgeMode(): void { harness.edgeMode = true }
        function optical(on: bool): void { harness.opticalMode = on }
        function configure(phase: int, window: bool): void {
            harness.phase = phase
            app.visible = window
        }
        function state(): string {
            return JSON.stringify({presses: harness.presses, click: [harness.lastPress.x, harness.lastPress.y],
                phase: harness.phase, shown: app.visible,
                window: [app.width, app.height], display: [backdrop.width, backdrop.height]})
        }
    }
}
