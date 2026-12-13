"""Create the same preconfigured deployment archive as Ludork's Server target."""

import json
import os
import re
import subprocess
import tarfile
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PROJECT = "50FUCK"


def package():
    env = os.environ.copy()
    settings = {"project": PROJECT}
    for field, name in (("key", "LUDORK_SERVER_KEY"), ("password", "LUDORK_SERVER_PASSWORD")):
        value = env.pop(name, "")
        if not value:
            raise SystemExit(f"Missing repository secret: {name}")
        settings[field] = value

    config = json.loads((ROOT / "Main.proj").read_text(encoding="utf-8-sig"))
    version = config["packaging"]["version"]
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise SystemExit("Invalid packaging.version in Main.proj")
    output = Path(os.environ["RUNNER_TEMP"]) / f"{PROJECT}-Server-{version}.tar.gz"
    with tempfile.TemporaryDirectory() as work:
        stage = Path(work).resolve() / "LudorkServer"
        subprocess.run(
            ["node", "tools/project.mjs", "pack", stage],
            cwd=ROOT / "Server",
            env=env,
            input=json.dumps(settings).encode(),
            check=True,
        )
        required = {
            "config/projects.json", "package.json", "package-lock.json", "start.sh", "start.bat",
            "backend/main.js", "backend/management.js", "backend/lua-worker.js",
            "frontend/index.html", "tools/start.mjs", f"projects/{PROJECT.encode().hex()}/Main.lua",
        }
        with tarfile.open(output, "w:gz") as archive:
            for path in sorted(stage.rglob("*")):
                relative = path.relative_to(stage)
                if path.is_symlink() or set(relative.parts) & {"data", "logs", "node_modules", ".git", ".env"}:
                    raise SystemExit(f"Unexpected server package entry: {relative}")
                if path.is_dir():
                    continue
                if not path.is_file():
                    raise SystemExit(f"Invalid server package file: {relative}")
                required.discard(relative.as_posix())
                archive.add(path, f"LudorkServer/{relative.as_posix()}", recursive=False)
        if required:
            raise SystemExit(f"Missing server package files: {sorted(required)}")

    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as result:
        print(f"archive={output}", file=result)


if __name__ == "__main__":
    package()
