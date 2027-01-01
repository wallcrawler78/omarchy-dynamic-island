#!/usr/bin/env python3
"""scripts/mail-check.py against a mail server made up for the occasion.

Run with: python3 -I tests/test_mail_check.py

The server speaks just enough IMAP, on this machine only, and records what
it was asked, so the tests can also say what the script must never do
(open the inbox for writing, mark anything as read).
"""

import json
import os
import socketserver
import stat
import subprocess
import sys
import tempfile
import threading
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(os.path.dirname(HERE), "scripts", "mail-check.py")
SECRET = "correct horse"


class Mailbox:
    """What the made-up server holds and how it behaves."""

    def __init__(self, gmail=True):
        self.gmail = gmail
        self.validity = 7
        # uid -> message
        self.messages = {}
        self.asked = []

    def add(self, uid, sender, subject, important=False, starred=False, seen=False,
            thread=0, date="17-Jul-2026 02:44:25 -0700"):
        self.messages[uid] = dict(sender=sender, subject=subject, important=important,
                                  starred=starred, seen=seen, thread=thread, date=date)


class Handler(socketserver.StreamRequestHandler):
    def send(self, text):
        self.wfile.write(text.encode("utf-8") + b"\r\n")

    def handle(self):
        box = self.server.mailbox
        caps = "IMAP4rev1 UIDPLUS" + (" X-GM-EXT-1" if box.gmail else "")
        self.send("* OK made-up server ready")
        while True:
            line = self.rfile.readline()
            if not line:
                return
            line = line.decode("utf-8", "replace").rstrip("\r\n")
            tag, _, rest = line.partition(" ")
            verb = rest.upper()
            box.asked.append(rest if not verb.startswith("LOGIN") else "LOGIN ...")
            if verb.startswith("CAPABILITY"):
                self.send("* CAPABILITY " + caps)
                self.send(tag + " OK done")
            elif verb.startswith("LOGIN"):
                if rest.endswith('"' + SECRET + '"') or rest.endswith(" " + SECRET):
                    self.send(tag + " OK welcome")
                elif box.gmail and "usual" in rest:
                    self.send(tag + " NO [ALERT] Application-specific password required (Failure)")
                else:
                    self.send(tag + " NO [AUTHENTICATIONFAILED] Invalid credentials (Failure)")
            elif verb.startswith("EXAMINE") or verb.startswith("SELECT"):
                self.send("* %d EXISTS" % len(box.messages))
                self.send("* OK [UIDVALIDITY %d] UIDs valid" % box.validity)
                self.send(tag + " OK [READ-ONLY] done")
            elif verb.startswith("UID SEARCH"):
                what = rest[len("UID SEARCH"):].strip()
                hits = []
                for uid, m in sorted(box.messages.items()):
                    if m["seen"]:
                        continue
                    if "X-GM-RAW" in what and m["important"]:
                        hits.append(uid)
                    elif "KEYWORD $Important" in what and m["important"]:
                        hits.append(uid)
                    elif "FLAGGED" in what and m["starred"]:
                        hits.append(uid)
                    elif "FROM " in what and what.split('FROM "')[-1].rstrip('"') in m["sender"].lower():
                        hits.append(uid)
                self.send("* SEARCH " + " ".join(map(str, hits)))
                self.send(tag + " OK done")
            elif verb.startswith("UID FETCH"):
                parts = rest.split(" ", 3)
                uids = [int(u) for u in parts[2].split(",")]
                for n, uid in enumerate(uids, 1):
                    m = box.messages[uid]
                    if "BODY.PEEK[HEADER.FIELDS" in parts[3]:
                        head = ("From: %s\r\nSubject: %s\r\n\r\n" % (m["sender"], m["subject"])).encode("utf-8")
                        # Odd ones say the UID after the header text, as some servers do.
                        if uid % 2:
                            self.wfile.write(b"* %d FETCH (BODY[HEADER.FIELDS (FROM SUBJECT)] {%d}\r\n" % (n, len(head)))
                            self.wfile.write(head + b" UID %d)\r\n" % uid)
                        else:
                            self.wfile.write(b"* %d FETCH (UID %d BODY[HEADER.FIELDS (FROM SUBJECT)] {%d}\r\n" % (n, uid, len(head)))
                            self.wfile.write(head + b")\r\n")
                    else:
                        thread = " X-GM-THRID %d" % m["thread"] if box.gmail else ""
                        self.send('* %d FETCH (UID %d INTERNALDATE "%s"%s)' % (n, uid, m["date"], thread))
                self.send(tag + " OK done")
            elif verb.startswith("LOGOUT"):
                self.send("* BYE")
                self.send(tag + " OK done")
                return
            else:
                self.send(tag + " BAD what")


class Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


class MailCheck(unittest.TestCase):
    def setUp(self):
        self.box = Mailbox()
        self.server = Server(("127.0.0.1", 0), Handler)
        self.server.mailbox = self.box
        self.port = self.server.server_address[1]
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        # A keyring of one: a stand-in secret-tool that knows one password.
        self.bin = tempfile.mkdtemp()
        self.keyring(SECRET)

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()

    def keyring(self, password):
        tool = os.path.join(self.bin, "secret-tool")
        with open(tool, "w") as f:
            if password is None:
                f.write("#!/bin/sh\nexit 1\n")
            else:
                f.write("#!/bin/sh\n[ \"$1\" = lookup ] && printf '%s\\n' '" + password + "'\n")
        os.chmod(tool, stat.S_IRWXU)

    def ask(self, **config):
        config.setdefault("host", "127.0.0.1")
        config.setdefault("port", self.port)
        config.setdefault("user", "me@example.com")
        config.setdefault("tls", False)
        env = dict(os.environ, PATH=self.bin + os.pathsep + os.environ.get("PATH", ""))
        done = subprocess.run([sys.executable, "-I", SCRIPT], input=json.dumps(config).encode(),
                              capture_output=True, env=env, timeout=60)
        self.assertEqual(done.returncode, 0, done.stderr.decode())
        self.assertEqual(done.stderr, b"")
        return json.loads(done.stdout)

    def test_gmail_important_and_unread(self):
        self.box.add(10, "Ada Lovelace <ada@example.org>", "Numbers", important=True, thread=0x17c0ffee)
        self.box.add(11, "news@example.com", "Weekly digest")
        self.box.add(12, "Old <old@example.org>", "Already read", important=True, seen=True)
        got = self.ask()
        self.assertEqual(got["state"], "ok")
        self.assertTrue(got["gmail"])
        self.assertEqual(got["unread"], 1)
        self.assertEqual(len(got["messages"]), 1)
        m = got["messages"][0]
        self.assertEqual((m["id"], m["from"], m["address"], m["subject"], m["thread"]),
                         ("7:10", "Ada Lovelace", "ada@example.org", "Numbers", "17c0ffee"))
        self.assertGreater(m["time"], 1_700_000_000_000)

    def test_nothing_is_opened_for_writing_or_marked_read(self):
        self.box.add(10, "a@example.org", "One", important=True)
        self.box.add(11, "b@example.org", "Two", starred=True)
        self.ask()
        asked = " | ".join(self.box.asked).upper()
        self.assertIn("EXAMINE", asked)
        self.assertNotIn("SELECT", asked)
        self.assertNotIn("STORE", asked)
        self.assertIn("BODY.PEEK[", asked)
        self.assertNotIn(" BODY[", asked)
        self.assertNotIn("RFC822", asked)

    def test_starred_and_senders_are_added_and_not_counted_twice(self):
        self.box.add(20, "Boss <boss@work.example>", "Today", starred=True, important=True)
        self.box.add(21, "Boss <boss@work.example>", "Tomorrow")
        self.box.add(22, "Someone <else@example.org>", "Hello")
        got = self.ask(senders=["boss@work.example"])
        self.assertEqual(sorted(m["id"] for m in got["messages"]), ["7:20", "7:21"])
        self.assertEqual(got["unread"], 2)
        only = self.ask(important=False, starred=False)
        self.assertEqual(only["messages"], [])

    def test_another_server_uses_flags_and_the_important_keyword(self):
        self.box.gmail = False
        self.box.add(30, "a@example.org", "Flagged", starred=True)
        self.box.add(31, "b@example.org", "Keyword", important=True)
        self.box.add(32, "c@example.org", "Neither")
        got = self.ask()
        self.assertFalse(got["gmail"])
        self.assertEqual(sorted(m["subject"] for m in got["messages"]), ["Flagged", "Keyword"])
        self.assertEqual(got["messages"][0]["thread"], "")
        self.assertNotIn("X-GM", " ".join(self.box.asked))

    def test_encoded_headers_are_read_as_people_read_them(self):
        self.box.add(40, "=?UTF-8?B?QW5kcsOpIEzDs3Bleg==?= <andre@example.org>",
                     "=?UTF-8?Q?Caf=C3=A9_at_=E2=82=AC5?=", important=True)
        self.box.add(41, "plain@example.org", "", important=True)
        got = {m["id"]: m for m in self.ask()["messages"]}
        self.assertEqual(got["7:40"]["from"], "André López")
        self.assertEqual(got["7:40"]["subject"], "Café at €5")
        self.assertEqual(got["7:41"]["from"], "plain@example.org")
        self.assertEqual(got["7:41"]["subject"], "(no subject)")

    def test_what_a_sender_writes_stays_one_plain_line(self):
        self.box.add(50, "\"Evil\u202e\" <evil@example.org>", "Hi\tthere \u200b" + "x" * 500, important=True)
        m = self.ask()["messages"][0]
        self.assertEqual(m["from"], "Evil")
        self.assertTrue(m["subject"].startswith("Hi there x"))
        self.assertLessEqual(len(m["subject"]), 200)

    def test_only_the_newest_are_reported(self):
        for uid in range(100, 160):
            self.box.add(uid, "a@example.org", "Message %d" % uid, important=True)
        got = self.ask()
        self.assertEqual(got["unread"], 60)
        self.assertTrue(got["truncated"])
        self.assertEqual(len(got["messages"]), 40)
        self.assertEqual(got["messages"][0]["id"], "7:159")

    def test_a_refused_sign_in(self):
        self.keyring("wrong")
        self.assertEqual(self.ask(), {"state": "auth", "detail": ""})
        self.keyring("my usual password")
        self.assertEqual(self.ask(), {"state": "auth", "detail": "app-password"})

    def test_no_saved_password_asks_nothing_of_the_server(self):
        self.keyring(None)
        self.assertEqual(self.ask()["state"], "nopassword")
        self.assertEqual(self.box.asked, [])

    def test_the_password_is_not_in_what_comes_back(self):
        self.box.add(10, "a@example.org", "One", important=True)
        self.assertNotIn(SECRET, json.dumps(self.ask()))

    def test_a_server_that_is_not_there(self):
        self.server.shutdown()
        self.server.server_close()
        self.assertEqual(self.ask()["state"], "offline")
        self.server = Server(("127.0.0.1", 0), Handler)
        self.server.mailbox = self.box
        threading.Thread(target=self.server.serve_forever, daemon=True).start()

    def test_what_is_asked_has_to_make_sense(self):
        self.assertEqual(self.ask(host="bad host; rm -rf")["state"], "config")
        self.assertEqual(self.ask(user="")["state"], "config")
        self.assertEqual(self.ask(user="two words")["state"], "config")
        self.assertEqual(self.ask(port=0)["state"], "config")
        self.assertEqual(self.box.asked, [])

    def test_a_sender_cannot_smuggle_in_a_command(self):
        self.box.add(10, "a@example.org", "One")
        got = self.ask(important=False, starred=False,
                       senders=['x" UNSEEN', "a@example.org\r\nA1 STORE 1 +FLAGS \\Seen", 42, "a@example.org"])
        self.assertEqual([m["id"] for m in got["messages"]], ["7:10"])
        asked = " | ".join(self.box.asked)
        self.assertNotIn("STORE", asked)
        self.assertEqual(asked.count("UID SEARCH"), 1)

    def test_plain_connections_are_for_this_machine_only(self):
        # The same server at an address that is not this machine's usual one:
        # it is spoken to over TLS, which it does not do, so no sign-in is sent.
        other = Server(("127.0.0.2", 0), Handler)
        other.mailbox = Mailbox()
        threading.Thread(target=other.serve_forever, daemon=True).start()
        try:
            got = self.ask(host="127.0.0.2", port=other.server_address[1], tls=False)
            self.assertEqual(got["state"], "offline")
            self.assertFalse([a for a in other.mailbox.asked if "LOGIN" in a.upper()])
        finally:
            other.shutdown()
            other.server_close()


if __name__ == "__main__":
    unittest.main(verbosity=1)
