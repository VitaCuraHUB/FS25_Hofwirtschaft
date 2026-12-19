# FS25_Hofwirtschaft - Testversion wieder vom Spieler-PC entfernen (Windows PowerShell, nur Bordmittel)
# Aufruf (PowerShell):  irm https://raw.githubusercontent.com/VitaCuraHUB/FS25_Hofwirtschaft/main/uninstall-test.ps1 | iex
# Was passiert: loescht FS25_Hofwirtschaft.zip aus deinem Mod-Ordner von Landwirtschafts-Simulator 25. Sonst nichts.
# Achtung: Ohne die Mod kannst du einem Server, der sie verlangt, nicht mehr beitreten.
& {
    $ErrorActionPreference = 'Stop'
    $name = 'FS25_Hofwirtschaft.zip'
    try {
        $profil = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games\FarmingSimulator2025'
        if (-not (Test-Path $profil)) { throw 'Landwirtschafts-Simulator 25 wurde auf diesem PC nicht gefunden (Ordner "My Games\FarmingSimulator2025" fehlt).' }
        $orte = @(Join-Path $profil 'mods')
        $gs = Join-Path $profil 'gameSettings.xml'
        if (Test-Path $gs) {
            try {
                [xml]$x = Get-Content $gs -Raw -Encoding UTF8
                $o = $x.SelectSingleNode('//modsDirectoryOverride')
                if ($o -ne $null -and $o.GetAttribute('directory')) { $orte += $o.GetAttribute('directory') }
            } catch { }
        }
        $weg = 0
        foreach ($ort in ($orte | Select-Object -Unique)) {
            $datei = Join-Path $ort $name
            if (Test-Path $datei) {
                try {
                    Remove-Item $datei -Force
                } catch {
                    throw 'Die Datei liess sich nicht loeschen. Laeuft das Spiel gerade? Bitte beenden und noch einmal versuchen.'
                }
                $weg++
                Write-Host ('Entfernt: ' + $datei)
            }
        }
        Write-Host ''
        if ($weg -gt 0) {
            Write-Host 'Fertig: Die Testversion der Hofwirtschaft ist entfernt.' -ForegroundColor Green
            if (Get-Process FarmingSimulator2025Game -ErrorAction SilentlyContinue) { Write-Host 'Das Spiel laeuft gerade - bitte einmal beenden und neu starten.' -ForegroundColor Yellow }
        } else {
            Write-Host 'Die Hofwirtschaft war nicht installiert. Nichts zu tun.' -ForegroundColor Green
        }
    } catch {
        Write-Host ''
        Write-Host ('Das hat leider nicht geklappt: ' + $_.Exception.Message) -ForegroundColor Red
    }
}
