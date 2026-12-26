import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// One row per workspace, one icon per window. Click goes there, wheel steps
// through, and dragging an icon moves its window.
Card {
  id: root
  required property var monitor
  required property string name
  property real maximumHeight: Infinity

  readonly property int columns: 3
  readonly property int pitch: bar.wide ? 48 : 34
  readonly property int rowHeight: 50
  readonly property int inset: 10
  readonly property int activeId: monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
  readonly property int block: bar.blocks[name] !== undefined ? bar.blocks[name] : (activeId > 0 ? Model.blockOf(activeId) : 0)
  readonly property var ids: Model.rowIds(Hyprland.workspaces.values.map(ws => ({
    id: ws.id, monitor: ws.monitor ? ws.monitor.name : "", windows: ws.toplevels.values.length
  })), name, block, activeId)

  // The drag under way: { window, from, index, windows }.
  property var drag: null
  property point pointer
  readonly property var target: {
    if (!drag) return null
    const row = rows.children.find(item => item.wsId !== undefined && pointer.y >= item.y + rows.y && pointer.y < item.y + rows.y + item.height)
    if (!row || pointer.x < 0 || pointer.x > width) return null
    return { id: row.wsId, index: row.first + Model.clamp(Math.floor((pointer.x - inset) / pitch), 0, columns - 1) }
  }

  readonly property real naturalHeight: rows.implicitHeight + inset * 2 - 10
  height: Math.min(maximumHeight, naturalHeight)
  onHoveredChanged: if (hovered) bar.refreshWindows()  // Hyprland sends no event for a swap.

  // A window can close while it is carried.
  Connections {
    target: Hyprland.toplevels
    function onValuesChanged() {
      if (root.drag && !Hyprland.toplevels.values.includes(root.drag.window)) root.drag = null
    }
  }

  function focusWorkspace(id) { bar.dispatch(Model.focusWorkspace(id, block, name)) }
  function drop() {
    const from = drag, to = target
    drag = null
    if (!from || !to) return
    if (to.id !== from.from) {
      bar.dispatch(Model.moveWindow(from.window, to.id))
    } else {
      const steps = Model.swaps(from.index, to.index, from.windows.length)
      for (let i = 1; i <= Math.abs(steps); i++)
        bar.dispatch(Model.swapWindow(from.window, from.windows[from.index + Math.sign(steps) * i]))
    }
    bar.refreshWindows()
  }
  function iconFor(window) {
    const app = window ? Model.iconName(window.wayland ? window.wayland.appId : (window.lastIpcObject || {}).class) : ""
    const entry = app ? DesktopEntries.heuristicLookup(app) : null
    return (entry && entry.icon ? Quickshell.iconPath(entry.icon, true) : "")
      || (app ? Quickshell.iconPath(app, true) : "") || Quickshell.iconPath("application-x-executable", true)
  }

  property real wheel: 0
  WheelHandler {
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad  // A mouse alone, unless told.
    onWheel: event => {
      const step = Util.wheelSteps(root.wheel, event.angleDelta.y)
      root.wheel = step.remainder
      const at = root.ids.indexOf(root.activeId)
      const next = root.ids[Model.clamp(at - step.steps, 0, root.ids.length - 1)]
      if (step.steps && at >= 0 && next !== root.activeId) root.focusWorkspace(next)
    }
  }

  Item {
    anchors.fill: parent
    clip: root.naturalHeight > root.maximumHeight
    Column {
      id: rows
      readonly property Item activeRow: children.find(row => row.wsId === root.activeId) || null
      y: root.inset - 5 - (activeRow ? Model.scrollTo(activeRow.y, activeRow.height, implicitHeight, root.height - root.inset) : 0)
      width: parent.width
      Repeater {
        model: ScriptModel { values: root.ids }
        Item {
          id: row
          required property int modelData
          readonly property int wsId: modelData
          readonly property bool active: wsId === root.activeId
          readonly property bool receiving: !!root.target && root.target.id === wsId
          readonly property var workspace: Hyprland.workspaces.values.find(ws => ws.id === wsId) || null
          readonly property var windows: workspace
            ? [...workspace.toplevels.values].sort((a, b) => Model.byPosition(a.lastIpcObject, b.lastIpcObject)).slice(0, Model.WINDOWS_MAX) : []
          readonly property int shown: root.bar.wide ? root.columns : (active ? Math.min(windows.length, Model.STACK_MAX) : 0)
          readonly property int first: root.bar.wide
            ? Model.firstShown(windows.length, windows.findIndex(w => w.activated), root.columns) : 0

          width: root.width
          height: root.bar.wide ? root.rowHeight : 34 + shown * 34

          Rectangle {
            x: 5; y: 1
            width: parent.width - 10
            height: parent.height - 2
            radius: 10
            color: row.active || row.receiving ? root.bar.activeFill : Util.alpha(root.bar.foreground, 0)
            border.width: row.receiving ? 1 : 0
            border.color: Commons.Color.accent
            Behavior on color { ColorAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
          }
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.focusWorkspace(row.wsId)
          }
          HoverHandler { id: rowHover }

          // The number: always when collapsed, on hover when there is room.
          Text {
            x: root.bar.wide ? 1 : 0
            y: root.bar.wide ? (parent.height - height) / 2 : 8
            width: root.bar.wide ? 14 : parent.width
            horizontalAlignment: Text.AlignHCenter
            visible: !root.bar.wide || root.hovered
            textFormat: Text.PlainText
            text: Commons.I18n.formatNumber(Model.slotOf(row.wsId))
            color: root.bar.foreground
            opacity: row.active ? 1 : row.windows.length ? 0.7 : 0.35
            font.family: root.bar.fontFamily
            font.pixelSize: root.bar.wide ? 10 : 13
          }

          Repeater {
            model: root.bar.wide ? root.columns : 0
            Rectangle {
              id: dot
              required property int index
              readonly property bool plus: index === row.windows.length && rowHover.hovered && !root.drag
              visible: index >= row.windows.length
              x: root.inset + index * root.pitch
              y: 5
              width: 40; height: 40; radius: 20
              color: plus && plusArea.containsMouse ? root.bar.hoverFill : "transparent"
              Rectangle {
                visible: !dot.plus
                anchors.centerIn: parent
                width: 4; height: 4; radius: 2
                color: Util.alpha(root.bar.foreground, 0.22)
              }
              Text {
                visible: dot.plus
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: "\u{F0415}"
                color: root.bar.foreground
                font.family: root.bar.fontFamily
                font.pixelSize: 15
              }
              MouseArea {
                id: plusArea
                anchors.fill: parent
                enabled: dot.plus
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  root.focusWorkspace(row.wsId)
                  root.bar.call(["omarchy-shell", "omarchy.dock", "apps"])
                }
              }
            }
          }

          Repeater {
            model: ScriptModel { values: root.bar.wide ? row.windows : row.windows.slice(0, row.shown) }
            Rectangle {
              id: icon
              required property var modelData
              required property int index
              readonly property int slot: index - row.first
              readonly property string title: modelData.title
              readonly property bool tooltipHovered: area.containsMouse
              visible: !root.bar.wide || (slot >= 0 && slot < root.columns)
              x: root.bar.wide ? root.inset + slot * root.pitch : (row.width - width) / 2
              y: root.bar.wide ? 5 : 32 + index * 34
              width: root.bar.wide ? 40 : 30
              height: width
              radius: width / 2
              opacity: root.drag && root.drag.window === modelData ? 0.3 : 1
              color: area.containsMouse ? root.bar.hoverFill : "transparent"
              border.width: 1
              border.color: modelData.urgent ? root.bar.urgent
                : modelData.activated && row.active ? Commons.Color.accent : root.bar.outline
              Behavior on x { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }

              IconImage {
                anchors.centerIn: parent
                implicitSize: 18
                source: root.iconFor(icon.modelData)
                asynchronous: true
              }
              MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: root.bar.showTooltip(icon, icon.title)
                onExited: root.bar.hideTooltip(icon)
                onClicked: root.bar.dispatch(Model.focusWindow(icon.modelData))
              }
              DragHandler {
                target: null
                enabled: root.bar.wide
                onActiveChanged: {
                  if (active) {
                    root.bar.hideTooltip(icon)
                    root.pointer = root.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y)
                    root.drag = { window: icon.modelData, from: row.wsId, index: icon.index, windows: row.windows }
                  } else Qt.callLater(root.drop)  // Qt says a drag was cancelled only after ending it.
                }
                onCentroidChanged: if (active) root.pointer = root.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y)
                onCanceled: root.drag = null
              }
            }
          }
        }
      }
    }

  }

  // The icon being carried.
  Rectangle {
    visible: root.drag !== null
    x: root.pointer.x - 20
    y: root.pointer.y - 20
    width: 40; height: 40; radius: 20
    color: Commons.Color.background
    border.width: 1
    border.color: Commons.Color.accent
    IconImage {
      anchors.centerIn: parent
      implicitSize: 18
      source: root.drag ? root.iconFor(root.drag.window) : ""
    }
  }
}
