# Prueft install-probe.ps1 und uninstall-probe.ps1 in einem Wegwerf-Profil (der echte Mod-Ordner dieses PCs
# bleibt unberuehrt). Muster: check-installer.ps1 von FS25_Auftragsketten.
#   .\tools\check-installer-probe.ps1 -Zip <Pfad zu FS25_HWProbe.zip>   ohne Netz: die zwei Web-Aufrufe werden
#                                                                         durch lokale Attrappen ersetzt
#   .\tools\check-installer-probe.ps1 -Online                            echt: Skripte von GitHub main, echte Version
param([switch]$Online, [string]$Zip)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$raw = 'https://raw.githubusercontent.com/VitaCuraHUB/FS25_Hofwirtschaft/main/'
function Hole([string]$datei) {
    if ($Online) { return [string](Invoke-WebRequest -Uri ($raw + $datei) -UseBasicParsing).Content }
    return [IO.File]::ReadAllText((Join-Path $PSScriptRoot ('..\' + $datei)))
}
$profLine = "`$profil = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games\FarmingSimulator2025'"
$test = Join-Path $env:TEMP ('hw-installtest-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $test | Out-Null
$fehler = @()
function Lauf([string]$datei, [string]$profilOrdner) {
    $code = Hole $datei
    if (-not $code.Contains($profLine)) { throw "Profilzeile in $datei nicht gefunden - Pruefung anpassen." }
    $code = $code.Replace($profLine, "`$profil = '$profilOrdner'")
    if (-not $Online -and $datei -eq 'install-probe.ps1') {
        $quelle = (Resolve-Path $Zip).Path
        $mock = "function Invoke-RestMethod { [pscustomobject]@{ tag_name = 'probe-0.1.0.0'; assets = @([pscustomobject]@{ name = 'FS25_HWProbe.zip'; digest = ''; browser_download_url = 'lokal' }) } }`n" +
                "function Invoke-WebRequest { param(`$Uri, `$OutFile, [switch]`$UseBasicParsing) Copy-Item '$quelle' `$OutFile -Force }`n"
        $code = $mock + $code
    }
    return (& ([scriptblock]::Create($code)) *>&1 | Out-String).Trim()
}
try {
    if (-not $Online -and -not $Zip) { throw 'Ohne -Online bitte -Zip <Pfad> angeben.' }
    $soll = 'D8289CB32048F69089064EAA8ACCAAD71E27684642251BD94AC7A0D77017A07C'
    $ziel = Join-Path $test 'mods\FS25_HWProbe.zip'

    $o = Lauf 'install-probe.ps1' $test; "1 Installieren:`n$o"
    if (-not (Test-Path $ziel) -or (Get-FileHash $ziel -Algorithm SHA256).Hash -ne $soll) { $fehler += 'Installieren: Datei fehlt oder Hash falsch' }
    $o = Lauf 'install-probe.ps1' $test; "2 Wiederholen:`n$o"
    if ($o -notmatch 'schon installiert') { $fehler += 'Wiederholen: meldet nicht "schon installiert"' }
    [IO.File]::WriteAllText($ziel, 'kaputt')
    $o = Lauf 'install-probe.ps1' $test; "3 Beschaedigte Datei ersetzen:`n$o"
    if ((Get-FileHash $ziel -Algorithm SHA256).Hash -ne $soll) { $fehler += 'Beschaedigte Datei wurde nicht ersetzt' }
    $o = Lauf 'uninstall-probe.ps1' $test; "4 Entfernen:`n$o"
    if (Test-Path $ziel) { $fehler += 'Entfernen: Datei ist noch da' }
    $o = Lauf 'uninstall-probe.ps1' $test; "5 Entfernen wiederholen:`n$o"
    if ($o -notmatch 'war nicht installiert') { $fehler += 'Entfernen wiederholen: falsche Meldung' }

    # Mod-Ordner per gameSettings.xml umgeleitet (wie beim Mitspieler-Sync)
    $um = Join-Path $test 'paket'
    [IO.File]::WriteAllText((Join-Path $test 'gameSettings.xml'), "<gameSettings><modsDirectoryOverride active=`"true`" directory=`"$um`"/></gameSettings>")
    $o = Lauf 'install-probe.ps1' $test; "6 Umgeleiteter Mod-Ordner:`n$o"
    if (-not (Test-Path (Join-Path $um 'FS25_HWProbe.zip'))) { $fehler += 'Umleitung: Datei liegt nicht im umgeleiteten Ordner' }
    $o = Lauf 'uninstall-probe.ps1' $test; "7 Entfernen aus dem umgeleiteten Ordner:`n$o"
    if (Test-Path (Join-Path $um 'FS25_HWProbe.zip')) { $fehler += 'Umleitung: Datei ist noch da' }

    $o = Lauf 'install-probe.ps1' (Join-Path $test 'gibtsnicht'); "8 Spiel nicht gefunden:`n$o"
    if ($o -notmatch 'nicht gefunden') { $fehler += 'Fehlendes Spiel: falsche Meldung' }
    if (-not $Online) {
        $falsch = Join-Path $test 'falsch.zip'; [IO.File]::WriteAllText($falsch, 'nicht die Probe'); $Zip = $falsch
        Remove-Item (Join-Path $test 'gameSettings.xml') -Force
        $o = Lauf 'install-probe.ps1' $test; "9 Falsche Datei (Hash stimmt nicht):`n$o"
        if ($o -notmatch 'beschaedigt' -or (Test-Path $ziel)) { $fehler += 'Falscher Hash wurde nicht abgewiesen' }
    }
} finally { Remove-Item $test -Recurse -Force }
''
if ($fehler.Count -eq 0) { 'INSTALLER OK' } else { $fehler | ForEach-Object { 'FEHLER: ' + $_ }; 'INSTALLER FEHLER'; exit 1 }
