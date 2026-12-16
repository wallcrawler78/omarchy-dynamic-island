import QtQuick
import QtTest
import "../views"

// The settings panel's own controls, driven the way the panel drives them.
Item {
  id: stage
  width: 500
  height: 200

  // What the controls need of the island.
  QtObject {
    id: fake
    property color fg: "#ffffff"
    property color fgDim: "#999999"
    property color accentColor: "#0a84ff"
    property string textFamily: ""
    property string fontFamily: ""
    property bool adjusting: false
    function s(px) { return px }
    function f(px) { return px }
  }

  property var picked: null
  property var sizes: [{ label: "Small", value: 0.85 }, { label: "Medium", value: 1 }, { label: "Large", value: 1.15 }]

  // A value that is right from the start and never changes: the highlight
  // must still find its cell.
  Segmented {
    id: fixed
    island: fake
    options: stage.sizes
    value: 1
  }

  Segmented {
    id: seg
    y: 40
    island: fake
    options: stage.sizes
    value: 0.85
    onPicked: function(value) { stage.picked = value; seg.value = value }
  }

  property var chipValues: ["time"]
  property var lastToggle: null
  Chips {
    id: chips
    y: 80
    island: fake
    options: [{ label: "Time", value: "time" }, { label: "Date", value: "date" }]
    values: stage.chipValues
    onToggled: function(value, on) { stage.lastToggle = { value: value, on: on } }
  }

  TestCase {
    name: "Controls"
    when: windowShown

    function test_highlight_finds_a_value_set_from_the_start() {
      compare(fixed.index, 1)
      verify(fixed.target !== null)
      compare(fixed.target.modelData.label, "Medium")
    }

    function test_highlight_follows_the_pick() {
      compare(seg.index, 0)
      verify(seg.target !== null)
      compare(seg.target.modelData.label, "Small")
      var third = seg.target.parent.children[2]
      mouseClick(third)
      compare(stage.picked, 1.15)
      compare(seg.index, 2)
      compare(seg.target.modelData.label, "Large")
    }

    function test_no_highlight_for_a_value_that_is_not_an_option() {
      seg.value = 7
      compare(seg.index, -1)
      compare(seg.target, null)
      seg.value = 0.85
      verify(seg.target !== null)
    }

    function test_new_options_get_a_highlight_too() {
      fixed.options = [{ label: "One", value: 1 }, { label: "Two", value: 2 }]
      compare(fixed.index, 0)
      verify(fixed.target !== null)
      compare(fixed.target.modelData.label, "One")
      fixed.options = stage.sizes
      compare(fixed.target.modelData.label, "Medium")
    }

    function test_chips_report_what_was_switched() {
      var row = chips.children
      mouseClick(row[1])
      compare(stage.lastToggle.value, "date")
      compare(stage.lastToggle.on, true)
      mouseClick(row[0])
      compare(stage.lastToggle.value, "time")
      compare(stage.lastToggle.on, false)
    }
  }
}
