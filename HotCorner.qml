import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// One screen's open gesture. Corner mode is a top-right overlay whose input
// mask is only the corner, so it does not take clicks meant for the bar icon.
// Island mode has no overlay: hovering the clock starts the same session.
// Leaving both the trigger and the card closes the panel. The pointer is
// polled because the open card covers the trigger and steals hover.
Item {
  id: root

  property string mode: "corner"
  property var hostScreen: null
  property var card: null
  property var anchor: null
  property bool panelOpen: false
  property bool anchorHovered: false

  signal openRequested()
  signal closeRequested()

  readonly property int zoneSize: Style.space(8)
  readonly property int bloomSize: Style.space(120)
  readonly property color glowColor: Commons.Color.accent
  readonly property real holdSlop: 4

  property bool primed: false
  property bool anchorPrimed: false
  property bool zoneHovered: false
  property bool pushed: false
  property bool session: false
  property bool over: false
  property bool sawCard: false
  property int misses: 0
  property bool haveHold: false
  property real heldX: 0
  property real heldY: 0

  function cancel() {
    session = false
    pushed = false
    watchTimer.stop()
    leaveTimer.stop()
    pushTimer.stop()
    haveHold = false
    over = false
  }

  onModeChanged: {
    cancel()
    if (mode === "island") anchorPrimed = !anchorHovered
    else primed = !zoneHovered
  }

  onSessionChanged: {
    if (session) {
      sawCard = false
      misses = 0
      haveHold = false
      over = true
      watchTimer.start()
    } else {
      watchTimer.stop()
      leaveTimer.stop()
      haveHold = false
      over = false
    }
  }

  onAnchorHoveredChanged: noteAnchor(anchorHovered)

  function noteAnchor(inside) {
    if (mode !== "island") return
    if (!inside) {
      anchorPrimed = true
      pushTimer.stop()
      return
    }
    if (!anchorPrimed) return
    over = true
    leaveTimer.stop()
    if (!session) pushTimer.restart()
  }

  function noteCorner(inside) {
    zoneHovered = inside
    if (mode !== "corner") return
    if (!inside) {
      primed = true
      pushTimer.stop()
      // The open panel covers this corner, so the hover leaves even while
      // the pointer is still there. The cursor poll owns the glow then.
      if (!session) pushed = false
      return
    }
    if (!primed) return
    pushed = true
    over = true
    leaveTimer.stop()
    if (!session) pushTimer.restart()
  }

  function fire() {
    if (session || panelOpen) return
    if (mode === "island") {
      if (!anchorHovered) return
    } else if (!zoneHovered) return
    session = true
    openRequested()
  }

  function localPoint(gx, gy) {
    var monitor = Hyprland.monitorFor(hostScreen)
    var ox = monitor ? Number(monitor.x) || 0 : 0
    var oy = monitor ? Number(monitor.y) || 0 : 0
    return Qt.point(gx - ox, gy - oy)
  }

  function readCursor(text) {
    if (!session) return
    var gx = NaN
    var gy = NaN
    try {
      var pos = JSON.parse(text)
      gx = Number(pos.x)
      gy = Number(pos.y)
    } catch (error) {
      return
    }
    if (!isFinite(gx) || !isFinite(gy)) return
    var local = localPoint(gx, gy)
    var screenWidth = hostScreen ? hostScreen.width : 0
    var sameScreen = card && hostScreen && String(card.screen) === String(hostScreen.name)
    var onRegion = false
    var inCorner = false
    if (mode === "island") {
      onRegion = Model.pointerOverLink(local.x, local.y, anchor, sameScreen ? card : null, Style.space(12))
    } else {
      inCorner = Model.pointerInCorner(local.x, local.y, screenWidth, zoneSize)
      onRegion = sameScreen && Model.pointerOverCard(local.x, local.y, card, screenWidth, zoneSize, Style.space(12))
    }
    if (sameScreen) sawCard = true
    if (mode === "corner") {
      if (inCorner) pushed = true
      else if (!zoneHovered) pushed = false
    }
    // A click inside the panel can shrink the card out from under a pointer
    // that never moved. That is not a leave. Hold until the pointer moves.
    var staying = haveHold && sawCard && Model.pointerHeld(local.x, local.y, heldX, heldY, holdSlop)
    over = (mode === "corner" && (zoneHovered || inCorner)) || onRegion || staying
    if (onRegion || inCorner || (mode === "corner" && zoneHovered)) {
      heldX = local.x
      heldY = local.y
      haveHold = true
    }
    if (over) {
      misses = 0
      leaveTimer.stop()
      return
    }
    if (!sawCard) {
      misses++
      if (misses < 10) return
    }
    if (!leaveTimer.running) leaveTimer.restart()
  }

  function dismiss() {
    if (!session || over || (mode === "corner" && zoneHovered)) return
    session = false
    closeRequested()
  }

  Timer {
    id: pushTimer
    interval: 70
    onTriggered: root.fire()
  }

  Timer {
    id: watchTimer
    interval: 50
    repeat: true
    onTriggered: if (!cursorProbe.running) cursorProbe.running = true
  }

  Timer {
    id: leaveTimer
    interval: 140
    onTriggered: root.dismiss()
  }

  Process {
    id: cursorProbe
    command: ["hyprctl", "cursorpos", "-j"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.readCursor(text)
    }
  }

  Loader {
    id: cornerWindow
    active: root.mode === "corner" && root.hostScreen !== null
    onActiveChanged: if (!active) root.zoneHovered = false
    sourceComponent: Component {
      PanelWindow {
        id: corner
        screen: root.hostScreen
        color: "transparent"
        surfaceFormat.opaque: false
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0

        WlrLayershell.namespace: "pholt-control-center-corner"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        anchors.top: true
        anchors.right: true
        implicitWidth: root.bloomSize
        implicitHeight: root.bloomSize
        mask: Region { item: zone }

        Canvas {
          id: bloom
          anchors.fill: parent
          antialiasing: true
          opacity: root.pushed ? 1 : 0

          property color paintColor: root.glowColor
          onPaintColorChanged: requestPaint()
          onWidthChanged: requestPaint()
          onHeightChanged: requestPaint()

          Behavior on opacity {
            NumberAnimation {
              duration: Style.duration(root.pushed ? 180 : 120)
              easing.type: Easing.Bezier
              easing.bezierCurve: Style.easeOut
            }
          }

          onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            if (width <= 0 || height <= 0) return
            var c = paintColor
            var core = Util.mix(c, "#ffffff", 0.62)
            var g = ctx.createRadialGradient(width, 0, 0, width, 0, Math.max(width, height))
            g.addColorStop(0, Util.alpha(core, 0.42))
            g.addColorStop(0.28, Util.alpha(c, 0.16))
            g.addColorStop(1, Util.alpha(c, 0))
            ctx.fillStyle = g
            ctx.fillRect(0, 0, width, height)
          }
        }

        MouseArea {
          id: zone
          anchors.top: parent.top
          anchors.right: parent.right
          width: root.zoneSize
          height: root.zoneSize
          hoverEnabled: true
          onContainsMouseChanged: root.noteCorner(containsMouse)
        }

        Component.onCompleted: Qt.callLater(function() { root.primed = !zone.containsMouse })
      }
    }
  }

  Component.onCompleted: Qt.callLater(function() {
    if (root.mode === "island") root.anchorPrimed = !root.anchorHovered
  })
}
