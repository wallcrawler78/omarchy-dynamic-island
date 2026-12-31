import QtQuick
import Quickshell
import Quickshell.Io
import "../IslandModel.js" as Model

// Keeps this copy of the plugin current. A check asks the copy's git remote
// what is published. An install hands the work to Omarchy's own
// `omarchy plugin update` (fast-forward only, checked with `omarchy plugin
// validate`, rolled back if the new code fails that), then restarts the
// shell, which is the only way the shell reads new code.
//
// Nothing here touches the network unless asked: the button in Settings,
// `update check` over IPC, or once a day while "autoUpdate" is on. A copy
// that is not a plain install (no git checkout, or one with commits of its
// own) is left alone and says so.
Item {
  id: updates

  property var island: null

  readonly property string pluginId: island ? island.pluginId : ""
  // Where `omarchy plugin add` puts a plugin, and so where its updater looks.
  readonly property string dir: Quickshell.env("HOME") + "/.config/omarchy/plugins/" + pluginId
  readonly property string resultPath: (island ? island.stateDir : "/tmp") + "/update.json"
  readonly property string name: island && island.manifest && island.manifest.name
    ? String(island.manifest.name) : "Dynamic Island"
  readonly property string version: Model.safeVersion(island && island.manifest ? island.manifest.version : "")
  readonly property bool automatic: island ? island.setting("autoUpdate", false) === true : false

  // idle, checking, current, available, updating, updated, restart, ahead,
  // changed, offline, unmanaged, invalid or failed.
  property string phase: "idle"
  // The version on offer, being installed, or just installed.
  property string latest: ""
  readonly property bool busy: phase === "checking" || phase === "updating"
  readonly property var line: Model.updateLine(phase, { version: latest })

  // What the check in flight does with an update it finds: "" (says so),
  // "restart" (installs it and restarts the shell) or "quiet" (installs it
  // and leaves the restart to the user: the daily check, which must not
  // take the bar away under someone's hands).
  property string followUp: ""
  property double installAt: 0

  function check(then) {
    if (busy || !pluginId) return
    followUp = String(then || "")
    settle.stop()
    phase = "checking"
    checker.running = true
  }

  function restart() { Quickshell.execDetached(["omarchy-restart-shell"]) }

  // The Settings button: whatever the line offers.
  function act() {
    if (line.action === "restart") restart()
    else if (line.action === "check") check("restart")
  }

  readonly property string checkScript:
    'dir=$1; export GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh -oBatchMode=yes}"; ' +
    '[ -d "$dir/.git" ] && git -C "$dir" remote get-url origin >/dev/null 2>&1 || { echo state=unmanaged; exit 0; }; ' +
    'cd "$dir" || { echo state=unmanaged; exit 0; }; ' +
    'timeout 45 git fetch --quiet origin HEAD 2>/dev/null || { echo state=offline; exit 0; }; ' +
    'head=$(git rev-parse HEAD) && new=$(git rev-parse FETCH_HEAD) || exit 1; ' +
    'if [ "$head" = "$new" ]; then echo state=current; ' +
    'elif git merge-base --is-ancestor HEAD FETCH_HEAD; then echo state=available; ' +
    '  echo "behind=$(git rev-list --count HEAD..FETCH_HEAD)"; ' +
    '  echo "version=$(git show FETCH_HEAD:manifest.json 2>/dev/null | jq -r \'.version // empty\' 2>/dev/null | head -c 40)"; ' +
    'elif git merge-base --is-ancestor FETCH_HEAD HEAD; then echo state=ahead; ' +
    'else echo state=changed; fi'

  Process {
    id: checker
    command: ["bash", "-c", updates.checkScript, "bash", updates.dir]
    stdout: StdioCollector {
      onStreamFinished: {
        var found = Model.parseUpdateCheck(text)
        updates.latest = found.version
        if (found.state === "available" && updates.followUp !== "") { updates.install(); return }
        // The daily check keeps to itself unless there is something to say.
        updates.phase = updates.followUp === "quiet" && found.state !== "available" ? "idle" : found.state
        if (updates.phase !== "idle") settle.restart()
      }
    }
  }

  // Runs on its own, since the island is rebuilt (and the shell restarted)
  // under it. It leaves what happened in update.json: when the files
  // changed, to which version, and how far the restart got.
  readonly property string installScript:
    'id=$1; dir=$2; out=$3; mode=$4; export GIT_TERMINAL_PROMPT=0; mkdir -p "$(dirname "$out")"; ' +
    'before=$(git -C "$dir" rev-parse HEAD 2>/dev/null); ' +
    'log=$(omarchy-plugin-update "$id" --yes 2>&1); rc=$?; ' +
    'after=$(git -C "$dir" rev-parse HEAD 2>/dev/null); at=$(date +%s); ' +
    'updated=false; [ -n "$after" ] && [ "$before" != "$after" ] && updated=true; ' +
    'why=""; if [ "$rc" != 0 ]; then case "$log" in ' +
    '  *"cannot fast-forward"*) why=changed ;; *"fetch failed"*) why=offline ;; ' +
    '  *"failed validation"*) why=invalid ;; *) why=failed ;; esac; fi; ' +
    'version=$(jq -r \'.version // empty\' "$dir/manifest.json" 2>/dev/null | head -c 40); ' +
    'save() { tmp=$(mktemp "$out.XXXXXX") && jq -n --argjson updated "$updated" --arg version "$version" ' +
    '  --arg why "$why" --arg restart "$1" --argjson at "$at" ' +
    '  \'{updated: $updated, version: $version, why: $why, restart: $restart, at: $at}\' > "$tmp" ' +
    '  && mv "$tmp" "$out" || rm -f "$tmp"; }; ' +
    'if [ "$updated" != true ]; then save none; exit 0; fi; ' +
    'if [ "$mode" != restart ]; then save pending; exit 0; fi; ' +
    'save restarting; if omarchy-restart-shell >/dev/null 2>&1; then save done; else save refused; fi'

  function install() {
    phase = "updating"
    installAt = Date.now()
    Quickshell.execDetached(["bash", "-c", installScript, "bash", pluginId, dir, resultPath,
                             followUp === "quiet" ? "quiet" : "restart"])
  }

  function read(text) {
    var result = Model.parseUpdateResult(text)
    if (!result) return
    if (!result.updated) {
      // Only the island that asked is waiting on a "nothing changed".
      if (phase !== "updating" || result.at < installAt - 2000) return
      phase = result.why || "current"
      settle.restart()
      return
    }
    var next = Model.updatePhase(result, Model.loadedAt, Date.now())
    if (next === "") return
    latest = result.version
    // Still on its way to the restart: keep saying "Updating".
    if (next === "restart" && result.restart === "restarting") { phase = "updating"; return }
    phase = next
    if (next === "updated") settle.restart()
    if (!island || !Model.announceUpdate(result.at)) return
    if (next === "updated")
      island.toast({ title: name, body: "Updated" + (latest ? " to " + latest : ""), icon: "󰚰", color: "accent", duration: 5000 })
    else
      island.toast({ title: name + (latest ? " " + latest : "") + " is installed",
                     body: "Restart the shell from Settings to use it", icon: "󰚰", color: "accent", duration: 7000 })
  }

  FileView {
    id: resultFile
    path: updates.resultPath
    printErrors: false
    watchChanges: true
    onFileChanged: reload()
    onLoaded: updates.read(text())
  }

  // A file that is not there cannot be watched, and an install reports to
  // an island rebuilt since it began: make sure there is a file to watch.
  Process {
    running: true
    command: ["sh", "-c", 'mkdir -p "$(dirname "$1")" && { [ -e "$1" ] || echo "{}" > "$1"; }', "sh", updates.resultPath]
    onExited: resultFile.reload()
  }

  // Belt and braces while this island waits on its own install.
  Timer {
    interval: 1000
    repeat: true
    running: updates.phase === "updating"
    onTriggered: {
      resultFile.reload()
      // An install that never reported back: stop waiting.
      if (Date.now() - updates.installAt > 180000) { updates.phase = "failed"; settle.restart() }
    }
  }

  // What a check found steps aside after a while; a pending restart stays.
  Timer {
    id: settle
    interval: 20000
    onTriggered: if (!updates.busy && updates.phase !== "restart") updates.phase = "idle"
  }

  // "autoUpdate": a look two minutes after the shell starts and then daily,
  // at most once in twenty hours however often the island is rebuilt.
  Timer {
    interval: 120000
    repeat: true
    running: updates.automatic
    onTriggered: {
      if (updates.busy || updates.phase === "restart" || !Model.autoCheckDue(Date.now())) return
      updates.check("quiet")
    }
  }
}
