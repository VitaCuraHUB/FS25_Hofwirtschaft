# Baut dist\FS25_Hofwirtschaft.zip (Dateien an der Zip-Wurzel, Schraegstriche) und nennt die SHA-256.
# Vorher Pruefungen - bei jedem Fehler Abbruch, es entsteht keine Zip:
#   1 Version: modDesc.xml gegen HW.VERSION
#   2 ID-Tabelle: scripts\core\HWIds.lua gegen tests\ids-erwartet.txt (keine ID geaendert, keine fehlt, keine doppelt)
#   3 Nicht-ASCII in Lua-Dateien
#   4 modDesc: jede sourceFile-Datei vorhanden, jede Kern-Datei eingetragen
#   5 Texte: l10n\parts\<modul>_de.xml + _en.xml zusammenfuegen; doppelte Schluessel, falsches Kuerzel,
#     de/en nicht gleich -> Abbruch
#   6 Offline-Tests (tests\run.py), wenn die Lua-Umgebung da ist. Abschalten: -OhneTests
# Aufruf: powershell -ExecutionPolicy Bypass -File tools\build.ps1 [-NurPruefen] [-OhneTests]
param([switch]$NurPruefen, [switch]$OhneTests)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$name = 'FS25_Hofwirtschaft'
function Fehler([string]$text) { throw "BUILD ABGEBROCHEN: $text" }
function Lies([string]$rel) { [IO.File]::ReadAllText((Join-Path $root $rel), [Text.Encoding]::UTF8) }

# 1 Version
$modDesc = Lies 'modDesc.xml'
if ($modDesc -notmatch '<version>([0-9.]+)</version>') { Fehler 'keine Version in modDesc.xml' }
$modVersion = $Matches[1]
$hw = Lies 'scripts\core\HW.lua'
if ($hw -notmatch 'VERSION\s*=\s*"([0-9.]+)"') { Fehler 'HW.VERSION nicht gefunden' }
$hwVersion = $Matches[1]
if ($modVersion -ne ($hwVersion + '.0')) { Fehler "Version ungleich: modDesc $modVersion, HW.VERSION $hwVersion (erwartet $hwVersion.0)" }

# 2 ID-Tabelle
$idPattern = '^\s*\{\s*id\s*=\s*(\d+),\s*art\s*=\s*"(\w+)",\s*modul\s*=\s*"(\w+)",\s*baustein\s*=\s*"(\w+)",\s*key\s*=\s*"(\w+)"\s*\},\s*$'
$ist = @()
foreach ($line in ((Lies 'scripts\core\HWIds.lua') -split "`r?`n")) {
    if ($line -match $idPattern) { $ist += ('{0};{1};{2};{3};{4}' -f $Matches[1], $Matches[2], $Matches[3], $Matches[4], $Matches[5]) }
    elseif ($line -match '^\s*\{\s*id\s*=') { Fehler "ID-Zeile in HWIds.lua hat nicht das feste Format: $line" }
}
$soll = @((Lies 'tests\ids-erwartet.txt') -split "`r?`n" | Where-Object { $_.Trim() -ne '' })
if ($ist.Count -eq 0) { Fehler 'keine IDs in HWIds.lua gefunden' }
$ids = $ist | ForEach-Object { ($_ -split ';')[0] }
$keys = $ist | ForEach-Object { ($_ -split ';')[4] }
if (@($ids | Sort-Object -Unique).Count -ne $ids.Count) { Fehler 'doppelte ID in HWIds.lua' }
if (@($keys | Sort-Object -Unique).Count -ne $keys.Count) { Fehler 'doppelter Schluessel in HWIds.lua' }
$diff = Compare-Object -ReferenceObject $soll -DifferenceObject $ist
if ($diff) {
    $text = ($diff | ForEach-Object { $(if ($_.SideIndicator -eq '<=') { 'nur in ids-erwartet.txt: ' } else { 'nur in HWIds.lua: ' }) + $_.InputObject }) -join "`n  "
    Fehler "ID-Tabelle weicht von tests\ids-erwartet.txt ab (IDs werden nie geaendert oder wiederverwendet):`n  $text"
}
foreach ($z in $ist) {
    $t = $z -split ';'; $n = [int]$t[0]
    if ($t[1] -eq 'policy' -and ($n -lt 1001 -or $n -gt 1099)) { Fehler "Richtlinien-ID ausserhalb 1001-1099: $z" }
    if ($t[1] -eq 'scheme' -and ($n -lt 1101 -or $n -gt 1199)) { Fehler "Programm-ID ausserhalb 1101-1199: $z" }
}

# 3 Nicht-ASCII in Lua
$luaFiles = Get-ChildItem (Join-Path $root 'scripts') -Recurse -Filter *.lua
foreach ($f in $luaFiles) {
    $b = [IO.File]::ReadAllBytes($f.FullName)
    for ($i = 0; $i -lt $b.Length; $i++) {
        if ($b[$i] -gt 127) {
            $zeile = 1; for ($j = 0; $j -lt $i; $j++) { if ($b[$j] -eq 10) { $zeile++ } }
            Fehler ("Nicht-ASCII-Zeichen in {0}, Zeile {1}" -f $f.FullName.Substring($root.Length + 1), $zeile)
        }
    }
}

# 4 modDesc gegen Dateien
$sources = [regex]::Matches($modDesc, '<sourceFile filename="([^"]+)"') | ForEach-Object { $_.Groups[1].Value }
foreach ($s in $sources) { if (-not (Test-Path (Join-Path $root ($s -replace '/', '\')))) { Fehler "modDesc nennt eine fehlende Datei: $s" } }
foreach ($f in Get-ChildItem (Join-Path $root 'scripts\core') -Filter *.lua) {
    if ($sources -notcontains ('scripts/core/' + $f.Name)) { Fehler "Kern-Datei fehlt in modDesc.xml: scripts/core/$($f.Name)" }
}

# 5 Texte zusammenfuegen
$kuerzel = @{ core = 'hw_core_'; jahrdialog = 'hw_jd_'; jahrfenster = 'hw_jf_'; jahrkarte = 'hw_jk_'; jahrtat = 'hw_jt_'; jahrreq = 'hw_jr_'; jahrbew = 'hw_jb_'; jahrmarke = 'hw_jm_'; rl = 'hw_rl_'; pg = 'hw_pg_'; pgl = 'hw_pgl_'; pgs = 'hw_pgs_'; amt = 'hw_amt_'; amtf = 'hw_amtf_'; bank = 'hw_bank_'; bankv = 'hw_bankv_'; btr = 'hw_btr_'; brett = 'hw_brett_'; brettleute = 'hw_brett_p_'; jahr = 'hw_jp_'; jahr2 = 'hw_jp_'; jahrui = 'hw_jp_ui_'; jahrspur = 'hw_jp_'; jahrfest = 'hw_jp_fest_' }
$parts = Join-Path $root 'l10n\parts'
$alle = @{}
foreach ($lang in 'de', 'en') {
    $seen = @{}; $lines = @()
    foreach ($f in Get-ChildItem $parts -Filter "*_$lang.xml" | Sort-Object Name) {
        $modul = $f.BaseName.Substring(0, $f.BaseName.Length - 3)
        if (-not $kuerzel.ContainsKey($modul)) { Fehler "unbekannte Text-Datei: l10n\parts\$($f.Name) (erlaubt: jahrdialog, jahrfenster, jahrkarte, jahrtat, jahrreq, jahrbew, jahrmarke, core, rl, pg, pgl, pgs, amt, amtf, bank, bankv, btr, brett, brettleute, jahr, jahr2, jahrui, jahrspur, jahrfest)" }
        try { $xml = [xml][IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8) } catch { Fehler "l10n\parts\$($f.Name) ist kein gueltiges XML: $($_.Exception.Message)" }
        $lines += "        <!-- $modul -->"
        foreach ($t in $xml.l10n.texts.text) {
            $k = [string]$t.name
            if (-not $k.StartsWith($kuerzel[$modul])) { Fehler "Textschluessel '$k' in $($f.Name) traegt nicht das Kuerzel $($kuerzel[$modul])" }
            if ($seen.ContainsKey($k)) { Fehler "doppelter Textschluessel '$k' ($($seen[$k]) und $($f.Name))" }
            $seen[$k] = $f.Name
            $lines += '        ' + $t.OuterXml
        }
    }
    $alle[$lang] = $seen
    $out = @('<?xml version="1.0" encoding="utf-8" standalone="no"?>', '<!-- ERZEUGT von tools\build.ps1 aus l10n\parts - nicht von Hand aendern -->', '<l10n>', '    <texts>') + $lines + @('    </texts>', '</l10n>')
    [IO.File]::WriteAllText((Join-Path $root "l10n\translation_$lang.xml"), ($out -join "`r`n") + "`r`n", (New-Object Text.UTF8Encoding($false)))
}
foreach ($k in $alle['de'].Keys) { if (-not $alle['en'].ContainsKey($k)) { Fehler "Textschluessel '$k' fehlt in en" } }
foreach ($k in $alle['en'].Keys) { if (-not $alle['de'].ContainsKey($k)) { Fehler "Textschluessel '$k' fehlt in de" } }

# 6 Offline-Tests
$python = 'C:\GameServer\tools\venv-lua\Scripts\python.exe'
if (-not $OhneTests) {
    if (Test-Path $python) {
        & $python -I (Join-Path $root 'tests\run.py') | Select-Object -Last 3 | ForEach-Object { Write-Host $_ }
        if ($LASTEXITCODE -ne 0) { Fehler 'Offline-Tests sind rot (Einzelheiten: tests\run.py direkt starten)' }
    } else {
        Write-Host "HINWEIS: Lua-Umgebung fehlt ($python) - Offline-Tests NICHT gelaufen."
    }
}

Write-Host ("Pruefungen gruen: Version {0}, {1} IDs, {2} Lua-Dateien, {3} Textschluessel" -f $modVersion, $ist.Count, $luaFiles.Count, $alle['de'].Count)
if ($NurPruefen) { return }

# Zip
$dist = Join-Path $root 'dist'
if (-not (Test-Path $dist)) { New-Item -ItemType Directory -Path $dist | Out-Null }
$zipPath = Join-Path $dist "$name.zip"
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
$files = @('modDesc.xml', 'icon_hofwirtschaft.dds')
$files += $luaFiles | Sort-Object FullName | ForEach-Object { $_.FullName.Substring($root.Length + 1) -replace '\\', '/' }
$files += 'l10n/translation_de.xml', 'l10n/translation_en.xml'
if (Test-Path (Join-Path $root 'gui')) { $files += Get-ChildItem (Join-Path $root 'gui') -File | Sort-Object Name | ForEach-Object { 'gui/' + $_.Name } }
if (Test-Path (Join-Path $root 'modelle')) { $files += Get-ChildItem (Join-Path $root 'modelle') -File | Sort-Object Name | ForEach-Object { 'modelle/' + $_.Name } }
if (Test-Path (Join-Path $root 'images')) { $files += Get-ChildItem (Join-Path $root 'images') -File | Sort-Object Name | ForEach-Object { 'images/' + $_.Name } }
$fs = [IO.File]::Open($zipPath, [IO.FileMode]::CreateNew)
$zip = New-Object IO.Compression.ZipArchive($fs, [IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($f in $files) {
        $entry = $zip.CreateEntry($f, [IO.Compression.CompressionLevel]::Optimal)
        $entry.LastWriteTime = [DateTimeOffset]'2026-01-01T00:00:00Z'   # wiederholbar
        $s = $entry.Open()
        $bytes = [IO.File]::ReadAllBytes((Join-Path $root ($f -replace '/', '\')))
        $s.Write($bytes, 0, $bytes.Length)
        $s.Close()
    }
} finally { $zip.Dispose(); $fs.Close() }
$hash = (Get-FileHash $zipPath -Algorithm SHA256).Hash
Write-Host ("{0}  {1} Dateien  {2:N0} Bytes" -f $zipPath, $files.Count, (Get-Item $zipPath).Length)
Write-Host ("SHA-256: " + $hash)

# Tag und Hash im passenden Installer eintragen (nur diese zwei Zeilen aendern sich je Version):
# Testversion (0.x.9y) in install-test.ps1, jede andere in install.ps1
$third = [int](($hwVersion -split '\.')[2])
if ($third -ge 90) { $instName = 'install-test.ps1'; $tagNeu = "test-$hwVersion" } else { $instName = 'install.ps1'; $tagNeu = "v$hwVersion" }
$inst = Join-Path $root $instName
if (Test-Path $inst) {
    $text = [IO.File]::ReadAllText($inst)
    $neu = [regex]::Replace($text, "\`$tag = '[a-z0-9.-]+'", "`$tag = '$tagNeu'")
    $neu = [regex]::Replace($neu, "\`$soll = '[0-9A-Fa-f]{64}'", "`$soll = '$hash'")
    if ($neu -ne $text) {
        [IO.File]::WriteAllText($inst, $neu, (New-Object Text.ASCIIEncoding))
        Write-Host "${instName}: Tag $tagNeu und Hash eingetragen (bitte committen)"
    }
    Write-Host "Release-Tag fuer diese Version: $tagNeu"
}
