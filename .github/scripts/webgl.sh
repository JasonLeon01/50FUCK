#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob

sites=("$RUNNER_TEMP"/dist/*-webgl)
[[ ${#sites[@]} == 1 ]] || { echo "Expected one WebGL package." >&2; exit 1; }
site=${sites[0]}
grep -Fxq 'LUDORK_ENABLE_VIRTUAL_JOYSTICK:BOOL=ON' build-web/CMakeCache.txt
for image in VirtualJoystickBase VirtualJoystickThumb; do
    test -s "build-web/resources/Assets/System/$image.png"
done
test -s build-web/resources/Scripts/Entry.luac
test -s "$site/index.html"
for ext in js data wasm; do
    files=("$site"/Main.*."$ext")
    [[ ${#files[@]} == 1 && -s "${files[0]}" ]]
    hash=$(shasum -a 256 "${files[0]}" | cut -c1-12)
    grep -Fq "\"Main.$ext\":\"Main.$hash.$ext\"" "$site/index.html"
    test -s "$site/Main.$hash.$ext"
done
echo "PACKAGE_PATH=$site" >> "$GITHUB_ENV"
