import QtQuick
import qs.Commons

// An icon button drawn by the sidebar itself.
Rectangle {
  id: root
  required property var bar
  property string glyph: ""
  property string label: ""
  signal pressed(int button)

  width: 32
  height: 32
  radius: 8
  color: area.containsMouse ? bar.hoverFill : "transparent"

  Accessible.role: Accessible.Button
  Accessible.name: label
  Accessible.onPressAction: pressed(Qt.LeftButton)

  Text {
    anchors.centerIn: parent
    textFormat: Text.PlainText
    text: root.glyph
    color: root.bar.foreground
    font.family: root.bar.fontFamily
    font.pixelSize: 16
  }
  MouseArea {
    id: area
    // WidgetButton's name for it, so the bar's tooltip check works on both.
    readonly property bool tooltipHovered: containsMouse
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    onEntered: if (root.label) root.bar.showTooltip(area, root.label)
    onExited: root.bar.hideTooltip(area)
    onClicked: mouse => { root.bar.hideTooltip(area); root.pressed(mouse.button) }
  }
}
