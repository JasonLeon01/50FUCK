"""Restore Windows tools and only the third-party sources from one Ludork export."""

import hashlib
import json
import os
import subprocess
import tarfile
import zipfile
from pathlib import Path

REPO = "JasonLeon01/Ludork"
WORKFLOWS = {
    ".github/workflows/export-package.yml",
    ".github/workflows/export-package-windows.yml",
}
SOURCE = "game-source.zip"


def api(endpoint, **kwargs):
    return subprocess.run(
        ["gh", "api", f"repos/{REPO}/actions/{endpoint}"], check=True, **kwargs
    )


def metadata(endpoint):
    return json.loads(api(endpoint, stdout=subprocess.PIPE).stdout)


def select():
    page = 1
    candidates = {}
    while True:
        artifacts = metadata(f"artifacts?per_page=100&page={page}")["artifacts"]
        for artifact in artifacts:
            source = artifact.get("workflow_run")
            if artifact["expired"] or not source or source["head_branch"] != "main":
                continue
            sha = source["head_sha"]
            tools = f"Ludork-BuildTools-windows-x64-{sha}.tar.gz"
            if artifact["name"] not in (tools, SOURCE):
                continue
            run_id = source["id"]
            pair = candidates.setdefault(run_id, {})
            pair[artifact["name"]] = artifact
            if tools not in pair or SOURCE not in pair:
                continue
            run = metadata(f"runs/{run_id}")
            if (
                run["conclusion"] == "success"
                and run["path"] in WORKFLOWS
                and run["event"] in ("push", "schedule", "workflow_dispatch")
                and run["head_repository"]["full_name"] == REPO
                and run["head_branch"] == "main"
                and run["head_sha"] == sha
            ):
                print(f"Using {REPO}@{sha} from {run['html_url']}", flush=True)
                return pair[tools], pair[SOURCE]
        if len(artifacts) < 100:
            raise SystemExit(
                "No matching Windows artifacts. Run Export Package on Ludork main."
            )
        page += 1


def download(artifact, path):
    # Ludork uploads raw archives, even though the API endpoint ends in /zip.
    with path.open("wb") as output:
        api(f"artifacts/{int(artifact['id'])}/zip", stdout=output)
    with path.open("rb") as stream:
        digest = "sha256:" + hashlib.file_digest(stream, "sha256").hexdigest()
    if digest != artifact.get("digest"):
        raise SystemExit(f"SHA-256 mismatch for {artifact['name']}")


def install(temp, project):
    tools, source = select()
    download(tools, temp / "tools.tar.gz")
    with tarfile.open(temp / "tools.tar.gz", "r:gz") as archive:
        archive.extractall(temp / "ludork", filter="data")

    # Engine/ThirdParty is gitignored. Never overlay the game's engine or content.
    download(source, temp / SOURCE)
    with zipfile.ZipFile(temp / SOURCE) as archive:
        for name in archive.namelist():
            if name.startswith("Engine/ThirdParty/"):
                archive.extract(name, project)
    if not (project / "Engine/ThirdParty/LuaSF/CMakeLists.txt").is_file():
        raise SystemExit("Missing LuaSF bindings in the Ludork Source template.")


if __name__ == "__main__":
    install(Path(os.environ["RUNNER_TEMP"]), Path(os.environ["GITHUB_WORKSPACE"]))
