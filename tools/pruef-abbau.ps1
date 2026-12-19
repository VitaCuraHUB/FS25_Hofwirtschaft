# Prueft NUR LESEND, ob FS25_Hofwirtschaft aus einem Spielstand sauber abgebaut ist (Bauplan 7, Stufe 3).
# Pflichtschritt, BEVOR die Mod aus Paket und Manifesten genommen wird.
#   powershell -ExecutionPolicy Bypass -File tools\pruef-abbau.ps1 -Spielstand <Ordner des Spielstands>
# Gruen heisst: hofwirtschaft.xml steht auf "abgebaut" UND RedTape.xml enthaelt keine Richtlinie und kein
# Programm mit einer Nummer ab 1001 (das sind die Eintraege der Hofwirtschaft).
param([Parameter(Mandatory = $true)][string]$Spielstand)
$ErrorActionPreference = 'Stop'
$fehler = @()
if (-not (Test-Path $Spielstand)) { Write-Host "Ordner nicht gefunden: $Spielstand"; exit 2 }

$hw = Join-Path $Spielstand 'hofwirtschaft.xml'
if (-not (Test-Path $hw)) {
    Write-Host 'hofwirtschaft.xml: nicht vorhanden (Hofwirtschaft hat in diesem Spielstand nie gespeichert)'
} else {
    try {
        [xml]$x = Get-Content $hw -Raw -Encoding UTF8
        $zustand = [string]$x.hofwirtschaft.zustand
        Write-Host "hofwirtschaft.xml: Zustand '$zustand' (Mod-Version $($x.hofwirtschaft.modVersion))"
        if ($zustand -ne 'abgebaut') { $fehler += "hofwirtschaft.xml steht auf '$zustand', nicht auf 'abgebaut' - erst im Spiel abbauen (Menue Hofwirtschaft > Verwaltung > Abbau) und speichern" }
    } catch { $fehler += "hofwirtschaft.xml ist nicht lesbar: $($_.Exception.Message)" }
}

$rt = Join-Path $Spielstand 'RedTape.xml'
if (-not (Test-Path $rt)) {
    Write-Host 'RedTape.xml: nicht vorhanden'
} else {
    $text = [IO.File]::ReadAllText($rt, [Text.Encoding]::UTF8)
    $treffer = @([regex]::Matches($text, '(policyIndex|schemeIndex)="(\d+)"') | Where-Object { [int]$_.Groups[2].Value -ge 1001 })
    $alle = [regex]::Matches($text, '(policyIndex|schemeIndex)="(\d+)"').Count
    Write-Host "RedTape.xml: $alle Eintraege mit Richtlinien-/Programm-Nummer, davon $($treffer.Count) von Hofwirtschaft (ab 1001)"
    foreach ($g in ($treffer | Group-Object { $_.Value })) { $fehler += "RedTape.xml enthaelt noch $($g.Name) ($($g.Count) mal)" }
}

Write-Host ''
if ($fehler.Count -eq 0) { Write-Host 'ABBAU OK - die Mod kann aus dem Paket genommen werden.'; exit 0 }
$fehler | ForEach-Object { Write-Host ('FEHLER: ' + $_) }
Write-Host 'ABBAU NICHT VOLLSTAENDIG - Mod NICHT entfernen.'
exit 1
