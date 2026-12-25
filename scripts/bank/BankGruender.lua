-- FS25_Hofwirtschaft - Bank: Gruenderpaket. Ein neu gegruendeter Hof faengt mit wenig Startgeld an; die Bank ist
-- deshalb in seinen ersten aktiven Monaten bei der zweckgebundenen Fahrzeugfinanzierung grosszuegiger (nie beim
-- Hofkredit, der zahlt Bargeld aus). Nur Server.
--   st.gruend = { ab (Monat der Gruendung), aktiv (aktive Monate seither), wer (Spielerkennungen), nein,
--                 hilfe = "hk" | "fz" (Starthilfe ohne Paket: nur EINS von beiden), d = Startpaket (BankDarlehen.lua) }
--   B.gruenderKonten[kennung] = true   wer schon einmal gegruendet hat - bleibt auch, wenn der Hof geloescht wird
-- Hoefe aus aelteren Staenden haben kein st.gruend und bekommen es nie nachtraeglich.
-- Spieltests: Pruefbefehle 137 bis 175, 495 bis 622, 649 bis 659 und 701 bis 710 (Dedicated Server und Bild); mit echtem zweiten PC noch offen.

local B = HWBank

local G = {}
B.gruender = G
B.gruenderKonten = {}
B.schulden = {}          -- offene Schuld aus geloeschten Hoefen je Spielerkennung
B.schuldenSanft = {}     -- davon aus einem gesunden Hof (kein Startpaket, keine Kuendigung): wird nur ein Ratenplan

-- Neue Welt (noch nie gespeichert): dann sind auch die Hoefe, die es beim Start schon gibt, neu gegruendet
function G.weltNeu()
    local neu = false
    pcall(function() neu = g_currentMission.missionInfo.isValid == false end)
    return neu
end

-- S, beim Start: die Hoefe merken, die es schon gibt. Alles, was danach auftaucht, ist neu gegruendet.
function G.start()
    B.altHoefe = {}
    if G.weltNeu() then return end
    local farms = nil
    pcall(function() farms = g_farmManager:getFarms() end)
    if type(farms) ~= "table" then
        pcall(function() farms = g_farmManager.farms end)
    end
    for _, farm in pairs(farms or {}) do
        if type(farm) == "table" and type(farm.farmId) == "number" then B.altHoefe[farm.farmId] = true end
    end
end

-- S: beim ersten Anlegen des Bank-Zustands eines Hofs (nicht beim Laden)
function G.anlegen(farmId, st)
    if not HW.isServer() or type(farmId) ~= "number" or farmId <= 0 then return end
    local neu
    if B.altHoefe == nil then neu = G.weltNeu() else neu = not B.altHoefe[farmId] end
    if not neu then return end
    st.gruend = { ab = HW.month(), aktiv = 0, wer = "", nein = false }
    HW.log(B.ID, string.format("Hof %d: neu gegruendet - Gruenderrecht vorgemerkt", farmId))
end

function G.geloescht(farmId)
    if B.altHoefe ~= nil then B.altHoefe[farmId] = nil end      -- dieselbe Nummer wird neu vergeben
end

-- Kennungen der Mitglieder eines Hofs, sortiert (das Spiel fuehrt sie je Hof, auch von abwesenden). Zweiter Wert:
-- welche davon gerade als Admin angemeldet sind
local function kennungen(farmId)
    local ids, schon, admin = {}, {}, {}
    pcall(function()
        for _, player in pairs(g_farmManager:getFarmById(farmId).players) do
            local id = tostring(player.uniqueUserId or "")
            if id ~= "" and not schon[id] then
                schon[id] = true
                ids[#ids + 1] = id
            end
        end
    end)
    pcall(function()
        for conn, player in pairs(g_currentMission.connectionsToPlayer or {}) do
            if player.farmId == farmId then
                local _, id = HW.net.userOf(conn)
                local user = g_currentMission.userManager:getUserByConnection(conn)
                if id ~= "" and user ~= nil and user:getIsMasterUser() == true then admin[id] = true end
                if id ~= "" and not schon[id] then
                    schon[id] = true
                    ids[#ids + 1] = id
                end
            end
        end
    end)
    pcall(function()
        for _, user in pairs(g_currentMission.userManager:getUsers()) do
            if user:getIsMasterUser() == true then admin[tostring(user:getUniqueUserId() or "")] = true end
        end
    end)
    table.sort(ids)
    return ids, admin
end

-- hat der Hof schon ein Geschaeft gemacht (Startpaket, Maschine, Kredit, Dispo, Festgeld)?
local function geschaeft(farmId, st)
    local g = st.gruend
    return g.hilfe ~= nil or g.d ~= nil or #(st.fz or {}) > 0 or next(st.kredite or {}) ~= nil or #(st.festgeld or {}) > 0
        or (st.dispo ~= nil and st.dispo.bewilligt == true) or HW.vehicles.vorschussOffen(farmId) == true
end

-- S: die Gruender einmal festhalten, sobald sie bekannt sind. Das Gruenderrecht gilt je Person: Gruender sind die
-- Mitglieder, die es noch nicht verbraucht haben; nur wenn alle es schon hatten, gibt es nichts. Admins zaehlen
-- nicht, solange der Hof noch kein Geschaeft gemacht hat (wer nur beim Einrichten hilft, verbraucht nichts).
function G.kennen(farmId, st)
    local g = st ~= nil and st.gruend or nil
    if g == nil or g.wer ~= "" or not HW.vehicles.isRealFarm(farmId) then return end
    local ids, admin = kennungen(farmId)
    if not geschaeft(farmId, st) then
        local ohne = {}
        for _, id in ipairs(ids) do
            if not admin[id] then ohne[#ohne + 1] = id end
        end
        ids = ohne
    end
    if #ids == 0 then return end
    local alle, frei = ids, {}       -- Schulden folgen jedem, der mitgruendet - auch neben einem frischen Gruender
    for _, id in ipairs(ids) do
        if not B.gruenderKonten[id] then frei[#frei + 1] = id end
    end
    if #frei == 0 then g.nein = true else ids = frei end
    for _, id in ipairs(ids) do B.gruenderKonten[id] = true end
    g.wer = table.concat(ids, ",")
    B.darlehen.schuldUebernehmen(farmId, st, alle)
    if g.nein then
        HW.log(B.ID, string.format("Hof %d: kein Gruenderrecht - ein Gruender hatte es schon einmal", farmId))
    elseif G.paketOffen(farmId, st) then
        HW.notify(farmId, "hinweis", "hw_bank_gr_s_willkommen")
    end
end

-- S: so viele Monate laeuft das Gruenderjahr noch (0 = gar nicht). p = Zahlen der Bank (B.akte.p()), sonst neu geholt
function G.rest(farmId, st, p)
    local g = st ~= nil and st.gruend or nil
    if g == nil then return 0 end
    G.kennen(farmId, st)
    p = p or B.akte.p()
    if g.nein or not B.an("B9") then return 0 end
    return math.max(0, math.min(p.gruenderMonate - g.aktiv, p.gruenderSpaetestens - (HW.month() - g.ab)))
end

-- S: kann dieser Hof gerade noch ein Startpaket waehlen? Finanzierung oder Hofdarlehen beenden das fuer immer
function G.paketOffen(farmId, st)
    return B.darlehen ~= nil and st ~= nil and st.gruend ~= nil and B.darlehen.hindernis(farmId, st, B.akte.p()) == nil
end

-- S: Text einer Zusage, ergaenzt um den Hinweis, dass es danach kein Startpaket mehr gibt
function G.mitWarnung(farmId, st, text)
    if not G.paketOffen(farmId, st) then return text end
    return { key = "hw_bank_gr_dannkein", text }
end

-- S: jeden Monat erinnern, solange die Wahl offen ist: sonst laeuft sie still ab
function G.erinnern(farmId, st)
    if not G.paketOffen(farmId, st) then return end
    local rest = G.wahlRest(farmId, st)
    HW.sammel(farmId, rest == 1 and "hw_bank_gr_s_wahl_1" or "hw_bank_gr_s_wahl", rest)
end

-- S: so viele aktive Monate laeuft noch das Fenster fuer die Wahl eines Startpakets
function G.wahlRest(farmId, st, p)
    local rest = G.rest(farmId, st, p)
    if rest <= 0 then return 0 end
    return math.max(0, math.min(rest, B.GRUENDER_REGELN.fenster - st.gruend.aktiv))
end

-- S: welche Starthilfe hat der Hof genommen ("hk" | "fz" | nil)? Ein laufender finanzierter Kauf zaehlt schon.
function G.hilfe(farmId, st)
    local g = st ~= nil and st.gruend or nil
    if g == nil then return nil end
    if g.hilfe ~= nil then return g.hilfe end
    if HW.vehicles.vorschussOffen(farmId) then return "fz" end
    return nil
end

-- Sonderrechte eines neuen Hofs gibt es nur ohne Paket und nur im Gruenderjahr
local function starthilfe(farmId, st, p)
    return G.rest(farmId, st, p) > 0 and st.gruend.d == nil
end

-- S: Standard heisst ENTWEDER Maschinenfinanzierung ODER Hofdarlehen. art = was jetzt gewollt ist.
function G.nurEins(farmId, st, art, p)
    if not starthilfe(farmId, st, p) then return false end
    local hat = G.hilfe(farmId, st)
    return hat ~= nil and hat ~= art
end

-- S: eine Starthilfe ist ausgezahlt
function G.merkeHilfe(farmId, st, art, p)
    if starthilfe(farmId, st, p) and st.gruend.hilfe == nil then st.gruend.hilfe = art end
end

-- S: Untergrenze des Hofdarlehens im Gruenderjahr (nil ausserhalb, mit Paket oder nach Maschinenfinanzierung)
function G.boden(farmId, st, p)
    if not starthilfe(farmId, st, p) or G.hilfe(farmId, st) == "fz" then return nil end
    return p.grHofBoden
end

-- S: Zahlen fuer eine Maschinenfinanzierung. "Normal starten" verspricht Maschinen auf Raten bis standardMaschinen (52.000): das gilt fuer
-- jeden neuen Hof ohne Paket und ohne Hofdarlehen. Der Schalter bon_gruender hebt die Grenze weiter an (gruenderKreditMax).
function G.fuerMaschinen(farmId, st, p)
    if not starthilfe(farmId, st, p) or G.hilfe(farmId, st) == "hk" then return p, 0 end
    local q, pause = G.werte(p)
    if (p.gruender or 0) < 1 then
        q.sockelKreditMax = math.max(p.sockelKreditMax, B.darlehen.euro(B.GRUENDER_REGELN.standardMaschinen))
    else
        q.mehrereMaschinen = true       -- ausdruecklich milde Gruenderwerte (Schalter bon_gruender): mehrere zugleich
    end
    return q, pause
end

-- Kopie der Zahlen mit den milderen Werten (nur milder, nie strenger), dazu die tilgungsfreien Monate
function G.werte(p)
    local q = {}
    for k, v in pairs(p) do q[k] = v end
    q.sockelKreditMax = math.max(p.sockelKreditMax, p.gruenderKreditMax)
    q.horizont = math.max(p.horizont, p.gruenderHorizont)
    q.gegenBasis = 100        -- nie eine stumme Ablehnung: gibt es ein Gegenangebot, nennt die Bank es
    q.auslastung, q.anzMin = {}, {}
    for i, x in ipairs(p.auslastung) do q.auslastung[i] = i == 1 and x or math.max(x, p.gruenderGrenze) end     -- "kritisch" bleibt
    for i, x in ipairs(p.anzMin) do q.anzMin[i] = math.min(x, p.gruenderAnz) end
    return q, math.max(0, math.floor(p.gruenderPause))
end

-- ------------------------------------------------------------------ Speichern und Laden der Spielerliste

function G.save(xml, key)
    local ids = {}
    for id in pairs(B.gruenderKonten) do ids[#ids + 1] = id end
    table.sort(ids)
    for i, id in ipairs(ids) do
        local k = string.format("%s.gruenderKonten.konto(%d)", key, i - 1)
        setXMLString(xml, k .. "#id", id)
    end
    -- offene Schuld aus geloeschten Hoefen, je Spieler
    local n = 0
    for id, summe in pairs(B.schulden) do
        local k = string.format("%s.gruenderSchulden.schuld(%d)", key, n)
        setXMLString(xml, k .. "#id", id)
        setXMLInt(xml, k .. "#summe", summe)
        if (B.schuldenSanft[id] or 0) > 0 then setXMLInt(xml, k .. "#sanft", B.schuldenSanft[id]) end
        n = n + 1
    end
end

function G.load(xml, key)
    B.gruenderKonten, B.schulden, B.schuldenSanft = {}, {}, {}
    local n = 0
    while true do
        local k = string.format("%s.gruenderSchulden.schuld(%d)", key, n)
        local id = getXMLString(xml, k .. "#id")
        if id == nil then break end
        B.schulden[id] = getXMLInt(xml, k .. "#summe") or 0
        B.schuldenSanft[id] = getXMLInt(xml, k .. "#sanft")
        n = n + 1
    end
    local i = 0
    while true do
        local id = getXMLString(xml, string.format("%s.gruenderKonten.konto(%d)#id", key, i))
        if id == nil then break end
        B.gruenderKonten[id] = true
        i = i + 1
    end
end
