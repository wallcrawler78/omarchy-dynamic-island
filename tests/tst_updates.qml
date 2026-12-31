import QtQuick
import QtTest
import "../IslandModel.js" as Model

// Updates: reading what the check and the install report, and what the
// settings panel says for each outcome.
Item {
  width: 10
  height: 10

  TestCase {
    name: "Updates"

    function test_a_version_is_only_shown_when_it_looks_like_one() {
      compare(Model.safeVersion("1.2.0"), "1.2.0")
      compare(Model.safeVersion(" 2.0.0-beta.1 "), "2.0.0-beta.1")
      compare(Model.safeVersion(3), "3")
      compare(Model.safeVersion(""), "")
      compare(Model.safeVersion(undefined), "")
      compare(Model.safeVersion(null), "")
      compare(Model.safeVersion("<img src=x>"), "")
      compare(Model.safeVersion("1.0 && rm -rf"), "")
      compare(Model.safeVersion("1.0\n2.0"), "")
      compare(Model.safeVersion("123456789012345678901234567890123"), "")
    }

    function test_reads_what_the_check_printed() {
      var r = Model.parseUpdateCheck("state=available\nbehind=3\nversion=1.2.0\n")
      compare(r.state, "available")
      compare(r.behind, 3)
      compare(r.version, "1.2.0")
      compare(Model.parseUpdateCheck("state=current\n").state, "current")
      compare(Model.parseUpdateCheck("state=ahead").state, "ahead")
      compare(Model.parseUpdateCheck("state=changed").state, "changed")
      compare(Model.parseUpdateCheck("state=offline").state, "offline")
      compare(Model.parseUpdateCheck("state=unmanaged").state, "unmanaged")
    }

    function test_a_check_that_said_nothing_usable_failed() {
      compare(Model.parseUpdateCheck("").state, "failed")
      compare(Model.parseUpdateCheck(undefined).state, "failed")
      compare(Model.parseUpdateCheck("fatal: not a git repository").state, "failed")
      compare(Model.parseUpdateCheck("state=whatever").state, "failed")
      // A remote's manifest cannot put markup or a count into the panel.
      var r = Model.parseUpdateCheck("state=available\nbehind=-4\nversion=<b>9</b>")
      compare(r.behind, 0)
      compare(r.version, "")
    }

    function test_reads_what_an_install_left() {
      var r = Model.parseUpdateResult('{"updated":true,"version":"1.2.0","why":"","restart":"done","at":1700000000}')
      compare(r.updated, true)
      compare(r.version, "1.2.0")
      compare(r.restart, "done")
      compare(r.at, 1700000000000)
      r = Model.parseUpdateResult('{"updated":false,"version":"1.0.0","why":"changed","restart":"none","at":5}')
      compare(r.updated, false)
      compare(r.why, "changed")
      compare(r.restart, "none")
    }

    function test_a_result_that_is_not_one_is_ignored() {
      compare(Model.parseUpdateResult(""), null)
      compare(Model.parseUpdateResult("{ broken"), null)
      compare(Model.parseUpdateResult("[]"), null)
      compare(Model.parseUpdateResult('{"updated":true}'), null)
      var r = Model.parseUpdateResult('{"updated":"yes","version":"<i>","why":"because","restart":"soon","at":9}')
      compare(r.updated, false)
      compare(r.version, "")
      compare(r.why, "")
      compare(r.restart, "none")
    }

    // The shell keeps the code it has read until it restarts.
    function test_new_code_on_disk_and_old_code_running_wants_a_restart() {
      var result = { updated: true, version: "1.2.0", why: "", restart: "refused", at: 5000 }
      compare(Model.updatePhase(result, 1000, 6000), "restart")
      // However long ago that was.
      compare(Model.updatePhase(result, 1000, 5000 + 30 * 86400000), "restart")
    }

    function test_code_read_after_the_update_is_the_update() {
      var result = { updated: true, version: "1.2.0", why: "", restart: "done", at: 5000 }
      compare(Model.updatePhase(result, 9000, 10000), "updated")
      // Said for a few minutes, then nothing more to say.
      compare(Model.updatePhase(result, 9000, 5000 + 6 * 60000), "")
    }

    function test_an_install_with_nothing_newer_says_so_briefly() {
      var none = { updated: false, version: "1.0.0", why: "", restart: "none", at: 5000 }
      compare(Model.updatePhase(none, 1000, 6000), "current")
      compare(Model.updatePhase(none, 1000, 5000 + 61000), "")
      var failed = { updated: false, version: "1.0.0", why: "invalid", restart: "none", at: 5000 }
      compare(Model.updatePhase(failed, 1000, 6000), "invalid")
      compare(Model.updatePhase(null, 1000, 6000), "")
    }

    function test_every_phase_has_its_line() {
      compare(Model.updateLine("idle", {}).text, "")
      compare(Model.updateLine("idle", {}).action, "check")
      compare(Model.updateLine("checking", {}).action, "")
      compare(Model.updateLine("updating", { version: "1.2.0" }).text, "Updating to 1.2.0…")
      compare(Model.updateLine("updating", {}).text, "Updating…")
      compare(Model.updateLine("current", {}).tone, "good")
      compare(Model.updateLine("updated", { version: "1.2.0" }).text, "Updated to 1.2.0")
      compare(Model.updateLine("restart", { version: "1.2.0" }).text, "Version 1.2.0 is installed")
      compare(Model.updateLine("restart", {}).action, "restart")
      var bad = ["changed", "offline", "invalid", "failed"]
      for (var i = 0; i < bad.length; i++) {
        compare(Model.updateLine(bad[i], {}).tone, "bad")
        compare(Model.updateLine(bad[i], {}).action, "check")
        verify(Model.updateLine(bad[i], {}).text !== "")
      }
      // A copy nothing can update offers nothing to press.
      compare(Model.updateLine("unmanaged", {}).action, "")
      compare(Model.updateLine("no such phase", undefined).text, "")
    }

    function test_an_update_is_announced_once() {
      verify(Model.announceUpdate(42000))
      verify(!Model.announceUpdate(42000))
      verify(Model.announceUpdate(43000))
      verify(!Model.announceUpdate(0))
      verify(!Model.announceUpdate(undefined))
    }

    function test_the_daily_look_is_daily() {
      var t = 1000000000
      verify(Model.autoCheckDue(t))
      verify(!Model.autoCheckDue(t + 60000))
      verify(!Model.autoCheckDue(t + 19 * 3600000))
      verify(Model.autoCheckDue(t + 21 * 3600000))
    }

    function test_automatic_updates_are_a_setting_and_start_off() {
      verify(Model.isSetting("autoUpdate"))
      compare(Model.defaultSettings.autoUpdate, false)
    }
  }
}
