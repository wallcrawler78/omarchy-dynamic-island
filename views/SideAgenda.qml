import QtQuick
import qs.Commons
import "../IslandModel.js" as Model

// What the days to come hold, under the month once it has turned over: a
// heading for each day and its events below it.
//
// The rows are not simply there. The card leaves them behind as it goes up
// the panel, the way a tipper lays its load out along the road: each one
// hangs edge-on from the card's tail as that passes, and falls flat. Going
// back, the card takes them up again: each tips up just ahead of it.
ListView {
  id: agenda

  property var island: null
  // [{ kind: "day" | "event" | "note", ... }], from the model.
  property var rows: []
  property double now: Date.now()
  // The card's tail: how far down the panel (in this list's parent) it has
  // got. Rows above it have not been laid yet.
  property real tail: 0
  // Going up and laying (true), or coming back and taking up.
  property bool laying: true
  // While the card is on its way: rows made at other times (by scrolling,
  // by the calendars being read again) are simply in their place.
  property bool underway: false
  // What the note at the top says and does, when there is one.
  property string note: ""
  property bool noteUrgent: false
  // No calendar of the user's is being read: an empty day is then not
  // known to be free, and is not called so.
  property bool blind: false
  signal noteClicked()

  // Coming back, a row tips up this far ahead of the tail, to be seen going.
  readonly property real reach: island.s(40)
  readonly property real eye: island.s(520)

  clip: true
  boundsBehavior: Flickable.StopAtBounds
  model: rows

  function showDay(time) {
    var i = Model.agendaDayIndex(rows, time)
    if (i >= 0) positionViewAtIndex(i, ListView.Beginning)
  }

  function dayText(row) {
    if (row.offset === 0) return "Today"
    if (row.offset === 1) return "Tomorrow"
    return Qt.locale().toString(new Date(row.time), "dddd d")
  }

  // More below: the last rows go out gently rather than being cut.
  Rectangle {
    parent: agenda
    z: 2
    visible: agenda.contentHeight > agenda.height + 1 && !agenda.atYEnd
    anchors.bottom: parent.bottom
    width: parent.width
    height: island.s(22)
    gradient: Gradient {
      GradientStop { position: 0; color: Util.alpha(island.surface, 0) }
      GradientStop { position: 1; color: Util.alpha(island.surface, 0.96) }
    }
  }

  delegate: Item {
    id: slot
    required property var modelData
    required property int index
    readonly property bool heading: modelData.kind === "day"
    readonly property bool isEvent: modelData.kind === "event"
    width: ListView.view.width
    height: island.s(heading ? Model.agendaDayRow : Model.sideEventRow)

    // Where its top is down the panel, and whether the tail has passed it.
    readonly property real rowTop: agenda.y + y - agenda.contentY
    readonly property bool laid: agenda.tail + (agenda.laying ? 0 : agenda.reach) <= rowTop + island.s(3)
    // 1: on edge, not yet there. 0: lying flat.
    property real lean: laid ? 0 : 1

    Behavior on lean {
      enabled: agenda.underway
      NumberAnimation {
        duration: Style.duration(slot.laid ? 320 : 170)
        easing.type: slot.laid ? Easing.OutBack : Easing.OutCubic
        easing.overshoot: 1.5
      }
    }

    Item {
      id: body
      width: parent.width
      height: parent.height - (slot.heading ? 0 : island.s(4))
      visible: slot.lean < 0.99
      opacity: Math.min(1, (1 - slot.lean) * 3)

      // Laid: hung by its top from the tail, it swings down flat. Taken up:
      // its far end lifts first.
      transform: Matrix4x4 {
        matrix: Qt.matrix4x4(Model.tiltMatrix(
          agenda.laying ? slot.lean * 90 : -slot.lean * 90,
          body.width / 2, agenda.laying ? 0 : body.height, agenda.eye))
      }

      // ---- a day
      Item {
        visible: slot.heading
        anchors.fill: parent

        Text {
          id: dayName
          x: island.s(4)
          y: island.s(8)
          text: slot.heading ? agenda.dayText(slot.modelData) : ""
          textFormat: Text.PlainText
          renderType: Text.NativeRendering
          font.family: island.textFamily
          font.pixelSize: island.f(11)
          font.weight: Font.DemiBold
          color: slot.heading && slot.modelData.offset === 0 ? island.accentColor : island.fgDim
        }

        // How much of it is taken, or that none of it is.
        Text {
          readonly property string booked: slot.heading ? Model.bookedText(slot.modelData.booked) : ""
          anchors.right: parent.right
          anchors.rightMargin: island.s(4)
          anchors.baseline: dayName.baseline
          text: !slot.heading ? "" : (slot.modelData.count === 0 ? (agenda.blind ? "" : "Free")
            : (booked !== "" ? booked + " booked" : ""))
          textFormat: Text.PlainText
          renderType: Text.NativeRendering
          font.family: island.fontFamily
          font.pixelSize: island.f(10)
          font.features: { "tnum": 1 }
          color: Util.alpha(island.fg, 0.45)
        }
      }

      // ---- an event
      Loader {
        active: slot.isEvent
        anchors.fill: parent
        sourceComponent: EventRow {
          island: agenda.island
          event: slot.modelData.event
          now: agenda.now
        }
      }

      // ---- no calendar to read, or none that works
      Rectangle {
        visible: slot.modelData.kind === "note"
        anchors.fill: parent
        radius: island.innerRadius * 0.6
        color: Util.alpha(agenda.noteUrgent ? island.urgentColor : island.fg,
                          noteMouse.containsMouse ? 0.14 : (agenda.noteUrgent ? 0.09 : 0.045))

        Text {
          x: island.s(10)
          anchors.verticalCenter: parent.verticalCenter
          text: agenda.note
          textFormat: Text.PlainText
          renderType: Text.NativeRendering
          font.family: island.fontFamily
          font.pixelSize: island.f(11)
          color: agenda.noteUrgent ? island.urgentColor : island.fg
        }

        MouseArea {
          id: noteMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: agenda.noteClicked()
        }
      }
    }
  }
}
