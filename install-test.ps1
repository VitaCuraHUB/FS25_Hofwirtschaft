# FS25_Hofwirtschaft - TESTVERSION auf einem Spieler-PC einspielen (Windows PowerShell, nur Bordmittel)
# Aufruf (PowerShell):  irm https://raw.githubusercontent.com/VitaCuraHUB/FS25_Hofwirtschaft/main/install-test.ps1 | iex
# Was passiert: laedt FS25_Hofwirtschaft.zip aus der unten genannten Test-Version dieses Projekts, prueft die SHA-256
# gegen den hier fest eingetragenen Wert und legt die Datei in deinen Mod-Ordner von Landwirtschafts-Simulator 25.
# Eine alte Test-Probe (FS25_HWProbe.zip) wird dabei entfernt. Sonst wird nichts veraendert.
# Wieder entfernen: uninstall-test.ps1
# Bei jeder neuen Testversion aendern sich nur die zwei Zeilen $tag und $soll (tools\build.ps1 traegt sie ein).
& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $repo = 'VitaCuraHUB/FS25_Hofwirtschaft'
    $tag = 'test-0.5.90'
    $soll = '3FF5F6CBB086906E26C0211A54C5E76451CE45BEFAAB57320D8B06A77B20D7E5'
    $name = 'FS25_Hofwirtschaft.zip'
    $alt = 'FS25_HWProbe.zip'
    try {
        $profil = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games\FarmingSimulator2025'
        if (-not (Test-Path $profil)) { throw 'Landwirtschafts-Simulator 25 wurde auf diesem PC nicht gefunden (Ordner "My Games\FarmingSimulator2025" fehlt). Bitte das Spiel einmal starten.' }
        $modDir = Join-Path $profil 'mods'
        $gs = Join-Path $profil 'gameSettings.xml'
        if (Test-Path $gs) {
            try {
                [xml]$x = Get-Content $gs -Raw -Encoding UTF8
                $o = $x.SelectSingleNode('//modsDirectoryOverride')
                if ($o -ne $null -and $o.GetAttribute('active') -eq 'true' -and $o.GetAttribute('directory')) { $modDir = $o.GetAttribute('directory') }
            } catch { }
        }
        if (-not (Test-Path $modDir)) { New-Item -ItemType Directory -Path $modDir -Force | Out-Null }
        $ziel = Join-Path $modDir $name

        # die Test-Probe aus dem ersten Lauf gehoert nicht neben die Testversion
        $probe = Join-Path $modDir $alt
        if (Test-Path $probe) {
            try { Remove-Item $probe -Force; Write-Host ('Alte Test-Probe entfernt: ' + $probe) }
            catch { throw 'Die alte Test-Probe liess sich nicht entfernen. Laeuft das Spiel gerade? Bitte beenden und noch einmal versuchen.' }
        }

        if ((Test-Path $ziel) -and ((Get-FileHash $ziel -Algorithm SHA256).Hash -eq $soll)) {
            Write-Host ''
            Write-Host ('Die Testversion (' + $tag + ') ist schon installiert und stimmt. Nichts zu tun.') -ForegroundColor Green
            Write-Host ('Ordner: ' + $modDir)
            return
        }

        # eine Vorab-Version steht nicht unter /releases/latest, deshalb der feste Name der Version
        $rel = Invoke-RestMethod -Uri ('https://api.github.com/repos/' + $repo + '/releases/tags/' + $tag) -UseBasicParsing
        if ($rel -eq $null) { throw 'Die Test-Version wurde nicht gefunden. Bitte Alex Bescheid geben.' }
        $asset = $rel.assets | Where-Object { $_.name -eq $name } | Select-Object -First 1
        if ($asset -eq $null) { throw 'Die Datei fehlt in der Test-Version. Bitte Alex Bescheid geben.' }
        if (([string]$asset.digest -match '^sha256:([0-9A-Fa-f]{64})$') -and ($Matches[1].ToUpper() -ne $soll)) {
            throw 'Die Pruefsumme der Test-Version passt nicht zu diesem Installer. Bitte Alex Bescheid geben.'
        }

        $tmp = Join-Path $env:TEMP ('FS25_Hofwirtschaft-' + [guid]::NewGuid().ToString('N') + '.zip')
        $ist = $null
        foreach ($versuch in 1, 2) {
            Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $tmp -UseBasicParsing
            $ist = (Get-FileHash $tmp -Algorithm SHA256).Hash
            if ($ist -eq $soll) { break }
        }
        if ($ist -ne $soll) { Remove-Item $tmp -Force; throw 'Die heruntergeladene Datei ist beschaedigt (Pruefsumme stimmt nicht). Bitte spaeter noch einmal versuchen.' }
        try {
            Copy-Item $tmp $ziel -Force
        } catch {
            Remove-Item $tmp -Force
            throw 'Die Datei liess sich nicht in den Mod-Ordner legen. Laeuft das Spiel gerade? Bitte beenden und noch einmal versuchen.'
        }
        Remove-Item $tmp -Force
        Write-Host ''
        Write-Host ('Fertig: Hofwirtschaft, Testversion ' + $tag + ', ist installiert.') -ForegroundColor Green
        Write-Host ('Ordner: ' + $modDir)
        Write-Host 'Das ist eine Testversion - nur fuer den Test auf der Kopie der Welt.'
        if (Get-Process FarmingSimulator2025Game -ErrorAction SilentlyContinue) { Write-Host 'Das Spiel laeuft gerade - bitte einmal beenden und neu starten.' -ForegroundColor Yellow }
    } catch {
        Write-Host ''
        Write-Host ('Das hat leider nicht geklappt: ' + $_.Exception.Message) -ForegroundColor Red
    }
}
