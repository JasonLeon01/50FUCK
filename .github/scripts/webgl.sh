#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob

sites=("$RUNNER_TEMP"/dist/*-webgl)
[[ ${#sites[@]} == 1 ]] || { echo "Expected one WebGL package." >&2; exit 1; }
site=${sites[0]}
grep -Fxq 'LUDORK_ENABLE_VIRTUAL_JOYSTICK:BOOL=OFF' build-web/CMakeCache.txt
grep -Eq '^LUDORK_ENABLE_H5MOTA_API:[^=]+=ON$' build-web/CMakeCache.txt
test -s build-web/resources/Scripts/Entry.luac
test -s "$site/main.js"
grep -Fq '"name":"51_FUCK"' "$site/index.html"
test "$(grep -c '^main.floors.MT' "$site/project/floors.min.js")" -eq 51
echo "PACKAGE_PATH=$site" >> "$GITHUB_ENV"
