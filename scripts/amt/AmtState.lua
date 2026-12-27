-- FS25_Hofwirtschaft - Amt (Modul 3): Zustand, Speichern/Laden, Hilfen fuer Texte und Hoefe.
-- Server: voller Zustand (wird unter hofwirtschaft.amt gespeichert). Client: nur, was seine Haken brauchen
-- (Steuerberater ja/nein fuer die Steuerschaetzung) - kommt ueber encodeState/applyState.
-- Nur ASCII, gueltig fuer Lua 5.1 und Luau.

HW.amt = HW.amt or {}
local A = HW.amt

A.S = { grants = {}, vz = {}, berater = {}, hinweis = {}, bauHist = {}, gebaut = {}, abgelaufen = {} }
local S = A.S

-- grants[grantId]  = { farm, nachfristBis (0 = keine), offen = {ids}, zusage (0 = keine), verfall, warnt = bool, neu = bool (mit der Aussicht-Fassung gestellt), regel (2 = neue Regel), betrag (bei Regel 2 beim Antrag festgeschrieben) }
-- gebaut[uniqueId]  = { farm, grant, betrag, monat, xml, zurueck }  gefoerderte Gebaeude nach Regel 2 (Rueckforderung)
-- abgelaufen        = { { farm, xml, monat }, ... }          verfallene Zusagen (Grund beim spaeteren Bau)
-- bauHist[farm]    = { Monat einer Zusage, ... }
-- vz[farm][steuerjahr] = { basis, rate, befreit, gezahlt = { [kalendermonat] = Euro }, summe, abgerechnet }
-- berater[farm]    = { aktiv = bool, jahr = Kalenderjahr der Zahlung, gezahlt = Euro }
-- hinweis[farm]    = { [schluessel] = Monat }  (merkt, welche Einblendung schon kam)

function S.reset()
    S.grants, S.vz, S.berater, S.hinweis, S.bauHist = {}, {}, {}, {}, {}
    S.gebaut, S.abgelaufen = {}, {}
end

-- ------------------------------------------------------------------ Hilfen

local unpackFn = unpack or table.unpack

-- Text aus der eigenen Mod-Umgebung, mit string.format. Fehlt der Text, kommt der Schluessel zurueck.
function A.text(key, ...)
    local raw = nil
    pcall(function() raw = HW.monthShift(g_i18n:getText(key, HW.modName)) end)
    if raw == nil then return key end
    if select("#", ...) == 0 then return raw end
    local ok, res = pcall(string.format, raw, ...)
    if ok then return res end
    return raw
end

function A.money(v)
    return HW.money.text(v)
end

-- Menue-Zeile im Zellformat des Kerns (Vertrag v2): { Zelle1, Zelle2, Zelle3 }. Zelle 1 ist ein Textschluessel
-- mit Platzhaltern { key = "hw_amt_...", arg1, arg2 }; Argumente duerfen selbst Zellen sein ({ geld = 5 }, { monat = 27 }).
-- Der Client uebersetzt - der Server kennt seine Sprache nicht.
function A.row(key, args, c2, c3)
    local cell = { key = key }
    for i, a in ipairs(args or {}) do cell[i] = a end
    local r = { cell, "", "" }
    if c2 ~= nil then r[2] = c2 end
    if c3 ~= nil then r[3] = c3 end
    return r
end

-- Kalendermonat (ohne Jahr) als Zelle: der Textschluessel wird beim Client uebersetzt
function A.monthCell(moy)
    return { key = "hw_amt_monat_" .. tostring(moy) }
end

-- Namen eines Gebaeudes aus dem Shop (xmlFilename), sonst ein neutraler Text
function A.storeName(xmlFilename)
    local name = nil
    pcall(function()
        local item = HW.vehicles.resolveItem(xmlFilename)
        if item ~= nil then name = item.name end
    end)
    if name == nil or name == "" then return A.text("hw_amt_gebaeude_unbekannt") end
    return name
end

-- echter Hof (mit Mitgliedern; nicht Zuschauer, nicht der Rundgang-Hof des Spiels)
function A.istHof(farmId)
    if HW.vehicles ~= nil and HW.vehicles.isRealFarm ~= nil then return HW.vehicles.isRealFarm(farmId) == true end
    return type(farmId) == "number" and farmId > 0
end

-- Gibt es den Hof noch? (ein Hof ohne Mitglieder bleibt bestehen, sein Stand ruht nur)
function A.hofExistiert(farmId)
    local fm = type(FarmManager) == "table" and FarmManager or {}
    if type(farmId) ~= "number" or farmId <= 0 or farmId == fm.SPECTATOR_FARM_ID
        or farmId == (fm.GUIDED_TOUR_FARM_ID or 14) or farmId == (fm.INVALID_FARM_ID or 15) then return false end
    if g_farmManager == nil or type(g_farmManager.getFarmById) ~= "function" then return true end
    local ok, farm = pcall(g_farmManager.getFarmById, g_farmManager, farmId)
    if not ok then return true end
    return type(farm) == "table" and farm.isSpectator ~= true
end

-- alles, was an einer Hofnummer haengt, entfernen (Hof geloescht, die Nummer wird neu vergeben)
function A.hofVergessen(farmId)
    S.vz[farmId], S.berater[farmId], S.hinweis[farmId], S.bauHist[farmId] = nil, nil, nil, nil
    local weg = {}
    for id, g in pairs(S.grants) do
        if g.farm == farmId then weg[#weg + 1] = id end
    end
    for _, id in ipairs(weg) do S.grants[id] = nil end
    local bau = {}
    for uid, e in pairs(S.gebaut) do
        if e.farm == farmId then bau[#bau + 1] = uid end
    end
    for _, uid in ipairs(bau) do S.gebaut[uid] = nil end
    for i = #S.abgelaufen, 1, -1 do
        if S.abgelaufen[i].farm == farmId then table.remove(S.abgelaufen, i) end
    end
end

-- alle echten Hoefe
function A.farmIds()
    local ids = {}
    pcall(function()
        local list = g_farmManager.farms
        if type(list) == "table" then
            for _, f in ipairs(list) do
                if f.farmId ~= nil and A.istHof(f.farmId) then
                    ids[#ids + 1] = f.farmId
                end
            end
        end
    end)
    table.sort(ids)
    return ids
end

function A.balance(farmId)
    local v = 0
    pcall(function()
        local farm = g_farmManager:getFarmById(farmId)
        if farm ~= nil then v = farm.money or 0 end
    end)
    return v
end

-- Preisniveau (V4), 1.0 ohne V4
function A.index()
    local ok, v = pcall(HW.index)
    if ok and type(v) == "number" and v > 0 then return v end
    return 1.0
end

-- Einstellung eines Bausteins als Zahl
function A.cfg(baustein, name, fallback)
    local v = HW.settings.get(baustein, name)
    if type(v) ~= "number" then return fallback end
    return v
end

-- Baustein laeuft und es ist keine Einfuehrungsphase (Strafen/Zwang erlaubt)
function A.scharf(baustein)
    return HW.state() == "normal" and HW.settings.isOn(baustein) and not HW.intro(baustein)
end

-- einmal je Hof und Schluessel melden (z. B. "fenster:12345"); true, wenn es neu ist
function A.einmal(farmId, key, monat)
    S.hinweis[farmId] = S.hinweis[farmId] or {}
    if S.hinweis[farmId][key] ~= nil then return false end
    S.hinweis[farmId][key] = monat or 0
    return true
end

-- alte Merker wegraeumen (aelter als 14 Monate)
function A.hinweisAufraeumen(monat)
    for _, keys in pairs(S.hinweis) do
        for k, m in pairs(keys) do
            if monat - m > 14 then keys[k] = nil end
        end
    end
end

-- ------------------------------------------------------------------ Steuerberater (auch Client)

function A.beraterAktiv(farmId)
    local b = S.berater[farmId]
    return b ~= nil and b.aktiv == true
end

-- Berater-Stufen (Idee Alex, 19.12.2026: "mehr Ersparnis an Steuer, je besser der ausgewaehlte Berater").
-- Jede Stufe ist eine Wahl der Jahresplanung "steuerberater". Weitere Stufen: hier eintragen, Einstellungen
-- und Texte ergaenzen - sonst nichts.
A.BERATER = {
    ja = { honorar = "honorar", rabatt = "rabattProzent", honorarVorgabe = 1200, rabattVorgabe = 5 },
    kanzlei = { honorar = "kanzleiHonorar", rabatt = "kanzleiRabatt", honorarVorgabe = 3000, rabattVorgabe = 10 },
}
A.BERATER_ORDER = { "ja", "kanzlei" }

-- beauftragte Stufe ("ja" | "kanzlei") oder nil
function A.beraterStufe(farmId)
    local b = S.berater[farmId]
    if b == nil or b.aktiv ~= true then return nil end
    if A.BERATER[b.stufe] ~= nil then return b.stufe end
    return "ja"
end

-- Nachlass in Prozent der beauftragten Stufe (0 ohne Berater)
function A.beraterRabatt(farmId)
    local stufe = A.beraterStufe(farmId)
    if stufe == nil then return 0 end
    local d = A.BERATER[stufe]
    return A.cfg("S9", d.rabatt, d.rabattVorgabe)
end

-- ------------------------------------------------------------------ Speichern und Laden (Server)

local function csvInts(map)
    local keys = {}
    for k in pairs(map or {}) do keys[#keys + 1] = k end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. ":" .. tostring(map[k]) end
    return table.concat(parts, ",")
end

local function parseInts(text)
    local map = {}
    for k, v in string.gmatch(text or "", "(%-?%d+):(%-?%d+)") do map[tonumber(k)] = tonumber(v) end
    return map
end

local function csvList(list)
    return table.concat(list or {}, ",")
end

local function parseList(text)
    local list = {}
    for item in string.gmatch(text or "", "[^,]+") do list[#list + 1] = item end
    return list
end

local function sortedKeys(t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
        if type(a) == type(b) then return a < b end
        return type(a) == "number"
    end)
    return keys
end

function A.onSave(xmlFile, key)
    local i = 0
    for _, id in ipairs(sortedKeys(S.grants)) do
        local g = S.grants[id]
        local k = string.format("%s.grant(%d)", key, i)
        setXMLString(xmlFile, k .. "#id", tostring(id))
        setXMLInt(xmlFile, k .. "#farm", g.farm or 0)
        setXMLInt(xmlFile, k .. "#nachfristBis", g.nachfristBis or 0)
        setXMLString(xmlFile, k .. "#offen", csvList(g.offen))
        setXMLInt(xmlFile, k .. "#zusage", g.zusage or 0)
        setXMLInt(xmlFile, k .. "#verfall", g.verfall or 0)
        setXMLBool(xmlFile, k .. "#warnt", g.warnt == true)
        if g.neu then setXMLBool(xmlFile, k .. "#neu", true) end
        if g.regel ~= nil then
            setXMLInt(xmlFile, k .. "#regel", g.regel)
            setXMLInt(xmlFile, k .. "#betrag", g.betrag or 0)
        end
        i = i + 1
    end
    i = 0
    for _, uid in ipairs(sortedKeys(S.gebaut)) do
        local e = S.gebaut[uid]
        local k = string.format("%s.gebaut(%d)", key, i)
        setXMLString(xmlFile, k .. "#uid", tostring(uid))
        setXMLInt(xmlFile, k .. "#farm", e.farm)
        setXMLString(xmlFile, k .. "#grant", tostring(e.grant))
        setXMLInt(xmlFile, k .. "#betrag", e.betrag)
        setXMLInt(xmlFile, k .. "#monat", e.monat)
        setXMLString(xmlFile, k .. "#xml", e.xml or "")
        if e.zurueck then setXMLBool(xmlFile, k .. "#zurueck", true) end
        i = i + 1
    end
    for n, e in ipairs(S.abgelaufen) do
        local k = string.format("%s.abgelaufen(%d)", key, n - 1)
        setXMLInt(xmlFile, k .. "#farm", e.farm)
        setXMLString(xmlFile, k .. "#xml", e.xml or "")
        setXMLInt(xmlFile, k .. "#monat", e.monat)
    end
    i = 0
    for _, farm in ipairs(sortedKeys(S.bauHist)) do
        for _, m in ipairs(S.bauHist[farm]) do
            local k = string.format("%s.bauzusage(%d)", key, i)
            setXMLInt(xmlFile, k .. "#farm", farm)
            setXMLInt(xmlFile, k .. "#monat", m)
            i = i + 1
        end
    end
    i = 0
    for _, farm in ipairs(sortedKeys(S.vz)) do
        for _, jahr in ipairs(sortedKeys(S.vz[farm])) do
            local v = S.vz[farm][jahr]
            local k = string.format("%s.vz(%d)", key, i)
            setXMLInt(xmlFile, k .. "#farm", farm)
            setXMLInt(xmlFile, k .. "#jahr", jahr)
            setXMLInt(xmlFile, k .. "#basis", v.basis or 0)
            setXMLInt(xmlFile, k .. "#rate", v.rate or 0)
            setXMLBool(xmlFile, k .. "#befreit", v.befreit == true)
            setXMLInt(xmlFile, k .. "#summe", v.summe or 0)
            setXMLString(xmlFile, k .. "#gezahlt", csvInts(v.gezahlt))
            setXMLBool(xmlFile, k .. "#abgerechnet", v.abgerechnet == true)
            i = i + 1
        end
    end
    i = 0
    for _, farm in ipairs(sortedKeys(S.berater)) do
        local b = S.berater[farm]
        local k = string.format("%s.berater(%d)", key, i)
        setXMLInt(xmlFile, k .. "#farm", farm)
        setXMLBool(xmlFile, k .. "#aktiv", b.aktiv == true)
        setXMLString(xmlFile, k .. "#stufe", tostring(b.stufe or "ja"))
        setXMLInt(xmlFile, k .. "#jahr", b.jahr or 0)
        setXMLInt(xmlFile, k .. "#gezahlt", b.gezahlt or 0)
        i = i + 1
    end
    i = 0
    for _, farm in ipairs(sortedKeys(S.hinweis)) do
        for _, hk in ipairs(sortedKeys(S.hinweis[farm])) do
            local k = string.format("%s.hinweis(%d)", key, i)
            setXMLInt(xmlFile, k .. "#farm", farm)
            setXMLString(xmlFile, k .. "#key", tostring(hk))
            setXMLInt(xmlFile, k .. "#monat", S.hinweis[farm][hk])
            i = i + 1
        end
    end
end

-- Defensiv lesen: fehlende Felder bekommen Vorgaben, ein kaputter Eintrag wird uebersprungen (nie werfen).
function A.onLoad(xmlFile, key, version)
    S.reset()
    local i = 0
    while true do
        local k = string.format("%s.grant(%d)", key, i)
        if not hasXMLProperty(xmlFile, k) then break end
        local id = getXMLString(xmlFile, k .. "#id")
        if id ~= nil and id ~= "" then
            S.grants[id] = {
                farm = getXMLInt(xmlFile, k .. "#farm") or 0,
                nachfristBis = getXMLInt(xmlFile, k .. "#nachfristBis") or 0,
                offen = parseList(getXMLString(xmlFile, k .. "#offen")),
                zusage = getXMLInt(xmlFile, k .. "#zusage") or 0,
                verfall = getXMLInt(xmlFile, k .. "#verfall") or 0,
                warnt = getXMLBool(xmlFile, k .. "#warnt") == true,
                neu = getXMLBool(xmlFile, k .. "#neu") == true or nil,
                regel = getXMLInt(xmlFile, k .. "#regel"),
                betrag = getXMLInt(xmlFile, k .. "#betrag"),
            }
        end
        i = i + 1
    end
    i = 0
    while true do
        local k = string.format("%s.gebaut(%d)", key, i)
        if not hasXMLProperty(xmlFile, k) then break end
        local uid, farm = getXMLString(xmlFile, k .. "#uid"), getXMLInt(xmlFile, k .. "#farm")
        local betrag, m = getXMLInt(xmlFile, k .. "#betrag"), getXMLInt(xmlFile, k .. "#monat")
        if uid ~= nil and uid ~= "" and farm ~= nil and betrag ~= nil and m ~= nil then
            S.gebaut[uid] = { farm = farm, grant = getXMLString(xmlFile, k .. "#grant") or "", betrag = betrag, monat = m,
                xml = getXMLString(xmlFile, k .. "#xml") or "", zurueck = getXMLBool(xmlFile, k .. "#zurueck") == true or nil }
        end
        i = i + 1
    end
    i = 0
    while true do
        local k = string.format("%s.abgelaufen(%d)", key, i)
        if not hasXMLProperty(xmlFile, k) then break end
        local farm, m = getXMLInt(xmlFile, k .. "#farm"), getXMLInt(xmlFile, k .. "#monat")
        if farm ~= nil and m ~= nil then
            S.abgelaufen[#S.abgelaufen + 1] = { farm = farm, xml = getXMLString(xmlFile, k .. "#xml") or "", monat = m }
        end
        i = i + 1
    end
    i = 0
    while true do
        local k = string.format("%s.bauzusage(%d)", key, i)
        if not hasXMLProperty(xmlFile, k) then break end
        local farm, m = getXMLInt(xmlFile, k .. "#farm"), getXMLInt(xmlFile, k .. "#monat")
        if farm ~= nil and m ~= nil then
            S.bauHist[farm] = S.bauHist[farm] or {}
            table.insert(S.bauHist[farm], m)
        end
        i = i + 1
    end
    i = 0
    while true do
        local k = string.format("%s.vz(%d)", key, i)
        if not hasXMLProperty(xmlFile, k) then break end
        local farm, jahr = getXMLInt(xmlFile, k .. "#farm"), getXMLInt(xmlFile, k .. "#jahr")
        if farm ~= nil and jahr ~= nil then
            S.vz[farm] = S.vz[farm] or {}
            S.vz[farm][jahr] = {
                basis = getXMLInt(xmlFile, k .. "#basis") or 0,
                rate = getXMLInt(xmlFile, k .. "#rate") or 0,
                befreit = getXMLBool(xmlFile, k .. "#befreit") == true,
                summe = getXMLInt(xmlFile, k .. "#summe") or 0,
                gezahlt = parseInts(getXMLString(xmlFile, k .. "#gezahlt")),
                abgerechnet = getXMLBool(xmlFile, k .. "#abgerechnet") == true,
            }
        end
        i = i + 1
    end
    i = 0
    while true do
        local k = string.format("%s.berater(%d)", key, i)
        if not hasXMLProperty(xmlFile, k) then break end
        local farm = getXMLInt(xmlFile, k .. "#farm")
        if farm ~= nil then
            S.berater[farm] = {
                aktiv = getXMLBool(xmlFile, k .. "#aktiv") == true,
                stufe = getXMLString(xmlFile, k .. "#stufe") or "ja",
                jahr = getXMLInt(xmlFile, k .. "#jahr") or 0,
                gezahlt = getXMLInt(xmlFile, k .. "#gezahlt") or 0,
            }
        end
        i = i + 1
    end
    i = 0
    while true do
        local k = string.format("%s.hinweis(%d)", key, i)
        if not hasXMLProperty(xmlFile, k) then break end
        local farm, hk = getXMLInt(xmlFile, k .. "#farm"), getXMLString(xmlFile, k .. "#key")
        if farm ~= nil and hk ~= nil then
            S.hinweis[farm] = S.hinweis[farm] or {}
            S.hinweis[farm][hk] = getXMLInt(xmlFile, k .. "#monat") or 0
        end
        i = i + 1
    end
end

-- ------------------------------------------------------------------ Zustand zum Client

function A.encodeState(farmId)
    local b = S.berater[farmId]
    -- Antwortmonate der Antraege nach Regel 2: RedTape wuerfelt sie auf jedem Spieler-PC selbst (applyState berichtigt)
    local antwort = {}
    local gs = A.grants ~= nil and A.grants.system() or nil
    for id, grant in pairs((gs and gs.grants) or {}) do
        local g = S.grants[id]
        if grant.farmId == farmId and g ~= nil and g.regel == 2 then antwort[tostring(id)] = grant.assessmentMonth end
    end
    return HW.codec.encode({ farm = farmId, berater = (b ~= nil and b.aktiv) and 1 or 0, stufe = (b ~= nil and b.stufe) or "ja",
        antwort = antwort })
end

function A.applyState(farmId, text)
    local data = HW.codec.decode(text)
    if type(data) ~= "table" then return end
    local fid = tonumber(data.farm) or farmId
    S.berater[fid] = S.berater[fid] or {}
    S.berater[fid].aktiv = (tonumber(data.berater) or 0) == 1
    S.berater[fid].stufe = type(data.stufe) == "string" and data.stufe or "ja"
    if not HW.isServer() and type(data.antwort) == "table" and A.grants ~= nil then
        local gs = A.grants.system()
        for id, m in pairs(data.antwort) do
            local grant = gs ~= nil and (gs.grants or {})[id] or nil
            if grant ~= nil then grant.assessmentMonth = tonumber(m) or grant.assessmentMonth end
        end
    end
    if A.foerder ~= nil then A.foerder.schalter() end
end

-- ------------------------------------------------------------------ Vorauszahlungen lesen

-- Summe der Vorauszahlungen eines Steuerjahres (nur gebuchte; in der Einfuehrung ist es 0)
function A.vzGezahlt(farmId, jahr)
    local v = (S.vz[farmId] or {})[jahr]
    if v == nil or v.abgerechnet then return 0, v end
    return v.summe or 0, v
end

function A.push(farmId)
    if HW.net ~= nil then
        HW.net.setState("amt", farmId)
        HW.menu.push(farmId)
    end
end
