"""Install the tools and untracked native dependencies from one official Ludork export."""

import hashlib
import json
import os
import re
import subprocess
import sys
import tarfile
import zipfile
from pathlib import Path, PurePosixPath

REPOSITORY = "JasonLeon01/Ludork"
PLATFORMS = ("macos-arm64", "windows-x64")
SOURCE_NAMES = {"game-source.tar.gz", "game-source.zip"}


def api(endpoint, output=subprocess.PIPE):
    return subprocess.run(
        ["gh", "api", f"repos/{REPOSITORY}/actions/{endpoint}"],
        stdout=output,
        check=True,
    ).stdout


def select(platforms):
    candidates = {}
    workflows = {
        f".github/workflows/export-{kind}.yml" for kind in ("editor", "package")
    }
    if platforms == ("windows-x64",):
        workflows.update(
            path.replace(".yml", "-windows.yml") for path in tuple(workflows)
        )
    for page in range(1, sys.maxsize):
        artifacts = json.loads(api(f"artifacts?per_page=100&page={page}"))["artifacts"]
        for artifact in artifacts:
            source = artifact.get("workflow_run")
            if artifact["expired"] or not source or source["head_branch"] != "main":
                continue
            sha, run_id = source["head_sha"], source["id"]
            name = artifact["name"]
            if name in SOURCE_NAMES:
                key = "source"
            else:
                match = re.fullmatch(
                    r"Ludork-BuildTools-([\w-]+?)(?:-([0-9a-f]{40}))?\.tar\.gz", name
                )
                if (
                    not match
                    or match[1] not in platforms
                    or match[2] not in (None, sha)
                ):
                    continue
                key = match[1]
            exports = candidates.setdefault(run_id, {})
            exports[key] = {
                field: artifact[field] for field in ("id", "digest", "name")
            }
            if not all(k in exports for k in ("source", *platforms)):
                continue
            run = json.loads(api(f"runs/{run_id}"))
            if (
                run["conclusion"] == "success"
                and run["path"] in workflows
                and run["head_repository"]["full_name"] == REPOSITORY
                and run["event"] in ("push", "schedule", "workflow_dispatch")
                and run["head_branch"] == "main"
                and run["head_sha"] == sha
            ):
                print(f"Using {run['html_url']} at {sha}", flush=True)
                return {
                    p: {"tools": exports[p], "source": exports["source"]}
                    for p in platforms
                }
        if len(artifacts) < 100:
            break
    raise SystemExit(
        "No complete Ludork main export with matching tools and Source template."
    )


def download(info, temp):
    path = temp / info["name"]
    with path.open("wb") as stream:
        api(f"artifacts/{int(info['id'])}/zip", stream)
    with path.open("rb") as stream:
        digest = "sha256:" + hashlib.file_digest(stream, "sha256").hexdigest()
    if digest != info["digest"]:
        raise SystemExit(f"SHA-256 mismatch for {path.name}")
    return path


def restore_source(path, project):
    def dependency(name):
        parts = PurePosixPath(name).parts
        return parts[:2] == ("Engine", "ThirdParty") and ".." not in parts

    if zipfile.is_zipfile(path):
        with zipfile.ZipFile(path) as bundle:
            for name in bundle.namelist():
                if dependency(name):
                    bundle.extract(name, project)
    else:
        with tarfile.open(path, "r:gz") as bundle:
            bundle.extractall(
                project,
                members=(m for m in bundle if dependency(m.name)),
                filter="data",
            )
    if not (project / "Engine/ThirdParty/LuaSF/CMakeLists.txt").is_file():
        raise SystemExit("The Source template is missing LuaSF.")


def install(archives):
    temp = Path(os.environ["RUNNER_TEMP"])
    project = Path(os.environ["GITHUB_WORKSPACE"])
    with tarfile.open(download(archives["tools"], temp), "r:gz") as bundle:
        bundle.extractall(temp / "ludork", filter="data")
    restore_source(download(archives["source"], temp), project)
    toolchain = temp / "ludork/BuildTools/Toolchain"
    suffix = ".exe" if os.name == "nt" else ""
    subprocess.run(
        [toolchain / f"ludork-pack{suffix}", "content", "validate-blueprints", project],
        check=True,
    )
    subprocess.run(
        [toolchain / f"ludork-assets{suffix}", "ui-assets", "generate", project],
        check=True,
    )


if __name__ == "__main__":
    if sys.argv[1] == "select":
        with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as output:
            print("archives=" + json.dumps(select(PLATFORMS)), file=output)
    else:
        platform = sys.argv[2]
        platforms = (platform,) if platform == "windows-x64" else PLATFORMS
        archive = os.environ.get("ARCHIVE")
        install(json.loads(archive) if archive else select(platforms)[platform])
