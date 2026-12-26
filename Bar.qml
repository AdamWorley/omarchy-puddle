import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// A full-bar option for omarchy-shell. Besides drawing the sidebar it offers
// hosted widgets the parts of the stock Bar.qml they call, so Omarchy's own
// panels open beside it unchanged.
Item {
  id: root

  // Injected by the host shell.
  property string omarchyPath: ""
  property var barWidgetRegistry: null
  property var pluginRegistry: null
  property var barConfig: ({})
  property var shell: null
  property var manifest: null

  // ---- Look, from the current theme.
  property color foreground: Commons.Color.bar.text
  property color barForeground: foreground
  property color background: Commons.Color.bar.background
  property color urgent: Commons.Color.bar.active
  readonly property color cardFill: Util.alpha(Commons.Color.background, 0.82)
  readonly property color outline: Util.alpha(foreground, 0.12)
  readonly property color activeFill: Util.alpha(foreground, 0.10)
  readonly property color hoverFill: Util.alpha(foreground, 0.16)
  property string fontFamily: Style.font.family

  // ---- Size. Panels stand clear of barSizeFor(); widgets are drawn at barSize.
  readonly property int margin: 10
  readonly property int expandedWidth: 156
  readonly property int collapsedWidth: 48
  readonly property bool collapsed: !!(barConfig && barConfig.sidebarCollapsed)
  readonly property int targetWidth: collapsed ? collapsedWidth : expandedWidth
  property real cardWidth: targetWidth
  Behavior on cardWidth {
    NumberAnimation { duration: Style.duration(220); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
  }
  readonly property bool wide: cardWidth > 110

  // ---- What widgets and the shell read from a bar.
  readonly property string position: "left"
  readonly property bool vertical: true
  readonly property int barSize: Style.bar.sizeVertical
  readonly property var screenBarSizes: {
    const sizes = {}
    for (const screen of Quickshell.screens) sizes[screen.name] = margin + targetWidth
    return sizes
  }
  readonly property var layoutConfig: barConfig && barConfig.layout ? barConfig.layout : ({})
  readonly property bool sessionLocked: !!(shell && shell.sessionLocked)
  readonly property bool foregroundAnimationEnabled: true
  readonly property bool transparent: false
  readonly property bool requestedTransparent: false
  readonly property real mistLevel: 0
  readonly property bool traySectionDragActive: false
  readonly property bool traySectionPopoutOpen: false
  property var clickTargets: []
  property bool barHidden: false
  property var activePopout: null
  property var slots: []

  function barSizeFor(screenName) { return margin + targetWidth }
  function mistDepthFor(screen) { return 0 }
  function widgetSpans() { return [] }
  function cycleBackground() {}
  function drawn() { return sidebars.instances.length > 0 }
  // For hosted widgets, which bring their own commands. The sidebar's own go
  // through call(), as words no shell reads.
  function run(command) { if (command) Util.execDetached(command) }
  function call(words) { Util.execArgv(words) }
  function dispatch(command) { if (command) Hyprland.dispatch(command) }
  function registerClickTarget(target) {}
  function unregisterClickTarget(target) {}
  function notePopoutCard(card) {}
  function popoutCardFor(owner) { return null }
  function targetBelongsToWindow(target, window) { return !!target && target.QsWindow.window === window }

  function requestPopout(owner) {
    if (activePopout === owner) return
    const last = activePopout
    activePopout = owner
    if (!last) return
    if ("closeForPopoutSwitch" in last) last.closeForPopoutSwitch()
    else if ("close" in last) last.close()
  }
  function releasePopout(owner) { if (activePopout === owner) activePopout = null }
  function closePopouts() {
    for (const slot of slots)
      if (slot.activeItem && slot.activeItem.opened === true) slot.activeItem.close()
  }

  function moduleWidgets(id) {
    return slots.filter(slot => slot.moduleName === id && slot.activeItem).map(slot => slot.activeItem)
  }
  function isPanel(slot) {
    const item = slot.activeItem
    return !!item && typeof item.open === "function" && typeof item.close === "function" && item.opened !== undefined
  }
  function panelSlots(screenName) {
    return slots.filter(slot => isPanel(slot) && slot.shown && slot.screen && slot.screen.name === screenName)
  }
  // One copy per monitor: the open one, or the one on the focused monitor.
  function findPanelWidget(id) {
    const found = slots.filter(slot => slot.moduleName === id && isPanel(slot))
    const focused = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    const slot = found.find(slot => slot.activeItem.opened)
      || found.find(slot => slot.screen && slot.screen.name === focused) || found[0]
    return slot ? slot.activeItem : null
  }
  function summonBarWidget(id) { const item = findPanelWidget(id); if (item) item.open(); return !!item }
  function hideBarWidget(id) { const item = findPanelWidget(id); if (item) item.close(); return !!item }
  function isBarWidgetOpen(id) { const item = findPanelWidget(id); return !!item && item.opened === true }
  function panelWidgetIdAt(region, index) {
    const slot = panelSlots(Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "")[Math.round(Number(index)) - 1]
    return slot ? slot.moduleName : ""
  }
  function switchPanelFrom(owner, direction) {
    const current = slots.find(slot => slot.activeItem === owner)
    const all = current && current.screen ? panelSlots(current.screen.name) : []
    if (all.length < 2) return false
    all[(all.indexOf(current) + (direction < 0 ? -1 : 1) + all.length) % all.length].activeItem.open()
    return true
  }

  // ---- Tooltip: one, shown by whichever sidebar owns the target.
  property var tooltipTarget: null
  property string tooltipText: ""
  property bool tooltipShown: false
  function showTooltip(target, value) {
    const text = Model.line(value)
    if (!text) { hideTooltip(target); return }
    tooltipTarget = target
    tooltipText = text
    if (!tooltipShown) tooltipDelay.restart()
  }
  function hideTooltip(target) {
    if (tooltipTarget !== target) return
    tooltipDelay.stop()
    tooltipShown = false
    tooltipTarget = null
  }
  Timer { id: tooltipDelay; interval: 400; onTriggered: root.tooltipShown = root.tooltipTarget !== null }

  function toggleCollapsed() {
    const next = !collapsed
    closePopouts()
    if (shell) shell.mutateShellConfig(config => { config.bar.sidebarCollapsed = next })
  }

  // ---- Hyprland. Nothing polls. Events only mark what is stale, and the tick
  // asks once for all of them, so a flood costs a fixed amount and can't put it off.
  property var blocks: ({})
  FileView {
    path: Quickshell.env("HOME") + "/.local/state/omarchy/monitors/workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.blocks = Model.parseBlocks(text())
  }
  property bool workspacesStale: false
  property bool windowsStale: false
  function refreshWindows() { windowsStale = true; tick.start() }
  function refreshWorkspaces() { workspacesStale = true; tick.start() }
  Timer {
    id: tick
    interval: 40
    onTriggered: {
      if (root.workspacesStale) { Hyprland.refreshMonitors(); Hyprland.refreshWorkspaces() }
      if (root.windowsStale) Hyprland.refreshToplevels()
      root.workspacesStale = false
      root.windowsStale = false
    }
  }
  Connections {
    target: Hyprland
    function onRawEvent(event) {
      switch (event.name) {
      case "workspacev2": case "moveworkspacev2": case "changeworkspaceid": case "fullscreen":
        root.refreshWorkspaces()
        break
      case "openwindow": case "closewindow": case "movewindowv2": case "changefloatingmode": case "activewindowv2":
        root.refreshWindows()
        break
      }
    }
  }
  Component.onCompleted: refreshWindows()

  // Omarchy 4.6.3 hands a bar chosen in a running shell a catalogue whose
  // components are all null, until its plugins next change. A rescan is that.
  onBarWidgetRegistryChanged: catalogueCheck.restart()
  property int rescans: 0
  Timer {
    id: catalogueCheck
    interval: 150
    onTriggered: {
      const widgets = root.barWidgetRegistry ? root.barWidgetRegistry.widgets : {}
      if (root.rescans === 3 || Object.keys(widgets).some(id => widgets[id].component)) return
      root.rescans++
      root.call(["omarchy-shell", "shell", "rescanPlugins"])
    }
  }

  // ---- Notifications since they were last looked at.
  property double seenAt: Date.now() / 1000  // Seconds, as the history has them.
  property int unread: 0
  readonly property var notifications: shell ? shell.firstPartyServiceFor("omarchy.notifications") : null
  FileView {
    id: history
    path: Quickshell.env("HOME") + "/.local/state/omarchy/notifications/history.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.unread = Model.unread(text(), root.seenAt)
  }
  function showNotifications() {
    seenAt = Date.now() / 1000
    unread = 0
    call(["omarchy-shell", "omarchy.notifications", "showHistory"])
  }

  // ---- Hiding, with the same flag and call as the stock bar.
  Process {
    id: hiddenProbe
    running: true
    command: ["test", "-f", Quickshell.env("HOME") + "/.local/state/omarchy/toggles/bar-off"]
    onExited: code => root.barHidden = code === 0
  }
  ShellIpc {
    target: "omarchy.bar"
    function syncHidden(): void { hiddenProbe.running = true }
  }
  ShellIpc {
    target: "puddle"
    function toggle(): void { root.toggleCollapsed() }
  }

  Commons.Translations { id: catalog; directory: Qt.resolvedUrl("i18n") }
  readonly property alias strings: catalog

  Variants {
    id: sidebars
    model: Quickshell.screens
    delegate: Sidebar { bar: root }
  }
}
