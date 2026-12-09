#!/usr/bin/env python3
"""List selected CloudTrail events from downloaded organization-trail log files.

Reads every ``*.json.gz`` CloudTrail log file under a directory (recursively), keeps
the events that match the filters, and prints one line per event, sorted by time:

    eventTime  eventName  errorCode|OK  userIdentity.type  detail  eventID[:8]

followed by one line of ``OK`` counts for each requested event name. The operator
judges the counts; the exit code reports only whether the read itself worked.

The detail column is deliberately narrow:

* ``CreateOrganizationalUnit``: ``requestParameters.name`` (the OU name)
* IAM events with a role: ``requestParameters.roleName``
* ``ConsoleLogin``: ``MFAUsed=`` and ``additionalEventData.MFAUsed``
* ``AssumeRoot``: the task policy name (after ``root-task/``) and the masked target
* ``AssumeRole``: the role's masked account and its name, from ``roleArn``
* anything else: ``-``

Nothing else from the record is printed: no access key IDs, session tokens, user
names, ARNs, or source IPs. Every run of 12 digits in a printed field (an account ID)
is shown as ``…`` plus its last four digits.

Exit status: 0 for a successful read, 1 for an unreadable log file, 2 for bad
arguments. Standard library only (Python 3.12).

Example (RUNBOOK, Phase 2A.5 step 6e):

    python3 scripts/trail_events.py "$tmp" --start 2026-12-08T05:50:00Z \\
      --source organizations.amazonaws.com --names CreateOrganizationalUnit,MoveAccount
"""

from __future__ import annotations

import argparse
import gzip
import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path

ACCOUNT_ID = re.compile(r"(?<![0-9])[0-9]{8}([0-9]{4})(?![0-9])")


class UnreadableLog(Exception):
    """A log file could not be decompressed or parsed."""


def mask(text: str) -> str:
    """Mask 12-digit runs and drop non-printable characters."""
    text = "".join(c if c.isprintable() else "?" for c in text)
    return ACCOUNT_ID.sub(lambda m: "…" + m.group(1), text)


def parse_utc(value: str) -> datetime:
    """Parse an ISO 8601 time that carries a UTC offset (``Z`` or ``+00:00``)."""
    parsed = datetime.fromisoformat(value)
    if parsed.tzinfo is None or parsed.utcoffset().total_seconds() != 0:
        raise ValueError(f"{value!r} is not a UTC time (end it with Z)")
    return parsed.astimezone(timezone.utc)


def detail(event: dict) -> str:
    name = event.get("eventName")
    params = event.get("requestParameters") or {}
    if not isinstance(params, dict):
        params = {}
    if name == "CreateOrganizationalUnit":
        return str(params.get("name") or "-")
    if name == "ConsoleLogin":
        extra = event.get("additionalEventData") or {}
        return f"MFAUsed={extra.get('MFAUsed', '-')}" if isinstance(extra, dict) else "-"
    if name == "AssumeRoot":
        policy = params.get("taskPolicyArn")
        if isinstance(policy, dict):
            policy = policy.get("arn")
        task = str(policy).partition("root-task/")[2] if policy else ""
        target = str(params.get("targetPrincipal") or "")
        parts = [task or "-"] + ([f"target={target}"] if target else [])
        return " ".join(parts)
    if name == "AssumeRole":
        role_arn = str(params.get("roleArn") or "")
        match = re.fullmatch(r"arn:aws[a-z-]*:iam::([0-9]{12}):role/(?:.*/)?([^/]+)", role_arn)
        return f"{match.group(1)}/{match.group(2)}" if match else "-"
    if event.get("eventSource") == "iam.amazonaws.com" and params.get("roleName"):
        return str(params["roleName"])
    return "-"


def status(event: dict) -> str:
    if event.get("errorCode"):
        return str(event["errorCode"])
    # A failed console sign-in carries no errorCode, only a Failure response.
    response = event.get("responseElements") or {}
    if isinstance(response, dict) and response.get("ConsoleLogin") == "Failure":
        return "Failure"
    return "OK"


def read_records(path: Path) -> list[dict]:
    try:
        with gzip.open(path, "rt", encoding="utf-8") as fh:
            body = json.load(fh)
    except (OSError, EOFError, UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise UnreadableLog(f"{path}: {exc}") from exc
    records = body.get("Records", []) if isinstance(body, dict) else None
    if not isinstance(records, list):
        raise UnreadableLog(f"{path}: not a CloudTrail log file")
    return [r for r in records if isinstance(r, dict)]


def select(root: Path, *, start: datetime, end: datetime | None, source: str | None,
           names: list[str], identity_type: str | None) -> tuple[list[tuple], int]:
    """Return the matching rows and the number of log files read."""
    rows = []
    files = sorted(root.rglob("*.json.gz"))
    for path in files:
        for event in read_records(path):
            if event.get("eventName") not in names:
                continue
            if source and event.get("eventSource") != source:
                continue
            identity = event.get("userIdentity") or {}
            kind = str(identity.get("type") or "-") if isinstance(identity, dict) else "-"
            if identity_type and kind != identity_type:
                continue
            try:
                when = parse_utc(str(event.get("eventTime", "")).replace("Z", "+00:00"))
            except ValueError as exc:
                raise UnreadableLog(f"{path}: bad eventTime: {exc}") from exc
            if when < start or (end is not None and when > end):
                continue
            rows.append((
                when.strftime("%Y-%m-%dT%H:%M:%SZ"),
                event["eventName"],
                status(event),
                kind,
                detail(event),
                str(event.get("eventID") or "-")[:8],
            ))
    rows.sort()
    return [tuple(mask(field) for field in row) for row in rows], len(files)


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="List selected events from downloaded CloudTrail *.json.gz log files.")
    parser.add_argument("directory", type=Path, help="directory of downloaded log files")
    parser.add_argument("--start", required=True, help="earliest eventTime, ISO UTC (inclusive)")
    parser.add_argument("--end", help="latest eventTime, ISO UTC (inclusive)")
    parser.add_argument("--source", help="eventSource, for example iam.amazonaws.com")
    parser.add_argument("--names", required=True, help="comma-separated eventName list")
    parser.add_argument("--identity-type", help="userIdentity.type, for example Root")
    args = parser.parse_args(argv)
    try:
        args.start = parse_utc(args.start.replace("Z", "+00:00"))
        args.end = parse_utc(args.end.replace("Z", "+00:00")) if args.end else None
    except ValueError as exc:
        parser.error(str(exc))
    if args.end is not None and args.end < args.start:
        parser.error("--end is before --start")
    args.names = list(dict.fromkeys(n.strip() for n in args.names.split(",") if n.strip()))
    if not args.names:
        parser.error("--names needs at least one event name")
    if not args.directory.is_dir():
        parser.error(f"{args.directory} is not a directory")
    return args


def main(argv: list[str] | None = None) -> int:
    args = parse_args(sys.argv[1:] if argv is None else argv)
    try:
        rows, files = select(args.directory, start=args.start, end=args.end, source=args.source,
                             names=args.names, identity_type=args.identity_type)
    except UnreadableLog as exc:
        print(f"trail_events: unreadable log file: {mask(str(exc))}", file=sys.stderr)
        return 1
    print(f"trail_events: read {files} log file(s)", file=sys.stderr)
    for row in rows:
        print("  ".join(row))
    ok = {n: sum(1 for r in rows if r[1] == n and r[2] == "OK") for n in args.names}
    print("OK counts: " + ", ".join(f"{n}={ok[n]}" for n in args.names))
    return 0


if __name__ == "__main__":
    sys.exit(main())
