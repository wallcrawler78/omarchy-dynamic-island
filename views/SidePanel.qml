import QtQuick
import Quickshell
import qs.Commons
import "../IslandModel.js" as Model

// What the side panel holds, top to bottom: the notifications (with the
// mode switch under their header, and what is playing under that), the
// reminders still to come, the month, and the clock at the foot. The day's
// events give way first when the panel is short, then the month.
//
// The month can be turned over for the week to come: it goes to the top of
// the panel as a strip of seven days, and leaves their events laid out
// behind it where the notifications were. Turned back, it takes them up
// again on its way home.
Item {
  id: panel

  property var island: null
  readonly property int pad: island.s(14)
  readonly property int gap: island.s(Model.sideGap)
  // In the panel's own unscaled pixels, to ask the model what fits.
  readonly property real unit: Math.max(0.01, island.s(1000) / 1000)

  readonly property string faceName: island.sideClock
  readonly property var faceInfo: Model.clockFaceInfo(faceName)
  readonly property var layout: Model.sideLayout(height / unit, {
    clock: faceInfo.h,
    calendar: island.sideCalendar,
    weeks: month.weeks,
    events: month.dayEvents.length,
    media: island.hasMedia,
    reminders: island.reminders.length
  })

  // ------------------------------------------------------------- the week
  // `slide` is how far the month has gone up the panel (0: in its place),
  // `turn` how far over it is (0: the month facing, 1: the week).
  readonly property bool weekOpen: island.sideWeek && layout.calendar
  property real slide: weekOpen ? 1 : 0
  property real turn: weekOpen ? 1 : 0
  // It pulls away, runs, and draws up: quick to answer, with the weight of
  // something that is carrying a load.
  Behavior on slide {
    NumberAnimation {
      duration: Style.duration(panel.weekOpen ? 720 : 580)
      easing.type: Easing.Bezier
      easing.bezierCurve: [0.3, 0.0, 0.15, 1.0, 1.0, 1.0]
    }
  }
  Behavior on turn {
    NumberAnimation { duration: Style.duration(panel.weekOpen ? 500 : 420); easing.type: Easing.InOutSine }
  }
  // The week is there to be seen, on its way or arrived.
  readonly property bool weekLive: weekOpen || slide > 0.001
  // The rows move only while the card does, and a little after it.
  Timer { id: settle; interval: Style.duration(1150) + 60 }
  // On its way the card passes over what is in the panel, so it is solid
  // then; at rest it is the glass the other cards are.
  readonly property real solid: settle.running ? 1 : 0
  // The days it shows are the ones from the day picked when it turned.
  property double weekStart: 0
  onWeekOpenChanged: {
    if (weekOpen) weekStart = month.selected
    settle.restart()
  }
  onVisibleChanged: if (!visible) island.showWeek(false)

  readonly property double todayStart: {
    var d = clock.date
    return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
  }
  readonly property var weekDays: {
    if (!weekLive || !(weekStart > 0)) return ({})
    var d = new Date(weekStart)
    return island.calendar.range(weekStart, new Date(d.getFullYear(), d.getMonth(), d.getDate() + Model.agendaDays).getTime())
  }
  // No calendar to read, or none that works: said once, above the days.
  readonly property string weekNote: !month.hasCalendars ? "󰃭  Add a calendar"
    : (month.noneWorking ? "󰀦  Your calendar link isn't working" : "")
  readonly property var weekRows: {
    if (!weekLive || !(weekStart > 0)) return []
    var rows = Model.agendaRows(weekDays, weekStart, todayStart)
    return weekNote !== "" ? [{ kind: "note" }].concat(rows) : rows
  }

  readonly property real monthH: island.s(Model.sideCalendarHeight(layout, month.weeks))
  readonly property real weekH: island.s(Model.sideWeekCard)
  // Where the list starts: under the modes, and under what is playing.
  readonly property real topY: (media.visible ? media.y + media.height : modes.y + modes.height) + island.s(8)
  // The foot of the month's own place, above the clock.
  readonly property real restBottom: height - pad - (layout.clock ? clockCard.height + gap : 0)
  // The line the card turns about, and its tail: what it has passed is laid.
  readonly property real axisY: restBottom - monthH / 2 + (topY + weekH / 2 - restBottom + monthH / 2) * slide
  readonly property real tail: restBottom + (topY + weekH - restBottom) * slide
  readonly property real angle: 180 * turn
  readonly property real eye: island.s(640)

  // Something new while the week is up and nobody is at the panel: back to
  // the notifications, so it is seen.
  HoverHandler { id: over }
  readonly property int waiting: island.inbox.length
  property int waitingWas: 0
  onWaitingChanged: {
    if (waiting > waitingWas && island.sideWeek && !over.hovered) island.showWeek(false)
    waitingWas = waiting
  }
  Component.onCompleted: waitingWas = waiting

  // A light, modern cut for the big numerals when the system has one.
  readonly property string numerals: {
    var have = Qt.fontFamilies()
    var wanted = ["Inter", "Inter Variable", "Adwaita Sans", "Noto Sans"]
    var i
    for (i = 0; i < wanted.length; i++) if (have.indexOf(wanted[i]) !== -1) return wanted[i]
    return island.textFamily
  }

  SystemClock {
    id: clock
    enabled: panel.visible
    precision: panel.island.sideSeconds && panel.layout.clock ? SystemClock.Seconds : SystemClock.Minutes
  }

  // A place of its own: clicks do not fall through to the windows behind,
  // and the wheel scrolls nothing but the list.
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    onWheel: function(wheel) { wheel.accepted = true }
  }

  // ---------------------------------------------------------- notifications
  InboxView {
    id: inbox
    width: parent.width
    height: widgets.y - panel.gap + panel.pad
    island: panel.island
    cogRoom: island.s(13 + 26 + 4 + 26 + 6)
    headRoom: modes.height + island.s(8) + (media.visible ? media.height + island.s(8) : 0)
    roomy: true
    // The week takes the list's place while it is up.
    veil: Math.min(1, panel.slide / 0.3)
  }

  // Away to the edge, and the settings.
  IconButton {
    id: close
    x: parent.width - width - island.s(13)
    // In line with the header's own buttons.
    y: panel.pad + Math.round((island.s(Model.inboxHeaderHeight) - height) / 2)
    implicitWidth: island.s(26)
    glyph: "󰞔"
    glyphSize: island.f(14)
    color: island.fg
    fontFamily: island.fontFamily
    opacity: hovered ? 1 : 0.5
    // Away to the screen edge; the pointer on that edge brings it back.
    onClicked: island.tuckSide()

    Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
  }

  IconButton {
    x: close.x - width - island.s(4)
    y: close.y
    implicitWidth: island.s(26)
    glyph: "󰒓"
    glyphSize: island.f(14)
    color: island.fg
    fontFamily: island.fontFamily
    opacity: hovered ? 1 : 0.5
    onClicked: island.openSettings()

    Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
  }

  Segmented {
    id: modes
    x: panel.pad
    y: panel.pad + island.s(Model.inboxHeaderHeight) + island.s(8)
    width: parent.width - panel.pad * 2
    height: island.s(26)
    fill: true
    island: panel.island
    options: [{ label: "Off", value: "" }].concat(Model.modes.map(function(m) {
      return { label: m.glyph + "  " + m.label, value: m.value }
    }))
    value: island.mode
    onPicked: function(value) { island.setMode(value) }
  }

  // What is playing, with its buttons.
  SideMedia {
    id: media
    visible: island.hasMedia
    x: panel.pad
    y: modes.y + modes.height + island.s(8)
    width: parent.width - panel.pad * 2
    island: panel.island
  }

  // ---------------------------------------------------------------- widgets
  Column {
    id: widgets
    x: panel.pad
    y: parent.height - height - panel.pad
    width: parent.width - panel.pad * 2

    SideReminders {
      id: reminders
      // Open by its own height, so it grows in and draws back.
      visible: height > 1
      // Out of the way while the month passes over it.
      opacity: 1 - Math.sin(Math.PI * panel.slide)
      width: parent.width
      height: island.s(Model.sideRemindersHeight(panel.layout.reminders))
      island: panel.island
      list: panel.island.reminders
      rows: panel.layout.reminders

      Behavior on height {
        NumberAnimation { duration: Style.duration(220); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }
    }

    // The month's place, and the gaps around it. The card itself is not
    // in the column: it leaves for the top of the panel, and its place
    // closes behind it.
    Item {
      width: parent.width
      height: Model.sideSlot(panel.slide, panel.layout.calendar ? panel.monthH : 0, panel.gap,
                             reminders.visible, panel.layout.clock)
    }

    // The clock. A click moves on to the next face; the dots pick one.
    Rectangle {
      id: clockCard
      visible: panel.layout.clock
      width: parent.width
      height: island.s(panel.faceInfo.h)
      radius: island.innerRadius
      color: Util.alpha(island.fg, clockMouse.containsMouse ? 0.075 : 0.055)
      clip: true

      Behavior on height {
        NumberAnimation { duration: Style.duration(220); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }
      Behavior on color { ColorAnimation { duration: Style.duration(140) } }

      MouseArea {
        id: clockMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: island.changeSetting("sideClock", Model.nextClockFace(panel.faceName))
      }

      Component {
        id: modernFace
        ClockModern {
          island: panel.island; now: clock.date
          showSeconds: panel.island.sideSeconds; numerals: panel.numerals
        }
      }
      Component {
        id: analogFace
        ClockAnalog {
          island: panel.island; now: clock.date
          showSeconds: panel.island.sideSeconds; numerals: panel.numerals
        }
      }
      Component {
        id: retroFace
        ClockRetro {
          island: panel.island; now: clock.date
          showSeconds: panel.island.sideSeconds; numerals: panel.numerals
        }
      }
      Component {
        id: flipFace
        ClockFlip {
          island: panel.island; now: clock.date
          showSeconds: panel.island.sideSeconds; numerals: panel.numerals
        }
      }

      Loader {
        id: face
        anchors.fill: parent
        sourceComponent: panel.faceName === "analog" ? analogFace
          : (panel.faceName === "retro" ? retroFace : (panel.faceName === "flip" ? flipFace : modernFace))
        onLoaded: arrive.restart()

        // A new face settles in rather than popping.
        NumberAnimation {
          id: arrive
          target: face
          property: "opacity"
          from: 0; to: 1
          duration: Style.duration(200)
          easing.type: Easing.OutCubic
        }
      }

      // Which face, and the others a click away.
      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: island.s(7)
        spacing: island.s(5)
        opacity: clockMouse.containsMouse || dotsHover.hovered ? 1 : 0
        visible: opacity > 0.01

        Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        HoverHandler { id: dotsHover }

        Repeater {
          model: Model.clockFaces

          Rectangle {
            id: dot
            required property var modelData
            readonly property bool on: modelData.value === panel.faceName
            width: island.s(on ? 14 : 6)
            height: island.s(6)
            radius: height / 2
            color: on ? island.accentColor : Util.alpha(island.fg, dotMouse.containsMouse ? 0.6 : 0.28)

            Behavior on width { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }

            MouseArea {
              id: dotMouse
              anchors.fill: parent
              anchors.margins: -island.s(4)
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: island.changeSetting("sideClock", dot.modelData.value)
            }
          }
        }
      }
    }
  }

  // ------------------------------------------------------- the days to come
  SideAgenda {
    id: agenda
    visible: panel.weekLive
    enabled: panel.weekOpen
    x: panel.pad
    y: panel.topY + panel.weekH + panel.gap
    width: parent.width - panel.pad * 2
    height: Math.max(0, panel.restBottom - (reminders.visible ? reminders.height + panel.gap : 0) - y)
    island: panel.island
    rows: panel.weekRows
    now: clock.date.getTime()
    tail: panel.tail
    laying: panel.weekOpen
    underway: settle.running
    note: panel.weekNote
    noteUrgent: month.noneWorking
    blind: panel.weekNote !== ""
    onNoteClicked: island.manageCalendars()
  }

  // ------------------------------------------------------- the month, and
  // its other side. One card: the month faces until it is edge-on, the
  // week from there.
  SideCalendar {
    id: month
    // Hidden by its opacity while the other side faces, not by `visible`:
    // the month goes back to today whenever it becomes visible, and that
    // is for the panel opening, not for the card coming round again.
    visible: panel.layout.calendar
    opacity: panel.angle < 90 ? 1 : 0
    enabled: panel.angle < 90
    x: panel.pad
    y: panel.axisY - height / 2
    width: parent.width - panel.pad * 2
    height: panel.monthH
    island: panel.island
    now: clock.date
    agenda: panel.layout.agenda
    backing: panel.solid
    onWeekRequested: island.showWeek(true)
    transform: Matrix4x4 {
      matrix: Qt.matrix4x4(Model.tiltMatrix(panel.angle, month.width / 2, month.height / 2, panel.eye))
    }
  }

  SideWeek {
    id: weekCard
    visible: panel.layout.calendar && panel.angle >= 90
    x: panel.pad
    y: panel.axisY - height / 2
    width: parent.width - panel.pad * 2
    height: panel.weekH
    island: panel.island
    now: clock.date
    start: panel.weekStart
    days: panel.weekDays
    backing: panel.solid
    onBack: island.showWeek(false)
    onDayPicked: function(time) { agenda.showDay(time) }
    transform: Matrix4x4 {
      matrix: Qt.matrix4x4(Model.tiltMatrix(panel.angle - 180, weekCard.width / 2, weekCard.height / 2, panel.eye))
    }
  }

  // What a mode means, while the pointer is on it.
  ModeTip {
    island: panel.island
    over: modes.hoverIndex
    x: panel.pad
    y: modes.y + modes.height + island.s(6)
    width: parent.width - panel.pad * 2
  }
}
