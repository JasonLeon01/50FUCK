"""Use a reviewed Ludork Resource Cleanup scan for player package staging."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
KEEP = "EditorCache/ResourceCleanupKeep.list"
REPORT = HERE / "exclusions.json"
INPUTS = ("Assets", "Data", "Scripts", "Application", "Engine", "Main.proj", KEEP)


def inventory():
    # Ignore local build products and normalize Windows checkout line endings.
    names = subprocess.check_output(
        ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", *INPUTS],
        cwd=ROOT,
    ).decode("utf-8").split("\0")
    # A source upgrade can remove tracked files before the changes are staged.
    deleted = subprocess.check_output(
        ["git", "ls-files", "-z", "--deleted", "--", *INPUTS], cwd=ROOT,
    ).decode("utf-8").split("\0")
    files = set(names).difference(deleted)
    if KEEP not in files:
        raise SystemExit(f"Missing {KEEP}")
    digest = hashlib.sha256()
    for name in sorted(files):
        path = ROOT / name
        if not path.is_file() or path.is_symlink() or path.resolve() != path:
            raise SystemExit(f"Missing or linked package input: {name}")
        content = path.read_bytes()
        if b"\0" not in content[:8000]:
            content = content.replace(b"\r\n", b"\n")
        digest.update(name.encode("utf-8") + b"\0" + hashlib.sha256(content).digest())
    return files, digest.hexdigest()


def report_hash(fingerprint, paths):
    return hashlib.sha256("\n".join([fingerprint, *paths]).encode("utf-8")).hexdigest()


def scan(ludork, editor):
    if editor is None:
        editor = ludork / "bin/Debug/net9.0"
        if sys.platform == "darwin":
            editor /= "Ludork.app/Contents/MacOS"
        editor /= "Ludork.dll"
    if not editor.is_file():
        raise SystemExit(f"Build Ludork first or pass --editor <Ludork.dll>: {editor}")
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(
            ["dotnet", "build", HERE / "Scan.csproj", "--artifacts-path", tmp, "--verbosity", "quiet"],
            stdout=sys.stderr, check=True,
        )
        result = subprocess.check_output(
            ["dotnet", Path(tmp) / "bin/Scan/debug/Scan.dll", ROOT, ludork, editor.resolve()]
        )
    report = json.loads(result)
    if report["Issues"]:
        raise SystemExit(f'Incomplete Ludork scan: {report["Issues"]}')
    return {item["RelativePath"] for item in report["Candidates"]}


def validate(paths, files):
    keep = (ROOT / KEEP).read_text(encoding="utf-8-sig").splitlines()
    for name in paths:
        if (
            name not in files or not name.startswith(("Assets/", "Data/"))
            or name != name.strip() or len(name.splitlines()) != 1 or "\\" in name
            or any(name == p or name.startswith(p + "/") for p in keep)
        ):
            raise SystemExit(f"Invalid or protected exclusion: {name!r}")


def windows_paths(paths):
    # cmd.exe drops long inherited variables. Only collapse complete leaf folders.
    result = set(paths)
    parents = {name.rsplit("/", 1)[0] for name in paths}
    for folder in sorted(parents):
        if not folder.startswith(("Assets/Characters/", "Data/Blueprints/")):
            continue
        children = {folder + "/" + child.name for child in (ROOT / folder).iterdir()}
        if len(children) > 1 and children <= result:
            result.difference_update(children)
            result.add(folder)
    # If a future report no longer fits, keep the smallest loose files in the package.
    length = len("\n".join(result).encode("utf-16-le")) // 2
    if length > 8100:
        sizes = {p: (ROOT / p).stat().st_size for p in result if p in paths}
        for name in sorted(sizes, key=lambda p: (sizes[p], p)):
            result.remove(name)
            length -= len(name.encode("utf-16-le")) // 2 + 1
            if length <= 8100:
                break
        print("::warning::Windows batch limit reached. Some optional resources will be kept.",
              file=sys.stderr)
        if length > 8100:
            return []
    return sorted(result)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--refresh", type=Path, metavar="LUDORK", help="rescan with a Ludork checkout")
    mode.add_argument("--github", action="store_true", help="set exclusions for later Actions steps")
    parser.add_argument("--editor", type=Path, help="built Ludork.dll for --refresh")
    args = parser.parse_args()
    files, fingerprint = inventory()
    if args.refresh:
        paths = sorted(scan(args.refresh.resolve(), args.editor) & files)
        if inventory()[1] != fingerprint:
            raise SystemExit("Inputs changed during scan. Run again.")
        validate(paths, files)
        report = {"sha256": report_hash(fingerprint, paths), "exclude": paths}
        REPORT.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    else:
        report = json.loads(REPORT.read_text(encoding="utf-8"))
        paths = report["exclude"]
        if report["sha256"] != report_hash(fingerprint, paths):
            print("::warning::Resource cleanup scan is stale. Keeping all resources. Refresh with "
                  "python Tools/ResourceCleanup/cleanup.py --refresh <Ludork>", file=sys.stderr)
            paths = []
        else:
            validate(paths, files)

    size = sum((ROOT / p).stat().st_size for p in paths)
    print(f"Ludork package exclusions: {len(paths)} files ({size:,} bytes)", file=sys.stderr)
    if os.name == "nt" and not args.refresh:
        paths = windows_paths(paths)
    if args.github:
        with open(os.environ["GITHUB_ENV"], "a", encoding="utf-8", newline="\n") as env:
            print("LUDORK_PACK_EXCLUDED_FILES<<END_LUDORK_FILES", *paths, "END_LUDORK_FILES",
                  sep="\n", file=env)
    elif not args.refresh:
        sys.stdout.buffer.write("\n".join(paths).encode("utf-8"))


if __name__ == "__main__":
    main()
