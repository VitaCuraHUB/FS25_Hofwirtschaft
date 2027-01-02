-- FS25_Hofwirtschaft - Jahresprogramm: die Maschinenwahl mit Groesse, Art und Seiten (nur Server).
-- Die Maschinen liefert Auftragsketten (hofMaschine.katalog). Fehlt das (aeltere Auftragsketten), bleibt es bei
-- den drei Vorschlaegen von hofMaschine.kandidaten und das Fenster zeigt keinen Umschalter.
-- Am Vorhaben: v.maschinen (nur die drei gezeigten), v.art, v.seite, v.seiten, v.arten, v.groesse, v.n0, v.e0.
-- Nur ASCII.

local JP = HW.jahr
local W = JP.WERTE

-- Faktor auf Neupreis-Rahmen, Eigenanteil und Umfang der Aufgaben
JP.GROESSEN = { klein = 0.6, mittel = 1, gross = 1.6 }
JP.GROESSEN_LISTE = { "klein", "mittel", "gross" }
W.nKleinMin = 90000

local function grund(v) return v.n0 or v.n or 0, v.e0 or v.e or 0 end

-- Neupreis-Rahmen und Eigenanteil in dieser Groesse; das Verhaeltnis der beiden bleibt
function JP.groesseZahlen(v, groesse)
    local n0, e0 = grund(v)
    local faktor = JP.GROESSEN[groesse] or 1
    if faktor == 1 or n0 <= 0 then return n0, e0 end
    local n = JP.runde(n0 * faktor, W.nRunde)
    if faktor < 1 then n = math.min(n0, math.max(n, W.nKleinMin))
    else n = math.max(n0, math.min(n, W.nMaxSpaet)) end
    if n == n0 then return n0, e0 end
    return n, JP.runde(e0 * n / n0, W.rechnungRunde)
end

-- so viel groesser oder kleiner sind die Aufgaben (alte Spielstaende: 1)
function JP.umfang(v)
    if v == nil or v.n0 == nil or v.n0 <= 0 or v.n == nil then return 1 end
    return v.n / v.n0
end

function JP.katalogDienst()
    local hm = JP.maschinenDienst()
    if hm == nil or type(hm.katalog) ~= "function" then return nil end
    return hm
end

-- die Groesse laesst sich waehlen: nicht bei der Einweihung und nicht beim neuen Aussuchen spaeter
function JP.groesseFrei(v, d)
    return d ~= nil and d.art ~= "fest" and not v.neuWahl
end

local function meiden(st)
    local set = {}
    for _, f in ipairs(st.fertig) do
        for _, datei in ipairs(f.files or {}) do set[datei] = true end
    end
    return set
end

-- { arten, art, seite, seiten, liste } oder nil (kein Katalog oder nichts in diesem Rahmen)
function JP.katalog(farmId, v, d, n, art, seite)
    local hm = JP.katalogDienst()
    if hm == nil then return nil end
    local ok, res = pcall(hm.katalog, farmId, { n = n, nr = v.nr, zustand = d.zustand or "gebraucht",
        gespann = d.gespann == true, faecher = d.faecher, schwer = d.schwer, meiden = meiden(JP.hof(farmId)),
        art = art ~= "" and art or nil, seite = seite })
    if not ok or type(res) ~= "table" then
        HW.warnOnce("jahr:katalog", "Jahresprogramm Maschinen-Katalog: " .. tostring(res))
        return nil
    end
    local liste = {}
    for _, m in ipairs(res.liste or {}) do
        if type(m) == "table" and type(m.files) == "table" and m.files[1] ~= nil and #liste < 3 then liste[#liste + 1] = m end
    end
    if #liste == 0 then return nil end
    return { arten = res.arten or {}, art = res.art, seite = res.seite or 1, seiten = res.seiten or 1, liste = liste }
end

local function uebernehmen(v, res, groesse, n, e)
    v.maschinen, v.art, v.seite, v.seiten, v.arten = res.liste, res.art, res.seite, res.seiten, res.arten
    v.groesse, v.n, v.e = groesse, n, e
end

-- die Vorschlaege (neu) fuellen: aus dem Katalog, sonst die drei wie frueher
function JP.fuellen(farmId, v, d)
    local groesse = v.groesse or "mittel"
    local n, e = JP.groesseZahlen(v, groesse)
    if JP.katalogDienst() ~= nil then
        if v.n0 == nil then v.n0, v.e0 = v.n, v.e end
        local res = JP.katalog(farmId, v, d, n, v.art, v.seite)
        if res ~= nil then
            uebernehmen(v, res, groesse, n, e)
            return true
        end
    end
    v.art, v.seite, v.seiten, v.arten = nil, nil, nil, nil
    v.maschinen = JP.kandidaten(farmId, v, d)
    return false
end

-- Wahl aus einem alten Spielstand: die drei bleiben stehen, nur die Arten kommen dazu
function JP.artenNachholen(farmId, slot)
    local v = JP.hof(farmId)[slot]
    local d = JP.defVon(v)
    if d == nil or v.zustand ~= "wahl" or v.arten ~= nil or v.artenGeprueft or JP.katalogDienst() == nil
        or #(v.maschinen or {}) == 0 then return false end
    v.artenGeprueft = true
    local res = JP.katalog(farmId, v, d, v.n or 0, nil, 1)
    if res == nil then return false end
    v.arten = res.arten
    JP.melde(farmId)
    return true
end

-- Groesse, Art oder Seite umschalten. groesse / art leer: wie bisher
function JP.auswaehlen(farmId, slot, groesse, art, seite)
    local v = JP.hof(farmId)[slot]
    local d = JP.defVon(v)
    if d == nil or not JP.laeuft() or v.zustand ~= "wahl" or JP.katalogDienst() == nil then
        return false, "!hw_jp_ui_weg_nicht"
    end
    local alt = v.groesse or "mittel"
    if groesse == nil or groesse == "" then groesse = alt end
    if JP.GROESSEN[groesse] == nil or (groesse ~= alt and not JP.groesseFrei(v, d)) then
        return false, "!hw_jp_ui_weg_nicht"
    end
    if art == nil or art == "" then art = v.art end
    if v.n0 == nil then v.n0, v.e0 = v.n, v.e end
    local n, e = JP.groesseZahlen(v, groesse)
    local res = JP.katalog(farmId, v, d, n, art, tonumber(seite) or 1)
    if res == nil then return false, "!hw_jp_ui_keine_groesse" end
    uebernehmen(v, res, groesse, n, e)
    JP.melde(farmId)
    return true
end
