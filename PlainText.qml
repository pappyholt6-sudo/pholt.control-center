import QtQuick
import qs.Commons
import qs.Commons as Commons

Text {
  id: root

  // Picks up the panel's text size when this label sits inside the control center.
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

  textFormat: Text.PlainText
  color: Commons.Color.popups.text
  font.family: Style.font.family
  font.pixelSize: Style.font.body * typeScale
  elide: Text.ElideRight
  wrapMode: Text.NoWrap
}
