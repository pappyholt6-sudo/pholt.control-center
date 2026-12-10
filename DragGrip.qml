import QtQuick
import qs.Commons
import qs.Commons as Commons

// Dots on the reading-direction start edge. The control reveals them while
// the pointer is over it. Only this strip starts a reorder.
Item {
  id: grip

  property string moduleId: ""
  property color ink: Commons.Color.popups.text
  // True while the pointer is over the control, outside this strip.
  property bool cardHot: false

  z: 6
  width: Style.space(18)
  anchors.top: parent.top
  anchors.bottom: parent.bottom
  anchors.left: parent.left
  // Hidden grips must not sit on top of settings tiles and swallow their clicks.
  visible: moduleId !== ""
  enabled: moduleId !== ""

  readonly property Item panelRoot: {
    var node = parent
    var guard = 0
    while (node && guard < 30) {
      if (node.panelMetrics === true) return node
      node = node.parent
      guard++
    }
    return null
  }

  readonly property bool hot: cardHot || area.containsMouse || area.pressed
  property bool linger: false
  onHotChanged: {
    if (hot) {
      linger = true
      hideTimer.stop()
    } else if (linger) {
      hideTimer.restart()
    }
  }

  opacity: moduleId !== "" && linger ? 1 : 0
  Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }

  // Bridges the gap when the pointer crosses from one child to another.
  // A gesture delay, not an animation: Style.duration() is 0 when motion is off.
  Timer {
    id: hideTimer
    interval: 90
    onTriggered: grip.linger = false
  }

  MouseArea {
    id: area
    property real originX: 0
    property real originY: 0
    property bool lifting: false
    anchors.fill: parent
    hoverEnabled: true
    preventStealing: true
    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
    Accessible.name: strings.t("drag.handle")
    Accessible.role: Accessible.Button

    onPressed: function(mouse) {
      originX = mouse.x
      originY = mouse.y
      lifting = false
    }
    onPositionChanged: function(mouse) {
      if (!pressed || grip.moduleId === "") return
      var panel = grip.panelRoot
      if (!panel) return
      if (lifting) {
        if (panel.moveReorder) panel.moveReorder(area, mouse.x, mouse.y)
        return
      }
      var dx = mouse.x - originX
      var dy = mouse.y - originY
      // A few pixels so a click on the dots does not flash the ghost.
      if (dx * dx + dy * dy < 16) return
      if (!panel.beginReorder) return
      panel.beginReorder(grip.moduleId, area, mouse.x, mouse.y)
      lifting = panel.dragId === grip.moduleId
      if (lifting && panel.moveReorder) panel.moveReorder(area, mouse.x, mouse.y)
    }
    onReleased: function(mouse) {
      if (!lifting) return
      lifting = false
      var panel = grip.panelRoot
      if (panel && panel.endReorder) panel.endReorder(area, mouse.x, mouse.y)
    }
    onCanceled: {
      if (!lifting) return
      lifting = false
      var panel = grip.panelRoot
      if (panel && panel.cancelReorder) panel.cancelReorder()
    }

    Row {
      anchors.centerIn: parent
      spacing: Style.space(3)

      Repeater {
        model: 2
        delegate: Column {
          spacing: Style.space(3)
          Repeater {
            model: 3
            delegate: Rectangle {
              width: Style.space(4)
              height: width
              radius: width / 2
              color: grip.ink
              opacity: area.containsMouse || area.pressed ? 1 : 0.72
            }
          }
        }
      }
    }
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
}
