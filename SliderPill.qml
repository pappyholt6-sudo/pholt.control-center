import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

Item {
  id: root

  property string glyph: ""
  property string caption: ""
  property string valueText: ""
  property real fraction: 0
  property bool available: true
  property bool focused: false
  property bool dimmed: false
  property string focusKey: ""
  property string moduleId: ""
  property color ink: Commons.Color.popups.text
  property color accent: Commons.Color.accent

  signal changed(real fraction)
  signal committed(real fraction)
  signal iconActivated()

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
  readonly property real typeScale: panelRoot ? panelRoot.typeScale : 1
  readonly property real boxScale: panelRoot ? panelRoot.boxScale : 1
  readonly property real washAlpha: panelRoot ? panelRoot.washAlpha : 0.10

  implicitHeight: Style.space(48) * boxScale
  Accessible.name: caption
  Accessible.description: valueText
  Accessible.role: Accessible.Slider

  Rectangle {
    id: face
    anchors.fill: parent
    radius: height / 2
    color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, root.available ? root.washAlpha : root.washAlpha * 0.55)
    border.width: root.focused ? Math.max(1, Style.space(1)) : 0
    border.color: root.accent
    clip: true

    Rectangle {
      width: Math.max(height, face.width * Math.max(0, Math.min(1, root.fraction)))
      height: parent.height
      radius: height / 2
      visible: root.available && !root.dimmed
      color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.85)
      Behavior on width {
        NumberAnimation { duration: Style.duration(area.pressed ? 0 : 120); easing.type: Easing.OutCubic }
      }
    }

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: Style.space(root.moduleId !== "" ? 20 : 6)
      anchors.rightMargin: Style.space(14)
      spacing: Style.space(8)

      Rectangle {
        Layout.alignment: Qt.AlignVCenter
        Layout.preferredWidth: Style.space(36) * root.boxScale
        Layout.preferredHeight: Style.space(36) * root.boxScale
        radius: height / 2
        color: iconArea.containsMouse && root.available
          ? Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.14)
          : "transparent"

        PlainText {
          anchors.centerIn: parent
          text: root.glyph
          color: root.ink
          font.pixelSize: Style.font.icon * root.typeScale
        }

        MouseArea {
          id: iconArea
          anchors.fill: parent
          enabled: root.available || root.moduleId !== ""
          hoverEnabled: true
          onClicked: if (root.available) root.iconActivated()
        }
      }

      PlainText {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
        text: root.caption
        font.bold: true
        color: root.ink
      }

      PlainText {
        id: valueLabel
        Layout.alignment: Qt.AlignVCenter
        text: root.valueText
        color: root.ink
        opacity: 0.75
        font.pixelSize: Style.font.bodySmall * root.typeScale
      }
    }
  }

  MouseArea {
    id: area
    anchors.fill: parent
    anchors.leftMargin: Style.space(root.moduleId !== "" ? 20 : 6) + Style.space(36) * root.boxScale + Style.space(6)
    enabled: root.available || root.moduleId !== ""
    hoverEnabled: true
    preventStealing: true
    onPressed: function(mouse) { if (root.available) scrub(mouse.x) }
    onPositionChanged: function(mouse) { if (pressed && root.available) scrub(mouse.x) }
    onReleased: function(mouse) { if (root.available) root.committed(Model.fractionAt(mouse.x, width)) }
    onCanceled: if (root.available) root.committed(Model.fractionAt(mouseX, width))
    onEntered: root.hovered()

    function scrub(x) { root.changed(Model.fractionAt(x, width)) }
  }

  DragGrip {
    moduleId: root.moduleId
    ink: root.ink
    cardHot: iconArea.containsMouse || area.containsMouse
  }

  signal hovered()
}
