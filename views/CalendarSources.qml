import QtQuick
import qs.Commons
import "../IslandModel.js" as Model

// The island's calendars, wherever they are managed: the + pane of the
// calendar view and the Calendar page of Settings. A field for a calendar's
// link with Paste beside it, how the last try went, the holiday calendar,
// and the calendars already there (any number: their events are shown
// together, each in its calendar's color), each with its name, what is
// wrong with it (if anything) and a way to remove it.
//
// A link is only kept once it has been fetched and found to be a calendar.
// One that fails stays in the field with the reason under it, to be put
// right or replaced.
Item {
  id: pane

  property var island: null
  readonly property var cal: island.calendar
  // Choosing the country whose holidays to show.
  property bool picking: false
  // How tall the list of countries is where the pane decides its own height.
  property real pickerHeight: island.s(168)
  // Whether it is the one in use (a page of Settings is there, off to the
  // side, while another page shows).
  property bool active: true
  readonly property real rowH: island.s(28)
  readonly property real rowR: Math.min(rowH / 2, island.innerRadius)

  implicitHeight: picking ? pickerHeight : column.implicitHeight
  clip: true

  // The keyboard is the island's to give (see fieldFocused there): take
  // the field when it does, let go when it takes it back.
  readonly property bool typing: island.fieldFocused && visible && active
  onTypingChanged: {
    if (typing) Qt.callLater(function() { if (pane.typing) input.forceActiveFocus() })
    else input.focus = false
  }
  onVisibleChanged: {
    if (!visible) { picking = false; return }
    if (cal.failedLink !== "") input.text = cal.failedLink
    if (typing) Qt.callLater(function() { if (pane.typing) input.forceActiveFocus() })
  }

  Connections {
    target: pane.cal
    // A link that failed comes back to be put right; one that worked is done.
    function onFailedLinkChanged() { if (pane.cal.failedLink !== "") input.text = pane.cal.failedLink }
    function onLastResultChanged() { if (pane.cal.lastResult && pane.cal.lastResult.ok) input.text = "" }
  }

  // ------------------------------------------------- the calendars
  Flickable {
    visible: !pane.picking
    anchors.fill: parent
    contentHeight: column.implicitHeight
    interactive: contentHeight > height
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    Column {
      id: column
      width: parent.width
      spacing: island.s(5)

      Item {
        width: parent.width
        height: pane.rowH

        Rectangle {
          id: pasteButton
          anchors.right: parent.right
          width: pasteLabel.implicitWidth + island.s(22)
          height: parent.height
          radius: pane.rowR
          color: Util.alpha(island.accentColor, pasteMouse.pressed ? 0.34 : (pasteMouse.containsMouse ? 0.26 : 0.18))
          opacity: pane.cal.checking ? 0.5 : 1

          Text {
            id: pasteLabel
            anchors.centerIn: parent
            text: "󰆒 Paste"
            textFormat: Text.PlainText
            renderType: Text.NativeRendering
            font.family: island.textFamily
            font.pixelSize: island.f(11)
            font.weight: Font.DemiBold
            color: island.accentColor
          }

          MouseArea {
            id: pasteMouse
            anchors.fill: parent
            enabled: !pane.cal.checking
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            // Tries the copied link directly, keyboard or not.
            onClicked: island.addCalendarFromClipboard()
          }
        }

        Rectangle {
          anchors.left: parent.left
          anchors.right: pasteButton.left
          anchors.rightMargin: island.s(6)
          height: parent.height
          radius: pane.rowR
          color: Util.alpha(island.fg, 0.08)
          border.width: input.activeFocus ? 1 : 0
          border.color: island.accentColor

          TextInput {
            id: input
            anchors.left: parent.left
            anchors.leftMargin: island.s(12)
            anchors.right: parent.right
            anchors.rightMargin: island.s(12)
            anchors.verticalCenter: parent.verticalCenter
            clip: true
            enabled: !pane.cal.checking
            opacity: enabled ? 1 : 0.6
            font.family: island.fontFamily
            font.pixelSize: island.f(11)
            color: island.fg
            selectionColor: Util.alpha(island.accentColor, 0.5)
            renderType: Text.NativeRendering
            selectByMouse: true

            function commit() {
              var link = text.trim()
              if (link) island.addCalendar(link)
            }

            // What was wrong with the old link is no longer news.
            onTextEdited: {
              island.fieldTouched()
              if (pane.cal.lastResult && !pane.cal.lastResult.ok) pane.cal.clearResult()
            }
            Keys.onReturnPressed: commit()
            Keys.onEnterPressed: commit()

            Text {
              anchors.fill: parent
              visible: input.text === ""
              // As many as you like: they are shown together.
              text: pane.cal.own.length > 0 ? "Add another link (.ics)" : "Calendar link (.ics)"
              elide: Text.ElideRight
              textFormat: Text.PlainText
              renderType: Text.NativeRendering
              font: input.font
              color: island.fgDim
            }
          }

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.IBeamCursor
            // The first click asks the island for the keyboard; after that
            // the field handles its own clicks and selection.
            enabled: !input.activeFocus && !pane.cal.checking
            onClicked: {
              island.fieldFocused = true
              input.forceActiveFocus()
            }
          }
        }
      }

      // How the last try went: being checked, what was wrong, or that it
      // worked.
      Text {
        readonly property var result: pane.cal.lastResult
        visible: pane.cal.checking || !!result
        x: island.s(4)
        width: parent.width - island.s(8)
        wrapMode: Text.WordWrap
        maximumLineCount: 4
        elide: Text.ElideRight
        text: pane.cal.checking ? "Checking the link…" : (result ? result.text : "")
        textFormat: Text.PlainText
        renderType: Text.NativeRendering
        font.family: island.textFamily
        font.pixelSize: island.f(10)
        font.weight: pane.cal.checking ? Font.Normal : Font.DemiBold
        lineHeight: 1.15
        color: pane.cal.checking ? island.fgDim : (result && result.ok ? island.greenColor : island.urgentColor)
      }

      // Holidays: one click to change country or turn them off.
      Rectangle {
        width: parent.width
        height: pane.rowH
        radius: pane.rowR
        color: Util.alpha(island.fg, holidaysMouse.containsMouse ? 0.1 : 0.05)

        Text {
          anchors.left: parent.left
          anchors.leftMargin: island.s(12)
          anchors.verticalCenter: parent.verticalCenter
          text: "Holidays"
          textFormat: Text.PlainText
          renderType: Text.NativeRendering
          font.family: island.textFamily
          font.pixelSize: island.f(11)
          color: island.fg
        }

        Text {
          anchors.right: parent.right
          anchors.rightMargin: island.s(12)
          anchors.verticalCenter: parent.verticalCenter
          text: (pane.cal.holidayName || "Off") + "  ›"
          textFormat: Text.PlainText
          renderType: Text.NativeRendering
          font.family: island.textFamily
          font.pixelSize: island.f(11)
          color: pane.cal.holidayName ? island.orangeColor : island.fgDim
        }

        MouseArea {
          id: holidaysMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: pane.picking = true
        }
      }

      // The calendars already there, each with its own ×.
      Repeater {
        model: pane.cal.own

        Rectangle {
          id: source
          required property var modelData
          readonly property string st: pane.cal.statusOf(modelData)
          readonly property string kind: st === "" ? "" : Model.calendarStatusKind(st)
          width: column.width
          height: pane.rowH
          radius: pane.rowR
          color: Util.alpha(kind === "wrong" ? island.urgentColor : island.fg, kind === "wrong" ? 0.1 : 0.05)

          // Its color, which its events carry too, once it is working;
          // red while it is not, grey while it has not been heard from.
          Rectangle {
            id: dot
            x: island.s(11)
            anchors.verticalCenter: parent.verticalCenter
            width: island.s(6)
            height: width
            radius: width / 2
            color: source.kind === "ok" ? island.calendarColor(source.modelData)
              : (source.kind === "wrong" ? island.urgentColor : Util.alpha(island.fg, 0.3))
          }

          Text {
            anchors.left: dot.right
            anchors.leftMargin: island.s(8)
            anchors.right: problem.visible ? problem.left : remove.left
            anchors.rightMargin: island.s(6)
            anchors.verticalCenter: parent.verticalCenter
            // What the calendar calls itself, when it says; else where it
            // is from (never the private part of its link).
            text: pane.cal.nameOf(source.modelData)
            elide: Text.ElideMiddle
            textFormat: Text.PlainText
            renderType: Text.NativeRendering
            font.family: island.textFamily
            font.pixelSize: island.f(11)
            color: island.fg
          }

          // What went wrong with this one on the last fetch, if anything.
          Text {
            id: problem
            visible: source.kind === "wrong" || source.kind === "away"
            anchors.right: remove.left
            anchors.rightMargin: island.s(4)
            anchors.verticalCenter: parent.verticalCenter
            text: visible ? Model.calendarProblem(source.modelData, source.st).short : ""
            textFormat: Text.PlainText
            renderType: Text.NativeRendering
            font.family: island.textFamily
            font.pixelSize: island.f(10)
            font.weight: Font.DemiBold
            color: source.kind === "wrong" ? island.urgentColor : island.fgDim
          }

          IconButton {
            id: remove
            anchors.right: parent.right
            anchors.rightMargin: island.s(2)
            anchors.verticalCenter: parent.verticalCenter
            glyph: "󰅖"
            glyphSize: island.f(10)
            color: island.fg
            fontFamily: island.fontFamily
            onClicked: island.removeCalendar(source.modelData)
          }
        }
      }

      Text {
        visible: pane.cal.own.length === 0 && !pane.cal.checking && !pane.cal.lastResult
        x: island.s(4)
        width: parent.width - island.s(8)
        wrapMode: Text.WordWrap
        text: "Google: Settings › your calendar › Secret address in iCal format. " +
              "iCloud: share as a public calendar. Outlook: Publish a calendar › ICS."
        textFormat: Text.PlainText
        renderType: Text.NativeRendering
        font.family: island.textFamily
        font.pixelSize: island.f(10)
        lineHeight: 1.15
        color: island.fgDim
      }
    }
  }

  // -------------------------------------------- the holiday countries
  ListView {
    id: countries
    visible: pane.picking
    anchors.fill: parent
    clip: true
    spacing: island.s(2)
    boundsBehavior: Flickable.StopAtBounds
    model: [{ code: "off", name: "No holidays" }].concat(Model.holidayCalendars)

    delegate: Rectangle {
      id: country
      required property var modelData
      readonly property bool chosen: (modelData.code === "off" && pane.cal.holidayCountry === "")
        || modelData.code === pane.cal.holidayCountry
      width: ListView.view.width
      height: island.s(24)
      radius: Math.min(height / 2, island.innerRadius)
      color: chosen ? Util.alpha(island.accentColor, 0.2) : Util.alpha(island.fg, countryMouse.containsMouse ? 0.1 : 0.03)

      Text {
        anchors.left: parent.left
        anchors.leftMargin: island.s(12)
        anchors.verticalCenter: parent.verticalCenter
        text: country.modelData.name + (country.modelData.code === pane.cal.detectedCountry ? "  (your timezone)" : "")
        textFormat: Text.PlainText
        renderType: Text.NativeRendering
        font.family: island.textFamily
        font.pixelSize: island.f(11)
        font.bold: country.chosen
        color: island.fg
      }

      MouseArea {
        id: countryMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          pane.cal.setHolidays(country.modelData.code === pane.cal.detectedCountry ? "auto" : country.modelData.code)
          pane.picking = false
        }
      }
    }
  }
}
