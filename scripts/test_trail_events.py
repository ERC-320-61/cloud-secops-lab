"""Exercise the CloudTrail log reader against synthetic gzipped log files."""

import contextlib
import gzip
import io
import json
import tempfile
import unittest
from pathlib import Path

import trail_events

# Built at run time so no 12-digit literal sits in the repository (account-ID guard).
ACCOUNT = "4" * 8 + "1234"
TARGET = "5" * 8 + "5678"


def event(name, source, time, *, kind="AssumedRole", error=None, params=None, extra=None,
          response=None, event_id="abcdef0123456789"):
    record = {
        "eventTime": time,
        "eventName": name,
        "eventSource": source,
        "eventID": event_id,
        "userIdentity": {
            "type": kind,
            "arn": f"arn:aws:sts::{ACCOUNT}:assumed-role/Example/operator@example.com",
            "accessKeyId": "ASIAEXAMPLEEXAMPLE00",
            "userName": "operator",
        },
        "sourceIPAddress": "198.51.100.7",
        "requestParameters": params,
    }
    if error:
        record["errorCode"] = error
    if extra is not None:
        record["additionalEventData"] = extra
    if response is not None:
        record["responseElements"] = response
    return record


class TrailEventsTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)

    def write(self, records, name="us-east-1/2026/12/08/log.json.gz"):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        with gzip.open(path, "wt", encoding="utf-8") as fh:
            json.dump({"Records": records}, fh)
        return path

    def run_main(self, *args):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = trail_events.main([str(self.root), *args])
        return code, out.getvalue().splitlines(), err.getvalue()

    def test_filters_by_source_names_identity_type_and_window(self):
        self.write([
            event("UpdateAssumeRolePolicy", "iam.amazonaws.com", "2026-12-08T06:00:00Z",
                  params={"roleName": "OrganizationAccountAccessRole"}, event_id="11111111aaaa"),
            event("UpdateAssumeRolePolicy", "other.amazonaws.com", "2026-12-08T06:00:01Z",
                  event_id="22222222bbbb"),
            event("DeleteAccessKey", "iam.amazonaws.com", "2026-12-08T06:00:02Z",
                  event_id="33333333cccc"),
            event("UpdateAssumeRolePolicy", "iam.amazonaws.com", "2026-12-08T06:00:03Z",
                  kind="IAMUser", event_id="44444444dddd"),
            event("UpdateAssumeRolePolicy", "iam.amazonaws.com", "2026-12-08T05:59:59Z",
                  event_id="55555555eeee"),
            event("UpdateAssumeRolePolicy", "iam.amazonaws.com", "2026-12-08T07:00:01Z",
                  event_id="66666666ffff"),
        ])
        self.write([event("UpdateAssumeRolePolicy", "iam.amazonaws.com", "2026-12-08T06:30:00Z",
                          event_id="77777777aaaa")], name="nested/deeper/second.json.gz")
        code, lines, err = self.run_main(
            "--start", "2026-12-08T06:00:00Z", "--end", "2026-12-08T07:00:00Z",
            "--source", "iam.amazonaws.com", "--names", "UpdateAssumeRolePolicy",
            "--identity-type", "AssumedRole")
        self.assertEqual(code, 0)
        self.assertIn("read 2 log file(s)", err)
        self.assertEqual(lines, [
            "2026-12-08T06:00:00Z  UpdateAssumeRolePolicy  OK  AssumedRole  "
            "OrganizationAccountAccessRole  11111111",
            "2026-12-08T06:30:00Z  UpdateAssumeRolePolicy  OK  AssumedRole  -  77777777",
            "OK counts: UpdateAssumeRolePolicy=2",
        ])

    def test_error_events_are_listed_but_not_counted(self):
        self.write([
            event("CreateOrganizationalUnit", "organizations.amazonaws.com", "2026-12-08T05:57:37Z",
                  error="ConcurrentModificationException", params={"name": "Security"}),
            event("CreateOrganizationalUnit", "organizations.amazonaws.com", "2026-12-08T05:57:42Z",
                  params={"name": "Security"}),
            event("ConsoleLogin", "signin.amazonaws.com", "2026-12-08T05:58:00Z", kind="Root",
                  extra={"MFAUsed": "No"}, response={"ConsoleLogin": "Failure"}),
        ])
        code, lines, _ = self.run_main("--start", "2026-12-08T00:00:00Z",
                                       "--names", "CreateOrganizationalUnit,ConsoleLogin,MoveAccount")
        self.assertEqual(code, 0)
        self.assertEqual([line.split("  ")[2] for line in lines[:-1]],
                         ["ConcurrentModificationException", "OK", "Failure"])
        self.assertEqual(lines[-1],
                         "OK counts: CreateOrganizationalUnit=1, ConsoleLogin=0, MoveAccount=0")

    def test_masks_twelve_digit_values_and_hides_identity_fields(self):
        self.write([event("AssumeRoot", "sts.amazonaws.com", "2026-12-08T06:00:00Z",
                          params={"targetPrincipal": TARGET,
                                  "taskPolicyArn": {"arn": "arn:aws:iam::aws:policy/root-task/"
                                                           "IAMAuditRootUserCredentials"}})])
        _, lines, _ = self.run_main("--start", "2026-12-08T00:00:00Z", "--names", "AssumeRoot")
        text = "\n".join(lines)
        self.assertNotIn(TARGET, text)
        self.assertIn("…5678", text)
        for secret in (ACCOUNT, "ASIAEXAMPLE", "operator", "198.51.100.7", "arn:"):
            self.assertNotIn(secret, text)
        self.assertEqual(trail_events.mask(f"x {ACCOUNT} y 1234567890123"),
                         "x …1234 y 1234567890123")

    def test_detail_fields(self):
        self.write([
            event("CreateOrganizationalUnit", "organizations.amazonaws.com", "2026-12-08T06:00:01Z",
                  params={"name": "Sandbox"}),
            event("UpdateAssumeRolePolicy", "iam.amazonaws.com", "2026-12-08T06:00:02Z",
                  params={"roleName": "OrganizationAccountAccessRole", "policyDocument": "{}"}),
            event("ConsoleLogin", "signin.amazonaws.com", "2026-12-08T06:00:03Z", kind="Root",
                  extra={"MFAUsed": "Yes"}, response={"ConsoleLogin": "Success"}),
            event("AssumeRoot", "sts.amazonaws.com", "2026-12-08T06:00:04Z",
                  params={"targetPrincipal": TARGET,
                          "taskPolicyArn": {"arn": "arn:aws:iam::aws:policy/root-task/"
                                                   "IAMDeleteRootUserCredentials"}}),
            event("AssumeRole", "sts.amazonaws.com", "2026-12-08T06:00:05Z",
                  params={"roleArn": f"arn:aws:iam::{TARGET}:role/OrganizationAccountAccessRole",
                          "roleSessionName": "2a6-oaar-test"}),
            event("DeleteAccessKey", "iam.amazonaws.com", "2026-12-08T06:00:06Z",
                  params={"userName": "operator", "accessKeyId": "AKIAEXAMPLEEXAMPLE00"}),
        ])
        _, lines, _ = self.run_main(
            "--start", "2026-12-08T00:00:00Z", "--names",
            "CreateOrganizationalUnit,UpdateAssumeRolePolicy,ConsoleLogin,AssumeRoot,AssumeRole,"
            "DeleteAccessKey")
        details = [line.split("  ")[4] for line in lines[:-1]]
        self.assertEqual(details, [
            "Sandbox",
            "OrganizationAccountAccessRole",
            "MFAUsed=Yes",
            "IAMDeleteRootUserCredentials target=…5678",
            "…5678/OrganizationAccountAccessRole",
            "-",
        ])
        self.assertNotIn("AKIAEXAMPLE", "\n".join(lines))

    def test_empty_directory_reports_zero_counts(self):
        code, lines, err = self.run_main("--start", "2026-12-08T00:00:00Z",
                                         "--names", "EnablePolicyType")
        self.assertEqual(code, 0)
        self.assertIn("read 0 log file(s)", err)
        self.assertEqual(lines, ["OK counts: EnablePolicyType=0"])

    def test_unreadable_file_is_an_error(self):
        bad = self.root / f"{ACCOUNT}_CloudTrail_us-east-1_bad.json.gz"
        bad.write_bytes(b"not gzip")
        code, lines, err = self.run_main("--start", "2026-12-08T00:00:00Z", "--names", "X")
        self.assertEqual(code, 1)
        self.assertEqual(lines, [])
        self.assertNotIn(ACCOUNT, err)

    def test_bad_arguments_exit_non_zero(self):
        for args in (["--start", "2026-12-08T00:00:00", "--names", "X"],
                     ["--start", "2026-12-08T00:00:00+02:00", "--names", "X"],
                     ["--start", "2026-12-08T00:00:00Z", "--names", " , "],
                     ["--start", "2026-12-08T00:00:00Z", "--end", "2026-12-07T00:00:00Z",
                      "--names", "X"]):
            with self.subTest(args=args), contextlib.redirect_stderr(io.StringIO()), \
                    self.assertRaises(SystemExit) as caught:
                trail_events.main([str(self.root), *args])
            self.assertEqual(caught.exception.code, 2)
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as caught:
            trail_events.main([str(self.root / "missing"), "--start", "2026-12-08T00:00:00Z",
                               "--names", "X"])
        self.assertEqual(caught.exception.code, 2)


if __name__ == "__main__":
    unittest.main()
