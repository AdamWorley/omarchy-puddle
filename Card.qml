import QtQuick

Rectangle {
  required property var bar
  readonly property alias hovered: hover.hovered
  width: bar.cardWidth
  radius: 14
  color: bar.cardFill
  border.width: 1
  border.color: bar.outline
  antialiasing: true
  HoverHandler { id: hover }
}
