import QtQuick
import QtTest
import "../IslandModel.js" as Model

// Important mail: reading the settings, what a check reported, which
// messages are news, and what the Mail page says.
Item {
  width: 10
  height: 10

  TestCase {
    name: "Mail"

    function report(messages, more) {
      var r = { state: "ok", gmail: true, unread: messages.length, truncated: false, messages: messages }
      for (var k in (more || {})) r[k] = more[k]
      return Model.parseMailResult(JSON.stringify(r))
    }
    function message(uid, time, from, subject) {
      return { id: "7:" + uid, from: from || "Ada", subject: subject || "Hello", time: time || uid, thread: "" }
    }

    function test_an_address_brings_its_usual_server() {
      compare(Model.mailHostFor("me@gmail.com"), "imap.gmail.com")
      compare(Model.mailHostFor(" Me@GoogleMail.com "), "imap.gmail.com")
      compare(Model.mailHostFor("me@icloud.com"), "imap.mail.me.com")
      compare(Model.mailHostFor("me@fastmail.com"), "imap.fastmail.com")
      compare(Model.mailHostFor("me@yahoo.com"), "imap.mail.yahoo.com")
      // A company's own domain: no telling.
      compare(Model.mailHostFor("me@corp.example"), "")
      compare(Model.mailHostFor("not an address"), "")
      compare(Model.mailHostFor(undefined), "")
    }

    function test_microsoft_mailboxes_are_said_to_be_out_of_reach() {
      verify(Model.mailUnsupported("me@hotmail.com", "") !== "")
      verify(Model.mailUnsupported("me@outlook.com", "") !== "")
      verify(Model.mailUnsupported("me@corp.example", "outlook.office365.com") !== "")
      compare(Model.mailUnsupported("me@gmail.com", "imap.gmail.com"), "")
      compare(Model.mailUnsupported("", ""), "")
    }

    function test_settings_are_taken_as_they_should_be_not_as_they_are() {
      var c = Model.mailConfig({ mail: true, mailUser: " me@gmail.com ", mailHost: "IMAP.Gmail.com", mailEvery: 10,
                                 mailSenders: ["Boss@Work.example", 7, "x"] })
      compare(c.on, true)
      compare(c.boxes, [{ user: "me@gmail.com", host: "imap.gmail.com", port: 993, key: "me@gmail.com@imap.gmail.com" }])
      compare(c.every, 10)
      compare(c.important, true)
      compare(c.starred, true)
      compare(c.senders, ["boss@work.example"])

      var odd = Model.mailConfig({ mail: "yes", mailUser: "two words", mailHost: "bad host; rm", mailEvery: 0,
                                   mailPort: 99999, mailImportant: false, mailStarred: false, mailSenders: "nope" })
      compare(odd.on, false)
      compare(odd.boxes, [])
      compare(odd.every, 5)
      compare(odd.important, false)
      compare(odd.starred, false)
      compare(odd.senders, ["nope"])
      compare(Model.mailConfig(undefined).on, false)
      compare(Model.mailConfig({ mailEvery: 900 }).every, 60)
    }

    function test_senders_are_read_from_a_list_or_from_what_was_typed() {
      compare(Model.mailSenders("Boss@Work.com, @family.org;  boss@work.com\nada@example.org"),
              ["boss@work.com", "@family.org", "ada@example.org"])
      compare(Model.mailSenders('a"b@x.org, ok@x.org, ab, (x)'), ["ok@x.org"])
      compare(Model.mailSenders(""), [])
      compare(Model.mailSenders(undefined), [])
      var many = []
      for (var i = 0; i < 40; i++) many.push("p" + i + "@x.org")
      compare(Model.mailSenders(many).length, 20)
    }

    function test_the_keyring_account_is_the_address_at_its_server() {
      compare(Model.mailAccount("me@gmail.com", "imap.gmail.com"), "me@gmail.com@imap.gmail.com")
      compare(Model.mailAccount("", "imap.gmail.com"), "")
      compare(Model.mailAccount("me@gmail.com", ""), "")
    }

    // The password is not the island's to hand over.
    function test_what_is_handed_to_the_check_holds_no_password() {
      var c = Model.mailConfig({ mail: true, mailUser: "me@gmail.com", mailHost: "imap.gmail.com" })
      var asked = JSON.parse(Model.mailRequest(c, c.boxes[0]))
      compare(Object.keys(asked).sort(), ["host", "important", "port", "senders", "service", "starred", "tls", "user"])
      compare(asked.service, Model.mailService)
      compare(asked.tls, true)
    }

    function test_only_a_mailbox_on_this_machine_goes_without_tls() {
      function tls(host) {
        var c = Model.mailConfig({ mailUser: "a@b.cd", mailHost: host })
        return JSON.parse(Model.mailRequest(c, c.boxes[0])).tls
      }
      compare(tls("127.0.0.1"), false)
      compare(tls("localhost"), false)
      compare(tls("imap.gmail.com"), true)
      compare(tls("localhost.example.com"), true)
      compare(tls("127.0.0.1.example.com"), true)
    }

    function test_a_report_is_read_carefully() {
      var r = Model.parseMailResult(JSON.stringify({ state: "ok", gmail: true, unread: 5, messages: [
        { id: "7:10", from: "Ada", subject: "Numbers", time: 1700000000000, thread: "17c0ffee" },
        { id: "7:10", from: "Twice", subject: "Same id" },
        { id: "seven:ten", from: "Bad id", subject: "x" },
        { id: "7:11", from: "", subject: "", time: "soon", thread: "../../etc" },
        "not a message", null
      ] }))
      compare(r.state, "ok")
      compare(r.gmail, true)
      compare(r.unread, 5)
      compare(r.messages.length, 2)
      compare(r.messages[0], { id: "7:10", from: "Ada", subject: "Numbers", time: 1700000000000, thread: "17c0ffee" })
      compare(r.messages[1], { id: "7:11", from: "Unknown sender", subject: "(no subject)", time: 0, thread: "" })
    }

    function test_what_is_not_a_report_is_not_taken_for_one() {
      compare(Model.parseMailResult(""), null)
      compare(Model.parseMailResult("Traceback (most recent call last):"), null)
      compare(Model.parseMailResult("[1,2]"), null)
      compare(Model.parseMailResult("null"), null)
      compare(Model.parseMailResult('{"state":"surprise"}').state, "error")
      compare(Model.parseMailResult('{"state":"auth","detail":"app-password"}').detail, "app-password")
      compare(Model.parseMailResult('{"state":"auth","detail":"<b>anything else</b>"}').detail, "")
      // Messages only count in a report that worked.
      compare(Model.parseMailResult('{"state":"offline","messages":[{"id":"1:2"}]}').messages, [])
    }

    function test_what_a_sender_wrote_stays_one_plain_line() {
      var r = report([{ id: "7:1", from: "--exec rm -rf", subject: " -p  line one\nline two\t" + "x".repeat(400) }])
      compare(r.messages[0].from, "exec rm -rf")
      verify(r.messages[0].subject.indexOf("p line one line two x") === 0)
      compare(r.messages[0].subject.length, 200)
      // Invisible characters that reorder or hide text are dropped.
      var hidden = report([{ id: "7:2", from: "Eve" + String.fromCharCode(0x202e) + "moc", subject: "a" + String.fromCharCode(0x200b) + "b" }])
      compare(hidden.messages[0].from, "Eve moc")
      compare(hidden.messages[0].subject, "a b")
    }

    function test_a_subject_is_text_wherever_it_is_shown() {
      compare(Model.mailMarkup("Contract <draft> & next steps"), "Contract &lt;draft&gt; &amp; next steps")
      // What the island shows of it is what was written.
      compare(Model.plainText(Model.mailMarkup("Contract <draft> & next steps")), "Contract <draft> & next steps")
      compare(Model.plainText(Model.mailMarkup("<img src=x>")), "<img src=x>")
    }

    // Connecting a mailbox does not announce everything already in it.
    function test_the_first_look_takes_what_is_waiting_as_read() {
      var step = Model.mailStep({}, report([message(1), message(2), message(3)]), true, 4)
      compare(step.first, true)
      compare(step.announce, [])
      compare(step.more, 0)
      compare(Object.keys(step.known).sort(), ["7:1", "7:2", "7:3"])
    }

    function test_only_what_is_new_is_announced_oldest_first() {
      var known = Model.mailStep({}, report([message(1)]), true, 4).known
      var step = Model.mailStep(known, report([message(3, 30), message(1, 10), message(2, 20)]), false, 4)
      compare(step.announce.map(function(m) { return m.id }), ["7:2", "7:3"])
      compare(step.more, 0)
      compare(step.gone, [])
      // Asked again, nothing is news.
      var again = Model.mailStep(step.known, report([message(3, 30), message(1, 10), message(2, 20)]), false, 4)
      compare(again.announce, [])
    }

    function test_a_flood_is_the_newest_few_and_a_count() {
      var messages = []
      for (var i = 1; i <= 9; i++) messages.push(message(i, i * 10))
      var step = Model.mailStep({}, report(messages), false, 4)
      compare(step.announce.map(function(m) { return m.id }), ["7:6", "7:7", "7:8", "7:9"])
      compare(step.more, 5)
      compare(Object.keys(step.known).length, 9)
    }

    function test_what_is_read_elsewhere_is_gone() {
      var known = Model.mailStep({}, report([message(1), message(2)]), true, 4).known
      var step = Model.mailStep(known, report([message(2)]), false, 4)
      compare(step.gone, ["7:1"])
      compare(Object.keys(step.known), ["7:2"])
      // Unread again later (marked so by hand): that is news once more.
      var back = Model.mailStep(step.known, report([message(1), message(2)]), false, 4)
      compare(back.announce.map(function(m) { return m.id }), ["7:1"])
    }

    function test_a_cut_off_report_cannot_say_what_is_gone() {
      var known = Model.mailStep({}, report([message(1), message(2)]), true, 4).known
      var step = Model.mailStep(known, report([message(2)], { truncated: true }), false, 4)
      compare(step.gone, [])
      compare(Object.keys(step.known).sort(), ["7:1", "7:2"])
    }

    function test_what_is_remembered_has_a_limit() {
      var known = {}
      for (var i = 0; i < 600; i++) known["7:" + i] = i
      var step = Model.mailStep(known, report([message(9000, 9000)], { truncated: true }), false, 4)
      compare(Object.keys(step.known).length, 400)
      verify(step.known["7:9000"] !== undefined)
      verify(step.known["7:0"] === undefined)
    }

    function test_a_message_opens_where_its_mailbox_lives() {
      var gmail = Model.mailBox({ user: "me+x@gmail.com", host: "imap.gmail.com" })
      compare(Model.mailLink(gmail, { thread: "17c0ffee" }, true),
              "https://mail.google.com/mail/?authuser=me%2Bx%40gmail.com#inbox/17c0ffee")
      compare(Model.mailLink(gmail, { thread: "" }, true), "https://mail.google.com/mail/?authuser=me%2Bx%40gmail.com")
      compare(Model.mailLink(gmail, { thread: "javascript:alert(1)" }, true),
              "https://mail.google.com/mail/?authuser=me%2Bx%40gmail.com")
      compare(Model.mailLink(gmail, null, false), "https://mail.google.com/mail/?authuser=me%2Bx%40gmail.com")
      var icloud = Model.mailBox({ user: "me@icloud.com", host: "imap.mail.me.com" })
      compare(Model.mailLink(icloud, { thread: "" }, false), "https://www.icloud.com/mail")
      var own = Model.mailBox({ user: "me@corp.example", host: "mail.corp.example" })
      compare(Model.mailLink(own, { thread: "" }, false), "")
    }

    function test_a_notification_is_only_withdrawn_once() {
      Model.noteMail("7:1", "42")
      Model.noteMail("7:2", "0")
      Model.noteMail("7:3", "not a number")
      compare(Model.takeMailNote("7:1"), 42)
      compare(Model.takeMailNote("7:1"), 0)
      compare(Model.takeMailNote("7:2"), 0)
      compare(Model.takeMailNote("7:3"), 0)
    }

    function test_the_mailbox_is_asked_when_due_or_when_the_question_changed() {
      var now = 10000000
      Model.mailChecked("due@x", now, "A", null)
      verify(!Model.mailDue("due@x", now + 60000, 5, "A"))
      verify(Model.mailDue("due@x", now + 5 * 60000, 5, "A"))
      verify(Model.mailDue("due@x", now + 1000, 5, "B"))
      // Never more often than every two minutes, whatever is set.
      verify(!Model.mailDue("due@x", now + 60000, 0, "A"))
      verify(Model.mailDue("due@x", now + 2 * 60000, 0, "A"))
    }

    function test_the_page_says_where_things_stand() {
      var now = 1700000000000
      compare(Model.mailLine("off").text, "Off")
      verify(Model.mailLine("unset").text.indexOf("mailbox") !== -1)
      compare(Model.mailLine("waiting", { saved: false }).text, "Paste the app password, then Save")
      compare(Model.mailLine("checking").tone, "busy")
      compare(Model.mailLine("ok", { unread: 2, at: now - 3 * 60000, now: now }).text, "2 important unread · checked 3 min ago")
      compare(Model.mailLine("ok", { unread: 0, at: now - 5000, now: now }).text, "Nothing important waiting · checked just now")
      compare(Model.mailLine("ok", { unread: 1, at: 0, now: now }).text, "1 important unread")
      compare(Model.mailLine("ok", { unread: 1, at: now - 3 * 3600000, now: now }).text, "1 important unread · checked 3 h ago")
      verify(Model.mailLine("auth", { detail: "app-password" }).text.indexOf("Google") !== -1)
      verify(Model.mailLine("auth", {}).text.indexOf("app password") !== -1)
      var bad = ["auth", "offline", "nokeyring", "keyring", "config", "error", "something else"]
      for (var i = 0; i < bad.length; i++) {
        compare(Model.mailLine(bad[i], {}).tone, "bad", bad[i])
        verify(Model.mailLine(bad[i], {}).text.length > 10, bad[i])
      }
      compare(Model.mailLine("unsupported", { why: "Because." }).text, "Because.")
    }

    function test_mail_is_off_until_it_is_turned_on() {
      compare(Model.defaultSettings.mail, false)
      compare(Model.defaultSettings.mailAccounts, [])
      compare(Model.defaultSettings.mailUser, "")
      compare(Model.defaultSettings.mailHost, "")
      compare(Model.defaultSettings.mailSenders, [])
    }
  }
}
