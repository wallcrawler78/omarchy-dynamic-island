import QtQuick
import qs.Commons

// A line of text to type into. The keyboard is the island's to give (its
// fieldFocused): the first click asks for it, and the field lets go when
// the island takes it back (Escape, another page, left alone).
Rectangle {
  id: box

  property var island: null
  property alias text: input.text
  property string placeholder: ""
  // Shown as dots, never as what was typed.
  property bool secret: false
  // Whether the page it is on is the one showing.
  property bool active: true
  readonly property bool typing: input.activeFocus

  // Enter was pressed.
  signal accepted(string text)
  // It was left (or Enter was pressed): time to keep what it holds.
  signal committed(string text)

  function clear() { input.text = "" }
  // Ready to type into without a click first (a form that was just opened).
  function take() {
    island.fieldFocused = true
    input.forceActiveFocus()
  }

  implicitWidth: island.s(230)
  implicitHeight: island.s(23)
  width: implicitWidth
  height: implicitHeight
  anchors.verticalCenter: parent ? parent.verticalCenter : undefined
  radius: Math.min(height / 2, island.innerRadius)
  color: Util.alpha(island.fg, 0.08)
  border.width: input.activeFocus ? 1 : 0
  border.color: island.accentColor

  Connections {
    target: box.island
    function onFieldFocusedChanged() { if (!box.island.fieldFocused) input.focus = false }
  }
  // A page that is left takes what was typed as final; a secret that was
  // not saved is not left lying in the field.
  onActiveChanged: {
    if (active) return
    input.focus = false
    if (secret) input.text = ""
  }
  onVisibleChanged: if (!visible) input.focus = false

  TextInput {
    id: input
    anchors.left: parent.left
    anchors.leftMargin: island.s(10)
    anchors.right: parent.right
    anchors.rightMargin: island.s(10)
    anchors.verticalCenter: parent.verticalCenter
    clip: true
    echoMode: box.secret ? TextInput.Password : TextInput.Normal
    font.family: island.fontFamily
    font.pixelSize: island.f(11)
    color: island.fg
    selectionColor: Util.alpha(island.accentColor, 0.5)
    renderType: Text.NativeRendering
    selectByMouse: true

    onTextEdited: island.fieldTouched()
    onActiveFocusChanged: if (!activeFocus) box.committed(text)
    Keys.onReturnPressed: { box.committed(text); box.accepted(text) }
    Keys.onEnterPressed: { box.committed(text); box.accepted(text) }

    Text {
      anchors.fill: parent
      visible: input.text === ""
      text: box.placeholder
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
    // After the first click the field handles its own clicks and selection.
    enabled: !input.activeFocus
    onClicked: {
      island.fieldFocused = true
      input.forceActiveFocus()
    }
  }
}
