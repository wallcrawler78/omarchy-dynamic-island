import QtQuick
import Quickshell
import Quickshell.Io
import "../IslandModel.js" as Model

// Important mail as notifications. Every few minutes the mailbox is asked
// (read-only, over IMAP, by scripts/mail-check.py) which unread messages
// are important: marked so by the provider, starred, or from the senders
// listed in Settings. Each new one becomes an ordinary desktop notification
// from "Mail", so Do Not Disturb, modes, muting and the inbox treat it like
// any other; one read elsewhere is withdrawn again.
//
// The password is typed into Settings once and handed straight to the
// system keyring (secret-tool). It is never written to a file, a setting
// or a command line, and the island does not keep it.
Item {
  id: mail
  visible: false

  property var island: null

  readonly property var config: Model.mailConfig({
    mail: island.setting("mail", false),
    mailUser: island.setting("mailUser", ""),
    mailHost: island.setting("mailHost", ""),
    mailPort: island.setting("mailPort", 993),
    mailEvery: island.setting("mailEvery", 5),
    mailImportant: island.setting("mailImportant", true),
    mailStarred: island.setting("mailStarred", true),
    mailSenders: island.setting("mailSenders", [])
  })
  readonly property string account: Model.mailAccount(config.user, config.host)
  readonly property string request: Model.mailRequest(config)
  readonly property string unsupported: Model.mailUnsupported(config.user, config.host)
  readonly property bool ready: config.on && account !== "" && unsupported === ""
  readonly property string script: island.updates.dir + "/scripts/mail-check.py"
  readonly property string statePath: island.stateDir + "/mail.json"

  // The last check: ok, or what stood in the way (see Model.mailLine).
  property string status: ""
  property string detail: ""
  property bool gmail: false
  property int unread: 0
  property double checkedAt: 0
  // Whether the keyring holds a password for this account.
  property bool saved: false
  property bool saving: false
  property bool saveFailed: false
  readonly property bool busy: checker.running

  readonly property string phase: !config.on ? "off"
    : (account === "" ? "unset"
    : (unsupported !== "" ? "unsupported"
    : (checker.running ? "checking" : (status || "waiting"))))
  // Re-read every half minute so "checked 3 min ago" stays true.
  property double clock: Date.now()
  readonly property var line: Model.mailLine(phase, {
    unread: unread, at: checkedAt, now: clock, detail: detail, gmail: gmail, saved: saved, why: unsupported
  })

  // Which messages are already accounted for, per mailbox: { id: time }.
  property var known: ({})
  property string knownAccount: ""
  property bool stateLoaded: false

  FileView {
    id: stateFile
    path: mail.statePath
    printErrors: false
    onLoaded: {
      try {
        var data = JSON.parse(text() || "{}")
        if (data && typeof data.known === "object" && data.known && typeof data.account === "string") {
          mail.known = data.known
          mail.knownAccount = data.account
        }
      } catch (e) {}
      mail.stateLoaded = true
    }
    onLoadFailed: mail.stateLoaded = true
  }

  function saveState() {
    stateFile.setText(JSON.stringify({ account: knownAccount, known: known }) + "\n")
  }

  Component.onCompleted: {
    // An island rebuilt while the shell goes on picks up where it was.
    var last = Model.mailLast
    if (last && last.account === account) {
      status = last.status
      detail = last.detail
      gmail = last.gmail
      unread = last.unread
      checkedAt = last.at
    }
    probe.restart()
  }

  // ------------------------------------------------------------ keyring
  onAccountChanged: { saved = false; saveFailed = false; probe.restart() }

  // Is there a password for this account? Asked a moment after the account
  // settles, and only answers yes or no: the password itself goes nowhere.
  Timer {
    id: probe
    interval: 500
    onTriggered: if (mail.account !== "" && !lookup.running) lookup.running = true
  }

  Process {
    id: lookup
    command: ["sh", "-c",
      'command -v secret-tool >/dev/null 2>&1 || exit 3; ' +
      'secret-tool lookup service "$1" account "$2" >/dev/null 2>&1',
      "sh", Model.mailService, mail.account]
    onExited: function(code) {
      mail.saved = code === 0
      if (code === 3 && mail.config.on) mail.status = "nokeyring"
      if (mail.saved && mail.ready) mail.checkIfDue()
    }
  }

  // The password goes to secret-tool on its standard input, the only
  // place it is ever sent.
  Process {
    id: keeper
    property string secret: ""
    command: ["secret-tool", "store", "--label=Dynamic Island mail (" + mail.config.user + ")",
              "service", Model.mailService, "account", mail.account]
    onStarted: {
      if (stdinEnabled) {
        write(secret)
        secret = ""
        stdinEnabled = false
      }
    }
    onExited: function(code) {
      secret = ""
      mail.saving = false
      mail.saveFailed = code !== 0
      mail.saved = code === 0
      if (code === 0) {
        mail.status = ""
        mail.check()
      }
    }
  }

  function savePassword(text) {
    var secret = String(text || "").trim()
    if (secret === "" || account === "" || keeper.running) return false
    saving = true
    saveFailed = false
    keeper.secret = secret
    keeper.stdinEnabled = true
    keeper.running = true
    return true
  }

  Process {
    id: forgetter
    command: ["secret-tool", "clear", "service", Model.mailService, "account", mail.account]
    onExited: {
      mail.saved = false
      mail.status = ""
      mail.unread = 0
      probe.restart()
    }
  }

  function forgetPassword() {
    if (account !== "" && !forgetter.running) forgetter.running = true
  }

  // -------------------------------------------------------------- check
  Process {
    id: checker
    property string input: ""
    property string asked: ""
    property string askedAccount: ""
    command: ["python3", "-I", mail.script]
    onStarted: {
      if (stdinEnabled) {
        write(input)
        stdinEnabled = false
      }
    }
    stdout: StdioCollector {
      onStreamFinished: mail.apply(text, checker.asked, checker.askedAccount)
    }
  }

  // A check that never reports (no python, a hung keyring prompt).
  Timer {
    interval: 90000
    running: checker.running
    onTriggered: {
      checker.running = false
      mail.status = "error"
    }
  }

  function check() {
    if (!ready || !stateLoaded || checker.running) return false
    checker.input = request
    checker.asked = request
    checker.askedAccount = account
    checker.stdinEnabled = true
    checker.running = true
    return true
  }

  // On its own it does not knock again on a door that said no: a refused
  // sign-in waits for a new password or for "Check now".
  function checkIfDue() {
    if (!ready || !stateLoaded || !saved || status === "auth") return
    if (Model.mailDue(Date.now(), config.every, request)) check()
  }

  Timer {
    interval: 30000
    repeat: true
    running: mail.config.on
    onTriggered: {
      mail.clock = Date.now()
      mail.checkIfDue()
    }
  }

  onStateLoadedChanged: checkIfDue()
  // A change to what is asked is asked about soon, not at the next turn.
  onRequestChanged: recheck.restart()
  onReadyChanged: recheck.restart()
  Timer { id: recheck; interval: 1500; onTriggered: mail.checkIfDue() }

  function apply(text, asked, askedAccount) {
    var result = Model.parseMailResult(text)
    var now = Date.now()
    clock = now
    checkedAt = now
    // Settings changed while it was away: this answers another question.
    if (askedAccount !== account) return
    if (!result) {
      status = "error"
      remember(asked)
      return
    }
    status = result.state
    detail = result.detail
    if (result.state === "nopassword") saved = false
    if (result.state !== "ok") {
      remember(asked)
      return
    }
    gmail = result.gmail
    unread = result.unread
    var first = knownAccount !== account
    var step = Model.mailStep(first ? {} : known, result, first, 4)
    known = step.known
    knownAccount = account
    saveState()
    remember(asked)

    for (var i = 0; i < step.gone.length; i++) withdraw(Model.takeMailNote(step.gone[i]))
    if (step.first) {
      if (island) island.toast({ title: "Mail connected", icon: "󰇮", color: "accent", duration: 5000,
        body: result.unread > 0 ? result.unread + " important unread. New ones will show here."
                                : "Important mail will show here as it arrives." })
      return
    }
    announce(step.announce, step.more)
  }

  function remember(asked) {
    Model.mailChecked(Date.now(), asked, {
      account: account, status: status, detail: detail, gmail: gmail, unread: unread, at: checkedAt
    })
  }

  // ------------------------------------------------------ notifications
  // Sent as desktop notifications (with Omarchy's own sender, which also
  // says what a click opens), so every rule for notifications applies.
  readonly property string sendScript:
    'while [ "$#" -ge 4 ]; do key=$1; from=$2; subject=$3; link=$4; shift 4; ' +
    '  if [ -n "$link" ]; then ' +
    '    id=$(omarchy-notification-send --app-name Mail -g "󰇮" -u normal -p "$from" "$subject" --exec xdg-open "$link" 2>/dev/null); ' +
    '  else id=$(omarchy-notification-send --app-name Mail -g "󰇮" -u normal -p "$from" "$subject" 2>/dev/null); fi; ' +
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
    var argv = ["bash", "-c", sendScript, "bash"]
    if (more > 0)
      argv.push("-", "Mail", more + " more important " + (more === 1 ? "message" : "messages"),
                Model.mailLink(config, null, gmail))
    for (var i = 0; i < messages.length; i++)
      argv.push(messages[i].id, messages[i].from, Model.mailMarkup(messages[i].subject),
                Model.mailLink(config, messages[i], gmail))
    // One at a time keeps the ids; a second batch this soon goes without.
    if (sender.running) {
      Quickshell.execDetached(argv)
      return
    }
    sender.command = argv
    sender.running = true
  }

  // Read, archived or unstarred somewhere else: take its notification back.
  function withdraw(notification) {
    if (!(notification > 0)) return
    Quickshell.execDetached(["busctl", "--user", "--timeout=2s", "call", "org.freedesktop.Notifications",
      "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "CloseNotification", "u",
      String(notification)])
  }
}
