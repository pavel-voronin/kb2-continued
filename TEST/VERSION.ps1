#Requires -Version 7.2
param([Parameter(Mandatory)][string]$Work)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
# Start with the previous build and its generated include to catch stale output.
if (Test-Path -LiteralPath $Work) { throw 'Use a new directory for the version test.' }
Copy-Item -LiteralPath (Join-Path $root 'WEB/.build/dev/build') -Destination $Work -Recurse
$log = Join-Path $Work 'CHANGELOG.md'
$source = Join-Path $Work 'SRC/KBHELP.PAS'
$before = (Get-FileHash -LiteralPath $source).Hash
$fixture = @'
# History
~~~text
## 9.9.9 - 2026-01-03
~~~
## 2.10.3-rc.4 - 2026-01-02
- New
## 2.10.2 - 2026-01-01
- Old
'@
[IO.File]::WriteAllText($log, $fixture.Replace("`r", ''))
& "$PSScriptRoot/HOST/dos.ps1" -Commands 'call BUILD.BAT' -Work $Work -Core normal -TimeoutSeconds 120
if (!(Test-Path "$Work/SRC/BUILD.OK")) { throw 'The new version did not compile.' }
$exe = [Text.Encoding]::GetEncoding(866).GetString([IO.File]::ReadAllBytes("$Work/SRC/DIST/KB2.EXE"))
if (!$exe.Contains('KB2, версия 2.10.3-rc.4') -or !$exe.Contains('Игpа КВ2, веpс.1.00')) {
    throw 'Incorrect credits in the rebuilt game.'
}
if ((Get-FileHash -LiteralPath $source).Hash -ne $before) { throw 'The build changed KBHELP.PAS.' }

[IO.File]::WriteAllText($log, '# No version')
& "$PSScriptRoot/HOST/dos.ps1" -Commands 'call BUILD.BAT' -Work $Work -Core normal -TimeoutSeconds 120
if (!(Test-Path "$Work/SRC/BUILD.ERR") -or (Test-Path "$Work/SRC/BUILD.OK") -or (Test-Path "$Work/SRC/KBVER.INC")) {
    throw 'A missing version must stop the build without reusing the previous include.'
}
Write-Host 'PASS: DOS credits use the first release heading and keep the original version.'
