.pragma library

// Pure helpers for the island. No QML types in here so the logic can be read
// (and reasoned about) without the scene around it.

// Base geometry for each view, in unscaled pixels. The island springs between
// these; `r` is the corner radius, which for the compact views is half the
// height so the shape stays a true capsule.
var sizes = {
  "idle":          { w: 126, h: 32, r: 16 },
  "idle-hover":    { w: 138, h: 34, r: 17 },
  "hidden":        { w: 0,   h: 32, r: 16 },
  "media":         { w: 300, h: 32, r: 16 },
  "recording":     { w: 232, h: 32, r: 16 },
  "mic":           { w: 214, h: 32, r: 16 },
  "hud-progress":  { w: 310, h: 36, r: 18 },
  "hud-label":     { w: 310, h: 36, r: 18 },
  "hud-track":     { w: 368, h: 66, r: 28 },
  "hud-toast":     { w: 368, h: 66, r: 28 },
  "media-expanded": { w: 404, h: 186, r: 42 },
  "recording-expanded": { w: 392, h: 76, r: 34 },
  "recording-media-expanded": { w: 404, h: 145, r: 40 },
  "idle-expanded": { w: 424, h: 150, r: 40 },
  "notification":  { w: 404, h: 78, r: 34 },
  "inbox":         { w: 200, h: 32, r: 16 },
  "timer":         { w: 236, h: 32, r: 16 },
  "stopwatch":     { w: 236, h: 32, r: 16 },
  "activity":      { w: 256, h: 32, r: 16 },
  "calendar":      { w: 300, h: 32, r: 16 },
  "clock-expanded": { w: 380, h: 132, r: 40 },
  "activity-expanded": { w: 392, h: 104, r: 38 },
  "calendar-expanded": { w: 500, h: 262, r: 40 },
  "notification-actions": { w: 404, h: 118, r: 38 },
  "settings":      { w: 500, h: 310, r: 38 }
}

// Compact activities in priority order. The first one present owns the pill;
// the second one, if any, gets the detached bubble on the right.
var activityOrder = ["recording", "timer", "activity", "media", "stopwatch", "calendar", "mic", "inbox"]

function activities(flags) {
  var out = []
  for (var i = 0; i < activityOrder.length; i++)
    if (flags[activityOrder[i]]) out.push(activityOrder[i])
  return out
}

// Which view the island shows. Transient HUDs win over everything except an
// island the user deliberately opened, since a volume tick while reading the
// expanded player should not throw the player away.
function viewFor(state) {
  if (state.userExpanded && state.settingsOpen) return "settings"
  if (state.userExpanded && state.inboxOpen) return "inbox-expanded"
  if (state.userExpanded && state.outputsOpen) return "outputs-expanded"
  if (state.userExpanded && state.calendarOpen) return "calendar-expanded"
  if (state.userExpanded) {
    // Recording takes the top of an opened island so it can be stopped from
    // there; music, if any, rides along underneath.
    if (state.recording) return state.hasMedia ? "recording-media-expanded" : "recording-expanded"
    // Otherwise open whatever was clicked: the pill's activity, or the
    // bubble's when the bubble was the thing clicked.
    var focus = state.focus || state.primary
    if (focus === "timer" || focus === "stopwatch") return "clock-expanded"
    if (focus === "activity") return "activity-expanded"
    if (focus === "calendar") return "calendar-expanded"
    if (focus === "media" && state.hasMedia) return "media-expanded"
    return state.hasMedia && focus !== "calendar" ? "media-expanded" : "idle-expanded"
  }
  if (state.hud && state.hud.layout === "progress") return "hud-progress"
  if (state.notification) return state.notificationActions ? "notification-actions" : "notification"
  if (state.hud) return state.hud.layout === "progress" ? "hud-progress"
    : (state.hud.layout === "track" ? "hud-track"
      : (state.hud.layout === "toast" ? "hud-toast" : "hud-label"))
  if (state.primary) return state.primary
  if (state.idleHidden) return "hidden"
  return state.hovered ? "idle-hover" : "idle"
}

// The opened inbox: a header (title, Do Not Disturb, Clear), then the rows.
// It grows with its contents up to about four notifications, then scrolls.
var inboxRowHeight = 58
var inboxRowGap = 6
var inboxHeaderHeight = 30
var inboxGroupHeight = 24
var inboxListMax = 4 * 58 + 3 * 6

function inboxRowHeightOf(row) {
  return row && row.kind === "group" ? inboxGroupHeight : inboxRowHeight
}

// Height of the list for these rows (see inboxRows), before the cap.
function inboxListHeight(rows) {
  var total = 0
  for (var i = 0; i < rows.length; i++) total += inboxRowHeightOf(rows[i]) + (i > 0 ? inboxRowGap : 0)
  return total
}

// `listHeight` is the uncapped height of the rows; 0 for an empty inbox.
function inboxSize(listHeight) {
  if (!(listHeight > 0)) return { w: 420, h: 14 + inboxHeaderHeight + 44 + 14, r: 34 }
  return { w: 420, h: 14 + inboxHeaderHeight + 8 + Math.min(inboxListMax, listHeight) + 14, r: 36 }
}

// The inbox as the rows to draw, newest first. With grouping on, an app with
// several notifications waiting is one "stack" row (its newest, plus a
// count) until it is opened; opened, it is a "group" heading followed by its
// notifications. `expanded` maps an app's name to true while it is open.
function appKey(entry) {
  return String(entry && entry.app || "") || "Notification"
}

function inboxRows(items, grouped, expanded) {
  var list = Array.isArray(items) ? items : []
  if (!grouped) return list.map(function(e) { return { kind: "item", entry: e, app: appKey(e) } })
  var order = []
  // App names come from whoever sent the notification: keep them away from
  // the names every object already answers to ("constructor" and friends).
  var byApp = Object.create(null)
  for (var i = 0; i < list.length; i++) {
    var key = appKey(list[i])
    if (!byApp[key]) { byApp[key] = []; order.push(key) }
    byApp[key].push(list[i])
  }
  var rows = []
  for (var j = 0; j < order.length; j++) {
    var app = order[j]
    var entries = byApp[app]
    if (entries.length === 1) {
      rows.push({ kind: "item", entry: entries[0], app: app })
    } else if (expanded && Object.prototype.hasOwnProperty.call(expanded, app) && expanded[app]) {
      rows.push({ kind: "group", app: app, count: entries.length })
      for (var k = 0; k < entries.length; k++) rows.push({ kind: "item", entry: entries[k], app: app, grouped: true })
    } else {
      rows.push({ kind: "stack", entry: entries[0], app: app, count: entries.length })
    }
  }
  return rows
}

// Output picker: a header plus one row per audio output.
function outputsSize(count) {
  var rows = Math.max(1, Math.min(6, count))
  return { w: 392, h: 16 + 22 + 8 + rows * 40 + (rows - 1) * 4 + 16, r: 36 }
}

// The settings panel is as tall as the page it is showing, up to this.
var settingsMaxHeight = 412
function settingsSize(height) {
  var base = sizes["settings"]
  var h = Number(height)
  if (!(h > 0)) return base
  return { w: base.w, h: Math.max(200, Math.min(settingsMaxHeight, Math.round(h))), r: base.r }
}

// The opened views that carry the settings cog in their top right corner.
// Not the recording ones: their corner belongs to Stop.
var cogViews = ["settings", "idle-expanded", "media-expanded", "inbox-expanded", "clock-expanded",
                "activity-expanded", "outputs-expanded", "calendar-expanded"]

// Views that sit on the notch itself; with a measured notch they grow to
// clear the camera cutout with room for content on both sides.
var compactViews = ["idle", "idle-hover", "media", "recording", "mic", "inbox", "timer",
                    "stopwatch", "activity", "calendar"]

function sizeFor(view, counts, notch) {
  var base
  if (view === "inbox-expanded") base = inboxSize(counts && counts.inboxHeight || 0)
  else if (view === "settings") base = settingsSize(counts && counts.settingsHeight || 0)
  else if (view === "outputs-expanded") base = outputsSize(counts && counts.outputs || 0)
  else base = sizes[view] || sizes["idle"]
  if (!notch || !(notch.w > 0) || compactViews.indexOf(view) === -1) return base
  var h = Math.max(base.h, notch.h > 0 ? notch.h : base.h)
  if (view === "idle" || view === "idle-hover") {
    var r = notch.r > 0 ? notch.r : h / 2
    return { w: notch.w + (view === "idle-hover" ? 12 : 0), h: h, r: Math.min(r, h / 2) }
  }
  // 60px of content either side of the cutout.
  return { w: Math.max(base.w, notch.w + 120), h: h, r: h / 2 }
}

// "25", "25m", "90s", "1h30m", "1:30" (m:s) or "1:30:00" (h:m:s) -> seconds.
function parseDuration(text) {
  var t = String(text || "").trim().toLowerCase()
  if (!t) return 0
  if (/^\d+$/.test(t)) return parseInt(t, 10) * 60
  if (/^\d+(:\d{1,2}){1,2}$/.test(t)) {
    var parts = t.split(":").map(function(p) { return parseInt(p, 10) })
    return parts.length === 2 ? parts[0] * 60 + parts[1] : parts[0] * 3600 + parts[1] * 60 + parts[2]
  }
  var total = 0
  var matched = false
  var re = /(\d+(?:\.\d+)?)\s*(h|hr|hours?|m|min|mins|minutes?|s|sec|secs|seconds?)/g
  var m
  while ((m = re.exec(t)) !== null) {
    matched = true
    var n = parseFloat(m[1])
    var u = m[2].charAt(0)
    total += u === "h" ? n * 3600 : (u === "m" ? n * 60 : n)
  }
  return matched ? Math.round(total) : 0
}

// 272.4s -> "4:32"; with tenths -> "4:32.4". Hours when needed.
function formatClock(seconds, tenths) {
  var s = Math.max(0, Number(seconds) || 0)
  var whole = Math.floor(s)
  var text = formatTime(whole)
  if (tenths) text += "." + Math.floor((s - whole) * 10)
  return text
}

// Bluetooth device icon names (freedesktop) -> Nerd Font glyph.
function deviceGlyph(icon) {
  var i = String(icon || "").toLowerCase()
  if (i.indexOf("headset") !== -1 || i.indexOf("headphone") !== -1) return "󰋋"
  if (i.indexOf("speaker") !== -1 || i.indexOf("audio") !== -1) return "󰓃"
  if (i.indexOf("keyboard") !== -1) return "󰌌"
  if (i.indexOf("mouse") !== -1 || i.indexOf("tablet") !== -1) return "󰍽"
  if (i.indexOf("gaming") !== -1 || i.indexOf("joystick") !== -1) return "󰊴"
  if (i.indexOf("phone") !== -1) return "󰄜"
  if (i.indexOf("watch") !== -1) return "󰖉"
  if (i.indexOf("computer") !== -1) return "󰌢"
  return "󰂱"
}

// ---------------------------------------------------------------- calendar
// A small iCalendar reader: enough for "what is my next meeting". Handles
// folded lines, UTC / floating / TZID times (TZID times are read as local
// time), all-day events, and DAILY/WEEKLY recurrence with INTERVAL, BYDAY,
// COUNT, UNTIL and EXDATE. Other recurrences show their first occurrence.

function icsDate(value) {
  var v = String(value || "").trim()
  var m = /^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z)?)?$/.exec(v)
  if (!m) return null
  var y = +m[1], mo = +m[2] - 1, d = +m[3]
  if (m[4] === undefined) return { time: new Date(y, mo, d).getTime(), allDay: true }
  var h = +m[4], mi = +m[5], se = +m[6]
  var time = m[7] ? Date.UTC(y, mo, d, h, mi, se) : new Date(y, mo, d, h, mi, se).getTime()
  return { time: time, allDay: false }
}

function icsUnescape(v) {
  return String(v || "").replace(/\\n/gi, " ").replace(/\\([,;\\])/g, "$1").trim()
}

var weekdayCodes = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]

function occurrence(ev, start, duration) {
  return { title: ev.title, start: start, end: start + duration, allDay: ev.allDay, url: ev.url, location: ev.location, free: ev.free === true, source: ev.source }
}

// The link worth opening for an event: its URL, else the first meeting link
// in its location or description (Meet, Zoom, Teams all put one there).
function firstLink(text) {
  var m = /https?:\/\/[^\s<>"'\\]+/.exec(String(text || ""))
  return m ? m[0] : ""
}

function expandEvent(ev, from, to) {
  var out = []
  if (!ev.rrule) {
    if (ev.end > from && ev.start < to) out.push(ev)
    return out
  }
  var rule = {}
  ev.rrule.split(";").forEach(function(part) {
    var kv = part.split("=")
    if (kv.length === 2) rule[kv[0].toUpperCase()] = kv[1]
  })
  var freq = rule.FREQ
  var interval = Math.max(1, parseInt(rule.INTERVAL || "1", 10))
  var until = rule.UNTIL ? (icsDate(rule.UNTIL) || {}).time : Infinity
  var count = rule.COUNT ? parseInt(rule.COUNT, 10) : Infinity
  var duration = ev.end - ev.start
  var first = new Date(ev.start)
  if (freq === "MONTHLY" || freq === "YEARLY") {
    // Same date every month / year (the common cases: rent, birthdays).
    var step = freq === "MONTHLY" ? interval : interval * 12
    for (var k = 0, made = 0; k < 2400 && made < count; k++) {
      var occ = new Date(first.getFullYear(), first.getMonth() + k * step, first.getDate(),
                         first.getHours(), first.getMinutes(), first.getSeconds())
      if (occ.getDate() !== first.getDate()) continue
      var ot = occ.getTime()
      if (ot > until || ot > to) break
      made += 1
      if (ev.exdates.indexOf(ot) !== -1) continue
      if (ot + duration > from) out.push(occurrence(ev, ot, duration))
    }
    return out
  }
  if (freq !== "DAILY" && freq !== "WEEKLY") {
    if (ev.end > from && ev.start < to) out.push(ev)
    return out
  }
  var days = freq === "WEEKLY" && rule.BYDAY
    ? rule.BYDAY.split(",").map(function(d) { return weekdayCodes.indexOf(d.replace(/^[+-]?\d+/, "")) })
        .filter(function(d) { return d >= 0 })
    : [first.getDay()]
  var n = 0
  // Walk day by day (bounded): cheap for a week-ahead window.
  for (var i = 0; i < 3700 && n < count; i++) {
    var day = new Date(first.getFullYear(), first.getMonth(), first.getDate() + i,
                       first.getHours(), first.getMinutes(), first.getSeconds())
    var t = day.getTime()
    if (t > until || t > to) break
    var weeks = Math.floor(i / 7)
    var ok = freq === "DAILY" ? i % interval === 0
      : (weeks % interval === 0 && days.indexOf(day.getDay()) !== -1)
    if (!ok) continue
    n += 1
    if (ev.exdates.indexOf(t) !== -1) continue
    if (t + duration > from) out.push(occurrence(ev, t, duration))
  }
  return out
}

// Events overlapping [from, to), soonest first. All-day ones only when
// asked for (the month view wants them, "next meeting" does not).
function parseIcs(text, from, to, includeAllDay) {
  var lines = String(text || "").replace(/\r\n[ \t]/g, "").replace(/\n[ \t]/g, "").split(/\r?\n/)
  var events = []
  var ev = null
  // Which fetched source the lines belong to: each is announced before its
  // contents (see sourceMark). -1 for text that came with no announcement.
  var source = -1
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i]
    if (line.charCodeAt(0) === 64) {
      var mark = sourceMark.exec(line)
      if (mark) { source = +mark[1]; ev = null; continue }
    }
    if (line === "BEGIN:VEVENT") { ev = { title: "", start: 0, end: 0, allDay: false, rrule: "", exdates: [], cancelled: false, url: "", location: "", description: "", source: source }; continue }
    if (line === "END:VEVENT") {
      if (ev && ev.start && !ev.cancelled) {
        if (!ev.end) ev.end = ev.start + (ev.allDay ? 86400000 : 3600000)
        if (!ev.url) ev.url = firstLink(ev.location) || firstLink(ev.description)
        events = events.concat(expandEvent(ev, from, to))
      }
      ev = null
      continue
    }
    if (!ev) continue
    var colon = line.indexOf(":")
    if (colon < 0) continue
    var name = line.substring(0, colon).split(";")[0].toUpperCase()
    var value = line.substring(colon + 1)
    if (name === "SUMMARY") ev.title = icsUnescape(value)
    else if (name === "DTSTART") { var ds = icsDate(value); if (ds) { ev.start = ds.time; ev.allDay = ds.allDay } }
    else if (name === "DTEND") { var de = icsDate(value); if (de) ev.end = de.time }
    else if (name === "RRULE") ev.rrule = value
    else if (name === "URL") ev.url = value.trim()
    else if (name === "LOCATION") ev.location = icsUnescape(value)
    else if (name === "DESCRIPTION") ev.description = icsUnescape(value)
    else if (name === "X-GOOGLE-CONFERENCE") ev.url = ev.url || value.trim()
    else if (name === "EXDATE") value.split(",").forEach(function(v) { var x = icsDate(v); if (x) ev.exdates.push(x.time) })
    else if (name === "STATUS" && value.toUpperCase() === "CANCELLED") ev.cancelled = true
    // Shown as free in its calendar: on the day, but it books no time.
    else if (name === "TRANSP") ev.free = value.trim().toUpperCase() === "TRANSPARENT"
  }
  return onceAcrossCalendars(events.filter(function(e) { return includeAllDay || !e.allDay })
    .sort(function(a, b) { return a.start - b.start }))
}

// ------------------------------------------------------- several calendars
// The fetch writes one of these before each source's contents:
// "@@ISLAND-SOURCE <index> <how it went>".
var sourceMark = /^@@ISLAND-SOURCE (\d+) /

// The same meeting in two of the calendars (an invitation kept in both the
// work and the personal one) is shown once, as the first calendar's. Twice
// in one calendar is that calendar's business.
function onceAcrossCalendars(events) {
  function keyOf(e) { return e.start + "|" + e.end + "|" + (e.allDay ? 1 : 0) + "|" + e.title }
  // Whose it is does not depend on the order the events happen to be in.
  var first = {}
  var i
  for (i = 0; i < events.length; i++) {
    var key = keyOf(events[i])
    if (!first.hasOwnProperty(key) || events[i].source < first[key]) first[key] = events[i].source
  }
  return events.filter(function(e) { return first[keyOf(e)] === e.source })
}

// What each fetched source calls itself (X-WR-CALNAME), by its index:
// two Google calendars have links that look the same, so the name is what
// tells them apart. A source that gives none is not in the map.
function calendarNames(text) {
  var out = {}
  var source = -1
  var re = /^(?:@@ISLAND-SOURCE (\d+) [^\r\n]*|X-WR-CALNAME[^:\r\n]*:([^\r\n]*))\r?$/gm
  var body = String(text || "")
  var m
  while ((m = re.exec(body)) !== null) {
    if (m[1] !== undefined) { source = +m[1]; continue }
    if (source < 0 || out[source] !== undefined) continue
    var name = plainLine(icsUnescape(m[2])).substring(0, 48).trim()
    if (name) out[source] = name
  }
  return out
}

// The tint of a calendar's events, by where it stands among the user's
// own: the first keeps the accent, so one calendar looks as it always did.
var calendarTints = ["accent", "green", "magenta", "cyan", "orange"]
function calendarTint(place) {
  var n = Math.floor(Number(place))
  return n >= 0 ? calendarTints[n % calendarTints.length] : ""
}
// An event's tint. `place` is its calendar's among the user's own (-1 for
// none of them), `holiday` whether it comes from the holiday calendar.
// One whose calendar is not known keeps the old rule: orange for a whole
// day, the accent for the rest.
function eventTint(ev, place, holiday) {
  if (holiday === true) return "orange"
  return calendarTint(place) || (ev && ev.allDay ? "orange" : "accent")
}

function dayKey(time) {
  var d = new Date(time)
  return d.getFullYear() + "-" + d.getMonth() + "-" + d.getDate()
}

// Map of dayKey -> events for every day an event touches.
function eventsByDay(events) {
  var map = {}
  for (var i = 0; i < events.length; i++) {
    var e = events[i]
    var d = new Date(e.start)
    var day = new Date(d.getFullYear(), d.getMonth(), d.getDate())
    var last = e.allDay ? e.end - 1 : e.end - 1
    for (var n = 0; n < 62 && day.getTime() <= last; n++) {
      var key = dayKey(day.getTime())
      if (!map[key]) map[key] = []
      map[key].push(e)
      day = new Date(day.getFullYear(), day.getMonth(), day.getDate() + 1)
    }
  }
  return map
}

// ------------------------------------------------------------ booked hours
// A full day's work, against which a day's events are measured.
var workdayHours = 8

// How much of one day its events take, in milliseconds. `dayStart` is that
// day's midnight. Only events with a time count (an all-day one books no
// hours, nor does one its calendar shows as free); each is cut to the day,
// and two at once are counted once.
function bookedMs(events, dayStart) {
  var from = Number(dayStart)
  if (!isFinite(from)) return 0
  var d = new Date(from)
  var to = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1).getTime()
  var rows = Array.isArray(events) ? events : []
  var spans = []
  for (var i = 0; i < rows.length; i++) {
    var e = rows[i]
    if (!e || e.allDay || e.free === true) continue
    var a = Math.max(from, Number(e.start))
    var b = Math.min(to, Number(e.end))
    if (b > a) spans.push([a, b])
  }
  spans.sort(function(x, y) { return x[0] - y[0] })
  var total = 0
  var reached = -Infinity
  for (var k = 0; k < spans.length; k++) {
    if (spans[k][1] <= reached) continue
    total += spans[k][1] - Math.max(reached, spans[k][0])
    reached = spans[k][1]
  }
  return total
}
// The same as a share of the working day: 0 for a free day, 1 for eight
// hours or more.
function dayLoad(events, dayStart) {
  return Math.max(0, Math.min(1, bookedMs(events, dayStart) / (workdayHours * 3600000)))
}
// ----------------------------------------------------------------- the week
// The days from `start` on, each with what it holds, as rows to lay out one
// under another: a day's heading, then its events. `byDay` is the map from
// eventsByDay, `start` any moment of the first day, `today` any moment of
// today.
//   -> [{ kind: "day", time (its midnight), offset (days from today),
//         count, booked (ms) } | { kind: "event", time, event }]
var agendaDays = 7
function agendaRows(byDay, start, today, days) {
  var first = new Date(Number(start))
  var t = new Date(Number(today))
  if (isNaN(first.getTime()) || isNaN(t.getTime())) return []
  var n = Math.max(1, Math.min(31, Math.floor(Number(days) || agendaDays)))
  var todayStart = new Date(t.getFullYear(), t.getMonth(), t.getDate()).getTime()
  var map = byDay || {}
  var rows = []
  for (var i = 0; i < n; i++) {
    // By the calendar, not by 24 hours: a day the clocks change is still one day.
    var time = new Date(first.getFullYear(), first.getMonth(), first.getDate() + i).getTime()
    var list = map[dayKey(time)] || []
    rows.push({ kind: "day", time: time, offset: Math.round((time - todayStart) / 86400000),
                count: list.length, booked: bookedMs(list, time) })
    for (var k = 0; k < list.length; k++) rows.push({ kind: "event", time: time, event: list[k] })
  }
  return rows
}
// Where a day's heading is among the rows (-1: not there).
function agendaDayIndex(rows, time) {
  var list = Array.isArray(rows) ? rows : []
  var key = dayKey(Number(time))
  for (var i = 0; i < list.length; i++)
    if (list[i].kind === "day" && dayKey(list[i].time) === key) return i
  return -1
}

// How dark that makes the day in the month: nothing for a free day, a first
// step for anything at all, then deeper with every hour. A light body takes
// less, so its dark numerals stay readable.
function loadShade(load, light) {
  var l = Number(load)
  if (!isFinite(l) || l <= 0) return 0
  l = Math.min(1, l)
  return light === true ? 0.04 + 0.26 * l : 0.07 + 0.6 * l
}
// "5 hr 30 min", for the line under the month; nothing for a free day.
function bookedText(ms) {
  var minutes = Math.round((Number(ms) || 0) / 60000)
  if (!(minutes > 0)) return ""
  var hours = Math.floor(minutes / 60)
  var rest = minutes % 60
  if (hours === 0) return rest + " min"
  return hours + " hr" + (rest > 0 ? " " + rest + " min" : "")
}

// Google's public holiday calendars, by ISO country code (each one checked
// to answer). Name is what the picker shows.
var holidayCalendars = [
  { code: "IN", name: "India", id: "indian" },
  { code: "US", name: "United States", id: "usa" },
  { code: "GB", name: "United Kingdom", id: "uk" },
  { code: "CA", name: "Canada", id: "canadian" },
  { code: "AU", name: "Australia", id: "australian" },
  { code: "NZ", name: "New Zealand", id: "new_zealand" },
  { code: "IE", name: "Ireland", id: "irish" },
  { code: "DE", name: "Germany", id: "german" },
  { code: "FR", name: "France", id: "french" },
  { code: "ES", name: "Spain", id: "spain" },
  { code: "IT", name: "Italy", id: "italian" },
  { code: "NL", name: "Netherlands", id: "dutch" },
  { code: "JP", name: "Japan", id: "japanese" },
  { code: "KR", name: "South Korea", id: "south_korea" },
  { code: "SG", name: "Singapore", id: "singapore" },
  { code: "MY", name: "Malaysia", id: "malaysia" },
  { code: "ID", name: "Indonesia", id: "indonesian" },
  { code: "PH", name: "Philippines", id: "philippines" },
  { code: "AE", name: "UAE", id: "ae" },
  { code: "PK", name: "Pakistan", id: "pk" },
  { code: "BD", name: "Bangladesh", id: "bd" },
  { code: "LK", name: "Sri Lanka", id: "lk" },
  { code: "BR", name: "Brazil", id: "brazilian" },
  { code: "MX", name: "Mexico", id: "mexican" }
]

function holidayCalendar(code) {
  var c = String(code || "").toUpperCase()
  for (var i = 0; i < holidayCalendars.length; i++)
    if (holidayCalendars[i].code === c) return holidayCalendars[i]
  return null
}

function holidayUrl(code) {
  var h = holidayCalendar(code)
  return h ? "https://calendar.google.com/calendar/ical/en." + h.id + "%23holiday%40group.v.calendar.google.com/public/basic.ics" : ""
}

// "in 12m", "in 1h 5m", "now"
function untilText(start, now) {
  var s = Math.round((start - now) / 1000)
  if (s <= 30) return "now"
  var m = Math.ceil(s / 60)
  if (m < 60) return "in " + m + "m"
  return "in " + Math.floor(m / 60) + "h" + (m % 60 ? " " + (m % 60) + "m" : "")
}

// "now", "5m", "2h", "3d" — how long ago a notification arrived.
function ago(time, now) {
  var s = Math.max(0, Math.floor((Number(now) - Number(time)) / 1000))
  if (s < 60) return "now"
  if (s < 3600) return Math.floor(s / 60) + "m"
  if (s < 86400) return Math.floor(s / 3600) + "h"
  return Math.floor(s / 86400) + "d"
}

function pad2(n) {
  return n < 10 ? "0" + n : String(n)
}

function formatTime(seconds) {
  var s = Math.max(0, Math.floor(Number(seconds) || 0))
  var h = Math.floor(s / 3600)
  var m = Math.floor((s % 3600) / 60)
  var sec = s % 60
  return h > 0 ? h + ":" + pad2(m) + ":" + pad2(sec) : m + ":" + pad2(sec)
}

function clamp01(v) {
  var n = Number(v)
  if (!isFinite(n)) return 0
  return Math.max(0, Math.min(1, n))
}

function volumeIcon(volume, muted) {
  if (muted || volume <= 0.001) return "󰝟"
  if (volume < 0.34) return "󰕿"
  if (volume < 0.67) return "󰖀"
  return "󰕾"
}

function brightnessIcon(level) {
  if (level < 0.34) return "󰃞"
  if (level < 0.67) return "󰃟"
  return "󰃠"
}

var batteryDischarging = ["󰂎", "󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"]
var batteryCharging = ["󰢟", "󰢜", "󰂆", "󰂇", "󰂈", "󰢝", "󰂉", "󰢞", "󰂊", "󰂋", "󰂅"]

function batteryIcon(fraction, charging) {
  var i = Math.max(0, Math.min(10, Math.round(clamp01(fraction) * 10)))
  return charging ? batteryCharging[i] : batteryDischarging[i]
}

function percentText(fraction) {
  return Math.round(clamp01(fraction) * 100) + "%"
}

// MPRIS proxies (playerctld) mirror another player; showing them would put
// every track in the island twice.
function isProxyPlayer(player) {
  var dbusName = String(player && player.dbusName || "").toLowerCase()
  var entry = String(player && player.desktopEntry || "").toLowerCase()
  return dbusName.indexOf("playerctld") !== -1 || entry === "playerctld"
}

function playerKey(player) {
  return player ? String(player.dbusName || player.identity || "") : ""
}

function hasTrack(player) {
  return !!(player && (player.trackTitle || player.trackArtist))
}

// How complete a player's track info is. When two players both claim to be
// playing (a music app plus a browser tab mirroring it), the one with cover
// art and a separate artist is the one worth showing.
function richness(player) {
  return (hasRealArt(player) ? 2 : 0) + (player.trackArtist ? 1 : 0)
}

// Chromium-based browsers hand MPRIS a temp file for artwork, and when the
// page gives none it is just the browser's own logo. It never outranks a
// player with a real cover.
function hasRealArt(player) {
  var url = String(player && player.trackArtUrl || "")
  if (!url) return false
  return url.indexOf("/.org.chromium.") === -1 && url.indexOf("/.com.google.Chrome.") === -1
    && url.indexOf("/.com.brave.") === -1 && url.indexOf("/.com.microsoft.Edge.") === -1
}

function normalizedTitle(player) {
  return String(player && player.trackTitle || "").toLowerCase().replace(/\s+/g, " ").trim()
}

// Two players showing one song: typically the Spotify app plus Chromium's
// mirror of it ("Boyfriend" vs "Boyfriend • Karan Aujla, Ikky", same length).
function sameTrack(a, b) {
  var ta = normalizedTitle(a)
  var tb = normalizedTitle(b)
  if (!ta || !tb) return false
  if (!(ta === tb || ta.indexOf(tb) === 0 || tb.indexOf(ta) === 0)) return false
  if (a.lengthSupported && b.lengthSupported && a.length > 0 && b.length > 0)
    return Math.abs(a.length - b.length) < 2
  return true
}

// Players worth considering: no proxies, something loaded, and of any pair
// playing the same song only the one with the better metadata.
function candidates(players) {
  var list = []
  for (var i = 0; i < players.length; i++) {
    var p = players[i]
    if (!p || isProxyPlayer(p) || !hasTrack(p)) continue
    var duplicateOf = -1
    for (var j = 0; j < list.length; j++)
      if (sameTrack(p, list[j])) { duplicateOf = j; break }
    if (duplicateOf === -1) list.push(p)
    else if (richness(p) > richness(list[duplicateOf])) list[duplicateOf] = p
  }
  return list
}

// The island sticks with the player it is already showing (`currentKey`), so
// pausing keeps that player on screen even while a browser tab keeps claiming
// "Playing". It moves on only when another player starts playing (handled by
// the caller) or the current one goes away. Without a current player: the
// richest playing one, then the richest one at all.
function pickPlayer(players, currentKey) {
  var list = candidates(players)
  var current = null
  var playing = null
  var fallback = null
  for (var i = 0; i < list.length; i++) {
    var p = list[i]
    if (currentKey && playerKey(p) === currentKey) current = p
    if (p.isPlaying && (!playing || richness(p) > richness(playing))) playing = p
    if (!fallback || richness(p) > richness(fallback)) fallback = p
  }
  return current || playing || fallback
}

// Capture streams (something is recording from a microphone). Peak meters and
// monitor taps are capture streams too, but they are not a privacy signal.
function isMicStream(node) {
  if (!node || !node.isStream || node.isSink !== false) return false
  var name = String(node.name || "").toLowerCase()
  return name.indexOf("peak") === -1 && name.indexOf("monitor") === -1 && name.indexOf("cava") === -1
}

// Pull `colorN = "#rrggbb"` pairs out of a theme's colors.toml.
function parseColors(text) {
  var out = {}
  var re = /^\s*([A-Za-z0-9_]+)\s*=\s*"(#[0-9A-Fa-f]{6,8})"/gm
  var m
  while ((m = re.exec(String(text || ""))) !== null) out[m[1]] = m[2]
  return out
}

function parseConfig(configText) {
  try {
    var cfg = JSON.parse(String(configText || "{}"))
    return cfg && typeof cfg === "object" ? cfg : {}
  } catch (e) {
    return {}
  }
}

// This plugin's own entry in shell.json's plugins[] array doubles as its
// settings block, e.g. { "id": "...", "style": "notch" }.
function entryFor(cfg, pluginId) {
  var list = cfg && Array.isArray(cfg.plugins) ? cfg.plugins : []
  for (var i = 0; i < list.length; i++)
    if (list[i] && list[i].id === pluginId) return list[i]
  return {}
}

// Senders that are feedback noise rather than messages (Omarchy's rule).
function isEphemeralApp(appName) {
  var name = String(appName || "")
  return name === "notify-send" || name === "omarchy-action"
}

function stringHint(hints, name) {
  try {
    if (hints) {
      var value = hints[name]
      if (value !== undefined && value !== null) return String(value)
    }
  } catch (e) {}
  return ""
}

// omarchy-notification-send --exec passes the click command as a JSON argv.
function parseExecArgv(value) {
  var text = String(value || "")
  if (!text) return null
  var parsed
  try { parsed = JSON.parse(text) } catch (e) { return null }
  if (!Array.isArray(parsed) || parsed.length === 0) return null
  for (var i = 0; i < parsed.length; i++)
    if (typeof parsed[i] !== "string") return null
  return parsed
}

// Notification bodies may carry a little markup; the island shows text.
function plainText(value) {
  return String(value || "")
    .replace(/<br\s*\/?>/gi, " ")
    .replace(/<[^>]*>/g, "")
    .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"")
    .replace(/&#39;|&apos;/g, "'").replace(/&amp;/g, "&")
    .replace(/\s+/g, " ")
    .trim()
}

// Omarchy's OSD payloads ({ icon, message, value, max, duration }, as sent by
// `omarchy osd` and its callers), mapped onto island HUDs. `show` says
// whether volume and brightness levels should appear ({ volume, brightness });
// returns null for a payload the island should drop.
function osdGlyph(name) {
  var n = String(name || "").toLowerCase()
  if (n.indexOf("microphone-muted") === 0 || n === "microphone-off" || n === "mic-muted" || n === "mic-off") return "󰍭"
  if (n === "microphone" || n === "mic") return "󰍬"
  if (n === "keyboard") return "󰌌"
  if (n === "brightness" || n === "display") return "󰃠"
  if (n === "touchpad") return "󰟸"
  if (n === "touch" || n === "touchscreen") return "󰝁"
  if (n === "reboot" || n === "restart") return "󰜉"
  if (n === "shutdown" || n === "power" || n === "poweroff") return "󰐥"
  if (n === "logout" || n === "sign-out" || n === "leave") return "󰍃"
  if (n.indexOf("media") === 0 || n.indexOf("player") === 0) return "󰝚"
  if (n === "volume-muted" || n === "volume-mute" || n === "muted" || n === "mute") return "󰝟"
  if (n.indexOf("volume") === 0) return "󰕾"
  return String(name || "")
}

function osdHud(payload, show) {
  var p = payload || {}
  var key = String(p.icon || "").toLowerCase()
  var message = String(p.message || "")
  var max = Math.max(1, parseInt(p.max || "100", 10) || 100)
  var raw = parseInt(p.value, 10)
  var hasProgress = p.value !== undefined && p.value !== "" && !isNaN(raw) && message === ""
  var parsedDuration = parseInt(p.duration, 10)
  var duration = isNaN(parsedDuration) ? 1500 : Math.max(1500, parsedDuration)
  var volume = key.indexOf("volume") === 0 || key === "muted" || key === "mute"
  var off = /muted|-off$|^mute$/.test(key) || / disabled$/i.test(message)

  if (hasProgress) {
    var level = clamp01(raw / max)
    if (volume && !show.volume) return null
    if (key === "brightness" && !show.brightness) return null
    return {
      key: volume ? "volume" : (key === "brightness" ? "brightness" : "osd"),
      layout: "progress",
      icon: volume ? volumeIcon(level, off) : (key === "brightness" ? brightnessIcon(level) : osdGlyph(p.icon)),
      value: level,
      valueText: Math.round(level * 100) + "%",
      dim: off,
      duration: duration
    }
  }
  if (!message && !p.icon) return null
  return {
    key: "osd",
    layout: "label",
    // Switching outputs sends the device name with a volume icon.
    label: message,
    valueText: volume && !off && message ? "Playing on" : "",
    icon: osdGlyph(p.icon),
    dim: off,
    duration: duration
  }
}

// Every setting and its default, in the README's order. The island writes
// the missing ones into its shell.json entry so they can be edited in place.
var defaultSettings = {
  style: "notch",
  flare: 60,
  background: "theme",
  accent: "theme",
  opacity: 100,
  blur: true,
  shadow: true,
  idle: "pill",
  idleFace: "ticker",
  scale: 1,
  topMargin: 6,
  reserveSpace: true,
  keybind: "SUPER + ALT + I",
  monitor: "primary",
  position: "center",
  layer: "top",
  expandOnHover: false,
  clockFormat: "h:mm AP",
  mediaLingerSeconds: 30,
  notchWidth: 0,
  notchHeight: 0,
  notchRadius: 0,
  visualizerColor: "accent",
  textFont: "iA Writer Quattro V",
  glow: false,
  calendars: [],
  calendarLeadMinutes: 15,
  holidays: "auto",
  timerSound: true,
  bluetooth: true,
  camera: true,
  calendar: true,
  notifications: true,
  inbox: true,
  bannerSeconds: 6,
  previews: "always",
  groupNotifications: true,
  notificationSound: false,
  corners: 50,
  thickness: "regular",
  collapsedWidth: 126,
  liquid: true,
  banners: "show",
  idleShow: ["time", "date", "battery", "event", "status"],
  sideOpen: false,
  sideTucked: false,
  sideEdge: true,
  sideWidth: 360,
  sidePush: true,
  sideClock: "modern",
  sideSeconds: true,
  sideCalendar: true,
  sideGame: true,
  snoozeMinutes: 60,
  osd: true,
  volume: true,
  brightness: true,
  charging: true,
  trackChange: true,
  recording: true,
  mic: true,
  autoUpdate: false,
  mail: false,
  // The mailboxes to watch: [{ user, host, port }].
  mailAccounts: [],
  // Where a single mailbox was kept before there could be several. Still
  // read while the list is empty; emptied when the list is first written.
  mailUser: "",
  mailHost: "",
  mailPort: 993,
  mailEvery: 5,
  mailImportant: true,
  mailStarred: true,
  mailSenders: []
}

function missingSettings(settings) {
  var s = settings || {}
  return Object.keys(defaultSettings).filter(function(k) { return !(k in s) })
}

// ------------------------------------------------------------------
// Position: where the island sits across the screen, as the fraction of the
// screen width its center is at (0 left edge, 0.5 middle, 1 right edge).
// ------------------------------------------------------------------

// The "position" setting as a fraction: "left", "center", "right", or a
// percentage from 0 to 100. Null for anything else.
function parsePosition(value) {
  var v = typeof value === "string" ? value.trim().toLowerCase() : value
  if (v === "left") return 0
  if (v === "center") return 0.5
  if (v === "right") return 1
  var n = typeof v === "number" ? v : (typeof v === "string" && v !== "" ? Number(v) : NaN)
  if (!isFinite(n) || n < 0 || n > 100) return null
  return n / 100
}

function positionFraction(value) {
  var f = parsePosition(value)
  return f === null ? 0.5 : f
}

// What to store for a fraction: a word for the three places that have one,
// otherwise a percentage with one decimal.
function positionSetting(fraction) {
  var pct = Math.round(clamp01(fraction) * 1000) / 10
  if (pct === 0) return "left"
  if (pct === 50) return "center"
  if (pct === 100) return "right"
  return pct
}

// Left edge of an island `width` wide whose center wants to be at `fraction`
// of a `stageWidth` wide screen, kept `margin` clear of both edges (or of the
// left edge, with `marginRight` for the right). Near an edge the island
// stays whole and grows inwards instead of off the screen.
function islandLeft(stageWidth, width, fraction, margin, marginRight) {
  var lo = margin
  var hi = stageWidth - width - (marginRight === undefined ? margin : marginRight)
  if (hi <= lo) return (stageWidth - width) / 2
  return Math.max(lo, Math.min(hi, stageWidth * fraction - width / 2))
}

// The position for an island `width` wide whose center has been dragged to
// `center`. Pushed against an edge it docks there, so it stays flush whatever
// size it springs to, and it catches on the middle of the screen when it
// comes within `reach` of it.
function slidePosition(center, stageWidth, width, margin, reach) {
  var lo = margin + width / 2
  var hi = stageWidth - margin - width / 2
  if (!(stageWidth > 0) || hi <= lo) return 0.5
  if (center <= lo) return 0
  if (center >= hi) return 1
  if (Math.abs(center - stageWidth / 2) <= reach) return 0.5
  return center / stageWidth
}

// Hyprland's modifier mask for a key like "SUPER + ALT + I", and the key.
function parseKeybind(text) {
  var parts = String(text || "").split("+").map(function(p) { return p.trim() }).filter(function(p) { return p })
  if (parts.length === 0) return null
  var bits = { SHIFT: 1, CAPS: 2, CTRL: 4, CONTROL: 4, ALT: 8, MOD1: 8, MOD2: 16, MOD3: 32,
               SUPER: 64, WIN: 64, LOGO: 64, MOD4: 64, MOD5: 128 }
  var mask = 0
  for (var i = 0; i < parts.length - 1; i++) {
    var bit = bits[parts[i].toUpperCase()]
    if (bit === undefined) return null
    mask |= bit
  }
  return { mask: mask, key: parts[parts.length - 1] }
}

// ------------------------------------------------------------------
// Shape: the island's outline as SVG path data, so one place decides every
// curve and the scene only has to fill and stroke it.
// ------------------------------------------------------------------

function pathNumber(v) {
  var n = Math.round(v * 100) / 100
  return n === 0 ? "0" : String(n)
}

function pathPoint(x, y) {
  return pathNumber(x) + " " + pathNumber(y)
}

// A corner that eases into its turn, the way a squircle does. `r` is the
// radius a plain round corner would have and `room` the edge length the
// corner may use. With room to spare the curve starts further out (`a` from
// the corner) and bends gently; with none, as at the end of a pill, it is a
// true quarter circle. `c` is how far from the corner its handles sit.
function smoothCorner(r, room) {
  if (!(r > 0) || !(room > 0)) return { a: 0, c: 0 }
  var radius = Math.min(r, room)
  var q = Math.max(1, Math.min(1.3, room / radius))
  var a = radius * q
  // Keeps the curve as far from the corner as the round corner was.
  return { a: a, c: a * (2.3431 / q - 1) / 3 }
}

function mix(a, b, t) {
  return a + (b - a) * t
}

// How round a corner is drawn: `base` is the view's roundest radius (a full
// pill for the compact ones), `roundness` the "corners" setting from 0
// (crisp) to 100 (that roundest radius). The default sits between: clearly
// rounded, never a blob.
var crispRadius = 5
function cornerRadius(base, height, roundness) {
  var n = Number(roundness)
  var f = isFinite(n) ? Math.max(0, Math.min(100, n)) / 100 : 0.5
  var full = Math.max(0, Math.min(Number(base) || 0, (Number(height) || 0) / 2))
  return mix(Math.min(full, crispRadius), full, f)
}

// The cards inside (inbox rows, settings rows, the side panel's widgets)
// follow the same dial: `base` is what they are at the default setting.
function innerRadius(base, roundness) {
  var n = Number(roundness)
  var f = isFinite(n) ? Math.max(0, Math.min(100, n)) / 50 : 1
  return Math.round((Number(base) || 0) * Math.max(0.3, Math.min(1.4, f)) * 10) / 10
}

// Thickness: the resting island can be a thin line of light that thickens
// into the usual pill as the pointer comes near. Only the compact views
// slim down; banners, HUDs and anything opened are always full size.
var thinHeights = { thin: 8, hairline: 4 }
var thinWidth = 112
var thinViews = ["idle", "idle-hover", "media", "recording", "mic", "inbox", "timer",
                 "stopwatch", "activity", "calendar"]

function thinHeight(thickness) {
  var key = String(thickness)
  return Object.prototype.hasOwnProperty.call(thinHeights, key) ? thinHeights[key] : 0
}

function isSlim(view, thickness, near) {
  return thinHeight(thickness) > 0 && !near && thinViews.indexOf(view) !== -1
}

// `width` is the collapsed width the user set (see collapsedSize): the line
// is that long, whatever the pill would have needed for its content.
function restingSize(size, view, thickness, near, width) {
  if (!isSlim(view, thickness, near)) return size
  var h = thinHeight(thickness)
  return { w: Math.min(size.w, width > 0 ? width : thinWidth), h: h, r: h / 2 }
}

// How wide the collapsed island is: the "collapsedWidth" setting, in pixels
// before scaling. Anything unusable is the pill's own width.
var collapsedWidthRange = { min: 40, max: 400 }
function restWidth(value) {
  var n = typeof value === "number" || (typeof value === "string" && value.trim() !== "") ? Number(value) : NaN
  if (!isFinite(n)) return sizes["idle"].w
  return Math.max(collapsedWidthRange.min, Math.min(collapsedWidthRange.max, Math.round(n)))
}

// A collapsed view at the width the user set (`width`; 0 leaves the view's
// own, as around a real camera cutout). The resting pill is that wide, and
// wider when what it shows (`textWidth`) needs the room, with less padding
// the narrower it is asked to be. A compact activity (music, a timer) keeps
// the width its content needs and is never narrower than the pill, so the
// island does not shrink when something starts.
function collapsedSize(size, view, width, textWidth) {
  if (thinViews.indexOf(view) === -1) return size
  var set = Number(width) > 0
  if (view === "idle" || view === "idle-hover") {
    var hover = view === "idle-hover" ? 12 : 0
    var base = set ? Number(width) : size.w - hover
    var w = base
    if (textWidth > 0) {
      var pad = Math.max(20, Math.min(44, 44 * base / sizes["idle"].w))
      w = Math.min(Math.max(260, base), Math.max(base, Math.ceil(textWidth + pad)))
    }
    return { w: w + hover, h: size.h, r: size.r }
  }
  return set && width > size.w ? { w: Number(width), h: size.h, r: size.r } : size
}

// Liquid: while the island is slid along the edge its bottom trails behind
// where the pointer has it, then swings back and settles. `trail` is a
// sprung copy of `lead` (both in pixels); the lean is how far apart they
// are, kept small.
function leanFor(trail, lead, limit) {
  var d = (Number(trail) - Number(lead)) * 0.32
  if (!isFinite(d) || !(limit > 0)) return 0
  return Math.max(-limit, Math.min(limit, d))
}

// How big the notch's shoulders are: the concave sweeps that carry the top
// edge down into the body. `flare` is the setting (0 none, 100 widest),
// `unit` one scaled pixel. A short island gets shorter shoulders so its
// sides still have somewhere to go.
function shoulder(flare, height, unit) {
  var f = Math.max(0, Math.min(100, Number(flare))) / 100
  if (!(f > 0) || !(height > 0)) return { w: 0, h: 0 }
  var h = Math.min(16 * f * unit, height * 0.3)
  return { w: h * 1.3, h: h }
}

var shoulderHandle = 0.34

// Notch style: the body hangs from the top edge (y = 0) between x0 and x1,
// `h` tall, with shoulders `ear` ({ w, h }) and bottom corners of radius `r`.
// `dockLeft` / `dockRight` (0 to 1) say how far the island has settled into
// that corner of the screen: fully docked, the side lies on the screen edge,
// the shoulder on that side is gone, and the bottom corner turns into a
// sweep down the screen edge, so the island belongs to both edges.
//
// Returns { fill, rim }: the closed outline, and the open line that catches
// the light (everything but the edges the island is attached to).
function notchOutline(o) {
  var x0 = o.x0, x1 = o.x1, h = o.h
  var dl = clamp01(o.dockLeft || 0), dr = clamp01(o.dockRight || 0)
  var ear = o.ear || { w: 0, h: 0 }
  var k = shoulderHandle
  var width = Math.max(0, x1 - x0)
  var lew = ear.w * (1 - dl), leh = ear.h * (1 - dl)
  var rew = ear.w * (1 - dr), reh = ear.h * (1 - dr)
  // Round bottom corners, given what the shoulders leave of each side.
  var cl = smoothCorner(o.r, Math.min(width / 2, h - leh))
  var cr = smoothCorner(o.r, Math.min(width / 2, h - reh))
  // The sweep a docked corner makes down the screen edge.
  var sw = Math.min(ear.w, width / 2), sh = ear.h
  // Liquid: the bottom trails the top by `lean`, the whole body leaning
  // from the edge it hangs on. Not while it lies on a screen edge.
  var lean = leanWithin(o.lean, width) * (1 - dl) * (1 - dr)
  function at(x, y) { return pathPoint(h > 0 ? x + lean * y / h : x, y) }

  // Bottom left, from the side to the bottom edge: round when free, a
  // concave sweep when docked, and every shape between while it settles.
  var bl = [
    [x0, mix(h - cl.a, h + sh, dl)],
    [x0, mix(h - cl.c, h + sh * k, dl)],
    [x0 + mix(cl.c, sw * k, dl), h],
    [x0 + mix(cl.a, sw, dl), h]
  ]
  // Bottom right, from the bottom edge to the side.
  var br = [
    [x1 - mix(cr.a, sw, dr), h],
    [x1 - mix(cr.c, sw * k, dr), h],
    [x1, mix(h - cr.c, h + sh * k, dr)],
    [x1, mix(h - cr.a, h + sh, dr)]
  ]

  function curve(p) {
    return " C " + at(p[1][0], p[1][1]) + " " + at(p[2][0], p[2][1]) + " " + at(p[3][0], p[3][1])
  }

  var leftShoulder = " C " + at(x0 - lew * k, 0) + " " + at(x0, leh * k) + " " + at(x0, leh)
  var rightShoulder = " C " + at(x1, reh * k) + " " + at(x1 + rew * k, 0) + " " + at(x1 + rew, 0)

  var fill = "M " + at(x0 - lew, 0) + leftShoulder
    + " L " + at(bl[0][0], bl[0][1]) + curve(bl)
    + " L " + at(br[0][0], br[0][1]) + curve(br)
    + " L " + at(x1, reh) + rightShoulder + " Z"

  // The rim leaves out a side that lies on the screen edge.
  var rim = (dl >= 0.999 ? "M " + at(bl[0][0], bl[0][1])
                         : "M " + at(x0 - lew, 0) + leftShoulder + " L " + at(bl[0][0], bl[0][1]))
    + curve(bl) + " L " + at(br[0][0], br[0][1]) + curve(br)
    + (dr >= 0.999 ? "" : " L " + at(x1, reh) + rightShoulder)

  return { fill: fill, rim: rim }
}

// A lean no body of this width would tear itself over.
function leanWithin(lean, width) {
  var n = Number(lean)
  if (!isFinite(n) || !(width > 0)) return 0
  return Math.max(-width * 0.25, Math.min(width * 0.25, n))
}

// Floating style: a rounded rectangle with the same eased corners.
function capsuleOutline(x, y, w, h, r) {
  return capsuleShape(x, y, w, h, r, null).fill
}

// The same with the things that bend it. `o` (all optional):
//   lean                  how far the bottom trails the top while sliding;
//   dockLeft / dockRight  0 to 1, how far it has settled against that side
//                         of the screen: settled, the side lies on the
//                         screen edge and sweeps into it above and below,
//                         like a tab growing out of the edge;
//   sweep { w, h }        the size of those sweeps;
//   rise                  how far the upper sweep may climb (the gap above).
// Returns { fill, rim }: the closed outline, and the line that catches the
// light, which leaves out a side lying on the screen edge.
function capsuleShape(x, y, w, h, r, o) {
  if (!(w > 0) || !(h > 0)) return { fill: "", rim: "" }
  o = o || {}
  var dl = clamp01(o.dockLeft || 0), dr = clamp01(o.dockRight || 0)
  var c = smoothCorner(r, Math.min(w, h) / 2)
  var a = c.a, k = c.c, kk = shoulderHandle
  var x1 = x + w, y1 = y + h
  var sweep = o.sweep || { w: 0, h: 0 }
  var sw = Math.min(sweep.w, w / 2), down = sweep.h
  var up = Math.max(0, Math.min(sweep.h, o.rise === undefined ? sweep.h : Number(o.rise) || 0))
  // Leaning about its middle: the top leads, the bottom trails.
  var lean = leanWithin(o.lean, w) * (1 - dl) * (1 - dr)
  var mid = y + h / 2
  function at(p) { return pathPoint(p[0] + lean * (p[1] - mid) / h, p[1]) }

  // Each corner as four points, clockwise: round when free, a sweep into
  // the screen edge when settled, and every shape between.
  var tr = [
    [x1 - mix(a, sw, dr), y], [x1 - mix(k, sw * kk, dr), y],
    [x1, mix(y + k, y - up * kk, dr)], [x1, mix(y + a, y - up, dr)]
  ]
  var br = [
    [x1, mix(y1 - a, y1 + down, dr)], [x1, mix(y1 - k, y1 + down * kk, dr)],
    [x1 - mix(k, sw * kk, dr), y1], [x1 - mix(a, sw, dr), y1]
  ]
  var bl = [
    [x + mix(a, sw, dl), y1], [x + mix(k, sw * kk, dl), y1],
    [x, mix(y1 - k, y1 + down * kk, dl)], [x, mix(y1 - a, y1 + down, dl)]
  ]
  var tl = [
    [x, mix(y + a, y - up, dl)], [x, mix(y + k, y - up * kk, dl)],
    [x + mix(k, sw * kk, dl), y], [x + mix(a, sw, dl), y]
  ]

  function turn(p) { return " C " + at(p[1]) + " " + at(p[2]) + " " + at(p[3]) }
  function curve(p) { return " L " + at(p[0]) + turn(p) }

  var fill = "M " + at(tl[3]) + curve(tr) + curve(br) + curve(bl) + curve(tl) + " Z"
  var rim = fill
  if (dr >= 0.999 && dl < 0.999) rim = "M " + at(br[0]) + turn(br) + curve(bl) + curve(tl) + curve(tr)
  else if (dl >= 0.999 && dr < 0.999) rim = "M " + at(tl[0]) + turn(tl) + curve(tr) + curve(br) + curve(bl)
  return { fill: fill, rim: rim }
}

// ------------------------------------------------------------------
// Color: the body and accent can follow the theme or be picked.
// ------------------------------------------------------------------

// "#rgb" or "#rrggbb" as { r, g, b } from 0 to 1, or null.
function parseHex(value) {
  var m = /^#([0-9a-f]{3}|[0-9a-f]{6})$/i.exec(String(value || "").trim())
  if (!m) return null
  var hex = m[1]
  if (hex.length === 3) hex = hex.charAt(0) + hex.charAt(0) + hex.charAt(1) + hex.charAt(1) + hex.charAt(2) + hex.charAt(2)
  var n = parseInt(hex, 16)
  return { r: ((n >> 16) & 255) / 255, g: ((n >> 8) & 255) / 255, b: (n & 255) / 255 }
}

// A picked color as "#rrggbb", or "" when the setting is not one ("theme",
// "black", a typo), so the caller falls back to the theme.
function pickedColor(value) {
  var c = parseHex(value)
  if (!c) return ""
  function two(v) { var t = Math.round(v * 255).toString(16); return t.length < 2 ? "0" + t : t }
  return "#" + two(c.r) + two(c.g) + two(c.b)
}

// Perceived lightness, 0 (black) to 1 (white).
function lightness(c) {
  return c ? 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b : 0
}

// Whether text on this body color should be dark.
function isLightColor(value) {
  return lightness(parseHex(value)) > 0.6
}

var bodySwatches = [
  { name: "Theme", value: "theme" },
  { name: "Black", value: "black" },
  { name: "Graphite", value: "#1c1c1e" },
  { name: "Midnight", value: "#0f172a" },
  { name: "Plum", value: "#1f1329" },
  { name: "Forest", value: "#0f1f17" },
  { name: "Frost", value: "#f2f2f7" }
]

var accentSwatches = [
  { name: "Theme", value: "theme" },
  { name: "Blue", value: "#0a84ff" },
  { name: "Purple", value: "#bf5af2" },
  { name: "Pink", value: "#ff375f" },
  { name: "Red", value: "#ff453a" },
  { name: "Orange", value: "#ff9f0a" },
  { name: "Yellow", value: "#ffd60a" },
  { name: "Green", value: "#30d158" },
  { name: "Graphite", value: "#98989d" }
]

// The entry of `values` closest to `v` (which size button is lit).
function nearest(values, v) {
  var best = values[0]
  for (var i = 1; i < values.length; i++)
    if (Math.abs(values[i] - v) < Math.abs(best - v)) best = values[i]
  return best
}

// The "opacity" setting (percent) as the body's alpha. Never fully clear:
// below about a third the island stops reading as a surface.
function bodyAlpha(value) {
  var n = Number(value)
  if (!isFinite(n)) return 1
  return Math.max(30, Math.min(100, n)) / 100
}

// ------------------------------------------------------------------
// Notifications: silencing, muting, banner time, previews.
// ------------------------------------------------------------------

// When a Do Not Disturb choice ends, as a time in ms: "hour" from now,
// "tomorrow" at 8 in the morning, and 0 for the ones with no end ("on",
// "off").
function dndUntil(mode, now) {
  var t = Number(now) || 0
  if (mode === "hour") return t + 3600000
  if (mode === "tomorrow") {
    var d = new Date(t)
    return new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1, 8, 0, 0).getTime()
  }
  return 0
}

// Which choice the current state is: "off", "on", or the timed one that is
// still running.
function dndMode(on, until, mode) {
  if (!on) return "off"
  return until > 0 && (mode === "hour" || mode === "tomorrow") ? mode : "on"
}

// Muting an app: "hour", "today" (until midnight) or "always". Returns the
// time the mute ends, 0 meaning it never does.
function muteUntil(mode, now) {
  var t = Number(now) || 0
  if (mode === "hour") return t + 3600000
  if (mode === "today") {
    var d = new Date(t)
    return new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1, 0, 0, 0).getTime()
  }
  return 0
}

// `muted` maps an app's name to when its mute ends (0: never).
function isMuted(muted, app, now) {
  var name = String(app || "")
  if (!name || !muted || !Object.prototype.hasOwnProperty.call(muted, name)) return false
  var until = Number(muted[name]) || 0
  return until === 0 || until > now
}

// The mutes that are still running, as a new map.
function activeMutes(muted, now) {
  var out = {}
  var names = Object.keys(muted || {})
  for (var i = 0; i < names.length; i++)
    if (isMuted(muted, names[i], now)) out[names[i]] = Number(muted[names[i]]) || 0
  return out
}

// Whether `key` is one of the island's settings (and not merely a name
// every object answers to).
function isSetting(key) {
  return Object.prototype.hasOwnProperty.call(defaultSettings, String(key))
}

// "1h 20m left", "until tomorrow", and so on, for a mute or silence that ends.
function untilLabel(until, now) {
  if (!(until > 0)) return "until turned back on"
  var mins = Math.max(1, Math.ceil((until - now) / 60000))
  if (mins < 60) return mins + " min left"
  var hours = Math.floor(mins / 60)
  var rest = mins % 60
  return rest ? hours + "h " + rest + "m left" : hours + "h left"
}

// How long a banner holds, in ms. Critical ones stay until handled, quiet
// ones leave a third sooner, and a sender's own longer timeout is honoured
// up to half a minute. `seconds` is the "bannerSeconds" setting.
function bannerDuration(entry, seconds) {
  if (!entry || entry.critical) return 0
  var s = Number(seconds)
  var base = Math.max(2, Math.min(30, isFinite(s) && s > 0 ? s : 6)) * 1000
  if (entry.low) base = Math.round(base * 2 / 3)
  return Math.min(30000, Math.max(base, entry.timeout > 0 ? entry.timeout : 0))
}

// Whether a banner should hide what the notification says: "never" shows
// no previews at all, "private" hides them while the screen is being
// recorded or shared, and "always" shows them.
function previewsHidden(mode, sharing) {
  if (mode === "never") return true
  return mode === "private" && sharing === true
}

// ------------------------------------------------------------------
// What the resting pill shows: the "idleShow" setting, any of these.
// ------------------------------------------------------------------
var idleChoices = [
  { value: "time", label: "Time" },
  { value: "date", label: "Date" },
  { value: "alerts", label: "Alerts" },
  { value: "status", label: "Status" },
  { value: "mode", label: "Mode" },
  { value: "battery", label: "Battery" },
  { value: "event", label: "Event" }
]

// The setting as a clean list of choices, in the order they were picked.
// The old "clock" face is the time alone; nothing usable is the time too.
function idleShow(value, face) {
  if (face === "clock") return ["time"]
  var list = typeof value === "string" ? value.split(",") : value
  if (!list || typeof list.length !== "number") list = defaultSettings.idleShow
  var out = []
  for (var i = 0; i < list.length; i++) {
    var key = String(list[i]).trim().toLowerCase()
    var known = false
    for (var j = 0; j < idleChoices.length; j++) if (idleChoices[j].value === key) known = true
    if (known && out.indexOf(key) === -1) out.push(key)
  }
  return out.length > 0 ? out : ["time"]
}

// `list` with `key` switched on or off; the last one cannot be switched off.
function toggleIdleShow(list, key, on) {
  var out = (list || []).filter(function(k) { return k !== key })
  if (on) out.push(key)
  return out.length > 0 ? out : (list || []).slice()
}

// How many notifications are waiting: ordinary ones, and time-sensitive
// ones (sent as critical).
function alertCounts(inbox) {
  var urgent = 0
  var list = inbox || []
  for (var i = 0; i < list.length; i++) if (list[i] && list[i].critical === true) urgent++
  return { total: list.length, urgent: urgent, normal: list.length - urgent }
}

// The glances the pill flips through. `facts`: time, date, battery ({ text,
// tone }), event, festival, alerts (alertCounts), snoozed, mode (modeInfo).
// Each glance is { key, text, tone, tail, tailTone, color }. A pick with
// nothing to report right now (no alerts, not snoozed, no mode) steps aside
// for the others, and shows only when it is all there is.
function idleItems(show, facts) {
  var f = facts || {}
  var items = []
  for (var i = 0; i < (show || []).length; i++) {
    var key = show[i]
    if (key === "time") items.push({ key: key, text: f.time || "" })
    else if (key === "date") items.push({ key: key, text: f.date || "" })
    else if (key === "battery") {
      if (f.battery) items.push({ key: key, text: f.battery.text, tone: f.battery.tone || "" })
    } else if (key === "event") {
      if (f.event) items.push({ key: key, text: "󰃭 " + f.event, tone: "accent" })
      if (f.festival) items.push({ key: "festival", text: "✦ " + f.festival, tone: "orange" })
    } else if (key === "alerts") {
      var n = f.alerts || { total: 0, urgent: 0, normal: 0 }
      if (n.total <= 0) items.push({ key: key, text: "󰂚 0", tone: "dim", quiet: true })
      else if (n.normal <= 0) items.push({ key: key, text: "󰥕 " + n.urgent, tone: "urgent" })
      else items.push({ key: key, text: "󰂚 " + n.normal, tone: "accent",
                        tail: n.urgent > 0 ? "󰥕 " + n.urgent : "", tailTone: "urgent" })
    } else if (key === "status") {
      if (f.snoozed) items.push({ key: key, text: "󰂛 Snoozed", tone: "orange" })
      else items.push({ key: key, text: "󰂚 Active", quiet: true })
    } else if (key === "mode") {
      if (f.mode) items.push({ key: key, text: f.mode.glyph + " " + f.mode.label, color: f.mode.color })
      else items.push({ key: key, text: "No mode", tone: "dim", quiet: true })
    }
  }
  var loud = items.filter(function(item) { return !item.quiet })
  if (loud.length > 0) return loud
  return items.length > 0 ? [items[0]] : [{ key: "time", text: f.time || "" }]
}

// ------------------------------------------------------------------
// Modes: what you are doing. A mode only ever makes the island quieter
// than its settings, never louder. Each one has:
//   banners   what it does to ordinary banners: "flash" (the island's light
//             flashes and the notification waits in the inbox), "hold" (it
//             waits and nothing shows), or "" (as the settings say);
//   previews  "private" hides a banner's text while the screen is recorded;
//   about     what it means, in words, for whoever is choosing;
//   brief     the same in two or three words.
// and its own list of apps it keeps silent (see modeMutes). Time-sensitive
// notifications show in every mode. delivery() is where this is applied.
// ------------------------------------------------------------------
var modes = [
  { value: "work", label: "Work", glyph: "󰃖", color: "#0a84ff",
    banners: "flash", previews: "private", brief: "banners flash",
    about: "Heads down. Banners shrink to a flash of the island's light and wait in the inbox, and previews are hidden while your screen is recorded. Time-sensitive notifications still show." },
  { value: "personal", label: "Personal", glyph: "󰋜", color: "#30d158",
    banners: "", previews: "", brief: "",
    about: "Off the clock. Notifications arrive just as you have set them here, except from the apps you silence for Personal, such as work chat and mail." },
  { value: "play", label: "Play", glyph: "󰊗", color: "#bf5af2",
    banners: "hold", previews: "", brief: "nothing pops up",
    about: "Do not interrupt. Nothing pops up, flashes or chimes: it all waits in the inbox. Only time-sensitive notifications show." }
]
var noModeAbout = "No mode. Notifications arrive just as they are set here."

function modeInfo(name) {
  var key = String(name || "").trim().toLowerCase()
  for (var i = 0; i < modes.length; i++) if (modes[i].value === key) return modes[i]
  return null
}

// The saved per-mode quiet lists as a clean { mode: { app: true } }.
function modeMutes(saved) {
  var out = {}
  for (var i = 0; i < modes.length; i++) {
    var apps = saved && Object.prototype.hasOwnProperty.call(saved, modes[i].value) ? saved[modes[i].value] : null
    var clean = {}
    var names = apps && typeof apps === "object" ? Object.keys(apps) : []
    for (var j = 0; j < names.length; j++) if (apps[names[j]]) clean[names[j]] = true
    out[modes[i].value] = clean
  }
  return out
}

function isModeMuted(saved, mode, app) {
  var info = modeInfo(mode)
  if (!info || !app || !saved) return false
  var apps = Object.prototype.hasOwnProperty.call(saved, info.value) ? saved[info.value] : null
  return !!apps && Object.prototype.hasOwnProperty.call(apps, app) && apps[app] === true
}

// `saved` with `app` added to or taken off a mode's quiet list.
function setModeMute(saved, mode, app, on) {
  var out = modeMutes(saved)
  var info = modeInfo(mode)
  if (!info || !app) return out
  if (on) out[info.value][app] = true
  else delete out[info.value][app]
  return out
}

// The apps a mode keeps silent, as a sentence for whoever is choosing it.
function modeQuietLine(saved, mode) {
  var info = modeInfo(mode)
  if (!info) return ""
  var apps = Object.keys(modeMutes(saved)[info.value]).sort()
  if (apps.length === 0)
    return "No apps are silenced for " + info.label + " yet. To add one, switch " + info.label
      + " on and use the bell on its notification in the inbox."
  return "Silenced for " + info.label + ": " + apps.join(", ") + "."
}

// What becomes of a notification that has just arrived:
//   "banner"  it drops out of the island;
//   "flash"   the island's light flashes and it waits in the inbox;
//   "hold"    it waits in the inbox and nothing shows.
// `state`: dnd, bypassesDnd (this one is let through Do Not Disturb), muted
// and modeMuted (the quiet lists), mode, banners (the setting), panel (the
// side panel is out), now.
function delivery(entry, state) {
  var e = entry || {}
  var st = state || {}
  if (st.dnd && !st.bypassesDnd) return "hold"
  if (isMuted(st.muted, e.app, st.now) || isModeMuted(st.modeMuted, st.mode, e.app)) return "hold"
  // Time-sensitive ones always show, and so do Omarchy's own passing toasts:
  // they answer something you just did and have nowhere to wait.
  if (e.critical === true || isEphemeralApp(e.app)) return "banner"
  var info = modeInfo(st.mode)
  if (info && info.banners === "hold") return "hold"
  if (String(st.banners) === "flash" || (info && info.banners === "flash")) return "flash"
  // The side panel is out: it lands in the list there, with a flash to say so.
  if (st.panel === true) return "flash"
  return "banner"
}

// The "previews" setting as the mode tightens it: a mode can hide previews
// while the screen is recorded, and never shows more than the setting does.
function previewsSetting(setting, mode) {
  if (setting === "never") return "never"
  var info = modeInfo(mode)
  if (setting === "private" || (info && info.previews === "private")) return "private"
  return "always"
}

// ---------------------------------------------------------------------
// The side panel: the island popped out and docked against the right edge
// of the screen. Notifications on top, then the month, then the time.
// ---------------------------------------------------------------------

// Opened views that offer the way out to the side panel (beside the cog).
var dockViews = ["idle-expanded", "media-expanded", "inbox-expanded", "clock-expanded",
                 "outputs-expanded", "calendar-expanded"]

var sideWidthRange = { min: 300, max: 520 }
function sideWidth(value) {
  var ok = typeof value === "number" || (typeof value === "string" && value.trim() !== "")
  var n = ok ? Number(value) : NaN
  if (!isFinite(n)) return defaultSettings.sideWidth
  return Math.round(Math.max(sideWidthRange.min, Math.min(sideWidthRange.max, n)))
}

// The clock at the foot of the panel, and how tall each face stands.
var clockFaces = [
  { value: "modern", label: "Modern", h: 96 },
  { value: "analog", label: "Analog", h: 148 },
  { value: "retro", label: "Retro", h: 122 },
  { value: "flip", label: "Flip", h: 126 }
]
function clockFaceInfo(value) {
  for (var i = 0; i < clockFaces.length; i++) if (clockFaces[i].value === value) return clockFaces[i]
  return clockFaces[0]
}
function clockFace(value) { return clockFaceInfo(String(value)).value }
function nextClockFace(value) {
  var now = clockFace(value)
  for (var i = 0; i < clockFaces.length; i++)
    if (clockFaces[i].value === now) return clockFaces[(i + 1) % clockFaces.length].value
  return clockFaces[0].value
}

// How far round each hand is, in degrees from twelve. The hour and minute
// hands creep between their marks the way a real movement does.
function clockHands(hours, minutes, seconds) {
  var h = Number(hours) || 0, m = Number(minutes) || 0, sec = Number(seconds) || 0
  return {
    hour: ((h % 12) + m / 60 + sec / 3600) * 30,
    minute: (m + sec / 60) * 6,
    second: sec * 6
  }
}

// The time in pieces, for faces that set each piece on its own.
// `ampm`: a twelve-hour clock ("1:05 PM") instead of "13:05".
function clockParts(hours, minutes, seconds, ampm) {
  var h = Math.max(0, Math.min(23, Math.floor(Number(hours) || 0)))
  var m = Math.max(0, Math.min(59, Math.floor(Number(minutes) || 0)))
  var sec = Math.max(0, Math.min(59, Math.floor(Number(seconds) || 0)))
  var shown = ampm ? (h % 12 === 0 ? 12 : h % 12) : h
  function two(n) { return n < 10 ? "0" + n : String(n) }
  return {
    hour: String(shown),
    // Two places: a blank, not a zero, leads a twelve-hour clock.
    hour2: ampm ? (shown < 10 ? " " + shown : String(shown)) : two(shown),
    minute: two(m),
    second: two(sec),
    suffix: ampm ? (h < 12 ? "AM" : "PM") : ""
  }
}

// How many weeks a month takes up on the grid (4 to 6), with the week
// starting on `firstWeekday` (0 Sunday, 1 Monday).
function weeksIn(year, monthIndex, firstWeekday) {
  var lead = (new Date(year, monthIndex, 1).getDay() - (Number(firstWeekday) || 0) + 7) % 7
  var days = new Date(year, monthIndex + 1, 0).getDate()
  return Math.ceil((lead + days) / 7)
}

// What the panel has room for under the notifications, which always keep
// at least `sideListMin`. The clock is the last to go, the day's events the
// first. Sizes are in unscaled pixels.
//   opts: clock (face height, 0 for none), calendar (wanted), weeks, events,
//         media (something is playing: its strip sits under the mode row)
//   -> { clock, calendar, agenda (event rows shown; -1: no room for the day) }
var sideHead = 82          // header and the mode row
var sideListMin = 150
var sideGap = 8
var sideMonthBase = 66     // month title, weekday letters and padding
var sideWeek = 26
var sideDayHead = 26
var sideEventRow = 32
var sideEventsMax = 3
var sideMedia = 64         // the player's strip, when something is playing
var sideRemindBase = 36    // the reminders' title line and padding
var sideRemindRow = 28
var sideRemindMax = 4
// What there is room for under the list. The clock comes first, then the
// soonest reminder, then the month, then the rest of the reminders, and
// last the day's events: `reminders` is how many of them get a line.
function sideLayout(height, opts) {
  var o = opts || {}
  var room = (Number(height) || 0) - sideHead - sideListMin - (o.media === true ? sideMedia + sideGap : 0)
  var out = { clock: false, calendar: false, agenda: -1, reminders: 0 }
  var clock = Number(o.clock) || 0
  if (clock > 0 && room >= clock + sideGap) { out.clock = true; room -= clock + sideGap }
  var waiting = Math.max(0, Math.min(sideRemindMax, Math.floor(Number(o.reminders) || 0)))
  if (waiting > 0 && room >= sideRemindBase + sideRemindRow + sideGap) {
    out.reminders = 1
    room -= sideRemindBase + sideRemindRow + sideGap
  }
  var month = sideMonthBase + Math.max(4, Math.min(6, Number(o.weeks) || 6)) * sideWeek
  if (o.calendar !== false && room >= month + sideGap) {
    out.calendar = true
    room -= month + sideGap
  }
  if (out.reminders > 0) {
    var more = Math.max(0, Math.min(waiting - 1, Math.floor(room / sideRemindRow)))
    out.reminders += more
    room -= more * sideRemindRow
  }
  if (!out.calendar || room < sideDayHead + sideEventRow) return out
  var want = Math.max(1, Math.min(sideEventsMax, Number(o.events) || 0))
  out.agenda = Math.max(1, Math.min(want, Math.floor((room - sideDayHead) / sideEventRow)))
  return out
}
function sideRemindersHeight(rows) {
  var n = Math.max(0, Math.floor(Number(rows) || 0))
  return n > 0 ? sideRemindBase + n * sideRemindRow : 0
}

// ---------------------------------------------------------------- reminders
// How long is left, in the unit that suits it: seconds inside the last
// minute, minutes inside the hour, hours and minutes inside the day, days
// and hours beyond that. Never "432 min". Whole units only, counted down
// the way a clock does, so each wording lasts its full minute.
function countdown(ms) {
  var left = Number(ms)
  if (!isFinite(left) || left <= 0) return "now"
  var seconds = Math.ceil(left / 1000)
  if (seconds < 60) return seconds + " sec"
  var minutes = Math.floor(seconds / 60)
  if (minutes < 60) return minutes + " min"
  var hours = Math.floor(minutes / 60)
  var rest = minutes % 60
  if (hours < 24) return hours + " hr" + (rest > 0 ? " " + rest + " min" : "")
  var days = Math.floor(hours / 24)
  var odd = hours % 24
  return days + (days === 1 ? " day" : " days") + (odd > 0 ? " " + odd + " hr" : "")
}
// Close enough to say so with color.
var reminderSoonMs = 5 * 60000
function reminderSoon(ms) { var left = Number(ms); return isFinite(left) && left <= reminderSoonMs }

// What `omarchy reminder show --json` printed, as a list, soonest first:
// { id, label, at (ms), span (ms it was set for; 0 when that is not known) }.
// Anything that does not look like one of Omarchy's reminders is left out.
var remindersMax = 24
function reminderList(raw) {
  var data = null
  try { data = typeof raw === "string" ? JSON.parse(raw) : raw } catch (e) { return [] }
  var rows = data && Array.isArray(data.reminders) ? data.reminders : []
  var out = []
  for (var i = 0; i < rows.length && out.length < remindersMax; i++) {
    var row = rows[i]
    if (!row || typeof row !== "object") continue
    var at = Number(row.at) * 1000
    if (!isFinite(at) || at <= 0) continue
    var id = String(row.unit || "")
    if (!/^omarchy-reminder-[A-Za-z0-9-]{1,80}$/.test(id)) continue
    var label = String(row.message === undefined || row.message === null ? "" : row.message)
      .replace(/\s+/g, " ").trim().slice(0, 160)
    var minutes = Number(row.minutes)
    out.push({
      id: id,
      label: label !== "" ? label : "Reminder",
      at: at,
      span: isFinite(minutes) && minutes > 0 ? minutes * 60000 : 0
    })
  }
  out.sort(function(a, b) { return a.at - b.at || (a.id < b.id ? -1 : (a.id > b.id ? 1 : 0)) })
  return out
}
// The ones still to come.
function remindersAhead(list, now) {
  var out = []
  var rows = Array.isArray(list) ? list : []
  for (var i = 0; i < rows.length; i++) if (rows[i] && rows[i].at > now) out.push(rows[i])
  return out
}
// How much of its wait is still ahead: 1 when just set, 0 when due.
function reminderLeft(item, now) {
  if (!item || !(item.span > 0)) return 0
  return Math.max(0, Math.min(1, (item.at - now) / item.span))
}
// How soon to look at the list again: when the next one falls due, but
// never a wait longer than a timer can hold.
function reminderWait(list, now) {
  var rows = Array.isArray(list) ? list : []
  if (rows.length === 0) return 0
  return Math.max(300, Math.min(6 * 3600000, rows[0].at - now + 300))
}
// A few to look at, for the demo: one of each kind of countdown.
function sampleReminders(now) {
  return [
    { id: "omarchy-reminder-1m-1", label: "Tea is ready", at: now + 42000, span: 60000 },
    { id: "omarchy-reminder-15m-2", label: "Pickup Jack", at: now + 12 * 60000, span: 15 * 60000 },
    { id: "omarchy-reminder-480m-3", label: "Submit the timesheet", at: now + 432 * 60000, span: 480 * 60000 },
    { id: "omarchy-reminder-4320m-4", label: "Renew the domain", at: now + (2 * 24 + 5) * 3600000, span: 4320 * 60000 }
  ]
}
function sideCalendarHeight(layout, weeks) {
  if (!layout || !layout.calendar) return 0
  var h = sideMonthBase + Math.max(4, Math.min(6, Number(weeks) || 6)) * sideWeek
  return layout.agenda >= 0 ? h + sideDayHead + layout.agenda * sideEventRow : h
}

// ------------------------------------------------- the month turned over
// Turned over, the month is a strip of the seven days to come, at the top
// of the panel, with what they hold laid out under it.
var sideWeekCard = 92      // the strip: its title line and the seven days
var agendaDayRow = 26      // a day's heading among the rows

// How much room lies between the reminders above and the clock below while
// the month leaves its place: all of the month's (with a gap either side
// where there is a neighbour) at 0, one gap between the two neighbours at 1.
function sideSlot(slide, month, gap, above, below) {
  var s = Math.max(0, Math.min(1, Number(slide) || 0))
  var g = Math.max(0, Number(gap) || 0)
  var a = above === true ? 1 : 0
  var b = below === true ? 1 : 0
  var m = Math.max(0, Number(month) || 0)
  // No month to leave: just the gap between the two, if both are there.
  if (m === 0) return g * a * b
  var closed = m + g * (a + b)
  return closed + (g * a * b - closed) * s
}

// A flat thing turned about a horizontal line through it, seen from in
// front: the sixteen numbers of the matrix, row by row. `oy` is how far
// down the thing the line is, `ox` where the eye is across it, `distance`
// how far away the eye is (the nearer, the stronger the effect). With a
// positive angle what is below the line comes toward the eye, and what is
// above goes away. Nothing moves on the line itself, and a thing at 0 is
// left exactly as it was.
function tiltMatrix(angle, ox, oy, distance) {
  var a = (Number(angle) || 0) * Math.PI / 180
  var x = Number(ox) || 0
  var y = Number(oy) || 0
  var d = Math.max(1, Number(distance) || 1000)
  var c = Math.cos(a)
  var k = -Math.sin(a) / d
  if (Math.abs(a) < 1e-9) return [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]
  return [
    1, x * k, 0, -x * k * y,
    0, c + y * k, 0, y - c * y - k * y * y,
    0, 0, 1, 0,
    0, k, 0, 1 - k * y
  ]
}
// Where that matrix puts a point of the thing: [x, y].
function tiltPoint(matrix, px, py) {
  var m = matrix
  var w = m[13] * py + m[15]
  return [(m[0] * px + m[1] * py + m[3]) / w, (m[5] * py + m[7]) / w]
}

// A seven-segment digit, for the retro face. Segments are lettered the
// usual way: a top, b and c down the right, d bottom, e and f up the left,
// g across the middle.
var segmentsOf = {
  "0": "abcdef", "1": "bc", "2": "abdeg", "3": "abcdg", "4": "bcfg",
  "5": "acdfg", "6": "acdefg", "7": "abc", "8": "abcdefg", "9": "abcdfg",
  "-": "g", " ": ""
}
function segments(ch) {
  var key = String(ch)
  return Object.prototype.hasOwnProperty.call(segmentsOf, key) ? segmentsOf[key] : ""
}

// The outline of those segments as one SVG path, in a box `w` by `h`:
// `t` is how thick a segment is, `gap` the slit between neighbours, `slant`
// how far the top leans to the right (the italic of an LED display).
function segmentPath(lit, w, h, t, gap, slant) {
  var letters = String(lit || "")
  var half = t / 2
  var mid = h / 2
  var lean = Number(slant) || 0
  function at(x, y) {
    var sx = x + (mid - y) * lean
    return (Math.round(sx * 100) / 100) + " " + (Math.round(y * 100) / 100)
  }
  // A bar from one joint to the next, pointed at both ends.
  function across(y) {
    var x0 = half + gap, x1 = w - half - gap
    return "M " + at(x0, y) + " L " + at(x0 + half, y - half) + " L " + at(x1 - half, y - half)
      + " L " + at(x1, y) + " L " + at(x1 - half, y + half) + " L " + at(x0 + half, y + half) + " Z"
  }
  function down(x, y0, y1) {
    var a = y0 + gap, b = y1 - gap
    return "M " + at(x, a) + " L " + at(x + half, a + half) + " L " + at(x + half, b - half)
      + " L " + at(x, b) + " L " + at(x - half, b - half) + " L " + at(x - half, a + half) + " Z"
  }
  var parts = {
    a: across(half), g: across(mid), d: across(h - half),
    f: down(half, half, mid), b: down(w - half, half, mid),
    e: down(half, mid, h - half), c: down(w - half, mid, h - half)
  }
  var out = []
  for (var i = 0; i < letters.length; i++) if (parts[letters.charAt(i)]) out.push(parts[letters.charAt(i)])
  return out.join(" ")
}

// ---------------------------------------------------------------------
// Docked, tucked away, or off. A docked panel is either out (showing, and
// taking its room from the windows) or tucked at the screen edge, where the
// pointer brings it back.
// ---------------------------------------------------------------------
function sideState(open, tucked) {
  if (open !== true) return "off"
  return tucked === true ? "tucked" : "out"
}

// What an action makes of it:
//   open / show   out, wherever it was
//   hide / tuck   an out panel tucks away (the arrow in its corner)
//   close / off   undocked
//   toggle        out <-> tucked (a key); from off, out
//   dock          the button in an opened island: out <-> off; tucked -> out
function sideNext(open, tucked, action) {
  var now = sideState(open, tucked)
  var to = now
  if (action === "open" || action === "show") to = "out"
  else if (action === "close" || action === "off") to = "off"
  else if (action === "hide" || action === "tuck") to = now === "out" ? "tucked" : now
  else if (action === "toggle") to = now === "out" ? "tucked" : "out"
  else if (action === "dock") to = now === "out" ? "off" : "out"
  return { open: to !== "off", tucked: to === "tucked", state: to }
}
var sideActions = ["toggle", "open", "show", "hide", "tuck", "close", "off"]

// How long the pointer rests on the screen edge before a tucked panel
// comes out (a brush past the edge is not a call for it).
var sideEdgeDwell = 140

// The wiggle as it comes out: `lag` is a sprung copy of how far out it is,
// so the body trails the slide, swings past where it belongs and settles.
// In pixels, positive further out, never more than `limit`.
function sideWiggle(lag, shown, travel, limit) {
  var d = (Number(lag) - Number(shown)) * Number(travel) * 0.075
  if (!isFinite(d) || !(limit > 0)) return 0
  return Math.max(-limit, Math.min(limit, d))
}

// ---------------------------------------------------------------------
// Snooze: a notification put aside for a while, then back in the list.
// ---------------------------------------------------------------------
function snoozeMinutes(value) {
  var ok = typeof value === "number" || (typeof value === "string" && value.trim() !== "")
  var n = ok ? Number(value) : NaN
  if (!isFinite(n) || n <= 0) return 60
  return Math.min(24 * 60, n)
}
function snoozeUntil(now, minutes) { return (Number(now) || 0) + Math.round(snoozeMinutes(minutes) * 60000) }

// Which of the snoozed are due back. Anything without a time is due.
function splitSnoozed(list, now) {
  var due = [], waiting = []
  var rows = Array.isArray(list) ? list : []
  for (var i = 0; i < rows.length; i++) {
    var e = rows[i]
    if (!e) continue
    if (Number(e.until) > Number(now)) waiting.push(e)
    else due.push(e)
  }
  return { due: due, waiting: waiting }
}
// When the next one is due (0: nothing is snoozed).
function nextWake(list) {
  var rows = Array.isArray(list) ? list : []
  var at = 0
  for (var i = 0; i < rows.length; i++) {
    var until = rows[i] ? Number(rows[i].until) : NaN
    if (isFinite(until) && until > 0 && (at === 0 || until < at)) at = until
  }
  return at
}
// How long to wait before looking again: soon enough to be on time, never
// a long sleep (a suspend would stretch it).
function snoozeTick(list, now) {
  var at = nextWake(list)
  if (at === 0) return 20000
  return Math.max(500, Math.min(20000, at - Number(now)))
}

// ---------------------------------------------------------------------
// The minefield: something to do in an empty panel. A grid with mines
// under some of its tiles; dig a tile to see how many mines touch it, flag
// the ones you have worked out, clear every tile that hides none.
// ---------------------------------------------------------------------
var minesTile = 28
var minesGap = 3
var minesHead = 30         // the line above the board
var minesFoot = 24         // and the one below
var minesShare = 0.15      // of the tiles hide a mine

// The board that fits a space (unscaled pixels), or null when too little
// would fit to be worth playing.
function minesGrid(width, height) {
  var step = minesTile + minesGap
  var cols = Math.min(10, Math.floor(((Number(width) || 0) + minesGap) / step))
  var rows = Math.min(10, Math.floor(((Number(height) || 0) - minesHead - minesFoot + minesGap) / step))
  if (cols < 6 || rows < 5) return null
  return { cols: cols, rows: rows, mines: Math.max(1, Math.round(cols * rows * minesShare)) }
}
function minesBoardWidth(cols) { return cols * (minesTile + minesGap) - minesGap }

function minesNew(cols, rows, count) {
  var c = Math.max(1, Math.floor(Number(cols) || 0)), r = Math.max(1, Math.floor(Number(rows) || 0))
  var n = c * r
  var open = [], flags = []
  for (var i = 0; i < n; i++) { open.push(false); flags.push(false) }
  return {
    cols: c, rows: r, count: Math.max(0, Math.min(n - 1, Math.floor(Number(count) || 0))),
    mines: null, open: open, flags: flags, near: null,
    status: "ready", hit: -1, opened: 0, origin: -1, moves: 0
  }
}

function minesNeighbors(cols, rows, index) {
  var x = index % cols, y = Math.floor(index / cols)
  var out = []
  for (var dy = -1; dy <= 1; dy++) {
    for (var dx = -1; dx <= 1; dx++) {
      if (dx === 0 && dy === 0) continue
      var nx = x + dx, ny = y + dy
      if (nx >= 0 && nx < cols && ny >= 0 && ny < rows) out.push(ny * cols + nx)
    }
  }
  return out
}

// Where the mines go, laid after the first dig so that tile and the ones
// around it are clear (when the board has the room). `rand` gives numbers
// in [0, 1), as Math.random does.
function minesLay(cols, rows, count, safe, rand) {
  var n = cols * rows
  var keep = {}
  keep[safe] = true
  var around = minesNeighbors(cols, rows, safe)
  if (n - around.length - 1 >= count) for (var a = 0; a < around.length; a++) keep[around[a]] = true
  var free = []
  for (var i = 0; i < n; i++) if (!keep[i]) free.push(i)
  var mines = []
  for (var m = 0; m < n; m++) mines.push(false)
  var roll = typeof rand === "function" ? rand : Math.random
  for (var k = 0; k < count && free.length > 0; k++) {
    var pick = Math.min(free.length - 1, Math.floor(roll() * free.length))
    mines[free[pick]] = true
    free.splice(pick, 1)
  }
  return mines
}

function minesCount(cols, rows, mines) {
  var near = []
  for (var i = 0; i < mines.length; i++) {
    var around = minesNeighbors(cols, rows, i), c = 0
    for (var a = 0; a < around.length; a++) if (mines[around[a]]) c++
    near.push(c)
  }
  return near
}

function minesCopy(state) {
  return {
    cols: state.cols, rows: state.rows, count: state.count,
    mines: state.mines, near: state.near,
    open: state.open.slice(), flags: state.flags.slice(),
    status: state.status, hit: state.hit, opened: state.opened, origin: state.origin, moves: state.moves
  }
}

function minesOver(state) { return state.status === "won" || state.status === "lost" }

// Open a tile and, where no mine touches it, everything around it.
function minesOpen(next, index) {
  var queue = [index]
  while (queue.length > 0) {
    var i = queue.pop()
    if (next.open[i] || next.flags[i]) continue
    next.open[i] = true
    next.opened += 1
    if (next.near[i] !== 0) continue
    var around = minesNeighbors(next.cols, next.rows, i)
    for (var a = 0; a < around.length; a++) if (!next.open[around[a]] && !next.mines[around[a]]) queue.push(around[a])
  }
}

function minesSettle(next) {
  if (next.status === "playing" && next.opened >= next.cols * next.rows - next.count) {
    next.status = "won"
    // The mines are all accounted for.
    for (var i = 0; i < next.mines.length; i++) next.flags[i] = next.mines[i]
  }
  return next
}

// Dig a tile. The first dig lays the mines; a mine ends the game.
function minesDig(state, index, rand) {
  if (!state || minesOver(state)) return state
  var n = state.cols * state.rows
  if (!(index >= 0 && index < n) || state.open[index] || state.flags[index]) return state
  var next = minesCopy(state)
  if (next.status === "ready") {
    next.mines = minesLay(next.cols, next.rows, next.count, index, rand)
    next.near = minesCount(next.cols, next.rows, next.mines)
    next.status = "playing"
  }
  next.origin = index
  next.moves += 1
  if (next.mines[index]) {
    next.status = "lost"
    next.hit = index
    return next
  }
  minesOpen(next, index)
  return minesSettle(next)
}

// Flag (or unflag) a tile that is still closed.
function minesFlag(state, index) {
  if (!state || minesOver(state)) return state
  var n = state.cols * state.rows
  if (!(index >= 0 && index < n) || state.open[index]) return state
  var next = minesCopy(state)
  next.flags[index] = !next.flags[index]
  next.origin = index
  return next
}

// On an open number with that many flags around it: dig the rest around it.
function minesChord(state, index) {
  if (!state || state.status !== "playing" || !state.open[index] || !(state.near[index] > 0)) return state
  var around = minesNeighbors(state.cols, state.rows, index)
  var flagged = 0
  for (var a = 0; a < around.length; a++) if (state.flags[around[a]]) flagged++
  if (flagged !== state.near[index]) return state
  var next = minesCopy(state)
  next.origin = index
  next.moves += 1
  for (var b = 0; b < around.length; b++) {
    var i = around[b]
    if (next.open[i] || next.flags[i]) continue
    if (next.mines[i]) {
      next.status = "lost"
      next.hit = i
      return next
    }
    minesOpen(next, i)
  }
  return minesSettle(next)
}

function minesLeft(state) {
  if (!state) return 0
  var flagged = 0
  for (var i = 0; i < state.flags.length; i++) if (state.flags[i]) flagged++
  return state.count - flagged
}

// How far a tile is from where the last move landed, in tiles: what a
// ripple spreading from that move is timed by.
function minesDistance(state, index) {
  if (!state || !(state.origin >= 0)) return 0
  var dx = (index % state.cols) - (state.origin % state.cols)
  var dy = Math.floor(index / state.cols) - Math.floor(state.origin / state.cols)
  return Math.sqrt(dx * dx + dy * dy)
}

function minesClock(seconds) {
  var t = Math.max(0, Math.floor(Number(seconds) || 0))
  var m = Math.floor(t / 60), sec = t % 60
  return m + ":" + (sec < 10 ? "0" : "") + sec
}

// ---------------------------------------------------------------------
// A row turning to dust as it is cleared: where each grain of it starts,
// when it lets go, and where the air takes it. `cols` by `rows` grains,
// the row swept from its right-hand end (where the × is) to its left.
//   -> per grain: start (0..1 of the whole effect), life, vx, vy (in grain
//      sizes over its life), sway, spark (a few glow as they go)
// ---------------------------------------------------------------------
var dustSweep = 0.46       // of the effect is the front crossing the row
function dustGrains(cols, rows, rand) {
  var roll = typeof rand === "function" ? rand : Math.random
  var out = []
  for (var y = 0; y < rows; y++) {
    for (var x = 0; x < cols; x++) {
      var across = cols > 1 ? 1 - x / (cols - 1) : 0
      var start = across * dustSweep + roll() * 0.1
      out.push({
        start: start,
        // Gone before the effect is over, however late it let go.
        life: Math.min(0.3 + roll() * 0.22, 0.98 - start),
        vx: 3 + roll() * 11,
        vy: -(1 + roll() * 7),
        sway: roll() * 6.283,
        speck: roll() < 0.5,
        spark: roll() < 0.07
      })
    }
  }
  return out
}
// Where a grain is at `t` (0..1 of the effect): null before it lets go and
// after it is gone; else how far along its life it is, and its offset in
// grain sizes. `into` is filled and handed back when given (the effect
// asks for every grain on every frame).
function dustAt(grain, t, into) {
  var age = (t - grain.start) / grain.life
  if (!(age > 0) || age >= 1) return null
  var ease = 1 - (1 - age) * (1 - age)
  var out = into || {}
  out.age = age
  out.dx = grain.vx * ease * (grain.spark ? 1.5 : 1)
  out.dy = grain.vy * ease + Math.sin(grain.sway + age * 5) * 0.9 * age
  return out
}

// ------------------------------------------------------------------
// Calendar links: what can be a calendar, and what to say of one that isn't.
// ------------------------------------------------------------------

var googleFeedHint = "That is a link to the Google Calendar page, not to the calendar itself. " +
  "In Google Calendar open Settings, choose the calendar, and copy \"Secret address in iCal format\"."

// Google's calendar pages (the share link with ?cid=, the embed link, the
// app itself) live on the same host as its feeds; only a feed has /ical/.
function isGoogleCalendarPage(link) {
  var l = String(link || "")
  if (!/^(https?|webcal):\/\/(calendar\.google\.com|www\.google\.com\/calendar)(\/|\?|$)/i.test(l)) return false
  return l.replace(/[?#].*$/, "").indexOf("/ical/") === -1
}

// What is wrong with a link before it is even tried, or "" for one worth
// trying: a web address, a webcal one, or the path of a file.
function calendarLinkProblem(link) {
  var l = String(link || "").trim()
  if (l === "") return "Paste the calendar's link first."
  var web = /^(https?|webcal):\/\/[^\s\/]+\.[^\s]+$/i.test(l) || /^(https?|webcal):\/\/(localhost|\[?[0-9a-f:.]+\]?)(:\d+)?(\/\S*)?$/i.test(l)
  var file = /^(\/|~\/)./.test(l)
  if (!web && !file)
    return "That is not a link. A calendar's address starts with https:// or webcal://, or is the path of an .ics file."
  if (web && isGoogleCalendarPage(l)) return googleFeedHint
  return ""
}

// How a link's last fetch went: "ok", "wrong" (the link itself is no good
// and will not get better), or "away" (it could not be reached this time).
function calendarStatusKind(status) {
  var st = String(status || "")
  if (st === "ok") return "ok"
  if (st === "not a calendar" || st === "file not found" || st === "too large") return "wrong"
  var m = /^HTTP (\d+)$/.exec(st)
  if (m) return +m[1] >= 400 && +m[1] < 500 && +m[1] !== 408 && +m[1] !== 429 ? "wrong" : "away"
  return "away"
}

// What to say of a link that was tried and came back as `status`: `text`
// for where there is room to explain, `short` for a list row or the pill.
function calendarProblem(link, status) {
  var l = String(link || "")
  var st = String(status || "")
  if (st === "not a calendar") {
    if (isGoogleCalendarPage(l)) return { text: googleFeedHint, short: "not a calendar feed" }
    return { text: "That link opened, but what came back is not a calendar. It has to be the calendar's .ics address.",
             short: "not a calendar" }
  }
  if (st === "file not found") return { text: "There is no file at that path.", short: "no such file" }
  if (st === "too large") return { text: "That calendar is too large to read (over 4 MB).", short: "too large" }
  if (st === "unreachable")
    return { text: "That address could not be reached. Check the link and your connection.", short: "can't be reached" }
  var m = /^HTTP (\d+)$/.exec(st)
  if (m) {
    var code = +m[1]
    // Google's "public address" 404s unless the calendar is public; the
    // secret address is what people almost always want.
    if (code === 404 && l.indexOf("calendar.google.com") !== -1 && l.indexOf("/public/") !== -1)
      return { text: "Google refused the public address (404): that calendar is not public. Use \"Secret address in iCal format\" instead.",
               short: "not public" }
    if (code === 401 || code === 403)
      return { text: "The server refused that link (" + code + "). It may need the calendar's private or secret address.",
               short: "refused (" + code + ")" }
    if (code === 404 || code === 410)
      return { text: "There is no calendar at that address (" + code + "). Copy the link again from your calendar's settings.",
               short: "not found (" + code + ")" }
    return { text: "The server answered with an error (" + code + ").", short: "error " + code }
  }
  return { text: "That link didn't work" + (st ? ": " + st : "") + ".", short: st || "didn't work" }
}

// A link as a list shows it: whose calendar it is, never the private part
// of its address.
function calendarLabel(link) {
  var l = String(link || "").trim()
  if (/^(\/|~\/)/.test(l)) return l
  var m = /^[a-z]+:\/\/([^\/?#]+)([^?#]*)/i.exec(l)
  if (!m) return l
  var host = m[1].replace(/^[^@]*@/, "")
  var path = m[2] || ""
  var google = /\/calendar\/ical\/([^\/]+)\//.exec(path)
  if (google && /google\.com$/i.test(host)) {
    var id = google[1]
    try { id = decodeURIComponent(id) } catch (e) {}
    return "Google · " + id
  }
  var last = path.replace(/\/+$/, "").split("/").pop() || ""
  // A long last part is a key more often than a name.
  if (last.length > 28 || !/\.[A-Za-z0-9]{2,5}$/.test(last)) last = ""
  return last ? host + " · " + last : host
}

// ------------------------------------------------------------------
// Mail: which unread messages are important, and what to say of them.
// The mailbox is read by scripts/mail-check.py; the password lives in the
// system keyring under this service and the account "user@host".
// ------------------------------------------------------------------

var mailService = "omarchy-dynamic-island-mail"

// Who hosts which addresses, and where their mail opens in a browser.
var mailProviders = [
  { domains: ["gmail.com", "googlemail.com"], host: "imap.gmail.com", web: "https://mail.google.com/mail/" },
  { domains: ["icloud.com", "me.com", "mac.com"], host: "imap.mail.me.com", web: "https://www.icloud.com/mail" },
  { domains: ["fastmail.com", "fastmail.fm"], host: "imap.fastmail.com", web: "https://app.fastmail.com/mail/" },
  { domains: ["yahoo.com", "ymail.com", "rocketmail.com"], host: "imap.mail.yahoo.com", web: "https://mail.yahoo.com/" },
  { domains: ["aol.com"], host: "imap.aol.com", web: "https://mail.aol.com/" },
  { domains: ["zoho.com"], host: "imap.zoho.com", web: "https://mail.zoho.com/" }
]
// Mailboxes that only take a sign-in (OAuth) this cannot do.
var mailNoPasswordDomains = ["outlook.com", "hotmail.com", "live.com", "msn.com"]
var mailNoPasswordHosts = ["outlook.office365.com", "imap-mail.outlook.com"]

function mailDomain(address) {
  var m = /^[^@\s]+@([A-Za-z0-9.-]+\.[A-Za-z]{2,})$/.exec(String(address || "").trim())
  return m ? m[1].toLowerCase() : ""
}

// The server an address most likely lives on, or "" when there is no
// telling (a company's own domain).
function mailHostFor(address) {
  var domain = mailDomain(address)
  for (var i = 0; i < mailProviders.length; i++)
    if (mailProviders[i].domains.indexOf(domain) !== -1) return mailProviders[i].host
  return ""
}

// Why a mailbox cannot be read this way, or "".
function mailUnsupported(address, host) {
  var domain = mailDomain(address)
  var h = String(host || "").trim().toLowerCase()
  if (mailNoPasswordDomains.indexOf(domain) !== -1 || mailNoPasswordHosts.indexOf(h) !== -1)
    return "Outlook and Hotmail mailboxes only allow a Microsoft sign-in, which this can't do."
  return ""
}

function validMailHost(host) {
  return /^[A-Za-z0-9]([A-Za-z0-9.-]{0,251}[A-Za-z0-9])?$/.test(String(host || ""))
}

// Senders that always count: addresses, or parts of one ("@work.example").
// From a list or from what was typed, commas or spaces between.
function mailSenders(value) {
  var parts = Array.isArray(value) ? value : String(value || "").split(/[\s,;]+/)
  var out = []
  for (var i = 0; i < parts.length && out.length < 20; i++) {
    if (typeof parts[i] !== "string") continue
    var one = parts[i].trim().toLowerCase()
    if (/^[a-z0-9@._+-]{3,100}$/.test(one) && out.indexOf(one) === -1) out.push(one)
  }
  return out
}

// What the keyring files a mailbox's password under.
function mailAccount(user, host) {
  return user && host ? user + "@" + host : ""
}

// How many mailboxes are watched at most.
var mailBoxesMax = 8

// One mailbox as it is kept, { user, host, port, key }, or null for one
// that makes no sense. The key (the address at its server) is what the
// keyring files its password under and what tells two mailboxes apart. A
// bare address stands for itself at its usual server.
function mailBox(entry) {
  var e = typeof entry === "string" ? { user: entry, host: mailHostFor(entry) } : entry
  if (!e || typeof e !== "object" || Array.isArray(e)) return null
  var user = typeof e.user === "string" ? e.user.trim() : ""
  if (user === "" || user.length > 200 || /\s/.test(user) || plainLine(user) !== user) return null
  var host = typeof e.host === "string" ? e.host.trim().toLowerCase() : ""
  if (!validMailHost(host)) return null
  var port = Math.round(Number(e.port))
  if (!(port > 0 && port < 65536)) port = 993
  return { user: user, host: host, port: port, key: mailAccount(user, host) }
}

// The mailboxes the settings name. Before there could be several, one was
// kept as mailUser, mailHost and mailPort; it is still read while the list
// is empty, and is moved into the list the first time that is written
// (whoever writes the list empties those three: see sources/Mail.qml).
function mailBoxes(raw) {
  var r = raw || {}
  var list = Array.isArray(r.mailAccounts) && r.mailAccounts.length > 0 ? r.mailAccounts
    : [{ user: r.mailUser, host: r.mailHost, port: r.mailPort }]
  var out = []
  var seen = {}
  for (var i = 0; i < list.length && out.length < mailBoxesMax; i++) {
    var box = mailBox(list[i])
    if (!box || seen[box.key] === true) continue
    seen[box.key] = true
    out.push(box)
  }
  return out
}

// A list of mailboxes as shell.json keeps it.
function mailBoxesSaved(boxes) {
  var out = []
  for (var i = 0; i < boxes.length; i++)
    out.push({ user: boxes[i].user, host: boxes[i].host, port: boxes[i].port })
  return out
}

// What was typed to add a mailbox: { box } to add, or { why } it cannot be
// ("" while nothing has been typed). The server may carry a port
// ("mail.example.com:1143"); left empty it is the address's usual one.
function mailEntry(address, server, boxes) {
  var user = String(address || "").trim()
  if (user === "") return { box: null, why: "" }
  if (/\s/.test(user)) return { box: null, why: "The address or the server doesn't look right" }
  var typed = String(server || "").trim().toLowerCase()
  var port = 993
  var withPort = /^(.*):(\d{1,5})$/.exec(typed)
  if (withPort) {
    typed = withPort[1]
    port = Number(withPort[2])
  }
  var host = typed || mailHostFor(user)
  var why = mailUnsupported(user, host)
  if (why) return { box: null, why: why }
  if (host === "") return { box: null, why: "Enter this address's mail (IMAP) server too" }
  var box = mailBox({ user: user, host: host, port: port })
  if (!box) return { box: null, why: "The address or the server doesn't look right" }
  var list = Array.isArray(boxes) ? boxes : []
  for (var i = 0; i < list.length; i++)
    if (list[i].key === box.key) return { box: null, why: "That mailbox is already here" }
  if (list.length >= mailBoxesMax)
    return { box: null, why: "That is as many mailboxes as can be watched (" + mailBoxesMax + ")" }
  return { box: box, why: "" }
}

// What a mailbox is called: its address or, where it signs in with
// something else, that name at its server.
function mailLabel(box) {
  if (!box) return ""
  return (box.user.indexOf("@") !== -1 ? box.user : box.key).slice(0, 60)
}

// The app a mailbox's notifications come from. One mailbox is simply
// "Mail"; several are told apart, so that each can be muted, or kept
// quiet in a mode, by itself.
function mailApp(box, count) {
  return count > 1 ? "Mail · " + mailLabel(box) : "Mail"
}

// What to say under the form while a mailbox is being added.
function mailHint(address) {
  var host = mailHostFor(address)
  if (host === "imap.gmail.com")
    return "Google wants an app password here, not your usual one: Google Account › Security › 2-Step Verification › App passwords."
  if (host === "imap.mail.me.com")
    return "iCloud wants an app-specific password here: account.apple.com › Sign-In and Security."
  return "Most mailboxes want an app password here, not your usual one. It goes straight to your keyring."
}

// The settings as the mail check needs them, whatever shell.json holds.
function mailConfig(raw) {
  var r = raw || {}
  var every = Math.round(Number(r.mailEvery))
  if (!(every >= 2)) every = 5
  return {
    on: r.mail === true,
    boxes: mailBoxes(r),
    every: Math.min(60, every),
    important: r.mailImportant !== false,
    starred: r.mailStarred !== false,
    senders: mailSenders(r.mailSenders)
  }
}

// What is handed to the check of one mailbox (never a password).
// Everything but a mailbox on this very machine (a local bridge) is spoken
// to over TLS.
function mailRequest(config, box) {
  var local = box.host === "127.0.0.1" || box.host === "localhost"
  return JSON.stringify({
    host: box.host, port: box.port, user: box.user, service: mailService, tls: !local,
    important: config.important, starred: config.starred, senders: config.senders
  })
}

// One plain line, whatever a sender wrote. It never starts with a dash,
// so it cannot be taken for an option by whatever shows it.
function mailText(value, cap, fallback) {
  var text = plainLine(value).replace(/^[-\s]+/, "").slice(0, cap)
  return text || fallback
}

function plainLine(value) {
  return String(value === undefined || value === null ? "" : value)
    .replace(/[\u0000-\u001f\u007f\u200b-\u200f\u2028-\u202e\u2066-\u2069\ufeff]+/g, " ")
    .replace(/\s+/g, " ").trim()
}

// What the check reported, or null for something that is not a report.
function parseMailResult(text) {
  var data
  try { data = JSON.parse(String(text || "")) } catch (e) { return null }
  if (!data || typeof data !== "object" || Array.isArray(data)) return null
  var states = ["ok", "nopassword", "nokeyring", "keyring", "auth", "offline", "config", "error"]
  var state = states.indexOf(data.state) !== -1 ? data.state : "error"
  var out = { state: state, detail: data.detail === "app-password" ? "app-password" : "",
              gmail: data.gmail === true, unread: 0, truncated: data.truncated === true, messages: [] }
  if (state !== "ok") return out
  var list = Array.isArray(data.messages) ? data.messages : []
  var seen = {}
  for (var i = 0; i < list.length && out.messages.length < 60; i++) {
    var m = list[i]
    if (!m || typeof m !== "object") continue
    var id = String(m.id || "")
    if (!/^\d{1,12}:\d{1,12}$/.test(id) || seen[id]) continue
    seen[id] = true
    var time = Number(m.time)
    out.messages.push({
      id: id,
      from: mailText(m.from, 80, "Unknown sender"),
      subject: mailText(m.subject, 200, "(no subject)"),
      time: time > 0 && isFinite(time) ? time : 0,
      thread: /^[0-9a-f]{1,16}$/.test(String(m.thread || "")) ? String(m.thread) : ""
    })
  }
  var unread = Math.round(Number(data.unread))
  out.unread = unread >= out.messages.length && unread < 1000000 ? unread : out.messages.length
  return out
}

// What a check changes. `known` is { id: time first seen } for the messages
// already accounted for; `first` is the first look at this mailbox, when
// what is already waiting is taken as read rather than announced all at
// once. Returns the new `known`, the messages to announce (oldest first,
// the newest `max` of them), how many more arrived than that, and the ids
// that stopped being unread and important (read, archived, unstarred).
function mailStep(known, result, first, max) {
  var limit = max > 0 ? max : 4
  var old = known && typeof known === "object" ? known : {}
  var messages = result && Array.isArray(result.messages) ? result.messages : []
  var present = {}
  var next = {}
  var gone = []
  var fresh = []
  for (var i = 0; i < messages.length; i++) {
    present[messages[i].id] = true
    if (!Object.prototype.hasOwnProperty.call(old, messages[i].id)) fresh.push(messages[i])
  }
  for (var key in old) {
    if (!Object.prototype.hasOwnProperty.call(old, key)) continue
    // A cut-off report cannot say what is gone.
    if (present[key] || (result && result.truncated)) next[key] = old[key]
    else gone.push(key)
  }
  fresh.sort(function(a, b) { return (a.time - b.time) || (a.id < b.id ? -1 : 1) })
  for (var j = 0; j < fresh.length; j++) next[fresh[j].id] = fresh[j].time || 0
  // Never without bound, whatever a mailbox does.
  var keys = Object.keys(next)
  if (keys.length > 400) {
    keys.sort(function(a, b) { return next[b] - next[a] })
    var kept = {}
    for (var k = 0; k < 400; k++) kept[keys[k]] = next[keys[k]]
    next = kept
  }
  var announce = first ? [] : fresh.slice(-limit)
  return { known: next, announce: announce, more: first ? 0 : fresh.length - announce.length,
           gone: gone, first: !!first }
}

// Where a message opens: its conversation in Gmail (in that mailbox's own
// account), the inbox elsewhere, or "" when the mailbox has no page we
// know of.
function mailLink(box, message, gmail) {
  var host = box ? box.host : ""
  if (gmail || host === "imap.gmail.com") {
    var base = "https://mail.google.com/mail/?authuser=" + encodeURIComponent(box ? box.user : "")
    var thread = message && /^[0-9a-f]{1,16}$/.test(message.thread || "") ? message.thread : ""
    return thread ? base + "#inbox/" + thread : base
  }
  for (var i = 0; i < mailProviders.length; i++)
    if (mailProviders[i].host === host) return mailProviders[i].web
  return ""
}

// A notification's body may be read as markup; a subject is only text.
function mailMarkup(text) {
  return String(text || "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
}

// The notification ids of announced messages, so one can be withdrawn when
// its message is read elsewhere. Ids mean nothing to the next shell, so
// they are kept here (for as long as this shell runs) and never saved.
var mailNotes = {}
function noteMail(id, notification) {
  var n = Math.round(Number(notification))
  if (n > 0) mailNotes[id] = n
}
function takeMailNote(id) {
  var n = mailNotes[id] || 0
  delete mailNotes[id]
  return n
}
// Two mailboxes may number their messages alike, so a message is noted
// under its mailbox too.
function mailNoteKey(key, id) {
  return key + "|" + id
}
// Every notification still out for one mailbox (it is being removed).
function takeMailNotes(key) {
  var out = []
  var start = key + "|"
  var ids = Object.keys(mailNotes)
  for (var i = 0; i < ids.length; i++) {
    if (ids[i].indexOf(start) !== 0) continue
    out.push(mailNotes[ids[i]])
    delete mailNotes[ids[i]]
  }
  return out
}

// When each mailbox was last asked, and what came of it, for an island
// rebuilt since (a settings change rebuilds it; the shell goes on).
var mailChecks = {}
function mailDue(key, now, every, request) {
  var last = Object.prototype.hasOwnProperty.call(mailChecks, key) ? mailChecks[key] : null
  if (!last || last.asked !== request) return true
  return now - last.at >= Math.max(2, every) * 60000 - 5000
}
function mailChecked(key, now, request, summary) {
  mailChecks[key] = { at: now, asked: request, last: summary || null }
}
function mailRecall(key) {
  return Object.prototype.hasOwnProperty.call(mailChecks, key) ? mailChecks[key].last : null
}
// Whether the keyring was last seen to hold a mailbox's password, so a
// rebuilt island does not ask for one it already has while it looks again.
var mailKept = {}
function noteMailKept(key, yes) {
  if (yes) mailKept[key] = true
  else delete mailKept[key]
}
function wasMailKept(key) {
  return mailKept[key] === true
}
function mailForgotten(key) {
  delete mailChecks[key]
  delete mailKept[key]
}

// mail.json, which messages each mailbox has already accounted for:
// { key: { id: time } }. What a single mailbox used to keep is read too.
function mailKnown(text) {
  var data
  try { data = JSON.parse(String(text || "")) } catch (e) { return {} }
  var out = {}
  if (!data || typeof data !== "object" || Array.isArray(data)) return out
  var boxes = data.boxes
  if (!boxes || typeof boxes !== "object" || Array.isArray(boxes)) {
    boxes = {}
    if (typeof data.account === "string" && data.account !== "") boxes[data.account] = data.known
  }
  var keys = Object.keys(boxes)
  for (var i = 0; i < keys.length && i < mailBoxesMax * 2; i++) {
    var known = boxes[keys[i]]
    if (!known || typeof known !== "object" || Array.isArray(known)) continue
    var clean = {}
    var ids = Object.keys(known)
    for (var j = 0; j < ids.length && j < 400; j++) {
      if (!/^\d{1,12}:\d{1,12}$/.test(ids[j])) continue
      var time = Number(known[ids[j]])
      clean[ids[j]] = time > 0 && isFinite(time) ? time : 0
    }
    out[keys[i]] = clean
  }
  return out
}

// The same for keeping: only the mailboxes still watched.
function mailKnownText(known, boxes) {
  var out = {}
  for (var i = 0; i < boxes.length; i++)
    if (Object.prototype.hasOwnProperty.call(known, boxes[i].key)) out[boxes[i].key] = known[boxes[i].key]
  return JSON.stringify({ boxes: out }) + "\n"
}

function mailAgo(then, now) {
  var minutes = Math.floor((now - then) / 60000)
  if (!(then > 0) || minutes < 0) return ""
  if (minutes < 1) return "just now"
  if (minutes < 60) return minutes + " min ago"
  var hours = Math.floor(minutes / 60)
  return hours < 24 ? hours + " h ago" : Math.floor(hours / 24) + " d ago"
}

// What the Mail page says: { text, tone "" | busy | good | bad }.
function mailLine(phase, info) {
  var i = info || {}
  switch (phase) {
  case "off": return { text: "Off", tone: "" }
  case "unset": return { text: "Add a mailbox to watch", tone: "" }
  case "unsupported": return { text: i.why || "This mailbox can't be read this way", tone: "bad" }
  case "waiting": return { text: i.saved ? "Ready" : "Paste the app password, then Save", tone: "" }
  case "checking": return { text: "Checking the mailbox…", tone: "busy" }
  case "ok":
    var ago = mailAgo(i.at, i.now)
    var count = i.unread > 0 ? i.unread + " important unread" : "Nothing important waiting"
    return { text: count + (ago ? " · checked " + ago : ""), tone: "good" }
  case "nopassword": return { text: "Paste the app password, then Save", tone: "" }
  case "auth":
    return { text: i.detail === "app-password" || i.gmail
      ? "Google refused the sign-in: it needs an app password, not your usual one"
      : "The server refused the sign-in. Most need an app password, not your usual one", tone: "bad" }
  case "offline": return { text: "Couldn't reach the mail server", tone: "bad" }
  case "nokeyring": return { text: "Needs secret-tool (libsecret) to keep the password", tone: "bad" }
  case "keyring": return { text: "The keyring did not answer. Unlock it and check again", tone: "bad" }
  case "config": return { text: "The address or the server doesn't look right", tone: "bad" }
  default: return { text: "The check didn't work", tone: "bad" }
  }
}

// The same in a few words, for a mailbox's own row in the list.
function mailBrief(phase, info) {
  var i = info || {}
  switch (phase) {
  case "off": return "Off"
  case "unsupported": return "Can't be read this way"
  case "waiting": return i.saved ? "Ready" : "Needs its app password"
  case "checking": return "Checking…"
  case "ok":
    var ago = mailAgo(i.at, i.now)
    return (i.unread > 0 ? i.unread + " important" : "Nothing waiting") + (ago ? " · " + ago : "")
  case "nopassword": return "Needs its app password"
  case "auth": return "Sign-in refused"
  case "offline": return "Can't reach its server"
  case "nokeyring": return "Needs secret-tool"
  case "keyring": return "The keyring didn't answer"
  case "config": return "Doesn't look right"
  default: return "The check didn't work"
  }
}

// Whether a mailbox is waiting on its owner: something went wrong, or it
// has no password to sign in with.
function mailWantsCare(phase, info) {
  if (phase === "nopassword" || (phase === "waiting" && !(info && info.saved))) return true
  return mailLine(phase, info).tone === "bad"
}

// One line for all the mailboxes, above their own rows. `boxes` are what
// each knows of itself: { phase, unread, at, saved, detail, gmail, why }.
function mailSummary(on, boxes, now) {
  var list = Array.isArray(boxes) ? boxes : []
  if (!on) return { phase: "off", text: "Off", tone: "", unread: 0 }
  if (list.length === 0) return { phase: "unset", text: mailLine("unset").text, tone: "", unread: 0 }
  var unread = 0
  var ok = 0
  var busy = 0
  var stuck = 0
  var oldest = 0
  var trouble = ""
  for (var i = 0; i < list.length; i++) {
    var b = list[i] || {}
    if (b.phase === "ok") {
      ok++
      if (b.unread > 0) unread += b.unread
      if (b.at > 0 && (oldest === 0 || b.at < oldest)) oldest = b.at
    } else if (b.phase === "checking") {
      busy++
    } else if (mailWantsCare(b.phase, b)) {
      stuck++
      if (!trouble) trouble = b.phase
    }
  }
  var n = list.length
  if (n === 1) {
    var only = list[0] || {}
    var line = mailLine(only.phase, { unread: only.unread, at: only.at, now: now, detail: only.detail,
                                       gmail: only.gmail, saved: only.saved, why: only.why })
    return { phase: only.phase, text: line.text, tone: line.tone, unread: unread }
  }
  if (busy > 0)
    return { phase: "checking", tone: "busy", unread: unread,
             text: busy === n ? "Checking the mailboxes…" : "Checking " + busy + " of " + n + " mailboxes…" }
  var count = unread > 0 ? unread + " important unread" : ""
  if (stuck > 0) {
    var care = stuck + " of " + n + " mailboxes " + (stuck === 1 ? "needs" : "need") + " a look"
    return { phase: ok > 0 ? "partial" : trouble, tone: "bad", unread: unread,
             text: count ? count + " · " + care : care }
  }
  if (ok === n) {
    var ago = mailAgo(oldest, now)
    return { phase: "ok", tone: "good", unread: unread,
             text: (count || "Nothing important waiting") + " in " + n + " mailboxes" + (ago ? " · checked " + ago : "") }
  }
  return { phase: "waiting", text: "Ready", tone: "", unread: unread }
}

// ------------------------------------------------------------------
// Updates: this copy of the plugin against what its git remote publishes.
// ------------------------------------------------------------------

// When this code was read by the shell. The shell keeps code it has read
// until it restarts, so an update that landed after this is on disk and not
// yet running.
var loadedAt = Date.now()

// The update already announced in this shell (its "at"), so that a rebuilt
// island does not announce it twice.
var announcedUpdate = 0
function announceUpdate(at) {
  if (!(at > 0) || at === announcedUpdate) return false
  announcedUpdate = at
  return true
}

// The daily look for updates: due when none was made in this shell in the
// last twenty hours. Saying it is due counts as making it.
var autoCheckedAt = 0
function autoCheckDue(now) {
  if (autoCheckedAt > 0 && now - autoCheckedAt < 20 * 3600000) return false
  autoCheckedAt = now
  return true
}

// A version fit to show: what a remote calls itself is not trusted to be one.
function safeVersion(value) {
  var m = /^[0-9A-Za-z][0-9A-Za-z.+_-]{0,31}$/.exec(String(value === undefined || value === null ? "" : value).trim())
  return m ? m[0] : ""
}

// What the check found, as it printed it, one "key=value" a line:
// state (current, available, ahead, changed, offline, unmanaged), how many
// commits behind, and the version on offer.
var updateStates = ["current", "available", "ahead", "changed", "offline", "unmanaged"]
function parseUpdateCheck(text) {
  var out = { state: "failed", behind: 0, version: "" }
  String(text || "").split("\n").forEach(function(line) {
    var m = /^(state|behind|version)=(.*)$/.exec(line.trim())
    if (!m) return
    if (m[1] === "state") out.state = updateStates.indexOf(m[2]) !== -1 ? m[2] : "failed"
    else if (m[1] === "behind") out.behind = Math.max(0, parseInt(m[2], 10) || 0)
    else out.version = safeVersion(m[2])
  })
  return out
}

// What an install left behind (update.json), or null: whether it updated
// anything, to which version, why not ("changed", "offline", "invalid",
// "failed"), whether the shell restarted for it, and when (ms).
function parseUpdateResult(text) {
  var r
  try { r = JSON.parse(String(text || "")) } catch (e) { return null }
  if (!r || typeof r !== "object" || !(Number(r.at) > 0)) return null
  var why = String(r.why || "")
  return {
    updated: r.updated === true,
    version: safeVersion(r.version),
    why: ["changed", "offline", "invalid", "failed"].indexOf(why) !== -1 ? why : "",
    restart: ["done", "pending", "refused"].indexOf(String(r.restart)) !== -1 ? String(r.restart) : "none",
    at: Number(r.at) * 1000
  }
}

// Where a finished install leaves the settings panel, for code that was read
// at `loaded`: "restart" while the new code is on disk and the old is still
// running, "updated" for a few minutes once the new code runs, "current" when
// there was nothing newer, the reason when it failed, "" when the result is
// too old to say anything.
function updatePhase(result, loaded, now) {
  if (!result) return ""
  if (result.updated) {
    if (result.at > loaded) return "restart"
    return now - result.at < 5 * 60000 ? "updated" : ""
  }
  if (now - result.at > 60000) return ""
  return result.why || "current"
}

// The settings panel's line for each phase: what it says, in which tone
// ("", "busy", "good" or "bad"), and what its button offers ("check",
// "restart", or "" for nothing to press).
function updateLine(phase, info) {
  var v = info && info.version ? String(info.version) : ""
  switch (String(phase)) {
  case "checking":  return { text: "Checking for updates…", tone: "busy", action: "" }
  case "updating":  return { text: v ? "Updating to " + v + "…" : "Updating…", tone: "busy", action: "" }
  case "current":   return { text: "Up to date", tone: "good", action: "check" }
  case "available": return { text: v ? "Version " + v + " is available" : "An update is available", tone: "", action: "check" }
  case "updated":   return { text: v ? "Updated to " + v : "Updated", tone: "good", action: "check" }
  case "restart":   return { text: (v ? "Version " + v : "The update") + " is installed", tone: "good", action: "restart" }
  case "ahead":     return { text: "This copy is newer than the published one", tone: "", action: "check" }
  case "changed":   return { text: "This copy has changes of its own: update it with git", tone: "bad", action: "check" }
  case "offline":   return { text: "Couldn't reach the plugin's repository", tone: "bad", action: "check" }
  case "unmanaged": return { text: "Not installed with omarchy plugin add, so nothing to update from", tone: "", action: "" }
  case "invalid":   return { text: "The new version did not pass Omarchy's check, so it was not installed", tone: "bad", action: "check" }
  case "failed":    return { text: "The update didn't go through", tone: "bad", action: "check" }
  }
  return { text: "", tone: "", action: "check" }
}
