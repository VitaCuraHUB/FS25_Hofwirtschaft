# FS25_Hofwirtschaft - die Zeilen der Hofwirtschaft aus dem Spiel-Log in die Zwischenablage legen (Windows PowerShell, nur Bordmittel)
# Aufruf (PowerShell):  irm https://raw.githubusercontent.com/VitaCuraHUB/FS25_Hofwirtschaft/main/test-log.ps1 | iex
# Was passiert: liest log.txt von Landwirtschafts-Simulator 25, nimmt nur die Zeilen mit "[Hofwirtschaft]" (und Fehlerzeilen dazu) und legt sie in die
# Zwischenablage. Danach im Chat mit Strg+V einfuegen. Es wird nichts hochgeladen und nichts veraendert.
& {
    $ErrorActionPreference = 'Stop'
    try {
        $profil = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games\FarmingSimulator2025'
        $log = Join-Path $profil 'log.txt'
        if (-not (Test-Path $log)) { throw 'Die Datei log.txt von Landwirtschafts-Simulator 25 wurde nicht gefunden. Bitte das Spiel einmal starten.' }
        $zeilen = @(Get-Content $log -Encoding UTF8 | Where-Object { $_ -like '*[[]Hofwirtschaft[]]*' -or $_ -like '*FS25_Hofwirtschaft*' -or ($_ -like '*Error*' -and $_ -like '*HW*') })
        if ($zeilen.Count -eq 0) { throw 'Im Log stehen keine Zeilen der Hofwirtschaft. War die Testversion installiert und warst du mit dem Server verbunden? (Das Log gehoert immer zum letzten Spielstart.)' }
        $kopf = 'Hofwirtschaft-Log (Spieler-PC) vom ' + (Get-Item $log).LastWriteTime.ToString('dd.MM.yyyy HH:mm') + ', ' + $zeilen.Count + ' Zeilen'
        Set-Clipboard -Value (@($kopf) + $zeilen)
        Write-Host ''
        Write-Host ('Fertig: ' + $zeilen.Count + ' Zeilen liegen in der Zwischenablage.') -ForegroundColor Green
        Write-Host 'Jetzt im Chat mit Strg+V einfuegen und absenden.'
        if (Get-Process FarmingSimulator2025Game -ErrorAction SilentlyContinue) { Write-Host 'Hinweis: Das Spiel laeuft noch - spaetere Zeilen fehlen. Nach dem Beenden einfach noch einmal ausfuehren.' -ForegroundColor Yellow }
    } catch {
        Write-Host ''
        Write-Host ('Das hat leider nicht geklappt: ' + $_.Exception.Message) -ForegroundColor Red
    }
}
