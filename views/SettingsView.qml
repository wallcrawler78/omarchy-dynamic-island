import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../IslandModel.js" as Model

// The island's own settings, behind the cog in an opened island's corner.
// Seven pages: its shape, its look, what the resting pill does, how
// notifications arrive, the side panel, the calendars, and important mail.
// The panel is as tall as the page showing.
// Every control writes one key of the plugin's entry in shell.json through
// the island (changeSetting), which applies it at once.
Item {
  id: view

  property var island: null
  property int page: 0
  readonly property int pad: island.s(14)
  readonly property int rowGap: island.s(5)

  // Ticks while the panel is up, so "43 min left" counts down.
  property double now: Date.now()
  Timer {
    interval: 20000
    repeat: true
    running: view.visible
    triggeredOnStart: true
    onTriggered: view.now = Date.now()
  }

  // A place to work in: a click on the panel never closes the island, and
  // the wheel does not change the volume here.
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    onWheel: function(wheel) { wheel.accepted = true }
  }

  // ---------------------------------------------------------------- header
  IconButton {
    id: back
    x: island.s(11)
    y: island.s(11)
    implicitWidth: island.s(26)
    glyph: "󰅁"
    glyphSize: island.f(17)
    color: island.fg
    fontFamily: island.fontFamily
    onClicked: island.closeSettings()
  }

  Text {
    anchors.left: back.right
    anchors.leftMargin: island.s(3)
    anchors.verticalCenter: back.verticalCenter
    text: "Settings"
    textFormat: Text.PlainText
    renderType: Text.NativeRendering
    font.family: island.textFamily
    font.pixelSize: island.f(14)
    font.weight: Font.DemiBold
    color: island.fg
  }

  Segmented {
    // Left of the cog, which sits in the corner above every view.
    x: parent.width - width - island.s(13 + 26 + 9)
    anchors.verticalCenter: back.verticalCenter
    island: view.island
    options: [
      { label: "Shape", value: 0 },
      { label: "Look", value: 1 },
      { label: "Pill", value: 2 },
      { label: "Alerts", value: 3 },
      { label: "Side", value: 4 },
      { label: "Calendar", value: 5 },
      { label: "Mail", value: 6 }
    ]
    cellPad: island.s(8)
    value: view.page
    onPicked: function(value) { view.page = value }
  }

  // ----------------------------------------------------------------- pages
  // A small button inside a row.
  component RowButton: Rectangle {
    id: button
    property string label: ""
    property bool live: true
    signal clicked()
    anchors.verticalCenter: parent.verticalCenter
    width: buttonLabel.implicitWidth + view.island.s(20)
    height: view.island.s(22)
    radius: Math.min(height / 2, view.island.innerRadius)
    color: Util.alpha(view.island.accentColor,
      !live ? 0.1 : (buttonMouse.pressed ? 0.34 : (buttonMouse.containsMouse ? 0.26 : 0.18)))
    opacity: live ? 1 : 0.55

    Behavior on color { ColorAnimation { duration: Style.duration(120) } }

    Text {
      id: buttonLabel
      anchors.centerIn: parent
      text: button.label
      textFormat: Text.PlainText
      renderType: Text.NativeRendering
      font.family: view.island.textFamily
      font.pixelSize: view.island.f(11)
      font.weight: Font.DemiBold
      color: view.island.accentColor
    }

    MouseArea {
      id: buttonMouse
      anchors.fill: parent
      enabled: button.live
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: button.clicked()
    }
  }

  component Caption: Text {
    anchors.verticalCenter: parent.verticalCenter
    textFormat: Text.PlainText
    renderType: Text.NativeRendering
    font.family: view.island.textFamily
    font.pixelSize: view.island.f(11)
    color: view.island.fgDim
  }

  // The island is told how tall this page is and grows or shrinks to it.
  readonly property var pages: [shapePage, lookPage, pillPage, alertsPage, sidePage, calendarPage, mailPage]
  // A page's text field gives the keyboard back when the page is left.
  onPageChanged: island.fieldFocused = false
  readonly property real wanted: (frame.y + pages[page].implicitHeight + foot.height + island.s(6) + pad)
    * 1000 / Math.max(1, island.s(1000))
  Binding { target: view.island; property: "settingsHeight"; value: view.wanted }

  Item {
    id: frame
    x: view.pad
    y: island.s(48)
    width: parent.width - view.pad * 2
    height: parent.height - y - view.pad - foot.height - island.s(6)
    clip: true

    Row {
      id: strip
      x: -view.page * (frame.width + spacing)
      spacing: island.s(24)

      Behavior on x {
        NumberAnimation {
          duration: Style.duration(260)
          easing.type: Easing.Bezier
          easing.bezierCurve: Style.easeOut
        }
      }

      // ----------------------------------------------------------- Shape
      Column {
        id: shapePage
        width: frame.width
        spacing: view.rowGap
        enabled: view.page === 0

        SettingRow {
          island: view.island
          label: "Style"
          Segmented {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            options: [{ label: "Notch", value: "notch" }, { label: "Island", value: "island" }]
            value: view.island.notch ? "notch" : "island"
            onPicked: function(value) { view.island.changeSetting("style", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Corners"
          SliderBar {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            from: 0; to: 100; step: 5
            value: view.island.roundness
            reading: value <= 0 ? "Crisp" : (value >= 100 ? "Round" : Math.round(value) + "%")
            onMoved: function(value) { view.island.changeSetting("corners", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Shoulders"
          available: view.island.notch
          SliderBar {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            from: 0; to: 100; step: 5
            value: view.island.flare
            reading: value <= 0 ? "Off" : Math.round(value) + "%"
            onMoved: function(value) { view.island.changeSetting("flare", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Thickness"
          Caption { text: "thickens near the pointer"; visible: view.island.thin }
          Segmented {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            options: [
              { label: "Regular", value: "regular" }, { label: "Thin", value: "thin" },
              { label: "Hairline", value: "hairline" }
            ]
            value: view.island.thickness
            onPicked: function(value) { view.island.changeSetting("thickness", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Width"
          available: view.island.restWidth > 0
          // The collapsed island in miniature: this wide, as thick and as
          // round as it is set, since it cannot be seen while this is open.
          Item {
            anchors.verticalCenter: parent.verticalCenter
            width: island.s(84)
            height: island.s(20)

            Rectangle {
              readonly property real tall: view.island.thin ? Model.thinHeight(view.island.thickness) : 32
              anchors.centerIn: parent
              width: Math.max(height, Math.round(island.s(widthSlider.value) * 0.2))
              height: Math.max(1, Math.round(island.s(tall) * 0.5))
              radius: Math.min(height / 2, island.s(100 * Model.cornerRadius(tall / 2, tall, view.island.roundness)) / 200)
              color: Util.alpha(island.fg, 0.3)
            }
          }
          SliderBar {
            id: widthSlider
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            from: Model.collapsedWidthRange.min; to: Model.collapsedWidthRange.max; step: 2
            value: view.island.restWidth > 0 ? view.island.restWidth : Model.sizes["idle"].w
            suffix: " px"
            onMoved: function(value) { view.island.changeSetting("collapsedWidth", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Size"
          Segmented {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            options: [
              { label: "Small", value: 0.85 }, { label: "Medium", value: 1 },
              { label: "Large", value: 1.15 }, { label: "Huge", value: 1.3 }
            ]
            value: Model.nearest([0.85, 1, 1.15, 1.3], view.island.scaleFactor)
            onPicked: function(value) { view.island.changeSetting("scale", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Position"
          Caption { text: "or drag it" }
          Segmented {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            options: [
              { label: "Left", value: "left" }, { label: "Center", value: "center" },
              { label: "Right", value: "right" }
            ]
            value: Model.positionSetting(view.island.islandPosition)
            onPicked: function(value) { view.island.setPosition(Model.positionFraction(value)) }
          }
        }
      }

      // ------------------------------------------------------------ Look
      Column {
        id: lookPage
        width: frame.width
        spacing: view.rowGap
        enabled: view.page === 1

        SettingRow {
          island: view.island
          label: "Color"
          Swatches {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            options: Model.bodySwatches
            value: view.island.blackBackground ? "black" : (view.island.pickedBody || "theme")
            themeColor: Commons.Color.background
            onPicked: function(value) { view.island.changeSetting("background", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Accent"
          Swatches {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            options: Model.accentSwatches
            value: view.island.pickedAccent || "theme"
            themeColor: Commons.Color.accent
            onPicked: function(value) { view.island.changeSetting("accent", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Opacity"
          SliderBar {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            from: 30; to: 100; step: 1
            value: Math.round(view.island.bodyAlpha * 100)
            onMoved: function(value) { view.island.changeSetting("opacity", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Effects"
          Caption { text: "Blur"; opacity: view.island.translucent ? 1 : 0.45 }
          Toggle {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            enabled: view.island.translucent
            opacity: enabled ? 1 : 0.45
            checked: view.island.setting("blur", true) !== false
            onToggled: function(value) { view.island.changeSetting("blur", value) }
          }
          Caption { text: "Shadow" }
          Toggle {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            checked: view.island.shadowEnabled
            onToggled: function(value) { view.island.changeSetting("shadow", value) }
          }
          Caption { text: "Music glow" }
          Toggle {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            checked: view.island.glowEnabled
            onToggled: function(value) { view.island.changeSetting("glow", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Liquid motion"
          Caption { text: "it leans and settles as you slide it" }
          Toggle {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            checked: view.island.setting("liquid", true) !== false
            onToggled: function(value) { view.island.changeSetting("liquid", value) }
          }
        }
      }

      // ------------------------------------------------------------ Pill
      Column {
        id: pillPage
        width: frame.width
        spacing: view.rowGap
        enabled: view.page === 2

        SettingRow {
          island: view.island
          label: "Shows"
          available: !view.island.idleHidden && view.island.idleFace !== "lens" && view.island.idleFace !== "none"
          Chips {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            options: Model.idleChoices
            values: view.island.idleShow
            onToggled: function(value, on) {
              var next = Model.toggleIdleShow(view.island.idleShow, value, on)
              // Picking glances by hand ends the old "just the clock" face.
              if (view.island.idleFace === "clock") view.island.changeSetting("idleFace", "ticker")
              view.island.changeSetting("idleShow", next)
            }
          }
        }

        SettingRow {
          island: view.island
          label: "Face"
          available: !view.island.idleHidden
          Segmented {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            options: [
              { label: "Glances", value: "ticker" }, { label: "Lens", value: "lens" },
              { label: "Plain", value: "none" }
            ]
            value: view.island.idleFace === "clock" ? "ticker" : view.island.idleFace
            onPicked: function(value) { view.island.changeSetting("idleFace", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Clock"
          Segmented {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            options: [{ label: "12-hour", value: "h:mm AP" }, { label: "24-hour", value: "HH:mm" }]
            value: view.island.clockFormat.indexOf("AP") !== -1 ? "h:mm AP" : "HH:mm"
            onPicked: function(value) { view.island.changeSetting("clockFormat", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Open when the pointer rests on it"
          Toggle {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            checked: view.island.expandOnHover
            onToggled: function(value) { view.island.changeSetting("expandOnHover", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Keep windows below it"
          Toggle {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            checked: view.island.reserveSpace
            onToggled: function(value) { view.island.changeSetting("reserveSpace", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Hide when nothing is happening"
          Toggle {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            checked: view.island.idleHidden
            onToggled: function(value) { view.island.changeSetting("idle", value ? "hidden" : "pill") }
          }
        }

        SettingRow {
          island: view.island
          label: "Announce"
          Caption { text: "Volume" }
          Toggle {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            checked: view.island.showVolume
            onToggled: function(value) { view.island.changeSetting("volume", value) }
          }
          Caption { text: "Brightness" }
          Toggle {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            checked: view.island.showBrightness
            onToggled: function(value) { view.island.changeSetting("brightness", value) }
          }
          Caption { text: "New track" }
          Toggle {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            checked: view.island.showTrackChange
            onToggled: function(value) { view.island.changeSetting("trackChange", value) }
          }
        }
      }

      // ---------------------------------------------------------- Alerts
      Column {
        id: alertsPage
        width: frame.width
        spacing: view.rowGap
        enabled: view.page === 3

        SettingRow {
          id: modeRow
          island: view.island
          label: "Mode"
          Caption { text: "hover one to see what it does"; visible: view.island.mode === "" }
          Segmented {
            id: modeSeg
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            options: [{ label: "Off", value: "" }].concat(Model.modes.map(function(m) {
              return { label: m.glyph + "  " + m.label, value: m.value }
            }))
            value: view.island.mode
            onPicked: function(value) { view.island.setMode(value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Do Not Disturb"
          Segmented {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            options: [
              { label: "Off", value: "off" }, { label: "1 hour", value: "hour" },
              { label: "Until tomorrow", value: "tomorrow" }, { label: "On", value: "on" }
            ]
            value: view.island.dndMode
            onPicked: function(value) { view.island.setDnd(value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Banners"
          Caption { text: "time-sensitive ones still show"; visible: String(view.island.setting("banners", "show")) === "flash" }
          Segmented {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            options: [{ label: "Show", value: "show" }, { label: "Flash only", value: "flash" }]
            value: String(view.island.setting("banners", "show")) === "flash" ? "flash" : "show"
            onPicked: function(value) { view.island.changeSetting("banners", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Banners stay for"
          SliderBar {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            from: 2; to: 15; step: 1
            value: Math.max(2, Math.min(15, Number(view.island.setting("bannerSeconds", 6)) || 6))
            suffix: " s"
            onMoved: function(value) { view.island.changeSetting("bannerSeconds", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Previews"
          Segmented {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            options: [
              { label: "Show", value: "always" }, { label: "Hide while recording", value: "private" },
              { label: "Hide", value: "never" }
            ]
            value: {
              var v = String(view.island.setting("previews", "always"))
              return v === "private" || v === "never" ? v : "always"
            }
            onPicked: function(value) { view.island.changeSetting("previews", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Stack by app"
          Toggle {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            checked: view.island.groupNotifications
            onToggled: function(value) { view.island.changeSetting("groupNotifications", value) }
          }
          Caption { text: "Sound" }
          Toggle {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            checked: view.island.setting("notificationSound", false) === true
            onToggled: function(value) { view.island.changeSetting("notificationSound", value) }
          }
        }

        // Muted apps: the timed and standing mutes, and each mode's own.
        Rectangle {
          id: mutedCard
          readonly property var entries: {
            var out = []
            Object.keys(view.island.mutedApps).sort().forEach(function(app) {
              out.push({ app: app, mode: "", until: Number(view.island.mutedApps[app]) || 0 })
            })
            Model.modes.forEach(function(m) {
              Object.keys(view.island.modeMuted[m.value] || {}).sort().forEach(function(app) {
                out.push({ app: app, mode: m.value, label: m.label, until: 0 })
              })
            })
            return out
          }
          width: parent.width
          height: mutedTitle.y + mutedTitle.height + island.s(6)
                  + (entries.length === 0 ? mutedNone.height : mutedFlow.height) + island.s(9)
          radius: island.innerRadius
          color: Util.alpha(island.fg, 0.05)
          clip: true

          Text {
            id: mutedTitle
            x: island.s(12)
            y: island.s(8)
            text: "Muted apps"
            textFormat: Text.PlainText
            renderType: Text.NativeRendering
            font.family: island.textFamily
            font.pixelSize: island.f(12)
            color: island.fg
          }

          Text {
            id: mutedNone
            visible: mutedCard.entries.length === 0
            x: island.s(12)
            anchors.top: mutedTitle.bottom
            anchors.topMargin: island.s(4)
            width: parent.width - island.s(24)
            wrapMode: Text.WordWrap
            text: "None. To mute one, open the inbox and use the bell on its notification."
            textFormat: Text.PlainText
            renderType: Text.NativeRendering
            font.family: island.textFamily
            font.pixelSize: island.f(11)
            color: island.fgDim
          }

          Flow {
            id: mutedFlow
            visible: mutedCard.entries.length > 0
            x: island.s(10)
            anchors.top: mutedTitle.bottom
            anchors.topMargin: island.s(6)
            width: parent.width - island.s(20)
            spacing: island.s(6)

            Repeater {
              model: mutedCard.entries

              Rectangle {
                id: chip
                required property var modelData
                height: island.s(22)
                width: chipText.implicitWidth + island.s(34)
                radius: height / 2
                color: Util.alpha(island.fg, chipMouse.containsMouse ? 0.16 : 0.09)

                Behavior on color { ColorAnimation { duration: Style.duration(120) } }

                Text {
                  id: chipText
                  x: island.s(10)
                  anchors.verticalCenter: parent.verticalCenter
                  text: chip.modelData.app + (chip.modelData.mode !== "" ? "  ·  in " + chip.modelData.label
                    : (chip.modelData.until > 0 ? "  ·  " + Model.untilLabel(chip.modelData.until, view.now) : ""))
                  textFormat: Text.PlainText
                  renderType: Text.NativeRendering
                  font.family: island.textFamily
                  font.pixelSize: island.f(11)
                  color: island.fg
                }

                Text {
                  anchors.right: parent.right
                  anchors.rightMargin: island.s(9)
                  anchors.verticalCenter: parent.verticalCenter
                  text: "󰅖"
                  textFormat: Text.PlainText
                  renderType: Text.NativeRendering
                  font.family: island.fontFamily
                  font.pixelSize: island.f(10)
                  color: island.fgDim
                }

                MouseArea {
                  id: chipMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (chip.modelData.mode !== "") view.island.unmuteInMode(chip.modelData.mode, chip.modelData.app)
                    else view.island.unmuteApp(chip.modelData.app)
                  }
                }
              }
            }
          }
        }
      }

      // ------------------------------------------------------------ Side
      Column {
        id: sidePage
        width: frame.width
        spacing: view.rowGap
        enabled: view.page === 4

        SettingRow {
          island: view.island
          label: "Side panel"
          Caption {
            text: view.island.sideState === "out" ? "docked on the right edge"
              : (view.island.sideState === "tucked" ? "tucked away at the edge" : "the island, popped out and docked")
          }
          Toggle {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            checked: view.island.sideOpen
            onToggled: function(value) { view.island.sideDo(value ? "open" : "close") }
          }
        }

        // Tucked away (the arrow in its corner), what brings it back.
        SettingRow {
          island: view.island
          label: "Edge"
          Caption { text: view.island.sideEdge ? "touch it to bring a hidden panel back" : "click the sliver to bring it back" }
          Toggle {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            checked: view.island.sideEdge
            onToggled: function(value) { view.island.changeSetting("sideEdge", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Clock"
          Segmented {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            options: Model.clockFaces
            value: view.island.sideClock
            onPicked: function(value) { view.island.changeSetting("sideClock", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Show"
          Caption { text: "Seconds" }
          Toggle {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            checked: view.island.sideSeconds
            onToggled: function(value) { view.island.changeSetting("sideSeconds", value) }
          }
          Caption { text: "Calendar" }
          Toggle {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            checked: view.island.sideCalendar
            onToggled: function(value) { view.island.changeSetting("sideCalendar", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Width"
          SliderBar {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            from: Model.sideWidthRange.min; to: Model.sideWidthRange.max; step: 10
            value: view.island.sideWidth
            suffix: " px"
            onMoved: function(value) { view.island.changeSetting("sideWidth", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Windows"
          Caption { text: view.island.sidePush ? "stop at it" : "it lies over them" }
          Segmented {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            options: [{ label: "Make room", value: true }, { label: "Under", value: false }]
            value: view.island.sidePush
            onPicked: function(value) { view.island.changeSetting("sidePush", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "When empty"
          Caption { text: view.island.sideGame ? "a minefield to play" : "" }
          Segmented {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            options: [{ label: "Minefield", value: true }, { label: "Nothing", value: false }]
            value: view.island.sideGame
            onPicked: function(value) { view.island.changeSetting("sideGame", value) }
          }
        }
      }

      // -------------------------------------------------------- Calendar
      Column {
        id: calendarPage
        width: frame.width
        spacing: view.rowGap
        enabled: view.page === 5

        // Add one by its link, see what is wrong with one, remove one.
        CalendarSources {
          island: view.island
          active: view.page === 5
          width: parent.width
          pickerHeight: island.s(176)
          height: Math.min(implicitHeight, island.s(176))
        }

        SettingRow {
          island: view.island
          label: "Next meeting"
          Caption { text: "in the island as it nears" }
          Toggle {
            id: meetingToggle
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            checked: view.island.setting("calendar", true) !== false
            onToggled: function(value) { view.island.changeSetting("calendar", value) }
          }
        }

        SettingRow {
          island: view.island
          label: "Heads-up"
          available: meetingToggle.checked
          SliderBar {
            anchors.verticalCenter: parent.verticalCenter
            island: view.island
            from: 5; to: 60; step: 5
            value: Math.max(5, Math.min(60, Number(view.island.setting("calendarLeadMinutes", 15)) || 15))
            suffix: " min"
            onMoved: function(value) { view.island.changeSetting("calendarLeadMinutes", value) }
          }
        }
      }

      // ------------------------------------------------------------ Mail
      // The mailboxes and what counts as important; "Add a mailbox" turns
      // the page over to the form for one. It scrolls where the mailboxes
      // are more than the panel is tall.
      Flickable {
        id: mailPage
        width: frame.width
        height: frame.height
        // What the panel is asked to grow to (see "wanted").
        implicitHeight: mailBody.implicitHeight
        contentWidth: width
        contentHeight: mailBody.implicitHeight
        clip: true
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height + 1
        enabled: view.page === 6
        readonly property bool here: view.page === 6
        readonly property var mail: view.island.mail
        // The form for another mailbox is showing instead of the list.
        property bool adding: false
        onAddingChanged: {
          contentY = 0
          if (adding) newAddress.take()
          else view.island.fieldFocused = false
        }
        onHereChanged: if (!here) adding = false

        function addMailbox() {
          if (mailPage.mail.adding) return
          mailPage.mail.add(newAddress.text, newServer.text, newPassword.text)
          // Handed over or not, a password does not stay in the field.
          newPassword.clear()
        }

        function leaveForm() {
          mailPage.adding = false
          mailPage.mail.addProblem = ""
          newAddress.clear()
          newServer.clear()
          newPassword.clear()
        }

        Connections {
          target: mailPage.mail
          function onKept(key) { mailPage.leaveForm() }
        }

        // Where it is in a list longer than the panel.
        Rectangle {
          parent: mailPage
          visible: mailPage.interactive
          x: mailPage.width - width
          y: mailPage.height * mailPage.visibleArea.yPosition
          width: island.s(2)
          height: Math.max(island.s(12), mailPage.height * mailPage.visibleArea.heightRatio)
          radius: width / 2
          color: Util.alpha(island.fg, 0.28)
        }

        Column {
          id: mailBody
          width: mailPage.width

          // ------------------------------------------------- the list
          Column {
            id: listFace
            width: parent.width
            spacing: view.rowGap
            visible: !mailPage.adding

            // Where they stand together, or what is in the way.
            Text {
              readonly property var line: mailPage.mail.line
              x: island.s(4)
              width: parent.width - island.s(8)
              wrapMode: Text.WordWrap
              maximumLineCount: 2
              elide: Text.ElideRight
              text: line.text
              textFormat: Text.PlainText
              renderType: Text.NativeRendering
              font.family: island.textFamily
              font.pixelSize: island.f(10)
              font.weight: line.tone === "bad" ? Font.DemiBold : Font.Normal
              lineHeight: 1.15
              color: line.tone === "bad" ? island.urgentColor
                : (line.tone === "good" ? island.greenColor : island.fgDim)
            }

            SettingRow {
              island: view.island
              label: "Important mail"
              RowButton {
                label: "Check now"
                visible: mailPage.mail.ready
                live: !mailPage.mail.busy
                onClicked: mailPage.mail.check()
              }
              Toggle {
                id: mailToggle
                anchors.verticalCenter: parent.verticalCenter
                island: view.island
                checked: view.island.setting("mail", false) === true
                onToggled: function(value) { view.island.changeSetting("mail", value) }
              }
            }

            // The mailboxes being watched, each with where it stands and
            // its own ×. One that wants something says so in full, and
            // takes its password right there.
            Repeater {
              model: mailPage.mail.rows

              Rectangle {
                id: boxRow
                required property var modelData
                readonly property var box: modelData
                readonly property bool bad: box.line.tone === "bad" || box.saveFailed
                readonly property bool open: box.wantsCare || box.saving || box.saveFailed
                width: listFace.width
                height: boxHead.height + (open ? boxMore.height : 0)
                radius: island.innerRadius
                color: Util.alpha(bad ? island.urgentColor : island.fg, bad ? 0.1 : 0.05)

                function keepPassword() {
                  if (!boxRow.box.savePassword(boxPassword.text)) return
                  boxPassword.clear()
                  view.island.fieldFocused = false
                }

                Item {
                  id: boxHead
                  width: parent.width
                  height: island.s(31)

                  Rectangle {
                    id: boxDot
                    x: island.s(12)
                    anchors.verticalCenter: parent.verticalCenter
                    width: island.s(6)
                    height: width
                    radius: width / 2
                    color: boxRow.bad ? island.urgentColor
                      : (boxRow.box.line.tone === "good" ? island.greenColor
                      : (boxRow.box.line.tone === "busy" ? island.accentColor : Util.alpha(island.fg, 0.3)))
                  }

                  Text {
                    anchors.left: boxDot.right
                    anchors.leftMargin: island.s(8)
                    anchors.right: boxBrief.left
                    anchors.rightMargin: island.s(10)
                    anchors.verticalCenter: parent.verticalCenter
                    text: boxRow.box.label
                    elide: Text.ElideMiddle
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    font.family: island.textFamily
                    font.pixelSize: island.f(12)
                    color: island.fg
                  }

                  Text {
                    id: boxBrief
                    anchors.right: boxRemove.left
                    anchors.rightMargin: island.s(4)
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, boxHead.width * 0.5)
                    horizontalAlignment: Text.AlignRight
                    text: boxRow.box.brief
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    font.family: island.textFamily
                    font.pixelSize: island.f(10)
                    font.weight: boxRow.bad ? Font.DemiBold : Font.Normal
                    color: boxRow.bad ? island.urgentColor : island.fgDim
                  }

                  IconButton {
                    id: boxRemove
                    anchors.right: parent.right
                    anchors.rightMargin: island.s(2)
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: "󰅖"
                    glyphSize: island.f(10)
                    color: island.fg
                    fontFamily: island.fontFamily
                    onClicked: mailPage.mail.remove(boxRow.box.key)
                  }
                }

                Column {
                  id: boxMore
                  visible: boxRow.open
                  x: island.s(12)
                  y: boxHead.height - island.s(4)
                  width: parent.width - island.s(20)
                  spacing: island.s(6)
                  bottomPadding: island.s(8)

                  Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    text: boxRow.box.saveFailed ? "The keyring did not take the password. Is it unlocked?"
                      : (boxRow.box.saving ? "Saving the password in your keyring…" : boxRow.box.line.text)
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    font.family: island.textFamily
                    font.pixelSize: island.f(10)
                    lineHeight: 1.15
                    color: boxRow.bad ? island.urgentColor : island.fgDim
                  }

                  Item {
                    visible: boxRow.box.wantsPassword
                    width: parent.width
                    height: island.s(23)

                    FieldBox {
                      id: boxPassword
                      island: view.island
                      active: mailPage.here && !mailPage.adding
                      secret: true
                      width: parent.width - boxSave.width - island.s(8)
                      placeholder: "Paste its app password"
                      onAccepted: boxRow.keepPassword()
                    }
                    RowButton {
                      id: boxSave
                      anchors.right: parent.right
                      label: "Save"
                      live: boxPassword.text !== "" && !boxRow.box.saving
                      onClicked: boxRow.keepPassword()
                    }
                  }
                }
              }
            }

            // The way to the form for another one.
            Rectangle {
              readonly property bool full: mailPage.mail.rows.length >= Model.mailBoxesMax
              width: parent.width
              height: island.s(31)
              radius: island.innerRadius
              color: Util.alpha(island.fg, addMouse.containsMouse && !full ? 0.1 : 0.05)
              opacity: full ? 0.4 : 1

              Text {
                anchors.left: parent.left
                anchors.leftMargin: island.s(12)
                anchors.verticalCenter: parent.verticalCenter
                text: mailPage.mail.rows.length > 0 ? "Add another mailbox" : "Add a mailbox"
                textFormat: Text.PlainText
                renderType: Text.NativeRendering
                font.family: island.textFamily
                font.pixelSize: island.f(12)
                color: island.fg
              }

              Text {
                anchors.right: parent.right
                anchors.rightMargin: island.s(12)
                anchors.verticalCenter: parent.verticalCenter
                text: "󰐕"
                textFormat: Text.PlainText
                renderType: Text.NativeRendering
                font.family: island.fontFamily
                font.pixelSize: island.f(12)
                color: island.accentColor
              }

              MouseArea {
                id: addMouse
                anchors.fill: parent
                enabled: !parent.full
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: mailPage.adding = true
              }
            }

            SettingRow {
              island: view.island
              label: "Counts"
              Caption { text: "Marked important" }
              Toggle {
                anchors.verticalCenter: parent.verticalCenter
                island: view.island
                checked: view.island.setting("mailImportant", true) !== false
                onToggled: function(value) { view.island.changeSetting("mailImportant", value) }
              }
              Caption { text: "Starred" }
              Toggle {
                anchors.verticalCenter: parent.verticalCenter
                island: view.island
                checked: view.island.setting("mailStarred", true) !== false
                onToggled: function(value) { view.island.changeSetting("mailStarred", value) }
              }
            }

            SettingRow {
              island: view.island
              label: "Always from"
              FieldBox {
                island: view.island
                active: mailPage.here
                width: island.s(270)
                placeholder: "boss@work.com, @family.org"
                text: Model.mailSenders(view.island.setting("mailSenders", [])).join(", ")
                onCommitted: function(text) {
                  var next = Model.mailSenders(text)
                  if (JSON.stringify(next) !== JSON.stringify(Model.mailSenders(view.island.setting("mailSenders", []))))
                    view.island.changeSetting("mailSenders", next)
                }
              }
            }

            SettingRow {
              island: view.island
              label: "Check every"
              SliderBar {
                anchors.verticalCenter: parent.verticalCenter
                island: view.island
                from: 2; to: 30; step: 1
                value: Math.max(2, Math.min(30, Number(view.island.setting("mailEvery", 5)) || 5))
                suffix: " min"
                onMoved: function(value) { view.island.changeSetting("mailEvery", value) }
              }
            }
          }

          // ------------------------------------------------- the form
          Column {
            id: addFace
            width: parent.width
            spacing: view.rowGap
            visible: mailPage.adding

            SettingRow {
              island: view.island
              label: "Address"
              FieldBox {
                id: newAddress
                island: view.island
                active: mailPage.here && mailPage.adding
                width: island.s(270)
                placeholder: "you@example.com"
                // What was wrong with the last try is no longer news.
                onTextChanged: if (mailPage.mail.addProblem !== "") mailPage.mail.addProblem = ""
              }
            }

            SettingRow {
              island: view.island
              label: "Server"
              FieldBox {
                id: newServer
                island: view.island
                active: mailPage.here && mailPage.adding
                width: island.s(270)
                // Known for the big providers; any other has to be said.
                placeholder: Model.mailHostFor(newAddress.text.trim()) || "imap.example.com"
                onTextChanged: if (mailPage.mail.addProblem !== "") mailPage.mail.addProblem = ""
              }
            }

            SettingRow {
              island: view.island
              label: "App password"
              FieldBox {
                id: newPassword
                island: view.island
                active: mailPage.here && mailPage.adding
                secret: true
                width: island.s(270)
                placeholder: "Paste it here"
                onAccepted: mailPage.addMailbox()
              }
            }

            // What kind of password it wants, or what was wrong.
            Text {
              readonly property bool wrong: mailPage.mail.addProblem !== "" && !mailPage.mail.adding
              x: island.s(4)
              width: parent.width - island.s(8)
              wrapMode: Text.WordWrap
              maximumLineCount: 3
              elide: Text.ElideRight
              text: mailPage.mail.adding ? "Saving the password in your keyring…"
                : (wrong ? mailPage.mail.addProblem : Model.mailHint(newAddress.text.trim()))
              textFormat: Text.PlainText
              renderType: Text.NativeRendering
              font.family: island.textFamily
              font.pixelSize: island.f(10)
              font.weight: wrong ? Font.DemiBold : Font.Normal
              lineHeight: 1.15
              color: wrong ? island.urgentColor : island.fgDim
            }

            SettingRow {
              island: view.island
              label: ""
              RowButton {
                label: "Cancel"
                onClicked: mailPage.leaveForm()
              }
              RowButton {
                label: "Add mailbox"
                live: newAddress.text.trim() !== "" && !mailPage.mail.adding
                onClicked: mailPage.addMailbox()
              }
            }
          }
        }
      }
    }
  }

  // ---------------------------------------------------------------- footer
  // Under every page: which version this is, and the way to a newer one.
  Item {
    id: foot
    readonly property var updates: view.island.updates
    readonly property var line: updates.line
    x: view.pad
    y: parent.height - view.pad - height + island.s(3)
    width: parent.width - view.pad * 2
    height: island.s(22)

    Text {
      anchors.left: parent.left
      anchors.leftMargin: island.s(12)
      anchors.right: footControls.left
      anchors.rightMargin: island.s(10)
      anchors.verticalCenter: parent.verticalCenter
      text: foot.line.text !== "" ? foot.line.text
        : foot.updates.name + (foot.updates.version ? "  " + foot.updates.version : "")
      elide: Text.ElideRight
      textFormat: Text.PlainText
      renderType: Text.NativeRendering
      font.family: island.textFamily
      font.pixelSize: island.f(11)
      color: foot.line.tone === "bad" ? island.urgentColor
        : (foot.line.tone === "good" ? island.greenColor : island.fgDim)

      Behavior on color { ColorAnimation { duration: Style.duration(140) } }
    }

    Row {
      id: footControls
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      height: parent.height
      spacing: island.s(10)

      Caption { text: "Automatic" }
      Toggle {
        anchors.verticalCenter: parent.verticalCenter
        island: view.island
        checked: foot.updates.automatic
        onToggled: function(value) { view.island.changeSetting("autoUpdate", value) }
      }

      Rectangle {
        id: footButton
        readonly property bool live: foot.line.action !== "" && !foot.updates.busy
        anchors.verticalCenter: parent.verticalCenter
        width: footLabel.implicitWidth + island.s(22)
        height: island.s(22)
        radius: Math.min(height / 2, island.innerRadius)
        color: Util.alpha(island.accentColor, !live ? 0.1 : (footMouse.pressed ? 0.34 : (footMouse.containsMouse ? 0.26 : 0.18)))
        opacity: live ? 1 : 0.55

        Behavior on color { ColorAnimation { duration: Style.duration(120) } }
        Behavior on opacity { NumberAnimation { duration: Style.duration(140) } }

        Text {
          id: footLabel
          anchors.centerIn: parent
          text: foot.line.action === "restart" ? "Restart to finish"
            : (foot.line.tone === "bad" ? "Try again" : "Check for updates")
          textFormat: Text.PlainText
          renderType: Text.NativeRendering
          font.family: island.textFamily
          font.pixelSize: island.f(11)
          font.weight: Font.DemiBold
          color: island.accentColor
        }

        MouseArea {
          id: footMouse
          anchors.fill: parent
          enabled: footButton.live
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: foot.updates.act()
        }
      }
    }
  }

  // What a mode means, while the pointer is on it.
  ModeTip {
    island: view.island
    over: view.page === 3 ? modeSeg.hoverIndex : -1
    x: frame.x
    y: frame.y + modeRow.height + island.s(4)
    width: frame.width
  }
}
