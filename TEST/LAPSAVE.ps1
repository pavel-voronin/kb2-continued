#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
. (Join-Path $root 'RELEASE/game.ps1')
$work = Join-Path ([IO.Path]::GetTempPath()) ('kb2-lapsave-' + [guid]::NewGuid().ToString('N'))
$dist = Join-Path $work 'SRC/DIST'

function Invoke-SaveTest([string]$Name, [string]$Options) {
    $commands = @"
cd SRC
..\PASCAL\TPC.EXE LAPSAVE.PAS /B /ULAPLAND $Options > SAVE.LOG
if errorlevel 1 exit
cd DIST
..\LAPSAVE.EXE
if errorlevel 1 exit
echo OK>$Name.OK
"@
    & "$PSScriptRoot/HOST/dos.ps1" -Commands $commands -Work $work -TimeoutSeconds 120
    if (Test-Path "$dist/SAVE.ERR") { throw (Get-Content "$dist/SAVE.ERR" -Raw) }
    if (!(Test-Path "$dist/$Name.OK")) { throw "$Name failed. $(Get-Content "$work/SRC/SAVE.LOG" -Raw)" }
}

function Test-GameBuild([bool]$Seasonal) {
    if (!(Test-Path "$work/SRC/BUILD.OK")) { throw (Get-Content "$work/SRC/GAME.LOG" -Raw) }
    $exe = [Text.Encoding]::GetEncoding(866).GetString([IO.File]::ReadAllBytes("$dist/KB2.EXE"))
    if ($exe.Contains('LAPWIN.PIC') -ne $Seasonal -or $exe.Contains('LAPTOWN.PIC') -ne $Seasonal -or !$exe.Contains('СПАСИТЕЛЬ НОВОГО ГОДА')) {
        throw 'Incorrect event or title in KB2.EXE.'
    }
}

try {
    # Rebuild in a private copy. The other native tests use the seasonal executable.
    Copy-Item -LiteralPath "$root/WEB/.build/dev/build" -Destination $work -Recurse
    Copy-Item -LiteralPath "$PSScriptRoot/SCENARIOS/LAPSAVE.PAS" -Destination "$work/SRC"
    Test-GameBuild $true
    Copy-PortableGame "$work/SRC" "$work/winter" $false
    Invoke-SaveTest 'NORTH' '/DLAPLAND'
    # Reuse the seasonal output, but require the plain build to work without event sources.
    Rename-Item -LiteralPath "$work/SRC/LAPLAND" -NewName 'OFF'
    & "$PSScriptRoot/HOST/dos.ps1" -Commands (Get-GameBuildCommand $true) -Work $work -TimeoutSeconds 120
    Test-GameBuild $false
    $left = Get-ChildItem -LiteralPath $dist -File -Recurse -Filter 'LAP*'
    if ($left) { throw "Seasonal files in plain build: $($left.Name)" }
    Copy-PortableGame "$work/SRC" "$work/plain" $true
    & node "$PSScriptRoot/PLAIN.cjs" "$work/plain" "$dist/WON.DAT"
    if ($LASTEXITCODE) { throw 'Plain web game failed.' }
    Invoke-SaveTest 'PLAIN' ''

    foreach ($pair in @('NORTH', 'RELOAD'), @('TITLE', 'AGAIN')) {
        if ((Get-FileHash "$dist/$($pair[0]).DAT").Hash -ne (Get-FileHash "$dist/$($pair[1]).DAT").Hash) {
            throw "Save changed after reload. $pair"
        }
    }
    foreach ($pair in @('NORTH', 'HOME'), @('WON', 'TITLE')) {
        $season = [IO.File]::ReadAllBytes("$dist/$($pair[0]).DAT")
        $plain = [IO.File]::ReadAllBytes("$dist/$($pair[1]).DAT")
        $size = [BitConverter]::ToUInt16($season, $season.Length - 2)
        if ($plain.Length + $size + 7 -ne $season.Length -or $season.Length -gt 46800 -or
            [Text.Encoding]::ASCII.GetString($season, $plain.Length, 4) -cne 'KB2X' -or
            [Convert]::ToHexString($season, 0, $plain.Length) -cne [Convert]::ToHexString($plain)) {
            throw "The plain build must remove only the event section. $pair"
        }
    }
    $homeSave = [IO.File]::ReadAllBytes("$dist/HOME.DAT")
    $title = [IO.File]::ReadAllBytes("$dist/TITLE.DAT")
    $section = [Text.Encoding]::ASCII.GetBytes('KB2T') + @(1, 1, 1, 0)
    if ([Convert]::ToHexString($title) -cne [Convert]::ToHexString([byte[]]($homeSave + $section))) {
        throw 'Only the permanent title section can change after WinLapland.'
    }
    Write-Host 'PASS Lapland saves and permanent title in both DOS builds'
} finally {
    if (Test-Path -LiteralPath $work) {
        if ((Resolve-Path -LiteralPath $work).Path -ne $work) { throw "Unexpected test directory $work" }
        Remove-Item -LiteralPath $work -Recurse -Force
    }
}
