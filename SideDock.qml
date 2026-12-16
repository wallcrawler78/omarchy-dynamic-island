import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import qs.Commons
import "views"
import "IslandModel.js" as Model

// The side panel: the island popped out and docked against the right edge
// of the screen, from under the bar to the bottom. It is a layer of its
// own, mapped only while it is out (or sliding away).
//
// In the notch style it hangs from the screen edge the way the notch hangs
// from the top, shoulders and all, and grows out of that edge; in the
// floating style it is a card that slides in beside it. Only the panel
// itself takes input.
PanelWindow {
  id: dock

  property var island: null
  // False while the island's own window is being remapped after a monitor
  // change: this one goes and comes back with it.
  property bool ready: true
  // How far down into this window the island's body reaches while it is
  // over this side of the screen (0 when it is not): the panel starts
  // below it, so the two never overlap.
  property real islandReach: 0

  readonly property bool open: island.sideOpen
  // 0 away, 1 out.
  property real shown: open ? 1 : 0
  Behavior on shown {
    enabled: dock.island.configLoaded
    NumberAnimation {
      duration: Style.duration(dock.open ? 280 : 190)
      easing.type: Easing.Bezier
      easing.bezierCurve: Style.easeOut
    }
  }

  readonly property bool flush: island.notch
  readonly property real gap: island.s(8)
  readonly property real cardWidth: island.s(island.sideWidth)
  // What the panel takes from the screen, edge to its far side.
  readonly property real reach: cardWidth + (flush ? 0 : gap)

  visible: ready && (open || shown > 0.002)
  anchors { top: true; right: true; bottom: true }
  implicitWidth: reach + island.s(44)
  color: "transparent"

  WlrLayershell.namespace: "dynamic-island-side"
  WlrLayershell.layer: island.setting("layer", "top") === "overlay" ? WlrLayer.Overlay : WlrLayer.Top
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  // Under the bar and above the dock, wherever those are; "sidePush" also
  // moves the windows aside instead of lying over them.
  exclusionMode: ExclusionMode.Normal
  exclusiveZone: island.sidePush && open ? Math.round(reach + (flush ? 0 : gap)) : 0

  mask: Region { item: card }

  Item {
    id: stage
    anchors.fill: parent

    readonly property real unit: dock.island.s(100) / 100
    readonly property var ear: dock.flush ? Model.shoulder(dock.island.flare, dock.cardWidth, unit) : ({ w: 0, h: 0 })
    readonly property real radius: dock.island.s(100 * Model.cornerRadius(28, 400, dock.island.roundness)) / 100
    // Clear of the island when it opens over this corner of the screen.
    property real topEdge: dock.gap + ear.w + Math.max(0, dock.islandReach)
    Behavior on topEdge {
      enabled: dock.island.configLoaded && dock.visible
      SpringAnimation { spring: 3.4; damping: 0.32; mass: 1.0; epsilon: 0.25 }
    }
    // Hanging from the edge, the body grows out of it; floating, it slides.
    readonly property real depth: dock.flush ? dock.cardWidth * dock.shown : dock.cardWidth

    // The panel's place: what takes input, and what the content sits in.
    Item {
      id: card
      x: dock.flush ? stage.width - stage.depth
                    : stage.width - dock.gap - dock.cardWidth + (1 - dock.shown) * (dock.reach + dock.island.s(36))
      y: dock.island.snap(stage.topEdge)
      width: stage.depth
      height: Math.max(0, stage.height - y - dock.gap - stage.ear.w)
    }

    Rectangle {
      visible: dock.island.shadowEnabled && card.width > 8
      x: card.x + dock.island.s(4)
      y: card.y + dock.island.s(12)
      width: Math.max(0, card.width - dock.island.s(dock.flush ? 4 : 10))
      height: Math.max(0, card.height - dock.island.s(16))
      radius: stage.radius
      color: "#000000"
      opacity: (dock.island.translucent ? 0.26 : (dock.island.lightBody ? 0.2 : 0.4)) * dock.shown

      layer.enabled: visible
      layer.effect: MultiEffect {
        blurEnabled: true
        blur: 1.0
        blurMax: 48
        autoPaddingEnabled: true
      }
    }

    // Notch style: the island's own outline, turned to hang from the right
    // edge. In its own space x runs down the screen and y in from the edge.
    Shape {
      id: tab
      visible: dock.flush && stage.depth > 2
      x: stage.width
      width: stage.height
      height: stage.width
      transform: Rotation { angle: 90 }
      preferredRendererType: Shape.CurveRenderer

      readonly property var outline: Model.notchOutline({
        x0: card.y, x1: card.y + card.height, h: stage.depth,
        r: Math.min(stage.radius, stage.depth / 2), ear: stage.ear,
        dockLeft: 0, dockRight: 0, lean: 0
      })

      ShapePath {
        strokeColor: "transparent"
        fillGradient: LinearGradient {
          x1: card.y; y1: 0; x2: card.y + Math.max(1, card.height); y2: 0
          GradientStop { position: 0; color: dock.island.bodyTop }
          GradientStop { position: 1; color: dock.island.bodyBottom }
        }
        PathSvg { path: tab.outline.fill }
      }

      ShapePath {
        fillColor: "transparent"
        strokeColor: dock.island.rim
        strokeWidth: 1
        PathSvg { path: tab.outline.rim }
      }
    }

    // Floating style: a card of the same stuff as the island.
    Shape {
      id: slab
      visible: !dock.flush && dock.shown > 0.002
      anchors.fill: parent
      opacity: Math.min(1, dock.shown * 1.6)
      preferredRendererType: Shape.CurveRenderer

      readonly property var outline: Model.capsuleShape(
        card.x + 0.5, card.y + 0.5, Math.max(0, card.width - 1), Math.max(0, card.height - 1),
        Math.max(0, stage.radius - 0.5), {})

      ShapePath {
        strokeColor: "transparent"
        fillGradient: LinearGradient {
          x1: 0; y1: card.y; x2: 0; y2: card.y + Math.max(1, card.height)
          GradientStop { position: 0; color: dock.island.bodyTop }
          GradientStop { position: 1; color: dock.island.bodyBottom }
        }
        PathSvg { path: slab.outline.fill }
      }

      ShapePath {
        fillColor: "transparent"
        strokeColor: dock.island.rim
        strokeWidth: 1
        PathSvg { path: slab.outline.rim }
      }
    }

    // The content keeps its full width and is uncovered as the body grows.
    Item {
      x: card.x
      y: card.y
      width: card.width
      height: card.height
      clip: true
      opacity: dock.flush ? Math.max(0, dock.shown * 2 - 1) : Math.min(1, dock.shown * 1.6)

      SidePanel {
        width: dock.cardWidth
        height: parent.height
        island: dock.island
        visible: dock.visible
      }
    }
  }
}
