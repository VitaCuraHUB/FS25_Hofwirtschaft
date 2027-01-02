-- FS25_Hofwirtschaft - Jahresprogramm: Motor (nur Server). Zustaende, Angebot, Etappen, Geld, Lieferung, Speichern.
-- Je Hof zwei Plaetze: "reihe" (das Jahresvorhaben) und "fest" (die Ausnahme). Nichts verfaellt.
-- Etappenregel (neue Etappen, v.zwei): Rechnung plus beide Teile (Feld und Tiere), weiter am naechsten
-- Monatswechsel. "Mach du den Rest": ein Teil reicht, dafuer ein Monat mehr. Etappen, die vor dieser Fassung
-- begonnen haben, laufen nach der alten Regel zu Ende (ein Weg reicht).
-- Im Spiel gesehen: ein ganzes Vorhaben ueber fuenf Etappen mit Rest abgeben, Suche, Lack und Uebergabe.
-- Liegengebliebenes Startangebot, Abschied und Bewaehrung: im Spiel UNGETESTET.
-- Alle Zugriffe auf Dorfbrett (HW.brett) und Auftragsketten (hofMaschine) sind gekapselt: fehlt etwas,
-- wird nichts angeboten und Laufendes wartet. Auf dem Dedicated Server gesehen (02.01.2027): Angebot, Zusage, Wahl,
-- Bezahlen, Monatswechsel, Speichern und Neustart; Uebergabe im Spiel mit Bild.

local JP = HW.jahr
local W = JP.WERTE

JP.SLOTS = { "reihe", "fest" }

-- ------------------------------------------------------------------ Hilfen

local function runde(x, stufe) return math.floor(x / stufe + 0.5) * stufe end
local function grenze(x, a, b) return math.max(a, math.min(b, x)) end
JP.runde = runde

local function warne(key, was, err)
    HW.warnOnce("jahr:" .. key, "Jahresprogramm " .. was .. ": " .. tostring(err))
end

-- fester Streuwert (wie BR.streu)
function JP.streu(...)
    local br = HW.brett
    if br ~= nil and br.streu ~= nil then return br.streu(...) end
    local h = 2166136
    for _, v in ipairs({ ... }) do
        local text = tostring(v) .. "|"
        for i = 1, #text do h = (h * 131 + string.byte(text, i)) % 2147483647 end
    end
    for _ = 1, 3 do h = (h * 48271 + 11) % 2147483647 end
    return h
end

local function mischen(liste, ...)
    local out, wert = {}, {}
    for i, v in ipairs(liste) do out[i], wert[v] = v, JP.streu(v, ...) end
    table.sort(out, function(a, b)
        if wert[a] ~= wert[b] then return wert[a] < wert[b] end
        return tostring(a) < tostring(b)
    end)
    return out
end

-- erster Monat ab "ab", dessen Kalendermonat in der Liste steht (nil = jeder)
function JP.naechsterMonat(ab, kalender)
    if kalender == nil or #kalender == 0 then return ab end
    for m = ab, ab + 11 do
        for _, k in ipairs(kalender) do
            if HW.monthOfYear(m) == k then return m end
        end
    end
    return ab
end

local function imKalender(monat, kalender)
    return kalender == nil or #kalender == 0 or JP.naechsterMonat(monat, kalender) == monat
end

-- ------------------------------------------------------------------ Vorhaben

function JP.def(id, kapitel)
    for _, d in ipairs(JP.VORHABEN) do
        if d.id == id and (d.kapitel or 1) == (kapitel or 1) then return d end
    end
    return nil
end

function JP.defVon(v)
    return v ~= nil and JP.def(v.id, v.kapitel) or nil
end

-- Textschluessel eines Vorhabens: hw_jp_<id><kapitel>_<ende>
function JP.textKey(d, ende)
    return "hw_jp_" .. d.id .. (d.kapitel or 1) .. "_" .. ende
end

-- ------------------------------------------------------------------ Zustand

function JP.hof(farmId)
    local st = JP.s.farms[farmId]
    if st == nil then
        st = {}
        JP.s.farms[farmId] = st
    end
    st.nr = st.nr or 0
    st.paare = st.paare or 0
    st.fertig = st.fertig or {}
    st.gesperrt = st.gesperrt or {}
    st.letzteTags = st.letzteTags or {}
    st.briefe = st.briefe or {}
    return st
end

function JP.laeuft()
    return HW.isServer() and HW.state() == "normal" and HW.isModuleOn("jahr") and HW.settings.isOn("J1")
end

local function hoefe()
    local out = {}
    for _, farm in pairs((g_farmManager or {}).farms or {}) do
        local id = farm.farmId
        if HW.vehicles.isRealFarm(id) then out[#out + 1] = id end
    end
    table.sort(out)
    return out
end
JP.hoefe = hoefe

-- ------------------------------------------------------------------ fremde Teile (alles gekapselt)

local function brett()
    return HW.brett
end

function JP.maschinenDienst()
    local hm = g_currentMission ~= nil and g_currentMission.hofMaschine or nil
    if type(hm) ~= "table" or type(hm.kandidaten) ~= "function" or type(hm.liefern) ~= "function" then return nil end
    return hm
end

-- kann gezaehlt werden?
function JP.brettDa()
    local br = brett()
    if br == nil or type(br.fremd) ~= "table" or type(br.starten) ~= "function" then return false end
    if type(br.laeuft) == "function" then
        local ok, res = pcall(br.laeuft)
        if not ok or res ~= true then return false end
    end
    return true
end

function JP.hofbild(farmId)
    local br = brett()
    if br == nil or type(br.hofbild) ~= "function" then return nil end
    local ok, hb = pcall(function()
        local erz, gemacht = {}, {}
        if type(br.hof) == "function" then
            local st, monat = br.hof(farmId), HW.month()
            for ware, m in pairs(st.erzeugt or {}) do if monat - m <= 3 then erz[ware] = true end end
            gemacht = st.gemacht or {}
        end
        return br.hofbild(farmId, erz, gemacht)
    end)
    if not ok then
        warne("hofbild", "Hofbild", hb)
        return nil
    end
    return hb
end

local function nurWenn(d, hb)
    if d.nurWenn == nil then return true end
    if hb == nil then return false end
    local ok, res = pcall(d.nurWenn, hb)
    if not ok then warne("nurwenn:" .. d.id, "Bedingung " .. d.id, res) end
    return ok and res == true
end

-- ------------------------------------------------------------------ Zahlen (rein rechnend)

function JP.umsatz(farmId)
    return tonumber(HW.facts.get("umsatz12", farmId, 0)) or 0
end

function JP.programmJahr(st)
    return math.floor((HW.month() - (st.start or HW.month())) / 12) + 1
end

-- N (Neupreis-Rahmen), E (Eigenanteil), g (Mengenfaktor)
function JP.zahlen(farmId, d)
    local st = JP.hof(farmId)
    local u = JP.umsatz(farmId)
    local n, anteil
    if d.art == "fest" then
        n = runde(grenze(W.fAnteil * u, W.fMin, W.fMax), W.nRunde)
        anteil = 0
    else
        local roh = W.nAnteil * u
        anteil = W.eigen
        local max = W.nMax
        if JP.programmJahr(st) >= W.abJahrSpaet and roh > W.nMax then
            max, anteil = W.nMaxSpaet, W.eigenSpaet
        end
        n = runde(grenze(roh, W.nMin, max), W.nRunde)
    end
    local e = d.art == "geschenk" and runde(n * anteil, W.rechnungRunde) or 0
    local g = grenze(math.sqrt(math.max(0, u) / W.gBasis), 1, W.gMax)
    return n, e, g
end

-- Rechnung je Etappe: auf 100 gerundet, die letzte gleicht aus
function JP.rechnungen(d, e)
    local out, letzte, summe = {}, nil, 0
    for i, et in ipairs(d.etappen) do
        out[i] = 0
        if d.art == "geschenk" and (et.rechnung or 0) > 0 then letzte = i end
    end
    if letzte == nil then return out end
    for i, et in ipairs(d.etappen) do
        if (et.rechnung or 0) > 0 and i < letzte then
            out[i] = runde(e * et.rechnung, W.rechnungRunde)
            summe = summe + out[i]
        end
    end
    out[letzte] = math.max(0, e - summe)
    return out
end

-- Einweihung (ohne Eigenanteil): ein Verkauf bringt in der Sperrzeit hoechstens einen Teil vom Wert
function JP.festDeckel(m)
    return math.floor((m.wert or 0) * W.festDeckel + 0.5)
end

function JP.kaufPreis(d, v, m)
    local faktor = math.max(W.kaufMin, 1 - (d.nachlass or 0) * (v.geschafft or 0))
    return math.floor((m.wert or 0) * faktor + 0.5)
end

-- ------------------------------------------------------------------ Meldungen und Abgleich

local function post(farmId, art, key, ...)
    if HW.heute ~= nil and HW.heute.post ~= nil then
        HW.heute.post(farmId, { text = key, args = { ... }, art = art })
    end
end
JP.post = post

function JP.melde(farmId)
    if JP.schmutzig ~= nil then JP.schmutzig[farmId] = nil end
    if HW.net ~= nil then HW.net.setState("jahr", farmId) end
end

local function dirty(farmId)
    JP.schmutzig = JP.schmutzig or {}
    JP.schmutzig[farmId] = true
end

-- Person als Name: Text oder echter Nachbar
function JP.werText(farmId, v, d)
    if d.wer == "nachbar" then
        local br = brett()
        if br ~= nil and type(br.nachbarn) == "function" then
            local ok, namen = pcall(br.nachbarn)
            if ok and type(namen) == "table" and #namen > 0 then
                return namen[JP.streu("jp_nachbar", farmId, v.nr or 0) % #namen + 1]
            end
        end
    end
    return "hw_jp_wer_" .. tostring(d.wer)
end

-- ------------------------------------------------------------------ Nachrichten an andere Mods (hofLeben)

function JP.hofLeben()
    if g_currentMission == nil then return nil end
    local hl = g_currentMission.hofLeben
    if type(hl) ~= "table" then
        hl = { api = 1 }
        g_currentMission.hofLeben = hl
    end
    hl.hoerer, hl.stand = hl.hoerer or {}, hl.stand or {}
    if hl.melde == nil then
        hl.melde = function(art, farmId, daten)
            for name, fn in pairs(hl.hoerer) do
                local ok, err = pcall(fn, art, farmId, daten)
                if not ok then warne("hofLeben:" .. tostring(name), "Meldung " .. tostring(art), err) end
            end
        end
    end
    return hl
end

function JP.leben(art, farmId, daten)
    local hl = JP.hofLeben()
    if hl == nil then return end
    local ok, err = pcall(hl.melde, art, farmId, daten or {})
    if not ok then warne("hofLeben", "Meldung " .. art, err) end
end

-- hofLeben.stand.maschinen
function JP.maschinenStand(farmId)
    local out = {}
    local data = JP.daten(farmId)
    for _, f in ipairs(data ~= nil and data.fertig or {}) do
        out[#out + 1] = { name = f.name, taufe = f.taufe, uids = f.uids, id = f.id, monat = f.monat }
    end
    return out
end

-- ------------------------------------------------------------------ Texte, Briefe, Fragen, Glueck

local function textDa(key)
    return HW.net ~= nil and HW.net.hatText ~= nil and HW.net.hatText(key)
end

local function ersterText(liste)
    -- Luecken in der Liste sind erlaubt (kein ipairs)
    for i = 1, 8 do
        if liste[i] ~= nil and textDa(liste[i]) then return liste[i] end
    end
    return nil
end

-- eigener Titel und Satz der Etappe fuer diese Seite (<key>_t, <key>_s); nil = Text der Zeile.
-- Die Saetze nennen Orte und Leute der gemessenen Karte: woanders gilt der Text der Zeile.
function JP.eigenText(et, seite, w)
    if et == nil or et.text == nil or et.regel == "anzahl" or not JP.karteStimmt() then return nil end
    -- getauscht oder eine spaeter dazugekommene Aufgabe: sie heisst, wie sie ist
    if w ~= nil and (w.getauscht or (et.eigen ~= nil and not (et.eigen[seite] or {})[w.kid])) then return nil end
    local key = et.text[seite]
    if key ~= nil and textDa(key .. "_t") and textDa(key .. "_s") then return key end
    return nil
end

-- Textschluessel einer Frage und ihrer Antworten
function JP.frageTexte(d, frage, etappe)
    local pre = "hw_jp_" .. d.id .. (d.kapitel or 1)
    local e = pre .. "_e" .. tostring(etappe)
    local id = tostring(frage.id)
    local text = ersterText({ frage.q, frage.text, e .. "_q", e .. "_frage", pre .. "_q_" .. id, pre .. "_frage_" .. id,
        pre .. "_q", pre .. "_frage" }) or "hw_jp_ui_frage_offen"
    local wahl = nil
    if frage.art == "wahl" then
        wahl = {}
        for i, w in ipairs(frage.wahl or {}) do
            w = tostring(w)
            local key = ersterText({ frage.namen ~= nil and frage.namen[w] or nil, pre .. "_qa_" .. w, e .. "_q_" .. w, pre .. "_q_" .. w,
                pre .. "_frage_" .. w, pre .. "_w_" .. w, "hw_jp_wahl_" .. w, "hw_jp_wer_" .. w })
            wahl[i] = { id = w, text = key or (string.upper(string.sub(w, 1, 1)) .. string.sub(w, 2)) }
        end
    end
    return text, wahl
end

local function frageMerken(v, et)
    local f = et.frage
    if type(f) ~= "table" or f.id == nil then return end
    v.fragen = v.fragen or {}
    for _, alt in ipairs(v.fragen) do
        if alt.id == f.id then return end
    end
    v.fragen[#v.fragen + 1] = { id = f.id, etappe = v.etappe }
end

-- die gestellten Fragen eines Platzes: { id, art, text, wahl = { { id, text } }, antwort }
function JP.fragen(v)
    local out = {}
    local d = JP.defVon(v)
    if d == nil then return out end
    for _, q in ipairs(v.fragen or {}) do
        local et = d.etappen[q.etappe]
        local f = et ~= nil and et.frage or nil
        if f ~= nil and f.id == q.id then
            local text, wahl = JP.frageTexte(d, f, q.etappe)
            out[#out + 1] = { id = f.id, art = f.art == "wahl" and "wahl" or "text", text = text, wahl = wahl,
                knopf = ersterText({ f.knopf }), vorgabe = ersterText({ f.vorgabe }),
                dank = ersterText({ f.dank }), pre = "hw_jp_" .. d.id .. (d.kapitel or 1),
                antwort = ((v.merk or {}).antwort or {})[f.id] }
        end
    end
    return out
end

-- Liefert true, textKey oder false, textKey. Ohne Antwort geht es trotzdem weiter.
function JP.antworten(farmId, slot, id, wert)
    local v = JP.hof(farmId)[slot]
    if v == nil or not JP.laeuft() then return false, "!hw_jp_ui_weg_nicht" end
    for _, q in ipairs(JP.fragen(v)) do
        if q.id == id then
            local antwort = nil
            if q.art == "wahl" then
                for _, w in ipairs(q.wahl or {}) do
                    if w.id == wert then antwort = w.id end
                end
                if antwort == nil then return false, "!hw_jp_ui_weg_nicht" end
            else
                antwort = JP.saeubern(wert)
                if antwort == "" then return false, "!hw_jp_ui_antwort_leer" end
            end
            v.merk = v.merk or {}
            v.merk.antwort = v.merk.antwort or {}
            v.merk.antwort[id] = antwort
            -- der Satz, mit dem die Person antwortet
            local dank = q.dank
            if q.art == "wahl" then dank = ersterText({ q.pre .. "_qd_" .. antwort }) end
            if dank ~= nil then JP.post(farmId, "quittung", dank) end
            JP.melde(farmId)
            return true, "!hw_jp_ui_ok_antwort"
        end
    end
    return false, "!hw_jp_ui_weg_nicht"
end

local function brief(st, key, args, ab, von)
    st.briefe = st.briefe or {}
    st.briefe[#st.briefe + 1] = { key = key, args = args, ab = ab, von = von }
end

-- Post aus dem Programm: hoechstens ein Brief je Spielmonat
function JP.briefSenden(farmId)
    local st = JP.hof(farmId)
    local monat = HW.month()
    if st.briefMonat == monat then return false end
    local best = nil
    for i, b in ipairs(st.briefe) do
        if b.ab <= monat and (best == nil or b.ab < st.briefe[best].ab) then best = i end
    end
    if best == nil then return false end
    local b = table.remove(st.briefe, best)
    st.briefMonat = monat
    post(farmId, "info", b.key, unpack(b.args or {}))
    return true
end

local function briefeWeg(st, von)
    for i = #(st.briefe or {}), 1, -1 do
        if st.briefe[i].von == von then table.remove(st.briefe, i) end
    end
end

-- nach einer geschafften Etappe: der Brief fuer die Wartezeit
-- die Spieler des Hofs, die gerade da sind: { name, userId }
function JP.spielerDesHofs(farmId)
    local out = {}
    pcall(function()
        for conn, p in pairs(g_currentMission.connectionsToPlayer or {}) do
            if p.farmId == farmId then
                local name, userId = JP.spielerName(conn)
                if name ~= nil then out[#out + 1] = { name = name, userId = userId } end
            end
        end
    end)
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- Name und userId zu einer Verbindung (nil ohne Verbindung oder ohne Namen)
function JP.spielerName(connection)
    if connection == nil then return nil end
    local name, userId = nil, nil
    pcall(function()
        local user = g_currentMission.userManager:getUserByConnection(connection)
        if user == nil then return end
        if user.getNickname ~= nil then name = user:getNickname() end
        if user.getId ~= nil then userId = user:getId() end
    end)
    if type(name) ~= "string" or name == "" then return nil end
    return name, userId
end

-- wer einen Weg fertig gemacht hat: wer am naechsten an der Arbeit steht, sonst der einzige Spieler, sonst niemand.
-- Nie geraten: Monatspruefungen gehoeren niemandem.
function JP.werHatsGemacht(farmId, teile)
    local nurMonat = true
    for _, t in ipairs(teile or {}) do
        if t.art ~= "monat" then nurMonat = false end
    end
    if nurMonat then return nil end
    local leute = JP.spielerDesHofs(farmId)
    local best, weit = nil, W.werNah_m * W.werNah_m
    for _, s in ipairs(leute) do
        local x, _, z = JP.spielerStelle(s.userId)
        for _, t in ipairs(x ~= nil and teile or {}) do
            if t.x ~= nil then
                local d2 = (t.x - x) ^ 2 + (t.z - z) ^ 2
                if d2 <= weit then best, weit = s.name, d2 end
            end
        end
    end
    if best == nil and #leute == 1 then best = leute[1].name end
    return best
end

local function etappenBrief(farmId, v, d, et)
    local liste = et.post
    if type(liste) == "string" then liste = { liste } end
    if type(liste) ~= "table" or #liste == 0 then return end
    local key = liste[JP.streu("jp_brief", farmId, v.id, v.kapitel, v.nr, v.etappe) % #liste + 1]
    brief(JP.hof(farmId), key, {}, HW.month() + 1, v.id .. ":" .. (v.kapitel or 1))
end

-- selten und nie angekuendigt: eine kleinere naechste Rechnung oder nur ein Satz
local function glueck(farmId, v, d, et)
    local art = et.glueck
    if art == nil or v.glueckWar then return end
    if JP.streu("jp_glueck", farmId, v.id, v.kapitel, v.nr, v.etappe) % 100 >= W.glueckChance then return end
    if art == "rechnung" then
        -- nie zusammen mit dem Freude-Nachlass auf dieselbe Rechnung
        if v.rabatt ~= nil then return end
        local offen = false
        for i, betrag in ipairs(JP.rechnungen(d, v.e)) do
            if i > v.etappe and betrag > 0 then offen = true end
        end
        if not offen then return end
        v.glueckRabatt = W.glueckRabatt
    end
    v.glueckWar = true
    post(farmId, "quittung", JP.textKey(d, "g" .. v.etappe))
end

-- Jahrestag der Uebergabe
local function jahrestage(farmId)
    local st = JP.hof(farmId)
    local monat = HW.month()
    for _, f in ipairs(st.fertig) do
        local d = JP.def(f.id, f.kapitel)
        local seit = monat - (f.monat or monat)
        if d ~= nil and d.jahrestag and not f.jahrestagWar and seit >= W.jahrestag and seit < 2 * W.jahrestag then
            f.jahrestagWar = true
            brief(st, JP.textKey(d, "j1"), { f.taufe or f.name }, monat, "jahrestag")
        end
    end
end

-- ------------------------------------------------------------------ Ware zur Person, Spuren, Maschinen

-- naechste Verkaufsstelle beim Ort, die diese Ware annimmt
local function stationNah(hb, ortName, ware)
    local e = JP.ORTE[ortName]
    if e == nil or hb == nil then return nil end
    local best, weit = nil, W.liefernNah_m * W.liefernNah_m
    for _, s in ipairs(hb.stationen or {}) do
        if (s.preise[ware] or 0) > 0 then
            local d2 = ((s.x or 0) - e.x) ^ 2 + ((s.z or 0) - e.z) ^ 2
            if d2 <= weit then best, weit = s, d2 end
        end
    end
    return best
end

-- Teile eines Wegs an die Person haengen: "ort" faehrt wirklich dorthin, "liefer" nimmt eine echte Annahme
-- direkt am Ort, wenn es eine gibt. Mengen und Messarten bleiben. teil.zu / etappe.ort nennen einen anderen Ort,
-- teil.ortFest laesst den Teil, wo die Zeile ihn hingelegt hat.
function JP.zurPerson(teile, d, et, werName, hb)
    if not JP.karteStimmt() then return teile end
    for _, t in ipairs(teile) do
        local ortName = t.zu or et.ort or (JP.LEUTE[d.wer] or {}).ort
        if not t.ortFest and ortName ~= nil then
            if t.art == "ort" then
                local s = nil
                if ortName == "feld" then s = JP.ort(d.wer, werName) else s = JP.ortStation(ortName) end
                if s ~= nil then t.station, t.sname, t.x, t.z = s.id, s.name, s.x, s.z end
            elseif t.art == "liefer" then
                local s = stationNah(hb, ortName, t.ware)
                if s ~= nil then t.station, t.sname, t.x, t.z = s.id, s.name, s.x, s.z end
            end
        end
    end
    return teile
end

-- wo die Spur eines Vorhabens steht, wenn nicht beim Standplatz der Person
JP.SPUR = { regal = "bauernmarkt", hochwasser = "bagger" }

-- Stelle des Spielers, der gerade geklickt hat: x, y, z, Blickrichtung (Grad oder nil), sitzt im Fahrzeug
local function spielerStelle(userId)
    local x, y, z, ry, fahrzeug = nil, nil, nil, nil, false
    pcall(function()
        for _, sp in pairs(g_currentMission.playerSystem.players) do
            if userId ~= nil and sp.userId == userId and sp.rootNode ~= nil then
                x, y, z = getWorldTranslation(sp.rootNode)
                if sp.getIsInVehicle ~= nil then fahrzeug = sp:getIsInVehicle() == true end
                if sp.getRotation ~= nil then
                    local _, w = sp:getRotation()
                    if type(w) == "number" then ry = math.floor(math.deg(w) + 0.5) end
                end
            end
        end
    end)
    return x, y, z, ry, fahrzeug
end
JP.spielerStelle = spielerStelle

-- Meter vom Nullpunkt eines Gebaeudes bis vor seine Vorderseite (+z), aus den Pruefflaechen beim Bauen
local function vorneFrei(obj)
    local weit = nil
    pcall(function()
        for _, a in pairs((obj.spec_placement or {}).testAreas or {}) do
            for _, node in ipairs({ a.startNode, a.endNode }) do
                local _, _, z = localToLocal(node, obj.rootNode, 0, 0, 0)
                if z ~= nil and (weit == nil or z > weit) then weit = z end
            end
        end
    end)
    if weit == nil or weit <= 0 then return W.stallVorn_m end
    return math.min(weit + 1.5, W.stallVornMax_m)
end

-- der Stall mit den meisten Tieren: die Spur steht davor, ein zweites Kapitel daneben
local function groessterStall(farmId, kapitel)
    local hb = JP.hofbild(farmId)
    local best, n = nil, -1
    for _, s in ipairs(hb ~= nil and hb.staelle or {}) do
        if s.obj ~= nil and s.obj.rootNode ~= nil and (s.tiere or 0) > n then best, n = s.obj, s.tiere or 0 end
    end
    if best == nil then return nil end
    local spur = nil
    pcall(function()
        local x, y, z = getWorldTranslation(best.rootNode)
        local ry = 0
        if localDirectionToWorld ~= nil then
            local dx, _, dz = localDirectionToWorld(best.rootNode, 0, 0, 1)
            ry = math.deg(math.atan2(dx, dz))
        end
        local vorn, seit = vorneFrei(best), 2 * ((kapitel or 1) - 1)
        local w = math.rad(ry)
        x, z = x + math.sin(w) * vorn + math.cos(w) * seit, z + math.cos(w) * vorn - math.sin(w) * seit
        spur = { ort = "stall", x = x, y = JP.hoehe(x, z, y), z = z, ry = ry }
    end)
    return spur
end

-- { ort, x, y, z, ry (Grad) } oder nil (andere Karte oder keine passende Stelle)
function JP.spurFuer(farmId, d, userId)
    if not JP.karteStimmt() then return nil end
    if d.id == "herdbuch" and d.spur == nil then return groessterStall(farmId, d.kapitel) end
    local ortName = d.spur or JP.SPUR[d.id] or (JP.LEUTE[d.wer] or {}).ort
    if ortName == "feld" or ortName == "hof" then
        -- das Hofschild: dort, wo beim Abholen jemand stand
        local x, y, z = spielerStelle(userId)
        if x ~= nil then return { ort = "hof", x = x, y = y, z = z, ry = 0, auto = true } end
        return nil      -- dann steht das Schild am Bauernmarkt, bis der Hof es selbst aufstellt
    end
    local x, _, z, ry = JP.punkt(ortName, "stand")
    if x == nil then return nil end
    -- seitlich neben die Person, ein zweites Kapitel ein Stueck weiter
    local seit = 3 + 2 * ((d.kapitel or 1) - 1)
    x, z = x + math.cos(math.rad(ry)) * seit, z - math.sin(math.rad(ry)) * seit
    return { ort = ortName, x = x, y = JP.hoehe(x, z, JP.ORTE[ortName].y), z = z, ry = ry }
end

local function fahrzeugUid(v)
    local uid = nil
    pcall(function() uid = v.getUniqueId ~= nil and v:getUniqueId() or v.uniqueId end)
    return uid
end

-- Kennungen der Fahrzeuge des Hofs, die aus diesen Dateien stammen
local function maschinenUids(farmId, files)
    local gesucht, out = {}, {}
    for _, datei in ipairs(files or {}) do gesucht[datei] = true end
    local sys = g_currentMission ~= nil and g_currentMission.vehicleSystem or nil
    for _, v in pairs(sys ~= nil and sys.vehicles or {}) do
        if v.ownerFarmId == farmId and gesucht[v.configFileName] then
            local uid = fahrzeugUid(v)
            if uid ~= nil then out[#out + 1] = tostring(uid) end
        end
    end
    table.sort(out)
    return out
end

-- ------------------------------------------------------------------ Angebot

function JP.grosserFundVor(farmId)
    local hm = JP.maschinenDienst()
    if hm == nil or type(hm.letzterGrosserFund) ~= "function" then return nil end
    local ok, n = pcall(hm.letzterGrosserFund, farmId)
    if ok and type(n) == "number" then return n end
    return nil
end

local function fertigSchluessel(st)
    local set = {}
    for _, f in ipairs(st.fertig) do set[f.id .. ":" .. (f.kapitel or 1)] = true end
    return set
end

-- Schluessel der Wiederholsperre: Kapitel 1 wie in alten Spielstaenden nur die id, spaetere "id:kapitel"
function JP.sperrKey(id, kapitel)
    kapitel = kapitel or 1
    if kapitel <= 1 then return id end
    return id .. ":" .. kapitel
end

-- passt dieses Vorhaben jetzt? ohneKalender: das allererste Angebot
function JP.passt(farmId, st, d, hb, ohneKalender)
    local monat = HW.month()
    if d.art == "fest" then return false end
    if not ohneKalender and d.monate ~= nil and not imKalender(monat, d.monate) then return false end
    if JP.programmJahr(st) < (d.abJahr or 1) then return false end
    if d.vor ~= nil and not fertigSchluessel(st)[d.vor] then return false end
    if monat < (st.gesperrt[JP.sperrKey(d.id, d.kapitel)] or 0) then return false end
    for _, tags in ipairs(st.letzteTags) do
        for _, a in ipairs(tags) do
            for _, b in ipairs(d.tags or {}) do
                if a == b then return false end
            end
        end
    end
    return nurWenn(d, hb)
end

-- Geht eines der ersten beiden Vorhaben auf diesem Hof nicht, rueckt das naechste mit demselben Schwerpunkt nach
-- (ersatzweise eins fuer Feld und Tiere). Nur was jetzt in den Kalender passt.
function JP.ersatz(farmId, st, schwer, hb, genommen)
    for _, gesucht in ipairs({ schwer, "beide" }) do
        for _, d in ipairs(JP.VORHABEN) do
            if d.id ~= "scheune" and d.id ~= "herdbuch" and d.schwer == gesucht and not genommen[d.id]
                and JP.passt(farmId, st, d, hb, false) then return d end
        end
    end
    return nil
end

-- gibt es noch eine Geschichte, die dieser Hof nie hatte und die nur gerade nicht in den Kalender passt?
function JP.nochNeue(st, hb, war)
    for _, d in ipairs(JP.VORHABEN) do
        local key = d.id .. ":" .. (d.kapitel or 1)
        if d.art ~= "fest" and not war[key] and JP.programmJahr(st) >= (d.abJahr or 1)
            and (d.vor == nil or war[d.vor]) and nurWenn(d, hb) then return true end
    end
    return false
end

-- { "id:kapitel", "id:kapitel" } oder nil
function JP.waehlePaar(farmId, st, hb)
    local function key(d) return d.id .. ":" .. (d.kapitel or 1) end
    if not st.erstesWar then
        local erste, genommen = {}, {}
        for _, id in ipairs({ "scheune", "herdbuch" }) do
            local d = JP.def(id, 1)
            if d ~= nil and d.art ~= "fest" then
                if not nurWenn(d, hb) then d = JP.ersatz(farmId, st, d.schwer, hb, genommen) end
                if d ~= nil and not genommen[d.id] then
                    erste[#erste + 1], genommen[d.id] = key(d), true
                end
            end
        end
        if #erste > 0 then return erste end
    end
    local keys, defs = {}, {}
    for _, d in ipairs(JP.VORHABEN) do
        if JP.passt(farmId, st, d, hb, false) then
            keys[#keys + 1] = key(d)
            defs[key(d)] = d
        end
    end
    if #keys == 0 then return nil end
    keys = mischen(keys, "jp_paar", farmId, st.nr, st.paare, st.paareAb or 0)
    -- Niemand kommt ein zweites Mal, solange andere noch gar nicht da waren: passt von denen gerade keiner in den
    -- Kalender, wartet der Hof lieber ein paar Monate auf ihn (hoechstens W.warteNeu)
    local war, neu = fertigSchluessel(st), {}
    for _, k in ipairs(keys) do
        if not war[k] then neu[#neu + 1] = k end
    end
    if #neu > 0 then keys = neu
    elseif JP.nochNeue(st, hb, war) and HW.month() - (st.naechstesAb or 0) < W.warteNeu then return nil end
    local feld, tiere = {}, {}
    for _, k in ipairs(keys) do
        local s = defs[k].schwer
        if s ~= "tiere" then feld[#feld + 1] = k end
        if s ~= "feld" then tiere[#tiere + 1] = k end
    end
    for _, a in ipairs(feld) do
        for _, b in ipairs(tiere) do
            if defs[a].id ~= defs[b].id then return { a, b } end
        end
    end
    return { keys[1] }
end

local function jemandDa(st)
    return st.anwesend ~= nil and HW.month() - st.anwesend <= W.anwesendMonate
end

local function neueErlaubt()
    return HW.settings.isOn("J2") and JP.maschinenDienst() ~= nil and JP.brettDa()
end

-- das allererste Angebot eines Hofs: es verfaellt nicht, und was nicht genommen wird, bleibt liegen
local function istStartpaar(st)
    local a = st.angebot
    if a == nil then return false end
    if a.erstes then return true end
    -- Spielstaende aus 1.10 und 1.11: noch nie etwas angenommen und Scheune oder Herdbuch dabei
    -- die Einweihung (Platz "fest") zaehlt in st.nr mit, ist aber kein angenommenes Vorhaben der Reihe
    local feste = st.fest ~= nil and 1 or 0
    for _, f in ipairs(st.fertig) do
        if f.id == "fest" then feste = feste + 1 end
    end
    if st.nr ~= feste then return false end
    for _, k in ipairs(a.paar or {}) do
        if k == "scheune:1" or k == "herdbuch:1" then return true end
    end
    return false
end

-- ein Angebot geht: die Person verabschiedet sich mit einer Zeile
local function abschied(farmId, paar)
    for _, k in ipairs(paar or {}) do
        local id, kap = string.match(k, "^(.-):(%d+)$")
        local d = id ~= nil and JP.def(id, tonumber(kap)) or nil
        if d ~= nil then
            local key = "hw_jt_abschied_" .. tostring(d.wer)
            if not textDa(key) then key = "hw_jt_abschied_jemand" end
            post(farmId, "info", key, JP.textKey(d, "t"))
        end
    end
end

-- das liegengebliebene Startangebot kommt so viele Monate nach dem Ende des ersten Vorhabens
local function wartetAb(st)
    if st.wartet ~= nil and st.wartet.ab == nil then st.wartet.ab = HW.month() + W.wartetNach end
end

function JP.angebotPruefen(farmId)
    local st = JP.hof(farmId)
    local monat = HW.month()
    if not HW.settings.isOn("J2") then
        if st.angebot ~= nil then st.angebot = nil; dirty(farmId) end
        return false
    end
    if st.angebot ~= nil and monat - st.angebot.seit >= W.liegen and not istStartpaar(st) then
        abschied(farmId, st.angebot.paar)
        st.angebot = nil
        dirty(farmId)
    end
    if st.wartet ~= nil then
        if st.angebot ~= nil or st.reihe ~= nil then return false end
        wartetAb(st)
        if monat < st.wartet.ab or not neueErlaubt() then return false end
        local w = st.wartet
        st.wartet = nil
        if JP.def(w.id, w.kapitel) == nil then return false end
        st.angebot = { paar = { w.id .. ":" .. (w.kapitel or 1) }, seit = monat, erstes = true }
        dirty(farmId)
        post(farmId, "info", "hw_jp_ui_msg_angebot")
        return true
    end
    if st.angebot ~= nil or st.reihe ~= nil or not neueErlaubt() then return false end
    if st.start == nil or monat - st.start < W.hofAlter or not jemandDa(st) then return false end
    if monat < (st.naechstesAb or 0) or JP.umsatz(farmId) < W.uMin then return false end
    local fund = JP.grosserFundVor(farmId)
    if fund ~= nil and fund < W.grossFund then return false end
    if st.paareAb == nil or monat - st.paareAb >= W.paarFenster then st.paareAb, st.paare = monat, 0 end
    if st.paare >= W.paareMax then return false end
    -- Hofbild und Bedingungen sind teuer (Gebaeude, Baeume im Gelaende): passt nichts, nicht in jedem Takt neu
    local pause = JP.pause[farmId]
    if pause ~= nil and pause.monat == monat and JP.zeit < pause.bis then return false end
    local paar = JP.waehlePaar(farmId, st, JP.hofbild(farmId))
    if paar == nil then
        JP.pause[farmId] = { monat = monat, bis = JP.zeit + W.suchPause_ms }
        return false
    end
    st.paare = st.paare + 1
    local erstes = not st.erstesWar or nil
    st.erstesWar = true
    st.angebot = { paar = paar, seit = monat, erstes = erstes }
    dirty(farmId)
    post(farmId, "info", "hw_jp_ui_msg_angebot")
    return true
end

-- ------------------------------------------------------------------ Einweihung (Platz "fest")

-- BR.dorfFertig meldet ein fertiges Dorfprojekt
function JP.dorfFertig(projektId)
    if not HW.isServer() then return end
    for _, farmId in ipairs(hoefe()) do JP.leben("dorf_fertig", farmId, { projekt = projektId }) end
    if projektId ~= "speicher" then return end
    for _, farmId in ipairs(hoefe()) do
        local st = JP.hof(farmId)
        if jemandDa(st) and not fertigSchluessel(st)["fest:1"] then st.festWartet = true end
    end
end

function JP.festPruefen(farmId)
    local st = JP.hof(farmId)
    if not st.festWartet or st.fest ~= nil or not HW.settings.isOn("J2") or JP.def("fest", 1) == nil
        or not neueErlaubt() then return false end
    st.festWartet = nil
    st.nr = st.nr + 1
    st.fest = { id = "fest", kapitel = 1, nr = st.nr, seit = HW.month(), zustand = "angebot" }
    dirty(farmId)
    post(farmId, "info", "hw_jp_ui_msg_angebot")
    return true
end

-- ------------------------------------------------------------------ Annehmen und Wahl

local function meiden(st)
    local set = {}
    for _, f in ipairs(st.fertig) do
        for _, datei in ipairs(f.files or {}) do set[datei] = true end
    end
    return set
end

function JP.kandidaten(farmId, v, d, n)
    local hm = JP.maschinenDienst()
    if hm == nil then return {} end
    local ok, liste = pcall(hm.kandidaten, farmId, { n = n or v.n, nr = v.nr, zustand = d.zustand or "gebraucht",
        gespann = d.gespann == true, faecher = d.faecher, meiden = meiden(JP.hof(farmId)) })
    if not ok or type(liste) ~= "table" then
        warne("kandidaten", "Maschinen suchen", liste)
        return {}
    end
    local out = {}
    for _, m in ipairs(liste) do
        if type(m) == "table" and type(m.files) == "table" and m.files[1] ~= nil and #out < 3 then out[#out + 1] = m end
    end
    return out
end

local function neuerPlatz(farmId, d, v)
    local n, e, g = JP.zahlen(farmId, d)
    v.n, v.e, v.g = n, e, g
    v.n0, v.e0, v.groesse = n, e, "mittel"      -- n0/e0: der Rahmen in Groesse "Mittel"
    v.etappe, v.bezahlt, v.geschafft, v.freuden = 0, 0, 0, 0
    v.merk = { waren = {}, baeume = {}, getan = {} }
end

-- Liefert true, textKey oder false, textKey
function JP.annehmen(farmId, slot, id, kapitel)
    local st = JP.hof(farmId)
    local d = JP.def(id, kapitel)
    if d == nil or not JP.laeuft() then return false, "!hw_jp_ui_weg_nicht" end
    local monat = HW.month()
    if slot == "fest" then
        local v = st.fest
        if v == nil or v.zustand ~= "angebot" or v.id ~= id then return false, "!hw_jp_ui_weg_nicht" end
        neuerPlatz(farmId, d, v)
        v.zustand, v.weiterAb = "warten", monat
    else
        local imPaar = false
        for _, k in ipairs(st.angebot ~= nil and st.angebot.paar or {}) do
            if k == id .. ":" .. (kapitel or 1) then imPaar = true end
        end
        if not imPaar or st.reihe ~= nil or not neueErlaubt() then return false, "!hw_jp_ui_weg_nicht" end
        local v = { id = d.id, kapitel = d.kapitel or 1, nr = st.nr + 1, seit = monat, zustand = "wahl" }
        neuerPlatz(farmId, d, v)
        JP.fuellen(farmId, v, d)
        if #v.maschinen < 1 then return false, "!hw_jp_ui_keine" end
        if istStartpaar(st) then
            for _, k in ipairs(st.angebot.paar) do
                local aid, akap = string.match(k, "^(.-):(%d+)$")
                if aid ~= nil and aid ~= id then st.wartet = { id = aid, kapitel = tonumber(akap) } end
            end
        end
        st.nr = v.nr
        st.reihe, st.angebot = v, nil
        st.naechstesAb = monat + W.takt
        table.insert(st.letzteTags, d.tags or {})
        while #st.letzteTags > 2 do table.remove(st.letzteTags, 1) end
    end
    JP.leben("jp_angenommen", farmId, { id = id })
    JP.weiter(farmId, slot)
    JP.melde(farmId)
    return true, "!hw_jp_ui_ok_ja"
end

-- datei (freiwillig): die Maschine, die der Spieler gesehen hat - steht dort inzwischen eine andere, gilt nichts
-- woran man eine Maschine der Auswahl wiedererkennt: alle Teile (Gespann) und die Groesse, denn die bestimmt den Anteil
function JP.wahlKennung(v, m)
    return JP.streu("jp_wahl", table.concat(m.files or {}, "|") .. "#" .. tostring(v.groesse or "mittel"))
end

-- kenn: Kennung der Maschine, die der Spieler vor sich hatte (JP.wahlKennung), leer = nicht pruefen
function JP.waehlen(farmId, slot, i, kenn)
    local st = JP.hof(farmId)
    local v = st[slot]
    local d = JP.defVon(v)
    if v == nil or d == nil or v.zustand ~= "wahl" or v.maschinen == nil or v.maschinen[i] == nil or not JP.laeuft() then
        return false, "!hw_jp_ui_weg_nicht"
    end
    if kenn ~= nil and kenn ~= "" and tostring(kenn) ~= tostring(JP.wahlKennung(v, v.maschinen[i])) then
        return false, "!hw_jp_ui_andere_seite"
    end
    v.wahl = i
    if d.art == "fest" or v.neuWahl then      -- nach neuem Aussuchen nicht die Etappen von vorn
        v.zustand, v.neuWahl = "uebergabe", nil
        v.uebergabeMonat = HW.month()
    else
        v.zustand, v.etappe, v.weiterAb = "warten", 0, HW.month()
        JP.weiter(farmId, slot)
    end
    JP.melde(farmId)
    return true, "!hw_jp_ui_ok_wahl"
end

-- ------------------------------------------------------------------ Etappen

-- baut einen Weg aus einer Zeile, oder nil, wenn der Hof das nicht kann. umfang: Groesse der Maschine
local function bauer(farmId, v, d, et, hb, umfang)
    local monat = HW.month()
    -- bei "eine" macht jede Seite ihren Teil, halb so gross
    local teil = et.regel == "eine" and W.teilFaktor or 1
    local werName = d.wer == "nachbar" and JP.werText(farmId, v, d) or nil

    return function(kid, seite)
        local zeile = JP.ZEILEN[kid]
        if zeile == nil or type(zeile.teile) ~= "function" then return nil end
        local min = math.floor((et.min or 50) * teil * umfang + 0.5)
        local c = { farmId = farmId, monat = monat, min = min, teil = teil, euro = JP.SATZ.lieferJeMin * min * v.g,
            g = v.g, f = v.g, bes = true, merk = v.merk, nr = v.nr, wer = d.wer, kid = kid }
        local ok, teile = pcall(zeile.teile, hb, c)
        if not ok then
            warne("zeile:" .. kid, "Zeile " .. kid, teile)
            return nil
        end
        if type(teile) ~= "table" or teile[1] == nil then return nil end
        local kopie = {}
        for i, t in ipairs(teile) do
            local k = {}
            for name, wert in pairs(t) do k[name] = wert end
            k.stand = 0
            if k.art == "trog" then k.darfLeer = true end    -- ein leerer Trog laesst hier nie etwas scheitern
            kopie[i] = k
        end
        JP.zurPerson(kopie, d, et, werName, hb)
        seite = seite or zeile.seite or "beide"
        return { seite = seite, kid = kid, z = {
            id = "jp:" .. v.nr .. ":" .. v.etappe .. ":" .. kid, kid = kid, satz = teile.satz, fremd = "jahr",
            an = true, sofort = true, bes = true, wert = 0, revier = seite, wer = d.wer, monat = monat,
            angenommenIm = monat, teile = kopie } }
    end
end

-- vorher: die Aufgaben der letzten Etappe (keine zweimal hintereinander, solange es eine andere gibt)
local function wege(farmId, v, d, et, hb, vorher)
    local umfang = JP.umfang(v)
    local baue = bauer(farmId, v, d, et, hb, umfang)
    -- passt in der gewaehlten Groesse gar nichts, geht es in der gewohnten
    local sonst = umfang > 1 and bauer(farmId, v, d, et, hb, 1) or nil
    local out = {}
    if et.regel == "anzahl" then
        for _, kid in ipairs(et.aus or {}) do
            if not (v.merk.getan or {})[kid] then
                local w = baue(kid) or (sonst ~= nil and sonst(kid) or nil)
                if w ~= nil then out[#out + 1] = w end
            end
        end
    else
        for _, seite in ipairs({ "feld", "tiere" }) do
            local reihe = JP.reihenfolge(et[seite], seite, farmId, v)
            local w = nil
            for _, b in ipairs({ baue, sonst }) do
                local doppelt = nil
                for _, kid in ipairs(reihe) do
                    local neu = b(kid, seite)
                    if neu ~= nil and vorher ~= nil and vorher[kid] then
                        doppelt = doppelt or neu
                    elseif neu ~= nil then
                        w = neu
                        break
                    end
                end
                w = w or doppelt
                if w ~= nil then break end
            end
            if w ~= nil then out[#out + 1] = w end
        end
    end
    return out
end

local function kidsVon(liste)
    local out = {}
    for _, w in ipairs(liste or {}) do out[w.kid] = true end
    return out
end

-- noch nichts daran getan?
local function unberuehrt(w)
    if w == nil or w.ok then return false end
    for _, t in ipairs((w.z or {}).teile or {}) do
        if t.art ~= "erledigt" and (t.stand or 0) > 0.001 then return false end
    end
    return true
end

-- gibt es fuer diese Aufgabe einen Knopf "Andere Aufgabe"?
function JP.tauschbar(v, d, i)
    local et = d ~= nil and v.zustand == "etappe" and d.etappen[v.etappe] or nil
    if et == nil or et.regel == "anzahl" then return false end
    local w = (v.wege or {})[i]
    return w ~= nil and unberuehrt(w) and #(et[w.seite] or {}) > 1
end

-- die naechste moegliche Aufgabe aus der Liste der Etappe, reihum. kid: die Aufgabe, die der Spieler gesehen hat
function JP.tauschen(farmId, slot, i, kid)
    local v = JP.hof(farmId)[slot]
    local d = JP.defVon(v)
    if d == nil or not JP.laeuft() or not JP.brettDa() or v.zustand ~= "etappe" then
        return false, "!hw_jp_ui_weg_nicht"
    end
    local br = brett()
    if br ~= nil and br.messenHof ~= nil then pcall(br.messenHof, farmId) end      -- erst zaehlen, was bis jetzt lief
    if v.zustand ~= "etappe" then return false, "!hw_jp_ui_weg_nicht" end
    local et = d.etappen[v.etappe]
    local w = i ~= nil and (v.wege or {})[i] or nil
    if et == nil or w == nil or (kid ~= nil and kid ~= "" and w.kid ~= kid) then return false, "!hw_jp_ui_weg_nicht" end
    if not JP.tauschbar(v, d, i) then return false, "!hw_jp_ui_tausch_zu_spaet" end
    local liste = et[w.seite]
    local jetzt = 0
    for n, k in ipairs(liste) do
        if k == w.kid then jetzt = n end
    end
    local hb = JP.hofbild(farmId)
    local baue = bauer(farmId, v, d, et, hb, JP.umfang(v))
    local sonst = JP.umfang(v) > 1 and bauer(farmId, v, d, et, hb, 1) or nil
    local neu = nil
    -- erst was zur Jahreszeit passt
    for _, auch in ipairs({ false, true }) do
        for schritt = 1, #liste do
            local k = liste[(jetzt + schritt - 1) % #liste + 1]
            if neu == nil and k ~= w.kid and (auch or JP.zurZeit(k)) then
                neu = baue(k, w.seite) or (sonst ~= nil and sonst(k, w.seite) or nil)
            end
        end
        if neu ~= nil then break end
    end
    if neu == nil then return false, "!hw_jp_ui_tausch_keine" end
    neu.getauscht = true
    neu.z.an = false
    v.wege[i] = neu
    v.zuletzt = kidsVon(v.wege)
    JP.startWege(farmId, v)
    dirty(farmId)
    JP.melde(farmId)
    return true, "!hw_jp_ui_ok_tausch"
end

-- wie viele Wege muessen geschafft sein, wie viele sind es
function JP.regelStand(v, et)
    local n, ok = #(v.wege or {}), 0
    for _, w in ipairs(v.wege or {}) do
        if w.ok then ok = ok + 1 end
    end
    local soll
    if n == 0 then soll = 0
    elseif et.regel == "beide" or (et.regel == "eine" and v.zwei) then soll = n
    elseif et.regel == "anzahl" then soll = math.min(et.n or 1, n)
    else soll = 1 end
    return ok, soll
end

local function regelErfuellt(v, et)
    local ok, soll = JP.regelStand(v, et)
    return ok >= soll
end

function JP.startEtappe(farmId, slot, nr)
    local st = JP.hof(farmId)
    local v = st[slot]
    local d = JP.defVon(v)
    local et = d ~= nil and d.etappen[nr] or nil
    if et == nil or not JP.brettDa() then return false end
    local monat = HW.month()
    v.zustand, v.etappe, v.weiterAb, v.etappeMonat = "etappe", nr, nil, monat
    v.gezaehlt = monat
    v.bisMonat = et.bis ~= nil and JP.naechsterMonat(monat, { et.bis }) or nil
    local betrag = JP.rechnungen(d, v.e)[nr] or 0
    if betrag > 0 and (v.rabatt ~= nil or v.glueckRabatt ~= nil) then
        betrag = runde(betrag * (1 - (v.rabatt or 0)) * (1 - (v.glueckRabatt or 0)), W.rechnungRunde)
        v.rabatt, v.glueckRabatt = nil, nil
    end
    v.rechnung = { betrag = betrag, ok = betrag <= 0 }
    v.zwei = et.regel == "eine" or nil
    v.rest, v.stall, v.wer = nil, nil, {}
    v.gem = nil
    if et.gem ~= nil and type(et.gem.orte) == "table" and #et.gem.orte > 0 then
        local i = JP.streu("jp_gem", farmId, v.id, v.kapitel, v.nr, nr) % #et.gem.orte + 1
        v.gem = { art = et.gem.art, orte = et.gem.orte, ort = et.gem.orte[i], wer = et.gem.wer, ok = false }
    end
    v.wege = wege(farmId, v, d, et, JP.hofbild(farmId), v.zuletzt)
    v.zuletzt = kidsVon(v.wege)
    if #v.wege == 0 then
        HW.log("jahr", "keine passende Zeile, nur die Rechnung: Hof " .. farmId .. " " .. v.id .. " Etappe " .. nr)
    end
    -- erst alle stilllegen: BR.starten rechnet vorher den alten Stand aller angemeldeten Zettel ab, ein noch nicht
    -- gestarteter Weg (ohne Startwerte) waere sonst sofort "voll"
    for _, w in ipairs(v.wege) do w.z.an = false end
    frageMerken(v, et)
    JP.leben("jp_etappe", farmId, { id = v.id, etappe = nr })
    JP.startWege(farmId, v)
    dirty(farmId)
    JP.pruefeEtappe(farmId, slot)
    return true
end

-- jeden noch nicht gestarteten Weg beim Dorfbrett anfangen; klappt es nicht, versucht es der Takt wieder
function JP.startWege(farmId, v)
    local br, wege = brett(), v.wege
    for _, w in ipairs(wege or {}) do
        if v.wege ~= wege then return end
        if not w.z.an and not w.ok then
            local ok, res = pcall(br.starten, farmId, w.z)
            if not ok then
                warne("starten", "Zettel starten", res)
                w.z.an = false
            end
        end
    end
end

-- nach dem Warten weiter: naechste Etappe, Wahl (Einweihung) oder Uebergabe
function JP.weiter(farmId, slot)
    local v = JP.hof(farmId)[slot]
    local d = JP.defVon(v)
    if d == nil or v.zustand ~= "warten" or not JP.laeuft() then return false end
    local monat = HW.month()
    if monat < (v.weiterAb or monat) then return false end
    local nr = (v.etappe or 0) + 1
    local et = d.etappen[nr]
    if et ~= nil then
        if not imKalender(monat, et.ab) then
            v.weiterAb = JP.naechsterMonat(monat, et.ab)
            return false
        end
        return JP.startEtappe(farmId, slot, nr)
    end
    if d.art == "fest" and v.wahl == nil then
        v.zustand = "wahl"
        JP.fuellen(farmId, v, d)
    else
        v.zustand, v.uebergabeMonat = "uebergabe", monat
        post(farmId, "quittung", "hw_jp_ui_msg_abholen")
    end
    v.weiterAb = nil
    dirty(farmId)
    return true
end

-- ------------------------------------------------------------------ Freude

local function waschen(farmId)
    local bestes, schaden = nil, W.waschenSchaden
    local sys = g_currentMission ~= nil and g_currentMission.vehicleSystem or nil
    for _, f in pairs(sys ~= nil and sys.vehicles or {}) do
        if f.ownerFarmId == farmId and f.getDamageAmount ~= nil and f.setDamageAmount ~= nil
            and not HW.vehicles.istPalette(f) then
            local d = f:getDamageAmount() or 0
            if d >= schaden then bestes, schaden = f, d end
        end
    end
    if bestes == nil then return false end
    bestes:setDamageAmount(0, true)
    if bestes.setDirtAmount ~= nil then bestes:setDirtAmount(0)
    elseif bestes.cleanVehicle ~= nil then bestes:cleanVehicle(1) end
    local name = "?"
    if bestes.getFullName ~= nil then name = tostring(bestes:getFullName()) end
    post(farmId, "quittung", "hw_jp_ui_msg_waschen", name)
    return true
end

local function freude(farmId, v, art)
    if art == nil or (v.freuden or 0) >= W.freudeMax then return end
    if art == "rabatt" then
        v.rabatt = W.rabatt
        v.freuden = (v.freuden or 0) + 1
        post(farmId, "quittung", "hw_jp_ui_msg_rabatt")
    elseif art == "waschen" then
        local ok, res = pcall(waschen, farmId)
        if not ok then warne("waschen", "Waschen", res) end
        if ok and res then v.freuden = (v.freuden or 0) + 1 end
    end
end

-- die Etappe zaehlt als geschafft. mitRest: die Person macht den offenen Teil, dafuer ein Monat mehr.
local function schaffen(farmId, slot, v, d, et, mitRest)
    local monat = HW.month()
    v.geschafft = (v.geschafft or 0) + 1
    v.zustand, v.wege, v.bisMonat = "warten", nil, nil
    local warten = et.warten or 0
    if v.zwei then
        -- hoechstens eine Etappe je Spielmonat
        warten = math.max(1, warten)
        if mitRest then warten = warten + 1 end
    end
    v.weiterAb = monat + warten
    -- wartet die naechste Etappe auf eine Jahreszeit, gleich den echten Monat nennen
    local naechste = d.etappen[v.etappe + 1]
    if naechste ~= nil and naechste.ab ~= nil then v.weiterAb = JP.naechsterMonat(v.weiterAb, naechste.ab) end
    post(farmId, "quittung", "hw_jp_ui_msg_etappe", JP.werText(farmId, v, d), JP.textKey(d, "e" .. v.etappe .. "_t"))
    local feld, tiere = (v.wer or {}).feld, (v.wer or {}).tiere
    if v.zwei and not mitRest and feld ~= nil and tiere ~= nil and feld ~= tiere then
        local key = "hw_jt_beide_namen_" .. tostring(d.wer)
        if not textDa(key) then key = "hw_jt_beide_namen" end
        post(farmId, "quittung", key, feld, tiere)
    end
    freude(farmId, v, et.freude)
    etappenBrief(farmId, v, d, et)
    glueck(farmId, v, d, et)
    dirty(farmId)
    JP.weiter(farmId, slot)
end

-- Rechnung bezahlt und Regel erfuellt?
function JP.pruefeEtappe(farmId, slot)
    local v = JP.hof(farmId)[slot]
    local d = JP.defVon(v)
    if d == nil or v.zustand ~= "etappe" then return false end
    local et = d.etappen[v.etappe]
    if et == nil or not (v.rechnung or {}).ok or not regelErfuellt(v, et) then return false end
    schaffen(farmId, slot, v, d, et, false)
    return true
end

-- "Mach du den Rest" geht nur mit bezahlter Rechnung und genau einem fertigen Teil von zweien
function JP.kannRest(v)
    if v == nil or v.zustand ~= "etappe" or not v.zwei or not (v.rechnung or {}).ok or #(v.wege or {}) < 2 then
        return false
    end
    local ok = 0
    for _, w in ipairs(v.wege) do
        if w.ok then ok = ok + 1 end
    end
    return ok == #v.wege - 1
end

function JP.restAbgeben(farmId, slot)
    local v = JP.hof(farmId)[slot]
    local d = JP.defVon(v)
    local et = d ~= nil and v.zustand == "etappe" and d.etappen[v.etappe] or nil
    if et == nil or not JP.laeuft() or not JP.kannRest(v) then return false, "!hw_jp_ui_weg_nicht" end
    v.rest = HW.month()
    local key = "hw_jt_rest_" .. tostring(d.wer)
    if not textDa(key) then key = "hw_jt_rest" end
    post(farmId, "quittung", key)
    schaffen(farmId, slot, v, d, et, true)
    JP.melde(farmId)
    return true, "!hw_jt_ok_rest"
end

-- der gemeinsame Teil (Suche) ist gefunden. Er haelt keine Etappe auf.
function JP.gemErledigt(farmId, slot)
    local v = JP.hof(farmId)[slot]
    if v == nil or v.gem == nil or v.gem.ok or not JP.laeuft() then return false, "!hw_jp_ui_weg_nicht" end
    v.gem.ok = true
    dirty(farmId)
    JP.pruefeEtappe(farmId, slot)
    JP.melde(farmId)
    return true
end

-- ------------------------------------------------------------------ Messung (Anbieter des Dorfbretts)

local function alleDa(z)
    for _, t in ipairs(z.teile) do
        if (t.stand or 0) < t.ziel then return false end
    end
    return true
end

-- gemerkte Pflanzstellen fuer die spaetere Pruefung "stehen"
local function merkeBaeume(v, z)
    v.merk = v.merk or { waren = {}, baeume = {}, getan = {} }
    v.merk.baeume = v.merk.baeume or {}
    for _, t in ipairs(z.teile) do
        if t.art == "pflanz" then
            for _, p in ipairs(t.orte or {}) do
                local da = false
                for _, q in ipairs(v.merk.baeume) do
                    if math.abs(q[1] - p[1]) < 1 and math.abs(q[2] - p[2]) < 1 then da = true break end
                end
                if not da then v.merk.baeume[#v.merk.baeume + 1] = { p[1], p[2] } end
            end
        end
    end
end

local function findeWeg(farmId, z)
    local st = JP.s.farms[farmId]
    if st == nil or type(z) ~= "table" then return nil end
    for _, slot in ipairs(JP.SLOTS) do
        local v = st[slot]
        if v ~= nil and v.zustand == "etappe" then
            for _, w in ipairs(v.wege or {}) do
                if w.z.id == z.id then return slot, v, w end
            end
        end
    end
    return nil
end

local function wegFertig(farmId, slot, v, w)
    if w.ok then return end
    w.ok = true
    if w.seite == "feld" or w.seite == "tiere" then
        v.wer = v.wer or {}
        v.wer[w.seite] = JP.werHatsGemacht(farmId, w.z.teile)
    end
    w.z.fertig = true
    merkeBaeume(v, w.z)
    v.merk.waren = v.merk.waren or {}
    v.merk.getan = v.merk.getan or {}
    for _, t in ipairs(w.z.teile) do
        if t.ware ~= nil then v.merk.waren[t.ware] = true end
    end
    local d = JP.defVon(v)
    local et = d ~= nil and d.etappen[v.etappe] or nil
    if et ~= nil and et.regel == "anzahl" then v.merk.getan[w.kid] = true end
    dirty(farmId)
    JP.pruefeEtappe(farmId, slot)
    JP.melde(farmId)
end

-- eine Seite sofort fertig (Stallpruefung bei Dr. Sommer)
function JP.teilErledigt(farmId, slot, seite)
    local v = JP.hof(farmId)[slot]
    if v == nil or v.zustand ~= "etappe" or not JP.laeuft() then return false end
    local offen = {}
    for _, w in ipairs(v.wege or {}) do
        if w.seite == seite and not w.ok then offen[#offen + 1] = w end
    end
    if #offen == 0 then return false end
    for _, w in ipairs(offen) do
        if v.zustand ~= "etappe" then break end
        for _, t in ipairs(w.z.teile) do t.stand = t.ziel end
        wegFertig(farmId, slot, v, w)
    end
    return true
end

-- BR.fremd.jahr
JP.anbieter = {
    liste = function(farmId)
        local out = {}
        if not JP.laeuft() then return out end
        local st = JP.s.farms[farmId]
        for _, slot in ipairs(JP.SLOTS) do
            local v = st ~= nil and st[slot] or nil
            local d = JP.defVon(v)
            if d ~= nil and v.zustand == "etappe" then
                local et = d.etappen[v.etappe]
                local ok, soll = JP.regelStand(v, et)
                if soll == 0 or ok < soll then
                    for _, w in ipairs(v.wege or {}) do
                        if not w.ok then out[#out + 1] = w.z end
                    end
                end
            end
        end
        return out
    end,
    fertig = function(farmId, z)
        local slot, v, w = findeWeg(farmId, z)
        if w ~= nil then wegFertig(farmId, slot, v, w) end
    end,
    geaendert = function(farmId, z)
        local _, v, w = findeWeg(farmId, z)
        if w ~= nil then
            merkeBaeume(v, w.z)
            dirty(farmId)
        end
    end,
}

-- ------------------------------------------------------------------ Monatswechsel

-- Pruefungen "monat": jeder Monatswechsel, an dem es stimmt, zaehlt 1; ein schlechter zieht nichts ab
function JP.monatStimmt(farmId, v, pruef, hb)
    if hb == nil then return false end
    local br = brett()
    if pruef == "trog" or pruef == "gesund" then
        local tiere = 0
        for _, s in ipairs(hb.staelle or {}) do tiere = tiere + (s.tiere or 0) end
        if tiere < W.tiereMin then return false end
        for _, s in ipairs(hb.staelle or {}) do
            if (s.tiere or 0) > 0 then
                if pruef == "gesund" then
                    if (s.gesund or 0) < W.gesundZiel then return false end
                else
                    local futter = s.obj ~= nil and s.obj.getTotalFood ~= nil and s.obj:getTotalFood() or 0
                    if (futter or 0) <= 0 then return false end
                end
            end
        end
        return true
    elseif pruef == "stehen" then
        local liste = (v.merk or {}).baeume or {}
        if #liste == 0 or br == nil or br.baumSteht == nil then return false end
        local n = 0
        for _, p in ipairs(liste) do
            if br.baumSteht(p[1], p[2]) then n = n + 1 end
        end
        return n >= #liste * W.stehenAnteil - 1e-6
    elseif pruef == "stall" then
        return JP.monatStimmt(farmId, v, "gesund", hb) and JP.monatStimmt(farmId, v, "trog", hb)
    elseif pruef == "vorrat" then
        local bedarf = hb.verbrauchFutter or 0
        if bedarf <= 0 or br == nil or br.vorrat == nil then return false end
        return (br.vorrat(farmId, W.vorratWaren) or 0) >= bedarf
    end
    return false
end

local function monatsTeile(farmId, slot, v)
    if v.gezaehlt == HW.month() then return end      -- jeder Monatswechsel zaehlt nur einmal
    v.gezaehlt = HW.month()
    local hb = nil
    local offen = {}
    for _, w in ipairs(v.wege or {}) do offen[#offen + 1] = w end
    for _, w in ipairs(offen) do
        if v.zustand ~= "etappe" then return end
        if not w.ok then
            local geaendert = false
            for _, t in ipairs(w.z.teile) do
                if t.art == "monat" and (t.stand or 0) < t.ziel then
                    hb = hb or JP.hofbild(farmId)
                    local ok, res = pcall(JP.monatStimmt, farmId, v, t.pruef, hb)
                    if not ok then warne("monat:" .. tostring(t.pruef), "Monatspruefung", res) end
                    if ok and res then
                        t.stand = (t.stand or 0) + 1
                        geaendert = true
                    end
                end
            end
            if geaendert then
                dirty(farmId)
                if alleDa(w.z) then wegFertig(farmId, slot, v, w) end
            end
        end
    end
end

-- Nachgeholte Monate zaehlen nur einmal
function JP.monatHof(farmId)
    local st = JP.hof(farmId)
    local monat = HW.month()
    for _, slot in ipairs(JP.SLOTS) do
        local v = st[slot]
        local d = JP.defVon(v)
        if d ~= nil and v.zustand == "etappe" then
            monatsTeile(farmId, slot, v)
            if v.zustand == "etappe" and v.bisMonat ~= nil and monat > v.bisMonat then
                local et = d.etappen[v.etappe]
                if v.zwei and et ~= nil and (v.rechnung or {}).ok and (JP.regelStand(v, et)) > 0 then
                    -- ein Teil war fertig: am Ende der Jahreszeit zaehlt das wie frueher
                    schaffen(farmId, slot, v, d, et, false)
                else
                    -- die Jahreszeit ist vorbei: weiter ohne Nachlass
                    v.zustand, v.wege, v.bisMonat = "warten", nil, nil
                    v.weiterAb = monat
                    post(farmId, "info", "hw_jp_ui_msg_vorbei")
                    dirty(farmId)
                end
            end
        end
        if v ~= nil and v.zustand == "wahl" and (v.maschinen == nil or #v.maschinen == 0) and d ~= nil then
            JP.fuellen(farmId, v, d)
            dirty(farmId)
        end
    end
    jahrestage(farmId)
    JP.briefSenden(farmId)
end

-- ------------------------------------------------------------------ Takt

local function anwesende()
    local out = {}
    for _, p in pairs(g_currentMission.connectionsToPlayer or {}) do
        if p.farmId ~= nil then out[p.farmId] = true end
    end
    if g_dedicatedServer == nil and g_currentMission.getFarmId ~= nil then
        local id = g_currentMission:getFarmId()
        if id ~= nil then out[id] = true end
    end
    return out
end

-- Anbieter und Haken anmelden; fehlt etwas, passiert nichts (spaeter erneut)
function JP.anmelden()
    local br = brett()
    if br ~= nil and type(br.fremd) == "table" then br.fremd.jahr = JP.anbieter end
    if br ~= nil and type(br.dorfFertig) == "table" then
        local da = false
        for _, fn in ipairs(br.dorfFertig) do
            if fn == JP.dorfFertig then da = true end
        end
        if not da then br.dorfFertig[#br.dorfFertig + 1] = JP.dorfFertig end
    end
    if g_currentMission ~= nil then
        if type(g_currentMission.hofBesonderes) == "function" and JP.besonderesBei ~= g_currentMission.hofBesonderes then
            local ok, err = pcall(g_currentMission.hofBesonderes, "jahr", { entries = JP.karten, action = JP.karteAktion,
                textKey = "!hw_jp_ui_besonderes", rang = 2 })
            if ok then JP.besonderesBei = g_currentMission.hofBesonderes
            else warne("besonderes", "Besonderes anmelden", err) end
        end
    end
end

-- Vorhaben aus aelteren Spielstaenden haben noch keine Spur; je Sitzung einmal versuchen
function JP.spurenNachholen(farmId)
    if JP.spurGeprueft[farmId] or not JP.karteStimmt() then return end
    JP.spurGeprueft[farmId] = true
    for _, f in ipairs(JP.hof(farmId).fertig) do
        local d = JP.def(f.id, f.kapitel)
        if f.spur == nil and d ~= nil then
            f.spur = JP.spurFuer(farmId, d, nil)
            if f.spur ~= nil then dirty(farmId) end
        end
    end
end

function JP.tick()
    if not JP.laeuft() then return end
    JP.anmelden()
    local monat = HW.month()
    if monat <= 0 then return end
    for farmId in pairs(anwesende()) do
        if HW.vehicles.isRealFarm(farmId) then
            local st = JP.hof(farmId)
            st.anwesend = monat
            st.start = st.start or monat
            -- ein Hof, der beim Einspielen schon laenger laeuft, faengt nicht wieder jung an: wer den Mindestumsatz hat, ist alt genug
            if st.start == monat and not st.erstesWar and JP.umsatz(farmId) >= W.uMin then st.start = monat - W.hofAlter end
        end
    end
    for _, farmId in ipairs(hoefe()) do
        local st = JP.hof(farmId)
        -- nach dem Laden einmal je Sitzung: eine offene Rueckzahlung nachholen
        if st.erstatten ~= nil then JP.erstatten(farmId) end
        JP.spurenNachholen(farmId)
        if st.monat == nil then
            st.monat = monat
        elseif monat > st.monat then
            st.monat = monat
            JP.monatHof(farmId)
            dirty(farmId)
        end
        for _, slot in ipairs(JP.SLOTS) do
            local v = st[slot]
            if v ~= nil and v.zustand == "etappe" then
                -- falls eine Meldung des Bretts ausblieb
                if JP.brettDa() then JP.startWege(farmId, v) end
                for _, w in ipairs(v.wege or {}) do
                    if w.z.fertig and not w.ok then
                        wegFertig(farmId, slot, v, w)
                        break
                    end
                end
                JP.pruefeEtappe(farmId, slot)
            elseif v ~= nil and v.zustand == "warten" then
                JP.weiter(farmId, slot)
            elseif v ~= nil and v.zustand == "wahl" then
                JP.artenNachholen(farmId, slot)
            end
        end
        JP.angebotPruefen(farmId)
        JP.festPruefen(farmId)
        if JP.schmutzig ~= nil and JP.schmutzig[farmId] then JP.melde(farmId) end
    end
end

function JP.update(dt)
    if not JP.gestartet or not HW.isServer() then return end
    JP.uhr = (JP.uhr or 0) + dt
    JP.zeit = JP.zeit + dt
    if JP.sofort or JP.uhr >= W.takt_ms then
        JP.uhr, JP.sofort = 0, false
        local ok, err = pcall(JP.tick)
        if not ok then warne("tick", "Takt", err) end
    end
end

function JP.minute()
    if not JP.gestartet then return end
    for _, farmId in ipairs(hoefe()) do
        local ok, err = pcall(JP.bewaehrungPruefen, farmId)
        if not ok then warne("bewaehrung", "Bewaehrung", err) end
        JP.melde(farmId)
    end
end

function JP.onPeriodChanged()
    JP.sofort = true
end

-- ------------------------------------------------------------------ Geld und Lieferung

local function kontostand(farmId)
    local farm = g_farmManager ~= nil and g_farmManager:getFarmById(farmId) or nil
    return farm ~= nil and tonumber(farm.money) or 0
end

-- Abbuchen mit Kontopruefung; true nur, wenn der ganze Betrag gebucht ist
local function zahle(farmId, betrag)
    if betrag <= 0 then return true end
    if kontostand(farmId) < betrag then return false end
    local gebucht = HW.money.book(farmId, -betrag, "jahr_teile")
    if gebucht ~= -betrag then
        if gebucht ~= 0 then HW.money.bookRueck(farmId, -gebucht, "jahr_teile") end
        return false
    end
    return true
end

function JP.bezahlen(farmId, slot)
    local v = JP.hof(farmId)[slot]
    if v == nil or v.zustand ~= "etappe" or (v.rechnung or {}).ok or not JP.laeuft() then
        return false, "!hw_jp_ui_weg_nicht"
    end
    local betrag = v.rechnung.betrag
    if not zahle(farmId, betrag) then return false, "!hw_jp_ui_geld" end
    v.rechnung.ok = true
    v.bezahlt = (v.bezahlt or 0) + betrag
    JP.pruefeEtappe(farmId, slot)
    JP.melde(farmId)
    return true, "!hw_jp_ui_ok_bezahlt"
end

-- "Doch nicht": die Haelfte des bezahlten Teilegelds zurueck
function JP.abbrechen(farmId, slot)
    local st = JP.hof(farmId)
    local v = st[slot]
    if v == nil or v.zustand == "angebot" or v.liefert or not JP.laeuft() then return false, "!hw_jp_ui_weg_nicht" end
    local zurueck = math.floor((v.bezahlt or 0) * W.zurueck + 0.5)
    if zurueck > 0 and HW.money.book(farmId, zurueck, "jahr_zurueck") ~= zurueck then
        return false, "!hw_jp_ui_weg_nicht"
    end
    local monat = HW.month()
    st[slot] = nil
    st.gesperrt[JP.sperrKey(v.id, v.kapitel)] = monat + W.wieder
    if slot == "reihe" then st.naechstesAb = math.max(st.naechstesAb or 0, monat + W.taktNach) end
    briefeWeg(st, v.id .. ":" .. (v.kapitel or 1))
    if slot == "reihe" then wartetAb(st) end
    JP.leben("jp_abbruch", farmId, { id = v.id })
    JP.melde(farmId)
    return true, zurueck > 0 and "!hw_jp_ui_ok_abbruch|$" .. zurueck or "!hw_jp_ui_ok_abbruch_leer"
end

-- eine Lieferung, die nie ankam (Neustart): Kaufpreis zurueck
function JP.erstatten(farmId)
    local st = JP.hof(farmId)
    local betrag = st.erstatten
    if betrag == nil then return end
    if HW.money.bookRueck(farmId, betrag, "jahr_zurueck") == betrag then
        st.erstatten = nil
        post(farmId, "info", "hw_jp_ui_msg_erstattet")
    end
end

-- Betriebszeit in Millisekunden je Fahrzeugkennung
local function betriebszeiten(uids)
    local gesucht, out = {}, {}
    for _, uid in ipairs(uids or {}) do gesucht[tostring(uid)] = true end
    local sys = g_currentMission ~= nil and g_currentMission.vehicleSystem or nil
    for _, fz in pairs(sys ~= nil and sys.vehicles or {}) do
        local uid = fahrzeugUid(fz)
        if uid ~= nil and gesucht[tostring(uid)] then
            local t = nil
            pcall(function()
                if fz.getOperatingTime ~= nil then t = fz:getOperatingTime() else t = fz.operatingTime end
            end)
            if type(t) == "number" then out[tostring(uid)] = t end
        end
    end
    return out
end

local vermisst = setmetatable({}, { __mode = "k" })     -- nur im Speicher

-- nach der Uebergabe 30 Minuten mit der Maschine arbeiten: dann meldet sich die Person
function JP.bewaehrungPruefen(farmId)
    if not JP.laeuft() then return end
    local st = JP.s.farms[farmId]
    for _, f in ipairs(st ~= nil and st.fertig or {}) do
        if f.bewaehrt == false then
            f.stunden0 = f.stunden0 or {}
            -- verkauft: nach 10 Pruefungen ohne die Maschine nicht weiter darauf warten
            local da, gesucht = f.uids == nil or #f.uids == 0, {}
            for _, uid in ipairs(f.uids or {}) do gesucht[tostring(uid)] = true end
            local sys = g_currentMission ~= nil and g_currentMission.vehicleSystem or nil
            for _, fz in pairs(sys ~= nil and sys.vehicles or {}) do
                local uid = fahrzeugUid(fz)
                if uid ~= nil and gesucht[tostring(uid)] then da = true end
            end
            vermisst[f] = not da and (vermisst[f] or 0) + 1 or nil
            if (vermisst[f] or 0) >= 10 then
                f.bewaehrt, f.ausfahrtOffen, vermisst[f] = nil, nil, nil        -- verkauft: auch die Ausfahrt findet nicht mehr statt
                dirty(farmId)
            end
            for uid, t in pairs(betriebszeiten(f.uids)) do
                if f.stunden0[uid] == nil then
                    f.stunden0[uid] = t
                elseif f.bewaehrt == false and t - f.stunden0[uid] >= W.bewaehrMin * 60000 then
                    f.bewaehrt = true
                    local d = JP.def(f.id, f.kapitel)
                    local key = "hw_jt_bewaehrt_" .. tostring(d ~= nil and d.wer)
                    if not textDa(key) then key = "hw_jt_bewaehrt" end
                    post(farmId, "quittung", key, f.taufe or f.name)
                    dirty(farmId)
                end
            end
        end
    end
end

local function abschluss(farmId, slot, v, d, m, uids)
    local st = JP.hof(farmId)
    local monat = HW.month()
    local f = { id = v.id, kapitel = v.kapitel, nr = v.nr, monat = monat, name = tostring(m.name or "?"),
        files = m.files, uids = uids, antwort = (v.merk or {}).antwort, spur = JP.spurFuer(farmId, d, v.userId),
        bewaehrt = false, stunden0 = betriebszeiten(uids), lack = v.lack, moment = v.moment }
    -- ohne Fahrzeugkennung laesst sich kein Betrieb messen: sonst bliebe Gespraech und Spur fuer immer aus
    if uids == nil or #uids == 0 then f.bewaehrt = true end
    if d.wer == "nachbar" then
        local werName = JP.werText(farmId, v, d)
        if string.sub(werName, 1, 3) ~= "hw_" then f.werName = werName end
    end
    -- die Uebergabe (Schleife) zaehlt nur, was ab jetzt dazukommt; alte Eintraege bleiben, wie sie sind
    st.festBis = st.festBis or #st.fertig
    st.fertig[#st.fertig + 1] = f
    briefeWeg(st, v.id .. ":" .. (v.kapitel or 1))
    st.gesperrt[JP.sperrKey(v.id, v.kapitel)] = monat + W.wieder
    st.letzteUebergabe = monat
    st.naechstesAb = math.max(st.naechstesAb or 0, monat + (slot == "fest" and W.festSchiebt or W.taktNach))
    st[slot] = nil
    if slot == "reihe" then wartetAb(st) end
    post(farmId, "quittung", "hw_jp_ui_msg_uebergeben", JP.textKey(d, "f"))
    JP.leben("jp_fertig", farmId, { id = v.id, taufe = f.taufe, uids = f.uids })
    JP.melde(farmId)
end

local LIEFER_GRUND = { missing = "!hw_jp_ui_missing", role = "!hw_jp_ui_role", blocked = "!hw_jp_ui_blocked",
    busy = "!hw_jp_ui_busy" }

function JP.abholen(farmId, slot, userId)
    local st = JP.hof(farmId)
    local v = st[slot]
    local d = JP.defVon(v)
    if d == nil or v.zustand ~= "uebergabe" or not JP.laeuft() then return false, "!hw_jp_ui_weg_nicht" end
    if v.liefert then return false, "!hw_jp_ui_busy" end
    local hm = JP.maschinenDienst()
    local m = v.maschinen ~= nil and v.maschinen[v.wahl or 0] or nil
    if hm == nil or m == nil then return false, "!hw_jp_ui_missing" end
    local preis = 0
    if d.art == "kauf" then
        preis = JP.kaufPreis(d, v, m)
        if not zahle(farmId, preis) then return false, "!hw_jp_ui_geld" end
    end
    local deckel = v.bezahlt or 0
    if d.art == "kauf" then deckel = preis
    elseif d.art == "fest" then deckel = JP.festDeckel(m) end
    v.liefert, v.kaufBezahlt, v.userId = true, preis, userId
    -- was schon vorher auf dem Hof stand, gehoert nicht zur Lieferung
    local vorher = {}
    for _, uid in ipairs(maschinenUids(farmId, m.files)) do vorher[uid] = true end
    local function zurueck()
        if (v.kaufBezahlt or 0) > 0 then HW.money.bookRueck(farmId, v.kaufBezahlt, "jahr_zurueck") end
        v.liefert, v.kaufBezahlt = nil, nil
    end
    local gescheitert = false      -- fertig(false) kann schon waehrend des Aufrufs kommen
    local function fertig(ok, geliefert)
        -- der Platz ist inzwischen weg (Hof geloescht) oder schon erledigt: nichts tun
        if not v.liefert or JP.s.farms[farmId] ~= st or st[slot] ~= v then return end
        if ok then
            v.liefert = nil
            local uids = type(geliefert) == "table" and geliefert or nil
            if uids == nil then
                uids = {}
                for _, uid in ipairs(maschinenUids(farmId, m.files)) do
                    if not vorher[uid] then uids[#uids + 1] = uid end
                end
            end
            abschluss(farmId, slot, v, d, m, uids)
        else
            gescheitert = true
            zurueck()
            post(farmId, "info", "hw_jp_ui_msg_liefern_nicht")
            JP.melde(farmId)
        end
    end
    local ok, res, grund = pcall(hm.liefern, farmId, m, { deckel = deckel, monate = W.sperre }, fertig)
    if not ok or res ~= true then
        if not ok then warne("liefern", "Liefern", res) end
        if v.liefert then zurueck() end
        -- die Mod der Maschine gibt es nicht mehr: neu aussuchen, statt fuer immer zu warten
        local fehlt = false
        if grund == "missing" and g_storeManager ~= nil and g_storeManager.getItemByXMLFilename ~= nil then
            for _, datei in ipairs(m.files or {}) do
                if g_storeManager:getItemByXMLFilename(datei) == nil then fehlt = true end
            end
        end
        if fehlt then
            v.zustand, v.wahl, v.neuWahl = "wahl", nil, true
            JP.fuellen(farmId, v, d)
        end
        JP.melde(farmId)
        if fehlt then return false, "!hw_jp_ui_neu_waehlen" end
        return false, LIEFER_GRUND[grund] or "!hw_jp_ui_missing"
    end
    if gescheitert then return false, "!hw_jp_ui_missing" end
    return true, "!hw_jp_ui_ok_abholen"
end

-- ------------------------------------------------------------------ Taufname

-- Steuerzeichen und die Vorsatzzeichen der Texte raus, hoechstens nameMax Zeichen (Umlaute zaehlen als eins)
function JP.saeubern(text)
    local s = string.gsub(tostring(text or ""), "[%c|@~#%$%^!&]", "")
    s = string.gsub(s, "^%s+", "")
    local out, n = {}, 0
    for zeichen in string.gmatch(s, "[%z\1-\127\194-\244][\128-\191]*") do
        if n >= W.nameMax then break end
        out[#out + 1], n = zeichen, n + 1
    end
    return (string.gsub(table.concat(out), "%s+$", ""))
end

function JP.taufen(farmId, index, name)
    local f = JP.hof(farmId).fertig[index]
    if f == nil or not HW.isServer() then return false, "!hw_jp_ui_weg_nicht" end
    local s = JP.saeubern(name)
    f.taufe = s ~= "" and s or nil
    JP.melde(farmId)
    return true, "!hw_jp_ui_ok_name"
end

-- ------------------------------------------------------------------ Fund-Kopplung (4.4)

function JP.fundPause(farmId)
    local st = JP.s.farms[farmId]
    return st ~= nil and st.letzteUebergabe ~= nil and HW.month() - st.letzteUebergabe < W.fundPause
end

-- ------------------------------------------------------------------ Start, Speichern, Hof weg

function JP.onStart()
    JP.schmutzig, JP.uhr, JP.sofort, JP.gestartet = {}, 0, true, true
    JP.zeit, JP.pause, JP.spurGeprueft = 0, {}, {}
    JP.besonderesBei = nil
    JP.textAnbieten()
    JP.anbieten()
    local hl = JP.hofLeben()
    if hl ~= nil then hl.stand.maschinen = JP.maschinenStand end
    if not HW.isServer() then return end
    g_currentMission.hofJahr = { fundPause = JP.fundPause }
    JP.anmelden()
    if g_messageCenter ~= nil and MessageType ~= nil and MessageType.PERIOD_CHANGED ~= nil then
        g_messageCenter:subscribe(MessageType.PERIOD_CHANGED, JP.onPeriodChanged, JP)
    end
end

function JP.save(xml, key)
    setXMLString(xml, key .. "#daten", HW.codec.encode(JP.s))
end

-- ein kaputter Abschnitt darf den Spielstand nicht sperren
function JP.load(xml, key)
    local ok, data = pcall(function() return HW.codec.decode(getXMLString(xml, key .. "#daten")) end)
    if ok and type(data) == "table" and type(data.farms) == "table" then
        JP.s = data
    else
        HW.log("jahr", "Abschnitt jahr nicht lesbar, das Jahresprogramm faengt neu an")
        JP.s = { farms = {} }
    end
    for _, st in pairs(JP.s.farms) do
        for _, slot in ipairs(JP.SLOTS) do
            local v = st[slot]
            -- alter Spielstand: ein Zaun-Ziel gilt als erledigt, der Rest der Aufgabe bleibt
            for _, w in ipairs(v ~= nil and v.wege or {}) do
                for _, t in ipairs((w.z or {}).teile or {}) do
                    if t.art == "zaun" then t.art, t.stand, t.start = "erledigt", t.ziel, nil end
                end
            end
            -- eine halbe Lieferung entfernt Auftragsketten selbst; bezahltes Kaufgeld kommt zurueck
            if v ~= nil and v.liefert then
                if (v.kaufBezahlt or 0) > 0 then st.erstatten = (st.erstatten or 0) + v.kaufBezahlt end
                v.liefert, v.kaufBezahlt = nil, nil
            end
        end
    end
end

function JP.hofWeg(farmId)
    JP.s.farms[farmId], JP.client[farmId] = nil, nil
    if JP.pause ~= nil then JP.pause[farmId] = nil end
    if JP.schmutzig ~= nil then JP.schmutzig[farmId] = nil end
end

function JP.abbau()
    JP.gestartet = false
    JP.abmelden()
    local br = brett()
    if br ~= nil and type(br.fremd) == "table" then br.fremd.jahr = nil end
    if g_currentMission ~= nil then
        g_currentMission.hofJahr = nil
        local hl = g_currentMission.hofLeben
        if type(hl) == "table" and type(hl.stand) == "table" and hl.stand.maschinen == JP.maschinenStand then
            hl.stand.maschinen = nil
        end
    end
    JP.s = { farms = {} }
end

-- der Platz, auf dem etwas zu tun ist (wenn der Aufrufer keinen nennt)
local function offenerPlatz(farmId, slot, pruef)
    if slot == "reihe" or slot == "fest" then return slot end
    local st = JP.hof(farmId)
    for _, s in ipairs(JP.SLOTS) do
        if st[s] ~= nil and pruef(st[s]) then return s end
    end
    return "reihe"
end

-- Aktionen aus "Heute" und vom Besuch bei der Person (alles andere laeuft ueber die Karten).
-- taufen { index, name }   antwort { slot, frageId, wert }
function JP.aktion(farmId, name, args, connection)
    if not JP.laeuft() or not HW.vehicles.isRealFarm(farmId) then return false end
    args = args or {}
    if name == "taufen" then
        return (JP.taufen(farmId, tonumber(args[1]), args[2]))
    elseif name == "antwort" then
        local slot = offenerPlatz(farmId, args[1], function(v) return v.fragen ~= nil end)
        return (JP.antworten(farmId, slot, args[2], args[3]))
    end
    return false
end
