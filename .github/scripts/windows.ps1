$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$packages = @(Get-ChildItem -Directory -LiteralPath "$env:RUNNER_TEMP/dist")
if ($packages.Count -ne 1) { throw 'Expected one Windows game directory.' }
$game = $packages[0].FullName
$executables = @("$game/Main.exe", "$game/Binaries/Main.exe")
foreach ($file in $executables + @("$game/Assets.ldpak", "$game/Data.ldpak", "$game/Scripts.ldpak")) {
    if ((Get-Item -LiteralPath $file).Length -eq 0) { throw "Empty file: $file" }
}
if (-not (Get-ChildItem -File -Path "$game/Binaries/*.dll")) { throw 'Missing Windows runtime DLLs.' }

"PACKAGE_PATH=$game" >> $env:GITHUB_ENV
