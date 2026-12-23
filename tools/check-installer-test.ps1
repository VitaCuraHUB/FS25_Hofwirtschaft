# Prueft install-test.ps1 und uninstall-test.ps1 (mit -Release: install.ps1 und uninstall.ps1) in einem Wegwerf-Profil (der echte Mod-Ordner dieses PCs
# bleibt unberuehrt). Muster: check-installer.ps1 von FS25_Auftragsketten.
#   .\tools\check-installer-test.ps1 [-Zip <Pfad>]   ohne Netz (Vorgabe: dist\FS25_Hofwirtschaft.zip): die zwei Web-Aufrufe werden
#                                                                         durch lokale Attrappen ersetzt
#   .\tools\check-installer-test.ps1 -Online                            echt: Skripte von GitHub main, echte Version
param([switch]$Online, [string]$Zip, [switch]$Release)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$raw = 'https://raw.githubusercontent.com/VitaCuraHUB/FS25_Hofwirtschaft/main/'
function Hole([string]$datei) {
    if ($Release) { $datei = $datei -replace '-test\.ps1$', '.ps1' }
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
    if (-not $Online -and $datei -eq 'install-test.ps1') {
        $quelle = (Resolve-Path $Zip).Path
        $mock = "function Invoke-RestMethod { [pscustomobject]@{ tag_name = 'test'; assets = @([pscustomobject]@{ name = 'FS25_Hofwirtschaft.zip'; digest = ''; browser_download_url = 'lokal' }) } }`n" +
                "function Invoke-WebRequest { param(`$Uri, `$OutFile, [switch]`$UseBasicParsing) Copy-Item '$quelle' `$OutFile -Force }`n"
        $code = $mock + $code
    }
    return (& ([scriptblock]::Create($code)) *>&1 | Out-String).Trim()
}
try {
    if (-not $Online -and -not $Zip) { $Zip = Join-Path $PSScriptRoot '..\dist\FS25_Hofwirtschaft.zip' }
    # Soll-Hash und Tag stehen im Installer selbst (zwei Zeilen, von tools\build.ps1 eingetragen)
    $inst = Hole 'install-test.ps1'
    if ($inst -notmatch "\`$soll = '([0-9A-F]{64})'") { throw 'Hash-Zeile im Installer nicht gefunden.' }
    $soll = $Matches[1]
    if ($inst -notmatch "\`$tag = '((?:test-|v)[0-9.]+)'") { throw 'Tag-Zeile im Installer nicht gefunden.' }
    "Installer erwartet $($Matches[1]), SHA-256 $soll"
    if (-not $Online -and (Get-FileHash $Zip -Algorithm SHA256).Hash -ne $soll) { throw "Die Zip $Zip passt nicht zum Hash im Installer - erst tools\build.ps1 laufen lassen." }
    $ziel = Join-Path $test 'mods\FS25_Hofwirtschaft.zip'
    New-Item -ItemType Directory -Path (Join-Path $test 'mods') | Out-Null
    [IO.File]::WriteAllText((Join-Path $test 'mods\FS25_HWProbe.zip'), 'alte Probe')

    $o = Lauf 'install-test.ps1' $test; "1 Installieren:`n$o"
    if (-not (Test-Path $ziel) -or (Get-FileHash $ziel -Algorithm SHA256).Hash -ne $soll) { $fehler += 'Installieren: Datei fehlt oder Hash falsch' }
    if (Test-Path (Join-Path $test 'mods\FS25_HWProbe.zip')) { $fehler += 'Die alte Test-Probe wurde nicht entfernt' }
    $o = Lauf 'install-test.ps1' $test; "2 Wiederholen:`n$o"
    if ($o -notmatch 'schon installiert') { $fehler += 'Wiederholen: meldet nicht "schon installiert"' }
    [IO.File]::WriteAllText($ziel, 'kaputt')
    $o = Lauf 'install-test.ps1' $test; "3 Beschaedigte Datei ersetzen:`n$o"
    if ((Get-FileHash $ziel -Algorithm SHA256).Hash -ne $soll) { $fehler += 'Beschaedigte Datei wurde nicht ersetzt' }
    $o = Lauf 'uninstall-test.ps1' $test; "4 Entfernen:`n$o"
    if (Test-Path $ziel) { $fehler += 'Entfernen: Datei ist noch da' }
    $o = Lauf 'uninstall-test.ps1' $test; "5 Entfernen wiederholen:`n$o"
    if ($o -notmatch 'war nicht installiert') { $fehler += 'Entfernen wiederholen: falsche Meldung' }

    # Mod-Ordner per gameSettings.xml umgeleitet (wie beim Mitspieler-Sync)
    $um = Join-Path $test 'paket'
    [IO.File]::WriteAllText((Join-Path $test 'gameSettings.xml'), "<gameSettings><modsDirectoryOverride active=`"true`" directory=`"$um`"/></gameSettings>")
    $o = Lauf 'install-test.ps1' $test; "6 Umgeleiteter Mod-Ordner:`n$o"
    if (-not (Test-Path (Join-Path $um 'FS25_Hofwirtschaft.zip'))) { $fehler += 'Umleitung: Datei liegt nicht im umgeleiteten Ordner' }
    $o = Lauf 'uninstall-test.ps1' $test; "7 Entfernen aus dem umgeleiteten Ordner:`n$o"
    if (Test-Path (Join-Path $um 'FS25_Hofwirtschaft.zip')) { $fehler += 'Umleitung: Datei ist noch da' }

    $o = Lauf 'install-test.ps1' (Join-Path $test 'gibtsnicht'); "8 Spiel nicht gefunden:`n$o"
    if ($o -notmatch 'nicht gefunden') { $fehler += 'Fehlendes Spiel: falsche Meldung' }
    if (-not $Online) {
        $falsch = Join-Path $test 'falsch.zip'; [IO.File]::WriteAllText($falsch, 'nicht die Mod'); $Zip = $falsch
        Remove-Item (Join-Path $test 'gameSettings.xml') -Force
        $o = Lauf 'install-test.ps1' $test; "9 Falsche Datei (Hash stimmt nicht):`n$o"
        if ($o -notmatch 'beschaedigt' -or (Test-Path $ziel)) { $fehler += 'Falscher Hash wurde nicht abgewiesen' }
    }
} finally { Remove-Item $test -Recurse -Force }
''
if ($fehler.Count -eq 0) { 'INSTALLER OK' } else { $fehler | ForEach-Object { 'FEHLER: ' + $_ }; 'INSTALLER FEHLER'; exit 1 }
