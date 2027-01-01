import QtQuick
import qs.Commons
import "../IslandModel.js" as Model

// The other side of the month: the seven days to come as one strip, each
// darkened by how much of it is booked, as the days of the month are. It
// sits at the top of the panel with those days' events laid out under it.
// A day here brings its events to the top of them; the month button turns
// the card back over.
Rectangle {
  id: week

  property var island: null
  property date now: new Date()
  // Midnight of the first of the seven days.
  property double start: 0
  // dayKey -> that day's events, as the calendar source gives them.
  property var days: ({})

  signal back()
  signal dayPicked(double time)

  readonly property var source: island.calendar
  readonly property string todayKey: Model.dayKey(now.getTime())
  readonly property bool fromToday: Model.dayKey(start) === todayKey
  readonly property bool hasBroken: source.broken.length > 0
  readonly property bool lightSurface: Model.isLightColor(String(island.surface))
  readonly property int pad: island.s(12)
  readonly property real cellW: Math.floor((width - pad * 2) / 7)

  radius: island.innerRadius
  color: Util.alpha(island.fg, 0.055)

  // How solid it is behind its glass: 1 while it travels over other things.
  property real backing: 0
  Behavior on backing { NumberAnimation { duration: Style.duration(140) } }
  Rectangle {
    anchors.fill: parent
    radius: parent.radius
    color: island.surface
    opacity: parent.backing
    visible: opacity > 0.01
  }

  function dayAt(index) {
    var d = new Date(start)
    return new Date(d.getFullYear(), d.getMonth(), d.getDate() + index)
  }

  Item {
    id: header
    x: week.pad
    y: island.s(8)
    width: parent.width - week.pad * 2
    height: island.s(26)

    Text {
      anchors.left: parent.left
      anchors.leftMargin: island.s(4)
      anchors.right: buttons.left
      anchors.verticalCenter: parent.verticalCenter
      text: week.fromToday ? "Next 7 days"
        : Qt.locale().toString(week.dayAt(0), "MMM d") + " – " + Qt.locale().toString(week.dayAt(6), "MMM d")
      elide: Text.ElideRight
      textFormat: Text.PlainText
      renderType: Text.NativeRendering
      font.family: island.textFamily
      font.pixelSize: island.f(13)
      font.weight: Font.DemiBold
      color: island.fg
    }

    Row {
      id: buttons
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter

      IconButton {
        implicitWidth: island.s(24)
        glyph: week.hasBroken ? "󰀦" : "󰐕"
        glyphSize: island.f(12)
        color: week.hasBroken ? island.urgentColor : island.fg
        fontFamily: island.fontFamily
        onClicked: island.manageCalendars()
      }

      // Back to the month.
      IconButton {
        implicitWidth: island.s(24)
        glyph: "󰸗"
        glyphSize: island.f(13)
        color: island.fg
        fontFamily: island.fontFamily
        onClicked: week.back()
      }
    }
  }

  Row {
    x: week.pad
    y: header.y + header.height + island.s(3)

    Repeater {
      model: 7

      Item {
        id: cell
        required property int index
        readonly property date date: week.dayAt(index)
        readonly property double time: date.getTime()
        readonly property bool isToday: Model.dayKey(time) === week.todayKey
        readonly property var events: week.days[Model.dayKey(time)]
        readonly property bool busy: !!events && events.length > 0
        readonly property real load: busy ? Model.dayLoad(events, time) : 0
        width: week.cellW
        height: island.s(44)

        Text {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          text: Qt.locale().dayName(cell.date.getDay(), Locale.ShortFormat)
          textFormat: Text.PlainText
          renderType: Text.NativeRendering
          font.family: island.textFamily
          font.pixelSize: island.f(10)
          color: cell.isToday ? island.accentColor : island.fgDim
        }

        Item {
          id: face
          anchors.horizontalCenter: parent.horizontalCenter
          y: island.s(16)
          width: island.s(23)
          height: width

          // The more of the day is booked, the darker it is.
          Rectangle {
            visible: cell.load > 0 && !cell.isToday
            anchors.fill: parent
            radius: Math.min(width / 2, island.innerRadius)
            color: Util.alpha("#000000", Model.loadShade(cell.load, week.lightSurface))
          }

          Rectangle {
            anchors.fill: parent
            radius: Math.min(width / 2, island.innerRadius)
            color: cell.isToday ? Qt.tint(island.accentColor, Util.alpha("#000000", 0.3 * cell.load))
              : (cellMouse.containsMouse ? Util.alpha(island.fg, 0.1) : "transparent")
          }

          Text {
            anchors.centerIn: parent
            text: cell.date.getDate()
            textFormat: Text.PlainText
            renderType: Text.NativeRendering
            font.family: island.fontFamily
            font.pixelSize: island.f(11)
            font.bold: cell.isToday
            font.features: { "tnum": 1 }
            color: cell.isToday ? island.surface : island.fg
          }
        }

        Rectangle {
          visible: cell.busy
          anchors.horizontalCenter: parent.horizontalCenter
          y: face.y + face.height + island.s(1)
          width: island.s(3)
          height: width
          radius: width / 2
          color: cell.isToday ? island.fg : island.orangeColor
        }

        MouseArea {
          id: cellMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: week.dayPicked(cell.time)
        }
      }
    }
  }
}
