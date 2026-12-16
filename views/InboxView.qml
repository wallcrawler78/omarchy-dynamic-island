import QtQuick
import qs.Commons
import "../IslandModel.js" as Model

// The opened inbox: every notification that was not clicked yet, newest
// first, under a header with Do Not Disturb and Clear.
//
// Several notifications from one app are stacked into a single row (see
// "groupNotifications"); click the stack to spread it out. On a row: click
// to jump to its app, the bell to mute that app for a while, × to clear it.
Item {
  id: view

  property var island: null
  readonly property var rows: island.inboxRows
  readonly property int count: island.inbox.length
  readonly property int pad: island.s(14)
  readonly property int rowGap: island.s(Model.inboxRowGap)
  // Room kept clear for the buttons in the corner (the cog, the way out to
  // the side panel).
  property int cogRoom: island.s(13 + 26 + 6)
  // Space left between the header and the list, for whoever fills it.
  property real headRoom: 0
  // A tall place to be in (the side panel): the empty state sits in the
  // middle of it.
  property bool roomy: false
  property double now: Date.now()
  // The notification whose row is asking how long to mute its app.
  property int muteKey: -1

  onVisibleChanged: if (!visible) muteKey = -1

  Timer {
    interval: 30000
    repeat: true
    running: view.visible
    triggeredOnStart: true
    onTriggered: view.now = Date.now()
  }

  // ---------------------------------------------------------------- header
  Item {
    id: header
    x: view.pad
    y: view.pad
    width: parent.width - view.pad - view.cogRoom
    height: island.s(Model.inboxHeaderHeight)

    Text {
      id: title
      x: island.s(6)
      anchors.verticalCenter: parent.verticalCenter
      text: "Notifications"
      textFormat: Text.PlainText
      renderType: Text.NativeRendering
      font.family: island.textFamily
      font.pixelSize: island.f(14)
      font.weight: Font.DemiBold
      color: island.fg
    }

    // What is going on with them: how many wait, or that they are silenced.
    Text {
      anchors.left: title.right
      anchors.leftMargin: island.s(8)
      anchors.right: buttons.left
      anchors.rightMargin: island.s(8)
      anchors.baseline: title.baseline
      text: island.doNotDisturb
        ? "Snoozed" + (island.dndUntil > 0 ? "  ·  " + Model.untilLabel(island.dndUntil, view.now) : "")
        : (view.count > 0 ? String(view.count) : "")
      textFormat: Text.PlainText
      renderType: Text.NativeRendering
      elide: Text.ElideRight
      font.family: island.textFamily
      font.pixelSize: island.f(11)
      color: island.doNotDisturb ? island.orangeColor : island.fgDim
    }

    Row {
      id: buttons
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: island.s(6)

      // Clear everything.
      Rectangle {
        visible: view.count > 0
        anchors.verticalCenter: parent.verticalCenter
        height: island.s(24)
        width: clearLabel.implicitWidth + island.s(20)
        radius: height / 2
        color: Util.alpha(island.fg, clearMouse.pressed ? 0.22 : (clearMouse.containsMouse ? 0.15 : 0.08))
        scale: clearMouse.pressed ? 0.96 : 1

        Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: Style.duration(120) } }

        Text {
          id: clearLabel
          anchors.centerIn: parent
          text: "Clear"
          textFormat: Text.PlainText
          renderType: Text.NativeRendering
          font.family: island.textFamily
          font.pixelSize: island.f(11)
          font.weight: Font.DemiBold
          color: island.fg
        }

        MouseArea {
          id: clearMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: island.notificationClearAll()
        }
      }

      // Do Not Disturb, on or off. (Timed silences are in the settings.)
      IconButton {
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: island.s(26)
        glyph: island.doNotDisturb ? "󰂛" : "󰂚"
        glyphSize: island.f(14)
        color: island.doNotDisturb ? island.orangeColor : island.fg
        fontFamily: island.fontFamily
        held: island.doNotDisturb
        opacity: island.doNotDisturb || hovered ? 1 : 0.5
        onClicked: island.setDnd(island.doNotDisturb ? "off" : "on")

        Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
      }
    }
  }

  // ----------------------------------------------------------------- empty
  Column {
    visible: view.count === 0
    anchors.horizontalCenter: parent.horizontalCenter
    y: view.roomy ? Math.round(list.y + (list.height - height) / 2) : header.y + header.height + island.s(12) + view.headRoom
    spacing: island.s(10)

    Text {
      visible: view.roomy
      anchors.horizontalCenter: parent.horizontalCenter
      text: island.doNotDisturb ? "󰂛" : "󰂚"
      textFormat: Text.PlainText
      font.family: island.fontFamily
      font.pixelSize: island.f(30)
      color: Util.alpha(island.fg, 0.16)
    }

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: island.doNotDisturb ? "Nothing waiting. Banners are silenced." : "No notifications"
      textFormat: Text.PlainText
      renderType: Text.NativeRendering
      font.family: island.textFamily
      font.pixelSize: island.f(12)
      color: island.fgDim
    }
  }

  // ------------------------------------------------------------------ rows
  ListView {
    id: list
    visible: view.count > 0
    x: view.pad
    y: header.y + header.height + island.s(8) + view.headRoom
    width: parent.width - view.pad * 2
    height: parent.height - y - view.pad
    clip: true
    spacing: view.rowGap
    boundsBehavior: Flickable.StopAtBounds
    model: view.rows

    delegate: Item {
      id: slot
      required property var modelData
      readonly property bool heading: modelData.kind === "group"
      width: ListView.view.width
      height: island.s(Model.inboxRowHeightOf(modelData))

      // An opened stack's heading: the app, how many, fold it back, clear it.
      Item {
        visible: slot.heading
        anchors.fill: parent

        Text {
          x: island.s(8)
          anchors.verticalCenter: parent.verticalCenter
          text: slot.heading ? slot.modelData.app + "  ·  " + slot.modelData.count : ""
          textFormat: Text.PlainText
          renderType: Text.NativeRendering
          font.family: island.textFamily
          font.pixelSize: island.f(11)
          font.weight: Font.DemiBold
          color: island.fgDim
        }

        Row {
          anchors.right: parent.right
          anchors.rightMargin: island.s(6)
          anchors.verticalCenter: parent.verticalCenter
          spacing: island.s(4)

          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            height: island.s(20)
            width: lessLabel.implicitWidth + island.s(16)
            radius: height / 2
            color: Util.alpha(island.fg, lessMouse.pressed ? 0.2 : (lessMouse.containsMouse ? 0.13 : 0.07))

            Text {
              id: lessLabel
              anchors.centerIn: parent
              text: "Show less"
              textFormat: Text.PlainText
              renderType: Text.NativeRendering
              font.family: island.textFamily
              font.pixelSize: island.f(10)
              font.weight: Font.DemiBold
              color: island.fg
            }

            MouseArea {
              id: lessMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: island.toggleGroup(slot.modelData.app)
            }
          }

          IconButton {
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: island.s(20)
            glyph: "󰅖"
            glyphSize: island.f(10)
            color: island.fg
            fontFamily: island.fontFamily
            held: true
            onClicked: island.notificationDismissApp(slot.modelData.app)
          }
        }
      }

      InboxRow {
        visible: !slot.heading
        anchors.fill: parent
        island: view.island
        info: slot.heading ? null : slot.modelData
        now: view.now
        muting: !slot.heading && slot.modelData.entry.key === view.muteKey
        onMuteRequested: view.muteKey = slot.modelData.entry.key
        onMuteCancelled: view.muteKey = -1
      }
    }
  }
}
