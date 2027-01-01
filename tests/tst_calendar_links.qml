import QtQuick
import QtTest
import "../IslandModel.js" as Model

// Calendar links: what is worth trying, what each failure means in words,
// and how a link is named without showing the private part of its address.
Item {
  width: 10
  height: 10

  TestCase {
    name: "CalendarLinks"

    function test_a_feed_a_webcal_link_and_a_file_are_worth_trying() {
      compare(Model.calendarLinkProblem("https://example.com/team.ics"), "")
      compare(Model.calendarLinkProblem("  https://example.com/team.ics?key=abc  "), "")
      compare(Model.calendarLinkProblem("webcal://p12-caldav.icloud.com/published/2/abcdef"), "")
      compare(Model.calendarLinkProblem("http://localhost:8080/c.ics"), "")
      compare(Model.calendarLinkProblem("~/cal.ics"), "")
      compare(Model.calendarLinkProblem("/home/me/My Calendars/work.ics"), "")
      compare(Model.calendarLinkProblem(
        "https://calendar.google.com/calendar/ical/me%40gmail.com/private-0123456789abcdef/basic.ics"), "")
    }

    function test_words_are_not_a_link() {
      verify(Model.calendarLinkProblem("my calendar").indexOf("not a link") !== -1)
      verify(Model.calendarLinkProblem("calendar.ics").indexOf("not a link") !== -1)
      verify(Model.calendarLinkProblem("https://").indexOf("not a link") !== -1)
      verify(Model.calendarLinkProblem("ftp://example.com/a.ics").indexOf("not a link") !== -1)
      verify(Model.calendarLinkProblem("") !== "")
      verify(Model.calendarLinkProblem(undefined) !== "")
      verify(Model.calendarLinkProblem("   ") !== "")
    }

    // The link people copy from the address bar or the share dialog.
    function test_a_google_calendar_page_is_told_apart_from_its_feed() {
      var pages = [
        "https://calendar.google.com/calendar/u/0?cid=d2FsbEBnbWFpbC5jb20",
        "https://calendar.google.com/calendar/embed?src=me%40gmail.com&ctz=America%2FLos_Angeles",
        "https://calendar.google.com/calendar/u/0/r",
        "https://calendar.google.com",
        "https://www.google.com/calendar/render?cid=abc"
      ]
      for (var i = 0; i < pages.length; i++) {
        verify(Model.isGoogleCalendarPage(pages[i]), pages[i])
        compare(Model.calendarLinkProblem(pages[i]), Model.googleFeedHint)
      }
      verify(!Model.isGoogleCalendarPage("https://calendar.google.com/calendar/ical/me%40gmail.com/public/basic.ics"))
      verify(!Model.isGoogleCalendarPage("https://example.com/calendar/u/0?cid=abc"))
      // "/ical/" in a query does not make a page a feed.
      verify(Model.isGoogleCalendarPage("https://calendar.google.com/calendar/u/0?next=/ical/x"))
      verify(Model.googleFeedHint.indexOf("Secret address in iCal format") !== -1)
    }

    function test_a_link_that_is_no_good_is_told_from_one_that_is_away() {
      compare(Model.calendarStatusKind("ok"), "ok")
      compare(Model.calendarStatusKind("not a calendar"), "wrong")
      compare(Model.calendarStatusKind("file not found"), "wrong")
      compare(Model.calendarStatusKind("too large"), "wrong")
      compare(Model.calendarStatusKind("HTTP 404"), "wrong")
      compare(Model.calendarStatusKind("HTTP 403"), "wrong")
      compare(Model.calendarStatusKind("HTTP 410"), "wrong")
      // These pass: the calendar is fine, the moment was not.
      compare(Model.calendarStatusKind("HTTP 500"), "away")
      compare(Model.calendarStatusKind("HTTP 503"), "away")
      compare(Model.calendarStatusKind("HTTP 429"), "away")
      compare(Model.calendarStatusKind("HTTP 408"), "away")
      compare(Model.calendarStatusKind("unreachable"), "away")
      compare(Model.calendarStatusKind(""), "away")
      compare(Model.calendarStatusKind(undefined), "away")
    }

    function test_every_failure_has_something_to_say() {
      var statuses = ["not a calendar", "file not found", "too large", "unreachable",
                      "HTTP 401", "HTTP 403", "HTTP 404", "HTTP 410", "HTTP 500", "something new", ""]
      for (var i = 0; i < statuses.length; i++) {
        var p = Model.calendarProblem("https://example.com/a.ics", statuses[i])
        verify(p.text.length > 10, statuses[i])
        verify(p.short.length > 0, statuses[i])
        verify(p.short.length <= 24, statuses[i] + ": " + p.short)
      }
    }

    function test_google_failures_point_at_the_secret_address() {
      var page = Model.calendarProblem("https://calendar.google.com/calendar/u/0?cid=abc", "not a calendar")
      compare(page.text, Model.googleFeedHint)
      var pub = Model.calendarProblem("https://calendar.google.com/calendar/ical/me%40gmail.com/public/basic.ics", "HTTP 404")
      verify(pub.text.indexOf("not public") !== -1)
      verify(pub.text.indexOf("Secret address") !== -1)
      // Someone else's 404 is only a 404.
      var other = Model.calendarProblem("https://example.com/public/a.ics", "HTTP 404")
      verify(other.text.indexOf("Secret address") === -1)
    }

    // A calendar's address is often its password.
    function test_a_label_never_shows_the_private_part_of_an_address() {
      var google = "https://calendar.google.com/calendar/ical/me%40gmail.com/private-0123456789abcdef/basic.ics"
      compare(Model.calendarLabel(google), "Google · me@gmail.com")
      verify(Model.calendarLabel(google).indexOf("private-") === -1)
      compare(Model.calendarLabel("https://example.com/team.ics?token=secret"), "example.com · team.ics")
      compare(Model.calendarLabel("https://user:pw@example.org/a/b/cal.ics"), "example.org · cal.ics")
      compare(Model.calendarLabel("webcal://p12-caldav.icloud.com/published/2/MTIzNDU2Nzg5MDEyMzQ1Njc4OTAxMjM0NTY3ODkw"),
              "p12-caldav.icloud.com")
      compare(Model.calendarLabel("https://calendar.google.com/calendar/u/0?cid=d2FsbA"), "calendar.google.com")
      compare(Model.calendarLabel("https://example.com/"), "example.com")
    }

    function test_a_file_is_labelled_by_its_path() {
      compare(Model.calendarLabel("~/cal.ics"), "~/cal.ics")
      compare(Model.calendarLabel("/home/me/work.ics"), "/home/me/work.ics")
      compare(Model.calendarLabel(""), "")
      compare(Model.calendarLabel(undefined), "")
    }

    function test_a_bad_percent_escape_does_not_break_a_label() {
      compare(Model.calendarLabel("https://calendar.google.com/calendar/ical/me%ZZgmail.com/private-x/basic.ics"),
              "Google · me%ZZgmail.com")
    }
  }
}
