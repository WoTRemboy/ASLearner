"""Cooperative reservations and handoffs for ASLearner teams in one Git clone."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import sqlite3
import subprocess
import sys
import unicodedata
import uuid
from contextlib import closing


class Conflict(ValueError):
    """Work must be reconciled before this operation can proceed."""


def checkout():
    def git(flag):
        output = subprocess.check_output(["git", "rev-parse", flag], text=True)
        return Path(output.strip()).resolve()

    root, common = git("--show-toplevel"), git("--git-common-dir")
    if common.name != ".git":
        raise Conflict("Use the orchestrator for a nonstandard Git layout")
    state = common.parent / ".aslearner-team"
    if state.is_symlink() or (state / "team.sqlite3").is_symlink():
        raise Conflict("Refusing a redirected coordination store")
    return root, state / "team.sqlite3"


def canonical(item, root):
    kind, _, path = item.partition(":")
    path = unicodedata.normalize("NFC", path).casefold().rstrip("/")
    if not path or any(p in ("", ".", "..") for p in path.split("/")):
        raise ValueError("Use a nonempty relative resource path")
    if kind == "git":
        if any(c in path for c in "*?[]\\") or path.split("/")[0] in (".git", ".aslearner-team"):
            raise ValueError("Reserve literal repository paths")
        original = root / item.partition(":")[2]
        if original.resolve() != original:
            raise ValueError("Use the real Git path without symlinks")
    elif kind == "notion":
        path = uuid.UUID(path).hex
    elif kind == "jira":
        if not re.fullmatch(r"kan-[1-9][0-9]*", path):
            raise ValueError("Use a KAN issue key")
    elif kind in ("figma", "contract"):
        if not re.fullmatch(r"[a-z0-9][a-z0-9_/-]*", path):
            raise ValueError("Use agreed slash-separated resource names")
    else:
        raise ValueError("Choose git, figma, contract, jira or notion")
    return kind + ":" + path


def overlaps(a, b):
    return (a + "/").startswith(b + "/") or (b + "/").startswith(a + "/")


def run(db, root, args):
    # A rejected first write rolls back both tables. Readers must leave that file untouched.
    if args.action in ("list", "inbox") and not db.execute("SELECT 1 FROM sqlite_master LIMIT 1").fetchone():
        return []
    if args.action == "list":
        held = db.execute("SELECT resource, owner, ticket FROM reservations ORDER BY resource")
        return [{"resource": path, "owner": owner, "ticket": key} for path, owner, key in held]
    if args.action == "inbox":
        rows = db.execute("""SELECT sender, topic, revision, note, accepted FROM messages
                             WHERE recipient=? ORDER BY sender, topic""", (args.recipient,))
        return [dict(sender=s, topic=t, revision=r, note=n, accepted=bool(a)) for s, t, r, n, a in rows]

    # The check and the entire write set share a single transaction across processes.
    with db:
        db.execute("BEGIN IMMEDIATE")
        db.execute("""CREATE TABLE IF NOT EXISTS reservations (
            resource TEXT PRIMARY KEY, owner TEXT, ticket TEXT)""")
        db.execute("""CREATE TABLE IF NOT EXISTS messages (
            sender TEXT, recipient TEXT, topic TEXT, revision INTEGER, note TEXT,
            accepted INTEGER, PRIMARY KEY(sender, recipient, topic))""")
        if args.action == "claim":
            held = db.execute("SELECT resource, owner FROM reservations").fetchall()
            resources = {canonical(item, root) for item in args.resources}
            if any(item.startswith("git:") for item in resources):
                resources.add("checkout:" + hashlib.sha256(str(root).encode()).hexdigest()[:16])
            for path, owner in held:
                if any(overlaps(path, item) for item in resources):
                    raise Conflict(f"{path} reserved by {owner}")
            ticket = uuid.uuid4().hex
            db.executemany("INSERT INTO reservations VALUES (?, ?, ?)",
                           [(item, args.owner, ticket) for item in sorted(resources)])
            return {"ticket": ticket, "owner": args.owner, "resources": sorted(resources)}

        if args.action == "release":
            deleted = db.execute("DELETE FROM reservations WHERE owner=? AND ticket=?",
                                 (args.owner, args.ticket))
            if not deleted.rowcount:
                raise Conflict("Unknown reservation or owner")
            return {"released": args.ticket}

        topic = canonical("contract:" + args.topic, root).partition(":")[2]
        key = (args.sender, args.recipient, topic)
        if args.sender == args.recipient or not 0 < args.revision < 2**63:
            raise ValueError("Use distinct endpoints and a positive revision")
        previous = db.execute("""SELECT revision, note, accepted FROM messages
                                 WHERE sender=? AND recipient=? AND topic=?""", key).fetchone()
        if args.action == "ack":
            if not previous or previous[0] != args.revision:
                raise Conflict("Read the latest revision before acknowledging")
            if previous[2]:
                return {"status": "already acknowledged"}
            db.execute("UPDATE messages SET accepted=1 WHERE sender=? AND recipient=? AND topic=?", key)
            return {"status": "acknowledged"}

        if not args.note.strip() or len(args.note) > 1000:
            raise ValueError("Provide a short, non-sensitive note of up to 1000 characters")
        if previous and previous[0] >= args.revision:
            if previous[:2] == (args.revision, args.note):
                return {"status": "duplicate"}
            raise Conflict("Stale revision or changed message with the same revision")
        db.execute("INSERT OR REPLACE INTO messages VALUES (?, ?, ?, ?, ?, 0)",
                   (*key, args.revision, args.note))
        return {"status": "pending", "revision": args.revision}


def parser():
    command = argparse.ArgumentParser(description=__doc__)
    modes = command.add_subparsers(dest="action", required=True)
    modes.add_parser("list")
    claim = modes.add_parser("claim")
    claim.add_argument("owner")
    claim.add_argument("resources", nargs="+")
    release = modes.add_parser("release")
    release.add_argument("owner")
    release.add_argument("ticket")
    modes.add_parser("inbox").add_argument("recipient")
    for action in ("send", "ack"):
        msg = modes.add_parser(action)
        for field in ("sender", "recipient", "topic"):
            msg.add_argument(field)
        msg.add_argument("revision", type=int)
        if action == "send":
            msg.add_argument("note")
    return command


def main():
    args = parser().parse_args()
    try:
        root, path = checkout()
        reading = args.action in ("list", "inbox")
        if reading:
            if not path.exists():
                print("[]")
                return 0
        else:
            path.parent.mkdir(mode=0o700, exist_ok=True)
        target = path.as_uri() + "?mode=ro" if reading else path
        with closing(sqlite3.connect(target, timeout=5, uri=reading)) as db:
            print(json.dumps(run(db, root, args), ensure_ascii=False))
    except (OSError, ValueError, sqlite3.Error, subprocess.CalledProcessError) as error:
        print(error, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
