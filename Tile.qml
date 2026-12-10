import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// A rounded control-center tile. The face scales a little on press; the
// item's layout box stays put so the grid does not jump.
Item {
  id: root

  property string glyph: ""
  property string label: ""
  property string detail: ""
  property bool lit: false
  property bool available: true
  property bool focused: false
  property bool pill: false
  property string focusKey: ""
  // Home controls set this so the grip can reorder them. Settings tiles leave it blank.
  property string moduleId: ""
  property color ink: Commons.Color.popups.text
  property color accent: Commons.Color.accent

  signal activated()
  signal hovered()
  signal unhovered()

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

  implicitHeight: (pill ? Style.space(44) : Style.space(76)) * boxScale
  Accessible.name: label
  Accessible.description: detail
  Accessible.role: Accessible.Button

  readonly property color mark: {
    if (!(lit && available)) return ink
    return Model.prefersDarkInk(accent.r, accent.g, accent.b) ? Commons.Color.background : ink
  }
  readonly property color wash: {
    if (!available) return Qt.rgba(ink.r, ink.g, ink.b, washAlpha * 0.55)
    if (lit) return accent
    if (focused || area.containsMouse) return Qt.rgba(ink.r, ink.g, ink.b, Math.min(0.34, washAlpha + 0.08))
    return Qt.rgba(ink.r, ink.g, ink.b, washAlpha)
  }

  Rectangle {
    id: face
    anchors.fill: parent
    radius: root.pill ? height / 2 : Style.space(20)
    color: root.wash
    border.width: root.focused ? Math.max(1, Style.space(1)) : 0
    border.color: root.accent
    scale: area.pressed && root.available ? 0.97 : 1

    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: Style.space(root.moduleId !== "" ? 20 : (root.pill ? 14 : 16))
      anchors.rightMargin: Style.space(root.pill ? 14 : 16)
      spacing: Style.space(10)

      PlainText {
        Layout.alignment: Qt.AlignVCenter
        text: root.glyph
        color: root.mark
        font.pixelSize: (root.pill ? Style.font.icon : Style.font.iconLarge) * root.typeScale
        font.family: Style.font.family
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
        spacing: Style.space(2)

        PlainText {
          Layout.fillWidth: true
          text: root.label
          color: root.mark
          font.pixelSize: (root.pill ? Style.font.bodySmall : Style.font.body) * root.typeScale
          font.bold: true
        }
        PlainText {
          Layout.fillWidth: true
          visible: !root.pill && text !== ""
          text: root.detail
          color: root.mark
          opacity: root.lit && root.available ? 0.8 : 0.62
          font.pixelSize: Style.font.caption * root.typeScale
        }
      }
    }
  }

  MouseArea {
    id: area
    anchors.fill: parent
    // A home control still reports hover when its action is unavailable, so the grip can appear.
    enabled: root.available || root.moduleId !== ""
    hoverEnabled: true
    onEntered: root.hovered()
    onExited: root.unhovered()
    onClicked: if (root.available) root.activated()
  }

  DragGrip {
    moduleId: root.moduleId
    ink: root.mark
    cardHot: area.containsMouse
  }
}
