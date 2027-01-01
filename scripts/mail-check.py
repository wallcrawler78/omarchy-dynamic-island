#!/usr/bin/env python3
"""Ask a mailbox which of its unread messages are important.

Read-only: the inbox is opened with EXAMINE and headers are read with
BODY.PEEK, so nothing is marked as read and nothing is changed.

What to ask comes as one JSON object on stdin:

    {"host": "imap.gmail.com", "port": 993, "user": "me@example.com",
     "service": "omarchy-dynamic-island-mail",
     "important": true, "starred": true, "senders": ["boss@example.com"]}

The password is never given to this program: it asks the system keyring
(secret-tool) for the one saved under `service` and the account
"user@host". The answer is one JSON object on stdout:

    {"state": "ok", "gmail": true, "unread": 2, "truncated": false,
     "messages": [{"id": "7:4827", "from": "Ada", "address": "ada@x.org",
                   "subject": "Numbers", "time": 1700000000000,
                   "thread": "17c0ffee"}]}

or {"state": "nopassword" | "nokeyring" | "keyring" | "auth" | "offline" |
"config" | "error", "detail": "..."} when it could not.
"""

import email
import email.header
import email.utils
import imaplib
import json
import re
import socket
import ssl
import subprocess
import sys
import time

# The newest this many are reported; more than that is a backlog, not news.
LIMIT = 40
TIMEOUT = 20

HOST = re.compile(r"^[A-Za-z0-9]([A-Za-z0-9.-]{0,251}[A-Za-z0-9])?$")
SENDER = re.compile(r"^[A-Za-z0-9@._+-]{3,100}$")
# Control characters and the invisible ones that reorder or hide text.
UNSEEN_CHARS = re.compile("[\x00-\x1f\x7f\u200b-\u200f\u2028-\u202e\u2066-\u2069\ufeff]+")


def answer(state, **more):
    more["state"] = state
    json.dump(more, sys.stdout)
    sys.stdout.write("\n")
    sys.exit(0)


def clean(text, cap):
    """One line of plain text, no longer than cap."""
    return " ".join(UNSEEN_CHARS.sub(" ", str(text or "")).split())[:cap]


def decode(raw):
    """A header as people read it: =?UTF-8?B?...?= and friends undone."""
    try:
        return str(email.header.make_header(email.header.decode_header(raw)))
    except Exception:
        return str(raw)


def saved_password(service, account):
    try:
        found = subprocess.run(
            ["secret-tool", "lookup", "service", service, "account", account],
            capture_output=True, timeout=15)
    except FileNotFoundError:
        answer("nokeyring")
    except subprocess.TimeoutExpired:
        answer("keyring")
    if found.returncode != 0 or not found.stdout:
        answer("nopassword")
    return found.stdout.decode("utf-8", "replace").rstrip("\r\n")


def connect(host, port, tls):
    context = ssl.create_default_context()
    # Unencrypted only to this machine (a local bridge, or the tests).
    if tls is False and host in ("127.0.0.1", "localhost", "::1"):
        return imaplib.IMAP4(host, port, timeout=TIMEOUT)
    if port == 143:
        conn = imaplib.IMAP4(host, port, timeout=TIMEOUT)
        conn.starttls(ssl_context=context)
        return conn
    return imaplib.IMAP4_SSL(host, port, ssl_context=context, timeout=TIMEOUT)


def search(conn, *criteria):
    try:
        typ, data = conn.uid("SEARCH", None, *criteria)
    except imaplib.IMAP4.error:
        return []
    if typ != "OK" or not data or not data[0]:
        return []
    return [int(word) for word in data[0].split() if word.isdigit()]


def fetch_details(conn, uids, gmail):
    """uid -> {time, thread} from the attributes that need no literal."""
    details = {}
    wanted = "(INTERNALDATE X-GM-THRID)" if gmail else "(INTERNALDATE)"
    typ, data = conn.uid("FETCH", ",".join(map(str, uids)), wanted)
    if typ != "OK":
        return details
    for line in data or []:
        if not isinstance(line, bytes):
            continue
        uid = re.search(rb"\bUID (\d+)", line)
        if not uid:
            continue
        entry = {"time": 0, "thread": ""}
        when = imaplib.Internaldate2tuple(line)
        if when:
            try:
                entry["time"] = int(time.mktime(when)) * 1000
            except (OverflowError, ValueError):
                pass
        thread = re.search(rb"X-GM-THRID (\d+)", line)
        if thread:
            entry["thread"] = "%x" % int(thread.group(1))
        details[int(uid.group(1))] = entry
    return details


def fetch_headers(conn, uids):
    """uid -> (from, subject), read without marking anything as seen."""
    headers = {}
    typ, data = conn.uid("FETCH", ",".join(map(str, uids)),
                         "(BODY.PEEK[HEADER.FIELDS (FROM SUBJECT)])")
    if typ != "OK":
        return headers
    data = data or []
    for at, item in enumerate(data):
        if not isinstance(item, tuple) or len(item) < 2:
            continue
        # The UID comes before the header text or after it, as the server likes.
        uid = re.search(rb"\bUID (\d+)", item[0] or b"")
        if not uid and at + 1 < len(data) and isinstance(data[at + 1], bytes):
            uid = re.search(rb"\bUID (\d+)", data[at + 1])
        if not uid:
            continue
        # Read as UTF-8: a header may hold it unencoded (RFC 6532).
        message = email.message_from_string((item[1] or b"").decode("utf-8", "replace"))
        headers[int(uid.group(1))] = (message.get("From", ""), message.get("Subject", ""))
    return headers


def main():
    try:
        config = json.load(sys.stdin)
    except (ValueError, OSError):
        answer("config")
    if not isinstance(config, dict):
        answer("config")

    host = str(config.get("host") or "").strip().lower()
    user = str(config.get("user") or "").strip()
    service = str(config.get("service") or "omarchy-dynamic-island-mail")
    try:
        port = int(config.get("port", 993))
    except (TypeError, ValueError):
        port = 0
    if not HOST.match(host) or not (0 < port < 65536):
        answer("config")
    if not user or len(user) > 200 or UNSEEN_CHARS.search(user) or " " in user:
        answer("config")
    senders = [s.strip().lower() for s in config.get("senders") or [] if isinstance(s, str)]
    senders = [s for s in senders if SENDER.match(s)][:20]

    password = saved_password(service, user + "@" + host)

    conn = None
    try:
        try:
            conn = connect(host, port, config.get("tls", True))
        except (OSError, ssl.SSLError, imaplib.IMAP4.error):
            answer("offline")
        try:
            conn.login(user, password)
        except imaplib.IMAP4.error as refused:
            text = str(refused)
            answer("auth", detail="app-password" if "pplication-specific" in text else "")
        finally:
            password = None

        capabilities = " ".join(str(c) for c in conn.capabilities)
        try:
            typ, caps = conn.capability()
            if typ == "OK" and caps and caps[0]:
                capabilities = caps[0].decode("ascii", "replace")
        except imaplib.IMAP4.error:
            pass
        gmail = "X-GM-EXT-1" in capabilities.upper()

        typ, _ = conn.select("INBOX", readonly=True)
        if typ != "OK":
            answer("error", detail="inbox")
        validity = conn.response("UIDVALIDITY")[1]
        validity = validity[0].decode("ascii", "replace") if validity and validity[0] else "0"
        if not validity.isdigit():
            validity = "0"

        found = set()
        if config.get("important", True):
            if gmail:
                found.update(search(conn, "X-GM-RAW", '"is:important is:unread"'))
            else:
                found.update(search(conn, "UNSEEN", "KEYWORD", "$Important"))
        if config.get("starred", True):
            found.update(search(conn, "UNSEEN", "FLAGGED"))
        for sender in senders:
            found.update(search(conn, "UNSEEN", "FROM", '"%s"' % sender))

        newest = sorted(found, reverse=True)[:LIMIT]
        messages = []
        if newest:
            details = fetch_details(conn, newest, gmail)
            headers = fetch_headers(conn, newest)
            for uid in newest:
                sender, subject = headers.get(uid, ("", ""))
                name, address = email.utils.parseaddr(str(sender))
                name = clean(decode(name), 80)
                address = clean(address, 120)
                info = details.get(uid, {})
                messages.append({
                    "id": "%s:%d" % (validity, uid),
                    "from": name or address or "Unknown sender",
                    "address": address,
                    "subject": clean(decode(subject), 200) or "(no subject)",
                    "time": info.get("time", 0),
                    "thread": info.get("thread", ""),
                })
        answer("ok", gmail=gmail, unread=len(found), truncated=len(found) > LIMIT, messages=messages)
    except (socket.timeout, TimeoutError, ConnectionError, ssl.SSLError):
        answer("offline")
    except OSError:
        answer("offline")
    except imaplib.IMAP4.abort:
        answer("offline")
    except imaplib.IMAP4.error:
        answer("error", detail="imap")
    finally:
        if conn is not None:
            try:
                conn.logout()
            except Exception:
                pass


if __name__ == "__main__":
    try:
        main()
    except SystemExit:
        raise
    except Exception as problem:  # Never a traceback where JSON is expected.
        answer("error", detail=type(problem).__name__)
