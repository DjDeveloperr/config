import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "OsdModel.js" as OsdModel

Item {
  id: root

  property bool opened: false
  property string icon: ""
  property string message: ""
  property string iconKey: ""
  property int value: 0
  property int maxValue: 100
  property bool hasProgress: true
  property int duration: 1350

  readonly property bool mediaOsd: iconKey.indexOf("media") === 0 || iconKey.indexOf("player") === 0
  readonly property bool isMuted: iconKey.indexOf("mute") >= 0 || iconKey.indexOf("off") >= 0 || (hasProgress && value <= 0)

  // Outer shadow/refraction padding around the pill inside the layer-shell
  // surface. Must match OSD_PAD_* constants in hypr-liquid-glass.
  readonly property int glassPadLeft: 36
  readonly property int glassPadRight: 36
  readonly property int glassPadTop: 28
  readonly property int glassPadBottom: 44

  // Sleek macOS Tahoe Liquid Glass capsule proportions.
  readonly property int pillHeight: 54
  readonly property int padX: 22
  readonly property int gap: 14
  readonly property int messageGap: 10
  readonly property int barWidth: 164
  readonly property int barHeight: 7
  readonly property int maxMessageWidth: root.mediaOsd ? 310 : 190

  readonly property int iconInkWidth: Math.ceil(iconMetrics.tightBoundingRect.width)
  readonly property int iconWidth: root.hasProgress
    ? Math.max(root.iconInkWidth, Math.ceil(widestIconMetrics.tightBoundingRect.width))
    : root.iconInkWidth
  readonly property int valueWidth: Math.ceil(Math.max(valueMetrics.advanceWidth, messageMetrics.advanceWidth))
  readonly property int messageWidth: Math.min(Math.ceil(messageMetrics.advanceWidth), root.maxMessageWidth)
  readonly property int contentWidth: root.hasProgress
    ? root.iconWidth + root.gap + root.barWidth + root.gap + root.valueWidth
    : (root.message === "" ? root.iconWidth : root.iconWidth + root.messageGap + root.messageWidth)
  readonly property int pillWidth: Math.max(root.pillHeight, root.padX + root.contentWidth + root.padX)

  function iconFor(name, percent) {
    return OsdModel.iconFor(name, percent)
  }

  function show(iconName, rawMessage, rawValue, rawMax, rawProgressText, rawDuration) {
    var next = OsdModel.stateForShow(iconName, rawMessage, rawValue, rawMax, rawProgressText, rawDuration, Commons.I18n.formatNumber)
    iconKey = next.iconKey
    maxValue = next.maxValue
    hasProgress = next.hasProgress
    value = next.value
    message = next.message
    icon = next.icon
    duration = next.duration
    opened = true
    if (duration > 0) hideTimer.restart()
    else hideTimer.stop()
  }

  function open(payloadJson) {
    try {
      var p = JSON.parse(payloadJson || "{}")
      show(
        p.icon || "",
        p.message || "",
        p.value === undefined ? "" : String(p.value),
        p.max === undefined ? "100" : String(p.max),
        p.progressText || "",
        p.duration === undefined ? "1350" : String(p.duration)
      )
    } catch (e) {}
  }

  function close() { opened = false }

  Timer {
    id: hideTimer
    interval: root.duration
    onTriggered: root.opened = false
  }

  TextMetrics {
    id: messageMetrics
    font.family: Style.font.family
    font.weight: Font.DemiBold
    font.pixelSize: 13
    text: root.message
  }

  TextMetrics {
    id: valueMetrics
    font: messageMetrics.font
    text: Commons.I18n.formatNumber(100) + "%"
  }

  TextMetrics {
    id: iconMetrics
    font.family: Style.font.family
    font.pixelSize: 19
    text: root.icon
  }

  TextMetrics {
    id: widestIconMetrics
    font: iconMetrics.font
    text: OsdModel.widestIcon
  }

  ShellIpc {
    target: "osd"
    function show(payloadJson: string): string {
      root.open(payloadJson)
      return "ok"
    }
    function close(): string { root.close(); return "ok" }
    function state(): string { return root.opened ? "open" : "closed" }
    function ping(): string { return "ok" }
  }

  PanelWindow {
    id: panel

    property var targetScreen: null

    function focusedScreen() {
      var monitor = Hyprland.focusedMonitor
      var name = monitor ? String(monitor.name || "") : ""
      for (var i = 0; i < Quickshell.screens.length; i++) {
        if (Quickshell.screens[i].name === name) return Quickshell.screens[i]
      }
      return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    }

    Connections {
      target: root
      function onOpenedChanged() {
        panel.targetScreen = root.opened ? panel.focusedScreen() : null
        if (root.opened) Hyprland.refreshMonitors()
      }
    }

    Connections {
      target: Quickshell
      function onScreensChanged() {
        if (root.opened && Quickshell.screens.indexOf(panel.targetScreen) < 0) {
          panel.targetScreen = null
          Qt.callLater(function() {
            if (root.opened && !panel.targetScreen) panel.targetScreen = panel.focusedScreen()
          })
        }
      }
    }

    visible: root.opened && !!targetScreen
    screen: targetScreen
    anchors { bottom: true }
    margins { bottom: 36 }
    implicitWidth: root.pillWidth + root.glassPadLeft + root.glassPadRight
    implicitHeight: root.pillHeight + root.glassPadTop + root.glassPadBottom
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "omarchy-osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // Visual-only click-through surface so the OSD never intercepts input.
    mask: Region {}

    Binding {
      target: panel.contentItem
      property: "LayoutMirroring.enabled"
      value: Commons.I18n.rightToLeft
    }
    Binding {
      target: panel.contentItem
      property: "LayoutMirroring.childrenInherit"
      value: true
    }

    // Transparent foreground slot aligned pixel-for-pixel over libliquid_glass.so's
    // live 240 Hz stadium Liquid Glass capsule.
    Item {
      id: pillContent
      x: root.glassPadLeft
      y: root.glassPadTop
      width: root.pillWidth
      height: root.pillHeight

      Row {
        anchors.fill: parent
        anchors.leftMargin: root.padX
        anchors.rightMargin: root.padX
        spacing: root.hasProgress ? root.gap : root.messageGap

        Item {
          width: root.iconWidth
          height: parent.height
          Text {
            textFormat: Text.PlainText
            x: Math.round((root.iconWidth - root.iconInkWidth) / 2 - iconMetrics.tightBoundingRect.x)
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            font: iconMetrics.font
            color: root.isMuted ? Qt.rgba(1, 1, 1, 0.50) : Qt.rgba(1, 1, 1, 0.95)
            Behavior on color {
              ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
            }
          }
        }

        // Recessed glass slider track with luminous pill fill
        Rectangle {
          visible: root.hasProgress
          width: root.barWidth
          height: root.barHeight
          radius: height / 2
          anchors.verticalCenter: parent.verticalCenter
          color: Qt.rgba(1, 1, 1, 0.17)
          border.width: 1
          border.color: Qt.rgba(1, 1, 1, 0.10)
          clip: true

          Rectangle {
            id: fillBar
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            radius: height / 2
            width: {
              if (!root.hasProgress || root.value <= 0) return 0
              var raw = parent.width * (root.value / root.maxValue)
              return Math.max(parent.height, raw)
            }
            color: root.isMuted ? Qt.rgba(1, 1, 1, 0.42) : Qt.rgba(1, 1, 1, 0.94)

            // Subtle specular highlight strip along the top edge of the fill
            Rectangle {
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.leftMargin: 3
              anchors.rightMargin: 3
              height: 1
              radius: 0.5
              color: Qt.rgba(1, 1, 1, 0.45)
              visible: fillBar.width > 8
            }

            Behavior on width {
              enabled: root.opened
              NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
            }
            Behavior on color {
              ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
            }
          }
        }

        Text {
          textFormat: Text.PlainText
          visible: root.message !== ""
          width: root.hasProgress ? root.valueWidth : root.messageWidth
          horizontalAlignment: root.hasProgress ? Text.AlignRight : Text.AlignLeft
          anchors.verticalCenter: parent.verticalCenter
          text: root.message
          font: messageMetrics.font
          color: root.isMuted ? Qt.rgba(1, 1, 1, 0.56) : Qt.rgba(1, 1, 1, 0.90)
          elide: Text.ElideRight
          maximumLineCount: 1
        }
      }
    }
  }
}
