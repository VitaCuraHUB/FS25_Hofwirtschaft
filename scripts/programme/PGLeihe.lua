-- FS25_Hofwirtschaft - Modul 2 Programme: Leihliste (nur Server).
-- Die Leihliste erzeugt scripts/hub/leihliste.ps1 im Hauptrepo (je Paket eine Datei paket-N-leihliste.xml).
-- Sie wird UNVERAENDERT nach  <modSettings>/FS25_Hofwirtschaft/leihliste.xml  kopiert (Server). Clients brauchen sie
-- nicht: Auswahl und Props entstehen auf dem Server, die Clients bekommen sie ueber RedTapes Ereignisse.
--
-- Format:
--   <leihliste version="1" paket="6" erzeugt="...">
--     <eintrag id="L0001" kategorie="drescher" stufen="CBA" mod="FS25_xyz" datei="vehicles/x/x.xml"
--              marke="CLAAS" name="Trion 750" preis="329220" selbstfahrer="true">
--       <partner mod="" datei="data/vehicles/claas/convioFlex1080/convioFlex1080.xml" name="Convio Flex 1080" preis="97000" fuer="getreide"/>
--     </eintrag>
--   </leihliste>
--   mod = Dateiname der Mod ohne ".zip"; leer = Grundspiel. datei = Pfad im Mod bzw. "data/vehicles/..." im Grundspiel.
--   fuer = "getreide" | "mais" | "alle" (welcher Vorsatz zu welcher Frucht passt)
-- UNGETESTET im Spiel: Pfadbildung fuer Mod-Fahrzeuge (g_modNameToDirectory .. datei) und Grundspiel-Pfade.

PGL = { eintraege = {}, byId = {}, gueltig = {}, geladen = false, geprueft = false, quelle = "", paket = "", fehler = nil }

local function lies(xml, key, attr)
    return getXMLString(xml, key .. "#" .. attr)
end

-- Pfad der Leihliste (Server)
function PGL.pfad()
    local dir = getUserProfileAppPath() .. "modSettings/FS25_Hofwirtschaft/"
    return dir, dir .. "leihliste.xml"
end

-- Setzt die Eintraege direkt (Tests, Neuladen). Jeder Eintrag: id, kategorie, stufen, mod, datei, name, preis, partner
function PGL.setze(liste, paket)
    PGL.eintraege = {}
    PGL.byId = {}
    PGL.gueltig = {}
    PGL.geprueft = false
    for _, e in ipairs(liste or {}) do
        if type(e) == "table" and e.id ~= nil and e.kategorie ~= nil and e.datei ~= nil and PGL.byId[e.id] == nil then
            e.partner = e.partner or {}
            e.preis = tonumber(e.preis) or 0
            e.stufen = e.stufen or ""
            PGL.eintraege[#PGL.eintraege + 1] = e
            PGL.byId[e.id] = e
        end
    end
    PGL.paket = tostring(paket or "")
    PGL.geladen = #PGL.eintraege > 0
end

-- liest die Datei. Liefert ok, anzahl oder false, grund. Fehlt die Datei, bleibt die Liste leer (Programme ruhen).
function PGL.laden()
    local _, path = PGL.pfad()
    if not fileExists(path) then
        PGL.setze({}, "")
        PGL.fehler = "keine Leihliste unter " .. path
        return false, PGL.fehler
    end
    local xml = loadXMLFile("HWLeihliste", path)
    if xml == nil or xml == 0 then
        PGL.setze({}, "")
        PGL.fehler = "Leihliste unlesbar: " .. path
        return false, PGL.fehler
    end
    local liste = {}
    local i = 0
    while true do
        local key = string.format("leihliste.eintrag(%d)", i)
        if not hasXMLProperty(xml, key) then break end
        local e = {
            id = lies(xml, key, "id"), kategorie = lies(xml, key, "kategorie"), stufen = lies(xml, key, "stufen") or "",
            mod = lies(xml, key, "mod") or "", datei = lies(xml, key, "datei"), marke = lies(xml, key, "marke") or "",
            name = lies(xml, key, "name") or "", preis = getXMLInt(xml, key .. "#preis") or 0,
            selbstfahrer = getXMLBool(xml, key .. "#selbstfahrer") == true,
            partner = {},
        }
        local j = 0
        while true do
            local pk = string.format("%s.partner(%d)", key, j)
            if not hasXMLProperty(xml, pk) then break end
            e.partner[#e.partner + 1] = { mod = lies(xml, pk, "mod") or "", datei = lies(xml, pk, "datei"),
                name = lies(xml, pk, "name") or "", preis = getXMLInt(xml, pk .. "#preis") or 0, fuer = lies(xml, pk, "fuer") or "alle" }
            j = j + 1
        end
        liste[#liste + 1] = e
        i = i + 1
    end
    local paket = getXMLString(xml, "leihliste#paket") or ""
    delete(xml)
    PGL.setze(liste, paket)
    PGL.fehler = nil
    return true, #PGL.eintraege
end

-- ------------------------------------------------------------------ Pfade und Pruefung

-- Shop-Pfad eines Fahrzeugs oder nil. Probiert Mod-Verzeichnis bzw. Grundspiel-Schreibweisen.
function PGL.aufloesen(mod, datei)
    if type(datei) ~= "string" or datei == "" then return nil end
    local kandidaten = {}
    if mod ~= nil and mod ~= "" then
        local dir = nil
        pcall(function() dir = g_modNameToDirectory ~= nil and g_modNameToDirectory[mod] or nil end)
        if dir == nil then return nil end
        if string.sub(dir, -1) ~= "/" then dir = dir .. "/" end
        kandidaten[1] = dir .. datei
    else
        kandidaten[1] = datei
        kandidaten[2] = "$" .. datei
    end
    for _, c in ipairs(kandidaten) do
        local item = nil
        pcall(function() item = g_storeManager:getItemByXMLFilename(c) end)
        if item ~= nil then return c end
    end
    return nil
end

-- Anzeigename aus dem Shop (Name in der Spielsprache des Servers, Marke aus dem Markenverzeichnis); sonst die Daten der Liste.
-- Die Katalogdaten enthalten manchmal mehrere Sprachen hintereinander - im Spiel steht der echte Name.
function PGL.anzeigeName(pfad, fallbackName, fallbackMarke)
    local name, marke = nil, nil
    pcall(function()
        local item = g_storeManager:getItemByXMLFilename(pfad)
        if item ~= nil then
            if type(item.name) == "string" and item.name ~= "" then name = item.name end
            local b = g_brandManager ~= nil and g_brandManager.indexToBrand ~= nil and g_brandManager.indexToBrand[item.brandIndex] or nil
            if b ~= nil and type(b.title) == "string" then marke = b.title end
        end
    end)
    name = name or fallbackName or "?"
    marke = marke or fallbackMarke
    if marke ~= nil and marke ~= "" and string.find(string.lower(name), string.lower(marke), 1, true) == nil then
        return marke .. " " .. name
    end
    return name
end

-- Pfade eines Eintrags fuer einen Vorsatz ("getreide" | "mais" | nil): Hauptfahrzeug zuerst, dann Partner.
-- Liefert pfade, namen, fehlt (true, wenn etwas Noetiges nicht aufloesbar ist)
function PGL.pfade(e, vorsatz)
    local pfade, namen = {}, {}
    local haupt = PGL.aufloesen(e.mod, e.datei)
    if haupt == nil then return {}, {}, true end
    pfade[1], namen[1] = haupt, PGL.anzeigeName(haupt, e.name, e.marke)
    local passend = false
    for _, p in ipairs(e.partner or {}) do
        local f = p.fuer or "alle"
        if f == "alle" or vorsatz == nil and f == "getreide" or f == vorsatz then
            local pfad = PGL.aufloesen(p.mod, p.datei)
            if pfad ~= nil then
                pfade[#pfade + 1], namen[#namen + 1] = pfad, PGL.anzeigeName(pfad, p.name, "")
                passend = true
            end
        end
    end
    local fehlt = false
    if e.selbstfahrer and not passend then fehlt = true end
    return pfade, namen, fehlt
end

function PGL.preis(e, vorsatz)
    local summe = e.preis or 0
    for _, p in ipairs(e.partner or {}) do
        local f = p.fuer or "alle"
        if f == "alle" or vorsatz == nil and f == "getreide" or f == vorsatz then summe = summe + (p.preis or 0) end
    end
    return summe
end

-- gueltig = Hauptfahrzeug und (bei Selbstfahrern) ein passender Partner sind im Shop bekannt
function PGL.pruefe()
    PGL.gueltig = {}
    local zaehler = {}
    for _, e in ipairs(PGL.eintraege) do
        local _, _, fehlt = PGL.pfade(e, nil)
        local ok = not fehlt
        PGL.gueltig[e.id] = ok
        if ok then zaehler[e.kategorie] = (zaehler[e.kategorie] or 0) + 1 end
    end
    PGL.zaehler = zaehler
    PGL.geprueft = true
    return zaehler
end

function PGL.istGueltig(e)
    return PGL.gueltig[e.id] == true
end

-- Anzahl gueltiger Eintraege der Kategorien (optional nur einer Stufe)
function PGL.anzahl(kategorien, stufe)
    local set = {}
    for _, k in ipairs(kategorien) do set[k] = true end
    local n = 0
    for _, e in ipairs(PGL.eintraege) do
        local ok = (not PGL.geprueft) or PGL.gueltig[e.id]     -- vor der Pruefung (Shop noch nicht da) zaehlt jeder Eintrag
        if set[e.kategorie] and ok and (stufe == nil or PGR.stufeErlaubt(e, stufe)) then n = n + 1 end
    end
    return n
end

-- hat der Eintrag einen Mais-Vorsatz (fuer P3 Kultur Mais)?
function PGL.hatVorsatz(e, vorsatz)
    for _, p in ipairs(e.partner or {}) do
        if p.fuer == vorsatz and PGL.aufloesen(p.mod, p.datei) ~= nil then return true end
    end
    return false
end
