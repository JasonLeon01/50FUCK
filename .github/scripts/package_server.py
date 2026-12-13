"""Create the same preconfigured deployment archive as Ludork's Server target."""

import json
import os
import re
import subprocess
import tarfile
import tempfile
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[2]
PROJECT = "50FUCK"


def package():
    env = os.environ.copy()
    url = env.pop("LUDORK_SERVER_URL", "")
    if not url and env.get("GITHUB_REF", "").startswith("refs/tags/v"):
        raise SystemExit("Missing repository secret: LUDORK_SERVER_URL")
    if url:
        try:
            endpoint = urlsplit(url)
            valid = (
                endpoint.scheme in ("http", "https") and endpoint.hostname
                and endpoint.port != 0 and not endpoint.netloc.endswith(":")
                and endpoint.username is None and endpoint.path in ("", "/")
                and not any(char in url for char in "?#\\")
                and not any(ord(char) <= 32 or ord(char) == 127 for char in url)
            )
        except ValueError:
            valid = False
        if not valid:
            raise SystemExit("LUDORK_SERVER_URL must be http(s)://host[:port] without a project path")

    settings = {"project": PROJECT}
    for field, name in (("gamePort", "LUDORK_SERVER_PORT"), ("managementPort", "LUDORK_SERVER_MANAGEMENT_PORT")):
        value = env.pop(name, "")
        if not re.fullmatch(r"[0-9]{1,5}", value) or not 1 <= int(value) <= 65535:
            raise SystemExit(f"{name} must be a port number from 1 to 65535")
        settings[field] = int(value)
    if settings["gamePort"] == settings["managementPort"]:
        raise SystemExit("LUDORK_SERVER_PORT and LUDORK_SERVER_MANAGEMENT_PORT must be different")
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
        project_config = json.loads((stage / "config/project.json").read_text(encoding="utf-8"))
        if any(project_config.get(name) != settings[name] for name in ("project", "gamePort", "managementPort")):
            raise SystemExit("The packaged project or ports do not match the requested settings")

        required = {
            "config/project.json", "package.json", "package-lock.json", "start.sh", "start.bat",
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
