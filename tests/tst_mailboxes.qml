import QtQuick
import QtTest
import "../IslandModel.js" as Model

// Several mailboxes: the list in the settings, what is typed to add one,
// what each is called, what is remembered of each, and the one line that
// speaks for all of them.
Item {
  width: 10
  height: 10

  TestCase {
    name: "SeveralMailboxes"

    function keys(boxes) { return boxes.map(function(b) { return b.key }) }

    function test_a_list_is_read_carefully() {
      var boxes = Model.mailBoxes({ mailAccounts: [
        { user: " me@gmail.com ", host: "IMAP.Gmail.com" },
        { user: "work@corp.example", host: "mail.corp.example", port: 1143 },
        "ada@icloud.com",
        { user: "two words@x.org", host: "imap.x.org" },
        { user: "ok@x.org", host: "bad host; rm -rf" },
        { user: "ok@x.org" },
        { user: 7, host: "imap.x.org" },
        "nobody@unknown-domain.example",
        null, 12, [], "",
        { user: "me@gmail.com", host: "imap.gmail.com", port: 143 }
      ] })
      compare(boxes, [
        { user: "me@gmail.com", host: "imap.gmail.com", port: 993, key: "me@gmail.com@imap.gmail.com" },
        { user: "work@corp.example", host: "mail.corp.example", port: 1143, key: "work@corp.example@mail.corp.example" },
        { user: "ada@icloud.com", host: "imap.mail.me.com", port: 993, key: "ada@icloud.com@imap.mail.me.com" }
      ])
      compare(Model.mailBox({ user: "a@b.cd", host: "h.example", port: 99999 }).port, 993)
      compare(Model.mailBox({ user: "a@b.cd", host: "h.example", port: "143" }).port, 143)
      compare(Model.mailBoxes({ mailAccounts: "me@gmail.com" }), [])
      compare(Model.mailBoxes(undefined), [])
    }

    function test_there_is_a_limit_to_how_many() {
      var many = []
      for (var i = 0; i < 30; i++) many.push({ user: "p" + i + "@x.org", host: "imap.x.org" })
      compare(Model.mailBoxes({ mailAccounts: many }).length, Model.mailBoxesMax)
    }

    // An invisible character in an address is not an address.
    function test_an_address_is_what_it_looks_like() {
      compare(Model.mailBox({ user: "me" + String.fromCharCode(0x200b) + "@gmail.com", host: "imap.gmail.com" }), null)
      compare(Model.mailBox({ user: "me" + String.fromCharCode(0x202e) + "@gmail.com", host: "imap.gmail.com" }), null)
      compare(Model.mailBox({ user: "me\t@gmail.com", host: "imap.gmail.com" }), null)
    }

    function test_the_one_mailbox_of_before_is_still_read() {
      var old = { mailUser: "me@gmail.com", mailHost: "imap.gmail.com", mailPort: 993 }
      compare(keys(Model.mailBoxes(old)), ["me@gmail.com@imap.gmail.com"])
      // Defaults fill in an empty list beside it: it is still there.
      old.mailAccounts = []
      compare(keys(Model.mailBoxes(old)), ["me@gmail.com@imap.gmail.com"])
      // Once there is a list, the list is what counts.
      old.mailAccounts = [{ user: "work@corp.example", host: "mail.corp.example" }]
      compare(keys(Model.mailBoxes(old)), ["work@corp.example@mail.corp.example"])
      compare(Model.mailBoxes({ mailAccounts: [], mailUser: "", mailHost: "" }), [])
    }

    function test_the_list_is_kept_without_what_can_be_worked_out() {
      var boxes = Model.mailBoxes({ mailAccounts: ["me@gmail.com", { user: "w@corp.example", host: "mail.corp.example", port: 143 }] })
      compare(Model.mailBoxesSaved(boxes), [
        { user: "me@gmail.com", host: "imap.gmail.com", port: 993 },
        { user: "w@corp.example", host: "mail.corp.example", port: 143 }
      ])
      // And reads back as it was.
      compare(Model.mailBoxes({ mailAccounts: Model.mailBoxesSaved(boxes) }), boxes)
    }

    function test_what_is_typed_becomes_a_mailbox_or_a_reason() {
      compare(Model.mailEntry("", "", []), { box: null, why: "" })
      compare(Model.mailEntry("   ", "imap.x.org", []), { box: null, why: "" })

      var gmail = Model.mailEntry(" me@gmail.com ", "", [])
      compare(gmail.why, "")
      compare(gmail.box.key, "me@gmail.com@imap.gmail.com")
      compare(gmail.box.port, 993)

      var own = Model.mailEntry("me@corp.example", "Mail.Corp.Example:1143", [])
      compare(own.box.host, "mail.corp.example")
      compare(own.box.port, 1143)
      // A name that is not an address signs in at the server given.
      compare(Model.mailEntry("jdoe", "mail.corp.example", []).box.key, "jdoe@mail.corp.example")

      verify(Model.mailEntry("me@corp.example", "", []).why.indexOf("server") !== -1)
      verify(Model.mailEntry("jdoe", "", []).why.indexOf("server") !== -1)
      verify(Model.mailEntry("me@outlook.com", "", []).why.indexOf("Microsoft") !== -1)
      verify(Model.mailEntry("me@corp.example", "outlook.office365.com", []).why.indexOf("Microsoft") !== -1)
      verify(Model.mailEntry("me@corp.example", "bad host", []).why.indexOf("look right") !== -1)
      verify(Model.mailEntry("two words@gmail.com", "", []).why.indexOf("look right") !== -1)
      compare(Model.mailEntry("me@corp.example", "mail.corp.example:0", []).box.port, 993)

      verify(Model.mailEntry("me@gmail.com", "", [gmail.box]).why.indexOf("already") !== -1)
      var full = []
      for (var i = 0; i < Model.mailBoxesMax; i++) full.push(Model.mailBox({ user: "p" + i + "@x.org", host: "imap.x.org" }))
      verify(Model.mailEntry("new@x.org", "imap.x.org", full).why.indexOf("as many") !== -1)
    }

    function test_one_mailbox_is_mail_and_several_are_told_apart() {
      var me = Model.mailBox("me@gmail.com")
      var odd = Model.mailBox({ user: "jdoe", host: "mail.corp.example" })
      compare(Model.mailLabel(me), "me@gmail.com")
      compare(Model.mailLabel(odd), "jdoe@mail.corp.example")
      compare(Model.mailLabel(null), "")
      compare(Model.mailApp(me, 1), "Mail")
      compare(Model.mailApp(me, 2), "Mail · me@gmail.com")
      compare(Model.mailApp(odd, 3), "Mail · jdoe@mail.corp.example")
      // Never so long that it fills a row.
      var long = Model.mailBox({ user: new Array(150).join("a") + "@x.org", host: "imap.x.org" })
      verify(Model.mailLabel(long).length <= 60)
    }

    function test_each_mailbox_is_asked_in_its_own_time() {
      var now = 20000000
      Model.mailChecked("a@x", now, "Q", { status: "ok", unread: 3 })
      verify(!Model.mailDue("a@x", now + 60000, 5, "Q"))
      // Another mailbox has not been asked at all.
      verify(Model.mailDue("b@x", now + 60000, 5, "Q"))
      compare(Model.mailRecall("a@x").unread, 3)
      compare(Model.mailRecall("b@x"), null)
      compare(Model.mailRecall("toString"), null)
      Model.mailForgotten("a@x")
      verify(Model.mailDue("a@x", now + 60000, 5, "Q"))
      compare(Model.mailRecall("a@x"), null)
    }

    function test_the_keyring_is_not_asked_about_twice_over() {
      verify(!Model.wasMailKept("k@x"))
      Model.noteMailKept("k@x", true)
      verify(Model.wasMailKept("k@x"))
      Model.noteMailKept("k@x", false)
      verify(!Model.wasMailKept("k@x"))
      Model.noteMailKept("k@x", true)
      Model.mailForgotten("k@x")
      verify(!Model.wasMailKept("k@x"))
    }

    // Two mailboxes may both have a message 7:1.
    function test_a_message_is_noted_under_its_mailbox() {
      Model.noteMail(Model.mailNoteKey("a@x", "7:1"), "11")
      Model.noteMail(Model.mailNoteKey("b@x", "7:1"), "12")
      Model.noteMail(Model.mailNoteKey("a@x", "7:2"), "13")
      compare(Model.takeMailNote(Model.mailNoteKey("b@x", "7:1")), 12)
      compare(Model.takeMailNotes("a@x").sort(), [11, 13])
      compare(Model.takeMailNotes("a@x"), [])
      compare(Model.takeMailNote(Model.mailNoteKey("a@x", "7:1")), 0)
      // One mailbox's name at the start of another's is not that mailbox.
      Model.noteMail(Model.mailNoteKey("a@x.org", "7:1"), "21")
      compare(Model.takeMailNotes("a@x"), [])
      compare(Model.takeMailNotes("a@x.org"), [21])
    }

    function test_what_is_remembered_is_read_from_before_and_after() {
      // As one mailbox kept it.
      var before = Model.mailKnown(JSON.stringify({ account: "me@gmail.com@imap.gmail.com", known: { "7:1": 5, "7:2": 0 } }))
      compare(before, { "me@gmail.com@imap.gmail.com": { "7:1": 5, "7:2": 0 } })
      // As several keep it.
      var text = JSON.stringify({ boxes: { "a@x": { "7:1": 5, "nonsense": 1, "7:3": "soon" }, "b@x": {}, "c@x": "no", "d@x": [1] } })
      compare(Model.mailKnown(text), { "a@x": { "7:1": 5, "7:3": 0 }, "b@x": {} })
      compare(Model.mailKnown(""), {})
      compare(Model.mailKnown("not json"), {})
      compare(Model.mailKnown("[1,2]"), {})
      compare(Model.mailKnown(JSON.stringify({ account: "", known: { "7:1": 1 } })), {})
    }

    function test_only_the_mailboxes_still_watched_are_kept() {
      var a = Model.mailBox({ user: "a@x.org", host: "imap.x.org" })
      var b = Model.mailBox({ user: "b@x.org", host: "imap.x.org" })
      var known = {}
      known[a.key] = { "7:1": 5 }
      known[b.key] = {}
      known["gone@x.org@imap.x.org"] = { "7:9": 1 }
      var text = Model.mailKnownText(known, [a, b])
      compare(text.charAt(text.length - 1), "\n")
      var back = Model.mailKnown(text)
      compare(Object.keys(back).sort(), [a.key, b.key].sort())
      compare(back[a.key], { "7:1": 5 })
      // A mailbox that has been looked at stays looked at, even with nothing in it.
      compare(back[b.key], {})
      compare(Model.mailKnown(Model.mailKnownText(known, [])), {})
    }

    function test_one_line_speaks_for_all_of_them() {
      var now = 1700000000000
      function ok(unread, minutes) { return { phase: "ok", unread: unread, at: now - minutes * 60000, saved: true } }

      compare(Model.mailSummary(false, [ok(2, 1)], now), { phase: "off", text: "Off", tone: "", unread: 0 })
      compare(Model.mailSummary(true, [], now).phase, "unset")
      verify(Model.mailSummary(true, [], now).text.indexOf("mailbox") !== -1)

      // One mailbox speaks for itself, as it always did.
      var one = Model.mailSummary(true, [ok(2, 3)], now)
      compare(one.text, "2 important unread · checked 3 min ago")
      compare(one.phase, "ok")
      compare(one.unread, 2)
      compare(Model.mailSummary(true, [{ phase: "auth", saved: true }], now).phase, "auth")

      // Several are counted together, as old as the oldest look.
      var two = Model.mailSummary(true, [ok(2, 1), ok(3, 4)], now)
      compare(two.text, "5 important unread in 2 mailboxes · checked 4 min ago")
      compare(two.tone, "good")
      compare(two.unread, 5)
      compare(Model.mailSummary(true, [ok(0, 1), ok(0, 2)], now).text, "Nothing important waiting in 2 mailboxes · checked 2 min ago")

      var busy = Model.mailSummary(true, [ok(2, 1), { phase: "checking" }, { phase: "auth", saved: true }], now)
      compare(busy.phase, "checking")
      compare(busy.text, "Checking 1 of 3 mailboxes…")
      compare(Model.mailSummary(true, [{ phase: "checking" }, { phase: "checking" }], now).text, "Checking the mailboxes…")

      // One in trouble does not hide what the others found.
      var mixed = Model.mailSummary(true, [ok(2, 1), { phase: "auth", saved: true }, ok(1, 1)], now)
      compare(mixed.phase, "partial")
      compare(mixed.tone, "bad")
      compare(mixed.text, "3 important unread · 1 of 3 mailboxes needs a look")
      compare(mixed.unread, 3)
      var stuck = Model.mailSummary(true, [{ phase: "offline", saved: true }, { phase: "nopassword" }], now)
      compare(stuck.phase, "offline")
      compare(stuck.text, "2 of 2 mailboxes need a look")
      // Not asked yet, passwords in place.
      compare(Model.mailSummary(true, [{ phase: "waiting", saved: true }, { phase: "waiting", saved: true }], now).text, "Ready")
      compare(Model.mailSummary(true, [{ phase: "waiting", saved: true }, { phase: "waiting", saved: false }], now).tone, "bad")
    }

    function test_a_row_says_it_in_a_few_words() {
      var now = 1700000000000
      compare(Model.mailBrief("ok", { unread: 2, at: now - 3 * 60000, now: now }), "2 important · 3 min ago")
      compare(Model.mailBrief("ok", { unread: 0, at: now - 1000, now: now }), "Nothing waiting · just now")
      compare(Model.mailBrief("waiting", { saved: true }), "Ready")
      compare(Model.mailBrief("waiting", { saved: false }), "Needs its app password")
      compare(Model.mailBrief("off"), "Off")
      var phases = ["unsupported", "checking", "nopassword", "auth", "offline", "nokeyring", "keyring", "config", "error", "else"]
      for (var i = 0; i < phases.length; i++) {
        var said = Model.mailBrief(phases[i], {})
        verify(said.length > 4 && said.length < 30, phases[i])
      }
    }

    function test_a_mailbox_that_wants_something_is_known() {
      verify(Model.mailWantsCare("nopassword", {}))
      verify(Model.mailWantsCare("waiting", { saved: false }))
      verify(!Model.mailWantsCare("waiting", { saved: true }))
      verify(Model.mailWantsCare("auth", { saved: true }))
      verify(Model.mailWantsCare("offline", { saved: true }))
      verify(Model.mailWantsCare("unsupported", { why: "Because." }))
      verify(!Model.mailWantsCare("ok", { saved: true, unread: 3 }))
      verify(!Model.mailWantsCare("checking", { saved: true }))
      verify(!Model.mailWantsCare("off", {}))
    }

    function test_the_form_says_what_kind_of_password() {
      verify(Model.mailHint("me@gmail.com").indexOf("app password") !== -1)
      verify(Model.mailHint("me@gmail.com").indexOf("Google") !== -1)
      verify(Model.mailHint("me@icloud.com").indexOf("app-specific") !== -1)
      verify(Model.mailHint("me@corp.example").indexOf("app password") !== -1)
      verify(Model.mailHint("").length > 10)
    }
  }
}
