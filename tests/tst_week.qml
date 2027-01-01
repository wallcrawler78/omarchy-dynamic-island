import QtQuick
import QtTest
import "../IslandModel.js" as Model

// Several calendars read together (whose event is whose, what each calendar
// is called, one meeting kept in two shown once), the week to come as rows,
// and the numbers behind the month turning over.
Item {
  width: 10
  height: 10

  // What the fetch hands over: each source announced, then its contents.
  function feed(parts) {
    var out = ""
    for (var i = 0; i < parts.length; i++) {
      var p = parts[i]
      out += "@@ISLAND-SOURCE " + i + " " + (p.status || "ok") + "\n"
      if (p.status && p.status !== "ok") { out += "\n"; continue }
      out += "BEGIN:VCALENDAR\r\n"
      if (p.name !== undefined) out += "X-WR-CALNAME" + (p.param || "") + ":" + p.name + "\r\n"
      for (var k = 0; k < (p.events || []).length; k++) {
        var e = p.events[k]
        out += "BEGIN:VEVENT\r\nSUMMARY:" + e.title + "\r\n"
        if (e.day) out += "DTSTART;VALUE=DATE:" + e.day + "\r\n"
        else out += "DTSTART:" + e.start + "\r\nDTEND:" + e.end + "\r\n"
        if (e.rrule) out += "RRULE:" + e.rrule + "\r\n"
        out += "END:VEVENT\r\n"
      }
      out += "END:VCALENDAR\r\n\n"
    }
    return out
  }
  function at(y, m, d, h, min) { return new Date(y, m - 1, d, h || 0, min || 0).getTime() }

  readonly property string two: feed([
    { name: "Work", events: [
      { title: "Standup", start: "20270105T090000", end: "20270105T091500", rrule: "FREQ=DAILY;COUNT=3" },
      { title: "Planning", start: "20270106T110000", end: "20270106T120000" } ] },
    { status: "HTTP 404" },
    { name: "Family", events: [
      { title: "Planning", start: "20270106T110000", end: "20270106T120000" },
      { title: "Dentist", start: "20270105T173000", end: "20270105T181500" },
      { title: "Birthday", day: "20270107" } ] }
  ])

  TestCase {
    name: "SeveralCalendars"

    function test_every_event_knows_which_calendar_it_came_from() {
      var ev = Model.parseIcs(two, at(2027, 1, 1), at(2027, 1, 20), true)
      var by = {}
      ev.forEach(function(e) { by[e.title] = (by[e.title] || []).concat([e.source]) })
      compare(by["Standup"], [0, 0, 0])      // each repeat keeps it
      compare(by["Dentist"], [2])
      compare(by["Birthday"], [2])
    }

    function test_a_meeting_kept_in_two_calendars_is_shown_once_as_the_first() {
      var ev = Model.parseIcs(two, at(2027, 1, 1), at(2027, 1, 20), true)
      var planning = ev.filter(function(e) { return e.title === "Planning" })
      compare(planning.length, 1)
      compare(planning[0].source, 0)
    }

    function test_the_same_thing_twice_in_one_calendar_is_left_alone() {
      var t = feed([{ name: "A", events: [
        { title: "Gym", start: "20270105T070000", end: "20270105T080000" },
        { title: "Gym", start: "20270105T070000", end: "20270105T080000" } ] }])
      compare(Model.parseIcs(t, at(2027, 1, 1), at(2027, 1, 20), true).length, 2)
    }

    function test_same_title_at_another_time_is_another_event() {
      var t = feed([
        { events: [{ title: "Call", start: "20270105T100000", end: "20270105T103000" }] },
        { events: [{ title: "Call", start: "20270105T140000", end: "20270105T143000" }] }])
      compare(Model.parseIcs(t, at(2027, 1, 1), at(2027, 1, 20), true).length, 2)
    }

    function test_text_with_no_announcement_still_parses() {
      var t = "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nSUMMARY:Solo\r\nDTSTART:20270105T100000\r\nDTEND:20270105T110000\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
      var ev = Model.parseIcs(t, at(2027, 1, 1), at(2027, 1, 20), true)
      compare(ev.length, 1)
      compare(ev[0].source, -1)
    }

    function test_an_event_cut_short_by_the_next_source_is_not_carried_over() {
      var t = "@@ISLAND-SOURCE 0 ok\nBEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nSUMMARY:Half\r\nDTSTART:20270105T100000\r\n" +
              "@@ISLAND-SOURCE 1 ok\nBEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nSUMMARY:Whole\r\nDTSTART:20270105T120000\r\nDTEND:20270105T130000\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
      var ev = Model.parseIcs(t, at(2027, 1, 1), at(2027, 1, 20), true)
      compare(ev.length, 1)
      compare(ev[0].title, "Whole")
      compare(ev[0].source, 1)
    }

    function test_each_calendar_is_called_what_it_calls_itself() {
      var names = Model.calendarNames(two)
      compare(names[0], "Work")
      compare(names[2], "Family")
      compare(names[1], undefined)          // it was not a calendar at all
    }

    function test_a_name_is_plain_short_and_the_first_one_given() {
      var t = feed([{ name: "Team \\, all hands", param: ";VALUE=TEXT" }]) +
              "@@ISLAND-SOURCE 1 ok\nBEGIN:VCALENDAR\r\nX-WR-CALNAME:<b>Bold</b>\tname\r\nX-WR-CALNAME:Second\r\nEND:VCALENDAR\r\n" +
              "@@ISLAND-SOURCE 2 ok\nBEGIN:VCALENDAR\r\nX-WR-CALNAME:" + new Array(200).join("x") + "\r\nEND:VCALENDAR\r\n" +
              "@@ISLAND-SOURCE 3 ok\nBEGIN:VCALENDAR\r\nX-WR-CALNAME:   \r\nEND:VCALENDAR\r\n"
      var names = Model.calendarNames(t)
      compare(names[0], "Team , all hands")
      compare(names[1], "<b>Bold</b> name")   // kept as it is: it is shown as plain text
      compare(names[2].length, 48)
      compare(names[3], undefined)
    }

    function test_a_name_before_any_source_belongs_to_none() {
      compare(Object.keys(Model.calendarNames("X-WR-CALNAME:Stray\r\n")).length, 0)
      compare(Object.keys(Model.calendarNames("")).length, 0)
      compare(Object.keys(Model.calendarNames(undefined)).length, 0)
    }

    function test_the_first_calendar_keeps_the_accent_and_the_rest_differ() {
      compare(Model.calendarTint(0), "accent")
      var seen = {}
      for (var i = 0; i < Model.calendarTints.length; i++) {
        verify(!seen[Model.calendarTint(i)])
        seen[Model.calendarTint(i)] = true
      }
      compare(Model.calendarTint(Model.calendarTints.length), "accent")   // then round again
      compare(Model.calendarTint(-1), "")
      compare(Model.calendarTint(undefined), "")
    }

    function test_an_event_takes_its_calendars_tint() {
      compare(Model.eventTint({ allDay: false }, 1, false), "green")
      compare(Model.eventTint({ allDay: true }, 1, false), "green")
      compare(Model.eventTint({ allDay: true }, -1, true), "orange")      // a holiday
      // Its calendar is not known: as it always was.
      compare(Model.eventTint({ allDay: true }, -1, false), "orange")
      compare(Model.eventTint({ allDay: false }, -1, false), "accent")
      compare(Model.eventTint(null, -1, false), "accent")
    }
  }

  TestCase {
    name: "TheWeekToCome"

    function rows(start, today) {
      var ev = Model.parseIcs(two, at(2027, 1, 1), at(2027, 1, 20), true)
      return Model.agendaRows(Model.eventsByDay(ev), start, today)
    }

    function test_seven_days_each_with_its_heading_then_its_events() {
      var r = rows(at(2027, 1, 5, 14), at(2027, 1, 5, 9))
      var days = r.filter(function(x) { return x.kind === "day" })
      compare(days.length, 7)
      compare(days.map(function(d) { return d.offset }), [0, 1, 2, 3, 4, 5, 6])
      compare(days.map(function(d) { return d.count }), [2, 2, 2, 0, 0, 0, 0])
      compare(days[0].time, at(2027, 1, 5))       // from the day's midnight, whenever in it we were asked
      // A heading, then what that day holds, in order of starting.
      compare(r[0].kind, "day")
      compare(r[1].event.title, "Standup")
      compare(r[2].event.title, "Dentist")
      compare(r[3].kind, "day")
      compare(r.length, 7 + 6)
    }

    function test_a_whole_day_event_comes_first_in_its_day() {
      var r = rows(at(2027, 1, 7), at(2027, 1, 5))
      compare(r[0].offset, 2)
      compare(r[1].event.title, "Birthday")
      compare(r[2].event.title, "Standup")
    }

    function test_a_heading_says_how_much_of_its_day_is_booked() {
      var days = rows(at(2027, 1, 5), at(2027, 1, 5)).filter(function(x) { return x.kind === "day" })
      compare(days[0].booked, (15 + 45) * 60000)
      // Two calendars with the same hour: counted once.
      compare(days[1].booked, (15 + 60) * 60000)
      // A whole-day event books no hours.
      compare(days[2].count, 2)
      compare(days[2].booked, 15 * 60000)
      compare(days[3].count, 0)
      compare(days[3].booked, 0)
    }

    function test_days_before_today_count_backwards() {
      var r = rows(at(2027, 1, 3), at(2027, 1, 5, 23, 59))
      compare(r[0].offset, -2)
    }

    function test_the_week_runs_on_over_the_end_of_a_month_and_a_year() {
      var r = Model.agendaRows({}, at(2026, 12, 29), at(2026, 12, 31))
      compare(r.length, 7)
      compare(r.map(function(d) { return new Date(d.time).getDate() }), [29, 30, 31, 1, 2, 3, 4])
      compare(new Date(r[6].time).getFullYear(), 2027)
      compare(r.map(function(d) { return d.offset }), [-2, -1, 0, 1, 2, 3, 4])
    }

    function test_a_day_the_clocks_change_is_still_one_day() {
      // Every one of the seven is a midnight, and no date is skipped or
      // given twice, whatever this machine's timezone does in March.
      var r = Model.agendaRows({}, at(2027, 3, 10), at(2027, 3, 10))
      for (var i = 0; i < r.length; i++) {
        var d = new Date(r[i].time)
        compare(d.getHours(), 0)
        compare(d.getDate(), 10 + i)
        compare(r[i].offset, i)
      }
    }

    function test_how_many_days_can_be_asked_for_within_reason() {
      compare(Model.agendaRows({}, at(2027, 1, 5), at(2027, 1, 5), 3).length, 3)
      compare(Model.agendaRows({}, at(2027, 1, 5), at(2027, 1, 5), 0).length, 7)
      compare(Model.agendaRows({}, at(2027, 1, 5), at(2027, 1, 5), 1000).length, 31)
    }

    function test_nonsense_gives_no_rows_rather_than_an_error() {
      compare(Model.agendaRows(null, "never", Date.now()).length, 0)
      compare(Model.agendaRows({}, Date.now(), undefined).length, 0)
      compare(Model.agendaRows(undefined, at(2027, 1, 5), at(2027, 1, 5)).length, 7)
    }

    function test_a_day_is_found_among_the_rows() {
      var r = rows(at(2027, 1, 5), at(2027, 1, 5))
      compare(Model.agendaDayIndex(r, at(2027, 1, 5, 18)), 0)
      compare(Model.agendaDayIndex(r, at(2027, 1, 6)), 3)
      compare(Model.agendaDayIndex(r, at(2027, 2, 6)), -1)
      compare(Model.agendaDayIndex(null, at(2027, 1, 6)), -1)
    }
  }

  TestCase {
    name: "TheMonthTurningOver"

    function near(a, b) { return Math.abs(a - b) < 1e-6 }

    function test_the_months_place_closes_behind_it() {
      // Reminders above and the clock below: the month and a gap either
      // side, down to the one gap between the two.
      compare(Model.sideSlot(0, 200, 8, true, true), 216)
      compare(Model.sideSlot(1, 200, 8, true, true), 8)
      compare(Model.sideSlot(0.5, 200, 8, true, true), 112)
      // Only the clock below, only the reminders above, neither.
      compare(Model.sideSlot(0, 200, 8, false, true), 208)
      compare(Model.sideSlot(1, 200, 8, false, true), 0)
      compare(Model.sideSlot(0, 200, 8, true, false), 208)
      compare(Model.sideSlot(1, 200, 8, true, false), 0)
      compare(Model.sideSlot(0, 200, 8, false, false), 200)
      compare(Model.sideSlot(1, 200, 8, false, false), 0)
    }

    function test_with_no_month_there_is_only_the_gap_between_its_neighbours() {
      compare(Model.sideSlot(0, 0, 8, true, true), 8)
      compare(Model.sideSlot(0.7, 0, 8, true, true), 8)
      compare(Model.sideSlot(0, 0, 8, false, true), 0)
      compare(Model.sideSlot(0, undefined, 8, true, false), 0)
    }

    function test_how_far_it_has_gone_is_kept_within_bounds() {
      compare(Model.sideSlot(-3, 200, 8, true, true), 216)
      compare(Model.sideSlot(7, 200, 8, true, true), 8)
      compare(Model.sideSlot("x", 200, 8, true, true), 216)
    }

    function test_flat_is_left_exactly_as_it_was() {
      compare(Model.tiltMatrix(0, 150, 14, 500), [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1])
      compare(Model.tiltMatrix(undefined, 150, 14, 500), [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1])
      compare(Model.tiltMatrix(30, 150, 14, 500).length, 16)
    }

    function test_nothing_moves_on_the_line_it_turns_about() {
      var angles = [-80, -30, 12, 45, 89]
      for (var i = 0; i < angles.length; i++) {
        var m = Model.tiltMatrix(angles[i], 150, 14, 500)
        var p = Model.tiltPoint(m, 40, 14)
        verify(near(p[0], 40) && near(p[1], 14))
        p = Model.tiltPoint(m, 300, 14)
        verify(near(p[0], 300) && near(p[1], 14))
      }
    }

    function test_what_comes_toward_the_eye_looks_bigger_and_what_goes_away_smaller() {
      // Hung by its top edge and swung out: the bottom edge is the near one.
      var m = Model.tiltMatrix(45, 150, 0, 500)
      var left = Model.tiltPoint(m, 0, 28)
      var right = Model.tiltPoint(m, 300, 28)
      verify(right[0] - left[0] > 300)
      // Even to either side of where the eye is.
      verify(near(150 - left[0], right[0] - 150))
      // And shorter than it is, being seen at an angle.
      verify(left[1] > 0 && left[1] < 28)
      // Turned about its middle: the top half goes away.
      m = Model.tiltMatrix(45, 150, 100, 500)
      var top = Model.tiltPoint(m, 0, 0)
      verify(top[0] > 0)
      var bottom = Model.tiltPoint(m, 0, 200)
      verify(bottom[0] < 0)
    }

    function test_turned_the_other_way_it_is_the_top_that_comes_near() {
      var m = Model.tiltMatrix(-45, 150, 28, 500)
      var left = Model.tiltPoint(m, 0, 0)
      verify(left[0] < 0)
      verify(left[1] > 0 && left[1] < 28)
    }

    function test_on_edge_it_is_a_line() {
      var m = Model.tiltMatrix(90, 150, 0, 500)
      verify(near(Model.tiltPoint(m, 10, 28)[1], 0))
      verify(near(Model.tiltPoint(m, 290, 14)[1], 0))
    }

    function test_the_nearer_the_eye_the_stronger_the_effect() {
      var close = Model.tiltPoint(Model.tiltMatrix(45, 150, 0, 300), 300, 28)[0]
      var far = Model.tiltPoint(Model.tiltMatrix(45, 150, 0, 3000), 300, 28)[0]
      verify(close > far && far > 300)
      // An eye at no distance at all is not allowed to divide by nothing.
      var m = Model.tiltMatrix(45, 150, 0, 0)
      for (var i = 0; i < 16; i++) verify(isFinite(m[i]))
    }

    function test_the_strip_and_a_days_heading_have_a_size() {
      verify(Model.sideWeekCard > 60 && Model.sideWeekCard < Model.sideMonthBase + 4 * Model.sideWeek)
      verify(Model.agendaDayRow > 16 && Model.agendaDayRow <= Model.sideEventRow)
      compare(Model.agendaDays, 7)
    }
  }
}
