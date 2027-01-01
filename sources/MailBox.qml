import QtQuick
import Quickshell
import Quickshell.Io
import "../IslandModel.js" as Model

// One of the mailboxes sources/Mail.qml watches: whether the keyring holds
// its password, its check, and what the check found.
//
// The password is typed into Settings once and handed straight to the
// system keyring (secret-tool). It is never written to a file, a setting
// or a command line, and the island does not keep it.
Item {
  id: box
  visible: false

  property var island: null
  // The Mail source it belongs to: the settings the mailboxes share, and
  // what is remembered of each between shells.
  property var hub: null
  // { user, host, port, key } (see Model.mailBox).
  property var account: null

  readonly property string key: account ? account.key : ""
  readonly property string label: Model.mailLabel(account)
  readonly property string request: account ? Model.mailRequest(hub.config, account) : ""
  readonly property string unsupported: account ? Model.mailUnsupported(account.user, account.host) : ""
  readonly property bool ready: hub.config.on && key !== "" && unsupported === ""

  // The last check: ok, or what stood in the way (see Model.mailLine).
  property string status: ""
  property string detail: ""
  property bool gmail: false
  property int unread: 0
  property double checkedAt: 0
  // Whether the keyring holds a password for this mailbox.
  property bool saved: false
  property bool saving: false
  property bool saveFailed: false
  readonly property bool busy: checker.running

  readonly property string phase: !hub.config.on ? "off"
    : (unsupported !== "" ? "unsupported"
    : (checker.running ? "checking" : (status || "waiting")))
  readonly property var info: ({
    phase: phase, unread: unread, at: checkedAt, now: hub.clock, detail: detail, gmail: gmail,
    saved: saved, why: unsupported
  })
  readonly property var line: Model.mailLine(phase, info)
  readonly property string brief: Model.mailBrief(phase, info)
  // Waiting on its owner: something went wrong, or there is no password.
  readonly property bool wantsCare: hub.config.on && Model.mailWantsCare(phase, info)
  // A password that is missing, or was refused, can be given on the spot.
  readonly property bool wantsPassword: unsupported === "" && (!saved || status === "auth" || status === "nopassword")

  Component.onCompleted: {
    // An island rebuilt while the shell goes on picks up where it was.
    var last = Model.mailRecall(key)
    if (last) {
      status = last.status
      detail = last.detail
      gmail = last.gmail
      unread = last.unread
      checkedAt = last.at
    }
    saved = Model.wasMailKept(key)
    if (key !== "") lookup.running = true
  }

  // ------------------------------------------------------------ keyring
  // Is there a password for this mailbox? Only answers yes or no: the
  // password itself goes nowhere.
  Process {
    id: lookup
    command: ["sh", "-c",
      'command -v secret-tool >/dev/null 2>&1 || exit 3; ' +
      'secret-tool lookup service "$1" account "$2" >/dev/null 2>&1',
      "sh", Model.mailService, box.key]
    onExited: function(code) {
      box.saved = code === 0
      Model.noteMailKept(box.key, box.saved)
      if (code === 3 && box.hub.config.on) box.status = "nokeyring"
      if (box.saved && box.ready) box.checkIfDue()
    }
  }

  // The password goes to secret-tool on its standard input, the only
  // place it is ever sent.
  Process {
    id: keeper
    property string secret: ""
    command: ["secret-tool", "store", "--label=Dynamic Island mail (" + box.label + ")",
              "service", Model.mailService, "account", box.key]
    onStarted: {
      if (stdinEnabled) {
        write(secret)
        secret = ""
        stdinEnabled = false
      }
    }
    onExited: function(code) {
      secret = ""
      box.saving = false
      box.saveFailed = code !== 0
      box.saved = code === 0
      Model.noteMailKept(box.key, box.saved)
      if (code === 0) {
        box.status = ""
        box.check()
      }
    }
  }

  function savePassword(text) {
    var secret = String(text || "").trim()
    if (secret === "" || key === "" || keeper.running) return false
    saving = true
    saveFailed = false
    keeper.secret = secret
    keeper.stdinEnabled = true
    keeper.running = true
    return true
  }

  // -------------------------------------------------------------- check
  Process {
    id: checker
    property string input: ""
    property string asked: ""
    command: ["python3", "-I", box.hub.script]
    onStarted: {
      if (stdinEnabled) {
        write(input)
        stdinEnabled = false
      }
    }
    stdout: StdioCollector {
      onStreamFinished: box.apply(text, checker.asked)
    }
  }

  // A check that never reports (no python, a hung keyring prompt).
  Timer {
    interval: 90000
    running: checker.running
    onTriggered: {
      checker.running = false
      box.status = "error"
    }
  }

  function check() {
    if (!ready || !hub.stateLoaded || checker.running) return false
    checker.input = request
    checker.asked = request
    checker.stdinEnabled = true
    checker.running = true
    return true
  }

  // On its own it does not knock again on a door that said no: a refused
  // sign-in waits for a new password or for "Check now".
  function checkIfDue() {
    if (!ready || !hub.stateLoaded || !saved || status === "auth") return
    if (Model.mailDue(key, Date.now(), hub.config.every, request)) check()
  }

  // A change to what is asked is asked about soon, not at the next turn.
  onRequestChanged: recheck.restart()
  onReadyChanged: recheck.restart()
  Timer { id: recheck; interval: 1500; onTriggered: box.checkIfDue() }

  function apply(text, asked) {
    var result = Model.parseMailResult(text)
    var now = Date.now()
    hub.clock = now
    checkedAt = now
    if (!result) {
      status = "error"
      remember(asked)
      return
    }
    status = result.state
    detail = result.detail
    if (result.state === "nopassword") {
      saved = false
      Model.noteMailKept(key, false)
    }
    if (result.state !== "ok") {
      remember(asked)
      return
    }
    gmail = result.gmail
    unread = result.unread
    // The first look at a mailbox takes what is waiting as read.
    var first = !hub.knows(key)
    var step = Model.mailStep(first ? {} : hub.knownOf(key), result, first, 4)
    hub.keepKnown(key, step.known)
    remember(asked)

    for (var i = 0; i < step.gone.length; i++)
      hub.withdraw(Model.takeMailNote(Model.mailNoteKey(key, step.gone[i])))
    if (step.first) {
      var which = hub.boxes.length > 1 ? label + ": " : ""
      if (island) island.toast({ title: "Mail connected", icon: "󰇮", color: "accent", duration: 5000,
        body: which + (result.unread > 0 ? result.unread + " important unread. New ones will show here."
                                         : "Important mail will show here as it arrives.") })
      return
    }
    announce(step.announce, step.more)
  }

  function remember(asked) {
    Model.mailChecked(key, Date.now(), asked, {
      status: status, detail: detail, gmail: gmail, unread: unread, at: checkedAt
    })
  }

  // ------------------------------------------------------ notifications
  // Sent as desktop notifications (with Omarchy's own sender, which also
  // says what a click opens), so every rule for notifications applies.
  // With several mailboxes each is its own app (see Model.mailApp).
  readonly property string sendScript:
    'app=$1; shift; ' +
    'while [ "$#" -ge 4 ]; do key=$1; from=$2; subject=$3; link=$4; shift 4; ' +
    '  if [ -n "$link" ]; then ' +
    '    id=$(omarchy-notification-send --app-name "$app" -g "󰇮" -u normal -p "$from" "$subject" --exec xdg-open "$link" 2>/dev/null); ' +
    '  else id=$(omarchy-notification-send --app-name "$app" -g "󰇮" -u normal -p "$from" "$subject" 2>/dev/null); fi; ' +
    '  printf "%s\\t%s\\n" "$key" "${id:-0}"; ' +
    'done'

  Process {
    id: sender
    stdout: SplitParser {
      onRead: function(data) {
        var parts = String(data).split("\t")
        if (parts.length === 2 && parts[0] !== "-") Model.noteMail(parts[0], parts[1])
      }
    }
  }

  function announce(messages, more) {
    if (messages.length === 0 && more <= 0) return
    var argv = ["bash", "-c", sendScript, "bash", Model.mailApp(account, hub.boxes.length)]
    if (more > 0)
      argv.push("-", "Mail", more + " more important " + (more === 1 ? "message" : "messages"),
                Model.mailLink(account, null, gmail))
    for (var i = 0; i < messages.length; i++)
      argv.push(Model.mailNoteKey(key, messages[i].id), messages[i].from, Model.mailMarkup(messages[i].subject),
                Model.mailLink(account, messages[i], gmail))
    // One at a time keeps the ids; a second batch this soon goes without.
    if (sender.running) {
      Quickshell.execDetached(argv)
      return
    }
    sender.command = argv
    sender.running = true
  }
}
