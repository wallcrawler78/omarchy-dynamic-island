import QtQuick
import Quickshell
import Quickshell.Io
import "../IslandModel.js" as Model

// Important mail as notifications. Every few minutes each mailbox is asked
// (read-only, over IMAP, by scripts/mail-check.py) which unread messages
// are important: marked so by the provider, starred, or from the senders
// listed in Settings. Each new one becomes an ordinary desktop notification
// from "Mail", so Do Not Disturb, modes, muting and the inbox treat it like
// any other; one read elsewhere is withdrawn again.
//
// There can be several mailboxes (work, personal): each is a MailBox with
// its own password in the keyring, its own check and its own line in
// Settings. This is what they share, and the sum of them.
Item {
  id: mail
  visible: false

  property var island: null

  readonly property var config: Model.mailConfig({
    mail: island.setting("mail", false),
    mailAccounts: island.setting("mailAccounts", null),
    // Where a single mailbox was kept before there could be several.
    mailUser: island.setting("mailUser", ""),
    mailHost: island.setting("mailHost", ""),
    mailPort: island.setting("mailPort", 993),
    mailEvery: island.setting("mailEvery", 5),
    mailImportant: island.setting("mailImportant", true),
    mailStarred: island.setting("mailStarred", true),
    mailSenders: island.setting("mailSenders", [])
  })
  // The list itself. The settings are read again at every change to any
  // of them; this only changes when a mailbox is added or removed, so a
  // slider being dragged does not start every mailbox over.
  readonly property string boxesText: JSON.stringify(config.boxes)
  readonly property var boxes: JSON.parse(boxesText)
  readonly property string script: island.updates.dir + "/scripts/mail-check.py"
  readonly property string statePath: island.stateDir + "/mail.json"

  // One MailBox for each, in the order of the list.
  property var rows: []
  Instantiator {
    model: mail.boxes
    delegate: MailBox {
      island: mail.island
      hub: mail
      account: modelData
    }
    onObjectAdded: function(index, object) {
      var list = mail.rows.slice()
      list.splice(index, 0, object)
      mail.rows = list
    }
    onObjectRemoved: function(index, object) {
      mail.rows = mail.rows.filter(function(row) { return row !== object })
    }
  }

  // Re-read every half minute so "checked 3 min ago" stays true.
  property double clock: Date.now()
  readonly property var summary: {
    var list = []
    for (var i = 0; i < rows.length; i++) list.push(rows[i].info)
    return Model.mailSummary(config.on, list, clock)
  }
  // off, unset, waiting, checking, ok, partial, or what is in the way.
  readonly property string phase: summary.phase
  readonly property int unread: summary.unread
  readonly property var line: ({ text: summary.text, tone: summary.tone })
  readonly property bool ready: config.on && rows.some(function(row) { return row.ready })
  readonly property bool busy: rows.some(function(row) { return row.busy })
  // Every mailbox has its password.
  readonly property bool saved: rows.length > 0 && rows.every(function(row) { return row.saved })

  // ---------------------------------------------------- what is remembered
  // Which messages each mailbox has already accounted for: { key: { id: time } }.
  property var known: ({})
  property bool stateLoaded: false

  FileView {
    id: stateFile
    path: mail.statePath
    printErrors: false
    onLoaded: {
      mail.known = Model.mailKnown(text())
      mail.stateLoaded = true
    }
    onLoadFailed: mail.stateLoaded = true
  }

  function knows(key) { return Object.prototype.hasOwnProperty.call(known, key) }
  function knownOf(key) { return knows(key) ? known[key] : ({}) }
  function keepKnown(key, value) {
    var next = {}
    for (var k in known) next[k] = known[k]
    next[key] = value
    known = next
    stateFile.setText(Model.mailKnownText(known, boxes))
  }

  onStateLoadedChanged: checkAllDue()
  function checkAllDue() {
    for (var i = 0; i < rows.length; i++) rows[i].checkIfDue()
  }

  Timer {
    interval: 30000
    repeat: true
    running: mail.config.on
    onTriggered: {
      mail.clock = Date.now()
      mail.checkAllDue()
    }
  }

  // "Check now": every mailbox that can be asked.
  function check() {
    var any = false
    for (var i = 0; i < rows.length; i++) if (rows[i].check()) any = true
    return any
  }

  // ------------------------------------------------------ adding, removing
  property bool adding: false
  // What was wrong with the last try to add one, for the form to say.
  property string addProblem: ""
  // One was added: the form can be emptied.
  signal kept(string key)

  // The new mailbox's password goes to the keyring first (on secret-tool's
  // standard input, the only place it is ever sent), and the mailbox joins
  // the list once it is there.
  Process {
    id: adder
    property string secret: ""
    property var pending: null
    command: ["sh", "-c",
      'command -v secret-tool >/dev/null 2>&1 || exit 3; ' +
      'exec secret-tool store "--label=$1" service "$2" account "$3"',
      "sh", "Dynamic Island mail (" + Model.mailLabel(pending) + ")", Model.mailService, pending ? pending.key : ""]
    onStarted: {
      if (stdinEnabled) {
        write(secret)
        secret = ""
        stdinEnabled = false
      }
    }
    onExited: function(code) {
      secret = ""
      mail.adding = false
      var box = pending
      pending = null
      if (code === 0 && box) {
        Model.noteMailKept(box.key, true)
        mail.keep(box)
      } else {
        mail.addProblem = code === 3 ? Model.mailLine("nokeyring").text
                                     : "The keyring did not take the password. Is it unlocked?"
      }
    }
  }

  // Adds a mailbox from what was typed. Answers "" when it is on its way,
  // or what is wrong with it. Without a password it is added as it is, and
  // asks for one in its own row (unless the keyring already has it).
  function add(address, server, secret) {
    if (adding) return "One is being added"
    var entry = Model.mailEntry(address, server, boxes)
    addProblem = entry.why
    if (!entry.box) return entry.why || "Nothing to add"
    var password = String(secret || "").trim()
    if (password === "") {
      keep(entry.box)
      return ""
    }
    adding = true
    adder.pending = entry.box
    adder.secret = password
    adder.stdinEnabled = true
    adder.running = true
    return ""
  }

  function keep(box) {
    saveBoxes(boxes.concat([box]))
    // Adding a mailbox is asking for its mail.
    if (!config.on) island.changeSetting("mail", true)
    kept(box.key)
  }

  // The list as the settings keep it. The one mailbox of before there was
  // a list is in it by now, so where it used to be kept is emptied: an
  // empty list then means no mailbox, not that one again.
  function saveBoxes(list) {
    island.changeSetting("mailAccounts", Model.mailBoxesSaved(list))
    if (String(island.setting("mailUser", "")) !== "") island.changeSetting("mailUser", "")
    if (String(island.setting("mailHost", "")) !== "") island.changeSetting("mailHost", "")
  }

  // Takes a mailbox off the list, by its key, its address or its label,
  // and with it its password, what was remembered of it and the
  // notifications still out for it.
  function remove(which) {
    var name = String(which || "").trim()
    var gone = null
    for (var i = 0; i < boxes.length && !gone; i++)
      if (boxes[i].key === name || boxes[i].user === name || Model.mailLabel(boxes[i]) === name) gone = boxes[i]
    if (!gone) return false
    var rest = boxes.filter(function(box) { return box.key !== gone.key })
    saveBoxes(rest)
    Quickshell.execDetached(["secret-tool", "clear", "service", Model.mailService, "account", gone.key])
    var notes = Model.takeMailNotes(gone.key)
    for (var j = 0; j < notes.length; j++) withdraw(notes[j])
    Model.mailForgotten(gone.key)
    if (knows(gone.key)) {
      var next = {}
      for (var k in known) if (k !== gone.key) next[k] = known[k]
      known = next
      stateFile.setText(Model.mailKnownText(known, rest))
    }
    return true
  }

  // Read, archived or unstarred somewhere else: take its notification back.
  function withdraw(notification) {
    if (!(notification > 0)) return
    Quickshell.execDetached(["busctl", "--user", "--timeout=2s", "call", "org.freedesktop.Notifications",
      "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "CloseNotification", "u",
      String(notification)])
  }
}
