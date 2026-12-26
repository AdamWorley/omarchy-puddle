import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

PanelWindow {
  id: win
  required property var modelData
  required property var bar
  screen: modelData

  readonly property var monitor: Hyprland.monitorFor(modelData)
  readonly property bool covered: !!(monitor && monitor.activeWorkspace && monitor.activeWorkspace.hasFullscreen)

  color: "transparent"
  surfaceFormat.opaque: false
  anchors { left: true; top: true; bottom: true }
  // Hidden parks it off screen, so showing it again is only a move.
  margins.left: bar.barHidden ? -implicitWidth : 0
  // A fixed surface: collapsing repaints it but never resizes it.
  implicitWidth: bar.margin + bar.expandedWidth
  exclusionMode: bar.barHidden ? ExclusionMode.Ignore : ExclusionMode.Normal
  exclusiveZone: bar.barSizeFor(modelData.name)
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.namespace: "omarchy-bar"
  mask: covered ? nothing : cards
  Region { id: nothing }
  Region { id: cards; Region { item: top } Region { item: bottom } }

  Column {
    id: top
    x: win.bar.margin
    y: win.bar.margin
    spacing: 6

    Card {
      id: clock
      bar: win.bar
      height: win.bar.wide ? 58 : 84
      SystemClock { id: time; precision: SystemClock.Minutes }
      readonly property var formatLocale: Qt.locale(Commons.I18n.formatLocale)
      function show(format) { return time.date.toLocaleString(formatLocale, format) }

      Text {
        visible: win.bar.wide
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: clock.show("HH:mm")
        color: win.bar.foreground
        font.family: win.bar.fontFamily
        font.pixelSize: 26
        font.weight: Font.Light
        font.letterSpacing: -1
      }
      Rectangle {
        visible: win.bar.wide
        anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter }
        width: 40
        height: 40
        radius: 8
        color: "transparent"
        border.width: 1
        border.color: win.bar.outline
      }
      Text {
        x: win.bar.wide ? parent.width - 49 : 0
        width: win.bar.wide ? 40 : parent.width
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        text: clock.show(win.bar.wide ? "ddd\nd" : "HH\nmm\nddd\nd")
        color: win.bar.foreground
        font.family: win.bar.fontFamily
        font.pixelSize: 12
      }
      // Omarchy's own clock, unseen, for the calendar it opens.
      Slot {
        id: calendar
        opacity: 0
        enabled: false
        bar: win.bar
        screen: win.modelData
        entry: Model.entryFor(win.bar.layoutConfig, "omarchy.clock")
      }
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: if (calendar.activeItem) calendar.activeItem.togglePanel()
      }
    }

    Minimap {
      bar: win.bar
      monitor: win.monitor
      name: win.modelData.name
      // What the other cards leave of a short screen.
      maximumHeight: Math.max(48, bottom.y - top.y - 12 - clock.height - alerts.height - (media.visible ? media.height + 6 : 0) - 6)
    }

    Card {
      id: media
      readonly property var player: Mpris.players.values.find(p => p.isPlaying) || Mpris.players.values[0] || null
      bar: win.bar
      readonly property string title: player ? Model.line(player.trackTitle) : ""
      readonly property string artist: player ? Model.line(player.trackArtist) : ""
      visible: title !== ""
      height: win.bar.wide ? 92 : 48
      Rectangle {
        x: 8; y: 8; width: 32; height: 32; radius: 8
        color: win.bar.activeFill
        clip: true
        Image {
          anchors.fill: parent
          source: media.visible && media.player ? Model.artUrl(media.player.trackArtUrl) : ""
          sourceSize: Qt.size(64, 64)
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: if (media.player) media.player.togglePlaying()
        }
      }
      Column {
        visible: win.bar.wide
        x: 48; y: 9
        width: parent.width - 58
        Repeater {
          model: [media.title, media.artist]
          Text {
            required property string modelData
            required property int index
            width: parent.width
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: modelData
            color: win.bar.foreground
            opacity: index ? 0.6 : 1
            font.family: win.bar.fontFamily
            font.pixelSize: 12
          }
        }
      }
      Row {
        visible: win.bar.wide
        anchors.horizontalCenter: parent.horizontalCenter
        y: 52
        spacing: 8
        Glyph { bar: win.bar; glyph: "\u{F04AE}"; onPressed: if (media.player) media.player.previous() }
        Glyph { bar: win.bar; glyph: media.player && media.player.isPlaying ? "\u{F03E4}" : "\u{F040A}"; onPressed: if (media.player) media.player.togglePlaying() }
        Glyph { bar: win.bar; glyph: "\u{F04AD}"; onPressed: if (media.player) media.player.next() }
      }
    }

    Card {
      id: alerts
      readonly property bool quiet: !!(win.bar.notifications && win.bar.notifications.doNotDisturb)
      bar: win.bar
      height: 48
      color: hovered ? Qt.tint(win.bar.cardFill, win.bar.activeFill) : win.bar.cardFill
      Row {
        anchors.verticalCenter: parent.verticalCenter
        x: win.bar.wide ? 16 : (parent.width - bell.width) / 2
        spacing: 10
        Text {
          id: bell
          textFormat: Text.PlainText
          text: alerts.quiet ? "\u{F009B}" : "\u{F009A}"
          color: win.bar.unread > 0 ? Commons.Color.accent : win.bar.foreground
          font.family: win.bar.fontFamily
          font.pixelSize: 16
        }
        Text {
          visible: win.bar.wide
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: win.bar.unread > 0
            ? win.bar.strings.tn("notifications.new", win.bar.unread).arg(Commons.I18n.formatNumber(win.bar.unread))
            : win.bar.strings.t(alerts.quiet ? "notifications.quiet" : "notifications.none")
          color: win.bar.foreground
          opacity: win.bar.unread > 0 ? 1 : 0.6
          font.family: win.bar.fontFamily
          font.pixelSize: 12
        }
      }
      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
          if (mouse.button === Qt.LeftButton) win.bar.showNotifications()
          else if (win.bar.notifications) win.bar.notifications.setDoNotDisturb(!alerts.quiet)
        }
      }
    }
  }

  Column {
    id: bottom
    x: win.bar.margin
    anchors { bottom: parent.bottom; bottomMargin: win.bar.margin }
    spacing: 6

    // The rest of the user's bar widgets, so none is lost by switching bars.
    Card {
      bar: win.bar
      height: widgets.implicitHeight > 0 ? widgets.implicitHeight + 16 : 0
      opacity: height > 0 ? 1 : 0
      Flow {
        id: widgets
        x: (parent.width - width) / 2
        y: 8
        width: win.bar.barSize * Math.max(1, Math.floor((parent.width - 8) / win.bar.barSize))
        Repeater {
          model: ScriptModel {
            objectProp: "key"
            values: Model.hostedEntries(win.bar.layoutConfig, ["omarchy.clock", "omarchy.workspaces", "omarchy.menu",
              "omarchy.spacer", "omarchy.active-window", "omarchy.media", "omarchy.network", "omarchy.audio"])
          }
          Slot { required property var modelData; minimumHeight: win.bar.barSize; bar: win.bar; screen: win.modelData; entry: modelData.entry }
        }
      }
    }

    Card {
      bar: win.bar
      height: buttons.implicitHeight + 16
      Grid {
        id: buttons
        anchors.centerIn: parent
        columns: win.bar.wide ? 4 : 1
        spacing: win.bar.wide ? 3 : 4
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter
        Repeater {
          model: ["omarchy.network", "omarchy.audio"]
          Item {
            required property string modelData
            width: 32
            height: 32
            Slot {
              anchors.centerIn: parent
              bar: win.bar
              screen: win.modelData
              entry: Model.entryFor(win.bar.layoutConfig, parent.modelData)
            }
          }
        }
        Glyph {
          bar: win.bar
          glyph: "\u{F0493}"
          label: win.bar.strings.t("menu")
          onPressed: if (win.bar.shell) win.bar.shell.toggle("omarchy.menu", JSON.stringify({ menu: "root" }))
        }
        Glyph {
          bar: win.bar
          glyph: win.bar.collapsed ? "\u{F0142}" : "\u{F0141}"
          label: win.bar.strings.t(win.bar.collapsed ? "expand" : "collapse")
          onPressed: win.bar.toggleCollapsed()
        }
      }
    }
  }

  LazyLoader {
    active: win.bar.tooltipShown && win.bar.targetBelongsToWindow(win.bar.tooltipTarget, win)
    PopupWindow {
      visible: true
      color: "transparent"
      implicitWidth: Math.ceil(Math.min(label.implicitWidth, 420)) + 20
      implicitHeight: Math.ceil(label.implicitHeight) + 14
      anchor.window: win
      anchor.rect.x: win.bar.barSizeFor("") + 6
      anchor.rect.y: {
        const target = win.bar.tooltipTarget
        return target ? Math.round(target.mapToItem(win.contentItem, 0, target.height / 2).y - implicitHeight / 2) : 0
      }
      Rectangle {
        anchors.fill: parent
        radius: 8
        color: Commons.Color.tooltip.background
        border.width: 1
        border.color: Commons.Color.tooltip.border
        Text {
          id: label
          anchors.centerIn: parent
          width: Math.min(implicitWidth, 420)
          elide: Text.ElideRight
          maximumLineCount: 1
          textFormat: Text.PlainText
          text: win.bar.tooltipText
          color: Commons.Color.tooltip.text
          font.family: win.bar.fontFamily
          font.pixelSize: 12
        }
      }
    }
  }
}
