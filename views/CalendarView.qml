import QtQuick
import qs.Commons
import "../IslandModel.js" as Model

// The calendar: a month on the left (today filled, the selected day ringed,
// a dot under days with events) and, on the right, the selected day's
// events followed by those of the six days after it, each event in its
// calendar's color. Click an event to open its meeting link. The + button
// (or the empty state) opens the pane where calendars are added and removed.
Item {
  id: view

  property var island: null
  readonly property var cal: island.calendar
  readonly property int pad: island.s(18)

  readonly property date today: new Date()
  property int year: today.getFullYear()
  property int monthIndex: today.getMonth()
  property double selected: new Date(today.getFullYear(), today.getMonth(), today.getDate()).getTime()
  readonly property bool adding: island.calendarAdding

  readonly property var days: cal.month(year, monthIndex)
  readonly property var dayEvents: days[Model.dayKey(selected)] || []
  readonly property bool hasCalendars: cal.sources.length > 0
  // The day picked and the six after it, as rows. The first day is named
  // above the list, so its heading is left out; when it holds nothing, a
  // line says so.
  readonly property var weekRows: {
    var d = new Date(selected)
    var to = new Date(d.getFullYear(), d.getMonth(), d.getDate() + Model.agendaDays).getTime()
    var rows = Model.agendaRows(cal.range(selected, to), selected, today.getTime())
    var first = rows.shift()
    if (first && first.count === 0) rows.unshift({ kind: "free" })
    return rows
  }
  function dayText(row) {
    if (row.offset === 0) return "Today"
    if (row.offset === 1) return "Tomorrow"
    return Qt.locale().toString(new Date(row.time), "dddd d")
  }

  // Monday or Sunday first, whatever the locale says.
  readonly property int firstWeekday: Qt.locale().firstDayOfWeek % 7
  readonly property int leadingBlanks: (new Date(year, monthIndex, 1).getDay() - firstWeekday + 7) % 7

  // Back to today whenever it is opened.
  onVisibleChanged: {
    if (!visible) return
    var t = new Date()
    year = t.getFullYear()
    monthIndex = t.getMonth()
    selected = new Date(t.getFullYear(), t.getMonth(), t.getDate()).getTime()
  }

  function shiftMonth(delta) {
    var d = new Date(year, monthIndex + delta, 1)
    year = d.getFullYear()
    monthIndex = d.getMonth()
  }

  function timeText(t) {
    return Qt.formatDateTime(new Date(t), island.clockFormat.indexOf("AP") !== -1 ? "h:mm AP" : "HH:mm")
  }

  // ------------------------------------------------------------ month grid
  Item {
    id: monthPane
    x: view.pad
    y: view.pad
    width: island.s(7 * 32)
    height: parent.height - view.pad * 2

    Item {
      id: header
      width: parent.width
      height: island.s(26)

      Text {
        anchors.left: parent.left
        anchors.leftMargin: island.s(4)
        anchors.verticalCenter: parent.verticalCenter
        text: Qt.locale().standaloneMonthName(view.monthIndex) + " " + view.year
        textFormat: Text.PlainText
        renderType: Text.NativeRendering
        font.family: island.textFamily
        font.pixelSize: island.f(14)
        font.weight: Font.DemiBold
        color: island.fg
      }

      Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter

        IconButton {
          glyph: "󰅁"
          glyphSize: island.f(13)
          color: island.fg
          fontFamily: island.fontFamily
          onClicked: view.shiftMonth(-1)
        }

        IconButton {
          glyph: "󰅂"
          glyphSize: island.f(13)
          color: island.fg
          fontFamily: island.fontFamily
          onClicked: view.shiftMonth(1)
        }
      }
    }

    Row {
      id: weekdays
      y: header.height + island.s(6)

      Repeater {
        model: 7

        Text {
          required property int index
          width: island.s(32)
          horizontalAlignment: Text.AlignHCenter
          text: Qt.locale().dayName((view.firstWeekday + index) % 7, Locale.NarrowFormat)
          textFormat: Text.PlainText
          renderType: Text.NativeRendering
          font.family: island.textFamily
          font.pixelSize: island.f(10)
          color: island.fgDim
        }
      }
    }

    Grid {
      y: weekdays.y + weekdays.height + island.s(4)
      columns: 7

      Repeater {
        model: 42

        Item {
          id: cell
          required property int index
          readonly property date date: new Date(view.year, view.monthIndex, 1 - view.leadingBlanks + index)
          readonly property double time: date.getTime()
          readonly property bool inMonth: date.getMonth() === view.monthIndex
          readonly property bool isToday: Model.dayKey(time) === Model.dayKey(Date.now())
          readonly property bool isSelected: time === view.selected
          readonly property var events: view.days[Model.dayKey(time)]
          readonly property bool busy: !!events
          // How much of an eight-hour day is booked: 0 to 1.
          readonly property real load: busy ? Model.dayLoad(events, time) : 0

          width: island.s(32)
          height: island.s(26)

          // The more of the day is booked, the darker it is.
          Rectangle {
            visible: cell.load > 0 && !cell.isToday
            anchors.centerIn: parent
            width: island.s(24)
            height: width
            radius: width / 2
            color: Util.alpha("#000000", Model.loadShade(cell.load, Model.isLightColor(String(island.surface))))
            opacity: cell.inMonth ? 1 : 0.4
          }

          Rectangle {
            anchors.centerIn: parent
            width: island.s(24)
            height: width
            radius: width / 2
            color: cell.isToday ? Qt.tint(island.accentColor, Util.alpha("#000000", 0.3 * cell.load))
              : (dayMouse.containsMouse ? Util.alpha(island.fg, 0.1) : "transparent")
            border.width: cell.isSelected && !cell.isToday ? Math.max(1, island.s(1.5)) : 0
            border.color: island.accentColor
          }

          Text {
            anchors.centerIn: parent
            text: cell.date.getDate()
            textFormat: Text.PlainText
            renderType: Text.NativeRendering
            font.family: island.fontFamily
            font.pixelSize: island.f(11)
            font.bold: cell.isToday || cell.isSelected
            font.features: { "tnum": 1 }
            color: cell.isToday ? island.surface : island.fg
            opacity: cell.inMonth ? 1 : 0.3
          }

          Rectangle {
            visible: cell.busy
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: island.s(0)
            width: island.s(4)
            height: width
            radius: width / 2
            color: cell.isToday ? island.fg : island.orangeColor
            opacity: cell.inMonth ? 1 : 0.4
          }

          MouseArea {
            id: dayMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              view.selected = cell.time
              island.calendarAdding = false
              if (!cell.inMonth) view.shiftMonth(cell.date < new Date(view.year, view.monthIndex, 1) ? -1 : 1)
            }
          }
        }
      }
    }
  }

  // ----------------------------------------------------------- right column
  Item {
    id: side
    anchors.left: monthPane.right
    anchors.leftMargin: island.s(16)
    anchors.right: parent.right
    anchors.rightMargin: view.pad
    y: view.pad
    height: parent.height - view.pad * 2

    Item {
      id: sideHeader
      width: parent.width
      height: island.s(26)

      Text {
        anchors.left: parent.left
        anchors.right: addButton.left
        anchors.verticalCenter: parent.verticalCenter
        text: view.adding ? "Calendars" : Qt.formatDate(new Date(view.selected), "dddd d")
        elide: Text.ElideRight
        textFormat: Text.PlainText
        renderType: Text.NativeRendering
        font.family: island.textFamily
        font.pixelSize: island.f(13)
        font.weight: Font.DemiBold
        color: island.fg
      }

      IconButton {
        id: addButton
        anchors.right: parent.right
        // The cog and the way out to the side panel have the island's
        // corner; this sits beside them.
        anchors.rightMargin: island.s(56)
        anchors.verticalCenter: parent.verticalCenter
        // A warning while one of the calendars is not working.
        readonly property bool alert: !view.adding && view.cal.broken.length > 0
        glyph: view.adding ? "󰅖" : (alert ? "󰀦" : "󰐕")
        glyphSize: island.f(13)
        color: alert ? island.urgentColor : island.fg
        fontFamily: island.fontFamily
        onClicked: island.calendarAdding = !island.calendarAdding
      }
    }

    // --- the day's events, then the six days after it
    ListView {
      visible: !view.adding
      y: sideHeader.height + island.s(6)
      width: parent.width
      height: parent.height - y
      clip: true
      spacing: island.s(4)
      boundsBehavior: Flickable.StopAtBounds
      model: view.hasCalendars ? view.weekRows : []

      delegate: Item {
        id: slot
        required property var modelData
        readonly property bool heading: modelData.kind === "day"
        readonly property bool free: modelData.kind === "free"
        width: ListView.view.width
        height: island.s(heading ? 24 : (free ? 26 : 40))

        // A day after the one picked.
        Text {
          id: dayName
          visible: slot.heading
          x: island.s(2)
          anchors.bottom: parent.bottom
          anchors.bottomMargin: island.s(2)
          text: slot.heading ? view.dayText(slot.modelData) : ""
          textFormat: Text.PlainText
          renderType: Text.NativeRendering
          font.family: island.textFamily
          font.pixelSize: island.f(11)
          font.weight: Font.DemiBold
          color: island.fgDim
        }

        Text {
          readonly property string booked: slot.heading ? Model.bookedText(slot.modelData.booked) : ""
          visible: slot.heading
          anchors.right: parent.right
          anchors.rightMargin: island.s(2)
          anchors.baseline: dayName.baseline
          text: !slot.heading ? "" : (slot.modelData.count === 0 ? "Free" : (booked !== "" ? booked + " booked" : ""))
          textFormat: Text.PlainText
          renderType: Text.NativeRendering
          font.family: island.fontFamily
          font.pixelSize: island.f(10)
          font.features: { "tnum": 1 }
          color: Util.alpha(island.fg, 0.45)
        }

        // The day picked holds nothing.
        Text {
          visible: slot.free
          x: island.s(2)
          anchors.verticalCenter: parent.verticalCenter
          text: "Nothing scheduled"
          textFormat: Text.PlainText
          renderType: Text.NativeRendering
          font.family: island.textFamily
          font.pixelSize: island.f(12)
          color: island.fgDim
        }

        Rectangle {
          id: eventRow
          readonly property var ev: slot.modelData.event || ({})
          readonly property bool past: !ev.allDay && ev.end < Date.now()
          visible: slot.modelData.kind === "event"
          anchors.fill: parent
          radius: island.s(12)
          color: Util.alpha(island.fg, eventMouse.containsMouse && ev.url ? 0.1 : 0.05)
          opacity: past ? 0.5 : 1

          Rectangle {
            x: island.s(8)
            anchors.verticalCenter: parent.verticalCenter
            width: island.s(3)
            height: parent.height - island.s(16)
            radius: width / 2
            color: island.eventColor(eventRow.ev)
          }

          Column {
            x: island.s(18)
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - island.s(26)
            spacing: island.s(1)

            Text {
              width: parent.width
              text: eventRow.ev.title || "Busy"
              elide: Text.ElideRight
              textFormat: Text.PlainText
              renderType: Text.NativeRendering
              font.family: island.textFamily
              font.pixelSize: island.f(12)
              font.weight: Font.DemiBold
              color: island.fg
            }

            Text {
              text: eventRow.ev.allDay ? "All day"
                : view.timeText(eventRow.ev.start) + " – " + view.timeText(eventRow.ev.end)
              textFormat: Text.PlainText
              renderType: Text.NativeRendering
              font.family: island.textFamily
              font.pixelSize: island.f(10)
              color: island.fgDim
            }
          }

          Text {
            visible: !!eventRow.ev.url
            anchors.right: parent.right
            anchors.rightMargin: island.s(10)
            anchors.verticalCenter: parent.verticalCenter
            text: "󰏌"
            textFormat: Text.PlainText
            renderType: Text.NativeRendering
            font.family: island.fontFamily
            font.pixelSize: island.f(12)
            color: island.accentColor
          }

          MouseArea {
            id: eventMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: eventRow.ev.url ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: if (eventRow.ev.url) island.openLink(eventRow.ev.url)
          }
        }
      }
    }

    Text {
      visible: !view.adding && !view.hasCalendars
      y: sideHeader.height + island.s(30)
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.WordWrap
      text: "No calendar added yet.\nTap + to add one."
      textFormat: Text.PlainText
      renderType: Text.NativeRendering
      font.family: island.textFamily
      font.pixelSize: island.f(12)
      color: island.fgDim
    }

    // A calendar was just added. (One that failed says so in the pane.)
    Text {
      visible: !view.adding && !!view.cal.lastResult
      anchors.bottom: parent.bottom
      width: parent.width
      wrapMode: Text.WordWrap
      maximumLineCount: 2
      elide: Text.ElideRight
      text: view.cal.lastResult ? view.cal.lastResult.text : ""
      textFormat: Text.PlainText
      renderType: Text.NativeRendering
      font.family: island.textFamily
      font.pixelSize: island.f(10)
      font.weight: Font.DemiBold
      color: view.cal.lastResult && view.cal.lastResult.ok ? island.greenColor : island.urgentColor
    }

    // --- add / remove calendars
    CalendarSources {
      visible: view.adding
      island: view.island
      y: sideHeader.height + island.s(6)
      width: parent.width
      height: parent.height - y
      pickerHeight: height
    }
  }
}
