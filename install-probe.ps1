# FS25_HWProbe - Test-Probe fuer FS25_Hofwirtschaft auf einem Spieler-PC einspielen (Windows PowerShell, nur Bordmittel)
# Aufruf (PowerShell):  irm https://raw.githubusercontent.com/VitaCuraHUB/FS25_Hofwirtschaft/main/install-probe.ps1 | iex
# Was passiert: laedt FS25_HWProbe.zip aus der Vorab-Version "probe-0.1.0.0" dieses Projekts, prueft die SHA-256
# gegen den hier fest eingetragenen Wert und legt die Datei in deinen Mod-Ordner von Landwirtschafts-Simulator 25.
# Sonst wird nichts veraendert. Wieder entfernen: uninstall-probe.ps1
& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $repo = 'VitaCuraHUB/FS25_Hofwirtschaft'
    $tag = 'probe-0.1.0.0'
    $name = 'FS25_HWProbe.zip'
    $soll = 'D8289CB32048F69089064EAA8ACCAAD71E27684642251BD94AC7A0D77017A07C'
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

        if ((Test-Path $ziel) -and ((Get-FileHash $ziel -Algorithm SHA256).Hash -eq $soll)) {
            Write-Host ''
            Write-Host 'Die Test-Probe ist schon installiert und stimmt. Nichts zu tun.' -ForegroundColor Green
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

        $tmp = Join-Path $env:TEMP ('FS25_HWProbe-' + [guid]::NewGuid().ToString('N') + '.zip')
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
        Write-Host 'Fertig: Die Test-Probe (FS25_HWProbe) ist installiert.' -ForegroundColor Green
        Write-Host ('Ordner: ' + $modDir)
        Write-Host 'Sie schreibt nur Zeilen ins Log und gehoert nur zum Test. Nach dem Test wieder entfernen.'
        if (Get-Process FarmingSimulator2025Game -ErrorAction SilentlyContinue) { Write-Host 'Das Spiel laeuft gerade - bitte einmal beenden und neu starten.' -ForegroundColor Yellow }
    } catch {
        Write-Host ''
        Write-Host ('Das hat leider nicht geklappt: ' + $_.Exception.Message) -ForegroundColor Red
    }
}
