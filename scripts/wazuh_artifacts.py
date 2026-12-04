#!/usr/bin/env python3
"""Preview, publish, or verify the reviewed CloudGuard Wazuh artifacts."""

import argparse
import base64
import hashlib
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path, PurePosixPath


ROOT = Path(__file__).resolve().parents[1]
WAZUH = ROOT / "wazuh"
RELEASE = json.loads((WAZUH / "images.json").read_text(encoding="utf-8"))
ACCOUNT = RELEASE["account"]
REGION = RELEASE["region"]
PROJECT = RELEASE["project"]
VERSION = RELEASE["version"]
REGISTRY = f"{ACCOUNT}.dkr.ecr.{REGION}.amazonaws.com"
BUCKET = f"{PROJECT}-artifacts-{ACCOUNT}"
BUILD = ROOT / ".cloudguard-build"
BUNDLE = BUILD / "bundle"
PAYLOAD = (
    "LICENSE",
    "config/certs.yml",
    "config/wazuh_cluster/wazuh_manager.conf",
    "config/wazuh_dashboard/opensearch_dashboards.yml",
    "config/wazuh_indexer/wazuh.indexer.yml",
    "docker-compose.yml",
    "generate-indexer-certs.yml",
    "offline/generate.sh",
    "offline/generator-image.id",
    "offline/generator-image.tar.gz",
    "offline/wazuh-certs-tool.LICENSE",
    "offline/wazuh-certs-tool.sh",
    "provision-credentials.sh",
)


def invoke(*command, input_text=None):
    return subprocess.run(command, input=input_text, text=True, check=True, capture_output=True).stdout


def aws(profile, service, *args):
    return invoke("aws", "--profile", profile, "--region", REGION, "--no-cli-pager", service, *args)


def aws_json(profile, service, *args):
    return json.loads(aws(profile, service, *args, "--output", "json"))


def validate_account(profile):
    account = aws_json(profile, "sts", "get-caller-identity")["Account"]
    if account != ACCOUNT:
        raise ValueError(f"Profile {profile!r} resolved to account {account}, expected Security {ACCOUNT}")


def file_hash(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def mirror_plan():
    for image, digest in RELEASE["images"].items():
        repository = f"{PROJECT}/{image}"
        yield repository, digest, f"docker.io/wazuh/{image}@{digest}", f"{REGISTRY}/{repository}:{VERSION}"


def ecr_digest(profile, repository):
    result = aws_json(profile, "ecr", "batch-get-image", "--registry-id", ACCOUNT,
                      "--repository-name", repository, "--image-ids", f"imageTag={VERSION}",
                      "--accepted-media-types", "application/vnd.oci.image.manifest.v1+json")
    images = result.get("images", [])
    failures = result.get("failures", [])
    if not images and len(failures) == 1 and failures[0]["failureCode"] == "ImageNotFound":
        return None
    if len(images) != 1 or failures:
        raise ValueError(f"Unexpected ECR lookup result for {repository}:{VERSION}: {failures}")
    image = images[0]
    digest = image["imageId"]["imageDigest"]
    actual = "sha256:" + hashlib.sha256(image["imageManifest"].encode("utf-8")).hexdigest()
    if actual != digest:
        raise ValueError(f"ECR manifest bytes for {repository}:{VERSION} hash to {actual}, expected {digest}")
    return digest


def mirror(action, profile):
    plan = list(mirror_plan())
    if action == "preview":
        for _, _, source, destination in plan:
            print(f"{RELEASE['platform']}  {source} -> {destination}")
        return

    validate_account(profile)
    missing = []
    for repository, digest, source, destination in plan:
        existing = ecr_digest(profile, repository)
        if existing is None:
            missing.append((repository, digest, source, destination))
        elif existing != digest:
            raise ValueError(f"Conflicting immutable tag {destination} has {existing}, expected {digest}")
        else:
            print(f"Verified {destination} {digest}")

    if not missing:
        return
    if action == "verify":
        raise ValueError("Missing ECR tags: " + ", ".join(entry[3] for entry in missing))

    repositories = aws_json(profile, "ecr", "describe-repositories", "--registry-id", ACCOUNT,
                            "--repository-names", *(entry[0] for entry in plan))["repositories"]
    immutable = {repo["repositoryName"] for repo in repositories if repo["imageTagMutability"] == "IMMUTABLE"}
    if immutable != {entry[0] for entry in plan}:
        raise ValueError("Expected all three ECR repositories to have IMMUTABLE tags")

    with tempfile.TemporaryDirectory() as directory:
        auth = str(Path(directory) / "auth.json")
        token = aws(profile, "ecr", "get-login-password")
        invoke("skopeo", "login", "--authfile", auth, "--username", "AWS", "--password-stdin", REGISTRY,
               input_text=token)
        for repository, digest, source, destination in missing:
            try:
                invoke("skopeo", "copy", "--preserve-digests", "--dest-authfile", auth,
                       f"docker://{source}", f"docker://{destination}")
            except subprocess.CalledProcessError:
                if ecr_digest(profile, repository) != digest:
                    raise
            else:
                if ecr_digest(profile, repository) != digest:
                    raise ValueError(f"Published tag {destination} did not verify as {digest}")
            print(f"Verified {destination} {digest}")


def read_bundle():
    manifest = BUNDLE / "manifest.sha256"
    if manifest.is_symlink():
        raise ValueError("Publication manifest must be a regular file")
    entries = {}
    for line in manifest.read_text(encoding="ascii").splitlines():
        digest, key = line.split("  ", 1)
        if not re.fullmatch(r"[0-9a-f]{64}", digest) or key in entries:
            raise ValueError(f"Invalid manifest entry for {key}")
        entries[key] = digest

    expected = {f"wazuh/{name}" for name in (*PAYLOAD, "SHA256SUMS")}
    if entries.keys() != expected:
        raise ValueError("Publication manifest keys differ from the reviewed bundle allowlist")
    staged = BUNDLE / "wazuh"
    actual = {p.relative_to(BUNDLE).as_posix() for p in staged.rglob("*") if p.is_file() or p.is_symlink()}
    if actual != expected:
        raise ValueError("Staged bundle contains missing or unexpected files")
    for key, digest in entries.items():
        path = BUNDLE / PurePosixPath(key)
        if path.resolve() != path or file_hash(path) != digest:
            raise ValueError(f"Invalid staged file or checksum for {key}")
    expected_checksums = "".join(f"{entries[f'wazuh/{name}']}  {name}\n" for name in sorted(PAYLOAD))
    if (staged / "SHA256SUMS").read_bytes() != expected_checksums.encode("ascii"):
        raise ValueError("Runtime checksum file does not match the publication manifest")
    return entries


def s3(profile, operation, *args):
    return aws_json(profile, "s3api", operation, "--bucket", BUCKET, "--expected-bucket-owner", ACCOUNT, *args)


def s3_keys(profile):
    listing = s3(profile, "list-objects-v2", "--prefix", "wazuh/")
    return {item["Key"] for item in listing.get("Contents", [])}


def verify_object(profile, key, checksum):
    metadata = s3(profile, "head-object", "--key", key, "--checksum-mode", "ENABLED")
    if metadata.get("ChecksumSHA256") != checksum:
        raise ValueError(f"Checksum conflict or missing SHA-256 for s3://{BUCKET}/{key}")


def bundle(action, profile):
    entries = read_bundle()
    if action == "preview":
        for key, digest in sorted(entries.items()):
            print(f"{digest}  s3://{BUCKET}/{key}")
        return

    validate_account(profile)
    existing = s3_keys(profile)
    unexpected = existing - entries.keys()
    if unexpected:
        raise ValueError(f"Unexpected objects under wazuh/: {', '.join(sorted(unexpected))}")
    missing = []
    for key, digest in entries.items():
        checksum = base64.b64encode(bytes.fromhex(digest)).decode("ascii")
        if key in existing:
            verify_object(profile, key, checksum)
        else:
            missing.append((key, checksum))

    if missing and action == "verify":
        raise ValueError("Missing S3 keys: " + ", ".join(key for key, _ in missing))
    if missing and "wazuh/SHA256SUMS" in existing:
        raise ValueError("The published checksum file exists but the bundle is incomplete")
    for key, checksum in sorted(missing, key=lambda item: item[0] == "wazuh/SHA256SUMS"):
        try:
            s3(profile, "put-object", "--key", key, "--body", str(BUNDLE / key),
               "--if-none-match", "*", "--checksum-sha256", checksum)
        except subprocess.CalledProcessError:
            if key not in s3_keys(profile):
                raise
        verify_object(profile, key, checksum)
    if s3_keys(profile) != entries.keys():
        raise ValueError("Final S3 prefix contents differ from the reviewed manifest")
    print(f"Verified {len(entries)} SHA-256 checksums at s3://{BUCKET}/wazuh/")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifact", choices=("mirror", "bundle"))
    parser.add_argument("action", choices=("preview", "publish", "verify"))
    parser.add_argument("--profile", help="explicit Security AWS profile for publish and verify")
    args = parser.parse_args()
    if args.action != "preview" and not args.profile:
        parser.error("--profile is required for publish and verify")
    try:
        (mirror if args.artifact == "mirror" else bundle)(args.action, args.profile)
    except subprocess.CalledProcessError as error:
        # Commands receive registry tokens on stdin, never through their arguments.
        print(f"Error: {error.cmd[0]} failed: {error.stderr.strip()}", file=sys.stderr)
        return 1
    except (OSError, ValueError) as error:
        print(f"Error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
