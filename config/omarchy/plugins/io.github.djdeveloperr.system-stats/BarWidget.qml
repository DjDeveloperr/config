import QtQuick
import Quickshell.Io
import qs.Commons as Commons
import qs.Ui

// System metrics for the Omarchy bar. FileView samples procfs and sysfs directly.
BarWidget {
  id: root
  moduleName: "io.github.djdeveloperr.system-stats"

  property real cpuPercent: 0
  property real cpuTemperature: NaN
  property real nvmeTemperature: NaN
  property real gpuTemperature: NaN
  property real gpuPercent: NaN
  property string cpuTemperaturePath: ""
  property string nvmeTemperaturePath: ""

  property real memoryPercent: 0
  property real swapPercent: 0
  property real downloadRate: 0
  property real uploadRate: 0

  property double memoryUsedBytes: 0
  property double memoryTotalBytes: 0
  property double swapUsedBytes: 0
  property double swapTotalBytes: 0

  property double previousCpuTotal: 0
  property double previousCpuIdle: 0
  property double previousRxBytes: 0
  property double previousTxBytes: 0
  property double previousNetworkTime: 0
  property string previousNetworkInterface: ""
  property string defaultInterface: ""

  readonly property string cpuTemperatureText: formatTemperature(cpuTemperature)
  readonly property string gpuTemperatureText: formatTemperature(gpuTemperature)
  readonly property string nvmeTemperatureText: formatTemperature(nvmeTemperature)
  readonly property string cpuText: strings.t("cpu").arg(formatPercent(cpuPercent))
    + (cpuTemperatureText ? " " + cpuTemperatureText : "")
  readonly property string gpuText: isFinite(gpuPercent) || gpuTemperatureText
    ? strings.t("gpu").arg([isFinite(gpuPercent) ? formatPercent(gpuPercent) : "", gpuTemperatureText]
      .filter(Boolean).join(" "))
    : ""
  readonly property bool tooltipHovered: hoverArea.containsMouse

  readonly property color foreground: bar ? bar.barForeground : "#f5f5f5"
  readonly property color muted: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.62)
  readonly property string fontFamily: bar ? bar.fontFamily : "sans-serif"

  implicitHeight: barSize
  implicitWidth: metrics.implicitWidth + Commons.Style.space(16)

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  function clampPercent(value) {
    return Math.max(0, Math.min(100, isFinite(value) ? value : 0))
  }

  function formatPercent(value) {
    return Math.round(root.clampPercent(value)) + "%"
  }

  function formatTemperature(celsius) {
    return isFinite(celsius) ? Commons.I18n.formatNumber(celsius, 0) + "°C" : ""
  }

  function readTemperature(content) {
    const reading = content.trim()
    return /^-?\d+$/.test(reading) ? Number(reading) / 1000 : NaN
  }

  function buildTooltip() {
    const ram = formatBytes(memoryUsedBytes) + " / " + formatBytes(memoryTotalBytes)
    const swap = swapTotalBytes > 0
      ? formatBytes(swapUsedBytes) + " / " + formatBytes(swapTotalBytes)
      : strings.t("swap.disabled")
    const iface = /^[a-zA-Z0-9_.:-]{1,15}$/.test(defaultInterface)
      ? defaultInterface : strings.t("network")
    return cpuText + "  ·  " + strings.t("memory").arg(ram).arg(swap)
      + "  ·  " + iface + " ↓ " + formatRate(downloadRate) + "  ↑ " + formatRate(uploadRate)
  }

  function formatRate(bytesPerSecond) {
    var value = Math.max(0, Number(bytesPerSecond) || 0)
    if (value < 1024) return Math.round(value) + "B/s"
    if (value < 1024 * 1024) return (value / 1024).toFixed(value < 10 * 1024 ? 1 : 0) + "K/s"
    if (value < 1024 * 1024 * 1024) return (value / (1024 * 1024)).toFixed(value < 10 * 1024 * 1024 ? 1 : 0) + "M/s"
    return (value / (1024 * 1024 * 1024)).toFixed(1) + "G/s"
  }

  function formatBytes(bytes) {
    var value = Math.max(0, Number(bytes) || 0)
    if (value < 1024 * 1024 * 1024) return (value / (1024 * 1024)).toFixed(0) + " MiB"
    return (value / (1024 * 1024 * 1024)).toFixed(1) + " GiB"
  }

  function parseCpu(content) {
    var line = String(content || "").split("\n")[0].trim()
    var fields = line.split(/\s+/)
    if (fields.length < 5 || fields[0] !== "cpu") return

    // guest and guest_nice are already included in user/nice, so sum only
    // user through steal to avoid double-counting them.
    var total = 0
    for (var i = 1; i <= 8 && i < fields.length; i++) total += Number(fields[i]) || 0
    var idle = (Number(fields[4]) || 0) + (Number(fields[5]) || 0)

    if (previousCpuTotal > 0 && total > previousCpuTotal) {
      var totalDelta = total - previousCpuTotal
      var idleDelta = Math.max(0, idle - previousCpuIdle)
      cpuPercent = root.clampPercent(100 * (totalDelta - idleDelta) / totalDelta)
    }
    previousCpuTotal = total
    previousCpuIdle = idle
  }

  function parseMemory(content) {
    var values = ({})
    var lines = String(content || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var match = lines[i].match(/^([A-Za-z_()]+):\s+(\d+)/)
      if (match) values[match[1]] = Number(match[2]) * 1024
    }

    var total = values.MemTotal || 0
    var available = values.MemAvailable
    if (available === undefined) {
      available = (values.MemFree || 0) + (values.Buffers || 0)
        + (values.Cached || 0) + (values.SReclaimable || 0) - (values.Shmem || 0)
    }
    memoryTotalBytes = total
    memoryUsedBytes = Math.max(0, total - Math.max(0, available || 0))
    memoryPercent = total > 0 ? root.clampPercent(100 * memoryUsedBytes / total) : 0

    swapTotalBytes = values.SwapTotal || 0
    swapUsedBytes = Math.max(0, swapTotalBytes - (values.SwapFree || 0))
    swapPercent = swapTotalBytes > 0 ? root.clampPercent(100 * swapUsedBytes / swapTotalBytes) : 0
  }

  function parseRoute(content) {
    var lines = String(content || "").split("\n")
    var selected = ""
    for (var i = 1; i < lines.length; i++) {
      var fields = lines[i].trim().split(/\s+/)
      if (fields.length < 4) continue
      var flags = parseInt(fields[3], 16)
      if (fields[1] === "00000000" && isFinite(flags) && (flags & 2)) {
        selected = fields[0]
        break
      }
    }
    defaultInterface = selected
  }

  function parseNetwork(content) {
    var lines = String(content || "").split("\n")
    var rx = 0
    var tx = 0
    var matchedDefault = false
    var fallbackRx = 0
    var fallbackTx = 0

    for (var i = 2; i < lines.length; i++) {
      var match = lines[i].match(/^\s*([^:]+):\s*(.*)$/)
      if (!match) continue
      var iface = match[1].trim()
      if (iface === "lo") continue
      var fields = match[2].trim().split(/\s+/)
      if (fields.length < 9) continue
      var ifaceRx = Number(fields[0]) || 0
      var ifaceTx = Number(fields[8]) || 0
      fallbackRx += ifaceRx
      fallbackTx += ifaceTx
      if (defaultInterface && iface === defaultInterface) {
        rx = ifaceRx
        tx = ifaceTx
        matchedDefault = true
      }
    }

    var interfaceKey = matchedDefault ? defaultInterface : "all"
    if (!matchedDefault) {
      rx = fallbackRx
      tx = fallbackTx
    }

    var now = Date.now()
    if (previousNetworkTime > 0 && previousNetworkInterface === interfaceKey) {
      var seconds = Math.max(0.001, (now - previousNetworkTime) / 1000)
      downloadRate = Math.max(0, rx - previousRxBytes) / seconds
      uploadRate = Math.max(0, tx - previousTxBytes) / seconds
    } else {
      downloadRate = 0
      uploadRate = 0
    }

    previousRxBytes = rx
    previousTxBytes = tx
    previousNetworkTime = now
    previousNetworkInterface = interfaceKey
  }

  function reloadStats() {
    cpuFile.reload()
    if (root.cpuTemperaturePath) cpuTemperatureFile.reload()
    if (root.nvmeTemperaturePath) nvmeTemperatureFile.reload()
    memoryFile.reload()
    routeFile.reload()
    networkFile.reload()
  }

  Timer {
    interval: 2000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.reloadStats()
  }

  FileView {
    id: cpuFile
    path: "/proc/stat"
    printErrors: false
    onLoaded: root.parseCpu(text())
    onLoadFailed: {}
  }

  // Discover the AMD CPU and NVMe hwmon paths once, since their numbers
  // can change after a reboot. temp1 is Tctl on k10temp and Composite on nvme.
  Process {
    command: ["bash", "-c",
      'for sensor in /sys/class/hwmon/hwmon*/name; do '
      + 'read -r chip < "$sensor" || continue; '
      + 'case "$chip" in k10temp|nvme) '
      + 'input="${sensor%/name}/temp1_input"; '
      + '[[ ! -r "$input" ]] || printf "%s %s\\n" "$chip" "$input";; esac; done']
    running: true
    stdout: StdioCollector {
      onStreamFinished: {
        for (const line of text.trim().split("\n")) {
          const [chip, path] = line.split(" ")
          if (chip === "k10temp" && !root.cpuTemperaturePath) root.cpuTemperaturePath = path
          if (chip === "nvme" && !root.nvmeTemperaturePath) root.nvmeTemperaturePath = path
        }
      }
    }
  }

  FileView {
    id: cpuTemperatureFile
    path: root.cpuTemperaturePath
    printErrors: false
    onLoaded: root.cpuTemperature = root.readTemperature(text())
    onLoadFailed: root.cpuTemperature = NaN
  }

  FileView {
    id: nvmeTemperatureFile
    path: root.nvmeTemperaturePath
    printErrors: false
    onLoaded: root.nvmeTemperature = root.readTemperature(text())
    onLoadFailed: root.nvmeTemperature = NaN
  }

  // NVIDIA telemetry is sampled separately to limit subprocess overhead.
  Timer {
    interval: 5000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: gpuProbe.running = true
  }

  Process {
    id: gpuProbe
    command: ["timeout", "2s", "nvidia-smi",
      "--query-gpu=temperature.gpu,utilization.gpu", "--format=csv,noheader,nounits"]
    stdout: StdioCollector {
      onStreamFinished: {
        const [temperature, usage] = text.trim().split("\n")[0].split(/,\s*/)
        root.gpuTemperature = /^-?\d{1,3}$/.test(temperature) ? Number(temperature) : NaN
        root.gpuPercent = /^\d{1,3}$/.test(usage) && Number(usage) <= 100 ? Number(usage) : NaN
      }
    }
  }

  FileView {
    id: memoryFile
    path: "/proc/meminfo"
    printErrors: false
    onLoaded: root.parseMemory(text())
    onLoadFailed: {}
  }

  FileView {
    id: routeFile
    path: "/proc/net/route"
    printErrors: false
    onLoaded: root.parseRoute(text())
    onLoadFailed: {}
  }

  FileView {
    id: networkFile
    path: "/proc/net/dev"
    printErrors: false
    onLoaded: root.parseNetwork(text())
    onLoadFailed: {}
  }

  Row {
    id: metrics
    anchors.centerIn: parent
    spacing: Commons.Style.space(10)

    Text {
      text: root.cpuText
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Commons.Style.font.bodySmall
      textFormat: Text.PlainText
    }

    Text {
      visible: root.gpuText !== ""
      text: root.gpuText
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Commons.Style.font.bodySmall
      textFormat: Text.PlainText
    }

    Text {
      visible: root.nvmeTemperatureText !== ""
      text: strings.t("nvme").arg(root.nvmeTemperatureText)
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Commons.Style.font.bodySmall
      textFormat: Text.PlainText
    }

    Text {
      text: "RAM " + root.formatPercent(root.memoryPercent)
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Commons.Style.font.bodySmall
      textFormat: Text.PlainText
    }

    Text {
      text: "SWP " + root.formatPercent(root.swapPercent)
      color: root.muted
      font.family: root.fontFamily
      font.pixelSize: Commons.Style.font.bodySmall
      textFormat: Text.PlainText
    }

    Text {
      text: "↓ " + root.formatRate(root.downloadRate)
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Commons.Style.font.bodySmall
      textFormat: Text.PlainText
    }

    Text {
      text: "↑ " + root.formatRate(root.uploadRate)
      color: root.muted
      font.family: root.fontFamily
      font.pixelSize: Commons.Style.font.bodySmall
      textFormat: Text.PlainText
    }
  }

  MouseArea {
    id: hoverArea
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.NoButton
    onEntered: if (root.bar) root.bar.showTooltip(root, root.buildTooltip())
    onExited: if (root.bar) root.bar.hideTooltip(root)
  }
}
