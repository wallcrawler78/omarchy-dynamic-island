import QtQuick
import QtTest
import "../IslandModel.js" as Model

// The island's outline, its colors, and where the settings panel sits among
// the views: all decided in IslandModel.js.
Item {
  width: 10
  height: 10

  // Every number in a path, in order.
  function numbers(path) {
    return (String(path).match(/-?\d+(\.\d+)?/g) || []).map(Number)
  }

  // The points of a path, as [x, y] pairs.
  function points(path) {
    var n = numbers(path)
    var out = []
    for (var i = 0; i + 1 < n.length; i += 2) out.push([n[i], n[i + 1]])
    return out
  }

  function bounds(path) {
    var p = points(path)
    var b = { x0: Infinity, x1: -Infinity, y0: Infinity, y1: -Infinity }
    for (var i = 0; i < p.length; i++) {
      b.x0 = Math.min(b.x0, p[i][0]); b.x1 = Math.max(b.x1, p[i][0])
      b.y0 = Math.min(b.y0, p[i][1]); b.y1 = Math.max(b.y1, p[i][1])
    }
    return b
  }

  TestCase {
    name: "Outline"

    function test_a_pill_end_is_a_quarter_circle() {
      var c = Model.smoothCorner(16, 16)
      compare(c.a, 16)
      fuzzyCompare(c.c, 16 * (1 - 0.5523), 0.01)
    }

    function test_a_corner_with_room_starts_further_out() {
      var c = Model.smoothCorner(40, 75)
      verify(c.a > 40)
      verify(c.a <= 75)
      verify(c.c < c.a)
      // Still as far from the corner at its middle as a round one would be.
      var mid = c.a * (1 + 3 * c.c / c.a) / 8 * Math.SQRT2
      fuzzyCompare(mid, 40 * (Math.SQRT2 - 1), 0.05)
    }

    function test_a_corner_never_uses_more_than_its_room() {
      compare(Model.smoothCorner(40, 10).a, 10)
      compare(Model.smoothCorner(0, 10).a, 0)
      compare(Model.smoothCorner(10, 0).a, 0)
    }

    function test_shoulders_follow_the_flare() {
      compare(Model.shoulder(0, 32, 1).h, 0)
      compare(Model.shoulder(0, 32, 1).w, 0)
      var half = Model.shoulder(50, 150, 1)
      var full = Model.shoulder(100, 150, 1)
      verify(half.h > 0)
      verify(full.h > half.h)
      verify(full.w > full.h)
      // Out of range reads as the nearest end.
      compare(Model.shoulder(250, 150, 1).h, full.h)
      compare(Model.shoulder(-5, 150, 1).h, 0)
      compare(Model.shoulder("junk", 150, 1).h, 0)
    }

    function test_a_short_island_gets_shorter_shoulders() {
      var tall = Model.shoulder(100, 150, 1)
      var short_ = Model.shoulder(100, 32, 1)
      verify(short_.h < tall.h)
      verify(short_.h <= 32 * 0.3 + 0.001)
    }

    function test_shoulders_scale_with_the_island() {
      fuzzyCompare(Model.shoulder(60, 300, 2).h, Model.shoulder(60, 150, 1).h * 2, 0.001)
    }

    function test_a_free_notch_hangs_from_the_top_with_both_shoulders() {
      var ear = Model.shoulder(60, 150, 1)
      var o = Model.notchOutline({ x0: 300, x1: 700, h: 150, r: 40, ear: ear })
      var b = bounds(o.fill)
      fuzzyCompare(b.x0, 300 - ear.w, 0.01)
      fuzzyCompare(b.x1, 700 + ear.w, 0.01)
      compare(b.y0, 0)
      compare(b.y1, 150)
      verify(o.fill.indexOf("M ") === 0)
      verify(/ Z$/.test(o.fill))
      // The rim is the same line left open along the top.
      verify(!/Z/.test(o.rim))
      var rim = bounds(o.rim)
      fuzzyCompare(rim.x0, b.x0, 0.01)
      fuzzyCompare(rim.x1, b.x1, 0.01)
    }

    function test_no_flare_is_a_plain_tab() {
      var o = Model.notchOutline({ x0: 300, x1: 700, h: 150, r: 40, ear: Model.shoulder(0, 150, 1) })
      var b = bounds(o.fill)
      compare(b.x0, 300)
      compare(b.x1, 700)
    }

    function test_docked_right_it_lies_on_the_screen_edge() {
      var ear = Model.shoulder(60, 150, 1)
      var o = Model.notchOutline({ x0: 600, x1: 1000, h: 150, r: 40, ear: ear, dockRight: 1 })
      var b = bounds(o.fill)
      // Nothing past the edge, and the sweep runs down it below the body.
      compare(b.x1, 1000)
      fuzzyCompare(b.y1, 150 + ear.h, 0.01)
      // The left side is untouched.
      fuzzyCompare(b.x0, 600 - ear.w, 0.01)
      // The rim stops where the island meets the screen edge.
      var rim = points(o.rim)
      var last = rim[rim.length - 1]
      compare(last[0], 1000)
      fuzzyCompare(last[1], 150 + ear.h, 0.01)
    }

    function test_docked_left_mirrors_docked_right() {
      var ear = Model.shoulder(60, 150, 1)
      var left = bounds(Model.notchOutline({ x0: 0, x1: 400, h: 150, r: 40, ear: ear, dockLeft: 1 }).fill)
      var right = bounds(Model.notchOutline({ x0: 600, x1: 1000, h: 150, r: 40, ear: ear, dockRight: 1 }).fill)
      compare(left.x0, 0)
      fuzzyCompare(left.x1, 1000 - right.x0, 0.01)
      fuzzyCompare(left.y1, right.y1, 0.01)
      var rim = points(Model.notchOutline({ x0: 0, x1: 400, h: 150, r: 40, ear: ear, dockLeft: 1 }).rim)
      compare(rim[0][0], 0)
      fuzzyCompare(rim[0][1], 150 + ear.h, 0.01)
    }

    function test_settling_into_a_corner_passes_through_every_shape_between() {
      var ear = Model.shoulder(60, 150, 1)
      var last = -1
      for (var t = 0; t <= 1.0001; t += 0.1) {
        var b = bounds(Model.notchOutline({ x0: 600, x1: 1000, h: 150, r: 40, ear: ear, dockRight: t }).fill)
        verify(b.y1 >= last - 0.001)
        verify(isFinite(b.x0) && isFinite(b.x1) && isFinite(b.y1))
        last = b.y1
      }
    }

    function test_a_tiny_island_still_draws() {
      var o = Model.notchOutline({ x0: 500, x1: 504, h: 3, r: 16, ear: Model.shoulder(60, 3, 1) })
      var n = numbers(o.fill)
      for (var i = 0; i < n.length; i++) verify(isFinite(n[i]))
      var b = bounds(o.fill)
      verify(b.y1 <= 3.001)
    }

    function test_capsule_stays_inside_its_box() {
      var b = bounds(Model.capsuleOutline(10, 6, 126, 32, 16))
      compare(b.x0, 10)
      compare(b.x1, 136)
      compare(b.y0, 6)
      compare(b.y1, 38)
      compare(Model.capsuleOutline(0, 0, 0, 32, 16), "")
      compare(Model.capsuleOutline(0, 0, 100, 0, 16), "")
    }

    function test_capsule_with_no_radius_is_a_box() {
      var p = points(Model.capsuleOutline(0, 0, 100, 40, 0))
      for (var i = 0; i < p.length; i++) {
        verify(p[i][0] === 0 || p[i][0] === 100)
        verify(p[i][1] === 0 || p[i][1] === 40)
      }
    }

    function test_per_side_margins() {
      // Docked right: flush with the right edge, still clear of the left.
      compare(Model.islandLeft(1000, 200, 1, 12, 0), 800)
      compare(Model.islandLeft(1000, 200, 0, 12, 0), 12)
      // One margin still means both sides.
      compare(Model.islandLeft(1000, 200, 1, 12), 788)
    }
  }

  TestCase {
    name: "Corners"

    function test_the_dial_runs_from_crisp_to_a_full_pill() {
      compare(Model.cornerRadius(16, 32, 100), 16)
      compare(Model.cornerRadius(40, 150, 100), 40)
      compare(Model.cornerRadius(40, 150, 0), Model.crispRadius)
      verify(Model.cornerRadius(40, 150, 50) > Model.crispRadius)
      verify(Model.cornerRadius(40, 150, 50) < 40)
    }

    function test_the_default_is_rounded_not_a_blob() {
      // An opened panel: clearly rounded, well short of its roundest.
      var r = Model.cornerRadius(40, 150, Model.defaultSettings.corners)
      verify(r >= 16 && r <= 26, "got " + r)
      // The resting pill is no longer a capsule.
      verify(Model.cornerRadius(16, 32, Model.defaultSettings.corners) < 14)
    }

    function test_never_rounder_than_the_body_allows() {
      compare(Model.cornerRadius(40, 20, 100), 10)
      compare(Model.cornerRadius(4, 8, 50), 4)
      compare(Model.cornerRadius(0, 32, 50), 0)
    }

    function test_a_bad_setting_is_the_default() {
      compare(Model.cornerRadius(40, 150, "junk"), Model.cornerRadius(40, 150, 50))
      compare(Model.cornerRadius(40, 150, undefined), Model.cornerRadius(40, 150, 50))
      compare(Model.cornerRadius(40, 150, 900), 40)
      compare(Model.cornerRadius(40, 150, -3), Model.crispRadius)
    }
  }

  TestCase {
    name: "Thickness"

    readonly property var pill: ({ w: 126, h: 32, r: 16 })

    function test_regular_is_untouched() {
      compare(Model.restingSize(pill, "idle", "regular", false), pill)
      compare(Model.restingSize(pill, "idle", undefined, false), pill)
      compare(Model.restingSize(pill, "idle", "constructor", false), pill)
      verify(!Model.isSlim("idle", "regular", false))
    }

    function test_thin_is_a_line_until_the_pointer_is_near() {
      var line = Model.restingSize(pill, "idle", "thin", false)
      compare(line.h, 8)
      compare(line.r, 4)
      verify(line.w <= pill.w)
      compare(Model.restingSize(pill, "idle", "hairline", false).h, 4)
      compare(Model.restingSize(pill, "idle", "thin", true), pill)
    }

    function test_whatever_is_going_on_rests_as_a_line() {
      var wide = { w: 300, h: 32, r: 16 }
      compare(Model.restingSize(wide, "media", "thin", false).w, Model.thinWidth)
      verify(Model.isSlim("timer", "thin", false))
      verify(Model.isSlim("inbox", "hairline", false))
      verify(Model.isSlim("recording", "thin", false))
    }

    function test_banners_and_opened_views_are_never_thin() {
      var banner = { w: 404, h: 78, r: 34 }
      compare(Model.restingSize(banner, "notification", "thin", false), banner)
      verify(!Model.isSlim("notification", "thin", false))
      verify(!Model.isSlim("hud-progress", "thin", false))
      verify(!Model.isSlim("settings", "thin", false))
      verify(!Model.isSlim("idle-expanded", "thin", false))
      verify(!Model.isSlim("hidden", "thin", false))
    }
  }

  TestCase {
    name: "Width"

    readonly property var pill: ({ w: 126, h: 32, r: 16 })
    readonly property var hover: ({ w: 138, h: 34, r: 17 })

    function test_the_setting_is_kept_in_range() {
      compare(Model.restWidth(200), 200)
      compare(Model.restWidth("180"), 180)
      compare(Model.restWidth(199.6), 200)
      compare(Model.restWidth(5), Model.collapsedWidthRange.min)
      compare(Model.restWidth(9000), Model.collapsedWidthRange.max)
      compare(Model.restWidth(undefined), 126)
      compare(Model.restWidth(null), 126)
      compare(Model.restWidth(""), 126)
      compare(Model.restWidth("wide"), 126)
      compare(Model.restWidth(true), 126)
      compare(Model.defaultSettings.collapsedWidth, 126)
    }

    function test_the_pill_is_as_wide_as_it_is_set() {
      compare(Model.collapsedSize(pill, "idle", 220, 0).w, 220)
      compare(Model.collapsedSize(pill, "idle", 60, 0).w, 60)
      compare(Model.collapsedSize(pill, "idle", 220, 0).h, 32)
      // Hovered it is a little wider still.
      compare(Model.collapsedSize(hover, "idle-hover", 220, 0).w, 232)
    }

    function test_the_default_is_what_it_always_was() {
      compare(Model.collapsedSize(pill, "idle", 126, 0).w, 126)
      compare(Model.collapsedSize(hover, "idle-hover", 126, 0).w, 138)
      // Short text leaves it alone; long text widens it, 22 a side.
      compare(Model.collapsedSize(pill, "idle", 126, 40).w, 126)
      compare(Model.collapsedSize(pill, "idle", 126, 130).w, 174)
      compare(Model.collapsedSize(pill, "idle", 126, 900).w, 260)
    }

    function test_never_narrower_than_what_it_shows() {
      var w = Model.collapsedSize(pill, "idle", 40, 50).w
      verify(w >= 50 + 20, "got " + w)
      verify(w < 50 + 44)
      // Nothing to show (the lens, or plain): exactly as set.
      compare(Model.collapsedSize(pill, "idle", 40, 0).w, 40)
    }

    function test_an_activity_is_never_narrower_than_the_pill() {
      var media = { w: 300, h: 32, r: 16 }
      compare(Model.collapsedSize(media, "media", 126, 0).w, 300)
      compare(Model.collapsedSize(media, "media", 360, 0).w, 360)
      compare(Model.collapsedSize(media, "media", 60, 0).w, 300)
    }

    function test_banners_and_opened_views_keep_their_width() {
      var banner = { w: 404, h: 78, r: 34 }
      compare(Model.collapsedSize(banner, "notification", 60, 0), banner)
      compare(Model.collapsedSize(banner, "settings", 400, 0), banner)
      compare(Model.collapsedSize({ w: 0, h: 32, r: 16 }, "hidden", 200, 0).w, 0)
    }

    function test_around_a_camera_cutout_the_cutout_decides() {
      var cut = { w: 200, h: 38, r: 10 }
      compare(Model.collapsedSize(cut, "idle", 0, 0).w, 200)
      compare(Model.collapsedSize({ w: 212, h: 38, r: 10 }, "idle-hover", 0, 0).w, 212)
      compare(Model.collapsedSize(cut, "media", 0, 0), cut)
    }

    function test_a_thin_island_is_a_line_of_that_width() {
      compare(Model.restingSize(pill, "idle", "thin", false, 220).w, 126)
      compare(Model.restingSize({ w: 220, h: 32, r: 16 }, "idle", "thin", false, 220).w, 220)
      compare(Model.restingSize({ w: 300, h: 32, r: 16 }, "media", "thin", false, 80).w, 80)
      compare(Model.restingSize({ w: 300, h: 32, r: 16 }, "media", "hairline", false, 80).h, 4)
      // Near the pointer it is the full view again.
      compare(Model.restingSize({ w: 300, h: 32, r: 16 }, "media", "thin", true, 80).w, 300)
    }
  }

  TestCase {
    name: "Liquid"

    function test_the_lean_follows_the_lag_and_is_kept_small() {
      compare(Model.leanFor(100, 100, 8), 0)
      verify(Model.leanFor(90, 100, 8) < 0)
      verify(Model.leanFor(110, 100, 8) > 0)
      compare(Model.leanFor(0, 500, 8), -8)
      compare(Model.leanFor(900, 500, 8), 8)
      compare(Model.leanFor(NaN, 500, 8), 0)
      compare(Model.leanFor(90, 100, 0), 0)
    }

    function test_a_hanging_body_leans_from_the_edge_it_hangs_on() {
      var ear = Model.shoulder(60, 150, 1)
      var still = bounds(Model.notchOutline({ x0: 300, x1: 700, h: 150, r: 20, ear: ear }).fill)
      var leaning = points(Model.notchOutline({ x0: 300, x1: 700, h: 150, r: 20, ear: ear, lean: 10 }).fill)
      for (var i = 0; i < leaning.length; i++) {
        // The top edge has not moved; the lip has, by the whole lean.
        if (leaning[i][1] === 0) verify(leaning[i][0] >= still.x0 - 0.01 && leaning[i][0] <= still.x1 + 0.01)
        if (leaning[i][1] === 150) verify(leaning[i][0] >= 300 + 10 - 0.01)
      }
      compare(bounds(Model.notchOutline({ x0: 300, x1: 700, h: 150, r: 20, ear: ear, lean: 10 }).fill).y1, 150)
    }

    function test_a_floating_body_leans_about_its_middle() {
      var b = bounds(Model.capsuleShape(100, 6, 126, 32, 11, { lean: 8 }).fill)
      fuzzyCompare(b.x0, 100 - 4, 1.5)
      fuzzyCompare(b.x1, 226 + 4, 1.5)
      compare(b.y0, 6)
      compare(b.y1, 38)
    }

    function test_no_lean_against_a_screen_edge() {
      var ear = Model.shoulder(60, 150, 1)
      compare(Model.notchOutline({ x0: 600, x1: 1000, h: 150, r: 20, ear: ear, dockRight: 1, lean: 10 }).fill,
              Model.notchOutline({ x0: 600, x1: 1000, h: 150, r: 20, ear: ear, dockRight: 1 }).fill)
      compare(Model.capsuleShape(874, 6, 126, 32, 11, { dockRight: 1, lean: 10, sweep: ear }).fill,
              Model.capsuleShape(874, 6, 126, 32, 11, { dockRight: 1, sweep: ear }).fill)
    }

    function test_a_lean_never_tears_a_narrow_body() {
      var b = bounds(Model.capsuleShape(100, 0, 20, 8, 4, { lean: 500 }).fill)
      verify(b.x1 - b.x0 < 30)
    }
  }

  TestCase {
    name: "Corner"

    readonly property var sweep: ({ w: 12, h: 9 })

    function test_a_floating_island_grows_out_of_the_screen_edge() {
      var o = Model.capsuleShape(874, 6, 126, 32, 11, { dockRight: 1, sweep: sweep, rise: 6 })
      var b = bounds(o.fill)
      compare(b.x1, 1000)
      compare(b.x0, 874)
      // It sweeps into the edge above (as far as the gap allows) and below.
      compare(b.y0, 0)
      compare(b.y1, 38 + 9)
      // The rim starts and ends on the screen edge and is not closed.
      verify(!/Z/.test(o.rim))
      var rim = points(o.rim)
      compare(rim[0][0], 1000)
      compare(rim[rim.length - 1][0], 1000)
    }

    function test_left_mirrors_right() {
      var left = bounds(Model.capsuleShape(0, 6, 126, 32, 11, { dockLeft: 1, sweep: sweep, rise: 6 }).fill)
      compare(left.x0, 0)
      compare(left.x1, 126)
      compare(left.y0, 0)
      compare(left.y1, 47)
    }

    function test_free_it_is_the_plain_capsule() {
      compare(Model.capsuleShape(10, 6, 126, 32, 16, { sweep: sweep }).fill, Model.capsuleOutline(10, 6, 126, 32, 16))
      compare(Model.capsuleShape(10, 6, 126, 32, 16, null).rim, Model.capsuleOutline(10, 6, 126, 32, 16))
      compare(Model.capsuleShape(10, 6, 0, 32, 16, null).fill, "")
    }

    function test_settling_passes_through_every_shape_between() {
      var last = 0
      for (var t = 0; t <= 1.0001; t += 0.1) {
        var b = bounds(Model.capsuleShape(874, 6, 126, 32, 11, { dockRight: t, sweep: sweep, rise: 6 }).fill)
        verify(isFinite(b.x0) && isFinite(b.y0) && isFinite(b.y1))
        verify(b.y1 >= last - 0.001)
        last = b.y1
      }
    }
  }

  TestCase {
    name: "Color"

    function test_picked_colors() {
      compare(Model.pickedColor("#0A84FF"), "#0a84ff")
      compare(Model.pickedColor("#abc"), "#aabbcc")
      compare(Model.pickedColor(" #1c1c1e "), "#1c1c1e")
    }

    function test_anything_else_follows_the_theme() {
      compare(Model.pickedColor("theme"), "")
      compare(Model.pickedColor("black"), "")
      compare(Model.pickedColor("#12345"), "")
      compare(Model.pickedColor("red"), "")
      compare(Model.pickedColor("#gggggg"), "")
      compare(Model.pickedColor(undefined), "")
      compare(Model.pickedColor(null), "")
      compare(Model.pickedColor(7), "")
    }

    function test_light_bodies_get_dark_text() {
      verify(Model.isLightColor("#f2f2f7"))
      verify(Model.isLightColor("#ffd60a"))
      verify(!Model.isLightColor("#0f172a"))
      verify(!Model.isLightColor("#000000"))
      verify(!Model.isLightColor("theme"))
    }

    function test_every_swatch_is_a_usable_value() {
      var all = Model.bodySwatches.concat(Model.accentSwatches)
      for (var i = 0; i < all.length; i++) {
        var v = all[i].value
        verify(v === "theme" || v === "black" || Model.pickedColor(v) === v, all[i].name)
      }
    }

    function test_opacity_never_goes_clear() {
      compare(Model.bodyAlpha(100), 1)
      compare(Model.bodyAlpha(64), 0.64)
      compare(Model.bodyAlpha(0), 0.3)
      compare(Model.bodyAlpha(-20), 0.3)
      compare(Model.bodyAlpha(400), 1)
      compare(Model.bodyAlpha("80"), 0.8)
      compare(Model.bodyAlpha("junk"), 1)
      compare(Model.bodyAlpha(undefined), 1)
    }

    function test_nearest() {
      compare(Model.nearest([0.85, 1, 1.15, 1.3], 1), 1)
      compare(Model.nearest([0.85, 1, 1.15, 1.3], 1.2), 1.15)
      compare(Model.nearest([0.85, 1, 1.15, 1.3], 2), 1.3)
      compare(Model.nearest([0.85, 1, 1.15, 1.3], 0.1), 0.85)
    }
  }

  TestCase {
    name: "SettingsView"

    function test_the_panel_wins_while_the_island_is_open() {
      compare(Model.viewFor({ userExpanded: true, settingsOpen: true }), "settings")
      compare(Model.viewFor({ userExpanded: true, settingsOpen: true, inboxOpen: true }), "settings")
      compare(Model.viewFor({ userExpanded: true, settingsOpen: true, recording: true }), "settings")
    }

    function test_never_on_a_closed_island() {
      compare(Model.viewFor({ userExpanded: false, settingsOpen: true }), "idle")
      compare(Model.viewFor({ userExpanded: false, settingsOpen: true, notification: true }), "notification")
    }

    function test_the_panel_is_as_tall_as_its_page() {
      compare(Model.sizeFor("settings", { settingsHeight: 280 }, null).h, 280)
      compare(Model.sizeFor("settings", { settingsHeight: 9000 }, null).h, Model.settingsSize(346).h)
      compare(Model.sizeFor("settings", { settingsHeight: 10 }, null).h, 200)
      compare(Model.sizeFor("settings", {}, null).h, Model.sizes["settings"].h)
    }

    function test_it_has_a_size_and_the_cog() {
      var size = Model.sizeFor("settings", {}, null)
      verify(size.w > 400)
      verify(size.h > 250)
      verify(Model.cogViews.indexOf("settings") !== -1)
      verify(Model.cogViews.indexOf("idle-expanded") !== -1)
      verify(Model.cogViews.indexOf("inbox-expanded") !== -1)
      // Stop keeps its corner.
      compare(Model.cogViews.indexOf("recording-expanded"), -1)
      // Never on the resting pill or a banner.
      compare(Model.cogViews.indexOf("idle"), -1)
      compare(Model.cogViews.indexOf("notification"), -1)
    }

    function test_new_settings_have_defaults() {
      var d = Model.defaultSettings
      compare(d.flare, 60)
      compare(d.opacity, 100)
      compare(d.blur, true)
      compare(d.shadow, true)
      compare(d.accent, "theme")
      compare(d.bannerSeconds, 6)
      compare(d.previews, "always")
      compare(d.groupNotifications, true)
      compare(d.notificationSound, false)
      compare(d.thickness, "regular")
      compare(d.liquid, true)
      compare(d.banners, "show")
      compare(d.idleShow, ["time", "date", "battery", "event", "status"])
      // And only missing ones are ever filled in.
      var missing = Model.missingSettings({ opacity: 80, flare: 0, blur: false })
      compare(missing.indexOf("opacity"), -1)
      compare(missing.indexOf("flare"), -1)
      compare(missing.indexOf("blur"), -1)
      verify(missing.indexOf("accent") !== -1)
    }
  }

  TestCase {
    name: "SidePanel"

    function test_width_stays_in_range() {
      compare(Model.sideWidth(360), 360)
      compare(Model.sideWidth("420"), 420)
      compare(Model.sideWidth(10), Model.sideWidthRange.min)
      compare(Model.sideWidth(5000), Model.sideWidthRange.max)
      compare(Model.sideWidth(undefined), 360)
      compare(Model.sideWidth(""), 360)
      compare(Model.sideWidth("wide"), 360)
      compare(Model.sideWidth(null), 360)
    }

    function test_clock_faces() {
      compare(Model.clockFaces.map(function(f) { return f.value }), ["modern", "analog", "retro", "flip"])
      compare(Model.clockFace("retro"), "retro")
      compare(Model.clockFace("sundial"), "modern")
      compare(Model.clockFace(undefined), "modern")
      compare(Model.clockFace("constructor"), "modern")
      // Clicking the clock goes round all of them and back.
      compare(Model.nextClockFace("modern"), "analog")
      compare(Model.nextClockFace("analog"), "retro")
      compare(Model.nextClockFace("retro"), "flip")
      compare(Model.nextClockFace("flip"), "modern")
      compare(Model.nextClockFace("sundial"), "analog")
      // Every face says how tall it stands.
      for (var i = 0; i < Model.clockFaces.length; i++) verify(Model.clockFaces[i].h > 60)
    }

    function test_hands() {
      compare(Model.clockHands(0, 0, 0), { hour: 0, minute: 0, second: 0 })
      compare(Model.clockHands(3, 0, 0), { hour: 90, minute: 0, second: 0 })
      compare(Model.clockHands(15, 0, 0).hour, 90)
      compare(Model.clockHands(6, 30, 0), { hour: 195, minute: 180, second: 0 })
      // The minute hand creeps with the seconds, the hour hand with both.
      compare(Model.clockHands(0, 0, 30).minute, 3)
      compare(Model.clockHands(0, 0, 30).second, 180)
      fuzzyCompare(Model.clockHands(1, 30, 30).hour, 45.25, 0.0001)
      compare(Model.clockHands("x", null, undefined), { hour: 0, minute: 0, second: 0 })
    }

    function test_time_in_pieces() {
      var pm = Model.clockParts(13, 5, 9, true)
      compare(pm.hour, "1"); compare(pm.hour2, " 1"); compare(pm.minute, "05")
      compare(pm.second, "09"); compare(pm.suffix, "PM")
      compare(Model.clockParts(0, 0, 0, true).hour, "12")
      compare(Model.clockParts(0, 0, 0, true).suffix, "AM")
      compare(Model.clockParts(12, 0, 0, true).hour, "12")
      compare(Model.clockParts(12, 0, 0, true).suffix, "PM")
      compare(Model.clockParts(23, 59, 59, true).hour2, "11")
      var day = Model.clockParts(7, 5, 9, false)
      compare(day.hour, "7"); compare(day.hour2, "07"); compare(day.suffix, "")
      compare(Model.clockParts(0, 0, 0, false).hour2, "00")
      // Nonsense is held inside a day.
      compare(Model.clockParts(99, 99, 99, false).hour2, "23")
      compare(Model.clockParts(-4, -1, -1, false).minute, "00")
    }

    function test_weeks_in_a_month() {
      // December 2026 starts on a Tuesday.
      compare(Model.weeksIn(2026, 11, 0), 5)
      compare(Model.weeksIn(2026, 11, 1), 5)
      // February 2026 starts on a Sunday: four weeks exactly, Sunday first.
      compare(Model.weeksIn(2026, 1, 0), 4)
      compare(Model.weeksIn(2026, 1, 1), 5)
      // May 2027 starts on a Saturday: six weeks, either way.
      compare(Model.weeksIn(2027, 4, 0), 6)
      compare(Model.weeksIn(2027, 4, 1), 6)
    }

    function test_a_tall_panel_shows_everything() {
      var l = Model.sideLayout(1300, { clock: 96, weeks: 5, events: 2 })
      compare(l.clock, true)
      compare(l.calendar, true)
      compare(l.agenda, 2)
      compare(Model.sideCalendarHeight(l, 5), Model.sideMonthBase + 5 * Model.sideWeek + Model.sideDayHead + 2 * Model.sideEventRow)
    }

    function test_the_day_never_shows_more_than_a_few_events() {
      compare(Model.sideLayout(2000, { clock: 96, weeks: 5, events: 12 }).agenda, Model.sideEventsMax)
      // An empty day still gets a line ("Nothing scheduled").
      compare(Model.sideLayout(2000, { clock: 96, weeks: 5, events: 0 }).agenda, 1)
    }

    function test_a_shorter_panel_gives_up_the_day_then_the_month_then_the_clock() {
      var clock = 96
      var month = Model.sideMonthBase + 5 * Model.sideWeek + Model.sideGap
      var base = Model.sideHead + Model.sideListMin + clock + Model.sideGap
      // Room for the month and one event exactly.
      var one = Model.sideLayout(base + month + Model.sideDayHead + Model.sideEventRow, { clock: clock, weeks: 5, events: 3 })
      compare(one.calendar, true); compare(one.agenda, 1)
      // A little less: the month alone.
      var none = Model.sideLayout(base + month + Model.sideDayHead + Model.sideEventRow - 1, { clock: clock, weeks: 5, events: 3 })
      compare(none.calendar, true); compare(none.agenda, -1)
      compare(Model.sideCalendarHeight(none, 5), Model.sideMonthBase + 5 * Model.sideWeek)
      // Less still: the clock alone.
      var bare = Model.sideLayout(base + month - 1, { clock: clock, weeks: 5, events: 3 })
      compare(bare.clock, true); compare(bare.calendar, false)
      compare(Model.sideCalendarHeight(bare, 5), 0)
      // And then only the notifications, which always keep their room.
      var list = Model.sideLayout(base - 1, { clock: clock, weeks: 5, events: 3 })
      compare(list.clock, false); compare(list.calendar, false)
    }

    function test_the_month_can_be_switched_off() {
      var l = Model.sideLayout(1300, { clock: 96, calendar: false, weeks: 5, events: 2 })
      compare(l.clock, true)
      compare(l.calendar, false)
      compare(l.agenda, -1)
    }

    function test_a_longer_month_needs_more_room() {
      var h = Model.sideHead + Model.sideListMin + 96 + Model.sideGap + Model.sideMonthBase + 5 * Model.sideWeek + Model.sideGap
      compare(Model.sideLayout(h, { clock: 96, weeks: 5 }).calendar, true)
      compare(Model.sideLayout(h, { clock: 96, weeks: 6 }).calendar, false)
    }

    function test_nonsense_gets_nothing() {
      var l = Model.sideLayout(undefined, null)
      compare(l.clock, false); compare(l.calendar, false); compare(l.agenda, -1)
      compare(Model.sideCalendarHeight(null, 5), 0)
    }

    function test_the_way_out_is_offered_beside_the_cog() {
      verify(Model.dockViews.length > 0)
      for (var i = 0; i < Model.dockViews.length; i++)
        verify(Model.cogViews.indexOf(Model.dockViews[i]) !== -1, Model.dockViews[i])
      // The settings have the whole top row to themselves.
      compare(Model.dockViews.indexOf("settings"), -1)
      compare(Model.dockViews.indexOf("idle"), -1)
    }

    function test_its_settings_have_defaults() {
      var d = Model.defaultSettings
      compare(d.sideOpen, false)
      compare(d.sideWidth, 360)
      compare(d.sidePush, false)
      compare(d.sideClock, "modern")
      compare(d.sideSeconds, true)
      compare(d.sideCalendar, true)
      verify(Model.isSetting("sideClock"))
      verify(Model.isSetting("sideOpen"))
    }
  }

  TestCase {
    name: "Segments"

    function test_digits() {
      compare(Model.segments("8"), "abcdefg")
      compare(Model.segments("1"), "bc")
      compare(Model.segments(7), "abc")
      compare(Model.segments("0").indexOf("g"), -1)
      compare(Model.segments(" "), "")
      compare(Model.segments("x"), "")
      compare(Model.segments("constructor"), "")
      compare(Model.segments(undefined), "")
    }

    function test_one_shape_per_lit_segment() {
      function shapes(lit) {
        var p = Model.segmentPath(lit, 20, 36, 4, 0.5, 0)
        return p === "" ? 0 : p.split("Z").length - 1
      }
      compare(shapes("abcdefg"), 7)
      compare(shapes(Model.segments("1")), 2)
      compare(shapes(Model.segments("4")), 4)
      compare(shapes(""), 0)
      compare(shapes("xyz"), 0)
    }

    function test_segments_stay_in_the_box() {
      var nums = Model.segmentPath("abcdefg", 20, 36, 4, 0.5, 0).match(/-?[0-9.]+ -?[0-9.]+/g)
      verify(nums.length >= 42)
      for (var i = 0; i < nums.length; i++) {
        var xy = nums[i].split(" ")
        verify(Number(xy[0]) >= 0 && Number(xy[0]) <= 20, nums[i])
        verify(Number(xy[1]) >= 0 && Number(xy[1]) <= 36, nums[i])
      }
    }

    function test_a_slant_leans_the_top_to_the_right() {
      var straight = Model.segmentPath("a", 20, 36, 4, 0.5, 0)
      var leaning = Model.segmentPath("a", 20, 36, 4, 0.5, 0.1)
      var x0 = Number(straight.split(" ")[1]), x1 = Number(leaning.split(" ")[1])
      verify(x1 > x0)
      // The bottom goes the other way, about the middle.
      var low0 = Number(Model.segmentPath("d", 20, 36, 4, 0.5, 0).split(" ")[1])
      var low1 = Number(Model.segmentPath("d", 20, 36, 4, 0.5, 0.1).split(" ")[1])
      verify(low1 < low0)
    }
  }

  TestCase {
    name: "InnerCorners"

    function test_the_default_keeps_the_card_as_drawn() {
      compare(Model.innerRadius(11, 50), 11)
      compare(Model.innerRadius(18, 50), 18)
    }

    function test_cards_follow_the_dial() {
      verify(Model.innerRadius(11, 5) < 4)
      verify(Model.innerRadius(11, 5) > 0)
      verify(Model.innerRadius(11, 100) > 11)
      verify(Model.innerRadius(11, 25) < Model.innerRadius(11, 50))
      // Nothing to go on: the default.
      compare(Model.innerRadius(11, undefined), 11)
      compare(Model.innerRadius(11, "round"), 11)
      compare(Model.innerRadius(undefined, 50), 0)
    }
  }
}
