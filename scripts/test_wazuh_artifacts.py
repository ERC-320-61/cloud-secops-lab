"""Exercise publication guardrails without a network or AWS credentials."""

import contextlib
import hashlib
import io
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import wazuh_artifacts as artifacts


class ArtifactTests(unittest.TestCase):
    def setUp(self):
        self.plan = list(artifacts.mirror_plan())
        self.buffer = io.StringIO()
        self.output = contextlib.redirect_stdout(self.buffer)
        self.output.__enter__()
        self.addCleanup(self.output.__exit__, None, None, None)

    @patch.object(artifacts, "invoke")
    def test_preview_requires_no_aws_or_local_registry_tools(self, invoke):
        artifacts.mirror("preview", None)
        invoke.assert_not_called()
        for _, _, source, destination in self.plan:
            self.assertIn(f"{source} -> {destination}", self.buffer.getvalue())

    @patch.object(artifacts, "aws_json", return_value={"Account": "000000000000"})
    @patch.object(artifacts, "ecr_digest")
    def test_wrong_account_has_no_ecr_access(self, digest, _identity):
        with self.assertRaisesRegex(ValueError, "expected Security"):
            artifacts.mirror("publish", "wrong-account")
        digest.assert_not_called()

    @patch.object(artifacts, "validate_account")
    @patch.object(artifacts, "invoke")
    def test_tag_conflict_stops_before_copying_any_images(self, invoke, _identity):
        with patch.object(artifacts, "ecr_digest", side_effect=[None, "sha256:conflict"]):
            with self.assertRaisesRegex(ValueError, "Conflicting immutable tag"):
                artifacts.mirror("publish", "test")
        invoke.assert_not_called()

    @patch.object(artifacts, "validate_account")
    @patch.object(artifacts, "invoke")
    def test_matching_tags_require_no_push(self, invoke, _identity):
        with patch.object(artifacts, "ecr_digest", side_effect=[row[1] for row in self.plan]):
            artifacts.mirror("publish", "test")
        invoke.assert_not_called()

    @patch.object(artifacts, "validate_account")
    @patch.object(artifacts, "ecr_digest", return_value=None)
    @patch.object(artifacts, "aws_json")
    @patch.object(artifacts, "invoke")
    def test_mutable_repository_stops_before_pushing(self, invoke, aws_json, _digest, _identity):
        aws_json.return_value = {"repositories": [
            {"repositoryName": row[0], "imageTagMutability": "MUTABLE"} for row in self.plan
        ]}
        with self.assertRaisesRegex(ValueError, "IMMUTABLE"):
            artifacts.mirror("publish", "test")
        invoke.assert_not_called()

    @patch.object(artifacts, "validate_account")
    @patch.object(artifacts, "aws", return_value="test-token\n")
    @patch.object(artifacts, "aws_json")
    @patch.object(artifacts, "invoke")
    def test_missing_tag_copy_preserves_digest_and_verifies_a_matching_race(self, invoke, aws_json, _aws, _identity):
        aws_json.return_value = {"repositories": [
            {"repositoryName": row[0], "imageTagMutability": "IMMUTABLE"} for row in self.plan
        ]}
        _, digest, source, destination = self.plan[0]
        reads = [None, self.plan[1][1], self.plan[2][1], digest]
        invoke.side_effect = ["", subprocess.CalledProcessError(1, "skopeo", stderr="immutable tag exists")]
        with patch.object(artifacts, "ecr_digest", side_effect=reads) as lookup:
            artifacts.mirror("publish", "test")
        login, copy = invoke.call_args_list
        self.assertEqual(login.kwargs["input_text"], "test-token\n")
        self.assertIn("--preserve-digests", copy.args)
        self.assertEqual(copy.args[-2:], (f"docker://{source}", f"docker://{destination}"))
        self.assertEqual(lookup.call_count, 4)

    @patch.object(artifacts, "aws_json")
    def test_ecr_verification_hashes_the_returned_manifest_bytes(self, aws_json):
        manifest = '{"schemaVersion":2}'
        digest = "sha256:" + hashlib.sha256(manifest.encode()).hexdigest()
        image = {"imageId": {"imageDigest": digest}, "imageManifest": manifest}
        aws_json.return_value = {"images": [image], "failures": []}
        self.assertEqual(artifacts.ecr_digest("test", self.plan[0][0]), digest)
        image["imageManifest"] += " "
        with self.assertRaisesRegex(ValueError, "manifest bytes"):
            artifacts.ecr_digest("test", self.plan[0][0])

    @patch.object(artifacts, "validate_account")
    @patch.object(artifacts, "verify_object")
    @patch.object(artifacts, "s3")
    @patch.object(artifacts, "s3_keys")
    @patch.object(artifacts, "read_bundle")
    def test_s3_publish_is_conditional_and_publishes_checksum_file_last(
        self, read_bundle, s3_keys, s3, verify, _identity
    ):
        entries = {"wazuh/SHA256SUMS": "0" * 64, "wazuh/docker-compose.yml": "a" * 64}
        read_bundle.return_value = entries
        s3_keys.side_effect = [set(), set(entries)]
        artifacts.bundle("publish", "test")
        self.assertEqual([call.args[3] for call in s3.call_args_list],
                         ["wazuh/docker-compose.yml", "wazuh/SHA256SUMS"])
        for call in s3.call_args_list:
            self.assertIn("--if-none-match", call.args)
            self.assertIn("--checksum-sha256", call.args)
        self.assertEqual(verify.call_count, 2)

    @patch.object(artifacts, "validate_account")
    @patch.object(artifacts, "s3", return_value={"ChecksumSHA256": "conflict"})
    @patch.object(artifacts, "s3_keys", return_value={"wazuh/docker-compose.yml"})
    @patch.object(artifacts, "read_bundle", return_value={"wazuh/docker-compose.yml": "a" * 64})
    def test_s3_conflict_stops_before_upload(self, _manifest, _keys, s3, _identity):
        with self.assertRaisesRegex(ValueError, "Checksum conflict"):
            artifacts.bundle("publish", "test")
        self.assertEqual(s3.call_count, 1)
        self.assertEqual(s3.call_args.args[1], "head-object")

    def test_staged_bundle_rejects_extra_files_and_tampered_payload(self):
        with tempfile.TemporaryDirectory() as directory:
            bundle = Path(directory).resolve()
            stage = bundle / "wazuh"
            stage.mkdir()
            payload = stage / "reviewed.txt"
            payload.write_bytes(b"reviewed payload\n")
            checksum = artifacts.file_hash(payload)
            sums = stage / "SHA256SUMS"
            sums.write_bytes(f"{checksum}  reviewed.txt\n".encode())
            (bundle / "manifest.sha256").write_bytes(
                f"{checksum}  wazuh/reviewed.txt\n{artifacts.file_hash(sums)}  wazuh/SHA256SUMS\n".encode()
            )
            with patch.object(artifacts, "BUNDLE", bundle), patch.object(artifacts, "PAYLOAD", ("reviewed.txt",)):
                self.assertEqual(artifacts.read_bundle()["wazuh/reviewed.txt"], checksum)
                extra = stage / "unexpected.key"
                extra.touch()
                with self.assertRaisesRegex(ValueError, "unexpected files"):
                    artifacts.read_bundle()
                extra.unlink()
                payload.write_bytes(b"changed\n")
                with self.assertRaisesRegex(ValueError, "checksum"):
                    artifacts.read_bundle()


if __name__ == "__main__":
    unittest.main()
