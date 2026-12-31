# The DOS batch file owns the compiler flags. Both hosts pass the same mode.
function Get-GameBuildCommand([bool]$Plain) {
    if ($Plain) { return 'call BUILD.BAT PLAIN' }
    return 'call BUILD.BAT'
}

function Copy-PortableGame([string]$Source, [string]$Destination, [bool]$Plain) {
    $game = Join-Path $source 'DIST'
    $required = @('KB2.EXE','KB2.DOC','MAPS.TXT','MUSIC/RAVNOLES.MUS','MUSIC/ZASTAVA.MUS','MUSIC/TOWN.MUS')
    $lists = @(Join-Path $source 'PACK.LST')
    if (!$Plain) {
        $lists += Join-Path $source 'LAPLAND/PACK.LST'
        $required += 'MUSIC/LAPSNOW.MUS','MUSIC/LAPWIN.MUS','MUSIC/LAPJOY.MUS','LAPFLAKE.PIC','LAPSTONE.PIC',
            'LAPENEMY.PIC','LAPMOUNT.PIC','LAPOBJ1.PIC','LAPOBJ2.PIC','LAPSAND.PIC','LAPWATER.PIC','LAPWOOD.PIC'
    }
    foreach ($entry in Get-Content -LiteralPath $lists) {
        if ($entry -match '^([TSF])\s+(\w+)\s+\d+\s*$') {
            $required += if ($Matches[1] -eq 'F') { 'KB2.FNT' } else { $Matches[2] + '.PIC' }
        }
    }
    foreach ($name in $required) {
        if (-not (Test-Path -LiteralPath (Join-Path $game $name))) {
            throw "Incomplete game distribution: $name"
        }
    }
    Copy-Item -LiteralPath $game -Destination $Destination -Recurse
}
