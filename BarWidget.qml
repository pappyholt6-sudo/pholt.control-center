import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Bar face for the control center. Corner mode is an icon at the end of the
// bar; island mode is the time, and choosing it parks the clock in the tray.
// Removing the island puts that clock back. The hot corner is a separate
// window and exists only while its setting is on.
BarWidget {
  id: root
  moduleName: "pholt.control-center"

  property bool opened: false
  property bool popoutSwitchClosing: false
  property string page: "home"
  property bool moveFailed: false
  property bool moving: false
  property string moveMode: ""
  property var movePlan: null
  property var moveSteps: []
  // Where the clock was before the island took its place. Kept here, not only
  // in settings, so removing the widget can still put the clock back after
  // its entry is gone.
  property var parkedClock: null
  property bool cornerOwns: false
  property string pendingMode: ""
  property date islandNow: new Date()
  // The host only reports a covering fullscreen window when the widget asks.
  readonly property bool acceptsUnderFullscreen: true
  readonly property bool sessionLocked: bar ? bar.sessionLocked === true : false

  readonly property string presentation: Model.presentationMode(setting("presentation", "corner"))
  readonly property bool hotCorner: Model.hotCornerOn(setting("hotCorner", "off"))
  // An empty modules string means the user hid every control. A missing
  // setting means the default set. setting() already turns null into the fallback.
  readonly property string modules: {
    var value = setting("modules", null)
    return value === null || value === undefined ? Model.defaultModules() : Model.modulesValue(value)
  }
  readonly property string layoutMode: Model.layoutMode(setting("layout", "grid"))
  readonly property string textSize: Model.textSize(setting("textSize", "medium"))
  readonly property string boxSize: Model.boxSize(setting("boxSize", "medium"))
  readonly property int transparency: Model.transparency(setting("transparency", 0))
  readonly property int blur: Model.blur(setting("blur", 0))
  readonly property bool showIslandClock: presentation === "island"
  readonly property bool stackIsland: vertical && showIslandClock
  readonly property string islandText: islandNow.toLocaleString(
    Qt.locale(Commons.I18n.formatLocale),
    stackIsland ? "ddd\nHH\nmm" : "ddd h:mm AP"
  )
  readonly property var islandLines: islandText.split("\n")
  readonly property var hostScreen: QsWindow.window ? QsWindow.window.screen : null
  // The bar facade given to a third-party widget has no popout card. Read the
  // panel's own rectangle, in this screen's coordinates, so the hot corner
  // can tell when the pointer is still on it.
  // Screen position of the clock pill, in the same space as the card. Used
  // only while the island is the hot-corner trigger.
  readonly property var islandRect: {
    if (!showIslandClock) return null
    var pos = panel.anchorScreenPos
    var screenW = hostScreen ? hostScreen.width : 0
    var screenH = hostScreen ? hostScreen.height : 0
    return Model.anchorRect(panel.barPos, pos.x, pos.y, panel.anchorW, panel.anchorH, screenW, screenH, panel.barThickness)
  }
  readonly property var openCard: {
    if (!opened || !panel.screen) return null
    var rect = panel.cardTarget
    if (!rect || rect.width <= 0 || rect.height <= 0) return null
    return {
      screen: String(panel.screen.name),
      x: rect.x,
      y: rect.y,
      width: rect.width,
      height: rect.height
    }
  }

  function open() {
    if (page === "") page = "home"
    opened = true
  }

  function close() {
    opened = false
    page = "home"
    cornerOwns = false
    if (cornerLoader.item) cornerLoader.item.cancel()
  }

  function toggle() {
    if (opened) close()
    else {
      page = "home"
      open()
    }
  }

  function closeForPopoutSwitch() {
    popoutSwitchClosing = true
    close()
    Qt.callLater(function() { popoutSwitchClosing = false })
  }

  function persist(patch) {
    var entry = Model.nextEntry(settings, moduleName, patch)
    settings = entry
    if (bar && bar.shell && typeof bar.shell.updateEntryInline === "function")
      bar.shell.updateEntryInline(moduleName, entry)
  }

  function layoutDocument() {
    return Model.layoutDocument(bar ? bar.layoutConfig : null)
  }

  function choosePresentation(mode) {
    if (mode !== "corner" && mode !== "island") return
    if (pendingMode !== "" || moving || mode === presentation) return
    moveFailed = false
    var config = layoutDocument()
    if (!config) {
      moveFailed = true
      return
    }
    applyLayout(mode, config)
  }

  function taggedMoves(moves, persistFrom) {
    var steps = []
    for (var i = 0; i < moves.length; i++) {
      var move = moves[i]
      steps.push({
        id: move.id,
        section: move.section,
        index: move.index === undefined ? null : move.index,
        persistOnFail: i >= persistFrom
      })
    }
    return steps
  }

  function applyLayout(mode, config) {
    if (mode !== "corner" && mode !== "island") return
    moving = true
    moveMode = mode
    if (mode === "island") {
      movePlan = Model.islandPlan(config, moduleName)
      // The clock move can fail after this widget has already taken the center.
      moveSteps = taggedMoves(movePlan.moves, 1)
    } else {
      var park = Model.clockPark(setting("clockPark", null))
      movePlan = park
      // Restoring the clock has to succeed. Putting this widget back still
      // records corner mode when that second move fails.
      moveSteps = taggedMoves(Model.cornerPlan(moduleName, park), park ? 1 : 0)
    }
    pumpMoves()
  }

  function finishMoves(failed, save) {
    var mode = moveMode
    var plan = movePlan
    moving = false
    moveMode = ""
    movePlan = null
    moveSteps = []
    if (failed) moveFailed = true
    if (!save) return
    if (mode === "island") {
      var park = Model.clockPark(plan ? plan.park : null)
      if (park) parkedClock = park
      persist({ presentation: "island", clockPark: plan ? plan.park : null })
    } else if (mode === "corner") {
      parkedClock = null
      persist({ presentation: "corner", clockPark: null })
    }
  }

  function noteParkedClock() {
    if (presentation !== "island") return
    var park = Model.clockPark(setting("clockPark", null))
    if (park) parkedClock = park
  }

  function scriptPath(name) {
    var text = String(Qt.resolvedUrl("bin/" + name))
    if (text.indexOf("file://") === 0) text = text.slice(7)
    return text
  }

  function restoreClock() {
    var park = parkedClock
    if (!park || !Model.claimClockRestore(Date.now())) return
    var cmd = Model.clockRestoreCommand(park, scriptPath("restore-clock"))
    if (cmd) Quickshell.execDetached(cmd)
  }

  function pumpMoves() {
    if (moveProc.running) return
    if (!moveSteps || moveSteps.length === 0) {
      finishMoves(false, true)
      return
    }
    var step = moveSteps[0]
    var cmd = Model.moveCommand(step.id, step.section, step.index, moduleName)
    if (!cmd) {
      finishMoves(true, !!step.persistOnFail)
      return
    }
    moveProc.stepPersistOnFail = !!step.persistOnFail
    moveSteps = moveSteps.slice(1)
    moveProc.command = cmd
    moveProc.running = true
  }

  function setHotCorner(enabled) {
    persist({ hotCorner: enabled ? "on" : "off" })
  }

  function setModules(value) {
    var next = value === null || value === undefined ? Model.defaultModules() : Model.modulesValue(value)
    persist({ modules: next })
  }

  function setLayout(mode) {
    if (mode !== "grid" && mode !== "stack") return
    persist({ layout: mode })
  }

  function setTextSize(value) {
    var next = Model.textSize(value)
    if (next === textSize) return
    persist({ textSize: next })
  }

  function setBoxSize(value) {
    var next = Model.boxSize(value)
    if (next === boxSize) return
    persist({ boxSize: next })
  }

  function setTransparency(value) {
    var next = Model.transparency(value)
    if (next === transparency) return
    persist({ transparency: next })
  }

  function setBlur(value) {
    var next = Model.blur(value)
    if (next === blur) return
    persist({ blur: next })
  }

  function openFromCorner() {
    cornerOwns = true
    page = "home"
    open()
  }

  function closeFromCorner() {
    if (!cornerOwns) return
    close()
  }

  Component.onCompleted: noteParkedClock()
  onSettingsChanged: noteParkedClock()
  Component.onDestruction: restoreClock()

  onPresentationChanged: if (cornerOwns) {
    cornerOwns = false
    if (cornerLoader.item) cornerLoader.item.cancel()
  }
  onHotCornerChanged: if (!hotCorner && cornerOwns) close()
  onUnderFullscreenChanged: if (underFullscreen) close()
  onSessionLockedChanged: if (sessionLocked) close()

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight
  fixedEdge: presentation === "island" ? "center" : "end"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Timer {
    interval: Model.millisUntilNextMinute(root.islandNow)
    repeat: true
    running: root.showIslandClock && !root.underFullscreen
      && !(root.bar && (root.bar.barHidden || root.bar.sessionLocked))
    onTriggered: {
      root.islandNow = new Date()
      interval = Model.millisUntilNextMinute(root.islandNow)
    }
    onRunningChanged: if (running) {
      root.islandNow = new Date()
      interval = Model.millisUntilNextMinute(root.islandNow)
    }
  }

  Process {
    id: moveProc
    property bool stepPersistOnFail: false
    onExited: function(code) {
      if (code !== 0) root.finishMoves(true, stepPersistOnFail)
      else root.pumpMoves()
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.stackIsland ? "" : (root.showIslandClock ? root.islandText : "\u{F062E}")
    labelVisible: !root.stackIsland
    hasVisualContent: root.stackIsland ? root.islandLines.length > 0 : text !== ""
    fixedHeight: root.stackIsland ? root.islandLines.length * Style.bar.iconSlot : -1
    tooltipText: strings.t("tooltip")
    active: root.opened
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.page = "settings"
        root.opened = true
      } else if (root.cornerOwns && root.showIslandClock) {
        // Hover already opened the panel. A click on the clock would close
        // it and the hover would open it again.
      } else {
        root.toggle()
      }
    }

    Column {
      visible: root.stackIsland
      anchors.fill: parent

      Repeater {
        model: root.islandLines

        OpticalGlyph {
          required property string modelData
          width: button.width
          height: Style.bar.iconSlot
          text: modelData
          fontFamily: button.fontFamily
          fontSize: button.fontSize
          color: button.foreground
        }
      }
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(372))
    contentHeight: panel.fittedContentHeight(
      panel.loadedContent ? panel.loadedContent.preferredHeight : Style.space(360),
      Style.space(900)
    )

    content: Center {
      panelOpen: root.opened
      page: root.page
      presentation: root.presentation
      hotCorner: root.hotCorner
      moveFailed: root.moveFailed
      modules: root.modules
      layoutMode: root.layoutMode
      textSize: root.textSize
      boxSize: root.boxSize
      screenHeight: root.hostScreen ? root.hostScreen.height : 0
      hostScreen: root.hostScreen
      transparency: root.transparency
      blur: root.blur
      onPageRequested: function(next) { root.page = next }
      onPresentationRequested: function(mode) { root.choosePresentation(mode) }
      onHotCornerRequested: function(enabled) { root.setHotCorner(enabled) }
      onModulesRequested: function(value) { root.setModules(value) }
      onLayoutRequested: function(mode) { root.setLayout(mode) }
      onTextSizeRequested: function(value) { root.setTextSize(value) }
      onBoxSizeRequested: function(value) { root.setBoxSize(value) }
      onTransparencyRequested: function(value) { root.setTransparency(value) }
      onBlurRequested: function(value) { root.setBlur(value) }
      onCloseRequested: root.close()
    }
  }

  Loader {
    id: cornerLoader
    active: root.hotCorner && root.hostScreen !== null && !root.underFullscreen && !root.sessionLocked
    source: "HotCorner.qml"
    onLoaded: {
      item.mode = Qt.binding(function() { return root.showIslandClock ? "island" : "corner" })
      item.hostScreen = Qt.binding(function() { return root.hostScreen })
      item.card = Qt.binding(function() { return root.openCard })
      item.anchor = Qt.binding(function() { return root.islandRect })
      item.anchorHovered = Qt.binding(function() { return root.showIslandClock && button.tooltipHovered })
      item.panelOpen = Qt.binding(function() { return root.opened && !root.cornerOwns })
      item.openRequested.connect(root.openFromCorner)
      item.closeRequested.connect(root.closeFromCorner)
    }
  }

  Commons.ShellIpc {
    target: "pholt.control-center"
    function open(): void { root.page = "home"; root.open() }
    function close(): void { root.close() }
    function show(): void { root.page = "home"; root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
  }
}
