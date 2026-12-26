import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: root

    property bool active: false
    property bool captureInput: false
    property bool inputArmed: false
    property real blackOpacity: 0.0

    Behavior on blackOpacity {
        NumberAnimation {
            duration: root.active ? 350 : 150
            easing.type: root.active ? Easing.InOutCubic : Easing.OutCubic
        }
    }

    Timer {
        id: shaderEngageTimer
        interval: 370
        repeat: false
        onTriggered: {
            if (root.active && !shaderApplyProc.running) {
                shaderApplyProc.running = true;
            }
        }
    }

    // Small grace window so releasing Cmd+Shift+O or initial surface map
    // doesn't immediately dismiss the fake screen-off.
    Timer {
        id: inputArmTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (root.active && root.captureInput) {
                root.inputArmed = true;
            }
        }
    }

    Process {
        id: shaderApplyProc
        command: [Quickshell.env("HOME") + "/.local/bin/omarchy-black-overlay", "apply-shader"]
    }

    Process {
        id: wakeProc
        command: [Quickshell.env("HOME") + "/.local/bin/omarchy-black-overlay", "off"]
    }

    function requestWake(): void {
        if (!root.active || !root.captureInput || !root.inputArmed) {
            return;
        }
        shaderEngageTimer.stop();
        inputArmTimer.stop();
        root.inputArmed = false;
        root.captureInput = false;
        root.active = false;
        root.blackOpacity = 0.0;
        if (!wakeProc.running) {
            wakeProc.running = true;
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property ShellScreen modelData

            Region {
                id: emptyRegion
            }

            screen: modelData
            visible: root.active || root.blackOpacity > 0.001
            color: Qt.rgba(0, 0, 0, root.blackOpacity)
            surfaceFormat.opaque: false
            mask: (root.active && root.captureInput) ? null : emptyRegion

            WlrLayershell.namespace: "omarchy-blackout"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: (root.active && root.captureInput)
                ? WlrKeyboardFocus.Exclusive
                : WlrKeyboardFocus.None

            anchors.top: true
            anchors.bottom: true
            anchors.left: true
            anchors.right: true

            FocusScope {
                anchors.fill: parent
                focus: root.active && root.captureInput

                Keys.onPressed: function(event) {
                    if (root.active && root.captureInput) {
                        event.accepted = true;
                        if (!event.isAutoRepeat) {
                            root.requestWake();
                        }
                    }
                }

                MouseArea {
                    id: wakeMouseArea
                    anchors.fill: parent
                    enabled: root.active && root.captureInput
                    hoverEnabled: true
                    acceptedButtons: Qt.AllButtons
                    cursorShape: Qt.BlankCursor

                    property bool hasAnchor: false
                    property real anchorX: 0
                    property real anchorY: 0

                    Connections {
                        target: root
                        function onActiveChanged() {
                            if (root.active) {
                                wakeMouseArea.hasAnchor = false;
                            }
                        }
                        function onInputArmedChanged() {
                            if (root.inputArmed && wakeMouseArea.containsMouse) {
                                wakeMouseArea.anchorX = wakeMouseArea.mouseX;
                                wakeMouseArea.anchorY = wakeMouseArea.mouseY;
                                wakeMouseArea.hasAnchor = true;
                            }
                        }
                    }

                    onEntered: {
                        anchorX = mouseX;
                        anchorY = mouseY;
                        hasAnchor = true;
                    }

                    onPositionChanged: function(mouse) {
                        if (!root.inputArmed) {
                            anchorX = mouse.x;
                            anchorY = mouse.y;
                            hasAnchor = true;
                            return;
                        }
                        if (!hasAnchor) {
                            anchorX = mouse.x;
                            anchorY = mouse.y;
                            hasAnchor = true;
                            return;
                        }
                        if (Math.abs(mouse.x - anchorX) + Math.abs(mouse.y - anchorY) > 4) {
                            root.requestWake();
                        }
                    }

                    onPressed: function(mouse) {
                        mouse.accepted = true;
                        root.requestWake();
                    }

                    onWheel: function(wheel) {
                        wheel.accepted = true;
                        root.requestWake();
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "blackout"

        function toggle(): void {
            if (root.active) {
                off();
            } else {
                idleOn();
            }
        }

        function on(): void {
            inputArmTimer.stop();
            root.inputArmed = false;
            root.captureInput = false;
            root.active = true;
            root.blackOpacity = 1.0;
            shaderEngageTimer.restart();
        }

        function idleOn(): void {
            root.inputArmed = false;
            root.captureInput = true;
            root.active = true;
            root.blackOpacity = 1.0;
            shaderEngageTimer.restart();
            inputArmTimer.restart();
        }

        function off(): void {
            shaderEngageTimer.stop();
            inputArmTimer.stop();
            root.inputArmed = false;
            root.captureInput = false;
            root.active = false;
            root.blackOpacity = 0.0;
        }
    }
}
