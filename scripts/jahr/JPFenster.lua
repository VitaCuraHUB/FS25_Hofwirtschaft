-- FS25_Hofwirtschaft - Jahresprogramm: das Fenster "Vorhaben". Zwei Ansichten:
--   Maschinenwahl  1 bis 3 grosse Karten mit dem Bild aus dem Laden, darunter wenige Werte, ein gruener Knopf;
--                  darueber Groesse und Art der Maschine, darunter "Vorige" und "Naechste" (nur mit dem Katalog der
--                  Auftragsketten, sonst wie frueher ohne Umschalter)
--   Stand          Etappenleiste, Feld, Tiere, Gemeinsam, Rechnung, "Mehr ..."
-- JP.fenster.wahl(slot, fertig)  fertig(gewaehlt) nach dem Schliessen (gewaehlt = Nummer oder nil)
-- JP.fenster.stand(slot)
-- Beide liefern false, wenn das Fenster hier nicht geht (dann bleibt es beim Auftragsbuch). Von anderen Mods:
-- g_currentMission.hofFenster.wahl(slot) / .stand(slot), slot = "reihe" oder "fest".
-- Der Server entscheidet: gedrueckt wird nur eine Aktion. Was zu sehen ist, rechnet C.bild() ohne Fenster aus
-- (offline getestet). Fenster: gui/HWVorhabenDialog.xml (erzeugt mit tools/make-vorhaben-gui.py).
-- Nur ASCII. Im Spiel gesehen (02.01.2027): Maschinenwahl mit drei Maschinen und Stand; offen sind Englisch und 1280 x 720.

local JP = HW.jahr or {}
HW.jahr = JP

JP.fenster = {}
local C = JP.fenster

C.MAX_PUNKTE = 7
C.WARTEN_MS = 6000          -- so lange wartet ein Oeffnen auf den Stand vom Server
C.DOPPELT_MS = 350          -- schneller als das ist der zweite Druck ein Versehen
C.TAKT_MS = 500
C.SEITE = { feld = "hw_jf_art_feld", tiere = "hw_jf_art_stall", beide = "hw_jf_art_beide" }
C.GROESSEN = { "klein", "mittel", "gross" }
C.ARTEN = 9

local SLOTS = { reihe = true, fest = true }

local function warne(was, err)
    C.gewarnt = C.gewarnt or {}
    if C.gewarnt[was] then return end
    C.gewarnt[was] = true
    HW.log("jahr", "Fenster " .. was .. ": " .. tostring(err))
end

local function T(key, ...) return HW.menu.cell({ key = key, ... }) end
local function Z(zelle) return HW.menu.cell(zelle) end

local function geld(n)
    local t = nil
    pcall(function() t = g_i18n:formatMoney(n, 0, true, false) end)
    return t or tostring(n)
end

local function zahl(n)
    local t = nil
    pcall(function() t = g_i18n:formatNumber(n, 0) end)
    return t or tostring(n)
end

local function runde(n) return math.floor((tonumber(n) or 0) + 0.5) end

-- ------------------------------------------------------------------ Server: was das Fenster zusaetzlich braucht

local function anteilVon(w)
    if w.ok then return 1 end
    local summe, n = 0, 0
    for _, t in ipairs((w.z or {}).teile or {}) do
        if (t.ziel or 0) > 0 then
            summe, n = summe + math.max(0, math.min(1, (t.stand or 0) / t.ziel)), n + 1
        end
    end
    return n > 0 and summe / n or 0
end

local function ergaenze(farmId, s, v)
    local d = JP.defVon(v)
    if d == nil then return end
    s.art, s.anteil, s.gezahlt = d.art, v.e, v.bezahlt
    local raten = 0
    for _, betrag in ipairs(JP.rechnungen(d, v.e or 0)) do
        if betrag > 0 then raten = raten + 1 end
    end
    s.raten = raten
    if v.zustand == "wahl" then
        s.kandidaten = {}
        for i, m in ipairs(v.maschinen or {}) do
            s.kandidaten[i] = { name = m.name, datei = (m.files or {})[1], datei2 = (m.files or {})[2], neu = m.neu, alt = m.age, std = m.hours,
                seite = m.seite, kenn = JP.wahlKennung(v, m), preis = d.art == "kauf" and JP.kaufPreis(d, v, m) or nil }
        end
        s.neuEtwa = v.n
        if v.arten ~= nil and JP.katalogDienst ~= nil and JP.katalogDienst() ~= nil then
            s.marten, s.mart, s.mseite, s.mseiten = v.arten, v.art, v.seite, v.seiten
            s.groesse, s.groessen = v.groesse or "mittel", JP.groesseFrei(v, d)
        end
    elseif v.zustand == "uebergabe" and d.art == "kauf" then
        local m = (v.maschinen or {})[v.wahl or 0]
        if m ~= nil then s.preis = JP.kaufPreis(d, v, m) end
    elseif v.zustand == "etappe" then
        s.anteile = {}
        for i, w in ipairs(v.wege or {}) do s.anteile[i] = anteilVon(w) end
    end
    if s.rest == nil and JP.sichtExtra ~= nil then
        local ok, x = pcall(JP.sichtExtra, farmId, v, s.slot)
        if ok and type(x) == "table" then
            for k, w in pairs(x) do
                if s[k] == nil then s[k] = w end
            end
        end
    end
end

local sichtVorher = JP.sicht
function JP.sicht(farmId)
    local data = sichtVorher(farmId)
    local st = JP.hof(farmId)
    for slot in pairs(SLOTS) do
        if data[slot] ~= nil and st[slot] ~= nil then
            local ok, err = pcall(ergaenze, farmId, data[slot], st[slot])
            if not ok then warne("Sicht", err) end
        end
    end
    return data
end

-- Aktionen des Fensters. Die Namen mit g gehoeren den Taten (JPTaten.lua); fehlen die, geht es hier trotzdem.
local function darfDas(farmId, connection)
    if connection == nil or HW.net.hasPermission == nil then return true end
    return HW.net.hasPermission(connection, farmId, "TRANSFER_MONEY")
end

local EIGENE = {
    gWaehlen = function(farmId, slot, args) return JP.waehlen(farmId, slot, tonumber(args[2]), args[3]) end,
    gAbholen = function(farmId, slot, _, connection)
        local userId = nil
        pcall(function() userId = g_currentMission.userManager:getUserByConnection(connection):getId() end)
        return JP.abholen(farmId, slot, userId)
    end,
    gRest = function(farmId, slot)
        if JP.restAbgeben == nil then return false end
        return JP.restAbgeben(farmId, slot)
    end,
    fBeenden = function(farmId, slot) return JP.abbrechen(farmId, slot) end,
}

local aktionVorher = JP.aktion
function JP.aktion(farmId, name, args, connection)
    local erg = aktionVorher(farmId, name, args, connection)
    local eigen = EIGENE[name]
    if erg == true or eigen == nil or (JP.TATEN ~= nil and JP.TATEN[name] ~= nil) then return erg end
    local slot = args ~= nil and args[1] or nil
    if not SLOTS[slot or ""] or not JP.laeuft() or not HW.vehicles.isRealFarm(farmId)
        or not darfDas(farmId, connection) then return false end
    return eigen(farmId, slot, args, connection) == true
end

-- ------------------------------------------------------------------ Werte aus dem Laden (Spieler-PC)

-- Leistung der Maschine: "120 PS", bei Geraeten "ab 90 PS" (Bedarf). nil = der Laden weiss nichts
function C.leistung(datei)
    local label, text = nil, nil
    pcall(function()
        local item = g_storeManager:getItemByXMLFilename(datei)
        if item == nil then return end
        if item.specs == nil and StoreItemUtil ~= nil then StoreItemUtil.loadSpecsFromXML(item) end
        local specs = item.specs or {}
        local ps = tonumber(specs.power)
        if ps == nil and item.configurations ~= nil and item.configurations.motor ~= nil then
            ps = tonumber((item.configurations.motor[1] or {}).power)
        end
        if ps ~= nil and ps > 0 then
            label, text = "hw_jf_leistung", T("hw_jf_ps", tostring(runde(ps)))
            return
        end
        local n = specs.neededPower
        if type(n) == "table" then n = n.base end
        if tonumber(n) ~= nil and tonumber(n) > 0 then
            label, text = "hw_jf_braucht", T("hw_jf_ab_ps", tostring(runde(n)))
        end
    end)
    return label, text
end

function C.bildDatei(datei)
    local bild = nil
    pcall(function() bild = g_storeManager:getItemByXMLFilename(datei).imageFilename end)
    if bild == "" then return nil end
    return bild
end

local function alterText(monate)
    monate = runde(monate)
    if monate <= 0 then return T("hw_jf_neu") end
    if monate == 1 then return T("hw_jf_monat") end
    if monate < 24 then return T("hw_jf_monate", tostring(monate)) end
    return T("hw_jf_jahre", tostring(runde(monate / 12)))
end

-- ------------------------------------------------------------------ was zu sehen ist (ohne Fenster)

local function neuesBild() return { an = {}, text = {}, bild = {} } end

local function zeige(b, id) b.an[id] = true end
local function schreib(b, id, text)
    if text == nil or text == "" then return end
    b.an[id], b.text[id] = true, text
end

local function titelVon(s) return T("hw_jp_" .. tostring(s.id) .. (s.kapitel or 1) .. "_t") end

local function kurzName(s)
    local name = nil
    if JP.besuch ~= nil and JP.besuch.kurz ~= nil and s.wer ~= nil then
        local w = s.werText
        if type(w) ~= "string" or string.sub(w, 1, 3) == "hw_" then w = nil end
        pcall(function() name = JP.besuch.kurz({ wer = s.wer, name = w }) end)
    end
    return name or Z(s.werText or "")
end

-- der Knopf zum Schliessen oben rechts (mit Umschaltern steht er unten)
local function rahmen(b, ui)
    zeige(b, "fZuKnopf")
    schreib(b, "fZuText", T("hw_jf_zu"))
    if ui.fokus == "zu" then zeige(b, "fZuHell") end
end

-- ein Feld zum Umschalten; frei = darf gedrueckt werden
local function feld(b, ui, p, wo, text, gewaehlt, frei)
    zeige(b, p)
    zeige(b, p .. "Flaeche")
    if gewaehlt then
        zeige(b, p .. "Wahl")
        schreib(b, p .. "TextWahl", text)
    else
        schreib(b, p .. "Text", text)
        if frei and ui.fokus == wo then zeige(b, p .. "Hell") end
    end
    if frei then zeige(b, p .. "Knopf") end
end

local function taste(b, ui, p, wo, text)
    zeige(b, p .. "Flaeche")
    schreib(b, p .. "Text", text)
    zeige(b, p .. "Knopf")
    if ui.fokus == wo then zeige(b, p .. "Hell") end
end

-- "Vorige" und "Naechste": am Rand grau und ohne Knopf
local function blaetterTaste(b, ui, p, wo, text, frei)
    if frei then return taste(b, ui, p, wo, text) end
    zeige(b, p .. "Flaeche")
    schreib(b, p .. "Aus", text)
end

-- Groesse, Arten, Blaettern
local function umschalter(b, s, ui, env)
    local arten = s.marten
    if s.groessen then
        for i, g in ipairs(C.GROESSEN) do
            feld(b, ui, "g" .. i, "g" .. i, T("hw_jf_g_" .. g), s.groesse == g, env.darf)
        end
    end
    -- ein Gespann sind zwei Maschinen: dafuer zusammen weniger wert, das steht statt des Neupreises da
    local etwa = s.mart == "gespann" and T("hw_jf_etwa_zwei") or T("hw_jf_etwa", geld(s.neuEtwa or 0))
    local info
    -- gross ist nicht einfach besser: die Aufgaben wachsen mit
    if s.groesse == "klein" or s.groesse == "gross" then etwa = etwa .. "   \194\183   " .. T("hw_jf_aufwand_" .. s.groesse) end
    if s.art == "geschenk" then
        info = T((s.raten or 0) == 1 and "hw_jf_info_eine" or "hw_jf_info", geld(s.anteil or 0), tostring(s.raten or 0), etwa)
    elseif s.art == "kauf" then info = T("hw_jf_info_kauf", etwa)
    else info = T("hw_jf_info_fest", etwa) end
    schreib(b, "gInfo", info)
    for i = 1, math.min(C.ARTEN, #arten) do
        feld(b, ui, "a" .. i, "a" .. i, T("hw_jf_m_" .. arten[i]), s.mart == arten[i], env.darf)
    end
    zeige(b, "unten")
    taste(b, ui, "wZu", "zu", T("hw_jf_zu"))
    -- alter Spielstand: noch keine Seiten, ein Druck zeigt die erste
    if env.darf and (s.mseiten == nil or s.mseiten > 1) then
        local seite, seiten = s.mseite or 1, s.mseiten
        if seiten ~= nil then
            blaetterTaste(b, ui, "wZurueck", "zurueck", T("hw_jf_zurueck"), seite > 1)
            schreib(b, "wSeite", T("hw_jf_seite", tostring(seite), tostring(seiten)))
        end
        blaetterTaste(b, ui, "wWeiter", "weiter", T("hw_jf_andere"), seiten == nil or seite < seiten)
    end
end

-- ein Gespann: jede Maschine in ihrer eigenen Zeile
function C.namenZeilen(m)
    -- lange Marken kuerzer, sonst bleibt fuer das Modell kein Platz ("Mercedes-Benz Trucks MB-trac 441")
    local name = (string.gsub(string.gsub(tostring(m.name or "?"), " Trucks ", " "), " Trailer ", " "))
    local von, bis = string.find(name, " + ", 1, true)
    if m.datei2 == nil or von == nil then return name end
    return string.sub(name, 1, von - 1) .. "\n+ " .. string.sub(name, bis + 1)
end

-- ein Gespann: was jede der beiden neu kostet, nil = einzelne Maschine oder die Summe passt nicht dazu
function C.neupreise(m)
    if m.datei2 == nil or g_storeManager == nil or g_storeManager.getItemByXMLFilename == nil then return nil end
    local out, summe = {}, 0
    for i, datei in ipairs({ m.datei, m.datei2 }) do
        local item = g_storeManager:getItemByXMLFilename(datei)
        local preis = item ~= nil and tonumber(item.price) or nil
        if item ~= nil and StoreItemUtil ~= nil and StoreItemUtil.getDefaultPrice ~= nil then
            local ok, p = pcall(StoreItemUtil.getDefaultPrice, item)
            if ok and tonumber(p) ~= nil then preis = p end
        end
        if preis == nil then return nil end
        out[i], summe = preis, summe + preis
    end
    if math.abs(summe - (m.neu or 0)) > 2 then return nil end
    return out
end

local function bildWahl(b, s, ui, env)
    local liste = s.kandidaten or {}
    local n = math.min(3, #liste)
    local katalog = s.marten ~= nil and #s.marten > 0
    zeige(b, "fBgWahl")
    schreib(b, "fTitel", titelVon(s))
    if n == 0 then
        schreib(b, "fSub", T("hw_jp_ui_keine"))
        return
    end
    local sub
    if s.art == "geschenk" and s.wer == "werkstatt" then sub = T(n == 1 and "hw_jf_sub_eine" or "hw_jf_sub_person", kurzName(s))
    else sub = T(n == 1 and "hw_jf_sub_eine_frei" or "hw_jf_sub_frei") end
    schreib(b, "fSub", sub)
    if katalog then
        b.an.fZuKnopf, b.an.fZuHell, b.text.fZuText, b.an.fZuText = nil, nil, nil, nil
        umschalter(b, s, ui, env)
    end
    local aktiv = math.max(1, math.min(n, ui.aktiv or 1))
    -- fuer wen sie ist, steht nur da, wenn sich die Karten darin unterscheiden
    local verschieden = false
    for i = 2, n do verschieden = verschieden or liste[i].seite ~= liste[1].seite end
    for i = 1, n do
        local m, p = liste[i], "k" .. n .. "_" .. i
        zeige(b, p)
        if i == aktiv then zeige(b, p .. "Rahmen") end
        local datei = m.datei ~= nil and C.bildDatei(m.datei) or nil
        if datei ~= nil then b.an[p .. "Bild"], b.bild[p .. "Bild"] = true, datei end
        local zwei = m.datei2 ~= nil and C.bildDatei(m.datei2) or nil
        if zwei ~= nil then
            zeige(b, p .. "Zwei")
            b.an[p .. "Bild2"], b.bild[p .. "Bild2"] = true, zwei
        end
        if verschieden then schreib(b, p .. "Art", T(C.SEITE[m.seite] or C.SEITE.beide)) end
        schreib(b, p .. "Name", C.namenZeilen(m))
        local zeilen = {}
        if m.preis ~= nil then zeilen[#zeilen + 1] = { "hw_jf_euer_preis", geld(m.preis) } end
        local je = C.neupreise(m)
        zeilen[#zeilen + 1] = { "hw_jf_neupreis", je ~= nil and T("hw_jf_neu_beide", zahl(je[1]), geld(je[2])) or geld(m.neu or 0) }
        local label, ps = C.leistung(m.datei)
        if ps ~= nil then zeilen[#zeilen + 1] = { label, ps } end
        local std = runde(m.std)
        if m.preis ~= nil and std > 0 then  -- beim Kauf kommt der Preis dazu: Alter und Stunden teilen sich eine Zeile
            zeilen[#zeilen + 1] = { "hw_jf_alter", T("hw_jf_alter_std", alterText(m.alt), zahl(std)) }
        else
            zeilen[#zeilen + 1] = { "hw_jf_alter", alterText(m.alt) }
            if std > 0 then zeilen[#zeilen + 1] = { "hw_jf_stunden", zahl(std) } end
        end
        for z = 1, 4 do
            local w = zeilen[z]
            if w ~= nil then
                schreib(b, p .. "L" .. z, T(w[1]))
                schreib(b, p .. "W" .. z, w[2])
            end
        end
        local text = T(ui.scharf == i and "hw_jf_sicher" or "hw_jf_nehmen")
        zeige(b, p .. "Knopf")
        if not env.darf then
            zeige(b, p .. "Grau")
            schreib(b, p .. "Aus", text)
        elseif i == aktiv then
            zeige(b, p .. "Gruen")
            schreib(b, p .. "Dunkel", text)
        else
            zeige(b, p .. "Grau")
            schreib(b, p .. "Hell", text)
        end
    end
    local fuss
    if not env.darf then fuss = T("hw_jf_recht_wahl")
    elseif ui.scharf ~= nil then fuss = T("hw_jf_noch_einmal", tostring((liste[ui.scharf] or {}).name or "?"))
    elseif s.art == "geschenk" and katalog then fuss = T("hw_jf_fuss_verkauf")      -- der Anteil steht oben
    elseif s.art == "geschenk" then
        fuss = T((s.raten or 0) == 1 and "hw_jf_fuss_eine" or "hw_jf_fuss", geld(s.anteil or 0), tostring(s.raten or 0))
    elseif s.art == "kauf" then fuss = T("hw_jf_fuss_kauf")
    else fuss = T("hw_jf_fuss_fest") end
    schreib(b, "wFuss", fuss)
end

-- wie viele Etappen geschafft sind
function C.geschafft(s)
    local n = s.etappen or 1
    if s.zustand == "uebergabe" then return n end
    if s.zustand == "etappe" then return math.max(0, (s.etappe or 1) - 1) end
    if s.zustand == "warten" then return s.etappe or 0 end
    return 0
end

local function leiste(b, s)
    local n = math.min(C.MAX_PUNKTE, (s.etappen or 1) + 1)
    local fertig = C.geschafft(s)
    local jetzt = (s.zustand == "etappe" or s.zustand == "uebergabe") and fertig + 1 or nil
    zeige(b, "l" .. n)
    for i = 1, n do
        local p = "l" .. n .. "_" .. i
        if i < n then zeige(b, p .. ((i < fertig or (jetzt ~= nil and i < jetzt)) and "StrichG" or "Strich")) end
        if i <= fertig then zeige(b, p .. "Fertig")
        elseif i == jetzt then
            zeige(b, p .. "Fertig")
            zeige(b, p .. "Loch")
            zeige(b, p .. "Kern")
        else zeige(b, p .. "Spaeter") end
        local name = i == n and T("hw_jf_schleife") or T("hw_jp_" .. s.id .. (s.kapitel or 1) .. "_e" .. i .. "_t")
        schreib(b, p .. (i == jetzt and "NameJetzt" or "Name"), name)
    end
end

local function aufgabe(w) return T("hw_jp_z_" .. tostring(w.kid) .. "_t") end

-- der Titel aus der Geschichte, sonst die Aufgabe
local function wegTitel(w)
    return T(w.tk ~= nil and w.tk .. "_t" or "hw_jp_z_" .. tostring(w.kid) .. "_t")
end

local function wegStand(w)
    if w.ok then return T("hw_jf_fertig_teil") end
    local out = {}
    for _, c in ipairs(w.teile or {}) do out[#out + 1] = Z(c) end
    return table.concat(out, "\n")         -- je Aufgabe eine Zeile
end

-- kurz fuer die Liste: Stand nur, wenn schon angefangen
local function wegKompakt(s, i, w)
    local t = wegTitel(w)
    if w.ok then return t .. " (" .. T("hw_jf_fertig_teil") .. ")" end
    if ((s.anteile or {})[i] or 0) > 0 then t = t .. " (" .. (wegStand(w):gsub("\n", ", ")) .. ")" end
    return t
end

local function ortVon(s)
    local l = JP.LEUTE ~= nil and JP.LEUTE[s.wer or ""] or nil
    if l == nil or l.ort == "feld" then return nil end
    return l.ort
end

-- der eine Hauptknopf: { art, text, aus, grund } oder nil
function C.haupt(s, env, scharf)
    if s.zustand == "etappe" and (s.betrag or 0) > 0 and not s.bezahlt then
        local grund = nil
        if not env.darf then grund = T("hw_jf_recht")
        elseif env.konto < s.betrag then grund = T("hw_jf_geld") end
        return { art = "zahlen", text = T("hw_jf_bezahlen", geld(s.betrag)), aus = grund ~= nil, grund = grund }
    end
    if s.zustand == "uebergabe" then
        local grund = nil
        local text = T("hw_jf_abholen")
        if s.preis ~= nil then text = T(scharf and "hw_jf_kaufen_sicher" or "hw_jf_kaufen", geld(s.preis)) end
        if not env.darf then grund = T("hw_jf_recht")
        elseif s.preis ~= nil and env.konto < s.preis then grund = T("hw_jf_geld") end
        return { art = "abholen", text = text, aus = grund ~= nil, grund = grund }
    end
    local ab = JP.offeneAblage ~= nil and JP.offeneAblage(s) or nil
    if JP.marke ~= nil and JP.marke.zeige ~= nil and (ortVon(s) ~= nil or ab ~= nil) then
        return { art = "karte", text = T("hw_jf_karte"), aus = false, ort = ortVon(s), ab = ab }
    end
    return nil
end

local function gemZeile(b, s)
    local g = s.gem
    if type(g) ~= "table" then return end
    zeige(b, "gem")
    schreib(b, "gemArt", T("hw_jf_art_gemeinsam"))
    local orte = g.orte or {}
    local text
    if orte[2] ~= nil then text = T("hw_jf_suche_zwei", T("hw_jp_ort_" .. orte[1]), T("hw_jp_ort_" .. orte[2]))
    else text = T("hw_jf_suche", T("hw_jp_ort_" .. tostring(g.ort or orte[1]))) end
    schreib(b, "gemText", text)
    schreib(b, "gemStand", T(g.ok and "hw_jf_fertig_teil" or "hw_jf_offen"))
end

-- die Wege in der Reihenfolge der zwei Felder (Feld links, Stall rechts); nr = Stelle beim Server
local function reihen(s)
    local reihe = {}
    for i, w in ipairs(s.wege or {}) do reihe[i] = { w = w, nr = i, anteil = (s.anteile or {})[i] or (w.ok and 1 or 0) } end
    if #reihe == 2 and reihe[1].w.seite == "tiere" and reihe[2].w.seite ~= "tiere" then reihe[1], reihe[2] = reihe[2], reihe[1] end
    return reihe
end

local function teile(b, s, ui, env)
    local wege = s.wege or {}
    if s.regel == "anzahl" or #wege > 2 then
        -- alle Aufgaben, kompakt (das Feld fasst 8 Zeilen, Lehrjahr Teil 3 hat bis zu 17)
        local zeilen = { T("hw_jf_anzahl", tostring(s.ok or 0), tostring(s.soll or #wege)) }
        if #wege <= 12 then zeilen[#zeilen + 1] = "" end
        local je, reihe = #wege > 10 and 3 or 2, {}
        for i, w in ipairs(wege) do
            reihe[#reihe + 1] = wegKompakt(s, i, w)
            if #reihe == je or i == #wege then
                zeilen[#zeilen + 1] = table.concat(reihe, "   \194\183   ")
                reihe = {}
            end
        end
        zeige(b, "warte")
        schreib(b, "warteText", table.concat(zeilen, "\n"))
        return
    end
    if #wege == 0 then
        zeige(b, "warte")
        schreib(b, "warteText", T("hw_jf_nur_rechnung"))
        return
    end
    -- Feld links, Stall rechts
    b.balken = {}
    for i, e in ipairs(reihen(s)) do
        local p, w = "t" .. i, e.w
        zeige(b, p)
        -- gross steht, was zu tun ist; die Geschichte dazu klein darueber
        local art, was, geschichte = T(C.SEITE[w.seite] or C.SEITE.beide), aufgabe(w), wegTitel(w)
        if geschichte ~= was then art = art .. "   \194\183   " .. geschichte end
        schreib(b, p .. "Art", art)
        schreib(b, p .. "Was", was)
        if not w.ok then schreib(b, p .. "Anleitung", T("hw_jp_z_" .. tostring(w.kid) .. "_s")) end
        schreib(b, p .. "Stand", wegStand(w))
        if w.wie ~= nil and w.wie[1] ~= nil then
            zeige(b, p .. "SoFlaeche")
            schreib(b, p .. "SoText", T("hw_jf_so"))
            zeige(b, p .. "SoKnopf")
            if ui.fokus == "s" .. i then zeige(b, p .. "SoHell") end
        end
        if w.tausch and env.darf then
            zeige(b, p .. "TauschFlaeche")
            schreib(b, p .. "TauschText", T("hw_jf_tausch"))
            zeige(b, p .. "TauschKnopf")
            if ui.fokus == "t" .. i then zeige(b, p .. "TauschHell") end
        end
        zeige(b, p .. "Spur")
        local anteil = w.ok and 1 or math.max(0, math.min(1, e.anteil))
        if anteil > 0 then
            zeige(b, p .. "Balken")
            b.balken[p .. "Balken"] = anteil
        end
    end
end

local function mehrKnopf(b, i, text, aus, grund, rot, hell)
    local p = "m" .. i
    zeige(b, p)
    zeige(b, p .. "Knopf")
    if hell and not aus then zeige(b, p .. "Hell") end
    if grund ~= nil then
        schreib(b, p .. (aus and "Aus" or "Text"), text)
        schreib(b, p .. "Grund", grund)
    else
        schreib(b, p .. (aus and "Aus" or (rot and "TextRot" or "TextMitte")), text)
    end
end

-- "So geht's" zu einer der zwei Aufgaben: eigene Ansicht, nur Titel, Text und Zurueck
local function bildWie(b, s, ui)
    local e = s.zustand == "etappe" and reihen(s)[ui.wie] or nil
    if e == nil or e.w.wie == nil then return false end
    schreib(b, "fTitel", titelVon(s))
    schreib(b, "fSub", T("hw_jf_so"))
    zeige(b, "fBgStand")
    zeige(b, "wie")
    schreib(b, "wieTitel", aufgabe(e.w))
    local out = {}
    for _, k in ipairs(e.w.wie) do out[#out + 1] = T(k) end
    schreib(b, "wieInhalt", table.concat(out, "\n\n"))
    zeige(b, "wieZFlaeche")
    schreib(b, "wieZText", T("hw_jf_so_zurueck"))
    zeige(b, "wieZKnopf")
    if ui.fokus == "wieZ" then zeige(b, "wieZHell") end
    return true
end

local function bildStand(b, s, ui, env)
    if ui.wie ~= nil and bildWie(b, s, ui) then return end
    ui.wie = nil
    schreib(b, "fTitel", titelVon(s))
    local sub = Z(s.werText or "")
    if ortVon(s) ~= nil then sub = sub .. ", " .. T("hw_jp_ort_" .. ortVon(s)) end
    if s.bisMonat ~= nil then
        local m = HW.monthOfYear(s.bisMonat)
        sub = sub .. " - " .. T("hw_jp_ui_bis", HW.monthName(m) or tostring(m))
    end
    schreib(b, "fSub", sub)
    zeige(b, "fBgStand")
    zeige(b, "stand")
    leiste(b, s)
    local datei = s.datei ~= nil and C.bildDatei(s.datei) or nil
    if datei ~= nil then
        zeige(b, "sBuehne")
        b.an.sBild, b.bild.sBild = true, datei
        schreib(b, "sBildName", tostring(s.maschine or ""))
    end

    local nr, n = tostring(s.etappe or 0), tostring(s.etappen or 0)
    if s.zustand == "etappe" then
        local basis = "hw_jp_" .. s.id .. (s.kapitel or 1) .. "_e" .. nr
        schreib(b, "sKopf", T("hw_jf_etappe", nr, n, T(basis .. "_t")))
        schreib(b, "sZitat", T("hw_jf_zitat", T(basis .. "_s")))
        teile(b, s, ui, env)
        gemZeile(b, s)
    elseif s.zustand == "warten" then
        schreib(b, "sKopf", T("hw_jf_geschafft_n", nr, n))
        local m = HW.monthOfYear(s.weiterAb or HW.month())
        schreib(b, "sZitat", T("hw_jf_warten", HW.monthName(m) or tostring(m), kurzName(s)))
    else
        schreib(b, "sKopf", T("hw_jf_kopf_fertig"))
        schreib(b, "sZitat", T("hw_jf_abholbereit"))
    end

    zeige(b, "rechnung")
    local h = C.haupt(s, env, ui.kauf)
    -- der Knopf "Bezahlen" nennt den Betrag schon
    if s.zustand == "etappe" and (s.betrag or 0) > 0 and (h == nil or h.art ~= "zahlen") then
        schreib(b, "rText", T(s.bezahlt and "hw_jf_rechnung_ok" or "hw_jf_rechnung_offen", geld(s.betrag)))
    end
    if h ~= nil then
        zeige(b, "hKnopf")
        if h.aus then
            zeige(b, "hGrau")
            schreib(b, "hAus", h.text)
            schreib(b, "rGrund", h.grund)
        else
            zeige(b, "hGruen")
            schreib(b, "hDunkel", h.text)
            if ui.fokus == "haupt" then zeige(b, "hRand") end
        end
    end
    zeige(b, "mFlaeche")
    zeige(b, "mKnopf")
    if ui.fokus == "mehr" then zeige(b, "mHell") end
    schreib(b, "mText", T(ui.mehr and "hw_jf_weniger" or "hw_jf_mehr"))

    if ui.mehr then
        if s.zustand == "etappe" and JP.restAbgeben ~= nil and s.rest == nil then
            local aus = s.kannRest ~= true or not env.darf
            local grund = nil
            if not env.darf then grund = T("hw_jf_recht")
            elseif s.kannRest ~= true then grund = T(s.bezahlt and "hw_jf_rest_teil" or "hw_jf_rest_rechnung") end
            mehrKnopf(b, 1, T("hw_jf_rest"), aus, grund, false, ui.fokus == "m1")
        end
        mehrKnopf(b, 2, T("hw_jf_regeln_knopf"), false, nil, false, ui.fokus == "m2")
        local ende = T(ui.ende and "hw_jf_ende_sicher" or "hw_jf_ende")
        mehrKnopf(b, 3, ende, not env.darf, nil, ui.ende == true, ui.fokus == "m3")
        if ui.ende then
            local zurueck = runde((s.gezahlt or 0) * JP.WERTE.zurueck)
            schreib(b, "fFuss", zurueck > 0 and T("hw_jf_ende_geld", geld(zurueck), geld(s.gezahlt))
                or T("hw_jf_ende_leer"))
        elseif ui.regeln then
            local regel = JP.restAbgeben ~= nil and "hw_jf_regeln_rest" or "hw_jf_regeln"
            -- mehr als zwei Aufgaben oder eine Mindestzahl: "beide Aufgaben" stimmt dann nicht
            if regel == "hw_jf_regeln_rest" and (s.regel == "anzahl" or #(s.wege or {}) > 2) then regel = "hw_jf_regeln_rest_anzahl"
            elseif s.regel == "eine" and (s.soll or 0) == 1 then regel = "hw_jf_regeln_rest_eine" end
            if s.bisMonat ~= nil then regel = "hw_jf_regeln_frist" end
            schreib(b, "fFuss", T(regel))
        end
    end
end

-- data: Sicht vom Server; ui: { art, slot, aktiv, fokus, scharf, mehr, regeln, ende }; env: { darf, konto }
-- nil = fuer diese Ansicht gibt es nichts (mehr) zu zeigen
function C.bild(data, ui, env)
    local s = data ~= nil and data[ui.slot] or nil
    if s == nil or s.id == nil then return nil end
    if ui.art == "wahl" and s.zustand ~= "wahl" then return nil end
    if ui.art == "stand" and s.zustand ~= "etappe" and s.zustand ~= "warten" and s.zustand ~= "uebergabe" then return nil end
    local b = neuesBild()
    rahmen(b, ui)
    if ui.art == "wahl" then bildWahl(b, s, ui, env) else bildStand(b, s, ui, env) end
    return b
end

-- alle Felder des Fensters, die C.bild an- und ausschaltet
function C.ids()
    local out = { "fTitel", "fSub", "fZuHell", "fZuText", "fZuKnopf", "fFuss", "fBgStand", "fBgWahl", "gInfo", "wFuss",
        "unten", "wSeite",
        "stand", "sKopf", "sZitat", "sBuehne", "sBild", "sBildName", "gem", "gemArt", "gemText", "gemStand",
        "warte", "warteText", "rechnung", "rText", "rGrund", "hRand", "hGruen", "hGrau", "hDunkel", "hAus", "hKnopf",
        "mFlaeche", "mHell", "mText", "mKnopf",
        "wie", "wieTitel", "wieInhalt", "wieZFlaeche", "wieZHell", "wieZText", "wieZKnopf" }
    local function dazu(p, liste)
        for _, e in ipairs(liste) do out[#out + 1] = p .. e end
    end
    for anzahl = 1, 3 do
        for i = 1, anzahl do
            local p = "k" .. anzahl .. "_" .. i
            out[#out + 1] = p
            dazu(p, { "Rahmen", "Bild", "Zwei", "Bild2", "Art", "Name", "L1", "W1", "L2", "W2", "L3", "W3", "L4", "W4",
                "Grau", "Gruen", "Hell", "Dunkel", "Aus", "Knopf" })
        end
    end
    for n = 2, C.MAX_PUNKTE do
        out[#out + 1] = "l" .. n
        for i = 1, n do
            local p = "l" .. n .. "_" .. i
            if i < n then dazu(p, { "Strich", "StrichG" }) end
            dazu(p, { "Spaeter", "Fertig", "Loch", "Kern", "Name", "NameJetzt" })
        end
    end
    for i = 1, 2 do
        out[#out + 1] = "t" .. i
        dazu("t" .. i, { "Art", "Was", "Anleitung", "Stand", "Spur", "Balken", "TauschFlaeche", "TauschHell", "TauschText", "TauschKnopf",
            "SoFlaeche", "SoHell", "SoText", "SoKnopf" })
    end
    local umschalt = { "Flaeche", "Hell", "Wahl", "Text", "TextWahl", "Knopf" }
    for i = 1, #C.GROESSEN do
        out[#out + 1] = "g" .. i
        dazu("g" .. i, umschalt)
    end
    for i = 1, C.ARTEN do
        out[#out + 1] = "a" .. i
        dazu("a" .. i, umschalt)
    end
    for _, p in ipairs({ "wZurueck", "wWeiter", "wZu" }) do dazu(p, { "Flaeche", "Hell", "Text", "Knopf" }) end
    out[#out + 1], out[#out + 2] = "wZurueckAus", "wWeiterAus"
    for i = 1, 3 do
        out[#out + 1] = "m" .. i
        dazu("m" .. i, { "Hell", "Text", "TextMitte", "TextRot", "Aus", "Grund", "Knopf" })
    end
    return out
end

-- ------------------------------------------------------------------ Bedienung (ohne Fenster pruefbar)

local function anzeige()
    return g_dedicatedServer == nil and g_client ~= nil and g_currentMission ~= nil
end

local function meinHof()
    if JP.spur ~= nil and JP.spur.meinHof ~= nil then return JP.spur.meinHof() end
    return g_currentMission:getFarmId()
end

local function daten()
    if C.probeDaten ~= nil then return C.probeDaten end
    return JP.daten(meinHof())
end

local function umgebung()
    local darf, konto = true, 0
    if C.probeDaten == nil then
        pcall(function() darf = g_currentMission:getHasPlayerPermission("transferMoney") ~= false end)
    end
    pcall(function() konto = tonumber(g_farmManager:getFarmById(meinHof()).money) or 0 end)
    return { darf = darf, konto = konto }
end

local function sende(name, args)
    if C.probeDaten ~= nil then
        HW.log("jahr", "Fenster-Probe: Aktion " .. name)
        return
    end
    HW.net.sendAction("jahr", name, args)
end

-- steht eine andere Seite da (auch weil der andere geblaettert hat), gilt die Nachfrage nicht mehr
local function seiteGeprueft(ui, s)
    local dateien = {}
    for i, m in ipairs(s.kandidaten or {}) do dateien[i] = tostring(m.kenn or m.datei) end
    local jetzt = table.concat(dateien, "|")
    if ui.dateien ~= nil and ui.dateien ~= jetzt then ui.scharf, ui.aktiv = nil, 1 end
    ui.dateien = jetzt
end

-- ein Druck auf "Diese nehmen": erst scharf, der zweite gilt
function C.nimm(i)
    local ui = C.ui
    if ui == nil or ui.art ~= "wahl" then return end
    local s = (daten() or {})[ui.slot]
    if s == nil or s.zustand ~= "wahl" or (s.kandidaten or {})[i] == nil or not umgebung().darf then return end
    seiteGeprueft(ui, s)
    ui.aktiv = i
    if ui.scharf ~= i then
        ui.scharf, ui.scharfMs = i, 0
        C.male()
        return
    end
    if ui.scharfMs < C.DOPPELT_MS then return end
    sende("gWaehlen", { ui.slot, i, s.kandidaten[i].kenn })
    ui.gewaehlt = i
    C.schliesse()
end

-- Groesse, Art, Seite: der Server rechnet, das Fenster bleibt offen
local function umschalten(groesse, art, seite)
    local ui = C.ui
    ui.scharf = nil
    sende("gAuswahl", { ui.slot, groesse, art, seite })
    C.male()
end

local function wahlSicht()
    local ui = C.ui
    if ui == nil or ui.art ~= "wahl" then return nil end
    local s = (daten() or {})[ui.slot]
    if s == nil or s.zustand ~= "wahl" or s.marten == nil or not umgebung().darf then return nil end
    return s
end

function C.groesse(i)
    local s, g = wahlSicht(), C.GROESSEN[i]
    if s == nil or not s.groessen or g == nil or g == s.groesse then return end
    umschalten(g, "", 1)
end

function C.maschinenArt(i)
    local s = wahlSicht()
    if s == nil or s.marten[i] == nil or s.marten[i] == s.mart then return end
    umschalten("", s.marten[i], 1)
end

function C.blaettern(dir)
    local s = wahlSicht()
    if s == nil then return end
    local seiten, seite = s.mseiten, s.mseite or 1
    if seiten == nil then umschalten("", "", 1)
    elseif seite + dir >= 1 and seite + dir <= seiten then umschalten("", "", seite + dir) end
end

-- "Andere Aufgabe" im linken (1) oder rechten (2) Feld
function C.tausch(k)
    local ui = C.ui
    if ui == nil or ui.art ~= "stand" then return end
    local s = (daten() or {})[ui.slot]
    if s == nil or s.zustand ~= "etappe" or not umgebung().darf then return end
    local e = reihen(s)[k]
    if e == nil or not e.w.tausch then return end
    sende("gTausch", { ui.slot, e.nr, e.w.kid })
    C.male()
end

function C.so(k)
    local ui = C.ui
    if ui == nil or ui.art ~= "stand" then return end
    ui.wie, ui.mehr, ui.regeln, ui.ende, ui.kauf, ui.fokus = k, false, false, false, false, "wieZ"
    C.male()
end

function C.soZurueck()
    local ui = C.ui
    if ui == nil or ui.wie == nil then return end
    local k = ui.wie
    ui.wie, ui.fokus = nil, "s" .. k
    C.male()
    local dlg = C.dialog
    if dlg ~= nil and dlg.hwvOffen and dlg.hwvFokus ~= nil then pcall(dlg.hwvFokus, dlg, "t" .. k .. "SoKnopf") end
end

-- Esc: erst "So geht's" oder "Mehr" zu, dann das Fenster
function C.zurueckTaste()
    local ui = C.ui
    if ui ~= nil and ui.wie ~= nil then return C.soZurueck() end
    if ui ~= nil and ui.art == "stand" and ui.mehr then
        C.mehr()
        local dlg = C.dialog
        if dlg ~= nil and dlg.hwvFokus ~= nil then pcall(dlg.hwvFokus, dlg, "mKnopf") end
        return
    end
    C.schliesse()
end

function C.setzeFokus(wo)
    local ui = C.ui
    if ui == nil then return end
    local neu = ui.fokus ~= wo
    ui.fokus = wo
    local i = tonumber(string.match(tostring(wo or ""), "^k(%d)$"))
    if i ~= nil and ui.aktiv ~= i then
        ui.aktiv, ui.scharf, neu = i, nil, true
    end
    if ui.ende and wo ~= "m3" then ui.ende, neu = false, true end
    if ui.kauf and wo ~= "haupt" then ui.kauf, neu = false, true end
    if neu then C.male() end
end

function C.hauptKnopf()
    local ui = C.ui
    local s = ui ~= nil and (daten() or {})[ui.slot] or nil
    if s == nil or ui.art ~= "stand" then return end
    local h = C.haupt(s, umgebung(), ui.kauf)
    if h == nil or h.aus then return end
    if h.art == "abholen" and s.preis ~= nil then      -- Kauf: erst scharf, der zweite Druck gilt
        if not ui.kauf then
            ui.kauf, ui.scharfMs = true, 0
            C.male()
            return
        end
        if ui.scharfMs < C.DOPPELT_MS then return end
    end
    if h.art == "zahlen" then sende("besuchZahlen", { ui.slot })
    elseif h.art == "abholen" then sende("gAbholen", { ui.slot }) end
    C.schliesse()
    if h.art == "karte" then
        local ok, err = pcall(function()
            if h.ab ~= nil and JP.marke.zeigeStelle ~= nil and JP.marke.zeigeStelle(h.ab.x, h.ab.z) then return end
            if h.ort ~= nil then JP.marke.zeige(h.ort) end
        end)
        if not ok then warne("Karte", err) end
    end
end

function C.mehr()
    local ui = C.ui
    if ui == nil then return end
    ui.mehr, ui.regeln, ui.ende, ui.kauf = not ui.mehr, false, false, false
    C.male()
end

function C.mehrWahl(i)
    local ui = C.ui
    local s = ui ~= nil and (daten() or {})[ui.slot] or nil
    if s == nil or not ui.mehr then return end
    local env = umgebung()
    if i == 1 then
        if s.kannRest ~= true or not env.darf or JP.restAbgeben == nil then return end
        sende("gRest", { ui.slot })
        C.schliesse()
    elseif i == 2 then
        ui.regeln, ui.ende = not ui.regeln, false
        C.male()
    elseif i == 3 then
        if not env.darf then return end
        if not ui.ende then
            ui.ende, ui.scharfMs = true, 0
            C.male()
        elseif ui.scharfMs >= C.DOPPELT_MS then
            sende("fBeenden", { ui.slot })
            C.schliesse()
        end
    end
end

-- ------------------------------------------------------------------ Fenster

-- reihe: Zeile fuer das Steuerkreuz in der Maschinenwahl
local function alleKnoepfe()
    local out = { { id = "fZuKnopf", wo = "zu" } }
    for i = 1, #C.GROESSEN do out[#out + 1] = { id = "g" .. i .. "Knopf", wo = "g" .. i, reihe = 1 } end
    for i = 1, C.ARTEN do out[#out + 1] = { id = "a" .. i .. "Knopf", wo = "a" .. i, reihe = 2 } end
    out[#out + 1] = { id = "hKnopf", wo = "haupt" }
    out[#out + 1] = { id = "mKnopf", wo = "mehr" }
    for i = 1, 3 do out[#out + 1] = { id = "m" .. i .. "Knopf", wo = "m" .. i } end
    for anzahl = 1, 3 do
        for i = 1, anzahl do out[#out + 1] = { id = "k" .. anzahl .. "_" .. i .. "Knopf", wo = "k" .. i, reihe = 3 } end
    end
    -- nach Hauptknopf und "Mehr", damit die Auswahl beim Oeffnen dort steht
    out[#out + 1] = { id = "t1SoKnopf", wo = "s1" }
    out[#out + 1] = { id = "t2SoKnopf", wo = "s2" }
    out[#out + 1] = { id = "wieZKnopf", wo = "wieZ" }
    out[#out + 1] = { id = "t1TauschKnopf", wo = "t1" }
    out[#out + 1] = { id = "t2TauschKnopf", wo = "t2" }
    out[#out + 1] = { id = "wZurueckKnopf", wo = "zurueck", reihe = 4 }
    out[#out + 1] = { id = "wWeiterKnopf", wo = "weiter", reihe = 4 }
    out[#out + 1] = { id = "wZuKnopf", wo = "zu", reihe = 4 }
    return out
end

local KNOEPFE_ALLE = alleKnoepfe()

local function erzeuge()
    local cls = {}
    local dlg = MessageDialog.new(nil, Class(cls, MessageDialog))
    local IDS, KNOEPFE = C.ids(), alleKnoepfe()

    -- mehrzeilige Namen: jede Zeile fuer sich kuerzen, sonst frisst die erste die zweite
    local function gekuerzt(el, text)
        if type(text) ~= "string" or string.find(text, "\n", 1, true) == nil then return text end
        if Utils == nil or Utils.limitTextToWidth == nil or el.textSize == nil then return text end
        local breit = el.textMaxWidth or (el.absSize or {})[1]
        if breit == nil then return text end
        local out = {}
        if setTextBold ~= nil then setTextBold(el.textBold == true) end
        for zeile in string.gmatch(text, "[^\n]+") do
            out[#out + 1] = Utils.limitTextToWidth(zeile, el.textSize, breit * 0.98, false, "...")
        end
        if setTextBold ~= nil then setTextBold(false) end
        return table.concat(out, "\n")
    end

    function cls:hwvMale(b)
        for _, id in ipairs(IDS) do
            local el = self[id]
            if el ~= nil and el.setVisible ~= nil then
                el:setVisible(b.an[id] == true)
                if b.text[id] ~= nil and el.setText ~= nil then
                    local name = string.match(id, "^k%d_%dName$") ~= nil       -- nur die Maschinennamen, sonst bricht der Text selbst um
                    el:setText(name and gekuerzt(el, b.text[id]) or b.text[id])
                end
                if b.bild[id] ~= nil and el.setImageFilename ~= nil and self.hwvBilder[id] ~= b.bild[id] then
                    self.hwvBilder[id] = b.bild[id]
                    pcall(function()
                        el:setImageFilename(b.bild[id])
                        if el.setImageUVs ~= nil then el:setImageUVs(nil, 0, 0, 0, 1, 1, 0, 1, 1) end
                    end)
                end
            end
        end
        for id, anteil in pairs(b.balken or {}) do
            local el, spur = self[id], self[string.gsub(id, "Balken$", "Spur")]
            if el ~= nil and el.setSize ~= nil and spur ~= nil and spur.size ~= nil then
                pcall(el.setSize, el, spur.size[1] * anteil, spur.size[2])
            end
        end
    end

    -- Maschinenwahl mit Umschaltern: links/rechts in der Zeile, oben/unten zwischen Groesse, Art, Karten, Fuss
    function cls:hwvZeilen(b, wunsch)
        local zeilen, ziel = {}, nil
        for r = 1, 4 do
            local zeile = {}
            for _, k in ipairs(KNOEPFE) do
                if k.reihe == r and b.an[k.id] and self[k.id] ~= nil then
                    zeile[#zeile + 1] = self[k.id]
                    if k.id == wunsch then ziel = self[k.id] end
                    if r == 3 and ziel == nil and wunsch == nil then ziel = self[k.id] end
                end
            end
            if #zeile > 0 then zeilen[#zeilen + 1] = zeile end
        end
        for r, zeile in ipairs(zeilen) do
            local oben, unten = zeilen[r - 1] or zeilen[#zeilen], zeilen[r + 1] or zeilen[1]
            for i, el in ipairs(zeile) do
                FocusManager:linkElements(el, FocusManager.LEFT, zeile[i - 1] or zeile[#zeile])
                FocusManager:linkElements(el, FocusManager.RIGHT, zeile[i + 1] or zeile[1])
                FocusManager:linkElements(el, FocusManager.TOP, oben[math.min(i, #oben)])
                FocusManager:linkElements(el, FocusManager.BOTTOM, unten[math.min(i, #unten)])
            end
        end
        if ziel == nil then
            for _, k in ipairs(KNOEPFE) do
                if k.reihe == 3 and b.an[k.id] then ziel = ziel or self[k.id] end
            end
        end
        ziel = ziel or (zeilen[1] or {})[1]
        if ziel ~= nil and FocusManager.setFocus ~= nil then FocusManager:setFocus(ziel) end
    end

    -- der Knopf zu dem, was gerade ausgewaehlt ist (nil: es gibt ihn nicht mehr)
    function cls:hwvKnopfZu(wo)
        local b = self.hwvBild
        for _, k in ipairs(KNOEPFE) do
            if k.wo == wo and b.an[k.id] and (string.sub(k.id, 1, 1) ~= "k" or b.an[(string.gsub(k.id, "Knopf$", ""))]) then
                return k.id
            end
        end
        return nil
    end

    -- Steuerkreuz: links/rechts durch die Karten, oben das Schliessen
    function cls:hwvFokus(wunsch)
        if FocusManager == nil or FocusManager.linkElements == nil then return end
        if self.hwvBild.an.unten then return self:hwvZeilen(self.hwvBild, wunsch) end
        local reihe, zu = {}, self.fZuKnopf
        local b = self.hwvBild
        for _, k in ipairs(KNOEPFE) do
            if k.wo ~= "zu" and b.an[k.id] then reihe[#reihe + 1] = self[k.id] end
        end
        for i, el in ipairs(reihe) do
            FocusManager:linkElements(el, FocusManager.LEFT, reihe[i - 1] or reihe[#reihe])
            FocusManager:linkElements(el, FocusManager.RIGHT, reihe[i + 1] or reihe[1])
            FocusManager:linkElements(el, FocusManager.TOP, zu)
            FocusManager:linkElements(el, FocusManager.BOTTOM, zu)
        end
        if reihe[1] ~= nil then
            for _, dir in ipairs({ "LEFT", "RIGHT", "TOP", "BOTTOM" }) do
                FocusManager:linkElements(zu, FocusManager[dir], reihe[1])
            end
            local ziel = reihe[1]
            for _, k in ipairs(KNOEPFE) do
                if k.id == wunsch and b.an[k.id] and self[k.id] ~= nil then ziel = self[k.id] end
            end
            if FocusManager.setFocus ~= nil then FocusManager:setFocus(ziel) end
        end
    end

    function cls:hwvOnOpen()
        MessageDialog.onOpen(self)
        self.hwvOffen, self.hwvBilder = true, {}
        C.male()
        local ok, err = pcall(self.hwvFokus, self)
        if not ok then warne("Fokus", err) end
    end

    function cls:hwvOnClose()
        self.hwvOffen = false
        MessageDialog.onClose(self)
        C.beende()
    end

    function cls:onClickBack()          -- Esc
        C.zurueckTaste()
        return false
    end

    -- kein Knopf traegt MENU_BACK, darum kaeme Esc sonst nie an
    function cls:inputEvent(action, value, eventUsed)
        local eltern = cls.superClass ~= nil and cls:superClass() or MessageDialog
        if eltern.inputEvent ~= nil then eventUsed = eltern.inputEvent(self, action, value, eventUsed) end
        if not eventUsed and InputAction ~= nil and action == InputAction.MENU_BACK then
            self:onClickBack()
            eventUsed = true
        end
        return eventUsed
    end

    -- was unter Maus oder Auswahl liegt
    function cls:update(dt)
        local eltern = cls.superClass ~= nil and cls:superClass() or MessageDialog
        if eltern.update ~= nil then eltern.update(self, dt) end
        if C.ui == nil or self.hwvBild == nil then return end
        local fokus, maus = nil, nil
        for _, k in ipairs(KNOEPFE) do
            local el = self[k.id]
            if el ~= nil and self.hwvBild.an[k.id] then
                if el.getIsHighlighted ~= nil and el:getIsHighlighted() then maus = { el = el, wo = k.wo } end
                if el.getIsFocused ~= nil and el:getIsFocused() then fokus = k.wo end
            end
        end
        -- die Maus zieht die Auswahl mit: sonst druecken Leertaste und Klick zwei verschiedene Knoepfe
        if maus ~= nil and maus.wo ~= fokus and FocusManager ~= nil and FocusManager.setFocus ~= nil then
            pcall(FocusManager.setFocus, FocusManager, maus.el)
        end
        local wo = maus ~= nil and maus.wo or fokus
        if wo ~= nil then C.setzeFokus(wo) end
    end

    cls.onClickHwvZu = function() C.schliesse() end
    cls.onClickHwvZurueck = function() C.blaettern(-1) end
    cls.onClickHwvWeiter = function() C.blaettern(1) end
    for i = 1, #C.GROESSEN do cls["onClickHwvG" .. i] = function() C.groesse(i) end end
    for i = 1, C.ARTEN do cls["onClickHwvA" .. i] = function() C.maschinenArt(i) end end
    for i = 1, 2 do cls["onClickHwvT" .. i] = function() C.tausch(i) end end
    for i = 1, 2 do cls["onClickHwvS" .. i] = function() C.so(i) end end
    cls.onClickHwvWieZurueck = function() C.soZurueck() end
    cls.onClickHwvHaupt = function() C.hauptKnopf() end
    cls.onClickHwvMehr = function(self)
        C.mehr()
        pcall(self.hwvFokus, self, "mKnopf")
    end
    for i = 1, 3 do
        cls["onClickHwvK" .. i] = function() C.nimm(i) end
        cls["onClickHwvM" .. i] = function() C.mehrWahl(i) end
    end
    return dlg
end

function C.lade()
    if C.dialog ~= nil then return true end
    local ok, grund = pcall(function()
        g_gui:loadProfiles(HW.dir .. "gui/vorhabenProfiles.xml")
        local dlg = erzeuge()
        g_gui:loadGui(HW.dir .. "gui/HWVorhabenDialog.xml", "HWVorhabenDialog", dlg)
        -- loadGui wirft bei einem Fehler im XML nicht
        if dlg.fTitel == nil or dlg.k3_3Knopf == nil or dlg.m3Knopf == nil or dlg.a9Knopf == nil then error("Felder fehlen nach dem Laden") end
        C.dialog = dlg
    end)
    if not ok then
        warne("laden", grund)
        C.dialog = nil
    end
    return C.dialog ~= nil
end

function C.male()
    local dlg, ui = C.dialog, C.ui
    if dlg == nil or ui == nil or not dlg.hwvOffen then return end
    local ok, err = pcall(function()
        local data = daten()
        if ui.art == "wahl" and data ~= nil and data[ui.slot] ~= nil then seiteGeprueft(ui, data[ui.slot]) end
        local b = C.bild(data, ui, umgebung())
        if b == nil then
            C.schliesse()
            return
        end
        local vorher = dlg.hwvBild
        dlg.hwvBild = b
        dlg:hwvMale(b)
        local knoepfe = {}
        for _, k in ipairs(KNOEPFE_ALLE) do
            if b.an[k.id] then knoepfe[#knoepfe + 1] = k.id end
        end
        knoepfe = table.concat(knoepfe, " ")
        -- andere Knoepfe als eben: das Steuerkreuz neu verbinden, die Auswahl bleibt, wo sie geht
        if vorher ~= nil and dlg.hwvKnoepfe ~= knoepfe then
            local wo = C.ui.fokus
            local id = wo ~= nil and dlg:hwvKnopfZu(wo) or nil
            if id == nil and C.ui.art == "stand" then id = "mKnopf" end
            dlg:hwvFokus(id)
        end
        dlg.hwvKnoepfe = knoepfe
    end)
    if not ok then warne("zeichnen", err) end
end

-- ------------------------------------------------------------------ Ablauf

function C.offen() return C.ui ~= nil end

-- nach dem Schliessen (auch durch Esc oder das Spiel)
function C.beende()
    local ui = C.ui
    if ui == nil then return end
    C.ui, C.probeDaten = nil, nil
    -- "fertig" erst im naechsten Bild: dann ist das Fenster wirklich zu und ein Gespraech kann weitergehen
    if ui.fertig ~= nil then C.danach = { fn = ui.fertig, wert = ui.gewaehlt } end
end

function C.schliesse()
    local dlg = C.dialog
    if dlg ~= nil and dlg.hwvOffen then
        local ok, err = pcall(dlg.close, dlg)
        if not ok then warne("schliessen", err) end
        dlg.hwvOffen = false
    end
    C.beende()
end

local function oeffne(w)
    local ui = { art = w.art, slot = w.slot, fertig = w.fertig, aktiv = 1 }
    if C.bild(daten(), ui, umgebung()) == nil then return false end
    C.ui = ui
    local ok, gezeigt = pcall(g_gui.showDialog, g_gui, "HWVorhabenDialog")
    if not ok or gezeigt == nil then
        C.ui = nil
        warne("zeigen", gezeigt)
        if w.fertig ~= nil then pcall(w.fertig, nil) end
    end
    return true
end

local function bereit()
    return JP.gespraech == nil or JP.gespraech.laeuft == nil or not JP.gespraech.laeuft()
end

local function wuensche(art, slot, fertig)
    if not SLOTS[slot or ""] or not anzeige() or g_gui == nil or not C.lade() then return false end
    if C.ui ~= nil then C.schliesse() end
    C.wunsch = { art = art, slot = slot, fertig = fertig, ms = 0 }
    return true
end

-- Geoeffnet wird im naechsten Bild: erst geht das Gespraech zu, und der Stand vom Server darf nachkommen
function C.wahl(slot, fertig) return wuensche("wahl", slot, fertig) end
function C.stand(slot) return wuensche("stand", slot, nil) end

function C.update(dt)
    dt = dt or 0
    local d = C.danach
    if d ~= nil then
        C.danach = nil
        local ok, err = pcall(d.fn, d.wert)
        if not ok then warne("fertig", err) end
    end
    local w = C.wunsch
    if w ~= nil then
        w.ms = w.ms + dt
        local ok, auf = pcall(function() return bereit() and oeffne(w) end)
        if not ok then warne("oeffnen", auf) end
        if (ok and auf) or not ok or w.ms > C.WARTEN_MS then
            C.wunsch = nil
            if not (ok and auf) and w.fertig ~= nil then pcall(w.fertig, nil) end
        end
    end
    local ui = C.ui
    if ui == nil then return end
    if ui.scharfMs ~= nil then ui.scharfMs = ui.scharfMs + dt end
    -- jemand anderes hat das Fenster geschlossen
    if C.dialog == nil or not C.dialog.hwvOffen
        or (g_gui.getIsDialogVisible ~= nil and not g_gui:getIsDialogVisible()) then
        C.schliesse()
        return
    end
    ui.uhr = (ui.uhr or 0) + dt
    if ui.uhr >= C.TAKT_MS then          -- der andere kann inzwischen gewaehlt oder gezahlt haben
        ui.uhr = 0
        C.male()
    end
end

-- zum Ansehen im Spiel ohne laufendes Vorhaben: 1 bis 3 Maschinen aus dem Laden. Es wird nichts geschickt.
-- JP.fenster.probe("wahl", 3)  /  JP.fenster.probe("stand")
function C.probe(art, n, dateien)
    if dateien == nil then
        dateien = {}
        for _, item in ipairs(g_storeManager:getItems()) do
            if #dateien < 3 and string.find(tostring(item.categoryName), "TRACTOR") ~= nil
                and item.showInStore ~= false then dateien[#dateien + 1] = item.xmlFilename end
        end
    end
    local kandidaten = {}
    for i = 1, math.min(n or 3, #dateien) do
        local item = g_storeManager:getItemByXMLFilename(dateien[i])
        kandidaten[i] = { name = item.name, datei = dateien[i], neu = item.price, alt = 60 - i * 12, std = 400 * i,
            seite = ({ "feld", "tiere", "beide" })[i] }
    end
    local s = { id = "scheune", kapitel = 1, slot = "reihe", art = "geschenk", wer = "werkstatt",
        werText = "hw_jp_wer_werkstatt", etappen = 5, anteil = 36000, raten = 5, kandidaten = kandidaten,
        zustand = art == "stand" and "etappe" or "wahl" }
    if art == "stand" then
        s.etappe, s.betrag, s.bezahlt, s.gezahlt, s.regel = 2, 10100, false, 2500, "eine"
        s.datei, s.maschine = dateien[1], kandidaten[1] and kandidaten[1].name
        s.wege = { { seite = "feld", kid = "JF_mahdpresse", ok = false, teile = { "3 / 7" } },
            { seite = "tiere", kid = "JT_sitz", ok = true, teile = {} } }
        s.anteile = { 0.45, 1 }
    end
    if C.ui ~= nil then C.schliesse() end
    if art ~= "stand" then
        s.marten = { "schlepper", "boden", "saat", "ernte", "gruenland", "transport", "hof", "forst", "gespann" }
        s.mart, s.mseite, s.mseiten, s.groesse, s.groessen, s.neuEtwa = "schlepper", 2, 5, "mittel", true, 180000
    else
        for _, w in ipairs(s.wege) do w.tausch = not w.ok end
    end
    C.probeDaten = { reihe = s }
    local ok = wuensche(art == "stand" and "stand" or "wahl", "reihe", nil)
    if not ok then C.probeDaten = nil end
    return ok
end

function C.abbau()
    C.wunsch, C.danach = nil, nil
    if C.ui ~= nil then
        C.ui.fertig = nil
        C.schliesse()
    end
    C.dialog, C.probeDaten = nil, nil
    if g_currentMission ~= nil then g_currentMission.hofFenster = nil end
end

-- ------------------------------------------------------------------ "Heute": Ansehen

local zeilenVorher = JP.zeilen
function JP.zeilen(farmId)
    local out = zeilenVorher(farmId)
    if out == nil then return nil end
    local data = JP.daten(farmId)
    if data == nil then return out end
    for _, slot in ipairs({ "fest", "reihe" }) do
        local s = data[slot]
        if s ~= nil and (s.zustand == "wahl" or s.zustand == "etappe" or s.zustand == "warten" or s.zustand == "uebergabe") then
            local schluessel, da = "hof:hwJahr:" .. slot, false
            for _, r in ipairs(out) do
                local k = tostring(r.key)
                if (k == schluessel or string.sub(k, 1, #schluessel + 1) == schluessel .. ":")
                    and string.find(k, ":frage:", 1, true) == nil then
                    da = true
                    if r.aktion == nil then
                        r.aktion = { text = T("hw_jf_ansehen"), disabled = false, run = function()
                            if s.zustand == "wahl" then C.wahl(slot) else C.stand(slot) end
                        end }
                    end
                end
            end
            if not da and s.zustand == "wahl" then
                table.insert(out, 1, { key = schluessel .. ":wahl", block = "lang", revier = s.schwer or "beide",
                    text = titelVon(s), rechts = T("hw_jf_heute_wahl"),
                    blatt = { { T("hw_jp_ui_l_stand"), T("hw_jf_heute_wahl") }, { "", T("hw_jf_heute_wahl_lang") } },
                    aktion = { text = T("hw_jf_ansehen"), disabled = false, run = function() C.wahl(slot) end } })
            end
        end
    end
    return out
end

local abbauVorher = JP.abbau
function JP.abbau()
    C.abbau()
    if abbauVorher ~= nil then return abbauVorher() end
end

addModEventListener({
    update = function(_, dt)
        if g_currentMission ~= nil and g_currentMission.hofFenster == nil and anzeige() then
            g_currentMission.hofFenster = { api = 1, wahl = C.wahl, stand = C.stand }
        end
        C.update(dt)
    end,
    deleteMap = function() C.abbau() end,
})
