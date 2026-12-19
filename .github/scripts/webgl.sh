#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob

sites=("$RUNNER_TEMP"/dist/*-webgl)
[[ ${#sites[@]} == 1 ]] || { echo "Expected one WebGL package." >&2; exit 1; }
site=${sites[0]}
grep -Fxq 'LUDORK_ENABLE_VIRTUAL_JOYSTICK:BOOL=OFF' build-web/CMakeCache.txt
test -s build-web/resources/Scripts/Entry.luac
python3 Tools/WebGL/prepare.py "$site"
test -s "$site/main.js"
echo "PACKAGE_PATH=$site" >> "$GITHUB_ENV"
