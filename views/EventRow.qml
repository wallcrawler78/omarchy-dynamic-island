import QtQuick
import qs.Commons
import "../IslandModel.js" as Model

// One event on one line, as the side panel shows it: its calendar's color,
// when it starts, what it is, and a mark when a click opens its link. One
// that is over is dimmed.
Rectangle {
  id: row

  property var island: null
  property var event: null
  property double now: Date.now()

  readonly property bool past: !!event && !event.allDay && event.end < now
  readonly property bool link: !!event && !!event.url

  radius: island.innerRadius * 0.6
  color: Util.alpha(island.fg, mouse.containsMouse && link ? 0.1 : 0.045)
  opacity: past ? 0.5 : 1

  function timeText(t) {
    return Qt.formatDateTime(new Date(t), island.clockFormat.indexOf("AP") !== -1 ? "h:mm AP" : "HH:mm")
  }

  // Whose it is: each calendar has its color.
  Rectangle {
    x: island.s(6)
    anchors.verticalCenter: parent.verticalCenter
    width: island.s(3)
    height: parent.height - island.s(12)
    radius: width / 2
    color: row.event ? island.eventColor(row.event) : island.accentColor
  }

  Text {
    id: when
    x: island.s(16)
    anchors.verticalCenter: parent.verticalCenter
    text: !row.event ? "" : (row.event.allDay ? "All day" : row.timeText(row.event.start))
    textFormat: Text.PlainText
    renderType: Text.NativeRendering
    font.family: island.fontFamily
    font.pixelSize: island.f(10)
    font.features: { "tnum": 1 }
    color: island.fgDim
  }

  Text {
    anchors.left: when.right
    anchors.leftMargin: island.s(8)
    anchors.right: parent.right
    anchors.rightMargin: island.s(row.link ? 26 : 8)
    anchors.verticalCenter: parent.verticalCenter
    text: row.event ? (row.event.title || "Busy") : ""
    textFormat: Text.PlainText
    renderType: Text.NativeRendering
    elide: Text.ElideRight
    font.family: island.textFamily
    font.pixelSize: island.f(12)
    color: island.fg
  }

  Text {
    visible: row.link
    anchors.right: parent.right
    anchors.rightMargin: island.s(8)
    anchors.verticalCenter: parent.verticalCenter
    text: "󰌹"
    textFormat: Text.PlainText
    font.family: island.fontFamily
    font.pixelSize: island.f(12)
    color: island.accentColor
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: row.link ? Qt.PointingHandCursor : Qt.ArrowCursor
    onClicked: if (row.link) island.openLink(row.event.url)
  }
}
