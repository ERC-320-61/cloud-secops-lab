#!/usr/bin/env python3
"""Stage an allowlisted B3 bundle and validate the two Compose configurations."""

import gzip
import json
import os
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request
from pathlib import Path

from wazuh_artifacts import BUILD, BUNDLE, PAYLOAD, RELEASE, REGISTRY, WAZUH, file_hash, mirror_plan


TOOL_REVISION = "fa3ca4d4a3838c3aa025535fd73bca6c95d92ff3"
TOOL_SOURCE_SHA256 = "26da9d390fd1a36394ab59971f4959e9ef01b04c06cc722415dd6c085666410f"
TOOL_SHA256 = "8c93ed36d7b956a6e97a906aed6b6bc636d7cb55a15a41fd6e9c2aa825164216"
GENERATOR = "cloudguard/wazuh-certs-generator:0.0.4"
GENERATED_CERTS = Path("config/wazuh_indexer_ssl_certs")
RUNTIME_INPUTS = {Path(".runtime") / name for name in (
    "manager.env", "dashboard.env", "internal_users.yml", "wazuh.yml",
)}
CERT_INPUTS = {GENERATED_CERTS / name for name in (
    "root-ca.pem", "root-ca-manager.pem", "admin.pem", "admin-key.pem",
    "wazuh.manager.pem", "wazuh.manager-key.pem", "wazuh.indexer.pem", "wazuh.indexer-key.pem",
    "wazuh.dashboard.pem", "wazuh.dashboard-key.pem",
)}


def stage_tool(offline):
    url = f"https://codeload.github.com/wazuh/wazuh-installation-assistant/tar.gz/{TOOL_REVISION}"
    with tempfile.TemporaryDirectory(prefix="cloudguard-wazuh-tool-") as directory:
        source = Path(directory)
        archive = source / "source.tar.gz"
        with urllib.request.urlopen(url, timeout=60) as response, archive.open("wb") as output:
            shutil.copyfileobj(response, output)
        if file_hash(archive) != TOOL_SOURCE_SHA256:
            raise ValueError("The pinned Wazuh certificate-tool source archive failed its SHA-256 check")
        with tarfile.open(archive) as release:
            release.extractall(source, filter="data")
        checkout = source / f"wazuh-installation-assistant-{TOOL_REVISION}"
        # Upstream concatenates modules in find order, which varies by filesystem.
        ordered_build = 'find() { command find "$@" | LC_ALL=C sort; }; export -f find; exec bash "$1" -c'
        subprocess.run(("bash", "-c", ordered_build, "cloudguard", str(checkout / "builder.sh")), check=True)
        tool = checkout / "wazuh-certs-tool.sh"
        if file_hash(tool) != TOOL_SHA256:
            raise ValueError("The built Wazuh certificate tool failed its SHA-256 check")
        shutil.copyfile(tool, offline / "wazuh-certs-tool.sh")
        shutil.copyfile(checkout / "LICENSE", offline / "wazuh-certs-tool.LICENSE")


def stage_image(offline):
    digest = (offline / "generator-image.id").read_text(encoding="ascii").strip()
    source = f"docker.io/wazuh/wazuh-certs-generator@{digest}"
    platform = RELEASE["platform"]
    subprocess.run(("docker", "pull", "--platform", platform, source), check=True)
    inspect = ("docker", "image", "inspect", "--format", "{{.Id}} {{.Os}}/{{.Architecture}}")
    expected = f"{digest} {platform}"
    if subprocess.check_output((*inspect, source), text=True).strip() != expected:
        raise ValueError("The local generator image does not match its pinned platform and manifest digest")
    current = subprocess.run((*inspect, GENERATOR), text=True, capture_output=True)
    if current.returncode == 0 and current.stdout.strip() != expected:
        raise ValueError(f"Existing local generator tag {GENERATOR} points to a different image")
    subprocess.run(("docker", "tag", source, GENERATOR), check=True)
    with subprocess.Popen(("docker", "image", "save", "--platform", platform, GENERATOR),
                          stdout=subprocess.PIPE) as saving:
        with (offline / "generator-image.tar.gz").open("wb") as raw:
            with gzip.GzipFile(fileobj=raw, mode="wb", filename="", mtime=0) as output:
                shutil.copyfileobj(saving.stdout, output)
        if saving.wait() != 0:
            raise ValueError("Docker could not save the pinned generator image")


def compose(stage, name):
    command = ("docker", "compose", "--project-directory", str(stage), "-f", str(stage / name),
               "config", "--format", "json", "--no-env-resolution", "--no-path-resolution")
    return json.loads(subprocess.check_output(command, text=True, env={
        **os.environ, "ECR_REGISTRY": REGISTRY, "COMPOSE_DISABLE_ENV_FILE": "1",
    }))["services"]


def validate_compose(stage):
    services = compose(stage, "docker-compose.yml")
    generator = compose(stage, "generate-indexer-certs.yml")["generator"]
    expected_images = {f"{destination.rsplit(':', 1)[0]}@{digest}" for _, digest, _, destination in mirror_plan()}
    if {service["image"] for service in services.values()} != expected_images or len(services) != 3:
        raise ValueError("The Wazuh stack does not reference exactly the three reviewed ECR images")
    if any(s["platform"] != RELEASE["platform"] or s["pull_policy"] != "never" for s in services.values()):
        raise ValueError("The Wazuh stack must use preloaded linux/amd64 images")
    if generator["image"] != GENERATOR or generator["platform"] != RELEASE["platform"] or (
        generator["network_mode"] != "none" or generator["pull_policy"] != "never"
    ):
        raise ValueError("The generator service must use the preloaded image and have no networking")

    stack_sources = set()
    generator_sources = set()
    for group, inputs in ((services.values(), stack_sources), ((generator,), generator_sources)):
        for service in group:
            for mount in service.get("volumes", []):
                if mount["type"] == "bind":
                    if mount.get("bind", {}).get("create_host_path") is not False:
                        raise ValueError(f"Bind mount can create an absent input: {mount['source']}")
                    inputs.add(Path(mount["source"]))
            inputs.update(Path(item["path"]) for item in service.get("env_file", []))

    if stack_sources & (CERT_INPUTS | RUNTIME_INPUTS) != CERT_INPUTS | RUNTIME_INPUTS:
        raise ValueError("The Wazuh stack must consume all reviewed generated certificates and credentials")
    if GENERATED_CERTS not in generator_sources:
        raise ValueError("The offline generator does not mount the expected output directory")
    static_inputs = (stack_sources | generator_sources) - CERT_INPUTS - RUNTIME_INPUTS - {GENERATED_CERTS}
    allowed = {Path(name) for name in PAYLOAD}
    for source in static_inputs:
        if source not in allowed or not (stage / source).is_file():
            raise ValueError(f"Unexpected or missing file referenced by Compose: {source}")
    print(f"Validated both Compose files and {len(static_inputs) + len(CERT_INPUTS) + len(RUNTIME_INPUTS)} input paths")


def prepare():
    if BUNDLE.exists():
        raise ValueError(f"Review bundle already exists at {BUNDLE}. Preserve or move it before rebuilding.")
    BUILD.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="wazuh-bundle-", dir=BUILD) as directory:
        pending = Path(directory) / "bundle"
        stage = pending / "wazuh"
        for name in PAYLOAD:
            source = WAZUH / name
            if name in {"offline/generator-image.tar.gz", "offline/wazuh-certs-tool.sh", "offline/wazuh-certs-tool.LICENSE"}:
                continue
            if source.resolve() != source or not source.is_file():
                raise ValueError(f"Missing or invalid repository source: {source}")
            (stage / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, stage / name)
        stage_tool(stage / "offline")
        stage_image(stage / "offline")
        validate_compose(stage)
        checksums = {name: file_hash(stage / name) for name in sorted(PAYLOAD)}
        counts = "".join(f"{digest}  {name}\n" for name, digest in checksums.items())
        (stage / "SHA256SUMS").write_bytes(counts.encode("ascii"))
        checksums["SHA256SUMS"] = file_hash(stage / "SHA256SUMS")
        manifest = "".join(f"{digest}  wazuh/{name}\n" for name, digest in sorted(checksums.items()))
        (pending / "manifest.sha256").write_bytes(manifest.encode("ascii"))
        pending.rename(BUNDLE)
    print(f"Staged {len(checksums)} files with reviewed checksums at {BUNDLE}")


if __name__ == "__main__":
    try:
        prepare()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(f"Error preparing Wazuh bundle: {error}")
