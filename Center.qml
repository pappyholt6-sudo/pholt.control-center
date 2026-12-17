import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Wayland
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

PanelKeyCatcher {
  id: center

  property bool panelOpen: false
  property string page: "home"
  property string presentation: "corner"
  property bool hotCorner: false
  property bool moveFailed: false
  property string modules: ""
  property string layoutMode: "grid"
  property string textSize: "medium"
  property string boxSize: "medium"
  property int transparency: 0
  property int blur: 0
  // -1 means show the saved value. 0 is a real preview of a solid or sharp panel.
  property real transparencyDrag: -1
  property real blurDrag: -1
  property bool blurRuleSynced: false
  property bool blurRuleApplied: false
  property bool blurRuleSent: false
  // PlainText and Tile walk up to this so one setting scales the whole panel.
  property bool panelMetrics: true

  signal pageRequested(string next)
  signal presentationRequested(string mode)
  signal hotCornerRequested(bool enabled)
  signal modulesRequested(string value)
  signal layoutRequested(string mode)
  signal textSizeRequested(string value)
  signal boxSizeRequested(string value)
  signal transparencyRequested(int value)
  signal blurRequested(int value)

  anchors.fill: parent
  implicitHeight: deck.implicitHeight

  property string focusId: "wifi"
  property date now: new Date()
  property int viewYear: now.getFullYear()
  property int viewMonth: now.getMonth()
  property bool awakeKnown: false
  property bool awakeOn: false
  property bool nightKnown: false
  property bool nightOn: false
  property bool dndKnown: false
  property bool dndOn: false
  property bool brightnessKnown: false
  property bool brightnessDragging: false
  property real brightness: 0
  property int brightnessSent: -1
  property int brightnessWant: -1
  property var memory: null
  property var loadAverage: null
  property bool agentsKnown: false
  property var agents: []
  property string pendingCapture: ""
  property var themes: []
  property var wallpapers: []
  property bool themesLoaded: false
  property bool wallpapersLoaded: false
  property string appearanceWant: ""
  property int appearanceToken: 0
  // Plain copies of sink name and label. Repeater rows must not hold a live
  // PipeWire node; the shell can destroy it while the row is still drawing.
  property var audioOutputs: []
  // Plain rows only. A live network or device object in a repeater can be
  // destroyed by a scan while the row is still drawing.
  property var wifiNetworks: []
  property var bluetoothDevices: []
  property var powerProfiles: []
  property bool profilesLoaded: false
  property bool profileError: false
  property string passwordSsid: ""
  property bool passwordEnterprise: false
  property string wifiBusy: ""
  property string wifiError: ""
  property string btBusy: ""
  property string btError: ""
  property bool wifiScanOn: false
  property bool btScanOwed: false
  property int btScanStops: 0

  readonly property real preferredHeight: deck.implicitHeight
  readonly property string quietPath: Quickshell.env("HOME") + "/.local/state/omarchy/notifications/quiet.json"
  readonly property color ink: Commons.Color.popups.text
  readonly property color accent: Commons.Color.accent
  readonly property real typeScale: Model.textScale(textSize)
  readonly property real boxScale: Model.boxScale(boxSize)
  readonly property int shownTransparency: transparencyDrag >= 0
    ? Math.round(Math.max(0, Math.min(1, transparencyDrag)) * 100)
    : Model.transparency(transparency)
  // The blur slider is gone. A saved value no longer frosts the panel.
  readonly property int shownBlur: 0
  // The layer rule can only switch the full desktop blur on, which snaps from
  // clear to a dark cloud at the first slider step. It stays off.
  readonly property bool compositorBlur: false
  // Buttons, sliders, and cards keep this plate. shownTransparency changes panelFill only.
  readonly property real washAlpha: Model.washAlpha()
  readonly property color wash: Qt.rgba(ink.r, ink.g, ink.b, washAlpha)
  readonly property color panelFill: {
    var base = Commons.Color.popups.background
    var fill = Model.panelColor(shownTransparency, base.r, base.g, base.b, shownBlur)
    return Qt.rgba(fill.r, fill.g, fill.b, fill.a)
  }
  property bool panelPainted: false
  property real screenHeight: 0
  property var hostScreen: null
  readonly property var frostScreen: hostScreen || (Window.window ? Window.window.screen : null)
  // Card rect in this item's coordinates. The still is aligned to the screen
  // and clipped to the card, inside the border.
  property real frostX: 0
  property real frostY: 0
  property real frostW: 0
  property real frostH: 0
  property real frostRadius: 0
  readonly property int pageBudget: Model.pageBudget(screenHeight, Style.effectiveSpacingScale, boxScale)
  readonly property var homePages: Model.homePages(modules, layoutMode, pageBudget)
  readonly property int pageCount: homePages ? homePages.length : 1
  property bool pageSync: false
  property string dragId: ""
  property int dragIndex: -1
  property real dragX: 0
  property real dragY: 0
  property real markX: 0
  property real markY: 0
  property real markW: 0
  property real markH: 0
  property bool markTail: false
  property bool edgeArmed: false
  readonly property var locale: Qt.locale(Commons.I18n.formatLocale)
  readonly property var grid: Model.monthGrid(viewYear, viewMonth, Model.weekStartFromQt(locale.firstDayOfWeek))
  readonly property string todayLabel: now.toLocaleString(locale, "dddd, MMMM d")
  readonly property string monthLabel: new Date(viewYear, viewMonth, 1).toLocaleString(locale, "MMMM yyyy")

  readonly property var adapter: Bluetooth.defaultAdapter
  readonly property bool bluetoothAvailable: !!adapter
  readonly property bool bluetoothOn: bluetoothAvailable && adapter.enabled
  readonly property string bluetoothDetail: {
    if (!bluetoothAvailable) return strings.t("unavailable")
    if (!bluetoothOn) return strings.t("off")
    var devices = Bluetooth.devices ? Bluetooth.devices.values : []
    for (var i = 0; i < devices.length; i++) {
      var device = devices[i]
      if (device && device.connected) {
        var name = Model.clip(device.name || device.address || "", 32)
        if (name !== "") return name
      }
    }
    return strings.t("on")
  }

  readonly property bool wifiBackend: Networking.backend === NetworkBackendType.NetworkManager
  readonly property var wifiDevice: {
    if (!wifiBackend) return null
    var devices = Networking.devices ? Networking.devices.values : []
    for (var i = 0; i < devices.length; i++) {
      if (devices[i] && devices[i].type === DeviceType.Wifi) return devices[i]
    }
    return null
  }
  readonly property bool wifiAvailable: !!wifiDevice
  readonly property bool wifiOn: wifiAvailable && Networking.wifiEnabled
  readonly property string wifiDetail: {
    if (!wifiAvailable) return strings.t("unavailable")
    if (!wifiOn) return strings.t("off")
    var networks = wifiDevice.networks ? wifiDevice.networks.values : []
    for (var i = 0; i < networks.length; i++) {
      if (networks[i] && networks[i].connected) {
        var name = Model.clip(networks[i].name || "", 32)
        if (name !== "") return name
      }
    }
    return strings.t("on")
  }

  readonly property var sink: Pipewire.defaultAudioSink
  readonly property bool soundAvailable: !!(sink && sink.audio)
  readonly property real volume: soundAvailable ? Math.max(0, Math.min(1, sink.audio.volume)) : 0
  readonly property bool muted: soundAvailable && !!sink.audio.muted
  readonly property string audioDetail: {
    if (!soundAvailable) return strings.t("audio.empty")
    var label = Model.clip(String(sink.description || sink.nickname || sink.name || ""), 32)
    return label !== "" ? label : strings.t("audio.current")
  }

  readonly property bool batteryPresent: !!(UPower.displayDevice && UPower.displayDevice.isPresent)
  readonly property real batteryFraction: {
    var device = UPower.displayDevice
    if (!device || !device.isPresent) return 0
    var value = Number(device.percentage)
    if (!isFinite(value)) return 0
    return Math.max(0, Math.min(1, value))
  }
  readonly property string batteryMode: {
    var device = UPower.displayDevice
    if (!device || !device.isPresent) return "none"
    var state = device.state
    if (state === UPowerDeviceState.Charging || state === UPowerDeviceState.PendingCharge) return "charging"
    if (state === UPowerDeviceState.FullyCharged) return "full"
    if (UPower.onBattery) return "discharging"
    return "plugged"
  }
  readonly property string batteryDetail: {
    if (batteryMode === "none") return strings.t("battery.none")
    var percent = Commons.I18n.formatNumber(Math.round(batteryFraction * 100))
    if (batteryMode === "charging") return strings.t("battery.line.charging").arg(percent)
    if (batteryMode === "full") return strings.t("battery.line.full").arg(percent)
    if (batteryMode === "discharging") return strings.t("battery.line.discharging").arg(percent)
    return strings.t("battery.line.plugged").arg(percent)
  }
  readonly property string batteryModeLabel: {
    if (batteryMode === "charging") return strings.t("battery.charging")
    if (batteryMode === "full") return strings.t("battery.full")
    if (batteryMode === "discharging") return strings.t("battery.discharging")
    if (batteryMode === "plugged") return strings.t("battery.plugged")
    return strings.t("battery.none")
  }

  readonly property var player: {
    var list = Mpris.players ? Mpris.players.values : []
    var fallback = null
    for (var i = 0; i < list.length; i++) {
      var candidate = list[i]
      if (!candidate || !(candidate.trackTitle || candidate.trackArtist)) continue
      if (candidate.isPlaying) return candidate
      if (!fallback) fallback = candidate
    }
    return fallback
  }
  readonly property string artUrl: player && player.trackArtUrl ? Model.safeArtUrl(player.trackArtUrl) : ""
  // Players publish the picture after the title, and some reuse one file path.
  // uniqueId still moves on every track, including when the address does not.
  readonly property int trackToken: player ? player.uniqueId : -1
  readonly property string trackTitle: player
    ? Model.clip(player.trackTitle || strings.t("media.unknown"), 80)
    : strings.t("media.empty")
  readonly property string trackArtist: player ? Model.clip(player.trackArtist || player.identity || "", 80) : ""
  readonly property var agentRows: {
    var list = []
    var source = agents || []
    for (var i = 0; i < source.length && list.length < 4; i++) list.push(source[i])
    return list
  }
  readonly property int agentExtra: Math.max(0, (agents ? agents.length : 0) - agentRows.length)

  function isToday(day) { return day === now.getDate() && viewMonth === now.getMonth() && viewYear === now.getFullYear() }

  function weekday(index) {
    var start = Model.weekStartFromQt(locale.firstDayOfWeek)
    return new Date(2023, 0, 1 + start + index).toLocaleString(locale, "ddd")
  }

  function shiftMonth(delta) {
    var next = Model.shiftMonth(viewYear, viewMonth, delta)
    viewYear = next.year
    viewMonth = next.month
  }

  function scriptPath(name) {
    var text = String(Qt.resolvedUrl("bin/" + name))
    if (text.indexOf("file://") === 0) text = text.slice(7)
    return text
  }

  function refreshAll() {
    now = new Date()
    viewYear = now.getFullYear()
    viewMonth = now.getMonth()
    if (!awakeRead.running) awakeRead.running = true
    if (!brightnessRead.running) brightnessRead.running = true
    readNight()
    readDnd()
    refreshStats()
    if (!agentRead.running) agentRead.running = true
  }

  function refreshStats() {
    if (!memoryRead.running) memoryRead.running = true
    if (!loadRead.running) loadRead.running = true
  }

  function readNight() {
    if (nightWrite.running || nightRead.running) return
    nightRead.running = true
  }

  function readDnd() {
    if (dndWrite.running || dndRead.running) return
    dndRead.running = true
  }

  function setDnd(enabled) {
    if (!dndKnown || dndWrite.running) return
    var want = !!enabled
    if (want === dndOn) return
    dndOn = want
    dndWrite.command = ["omarchy-shell", "notifications", "setDnd", want ? "on" : "off"]
    dndWrite.running = true
    dndSettle.restart()
  }

  function setAwake(enabled) {
    awakeOn = enabled
    awakeKnown = true
    Quickshell.execDetached(["omarchy-toggle-idle", enabled ? "stay-awake" : "allow-idle"])
    awakeSettle.restart()
  }

  function setNight(enabled) {
    if (!nightKnown || nightWrite.running) return
    var want = !!enabled
    if (want === nightOn) return
    nightOn = want
    nightWrite.command = ["omarchy-shell", "nightlight", want ? "enable" : "disable"]
    nightWrite.running = true
    nightSettle.restart()
  }

  function setVolume(fraction) {
    if (!soundAvailable) return
    sink.audio.muted = false
    sink.audio.volume = Math.max(0, Math.min(1, fraction))
  }

  function toggleMute() {
    if (!soundAvailable) return
    sink.audio.muted = !sink.audio.muted
  }

  function writeBrightness(fraction) {
    var percent = Math.max(1, Math.round(Math.max(0, Math.min(1, fraction)) * 100))
    brightnessWant = percent
    if (brightnessWrite.running || percent === brightnessSent) return
    brightnessSent = percent
    brightnessWrite.command = ["omarchy-brightness-display", "--no-osd", String(percent) + "%"]
    brightnessWrite.running = true
  }

  function nudge(id, direction) {
    var next = id === "volume"
      ? Math.max(0, Math.min(1, volume + (0.05 * (direction > 0 ? 1 : -1))))
      : Math.max(0.01, Math.min(1, brightness + (0.05 * (direction > 0 ? 1 : -1))))
    if (id === "volume") setVolume(next)
    else if (brightnessKnown) {
      brightness = next
      brightnessDebounce.restart()
    }
  }

  function togglePlay() {
    if (!player) return
    if (player.isPlaying) {
      if (player.canPause) player.pause()
      else if (player.canTogglePlaying) player.togglePlaying()
    } else if (player.canPlay) player.play()
    else if (player.canTogglePlaying) player.togglePlaying()
  }

  function mediaAction(action) {
    if (!player) return
    if (action === "previous" && player.canGoPrevious !== false && player.previous) player.previous()
    else if (action === "next" && player.canGoNext !== false && player.next) player.next()
    else if (action === "play") togglePlay()
  }

  function capture(mode) {
    if (mode !== "region" && mode !== "windows" && mode !== "fullscreen") return
    pendingCapture = mode
    closeRequested()
    captureDelay.restart()
  }

  function openAgents() {
    Quickshell.execDetached(["omarchy-shell", "shell", "summon", "omarchy.agents"])
  }

  function refreshAudioOutputs() {
    var nodes = Pipewire.nodes ? Pipewire.nodes.values : []
    var currentName = sink && sink.name ? String(sink.name) : ""
    var list = []
    for (var i = 0; i < nodes.length && list.length < 12; i++) {
      var node = nodes[i]
      if (!node || node.isSink !== true || node.isStream || !node.audio) continue
      var name = String(node.name || "")
      if (name === "" || name.length > 180) continue
      if (name.indexOf("omarchy_speaker_tuning") === 0) continue
      var label = Model.clip(String(node.description || node.nickname || name), 60)
      if (label === "") continue
      list.push({ name: name, label: label, current: name === currentName })
    }
    audioOutputs = list
  }

  function setOutput(name) {
    var want = String(name || "")
    if (want === "") return
    var known = false
    var i
    for (i = 0; i < audioOutputs.length; i++) {
      if (audioOutputs[i] && audioOutputs[i].name === want) known = true
    }
    if (!known) return
    var nodes = Pipewire.nodes ? Pipewire.nodes.values : []
    for (var j = 0; j < nodes.length; j++) {
      var node = nodes[j]
      if (!node || node.isSink !== true || node.isStream || !node.audio) continue
      if (String(node.name || "") !== want) continue
      Pipewire.preferredDefaultAudioSink = node
      if (node.id !== undefined && node.name) {
        Quickshell.execDetached([
          "omarchy-audio-output-set-default",
          String(node.id),
          String(node.name)
        ])
      }
      var next = []
      for (var k = 0; k < audioOutputs.length; k++) {
        var row = audioOutputs[k]
        next.push({ name: row.name, label: row.label, current: row.name === want })
      }
      audioOutputs = next
      return
    }
  }

  function refreshOpenPage() {
    if (!panelOpen) return
    if (page === "wifi") refreshWifi()
    else if (page === "bluetooth") refreshBluetooth()
    else if (page === "battery") refreshProfiles()
  }

  function refreshWifi() {
    if (!wifiOn) {
      wifiNetworks = []
      return
    }
    if (passwordSsid !== "") return
    var device = wifiDevice
    var values = device && device.networks ? device.networks.values : []
    var raw = []
    var openType = WifiSecurityType.Open
    var oweType = WifiSecurityType.Owe
    var eapType = WifiSecurityType.WpaEap
    var eap2Type = WifiSecurityType.Wpa2Eap
    for (var i = 0; i < values.length; i++) {
      var network = values[i]
      if (!network) continue
      var security = network.security
      raw.push({
        ssid: network.name || "",
        signal: Math.round((Number(network.signalStrength) || 0) * 100),
        connected: !!network.connected,
        known: !!network.known,
        secure: security !== openType && security !== oweType,
        enterprise: security === eapType || security === eap2Type
      })
    }
    wifiNetworks = Model.sortWifiRows(raw)
  }

  function refreshBluetooth() {
    var values = Bluetooth.devices ? Bluetooth.devices.values : []
    var raw = []
    for (var i = 0; i < values.length; i++) {
      var device = values[i]
      if (!device) continue
      raw.push({
        address: device.address || "",
        name: device.deviceName || device.name || "",
        connected: !!device.connected,
        saved: !!(device.paired || device.bonded || device.trusted)
      })
    }
    bluetoothDevices = Model.sortBluetoothRows(raw)
  }

  function refreshProfiles() {
    if (!panelOpen || page !== "battery" || profilesRead.running || profilesWrite.running) return
    profilesRead.running = true
  }

  function syncWifiScan() {
    var device = wifiDevice
    var want = panelOpen && page === "wifi" && wifiOn && !!device
    if (want) {
      if (device.scannerEnabled !== true) device.scannerEnabled = true
      wifiScanOn = true
      return
    }
    if (wifiScanOn && device && device.scannerEnabled) device.scannerEnabled = false
    wifiScanOn = false
  }

  function closePassword() {
    passwordSsid = ""
    passwordEnterprise = false
    if (wifiSecret) wifiSecret.text = ""
    if (wifiIdentity) wifiIdentity.text = ""
    if ((wifiSecret && wifiSecret.activeFocus) || (wifiIdentity && wifiIdentity.activeFocus))
      forceActiveFocus()
  }

  function wifiCommand(kind, ssid, withSecret, identity) {
    var iface = wifiDevice && wifiDevice.name ? Model.safeIface(String(wifiDevice.name)) : ""
    var cmd
    if (kind === "disconnect") {
      cmd = ["omarchy-network-wifi", "disconnect"]
      if (iface !== "") {
        cmd.push("--")
        cmd.push(iface)
      }
      return cmd
    }
    if (kind === "forget") return ["omarchy-network-wifi", "forget", "--ssid", "--", ssid]
    cmd = ["omarchy-network-wifi", "connect"]
    if (withSecret) cmd.push("--password-stdin")
    if (identity !== "") {
      cmd.push("--identity")
      cmd.push(identity)
    }
    if (iface !== "") {
      cmd.push("--interface")
      cmd.push(iface)
    }
    cmd.push("--")
    cmd.push(ssid)
    return cmd
  }

  function wifiRowFor(ssid) {
    var name = Model.safeSsid(ssid)
    for (var i = 0; i < wifiNetworks.length; i++) {
      if (wifiNetworks[i] && wifiNetworks[i].ssid === name) return wifiNetworks[i]
    }
    return null
  }

  function runWifi(kind, ssid, secret, identity) {
    if (wifiAction.running) return false
    if (kind !== "connect" && kind !== "disconnect" && kind !== "forget") return false
    var name = Model.safeSsid(ssid)
    var row = wifiRowFor(name)
    if (!row) return false
    if (kind === "connect" && row.connected) return false
    if (kind === "disconnect" && !row.connected) return false
    if (kind === "forget" && (!row.known || row.connected)) return false
    var secretText = secret ? Model.fieldText(secret, 128) : ""
    if (kind === "connect" && secret && secretText === "") return false
    var identityText = identity ? Model.fieldText(identity, 64) : ""
    if (identity && identityText === "") return false
    wifiBusy = name
    wifiError = ""
    wifiAction.kind = kind
    wifiAction.sendSecret = secretText !== ""
    wifiAction.secret = secretText
    wifiAction.command = wifiCommand(kind, name, secretText !== "", identityText)
    wifiAction.running = true
    return true
  }

  function activateWifi(index) {
    var row = wifiNetworks[index]
    if (!row || wifiAction.running) return
    if (row.connected) {
      runWifi("disconnect", row.ssid, "", "")
      return
    }
    if (row.secure && !row.known) {
      passwordSsid = row.ssid
      passwordEnterprise = !!row.enterprise
      return
    }
    runWifi("connect", row.ssid, "", "")
  }

  function submitPassword() {
    var ssid = Model.safeSsid(passwordSsid)
    if (ssid === "" || !wifiSecret) return
    var secret = Model.fieldText(wifiSecret.text, 128)
    var identity = ""
    if (passwordEnterprise) {
      identity = wifiIdentity ? Model.fieldText(wifiIdentity.text, 64) : ""
      if (identity === "") return
    }
    if (secret === "") return
    if (runWifi("connect", ssid, secret, identity)) {
      wifiSecret.text = ""
      if (wifiIdentity) wifiIdentity.text = ""
      forceActiveFocus()
    }
  }

  function forgetWifi(index) {
    var row = wifiNetworks[index]
    if (!row || row.connected || !row.known) return
    if (passwordSsid === row.ssid) closePassword()
    runWifi("forget", row.ssid, "", "")
  }

  function toggleWifi() {
    if (!wifiAvailable) return
    if (wifiOn) closePassword()
    Quickshell.execDetached(["omarchy-network-wifi", wifiOn ? "off" : "on"])
  }

  function bluetoothLive(address) {
    var want = Model.safeAddress(address).toLowerCase()
    if (want === "") return null
    var values = Bluetooth.devices ? Bluetooth.devices.values : []
    for (var i = 0; i < values.length; i++) {
      var device = values[i]
      if (device && Model.safeAddress(device.address).toLowerCase() === want) return device
    }
    return null
  }

  function runBluetooth(action, address) {
    if (btAction.running) return false
    if (action !== "connect" && action !== "pair" && action !== "disconnect" && action !== "forget") return false
    var addr = Model.safeAddress(address)
    if (addr === "") return false
    var row = null
    var key = addr.toLowerCase()
    for (var i = 0; i < bluetoothDevices.length; i++) {
      var item = bluetoothDevices[i]
      if (item && Model.safeAddress(item.address).toLowerCase() === key) row = item
    }
    if (!row) return false
    if (action === "disconnect" && !row.connected) return false
    if (action === "forget" && !row.saved) return false
    if ((action === "connect" || action === "pair") && row.connected) return false
    btBusy = row.address
    btError = ""
    if (action === "disconnect") {
      var live = bluetoothLive(row.address)
      if (live && live.disconnect) live.disconnect()
    }
    btAction.command = ["omarchy-bluetooth", action, "--", row.address]
    btAction.running = true
    return true
  }

  function activateBluetooth(index) {
    var row = bluetoothDevices[index]
    if (!row) return
    if (row.connected) runBluetooth("disconnect", row.address)
    else if (!bluetoothOn) return
    else if (row.saved) runBluetooth("connect", row.address)
    else runBluetooth("pair", row.address)
  }

  function forgetBluetooth(index) {
    var row = bluetoothDevices[index]
    if (!row || !row.saved) return
    runBluetooth("forget", row.address)
  }

  function toggleBluetooth() {
    if (!adapter) return
    Quickshell.execDetached(["omarchy-bluetooth", adapter.enabled ? "off" : "on"])
  }

  function setPowerProfile(index) {
    if (profilesWrite.running) return
    var row = powerProfiles[index]
    if (!row || row.active) return
    var id = Model.safeProfileId(row.id)
    if (id === "") return
    var found = false
    var next = []
    for (var i = 0; i < powerProfiles.length; i++) {
      var item = powerProfiles[i]
      if (!item) continue
      if (item.id === id) found = true
      next.push({ id: item.id, active: item.id === id })
    }
    if (!found) return
    powerProfiles = next
    profileError = false
    profilesWrite.command = ["omarchy-powerprofiles-set", UPower.onBattery ? "battery" : "ac", id]
    profilesWrite.running = true
  }

  function profileLabel(id) {
    if (id === "performance") return strings.t("battery.profile.performance")
    if (id === "balanced") return strings.t("battery.profile.balanced")
    if (id === "power-saver") return strings.t("battery.profile.powerSaver")
    return id
  }

  function profileGlyph(id) {
    if (id === "power-saver") return "\u{F032A}"
    if (id === "balanced") return "\u{F029A}"
    if (id === "performance") return "\u{F04C5}"
    return "\u{F0084}"
  }

  function wifiHeading(index) {
    var rows = wifiNetworks || []
    var row = rows[index]
    if (!row) return ""
    var prev = index > 0 ? rows[index - 1] : null
    if (row.connected && !prev) return strings.t("wifi.connected")
    if (!row.connected && row.known && (!prev || prev.connected)) return strings.t("wifi.saved")
    if (!row.connected && !row.known && (!prev || prev.connected || prev.known)) return strings.t("wifi.available")
    return ""
  }

  function wifiRowDetail(row) {
    if (!row) return ""
    if (wifiBusy === row.ssid) return strings.t("wifi.working")
    if (wifiError === row.ssid) return strings.t("wifi.failed")
    if (row.connected) return strings.t("wifi.connected")
    if (row.known) return strings.t("wifi.saved")
    return strings.t("wifi.signal").arg(Commons.I18n.formatNumber(row.signal))
  }

  function bluetoothHeading(index) {
    var rows = bluetoothDevices || []
    var row = rows[index]
    if (!row) return ""
    var prev = index > 0 ? rows[index - 1] : null
    if (row.connected && !prev) return strings.t("bluetooth.connected")
    if (!row.connected && row.saved && (!prev || prev.connected)) return strings.t("bluetooth.saved")
    if (!row.connected && !row.saved && (!prev || prev.connected || prev.saved)) return strings.t("bluetooth.available")
    return ""
  }

  function bluetoothRowDetail(row) {
    if (!row) return ""
    if (btBusy === row.address) return strings.t("bluetooth.working")
    if (btError === row.address) return strings.t("bluetooth.failed")
    if (row.connected) return strings.t("bluetooth.connected")
    if (row.saved) return strings.t("bluetooth.saved")
    return strings.t("bluetooth.available")
  }

  function loadAppearance(kind) {
    if (kind !== "themes" && kind !== "wallpapers") return
    appearanceWant = kind
    startAppearance()
  }

  function startAppearance() {
    if (!panelOpen || appearanceRead.running) return
    var kind = appearanceWant
    if (kind !== "themes" && kind !== "wallpapers") return
    appearanceToken = appearanceToken + 1
    appearanceRead.kindStamp = kind
    appearanceRead.tokenStamp = appearanceToken
    appearanceRead.command = ["python3", scriptPath("appearance"), kind]
    appearanceRead.running = true
  }

  function applyTheme(label) {
    var safe = Model.safeThemeName(label)
    if (safe === "") return
    var found = false
    var next = []
    for (var i = 0; i < themes.length; i++) {
      var row = themes[i]
      if (!row) continue
      var match = row.label === safe
      if (match) found = true
      next.push({ label: row.label, current: match })
    }
    if (!found) return
    Quickshell.execDetached(["omarchy", "theme", "set", safe])
    themes = next
  }

  function applyWallpaper(path) {
    var text = String(path || "")
    if (!Model.safeWallpaperPath(text)) return
    var found = false
    for (var i = 0; i < wallpapers.length; i++) {
      if (wallpapers[i] && wallpapers[i].path === text) found = true
    }
    if (!found) return
    Quickshell.execDetached(["omarchy", "theme", "bg", "set", text])
  }

  function nextWallpaper() {
    Quickshell.execDetached(["omarchy", "theme", "bg", "next"])
  }

  function moduleLabel(id) {
    if (id === "sound") return strings.t("sound")
    if (id === "capture") return strings.t("capture")
    if (id === "media") return strings.t("media")
    return strings.t(id)
  }

  function moduleGlyph(id) {
    var tile = tileGlyph(id)
    if (tile !== "") return tile
    if (id === "brightness") return "\u{F0CF2}"
    if (id === "sound") return muted || volume <= 0 ? "\u{F0581}" : "\u{F057E}"
    if (id === "media") return "\u{F02E9}"
    if (id === "calendar") return "\u{F00ED}"
    if (id === "stats") return "\u{F035B}"
    if (id === "capture") return "\u{F019E}"
    if (id === "agents") return "\u{F06A9}"
    return ""
  }

  function tileGlyph(id) {
    if (id === "wifi") return wifiOn ? "\u{F05A9}" : "\u{F05AA}"
    if (id === "bluetooth") return bluetoothOn ? "\u{F00AF}" : "\u{F00B2}"
    if (id === "battery") return batteryMode === "charging" ? "\u{F0084}" : "\u{F0079}"
    if (id === "audio") return "\u{F04C3}"
    if (id === "dnd") return dndOn ? "\u{F009B}" : "\u{F009A}"
    if (id === "theme") return "\u{F03D8}"
    if (id === "wallpaper") return "\u{F0E09}"
    if (id === "awake") return "\u{F0176}"
    if (id === "night") return "\u{F0F65}"
    return ""
  }

  function tileDetail(id) {
    if (id === "wifi") return wifiDetail
    if (id === "bluetooth") return bluetoothDetail
    if (id === "battery") return batteryDetail
    if (id === "audio") return audioDetail
    if (id === "dnd") return !dndKnown ? strings.t("unavailable") : (dndOn ? strings.t("dnd.on") : strings.t("dnd.off"))
    if (id === "awake") return !awakeKnown ? strings.t("unavailable") : (awakeOn ? strings.t("awake.on") : strings.t("awake.off"))
    if (id === "night") return !nightKnown ? strings.t("unavailable") : (nightOn ? strings.t("night.on") : strings.t("night.off"))
    return ""
  }

  function tileLit(id) {
    if (id === "wifi") return wifiOn
    if (id === "bluetooth") return bluetoothOn
    if (id === "battery") return batteryPresent
    if (id === "audio") return soundAvailable && !muted
    if (id === "dnd") return dndKnown && dndOn
    if (id === "awake") return awakeKnown && awakeOn
    if (id === "night") return nightKnown && nightOn
    return false
  }

  function tileAvailable(id) {
    if (id === "dnd") return dndKnown
    if (id === "awake") return awakeKnown
    if (id === "night") return nightKnown
    return true
  }

  function activateModule(id) {
    if (id === "wifi") pageRequested("wifi")
    else if (id === "bluetooth") pageRequested("bluetooth")
    else if (id === "battery") pageRequested("battery")
    else if (id === "audio") pageRequested("audio")
    else if (id === "dnd") setDnd(!dndOn)
    else if (id === "theme") pageRequested("theme")
    else if (id === "wallpaper") pageRequested("wallpaper")
    else if (id === "awake" && awakeKnown) setAwake(!awakeOn)
    else if (id === "night") setNight(!nightOn)
  }

  function activateChoice(index) {
    if (!(index >= 0)) return
    if (page === "theme") {
      if (index < themes.length) applyTheme(themes[index].label)
    } else if (page === "wallpaper") {
      if (index === 0) nextWallpaper()
      else if (index - 1 < wallpapers.length) applyWallpaper(wallpapers[index - 1].path)
    } else if (page === "audio") {
      if (index < audioOutputs.length) setOutput(audioOutputs[index].name)
    } else if (page === "wifi") {
      activateWifi(index)
    } else if (page === "bluetooth") {
      activateBluetooth(index)
    } else if (page === "battery") {
      setPowerProfile(index)
    }
  }

  function targetsForPage() {
    if (page === "settings") return Model.settingsTargets(modules, layoutMode)
    if (page === "theme") return Model.pageTargets(themes.length)
    if (page === "wallpaper") return Model.pageTargets(wallpapers.length + 1)
    if (page === "audio") return Model.pageTargets(audioOutputs.length)
    if (page === "wifi") return Model.linkTargets(wifiNetworks.length)
    if (page === "bluetooth") return Model.linkTargets(bluetoothDevices.length)
    if (page === "battery") return Model.pageTargets(powerProfiles.length)
    return Model.homeTargets(modules, layoutMode)
  }

  function ensureFocus() {
    var targets = targetsForPage()
    for (var i = 0; i < targets.length; i++) if (targets[i].id === focusId) return
    if (targets.length) focusId = targets[0].id
  }

  function blockComponent(row) {
    if (!row) return null
    if (row.kind === "tiles") return tileRowComponent
    if (row.id === "brightness") return brightnessComponent
    if (row.id === "sound") return soundComponent
    if (row.id === "media") return mediaComponent
    if (row.id === "calendar") return calendarComponent
    if (row.id === "stats") return statsComponent
    if (row.id === "capture") return captureComponent
    if (row.id === "agents") return agentsComponent
    return null
  }

  function move(dx, dy) {
    if (dy === 0 && dx !== 0) {
      if (page === "home" && (focusId === "brightness" || focusId === "volume")) {
        nudge(focusId, dx)
        return
      }
      if (page === "settings" && focusId === "glass") {
        nudgeAppearance(focusId, dx)
        return
      }
    }
    var next = Model.moveFocus(targetsForPage(), focusId, dx, dy)
    if (next !== "") focusId = next
  }

  function nudgeAppearance(id, direction) {
    var step = direction > 0 ? 5 : -5
    if (id === "glass") {
      var next = Model.transparency(shownTransparency + step)
      if (next === transparency) transparencyDrag = -1
      else {
        transparencyDrag = next / 100
        transparencyRequested(next)
      }
    }
  }

  function previewTransparency(fraction) { transparencyDrag = fraction }

  function commitTransparency(fraction) {
    var next = Model.levelFromFraction(fraction)
    if (next === transparency) transparencyDrag = -1
    else {
      transparencyDrag = next / 100
      transparencyRequested(next)
    }
  }

  function commitModules(next) {
    if (next === Model.modulesValue(modules)) return
    modulesRequested(next)
  }

  // The card behind this page is the shell popup surface. The transparency
  // slider changes only that fill. Text, buttons, and sliders keep their color.
  function paintPanel() {
    if (panelPainted) return
    var node = parent
    var guard = 0
    while (node && guard < 16) {
      var inset = null
      try { inset = node.contentLeftInset } catch (error) { inset = null }
      if (typeof inset === "number") {
        node.color = Qt.binding(function() { return center.panelFill })
        panelPainted = true
        return
      }
      node = node.parent
      guard++
    }
  }

  function beginReorder(moduleId, source, x, y) {
    if (page !== "home" || dragId !== "" || !source || !moduleId) return
    if (Model.moduleKind(moduleId) === "") return
    var shown = Model.shownIds(modules)
    var known = false
    for (var i = 0; i < shown.length; i++) if (shown[i] === moduleId) known = true
    if (!known) return
    var point = pager.mapFromItem(source, x, y)
    dragX = point.x
    dragY = point.y
    dragId = moduleId
    edgeArmed = false
    refreshDrop()
    edgeTimer.start()
  }

  function moveReorder(source, x, y) {
    if (dragId === "" || !source) return
    var point = pager.mapFromItem(source, x, y)
    dragX = point.x
    dragY = point.y
    refreshDrop()
  }

  function endReorder(source, x, y) {
    if (dragId === "") return
    if (source) {
      var point = pager.mapFromItem(source, x, y)
      dragX = point.x
      dragY = point.y
      refreshDrop()
    }
    var id = dragId
    var pageIndex = pageUnder(dragX)
    var slots = slotsOnPage(pageIndex)
    var target = Model.dropTarget(modules, id, slots, dragX, dragY)
    var insertAt = Model.pageInsertAt(slots, id, target ? target.slot : -1, !!(target && target.tail))
    clearReorder()
    if (target && target.index >= 0)
      commitModules(Model.moveToPage(modules, id, pageIndex, insertAt, layoutMode, pageBudget))
  }

  function cancelReorder() {
    clearReorder()
  }

  function clearReorder() {
    dragId = ""
    dragIndex = -1
    markW = 0
    markH = 0
    markTail = false
    edgeArmed = false
    edgeTimer.stop()
  }

  function refreshDrop() {
    if (dragId === "" || !pager) return
    var pageIndex = pageUnder(dragX)
    var slots = slotsOnPage(pageIndex)
    var target = Model.dropTarget(modules, dragId, slots, dragX, dragY)
    dragIndex = target ? target.index : -1
    markTail = !!(target && target.tail)
    if (!target || target.slot < 0 || !slots[target.slot]) {
      if (!markTail) {
        markW = 0
        markH = 0
      } else {
        markX = Style.space(8)
        markY = Math.max(0, dragY)
        markW = Math.max(0, pager.width - Style.space(16))
        markH = Math.max(2, Style.space(4))
      }
      return
    }
    var box = slots[target.slot]
    if (target.tail) {
      markX = Style.space(8)
      markY = box.y + box.h + Style.space(3)
      markW = Math.max(0, pager.width - Style.space(16))
      markH = Math.max(2, Style.space(4))
    } else {
      markX = box.x
      markY = box.y
      markW = box.w
      markH = box.h
    }
  }

  function pageUnder(x) {
    var found = pageView.currentIndex
    var count = pageView.count
    for (var i = 0; i < count; i++) {
      var item = pageView.itemAtIndex(i)
      if (!item) continue
      var origin = pager.mapFromItem(item, 0, 0)
      if (x >= origin.x && x < origin.x + item.width) return i
    }
    return found
  }

  function slotsOnPage(pageIndex) {
    var slots = []
    var pageItem = pageView.itemAtIndex(pageIndex)
    if (pageItem) collectSlots(pageItem, slots, 0)
    return slots
  }

  function collectSlots(node, slots, depth) {
    if (!node || depth > 12) return
    var moduleId = ""
    try { moduleId = node.moduleId } catch (error) { moduleId = "" }
    if (moduleId && Model.moduleKind(moduleId) !== "") {
      var seen = false
      for (var s = 0; s < slots.length; s++) if (slots[s].id === moduleId) seen = true
      if (!seen) {
        var origin = pager.mapFromItem(node, 0, 0)
        slots.push({ id: moduleId, x: origin.x, y: origin.y, w: node.width, h: node.height })
      }
      return
    }
    var kids = node.children
    if (!kids) return
    for (var i = 0; i < kids.length; i++) collectSlots(kids[i], slots, depth + 1)
  }

  function nudgeDragPage() {
    if (dragId === "" || !pager || pager.width <= 0) return
    var edge = Style.space(36)
    var dir = 0
    var rtl = Commons.I18n.rightToLeft
    if (dragX < edge) dir = rtl ? 1 : -1
    else if (dragX > pager.width - edge) dir = rtl ? -1 : 1
    if (dir === 0) {
      edgeArmed = false
      return
    }
    var next = pageView.currentIndex + dir
    if (next < 0 || next >= pageView.count) {
      edgeArmed = false
      return
    }
    if (!edgeArmed) {
      edgeArmed = true
      return
    }
    edgeArmed = false
    pageView.currentIndex = next
    refreshDrop()
  }

  function pageSettled(index) {
    if (page !== "home" || pageSync || dragId !== "") return
    var pages = homePages || []
    if (index < 0 || index >= pages.length) return
    var here = Model.pageIndexFor(pages, focusId)
    if (here === index || here < 0) return
    var next = Model.firstTarget(pages[index])
    if (!next || next === focusId) return
    pageSync = true
    focusId = next
    pageSync = false
  }

  function activate() {
    if (focusId.indexOf("text:") === 0) {
      textSizeRequested(focusId.slice(5))
      return
    }
    if (focusId.indexOf("box:") === 0) {
      boxSizeRequested(focusId.slice(4))
      return
    }
    if (focusId === "glass" || focusId === "frost") return
    if (focusId.indexOf("choice:") === 0) {
      activateChoice(parseInt(focusId.slice(7), 10))
      return
    }
    if (focusId === "volume") toggleMute()
    else if (focusId === "previous") mediaAction("previous")
    else if (focusId === "play") mediaAction("play")
    else if (focusId === "next") mediaAction("next")
    else if (focusId === "monthBack") shiftMonth(-1)
    else if (focusId === "monthForward") shiftMonth(1)
    else if (focusId === "region") capture("region")
    else if (focusId === "window") capture("windows")
    else if (focusId === "full") capture("fullscreen")
    else if (focusId === "agents") openAgents()
    else if (focusId === "settings") pageRequested("settings")
    else if (focusId === "back") pageRequested("home")
    else if (focusId === "corner") presentationRequested("corner")
    else if (focusId === "island") presentationRequested("island")
    else if (focusId === "hotCorner") hotCornerRequested(!hotCorner)
    else if (focusId === "grid") layoutRequested("grid")
    else if (focusId === "stack") layoutRequested("stack")
    else if (focusId === "radio") {
      if (page === "wifi") toggleWifi()
      else if (page === "bluetooth") toggleBluetooth()
    }
    else activateModule(focusId)
  }

  function pageHost() {
    if (page === "settings") return settingsPage
    if (page === "theme") return themePage
    if (page === "wallpaper") return wallpaperPage
    if (page === "audio") return audioPage
    if (page === "wifi") return wifiPage
    if (page === "bluetooth") return bluetoothPage
    if (page === "battery") return batteryPage
    return home
  }

  function reveal(item) {
    if (dragId !== "") return
    if (page === "home") {
      var index = Model.pageIndexFor(homePages, focusId)
      if (!pageSync && index >= 0 && pageView && pageView.currentIndex !== index) {
        pageSync = true
        pageView.currentIndex = index
        pageSync = false
      }
      return
    }
    if (!item || !flick) return
    var host = pageHost()
    var pos = item.mapToItem(host, 0, 0)
    var top = pos.y
    var bottom = top + item.height
    if (top < flick.contentY) flick.contentY = Math.max(0, top - Style.space(8))
    else if (bottom > flick.contentY + flick.height) flick.contentY = bottom - flick.height + Style.space(8)
  }

  function findKeyed(node, key) {
    if (!node || !key) return null
    var own = ""
    var shown = true
    try { own = node.focusKey } catch (error) { own = "" }
    try { shown = node.visible !== false } catch (error) { shown = true }
    var interactive = true
    try { interactive = node.enabled !== false } catch (error) { interactive = true }
    if (own === key && shown && interactive) return node
    if (!shown || !interactive) return null
    if (node.item) {
      var loaded = findKeyed(node.item, key)
      if (loaded) return loaded
    }
    var kids = node.children
    if (!kids || !kids.length) return null
    for (var i = 0; i < kids.length; i++) {
      var found = findKeyed(kids[i], key)
      if (found) return found
    }
    return null
  }

  function focusedItem() { return findKeyed(deck, focusId) }

  function cardSurface() {
    var node = parent
    var guard = 0
    while (node && guard < 16) {
      var inset = null
      try { inset = node.contentLeftInset } catch (error) { inset = null }
      if (typeof inset === "number") return node
      node = node.parent
      guard++
    }
    return null
  }

  // Line the frozen screen up with the monitor, and size the frost to the card.
  function alignBackdrop() {
    var surface = cardSurface()
    if (surface) {
      var edgeL = 0
      var edgeT = 0
      var edgeR = 0
      var edgeB = 0
      try { edgeL = Number(surface.borderLeft) || 0 } catch (error) { edgeL = 0 }
      try { edgeT = Number(surface.borderTop) || 0 } catch (error) { edgeT = 0 }
      try { edgeR = Number(surface.borderRight) || 0 } catch (error) { edgeR = 0 }
      try { edgeB = Number(surface.borderBottom) || 0 } catch (error) { edgeB = 0 }
      var origin = mapFromItem(surface, edgeL, edgeT)
      var radius = 0
      try { radius = Number(surface.radius) || 0 } catch (error) { radius = 0 }
      placeFrost(origin.x, origin.y,
        Math.max(0, surface.width - edgeL - edgeR),
        Math.max(0, surface.height - edgeT - edgeB),
        Math.max(0, radius - Math.max(edgeL, edgeT)))
    } else {
      placeFrost(0, 0, width, height, 0)
    }
    if (!frostScreen || !backdrop) return
    var global = backdrop.mapToGlobal(0, 0)
    var gx = Number(global.x)
    var gy = Number(global.y)
    if (!isFinite(gx) || !isFinite(gy)) return
    var frameX = frostScreen.x - gx
    var frameY = frostScreen.y - gy
    if (!(Math.abs(backdropFrame.x - frameX) < 0.5)) backdropFrame.x = frameX
    if (!(Math.abs(backdropFrame.y - frameY) < 0.5)) backdropFrame.y = frameY
  }

  function placeFrost(nextX, nextY, nextW, nextH, nextR) {
    if (isFinite(nextX) && !(Math.abs(frostX - nextX) < 0.5)) frostX = nextX
    if (isFinite(nextY) && !(Math.abs(frostY - nextY) < 0.5)) frostY = nextY
    if (isFinite(nextW) && !(Math.abs(frostW - nextW) < 0.5)) frostW = nextW
    if (isFinite(nextH) && !(Math.abs(frostH - nextH) < 0.5)) frostH = nextH
    if (isFinite(nextR) && !(Math.abs(frostRadius - nextR) < 0.5)) frostRadius = nextR
  }

  function canGrabBackdrop() {
    if (Quickshell.env("PHOLT_CC_SKIP_BLUR") === "1") return false
    if (!panelOpen || !frostScreen) return false
    return frostScreen.width > 0 && frostScreen.height > 0
  }

  // One still of this screen. Asked again until a frame arrives.
  function grabBackdrop() {
    if (!canGrabBackdrop()) return
    alignBackdrop()
    shot.captureFrame()
  }

  // Leaves the named layer rule off. It has no radius, so enabling it is the
  // jump from clear to a dark cloud. The rule is created once, then disabled.
  function syncBlurRule() {
    if (Quickshell.env("PHOLT_CC_SKIP_BLUR") === "1") return
    var want = compositorBlur
    if (blurRuleSynced && want === blurRuleApplied && !blurRule.running) return
    if (blurRule.running) {
      blurRule.queued = true
      return
    }
    blurRuleSent = want
    blurRule.command = ["hyprctl", "repl", Model.blurRuleScript(want)]
    blurRule.running = true
  }

  Component.onCompleted: {
    paintPanel()
    alignBackdrop()
    syncBlurRule()
    // The first open creates this page with the panel already open, so the
    // change signal does not run.
    if (panelOpen && shownBlur > 0) grabBackdrop()
  }
  onParentChanged: paintPanel()
  onCompositorBlurChanged: syncBlurRule()
  onTransparencyChanged: {
    if (transparencyDrag >= 0 && Math.round(transparencyDrag * 100) === transparency)
      transparencyDrag = -1
  }
  onBlurChanged: {
    if (blurDrag >= 0 && Math.round(blurDrag * 100) === blur)
      blurDrag = -1
  }
  onShownBlurChanged: if (panelOpen && shownBlur > 0 && !shot.hasContent) grabBackdrop()
  onPanelOpenChanged: {
    paintPanel()
    if (panelOpen) {
      if (flick) flick.contentY = 0
      if (pageView) pageView.currentIndex = 0
      refreshAll()
      refreshOpenPage()
      ensureFocus()
      alignBackdrop()
      if (shownBlur > 0) grabBackdrop()
    } else {
      closePassword()
      transparencyDrag = -1
      blurDrag = -1
    }
    syncWifiScan()
    syncBlurRule()
  }
  onPageChanged: {
    if (page !== "home") cancelReorder()
    if (flick) flick.contentY = 0
    if (page !== "wifi") {
      closePassword()
      wifiError = ""
    }
    if (page === "battery") profileError = false
    if (page !== "bluetooth") btError = ""
    if (page === "theme") loadAppearance("themes")
    else if (page === "wallpaper") loadAppearance("wallpapers")
    else if (page === "audio") refreshAudioOutputs()
    refreshOpenPage()
    syncWifiScan()
    focusId = page === "home" ? (Model.homeTargets(modules, layoutMode)[0] || { id: "settings" }).id : "back"
  }
  onWifiOnChanged: {
    if (!wifiOn) closePassword()
    if (panelOpen && page === "wifi") refreshWifi()
    syncWifiScan()
  }
  onModulesChanged: if (panelOpen) ensureFocus()
  onLayoutModeChanged: if (panelOpen) ensureFocus()
  onFocusIdChanged: reveal(focusedItem())

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Timer { id: statsTimer; interval: 2000; repeat: true; running: panelOpen; onTriggered: refreshStats() }
  Timer { id: awakeSettle; interval: 400; onTriggered: if (!awakeRead.running) awakeRead.running = true }
  Timer { id: nightSettle; interval: 700; onTriggered: readNight() }
  Timer { id: dndSettle; interval: 400; onTriggered: readDnd() }
  Timer { id: brightnessDebounce; interval: 80; onTriggered: writeBrightness(brightness) }
  Timer {
    id: captureDelay
    interval: 180
    onTriggered: {
      if (pendingCapture === "") return
      var mode = pendingCapture
      pendingCapture = ""
      Quickshell.execDetached(["omarchy", "capture", "screenshot", mode])
    }
  }
  Timer {
    interval: 1500
    repeat: true
    running: center.panelOpen && (center.page === "wifi" || center.page === "bluetooth" || center.page === "battery")
    onTriggered: center.refreshOpenPage()
  }
  // BlueZ drops a discovery stop that races a start it has not confirmed yet,
  // and a scan left running makes Bluetooth audio stutter. Keep asking until
  // the adapter reports that discovery is off, then stop asking.
  Timer {
    interval: 1000
    repeat: true
    triggeredOnStart: true
    running: center.panelOpen && center.page === "bluetooth" && center.adapter !== null && center.bluetoothOn && !center.adapter.discovering
    onTriggered: {
      if (!center.adapter) return
      center.btScanOwed = true
      center.btScanStops = 0
      center.adapter.discovering = true
    }
  }
  Timer {
    interval: 1000
    repeat: true
    running: center.btScanOwed && !(center.panelOpen && center.page === "bluetooth") && center.adapter !== null && center.adapter.discovering === true
    onRunningChanged: if (running) center.btScanStops = 0
    onTriggered: {
      center.btScanStops += 1
      if (center.btScanStops > 3) {
        center.btScanOwed = false
        return
      }
      if (center.adapter) center.adapter.discovering = false
    }
  }
  Connections {
    target: center.adapter
    function onDiscoveringChanged() {
      if (center.adapter && !center.adapter.discovering && !(center.panelOpen && center.page === "bluetooth"))
        center.btScanOwed = false
    }
  }

  Process {
    id: nightRead
    command: ["omarchy-toggle-nightlight", "--status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var parsed = Model.parseNightStatus(text)
        center.nightKnown = !!parsed
        if (parsed) center.nightOn = parsed.enabled
      }
    }
    onExited: function(code) { if (code !== 0) center.nightKnown = false }
  }

  Process {
    id: nightWrite
    onExited: function(code) {
      if (code !== 0) center.nightKnown = false
      Qt.callLater(center.readNight)
    }
  }

  Process {
    id: dndRead
    command: ["cat", center.quietPath]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var parsed = Model.parseQuiet(text)
        if (!parsed) return
        center.dndKnown = true
        center.dndOn = parsed.dnd
      }
    }
    onExited: function(code) {
      if (code !== 0) {
        center.dndKnown = true
        center.dndOn = false
      }
    }
  }

  Process {
    id: dndWrite
    onExited: function(code) {
      if (code !== 0) center.dndKnown = false
      Qt.callLater(center.readDnd)
    }
  }

  Process {
    id: awakeRead
    command: ["bash", "-c", "if [[ -f \"$HOME/.local/state/omarchy/indicators/stay-awake\" ]]; then echo yes; else echo no; fi"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        awakeKnown = true
        awakeOn = String(text).indexOf("yes") !== -1
      }
    }
  }

  Process {
    id: brightnessRead
    command: ["omarchy-brightness-display"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var parsed = Model.parseBrightness(text)
        brightnessKnown = parsed !== null
        if (parsed !== null && !brightnessDragging) brightness = Math.max(1, parsed) / 100
      }
    }
    onExited: function(code) { if (code !== 0) brightnessKnown = false }
  }

  Process {
    id: brightnessWrite
    onExited: {
      if (brightnessWant !== brightnessSent) {
        brightnessSent = -1
        writeBrightness(brightnessWant / 100)
      }
    }
  }

  Process {
    id: memoryRead
    command: ["cat", "/proc/meminfo"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: memory = Model.parseMeminfo(text)
    }
  }

  Process {
    id: loadRead
    command: ["cat", "/proc/loadavg"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: loadAverage = Model.parseLoadavg(text)
    }
  }

  Process {
    id: agentRead
    command: ["python3", scriptPath("agent-summary")]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        agents = Model.parseAgentSummary(text)
        agentsKnown = true
      }
    }
    onExited: function(code) { if (code !== 0) { agents = []; agentsKnown = true } }
  }

  Process {
    id: appearanceRead
    property string kindStamp: ""
    property int tokenStamp: 0
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (appearanceRead.tokenStamp !== center.appearanceToken) return
        if (appearanceRead.kindStamp === "themes") {
          center.themes = Model.parseThemeList(text)
          center.themesLoaded = true
        } else if (appearanceRead.kindStamp === "wallpapers") {
          center.wallpapers = Model.parseWallpaperList(text)
          center.wallpapersLoaded = true
        }
      }
    }
    onExited: function(code) {
      if (code !== 0 && appearanceRead.kindStamp === "themes") center.themesLoaded = true
      if (code !== 0 && appearanceRead.kindStamp === "wallpapers") center.wallpapersLoaded = true
      if (center.appearanceWant !== "" && center.appearanceWant !== appearanceRead.kindStamp)
        center.startAppearance()
    }
  }

  Process {
    id: profilesRead
    command: ["omarchy-powerprofiles-list", "--active-state"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (profilesWrite.running) return
        var parsed = Model.parsePowerProfiles(text)
        if (parsed.length > 0) center.powerProfiles = parsed
        center.profilesLoaded = true
      }
    }
    onExited: function(code) {
      if (code !== 0) center.profilesLoaded = true
    }
  }

  Process {
    id: profilesWrite
    onExited: function(code) {
      center.profileError = code !== 0
      center.refreshProfiles()
    }
  }

  Process {
    id: wifiAction
    property bool sendSecret: false
    property string secret: ""
    property string kind: ""
    stdinEnabled: true
    onStarted: {
      if (sendSecret) write(secret + "\n")
      secret = ""
      sendSecret = false
    }
    onExited: function(code) {
      var ssid = center.wifiBusy
      var kind = wifiAction.kind
      var row = center.wifiRowFor(ssid)
      center.wifiBusy = ""
      wifiAction.secret = ""
      wifiAction.sendSecret = false
      wifiAction.kind = ""
      if (code !== 0) {
        center.wifiError = ssid
        if (kind === "connect" && row && row.secure && center.page === "wifi") {
          center.passwordSsid = ssid
          center.passwordEnterprise = !!row.enterprise
        }
      } else {
        center.wifiError = ""
        if (center.passwordSsid === ssid) center.closePassword()
      }
      center.refreshWifi()
    }
  }

  Process {
    id: btAction
    onExited: function(code) {
      var address = center.btBusy
      center.btBusy = ""
      center.btError = code === 0 ? "" : address
      center.refreshBluetooth()
    }
  }

  Component.onDestruction: {
    if (wifiScanOn && wifiDevice && wifiDevice.scannerEnabled) wifiDevice.scannerEnabled = false
    if (btScanOwed && adapter && adapter.discovering) adapter.discovering = false
    if (Quickshell.env("PHOLT_CC_SKIP_BLUR") === "1") return
    Quickshell.execDetached(["hyprctl", "repl", Model.blurRuleScript(false)])
  }

  // Dwell at the pager edge before turning the page. Not an animation duration.
  Timer {
    id: edgeTimer
    interval: 280
    repeat: true
    onTriggered: center.nudgeDragPage()
  }

  // A passphrase field owns the keys while it is focused. Escape in the field
  // closes the prompt and returns focus here.
  blocked: page === "wifi" && passwordSsid !== "" && ((wifiIdentity && wifiIdentity.activeFocus) || (wifiSecret && wifiSecret.activeFocus))
  onMoveRequested: function(dx, dy) { move(dx, dy) }
  onDeleteRequested: {
    if (focusId.indexOf("choice:") !== 0) return
    var index = parseInt(focusId.slice(7), 10)
    if (page === "wifi") forgetWifi(index)
    else if (page === "bluetooth") forgetBluetooth(index)
  }
  onActivateRequested: activate()

  component RoundButton: Rectangle {
    id: round
    property string glyph: ""
    property string name: ""
    property string focusKey: ""
    property bool available: true
    property bool focused: false
    signal activated()
    signal hovered()
    signal unhovered()
    implicitWidth: Style.space(36) * center.boxScale
    implicitHeight: implicitWidth
    width: implicitWidth
    height: implicitHeight
    radius: width / 2
    color: !available ? Qt.rgba(center.ink.r, center.ink.g, center.ink.b, 0.05)
      : (focused || hover.containsMouse ? Qt.rgba(center.ink.r, center.ink.g, center.ink.b, 0.16)
        : Qt.rgba(center.ink.r, center.ink.g, center.ink.b, 0.08))
    border.width: focused ? Math.max(1, Style.space(1)) : 0
    border.color: center.accent
    scale: hover.pressed && available ? 0.97 : 1
    Accessible.name: name
    Accessible.role: Accessible.Button
    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    PlainText {
      anchors.centerIn: parent
      text: round.glyph
      color: center.ink
      opacity: round.available ? 1 : 0.35
      font.pixelSize: Style.font.icon * center.typeScale
    }

    MouseArea {
      id: hover
      anchors.fill: parent
      enabled: round.available
      hoverEnabled: true
      onEntered: round.hovered()
      onExited: round.unhovered()
      onClicked: round.activated()
    }
  }

  Component {
    id: tileRowComponent
    RowLayout {
      id: tileRow
      property var ids: []
      spacing: Style.space(8)
      width: parent.width
      Repeater {
        model: tileRow.ids
        delegate: Tile {
          required property var modelData
          readonly property real cell: center.layoutMode === "stack" || tileRow.width <= 0
            ? Math.max(1, tileRow.width)
            : Math.max(1, (tileRow.width - tileRow.spacing) / 2)
          Layout.preferredWidth: cell
          Layout.maximumWidth: cell
          Layout.fillWidth: center.layoutMode === "stack"
          focusKey: String(modelData)
          moduleId: String(modelData)
          opacity: center.dragId === String(modelData) ? 0.35 : 1
          glyph: center.tileGlyph(String(modelData))
          label: center.moduleLabel(String(modelData))
          detail: center.tileDetail(String(modelData))
          lit: center.tileLit(String(modelData))
          available: center.tileAvailable(String(modelData))
          focused: center.focusId === String(modelData)
          ink: center.ink
          accent: center.accent
          onHovered: if (center.dragId === "") center.focusId = String(modelData)
          onActivated: center.activateModule(String(modelData))
          Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
        }
      }
    }
  }

  Component {
    id: brightnessComponent
    SliderPill {
      moduleId: "brightness"
      opacity: center.dragId === "brightness" ? 0.35 : 1
      focusKey: "brightness"
      glyph: "\u{F0CF2}"
      caption: strings.t("brightness")
      valueText: center.brightnessKnown
        ? Commons.I18n.formatNumber(Math.round(center.brightness * 100))
        : strings.t("unavailable")
      fraction: center.brightness
      available: center.brightnessKnown
      focused: center.focusId === "brightness"
      ink: center.ink
      accent: center.accent
      onHovered: if (center.dragId === "") center.focusId = "brightness"
      Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
      onChanged: function(fraction) {
        center.brightnessDragging = true
        center.brightness = Math.max(0.01, fraction)
      }
      onCommitted: function(fraction) {
        center.brightnessDragging = false
        center.brightness = Math.max(0.01, fraction)
        center.writeBrightness(center.brightness)
      }
    }
  }

  Component {
    id: soundComponent
    SliderPill {
      moduleId: "sound"
      opacity: center.dragId === "sound" ? 0.35 : 1
      focusKey: "volume"
      glyph: center.muted || center.volume <= 0 ? "\u{F0581}" : "\u{F057E}"
      caption: strings.t("sound")
      valueText: !center.soundAvailable ? strings.t("unavailable")
        : (center.muted ? strings.t("muted") : Commons.I18n.formatNumber(Math.round(center.volume * 100)))
      fraction: center.muted ? 0 : center.volume
      available: center.soundAvailable
      dimmed: center.muted
      focused: center.focusId === "volume"
      ink: center.ink
      accent: center.accent
      onHovered: if (center.dragId === "") center.focusId = "volume"
      Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
      onChanged: function(fraction) { center.setVolume(fraction) }
      onCommitted: function(fraction) { center.setVolume(fraction) }
      onIconActivated: center.toggleMute()
    }
  }

  Component {
    id: mediaComponent
    Rectangle {
      id: mediaCard
      property string moduleId: "media"
      property bool controlsHot: false
      opacity: center.dragId === "media" ? 0.35 : 1
      implicitHeight: mediaRow.implicitHeight + Style.space(20)
      height: implicitHeight
      radius: Style.space(20)
      color: center.wash
      Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      HoverHandler { id: mediaHover }

      RowLayout {
        id: mediaRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Style.space(22)
        anchors.rightMargin: Style.space(10)
        spacing: Style.space(10)

        Rectangle {
          id: artTile
          Layout.preferredWidth: Style.space(64) * center.boxScale
          Layout.preferredHeight: Style.space(64) * center.boxScale
          Layout.alignment: Qt.AlignVCenter
          radius: Style.space(8)
          color: Qt.rgba(center.ink.r, center.ink.g, center.ink.b, 0.08)

          // The effect keeps the texture from the first time it was shown.
          // Hiding it is not enough: the next track stays on that cover until
          // the panel is closed. Build the effect again once the new picture
          // has decoded. artSource is separate from the player URL so a track
          // that rewrites the same file is decoded again.
          property string artSource: ""
          property string shownUrl: ""
          property int seenToken: -2
          property int artTries: 0
          readonly property string artWant: center.trackToken + "\n" + center.artUrl
          onArtWantChanged: applyArt()
          Component.onCompleted: applyArt()

          function applyArt() {
            var url = center.artUrl
            var token = center.trackToken
            var tokenChanged = token !== seenToken
            var urlChanged = url !== artSource
            seenToken = token
            if (!tokenChanged && !urlChanged) return
            artTries = 0
            artRetry.stop()
            // Same address and a new track means the player rewrote the file.
            // Clear on a later turn so Qt does not collapse the two assignments
            // and keep the picture it already decoded.
            if (!urlChanged && url !== "") {
              shownUrl = ""
              artSource = ""
              Qt.callLater(function() {
                if (center.artUrl === url) artTile.artSource = url
              })
              return
            }
            artSource = url
          }

          function reloadArt() {
            var url = center.artUrl
            shownUrl = ""
            artSource = ""
            Qt.callLater(function() {
              if (center.artUrl === url) artTile.artSource = url
            })
          }

          function paintArt() {
            if (artSource === "") {
              shownUrl = ""
              artEffectLoader.active = false
              return
            }
            if (artImage.status === Image.Error) {
              if (artTries < 8) {
                artRetry.restart()
                return
              }
              shownUrl = ""
              artEffectLoader.active = false
              return
            }
            if (artImage.status !== Image.Ready) return
            artTries = 0
            if (shownUrl === artSource && artEffectLoader.active) return
            shownUrl = artSource
            artEffectLoader.active = false
            artEffectLoader.active = true
          }

          Timer {
            id: artRetry
            interval: 200
            onTriggered: {
              if (artImage.status !== Image.Error || artTile.artSource === "") return
              artTile.artTries += 1
              artTile.reloadArt()
            }
          }

          Image {
            id: artImage
            anchors.fill: parent
            visible: false
            source: artTile.artSource
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            smooth: true
            onStatusChanged: artTile.paintArt()
          }

          Item {
            id: artMask
            anchors.fill: parent
            visible: false
            // Left on. MultiEffect keeps the mask it first saw, so enabling
            // this layer only after the picture arrives hides the art.
            layer.enabled: true
            layer.smooth: true

            Rectangle {
              anchors.fill: parent
              radius: Style.space(8)
              color: "white"
            }
          }

          Loader {
            id: artEffectLoader
            anchors.fill: parent
            active: false
            sourceComponent: Component {
              MultiEffect {
                anchors.fill: parent
                source: artImage
                maskEnabled: true
                maskSource: artMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
              }
            }
          }
          PlainText {
            anchors.centerIn: parent
            visible: !artEffectLoader.active
            text: "\u{F02E9}"
            color: center.ink
            opacity: 0.7
            font.pixelSize: Style.font.iconLarge * center.typeScale
          }
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.alignment: Qt.AlignVCenter
          spacing: Style.space(2)

          PlainText {
            Layout.fillWidth: true
            text: center.trackTitle
            color: center.ink
            font.bold: true
          }
          PlainText {
            Layout.fillWidth: true
            text: center.trackArtist
            color: center.ink
            opacity: 0.7
            font.pixelSize: Style.font.caption * center.typeScale
            visible: text !== ""
          }
        }

        RowLayout {
          Layout.alignment: Qt.AlignVCenter
          spacing: Style.space(4)

          RoundButton {
            focusKey: "previous"
            glyph: "\u{F04AE}"
            name: strings.t("previous")
            available: !!center.player && center.player.canGoPrevious !== false
            focused: center.focusId === "previous"
            onHovered: { mediaCard.controlsHot = true; center.focusId = "previous" }
            onUnhovered: mediaCard.controlsHot = false
            onActivated: center.mediaAction("previous")
          }
          RoundButton {
            focusKey: "play"
            glyph: center.player && center.player.isPlaying ? "\u{F03E4}" : "\u{F040A}"
            name: center.player && center.player.isPlaying ? strings.t("pause") : strings.t("play")
            available: !!center.player
            focused: center.focusId === "play"
            onHovered: { mediaCard.controlsHot = true; center.focusId = "play" }
            onUnhovered: mediaCard.controlsHot = false
            onActivated: center.mediaAction("play")
          }
          RoundButton {
            focusKey: "next"
            glyph: "\u{F04AD}"
            name: strings.t("next")
            available: !!center.player && center.player.canGoNext !== false
            focused: center.focusId === "next"
            onHovered: { mediaCard.controlsHot = true; center.focusId = "next" }
            onUnhovered: mediaCard.controlsHot = false
            onActivated: center.mediaAction("next")
          }
        }
      }

      DragGrip {
        moduleId: "media"
        ink: center.ink
        cardHot: mediaHover.hovered || mediaCard.controlsHot
      }
    }
  }

  Component {
    id: calendarComponent
    Rectangle {
      id: calendarCard
      property string moduleId: "calendar"
      property bool buttonsHot: false
      opacity: center.dragId === "calendar" ? 0.35 : 1
      implicitHeight: calendarColumn.implicitHeight + Style.space(20)
      height: implicitHeight
      radius: Style.space(20)
      color: center.wash
      Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      HoverHandler { id: calendarHover }

      Column {
        id: calendarColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.space(10)
        anchors.leftMargin: Style.space(22)
        spacing: Style.space(6)

        RowLayout {
          width: parent.width
          RoundButton {
            focusKey: "monthBack"
            glyph: Commons.I18n.rightToLeft ? "\u{F0142}" : "\u{F0141}"
            name: strings.t("calendar.previous")
            focused: center.focusId === "monthBack"
            onHovered: { calendarCard.buttonsHot = true; center.focusId = "monthBack" }
            onUnhovered: calendarCard.buttonsHot = false
            onActivated: center.shiftMonth(-1)
          }
          PlainText {
            Layout.fillWidth: true
            text: center.monthLabel
            horizontalAlignment: Text.AlignHCenter
            color: center.ink
            font.bold: true
            font.pixelSize: Style.font.bodySmall * center.typeScale
          }
          RoundButton {
            focusKey: "monthForward"
            glyph: Commons.I18n.rightToLeft ? "\u{F0141}" : "\u{F0142}"
            name: strings.t("calendar.next")
            focused: center.focusId === "monthForward"
            onHovered: { calendarCard.buttonsHot = true; center.focusId = "monthForward" }
            onUnhovered: calendarCard.buttonsHot = false
            onActivated: center.shiftMonth(1)
          }
        }

        Row {
          width: parent.width
          spacing: 0
          Repeater {
            model: 7
            delegate: PlainText {
              required property int index
              width: calendarColumn.width / 7
              text: center.weekday(index)
              horizontalAlignment: Text.AlignHCenter
              color: center.ink
              opacity: 0.55
              font.pixelSize: Style.font.caption * center.typeScale
            }
          }
        }

        Grid {
          columns: 7
          rowSpacing: Style.space(2)
          columnSpacing: 0
          Repeater {
            model: center.grid.cells
            delegate: Item {
              required property var modelData
              width: calendarColumn.width / 7
              height: Style.space(22) * center.boxScale
              Rectangle {
                anchors.centerIn: parent
                width: Style.space(18)
                height: width
                radius: width / 2
                visible: modelData.inMonth && center.isToday(modelData.day)
                color: center.accent
              }
              PlainText {
                anchors.centerIn: parent
                text: modelData.inMonth ? Commons.I18n.formatNumber(modelData.day) : ""
                color: modelData.inMonth && center.isToday(modelData.day) && Model.prefersDarkInk(center.accent.r, center.accent.g, center.accent.b)
                  ? Commons.Color.background : center.ink
                font.pixelSize: Style.font.caption * center.typeScale
                horizontalAlignment: Text.AlignHCenter
              }
            }
          }
        }
      }

      DragGrip {
        moduleId: "calendar"
        ink: center.ink
        cardHot: calendarHover.hovered || calendarCard.buttonsHot
      }
    }
  }

  Component {
    id: statsComponent
    Rectangle {
      property string moduleId: "stats"
      opacity: center.dragId === "stats" ? 0.35 : 1
      implicitHeight: statsColumn.implicitHeight + Style.space(20)
      height: implicitHeight
      radius: Style.space(20)
      color: center.wash
      Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      HoverHandler { id: statsHover }

      Column {
        id: statsColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.space(12)
        anchors.leftMargin: Style.space(22)
        spacing: Style.space(8)

        RowLayout {
          spacing: Style.space(6)
          PlainText {
            text: "\u{F035B}"
            color: center.ink
            font.pixelSize: Style.font.icon * center.typeScale
            Layout.alignment: Qt.AlignVCenter
          }
          PlainText {
            text: strings.t("stats")
            color: center.ink
            font.bold: true
            Layout.alignment: Qt.AlignVCenter
          }
        }
        PlainText {
          width: parent.width
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          text: center.memory
            ? strings.t("stats.ram").arg(Commons.I18n.formatNumber(Model.gigabytes(center.memory.usedKb), 1)).arg(Commons.I18n.formatNumber(Model.gigabytes(center.memory.totalKb), 1))
            : strings.t("stats.unavailable")
          color: center.ink
          opacity: 0.8
          font.pixelSize: Style.font.caption * center.typeScale
        }
        Rectangle {
          width: parent.width
          height: Style.space(6)
          radius: height / 2
          color: Qt.rgba(center.ink.r, center.ink.g, center.ink.b, 0.12)
          visible: !!center.memory
          Rectangle {
            width: parent.width * (center.memory ? center.memory.usedFraction : 0)
            height: parent.height
            radius: height / 2
            color: center.memory && center.memory.usedFraction > 0.9 ? Commons.Color.urgent : center.accent
            Behavior on width { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
          }
        }
        PlainText {
          width: parent.width
          visible: center.loadAverage !== null
          text: strings.t("stats.load").arg(Commons.I18n.formatNumber(center.loadAverage || 0, 2))
          color: center.ink
          opacity: 0.7
          font.pixelSize: Style.font.caption * center.typeScale
        }
      }

      DragGrip {
        moduleId: "stats"
        ink: center.ink
        cardHot: statsHover.hovered
      }
    }
  }

  Component {
    id: captureComponent
    Item {
      id: captureRoot
      property string moduleId: "capture"
      property bool rowHot: false
      implicitHeight: captureRow.implicitHeight
      height: implicitHeight
      opacity: center.dragId === "capture" ? 0.35 : 1
      Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      RowLayout {
        id: captureRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: Style.space(12)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(8)
        Tile {
          Layout.fillWidth: true
          pill: true
          focusKey: "region"
          glyph: "\u{F019E}"
          label: strings.t("capture.region")
          focused: center.focusId === "region"
          ink: center.ink
          accent: center.accent
          onHovered: { captureRoot.rowHot = true; center.focusId = "region" }
          onUnhovered: captureRoot.rowHot = false
          onActivated: center.capture("region")
        }
        Tile {
          Layout.fillWidth: true
          pill: true
          focusKey: "window"
          glyph: "\u{F0E51}"
          label: strings.t("capture.window")
          focused: center.focusId === "window"
          ink: center.ink
          accent: center.accent
          onHovered: { captureRoot.rowHot = true; center.focusId = "window" }
          onUnhovered: captureRoot.rowHot = false
          onActivated: center.capture("windows")
        }
        Tile {
          Layout.fillWidth: true
          pill: true
          focusKey: "full"
          glyph: "\u{F0293}"
          label: strings.t("capture.full")
          focused: center.focusId === "full"
          ink: center.ink
          accent: center.accent
          onHovered: { captureRoot.rowHot = true; center.focusId = "full" }
          onUnhovered: captureRoot.rowHot = false
          onActivated: center.capture("fullscreen")
        }
      }

      DragGrip {
        moduleId: "capture"
        ink: center.ink
        cardHot: captureRoot.rowHot
      }
    }
  }

  Component {
    id: agentsComponent
    Rectangle {
      id: agentsCard
      property string moduleId: "agents"
      property bool openHot: false
      opacity: center.dragId === "agents" ? 0.35 : 1
      implicitHeight: agentColumn.implicitHeight + Style.space(20)
      height: implicitHeight
      radius: Style.space(20)
      color: center.wash
      Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      HoverHandler { id: agentsHover }

      Column {
        id: agentColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.space(12)
        anchors.leftMargin: Style.space(22)
        spacing: Style.space(8)

        RowLayout {
          spacing: Style.space(6)
          PlainText {
            text: "\u{F06A9}"
            color: center.ink
            font.pixelSize: Style.font.icon * center.typeScale
            Layout.alignment: Qt.AlignVCenter
          }
          PlainText {
            text: strings.t("agents")
            color: center.ink
            font.bold: true
            Layout.alignment: Qt.AlignVCenter
          }
        }

        PlainText {
          width: parent.width
          visible: center.agentsKnown && center.agentRows.length === 0
          text: strings.t("agents.empty")
          color: center.ink
          opacity: 0.7
          font.pixelSize: Style.font.caption * center.typeScale
        }

        Repeater {
          model: center.agentRows
          delegate: Column {
            required property var modelData
            width: agentColumn.width
            spacing: Style.space(3)
            RowLayout {
              width: parent.width
              PlainText {
                Layout.fillWidth: true
                text: modelData.id
                color: center.ink
                font.pixelSize: Style.font.bodySmall * center.typeScale
                font.bold: true
              }
              PlainText {
                text: strings.t("agents.meter").arg(Commons.I18n.formatNumber(Math.round(modelData.percent * 100)))
                color: center.ink
                opacity: 0.75
                font.pixelSize: Style.font.caption * center.typeScale
              }
            }
            Rectangle {
              width: parent.width
              height: Style.space(4)
              radius: height / 2
              color: Qt.rgba(center.ink.r, center.ink.g, center.ink.b, 0.12)
              Rectangle {
                width: parent.width * modelData.percent
                height: parent.height
                radius: height / 2
                color: modelData.percent >= 0.9 ? Commons.Color.urgent : center.accent
              }
            }
          }
        }

        PlainText {
          visible: center.agentExtra > 0
          text: strings.tn("agents.more", center.agentExtra).arg(Commons.I18n.formatNumber(center.agentExtra))
          color: center.ink
          opacity: 0.65
          font.pixelSize: Style.font.caption * center.typeScale
        }

        Tile {
          width: parent.width
          pill: true
          focusKey: "agents"
          glyph: "\u{F06A9}"
          label: strings.t("agents.open")
          focused: center.focusId === "agents"
          ink: center.ink
          accent: center.accent
          onHovered: { agentsCard.openHot = true; center.focusId = "agents" }
          onUnhovered: agentsCard.openHot = false
          onActivated: center.openAgents()
        }
      }

      DragGrip {
        moduleId: "agents"
        ink: center.ink
        cardHot: agentsHover.hovered || agentsCard.openHot
      }
    }
  }

  // Keep asking until a frame lands. Not an animation duration.
  Timer {
    interval: 100
    repeat: true
    running: center.panelOpen && center.shownBlur > 0 && !shot.hasContent
    triggeredOnStart: true
    onTriggered: center.grabBackdrop()
  }
  // The card moves while it opens and when a page grows. Not an animation duration.
  Timer {
    id: backdropAlign
    interval: 32
    repeat: true
    running: center.panelOpen
    onTriggered: center.alignBackdrop()
  }

  Process {
    id: blurRule
    property bool queued: false
    onExited: function(code) {
      if (code === 0) {
        center.blurRuleApplied = center.blurRuleSent
        center.blurRuleSynced = true
      }
      if (queued) {
        queued = false
        center.syncBlurRule()
      }
    }
  }

  Item {
    id: backdrop
    z: -1
    enabled: false
    anchors.fill: parent
    visible: center.panelOpen && center.shownBlur > 0
    opacity: shot.hasContent ? Model.frostOpacity(center.shownBlur) : 0
    clip: true

    Item {
      id: backdropFrame
      width: center.frostScreen && center.frostScreen.width > 0 ? center.frostScreen.width : parent.width
      height: center.frostScreen && center.frostScreen.height > 0 ? center.frostScreen.height : parent.height

      ScreencopyView {
        id: shot
        anchors.fill: parent
        captureSource: center.frostScreen
        live: false
        paintCursor: false
        layer.enabled: true
      }

      MultiEffect {
        anchors.fill: parent
        source: shot
        autoPaddingEnabled: false
        blurEnabled: shot.hasContent && center.shownBlur > 0
        blur: 1
        blurMax: Math.max(2, Model.frostBlurMax(center.shownBlur))
      }
    }
  }

  Flickable {
    id: flick
    anchors.fill: parent
    contentWidth: width
    contentHeight: deck.implicitHeight
    clip: true
    interactive: center.page !== "home" || contentHeight > height + 1
    boundsBehavior: Flickable.StopAtBounds

    Item {
      id: deck
      width: flick.width
      implicitHeight: {
        if (center.page === "settings") return settingsPage.implicitHeight
        if (center.page === "theme") return themePage.implicitHeight
        if (center.page === "wallpaper") return wallpaperPage.implicitHeight
        if (center.page === "audio") return audioPage.implicitHeight
        if (center.page === "wifi") return wifiPage.implicitHeight
        if (center.page === "bluetooth") return bluetoothPage.implicitHeight
        if (center.page === "battery") return batteryPage.implicitHeight
        return home.implicitHeight
      }
      height: implicitHeight

      Column {
        id: home
        width: parent.width
        spacing: Style.space(8)
        opacity: center.page === "home" ? 1 : 0
        enabled: center.page === "home"
        z: center.page === "home" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

        PlainText {
          width: parent.width
          text: center.todayLabel
          font.pixelSize: Style.font.subtitle * center.typeScale
          font.bold: true
          color: center.ink
        }

        Item {
          id: pager
          property real laidHeight: 0
          width: parent.width
          height: laidHeight
          clip: true
          Behavior on height {
            NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
          }

          ListView {
            id: pageView
            // Taller than the open page so the controls are created. The pager
            // clips to the open page, which is only as tall as those controls.
            width: parent.width
            height: Math.max(Style.space(900), pager.laidHeight)
            orientation: ListView.Horizontal
            snapMode: ListView.SnapOneItem
            highlightRangeMode: ListView.StrictlyEnforceRange
            preferredHighlightBegin: 0
            preferredHighlightEnd: Math.max(width, 1)
            highlightMoveDuration: pillArea.scrubbing ? 0 : Style.duration(220)
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.HorizontalFlick
            clip: true
            keyNavigationEnabled: false
            cacheBuffer: Math.max(width, 1) * Math.max(count, 1)
            model: center.pageCount
            layoutDirection: Commons.I18n.rightToLeft ? Qt.RightToLeft : Qt.LeftToRight
            onCurrentIndexChanged: {
              center.pageSettled(currentIndex)
              var item = itemAtIndex(currentIndex)
              if (item && item.implicitHeight > 0) pager.laidHeight = item.implicitHeight
            }
            onContentXChanged: if (center.dragId !== "") center.refreshDrop()

            function publish(pageIndex, value) {
              if (pageIndex !== currentIndex || !(value > 0)) return
              pager.laidHeight = value
            }

            delegate: Item {
              required property int index
              readonly property var pageRows: center.homePages && center.homePages[index] ? center.homePages[index] : []
              width: pageView.width
              implicitHeight: pageColumn.implicitHeight
              height: implicitHeight

              Column {
                id: pageColumn
                width: parent.width
                spacing: Style.space(8)
                onImplicitHeightChanged: pageView.publish(index, implicitHeight)
                Component.onCompleted: pageView.publish(index, implicitHeight)
                Repeater {
                  model: pageRows
                  delegate: Loader {
                    id: rowLoader
                    required property var modelData
                    required property int index
                    width: parent.width
                    height: item ? item.implicitHeight : 0
                    sourceComponent: center.blockComponent(modelData)
                    onLoaded: if (item) item.width = Qt.binding(function() { return width })
                    Binding {
                      target: rowLoader.item
                      property: "ids"
                      value: rowLoader.modelData && rowLoader.modelData.ids ? rowLoader.modelData.ids : []
                      when: rowLoader.item && rowLoader.modelData && rowLoader.modelData.kind === "tiles"
                    }
                  }
                }
              }
            }
          }

          WheelHandler {
            onWheel: function(event) {
              if (center.page !== "home" || center.dragId !== "") return
              var dy = event.angleDelta.y
              var dx = event.angleDelta.x
              if (dy === 0 && dx === 0) return
              // One full page, or a page that grew past the card, scrolls.
              // The wheel turns the page only while the open page already fits.
              if (pageView.count < 2 || (flick.contentHeight > flick.height + 1 && Math.abs(dy) > Math.abs(dx))) {
                event.accepted = false
                return
              }
              var forward = dy < 0 || (dy === 0 && dx < 0)
              if (forward) pageView.incrementCurrentIndex()
              else pageView.decrementCurrentIndex()
              event.accepted = true
            }
          }

          Rectangle {
            id: slotMark
            z: 2
            enabled: false
            visible: center.dragId !== "" && center.markW > 0 && center.markH > 0
            x: center.markX
            y: center.markY
            width: center.markW
            height: center.markH
            radius: center.markTail ? height / 2 : Style.space(18)
            color: center.markTail
              ? center.accent
              : Qt.rgba(center.accent.r, center.accent.g, center.accent.b, 0.18)
            border.width: center.markTail ? 0 : Math.max(1, Style.space(2))
            border.color: center.accent
          }

          Rectangle {
            id: ghost
            z: 3
            enabled: false
            visible: center.dragId !== ""
            width: Math.min(pager.width, Math.max(Style.space(128), ghostRow.implicitWidth + Style.space(28)))
            height: Style.space(44) * center.boxScale
            x: Math.max(0, Math.min(Math.max(0, pager.width - width), center.dragX - width / 2))
            y: center.dragY - height / 2
            radius: height / 2
            color: Qt.rgba(center.ink.r, center.ink.g, center.ink.b, Math.max(0.2, Math.min(0.5, center.washAlpha + 0.18)))
            border.width: Math.max(1, Style.space(1))
            border.color: center.accent
            scale: 1.04

            Row {
              id: ghostRow
              anchors.centerIn: parent
              spacing: Style.space(8)

              PlainText {
                text: center.moduleGlyph(center.dragId)
                color: center.ink
                font.pixelSize: Style.font.icon * center.typeScale
                visible: text !== ""
              }
              PlainText {
                text: center.moduleLabel(center.dragId)
                color: center.ink
                font.bold: true
                font.pixelSize: Style.font.body * center.typeScale
              }
            }
          }
        }

        Item {
          id: footer
          width: parent.width
          height: gear.implicitHeight

          Item {
            id: pillRow
            anchors.left: balance.right
            anchors.right: gear.left
            anchors.verticalCenter: parent.verticalCenter
            height: pageView.count > 1 ? Style.space(28) : 0
            visible: pageView.count > 1

            Row {
              anchors.centerIn: parent
              spacing: Style.space(6)
              layoutDirection: Commons.I18n.rightToLeft ? Qt.RightToLeft : Qt.LeftToRight
              Repeater {
                model: pageView.count
                delegate: Rectangle {
                  required property int index
                  width: index === pageView.currentIndex ? Style.space(18) : Style.space(7)
                  height: Style.space(7)
                  radius: height / 2
                  color: index === pageView.currentIndex
                    ? center.ink
                    : Qt.rgba(center.ink.r, center.ink.g, center.ink.b, 0.35)
                  Behavior on width {
                    NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
                  }
                  Behavior on color {
                    ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
                  }
                }
              }
            }

            MouseArea {
              id: pillArea
              anchors.fill: parent
              hoverEnabled: true
              property bool scrubbing: false
              onPressed: function(mouse) { scrubbing = true; scrub(mouse.x) }
              onPositionChanged: function(mouse) { if (scrubbing) scrub(mouse.x) }
              onReleased: scrubbing = false
              onCanceled: scrubbing = false
              function scrub(x) {
                pageView.currentIndex = Model.pageFromScrub(x, width, pageView.count, Commons.I18n.rightToLeft)
              }
            }
          }

          Item {
            id: balance
            width: pageView.count > 1 ? gear.width : 0
            height: 1
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
          }

          RoundButton {
            id: gear
            anchors.verticalCenter: parent.verticalCenter
            x: pageView.count > 1
              ? (Commons.I18n.rightToLeft ? 0 : parent.width - width)
              : (parent.width - width) / 2
            glyph: "\u{F0493}"
            name: strings.t("settings")
            focusKey: "settings"
            focused: center.focusId === "settings"
            onHovered: center.focusId = "settings"
            onActivated: center.pageRequested("settings")
          }
        }
      }

      Column {
        id: settingsPage
        width: parent.width
        spacing: Style.space(8)
        opacity: center.page === "settings" ? 1 : 0
        enabled: center.page === "settings"
        z: center.page === "settings" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

        Tile {
          width: parent.width
          pill: true
          focusKey: "back"
          glyph: Commons.I18n.rightToLeft ? "\u{F0142}" : "\u{F0141}"
          label: strings.t("settings.back")
          focused: center.focusId === "back"
          ink: center.ink
          accent: center.accent
          onHovered: center.focusId = "back"
          onActivated: center.pageRequested("home")
        }
        PlainText {
          text: strings.t("settings.openFrom")
          color: center.ink
          opacity: 0.65
          font.pixelSize: Style.font.caption * center.typeScale
          font.bold: true
        }
        Tile {
          width: parent.width
          focusKey: "corner"
          glyph: "\u{F10AB}"
          label: strings.t("settings.corner")
          detail: strings.t("settings.cornerDetail")
          lit: center.presentation === "corner"
          focused: center.focusId === "corner"
          ink: center.ink
          accent: center.accent
          onHovered: center.focusId = "corner"
          onActivated: center.presentationRequested("corner")
        }
        Tile {
          width: parent.width
          focusKey: "island"
          glyph: "\u{F104F}"
          label: strings.t("settings.island")
          detail: strings.t("settings.islandDetail")
          lit: center.presentation === "island"
          focused: center.focusId === "island"
          ink: center.ink
          accent: center.accent
          onHovered: center.focusId = "island"
          onActivated: center.presentationRequested("island")
        }
        PlainText {
          text: strings.t("settings.hotCorner")
          color: center.ink
          opacity: 0.65
          font.pixelSize: Style.font.caption * center.typeScale
          font.bold: true
        }
        Tile {
          width: parent.width
          focusKey: "hotCorner"
          glyph: "\u{F062E}"
          label: strings.t("settings.hotCorner")
          detail: strings.t("settings.hotCornerDetail")
          lit: center.hotCorner
          focused: center.focusId === "hotCorner"
          ink: center.ink
          accent: center.accent
          onHovered: center.focusId = "hotCorner"
          onActivated: center.hotCornerRequested(!center.hotCorner)
        }
        PlainText {
          text: strings.t("settings.layout")
          color: center.ink
          opacity: 0.65
          font.pixelSize: Style.font.caption * center.typeScale
          font.bold: true
        }
        RowLayout {
          width: parent.width
          spacing: Style.space(8)
          Tile {
            Layout.fillWidth: true
            focusKey: "grid"
            glyph: "\u{F0570}"
            label: strings.t("settings.grid")
            detail: strings.t("settings.gridDetail")
            lit: center.layoutMode === "grid"
            focused: center.focusId === "grid"
            ink: center.ink
            accent: center.accent
            onHovered: center.focusId = "grid"
            onActivated: center.layoutRequested("grid")
          }
          Tile {
            Layout.fillWidth: true
            focusKey: "stack"
            glyph: "\u{F0279}"
            label: strings.t("settings.stack")
            detail: strings.t("settings.stackDetail")
            lit: center.layoutMode === "stack"
            focused: center.focusId === "stack"
            ink: center.ink
            accent: center.accent
            onHovered: center.focusId = "stack"
            onActivated: center.layoutRequested("stack")
          }
        }
        PlainText {
          width: parent.width
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          text: strings.t("settings.dragDetail")
          color: center.ink
          opacity: 0.7
          font.pixelSize: Style.font.caption * center.typeScale
        }
        PlainText {
          text: strings.t("settings.textSize")
          color: center.ink
          opacity: 0.65
          font.pixelSize: Style.font.caption * center.typeScale
          font.bold: true
        }
        RowLayout {
          width: parent.width
          spacing: Style.space(8)
          Tile {
            Layout.fillWidth: true
            pill: true
            focusKey: "text:small"
            glyph: "\u{F027F}"
            label: strings.t("settings.size.small")
            lit: center.textSize === "small"
            focused: center.focusId === "text:small"
            ink: center.ink
            accent: center.accent
            onHovered: center.focusId = "text:small"
            onActivated: center.textSizeRequested("small")
          }
          Tile {
            Layout.fillWidth: true
            pill: true
            focusKey: "text:medium"
            glyph: "\u{F027F}"
            label: strings.t("settings.size.medium")
            lit: center.textSize === "medium"
            focused: center.focusId === "text:medium"
            ink: center.ink
            accent: center.accent
            onHovered: center.focusId = "text:medium"
            onActivated: center.textSizeRequested("medium")
          }
          Tile {
            Layout.fillWidth: true
            pill: true
            focusKey: "text:large"
            glyph: "\u{F027F}"
            label: strings.t("settings.size.large")
            lit: center.textSize === "large"
            focused: center.focusId === "text:large"
            ink: center.ink
            accent: center.accent
            onHovered: center.focusId = "text:large"
            onActivated: center.textSizeRequested("large")
          }
        }
        PlainText {
          text: strings.t("settings.boxSize")
          color: center.ink
          opacity: 0.65
          font.pixelSize: Style.font.caption * center.typeScale
          font.bold: true
        }
        RowLayout {
          width: parent.width
          spacing: Style.space(8)
          Tile {
            Layout.fillWidth: true
            pill: true
            focusKey: "box:small"
            glyph: "\u{F0E5F}"
            label: strings.t("settings.size.small")
            lit: center.boxSize === "small"
            focused: center.focusId === "box:small"
            ink: center.ink
            accent: center.accent
            onHovered: center.focusId = "box:small"
            onActivated: center.boxSizeRequested("small")
          }
          Tile {
            Layout.fillWidth: true
            pill: true
            focusKey: "box:medium"
            glyph: "\u{F0E5F}"
            label: strings.t("settings.size.medium")
            lit: center.boxSize === "medium"
            focused: center.focusId === "box:medium"
            ink: center.ink
            accent: center.accent
            onHovered: center.focusId = "box:medium"
            onActivated: center.boxSizeRequested("medium")
          }
          Tile {
            Layout.fillWidth: true
            pill: true
            focusKey: "box:large"
            glyph: "\u{F0E5F}"
            label: strings.t("settings.size.large")
            lit: center.boxSize === "large"
            focused: center.focusId === "box:large"
            ink: center.ink
            accent: center.accent
            onHovered: center.focusId = "box:large"
            onActivated: center.boxSizeRequested("large")
          }
        }
        SliderPill {
          width: parent.width
          focusKey: "glass"
          glyph: "\u{F05CC}"
          caption: strings.t("settings.transparency")
          valueText: strings.t("settings.percent").arg(Commons.I18n.formatNumber(center.shownTransparency))
          fraction: center.shownTransparency / 100
          focused: center.focusId === "glass"
          ink: center.ink
          accent: center.accent
          onHovered: center.focusId = "glass"
          onChanged: function(fraction) { center.previewTransparency(fraction) }
          onCommitted: function(fraction) { center.commitTransparency(fraction) }
        }
        PlainText {
          width: parent.width
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          text: strings.t("settings.glassDetail")
          color: center.ink
          opacity: 0.7
          font.pixelSize: Style.font.caption * center.typeScale
        }
        PlainText {
          width: parent.width
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          text: strings.t("settings.clockNote")
          color: center.ink
          opacity: 0.7
          font.pixelSize: Style.font.caption * center.typeScale
        }
        PlainText {
          width: parent.width
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          visible: center.moveFailed
          text: strings.t("settings.moveFailed")
          color: Commons.Color.urgent
          font.pixelSize: Style.font.caption * center.typeScale
        }
      }

      Column {
        id: themePage
        width: parent.width
        spacing: Style.space(8)
        opacity: center.page === "theme" ? 1 : 0
        enabled: center.page === "theme"
        z: center.page === "theme" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

        Tile {
          width: parent.width
          pill: true
          focusKey: "back"
          glyph: Commons.I18n.rightToLeft ? "\u{F0142}" : "\u{F0141}"
          label: strings.t("settings.back")
          focused: center.focusId === "back"
          ink: center.ink
          accent: center.accent
          onHovered: center.focusId = "back"
          onActivated: center.pageRequested("home")
        }
        PlainText {
          text: strings.t("theme")
          color: center.ink
          font.bold: true
        }
        PlainText {
          width: parent.width
          visible: center.themesLoaded && center.themes.length === 0
          text: strings.t("theme.empty")
          color: center.ink
          opacity: 0.7
          font.pixelSize: Style.font.caption * center.typeScale
        }
        Repeater {
          model: center.themes
          delegate: Tile {
            required property var modelData
            required property int index
            width: parent.width
            pill: true
            focusKey: "choice:" + index
            glyph: "\u{F03D8}"
            label: modelData.label
            lit: !!modelData.current
            focused: center.focusId === ("choice:" + index)
            ink: center.ink
            accent: center.accent
            onHovered: center.focusId = "choice:" + index
            onActivated: center.applyTheme(modelData.label)
          }
        }
      }

      Column {
        id: wallpaperPage
        width: parent.width
        spacing: Style.space(8)
        opacity: center.page === "wallpaper" ? 1 : 0
        enabled: center.page === "wallpaper"
        z: center.page === "wallpaper" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

        Tile {
          width: parent.width
          pill: true
          focusKey: "back"
          glyph: Commons.I18n.rightToLeft ? "\u{F0142}" : "\u{F0141}"
          label: strings.t("settings.back")
          focused: center.focusId === "back"
          ink: center.ink
          accent: center.accent
          onHovered: center.focusId = "back"
          onActivated: center.pageRequested("home")
        }
        PlainText {
          text: strings.t("wallpaper")
          color: center.ink
          font.bold: true
        }
        Tile {
          width: parent.width
          pill: true
          focusKey: "choice:0"
          glyph: "\u{F0142}"
          label: strings.t("wallpaper.next")
          focused: center.focusId === "choice:0"
          ink: center.ink
          accent: center.accent
          onHovered: center.focusId = "choice:0"
          onActivated: center.nextWallpaper()
        }
        PlainText {
          width: parent.width
          visible: center.wallpapersLoaded && center.wallpapers.length === 0
          text: strings.t("wallpaper.empty")
          color: center.ink
          opacity: 0.7
          font.pixelSize: Style.font.caption * center.typeScale
        }
        Repeater {
          model: center.wallpapers
          delegate: Tile {
            required property var modelData
            required property int index
            width: parent.width
            pill: true
            focusKey: "choice:" + (index + 1)
            glyph: "\u{F0E09}"
            label: modelData.label
            focused: center.focusId === ("choice:" + (index + 1))
            ink: center.ink
            accent: center.accent
            onHovered: center.focusId = "choice:" + (index + 1)
            onActivated: center.applyWallpaper(modelData.path)
          }
        }
      }

      Column {
        id: audioPage
        width: parent.width
        spacing: Style.space(8)
        opacity: center.page === "audio" ? 1 : 0
        enabled: center.page === "audio"
        z: center.page === "audio" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

        Tile {
          width: parent.width
          pill: true
          focusKey: "back"
          glyph: Commons.I18n.rightToLeft ? "\u{F0142}" : "\u{F0141}"
          label: strings.t("settings.back")
          focused: center.focusId === "back"
          ink: center.ink
          accent: center.accent
          onHovered: center.focusId = "back"
          onActivated: center.pageRequested("home")
        }
        PlainText {
          text: strings.t("audio")
          color: center.ink
          font.bold: true
        }
        PlainText {
          width: parent.width
          visible: center.audioOutputs.length === 0
          text: strings.t("audio.empty")
          color: center.ink
          opacity: 0.7
          font.pixelSize: Style.font.caption * center.typeScale
        }
        Repeater {
          model: center.audioOutputs
          delegate: Tile {
            required property var modelData
            required property int index
            width: parent.width
            pill: true
            focusKey: "choice:" + index
            glyph: "\u{F04C3}"
            label: modelData.label
            detail: modelData.current ? strings.t("audio.current") : ""
            lit: !!modelData.current
            focused: center.focusId === ("choice:" + index)
            ink: center.ink
            accent: center.accent
            onHovered: center.focusId = "choice:" + index
            onActivated: center.setOutput(modelData.name)
          }
        }
      }

      Column {
        id: wifiPage
        width: parent.width
        spacing: Style.space(8)
        opacity: center.page === "wifi" ? 1 : 0
        enabled: center.page === "wifi"
        z: center.page === "wifi" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

        Tile {
          width: parent.width
          pill: true
          focusKey: "back"
          glyph: Commons.I18n.rightToLeft ? "\u{F0142}" : "\u{F0141}"
          label: strings.t("settings.back")
          focused: center.focusId === "back"
          ink: center.ink
          accent: center.accent
          onHovered: center.focusId = "back"
          onActivated: center.pageRequested("home")
        }
        PlainText {
          text: strings.t("wifi")
          color: center.ink
          font.bold: true
        }
        Tile {
          width: parent.width
          pill: true
          focusKey: "radio"
          glyph: center.wifiOn ? "\u{F05A9}" : "\u{F05AA}"
          label: strings.t("wifi")
          detail: !center.wifiAvailable ? strings.t("unavailable") : (center.wifiOn ? strings.t("on") : strings.t("off"))
          lit: center.wifiOn
          available: center.wifiAvailable
          focused: center.focusId === "radio"
          ink: center.ink
          accent: center.accent
          onHovered: center.focusId = "radio"
          onActivated: center.toggleWifi()
        }
        PlainText {
          width: parent.width
          wrapMode: Text.WordWrap
          visible: !center.wifiAvailable
          text: strings.t("wifi.unavailable")
          color: center.ink
          opacity: 0.7
          font.pixelSize: Style.font.caption * center.typeScale
        }
        PlainText {
          width: parent.width
          wrapMode: Text.WordWrap
          visible: center.wifiAvailable && !center.wifiOn
          text: strings.t("wifi.off")
          color: center.ink
          opacity: 0.7
          font.pixelSize: Style.font.caption * center.typeScale
        }
        PlainText {
          width: parent.width
          wrapMode: Text.WordWrap
          visible: center.wifiOn && center.wifiNetworks.length === 0 && center.passwordSsid === ""
          text: strings.t("wifi.empty")
          color: center.ink
          opacity: 0.7
          font.pixelSize: Style.font.caption * center.typeScale
        }

        Column {
          id: passwordPrompt
          width: parent.width
          spacing: Style.space(8)
          visible: center.passwordSsid !== ""
          onVisibleChanged: {
            if (visible) {
              Qt.callLater(function() {
                if (center.passwordEnterprise) wifiIdentity.forceActiveFocus()
                else wifiSecret.forceActiveFocus()
              })
            } else if ((wifiSecret && wifiSecret.activeFocus) || (wifiIdentity && wifiIdentity.activeFocus)) {
              center.forceActiveFocus()
            }
          }

          PlainText {
            width: parent.width
            wrapMode: Text.WordWrap
            text: strings.t("wifi.passwordFor").arg(String(center.passwordSsid).replace(/%/g, "%%"))
            color: center.ink
            font.pixelSize: Style.font.body * center.typeScale
          }
          PlainText {
            width: parent.width
            visible: center.wifiError === center.passwordSsid && center.passwordSsid !== ""
            text: strings.t("wifi.failed")
            color: Commons.Color.urgent
            font.pixelSize: Style.font.caption * center.typeScale
          }
          TextField {
            id: wifiIdentity
            width: parent.width
            visible: center.passwordEnterprise
            placeholderText: strings.t("wifi.identity")
            font.family: Style.font.family
            font.pixelSize: Style.font.body * center.typeScale
            foreground: center.ink
            onAccepted: wifiSecret.forceActiveFocus()
            Keys.onEscapePressed: function(event) {
              center.closePassword()
              event.accepted = true
            }
          }
          TextField {
            id: wifiSecret
            width: parent.width
            password: true
            placeholderText: strings.t("wifi.passphrase")
            font.family: Style.font.family
            font.pixelSize: Style.font.body * center.typeScale
            foreground: center.ink
            onAccepted: center.submitPassword()
            Keys.onEscapePressed: function(event) {
              center.closePassword()
              event.accepted = true
            }
          }
          Tile {
            width: parent.width
            pill: true
            glyph: "\u{F05A9}"
            label: strings.t("wifi.connect")
            ink: center.ink
            accent: center.accent
            onActivated: center.submitPassword()
          }
          Tile {
            width: parent.width
            pill: true
            glyph: Commons.I18n.rightToLeft ? "\u{F0142}" : "\u{F0141}"
            label: strings.t("wifi.cancel")
            ink: center.ink
            accent: center.accent
            onActivated: center.closePassword()
          }
        }

        Repeater {
          model: center.wifiNetworks
          delegate: Column {
            required property var modelData
            required property int index
            width: parent.width
            spacing: Style.space(8)

            PlainText {
              width: parent.width
              visible: center.wifiHeading(index) !== ""
              text: center.wifiHeading(index)
              color: center.ink
              opacity: 0.65
              font.pixelSize: Style.font.caption * center.typeScale
            }
            Tile {
              width: parent.width
              pill: true
              focusKey: "choice:" + index
              glyph: "\u{F05A9}"
              label: modelData.ssid
              detail: center.wifiRowDetail(modelData)
              lit: !!modelData.connected
              focused: center.focusId === ("choice:" + index)
              ink: center.ink
              accent: center.accent
              onHovered: center.focusId = "choice:" + index
              onActivated: center.activateWifi(index)
            }
          }
        }
        PlainText {
          width: parent.width
          wrapMode: Text.WordWrap
          visible: center.wifiNetworks.length > 0
          text: strings.t("wifi.forgetHint")
          color: center.ink
          opacity: 0.65
          font.pixelSize: Style.font.caption * center.typeScale
        }
      }

      Column {
        id: bluetoothPage
        width: parent.width
        spacing: Style.space(8)
        opacity: center.page === "bluetooth" ? 1 : 0
        enabled: center.page === "bluetooth"
        z: center.page === "bluetooth" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

        Tile {
          width: parent.width
          pill: true
          focusKey: "back"
          glyph: Commons.I18n.rightToLeft ? "\u{F0142}" : "\u{F0141}"
          label: strings.t("settings.back")
          focused: center.focusId === "back"
          ink: center.ink
          accent: center.accent
          onHovered: center.focusId = "back"
          onActivated: center.pageRequested("home")
        }
        PlainText {
          text: strings.t("bluetooth")
          color: center.ink
          font.bold: true
        }
        Tile {
          width: parent.width
          pill: true
          focusKey: "radio"
          glyph: center.bluetoothOn ? "\u{F00AF}" : "\u{F00B2}"
          label: strings.t("bluetooth")
          detail: !center.bluetoothAvailable ? strings.t("unavailable") : (center.bluetoothOn ? strings.t("on") : strings.t("off"))
          lit: center.bluetoothOn
          available: center.bluetoothAvailable
          focused: center.focusId === "radio"
          ink: center.ink
          accent: center.accent
          onHovered: center.focusId = "radio"
          onActivated: center.toggleBluetooth()
        }
        PlainText {
          width: parent.width
          wrapMode: Text.WordWrap
          visible: !center.bluetoothAvailable
          text: strings.t("bluetooth.unavailable")
          color: center.ink
          opacity: 0.7
          font.pixelSize: Style.font.caption * center.typeScale
        }
        PlainText {
          width: parent.width
          wrapMode: Text.WordWrap
          visible: center.bluetoothAvailable && !center.bluetoothOn && center.bluetoothDevices.length === 0
          text: strings.t("bluetooth.off")
          color: center.ink
          opacity: 0.7
          font.pixelSize: Style.font.caption * center.typeScale
        }
        PlainText {
          width: parent.width
          wrapMode: Text.WordWrap
          visible: center.bluetoothOn && center.bluetoothDevices.length === 0
          text: strings.t("bluetooth.empty")
          color: center.ink
          opacity: 0.7
          font.pixelSize: Style.font.caption * center.typeScale
        }
        Repeater {
          model: center.bluetoothDevices
          delegate: Column {
            required property var modelData
            required property int index
            width: parent.width
            spacing: Style.space(8)

            PlainText {
              width: parent.width
              visible: center.bluetoothHeading(index) !== ""
              text: center.bluetoothHeading(index)
              color: center.ink
              opacity: 0.65
              font.pixelSize: Style.font.caption * center.typeScale
            }
            Tile {
              width: parent.width
              pill: true
              focusKey: "choice:" + index
              glyph: "\u{F00AF}"
              label: modelData.name
              detail: center.bluetoothRowDetail(modelData)
              lit: !!modelData.connected
              focused: center.focusId === ("choice:" + index)
              ink: center.ink
              accent: center.accent
              onHovered: center.focusId = "choice:" + index
              onActivated: center.activateBluetooth(index)
            }
          }
        }
        PlainText {
          width: parent.width
          wrapMode: Text.WordWrap
          visible: center.bluetoothDevices.length > 0
          text: strings.t("bluetooth.forgetHint")
          color: center.ink
          opacity: 0.65
          font.pixelSize: Style.font.caption * center.typeScale
        }
      }

      Column {
        id: batteryPage
        width: parent.width
        spacing: Style.space(8)
        opacity: center.page === "battery" ? 1 : 0
        enabled: center.page === "battery"
        z: center.page === "battery" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

        Tile {
          width: parent.width
          pill: true
          focusKey: "back"
          glyph: Commons.I18n.rightToLeft ? "\u{F0142}" : "\u{F0141}"
          label: strings.t("settings.back")
          focused: center.focusId === "back"
          ink: center.ink
          accent: center.accent
          onHovered: center.focusId = "back"
          onActivated: center.pageRequested("home")
        }
        PlainText {
          text: strings.t("battery")
          color: center.ink
          font.bold: true
        }
        PlainText {
          text: center.batteryPresent
            ? strings.t("battery.percent").arg(Commons.I18n.formatNumber(Math.round(center.batteryFraction * 100)))
            : strings.t("battery.none")
          color: center.ink
          font.pixelSize: Style.font.title * center.typeScale
          font.bold: true
        }
        PlainText {
          text: center.batteryModeLabel
          color: center.ink
          opacity: 0.75
        }
        PlainText {
          text: strings.t("battery.profiles")
          color: center.ink
          font.bold: true
        }
        PlainText {
          width: parent.width
          wrapMode: Text.WordWrap
          visible: center.profilesLoaded && center.powerProfiles.length === 0
          text: strings.t("battery.profiles.empty")
          color: center.ink
          opacity: 0.7
          font.pixelSize: Style.font.caption * center.typeScale
        }
        PlainText {
          width: parent.width
          wrapMode: Text.WordWrap
          visible: center.profileError
          text: strings.t("battery.profile.failed")
          color: Commons.Color.urgent
          font.pixelSize: Style.font.caption * center.typeScale
        }
        Repeater {
          model: center.powerProfiles
          delegate: Tile {
            required property var modelData
            required property int index
            width: parent.width
            pill: true
            focusKey: "choice:" + index
            glyph: center.profileGlyph(modelData.id)
            label: center.profileLabel(modelData.id)
            detail: modelData.active ? strings.t("battery.profile.current") : ""
            lit: !!modelData.active
            focused: center.focusId === ("choice:" + index)
            ink: center.ink
            accent: center.accent
            onHovered: center.focusId = "choice:" + index
            onActivated: center.setPowerProfile(index)
          }
        }
      }
    }
  }
}
