import QtQuick

// Hosts one of the user's bar widgets, as the stock bar's WidgetHost does.
Item {
  id: root
  required property var bar
  required property var entry
  property var screen: null
  property int minimumHeight: 0
  readonly property string moduleName: entry.id
  readonly property var registered: bar.barWidgetRegistry ? bar.barWidgetRegistry.widgets[moduleName] || null : null
  readonly property alias activeItem: loader.item

  // Sized to nothing, never hidden: a widget reads as hidden inside a hidden
  // parent, so hiding on that would never undo itself.
  readonly property bool shown: !!activeItem && activeItem.visible && activeItem.implicitHeight > 0
  width: shown ? Math.max(bar.barSize, activeItem.implicitWidth) : 0
  height: shown ? Math.max(minimumHeight, activeItem.implicitHeight) : 0

  function inject() {
    const item = loader.item
    if (!item) return
    if ("bar" in item) item.bar = bar
    if ("moduleName" in item) item.moduleName = moduleName
    if ("settings" in item) item.settings = entry
  }
  onEntryChanged: inject()
  Component.onCompleted: bar.slots = bar.slots.concat([root])
  Component.onDestruction: bar.slots = bar.slots.filter(slot => slot !== root)

  Loader {
    id: loader
    anchors.centerIn: parent
    width: root.width
    height: root.shown ? item.implicitHeight : 0
    sourceComponent: root.registered ? root.registered.component : null
    onLoaded: root.inject()
  }
}
