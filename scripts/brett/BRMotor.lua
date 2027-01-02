-- FS25_Hofwirtschaft - Dorfbrett: Motor (nur Server). Monatslauf, Annehmen, Zaehlen, Zahlen, Speichern.
-- Gezaehlt wird erst ab "Mach ich", und ein Stand faellt nie. Gezahlt wird am Monatswechsel genau einmal.
-- Im Spiel geprueft (Dedicated Server).

local BR = HW.brett
local W = BR.WERTE

local REVIERE = { "feld", "tiere", "beide" }
BR.REVIERE = REVIERE

-- Zettel anderer Module (z. B. das Jahresprogramm). Anbieter unter BR.fremd.<name>:
--   liste(farmId) -> { z, ... }   immer dieselben Tabellen, der Motor schreibt die Staende hinein
--   fertig(farmId, z)             alle Teile voll (z.fertig ist schon gesetzt)
--   geaendert(farmId, z)          ein Stand hat sich geaendert
-- z = { id, fremd = <name>, an = true, sofort = true, teile = {...} }. Speichern macht der Anbieter.
-- Fremde Zettel zaehlen hinter den Dorfzetteln mit; Dank, Deckel, Plaetze und Chronik beruehren sie nicht.
BR.fremd = {}
-- zuletzt gemeldete Staende je fremdem Zettel (nur zur Laufzeit)
local gemeldet = setmetatable({}, { __mode = "k" })

-- ------------------------------------------------------------------ Zustand

function BR.hof(farmId)
    local st = BR.s.farms[farmId]
    if st == nil then
        st = {}
        BR.s.farms[farmId] = st
    end
    st.zettel = st.zettel or {}
    st.chronik = st.chronik or {}
    st.zahlungen = st.zahlungen or {}
    st.verlauf = st.verlauf or {}
    st.klasse = st.klasse or {}
    st.erzeugt = st.erzeugt or {}
    st.gemacht = st.gemacht or {}
    st.gekauft = st.gekauft or {}
    st.tiere = st.tiere or {}
    st.oft = st.oft or {}
    st.gemaeht = st.gemaeht or {}
    st.patenwald = st.patenwald or {}
    st.zaunMax = st.zaunMax or {}
    return st
end

function BR.hoefe()
    local out = {}
    for _, farm in pairs((g_farmManager or {}).farms or {}) do
        local id = farm.farmId
        if HW.vehicles.isRealFarm(id) then out[#out + 1] = id end
    end
    table.sort(out)
    return out
end

function BR.laeuft()
    return HW.isServer() and HW.state() == "normal" and HW.isModuleOn("brett") and HW.settings.isOn("Z1")
end

local function umsatz(farmId)
    return tonumber(HW.facts.get("umsatz12", farmId, 0)) or 0
end

-- Summe der Dankeschoen der letzten 12 Spielmonate
function BR.jahresSumme(st, monat)
    local n = 0
    for m, euro in pairs(st.zahlungen) do
        if m > monat - 12 and m <= monat then n = n + euro end
    end
    return n
end

-- angenommen und noch nicht bezahlt: das Geld ist schon zugesagt
local function zugesagt(st)
    local n = 0
    for _, z in ipairs(st.zettel) do
        if z.an and not z.ohneGeld and not z.bezahlt and not z.gescheitert then n = n + z.wert end
    end
    return n
end

local function summeBei(farmId)
    local st = BR.hof(farmId)
    return BR.jahresSumme(st, HW.month()) + zugesagt(st), BR.deckel(umsatz(farmId))
end

-- schon genug vorgenommen? offene Zusagen plus dieser Zettel ueber der Grenze
function BR.genug(farmId, z)
    return zugesagt(BR.hof(farmId)) + (z.wert or 0) > W.offenEuro * BR.faktor(umsatz(farmId))
end

-- wie viele normale Zettel der Hof in diesem Monat annehmen darf
function BR.plaetze(farmId)
    local summe, deckel = summeBei(farmId)
    if summe >= W.bremse * deckel then return W.plaetzeBremse end
    return W.plaetze
end

function BR.kasseLeer(farmId)
    local summe, deckel = summeBei(farmId)
    return summe >= deckel
end

local function angenommenImMonat(st, monat)
    local n = 0
    for _, a in ipairs(st.angenommen or {}) do if a == monat then n = n + 1 end end
    return n
end

local function offen(st)
    local n = 0
    for _, z in ipairs(st.zettel) do if z.an and not z.bes and not z.fertig then n = n + 1 end end
    return n
end

function BR.nochFrei(farmId)
    local st = BR.hof(farmId)
    local frei = math.min(BR.plaetze(farmId) - angenommenImMonat(st, HW.month()), W.offenHoechstens - offen(st))
    return math.max(0, frei)
end

function BR.zettel(farmId, id)
    for i, z in ipairs(BR.hof(farmId).zettel) do
        if z.id == id then return z, i end
    end
    return nil
end

-- ------------------------------------------------------------------ Meldungen

local function post(farmId, art, key, ...)
    if HW.heute ~= nil and HW.heute.post ~= nil then
        HW.heute.post(farmId, { text = key, args = { ... }, art = art })
    end
end

-- Fuer ServerRules (ohne Abhaengigkeit): solange das Brett laeuft, gibt es keine neuen Monatsziele
function BR.flagge()
    if g_currentMission == nil or not HW.isServer() then return end
    g_currentMission.hofBrettAktiv = BR.laeuft() and true or nil
end

-- ServerRules hakt den Einfuehrungsschritt "Zettel geschafft" ab
local function geschafft(farmId)
    local fn = g_currentMission.hofZettelGeschafft
    if type(fn) ~= "function" then return end
    local ok, err = pcall(fn, farmId)
    if not ok then HW.warnOnce("brett:geschafft", "hofZettelGeschafft: " .. tostring(err)) end
end

-- mit ServerRules steht das Dankeschoen in der einen Monatsmeldung (hofMenu.monat): dann nur in die Post
local function artDank()
    return type(g_currentMission.hofZettelGeschafft) == "function" and "info" or "quittung"
end

-- Absender als Zelle: Name eines Nachbarn oder Dorfrolle (uebersetzt am Spieler-PC)
function BR.absender(z)
    if z.name ~= nil then return z.name end
    if z.person ~= nil then return "hw_brett_p_wer_" .. z.person end
    return "hw_brett_wer_" .. z.wer
end

-- Kennung der Texte: z.satz waehlt eine Fassung derselben Zettelart (Patenwald, Christbaum)
function BR.textKid(z) return z.satz or z.kid end
function BR.titel(z) return "hw_brett_" .. BR.textKid(z) .. "_t" end

-- ------------------------------------------------------------------ Aufhaengen

local function bild(farmId)
    local st = BR.hof(farmId)
    local monat = HW.month()
    local zuletzt = {}
    for ware, m in pairs(st.erzeugt) do
        if monat - m <= 3 then zuletzt[ware] = true end
    end
    local hb = BR.hofbild(farmId, zuletzt, st.gemacht)
    for ware in pairs(hb.erzeugbar) do st.erzeugt[ware] = monat end
    return hb
end

local function neuerZettel(farmId, k, teile, monat, f, namen)
    local z = { id = k.kid .. "-" .. monat, kid = k.kid, revier = k.revier, wer = k.wer, monat = monat,
        teile = teile, bes = k.bes == true or nil, zuschuss = k.zuschuss == true or nil }
    z.satz = teile.satz
    teile.satz = nil
    if k.zuschuss then
        z.wert, z.min = math.floor(W.zuschussMax * f + 0.5), k.min
    elseif k.bes then
        z.wert, z.min = BR.besWert(farmId, monat, f)
    else
        z.wert, z.min = BR.wert(k.min, f), k.min
    end
    if k.wer == "nachbar" and #namen > 0 then z.name = namen[BR.streu("nachbar", farmId, monat) % #namen + 1] end
    for _, t in ipairs(teile) do t.stand = 0 end
    return z
end

local function offenerBesonderer(st)
    for _, z in ipairs(st.zettel) do if z.bes then return true end end
    return false
end

-- neue Zettel fuer den laufenden Monat (genau einmal je Hof und Monat)
function BR.haengen(farmId)
    local st = BR.hof(farmId)
    local monat = HW.month()
    if st.gehaengt == monat or not HW.settings.isOn("Z2") then return false end
    if st.anwesend == nil or monat - st.anwesend > W.anwesendMonate then return false end
    local hb = bild(farmId)
    st.leer = not BR.hatBetrieb(hb)
    if st.leer then return false end
    st.gehaengt = monat
    local f = BR.faktor(umsatz(farmId))
    local namen = BR.nachbarn()
    local ctx = { farmId = farmId, monat = monat, kal = HW.monthOfYear(monat), f = f, hb = hb,
        verlauf = st.verlauf, klasse = st.klasse, belegt = {} }
    local function belege(teile)
        for _, t in ipairs(teile) do
            if t.art == "liefer" then ctx.belegt[t.ware] = true end
            -- dasselbe Futter und dieselben Baeume nicht auf zwei gemeinsamen Zetteln zaehlen
            if t.art == "trog" then ctx.belegt.TROG = true end
            if t.art == "faellen" then ctx.belegt.BAUM = true end
            if t.art == "ort" then for _, w in ipairs(t.waren or {}) do ctx.belegt[w] = true end end
        end
    end
    for _, z in ipairs(st.zettel) do
        if not z.fertig and not z.gescheitert then belege(z.teile) end
    end
    local klassen = {}
    ctx.oft = st.oft
    -- "stehen noch alle?" wird nur gefragt, wenn beim Aushaengen wirklich alle stehen
    ctx.patenwald = #st.patenwald
    for _, p in ipairs(st.patenwald) do
        if not BR.baumSteht(p[1], p[2]) then ctx.patenwald = 0 break end
    end
    ctx.gemaeht = st.gemaeht
    local wahl = BR.dreiZettel(ctx, belege)
    local schon = {}        -- bekannte Gesichter: jede Person hoechstens ein Gast-Zettel je Monat
    for _, revier in ipairs(REVIERE) do
        local w = wahl[revier]
        if w ~= nil then
            st.zettel[#st.zettel + 1] = neuerZettel(farmId, w.kat, w.teile, monat, f, namen)
            BR.gesichtAn(farmId, st.zettel[#st.zettel], schon)
            BR.merkeAushang(st, w.kat.kid, monat)
            klassen[revier] = w.kat.klasse
        end
    end
    st.klasse = klassen
    if st.letzterBes == nil then st.letzterBes = monat - 1 end
    if not offenerBesonderer(st) and not BR.klein(umsatz(farmId)) and BR.besonderesJetzt(farmId, monat, st.letzterBes) then
        ctx.besonders = true
        local wert, minuten = BR.besWert(farmId, monat, f)
        ctx.min = minuten
        ctx.euro = wert * 1.2      -- Warenwert: etwas mehr als das Dankeschoen
        local k, teile = BR.waehle(ctx, nil)
        if k ~= nil then
            st.zettel[#st.zettel + 1] = neuerZettel(farmId, k, teile, monat, f, namen)
            BR.gesichtAn(farmId, st.zettel[#st.zettel], schon)
            BR.merkeAushang(st, k.kid, monat)
            st.letzterBes = monat
        end
    end
    post(farmId, "info", "hw_brett_msg_neu", "hw_brett_thema_" .. HW.monthOfYear(monat))
    BR.melde(farmId)
    return true
end

-- ------------------------------------------------------------------ Stand

function BR.fortschritt(z)
    local n = 0
    for _, t in ipairs(z.teile) do n = n + math.min(1, (t.stand or 0) / math.max(0.001, t.ziel)) end
    return n / math.max(1, #z.teile)
end

-- erfuellt? (Bedingungen zum Monatsende prueft der Monatslauf)
local function alleDa(z)
    for _, t in ipairs(z.teile) do
        if (t.stand or 0) < t.ziel then return false end
    end
    return true
end

-- Zettel, deren Ergebnis erst am Monatswechsel feststeht
function BR.amMonatsende(z)
    if z.sofort then return false end
    for _, t in ipairs(z.teile) do
        if t.art == "trog" and not t.darfLeer and z.kid ~= "T07" and not z.bes then return true end
        if t.art == "gesund" or t.art == "zaun" or t.art == "stehen" or t.steht then return true end
    end
    return false
end

local function rufe(farmId, z, was)
    local a = BR.fremd[z.fremd]
    if a == nil or type(a[was]) ~= "function" then return end
    local ok, err = pcall(a[was], farmId, z)
    if not ok then HW.warnOnce("brett:fremd:" .. tostring(z.fremd) .. ":" .. was, "Zettel " .. tostring(z.fremd) .. ", " .. was
        .. ": " .. tostring(err)) end
end

-- fremde Zettel: keine Post, keine Gutschrift, keine Halbzeit; nur der Anbieter erfaehrt davon
local function geprueftFremd(farmId, z)
    local stand, null = {}, {}
    for i, t in ipairs(z.teile) do stand[i], null[i] = tostring(t.stand or 0), "0" end
    local jetzt = table.concat(stand, "|")
    local war = gemeldet[z] or table.concat(null, "|")
    gemeldet[z] = jetzt
    local voll = #z.teile > 0 and alleDa(z) and not BR.amMonatsende(z)
    if voll then z.fertig = true end
    if jetzt ~= war then rufe(farmId, z, "geaendert") end
    if voll then rufe(farmId, z, "fertig") end
end

-- nach jeder Aenderung eines Stands
local function geprueft(farmId, z)
    if not z.an or z.fertig or z.gescheitert then return end
    if z.fremd ~= nil then return geprueftFremd(farmId, z) end
    BR.schmutzig[farmId] = true
    if not BR.amMonatsende(z) and alleDa(z) then
        z.fertig = true
        geschafft(farmId)
        if z.zuschuss then
            z.zahltAb = HW.month() + W.haltenMonate
            post(farmId, "quittung", "hw_brett_msg_gekauft", BR.titel(z))
        else
            post(farmId, "quittung", "hw_brett_msg_fertig", BR.titel(z))
        end
        BR.melde(farmId)
    elseif not z.halb and BR.fortschritt(z) >= 0.5 and not alleDa(z) then
        z.halb = true
        post(farmId, "quittung", "hw_brett_msg_halb", BR.titel(z))
    end
end
BR.geprueft = geprueft

local function plus(t, menge)
    if menge <= 0 then return end
    t.stand = math.min(t.ziel, (t.stand or 0) + menge)
end

local function laeuftNoch(z)
    return type(z) == "table" and type(z.teile) == "table" and z.an and not z.fertig and not z.gescheitert
end

-- die laufenden Zettel aller Anbieter, in fester Reihenfolge der Namen
local function fremde(farmId)
    local namen, out = {}, {}
    for name in pairs(BR.fremd) do namen[#namen + 1] = name end
    table.sort(namen)
    for _, name in ipairs(namen) do
        local a = BR.fremd[name]
        if type(a) == "table" and type(a.liste) == "function" then
            local ok, liste = pcall(a.liste, farmId)
            if ok then
                for _, z in ipairs(liste or {}) do
                    if laeuftNoch(z) then
                        z.fremd = z.fremd or name
                        out[#out + 1] = z
                    end
                end
            else
                HW.warnOnce("brett:fremd:" .. name, "Zettel " .. name .. ", liste: " .. tostring(liste))
            end
        end
    end
    return out
end

-- laufende (angenommene, nicht fertige) Zettel eines Hofs: erst das Dorf, dann die anderen Anbieter
local function laufende(farmId)
    local st = BR.s.farms[farmId]
    local out = {}
    for _, z in ipairs(st ~= nil and st.zettel or {}) do
        if z.an and not z.fertig and not z.gescheitert then out[#out + 1] = z end
    end
    for _, z in ipairs(fremde(farmId)) do out[#out + 1] = z end
    return out
end
BR.laufende = laufende

-- ------------------------------------------------------------------ Liefern

-- selbst zugekaufte Ware zaehlt nicht: liefert die eigene Menge
local function eigenerAnteil(st, ware, liter)
    local k = st.gekauft[ware]
    if k == nil then return liter end
    if HW.month() - k.monat > 3 then
        st.gekauft[ware] = nil
        return liter
    end
    local weg = math.min(k.l, liter)
    k.l = k.l - weg
    if k.l <= 0 then st.gekauft[ware] = nil end
    return liter - weg
end

-- S: Ware an einer Verkaufsstelle. istAuftrag = gehoert zu einer Bestellung (zaehlt dann nicht)
function BR.verkauft(farmId, stationId, ware, liter, istAuftrag)
    if not BR.laeuft() or not HW.vehicles.isRealFarm(farmId) or ware == nil or (liter or 0) <= 0 then return 0 end
    local st = BR.hof(farmId)
    local rest = eigenerAnteil(st, ware, liter)
    if istAuftrag then return 0 end
    local gezaehlt = 0
    for _, z in ipairs(laufende(farmId)) do
        for _, t in ipairs(z.teile) do
            if rest > 0 and t.art == "liefer" and t.ware == ware and t.station == stationId then
                local n = math.min(rest, t.ziel - (t.stand or 0))
                if n > 0 then
                    plus(t, n)
                    rest, gezaehlt = rest - n, gezaehlt + n
                    geprueft(farmId, z)
                end
            end
        end
    end
    return gezaehlt
end

-- S: Paletten und Bigbags aus dem Laden
function BR.zugekauft(farmId, ware, liter)
    if ware == nil or (liter or 0) <= 0 or not HW.vehicles.isRealFarm(farmId) then return end
    local st = BR.hof(farmId)
    local k = st.gekauft[ware] or { l = 0 }
    k.l, k.monat = k.l + liter, HW.month()
    st.gekauft[ware] = k
end

-- S: Tierkauf (betrag > 0) oder -verkauf (< 0)
function BR.tierGeld(farmId, betrag)
    if not HW.isServer() or not HW.vehicles.isRealFarm(farmId) or betrag == 0 then return end
    local st = BR.hof(farmId)
    local monat = HW.month()
    st.tiere[monat] = (st.tiere[monat] or 0) + betrag
    local alle = {}
    for _, z in ipairs(st.zettel) do alle[#alle + 1] = z end
    for _, z in ipairs(fremde(farmId)) do alle[#alle + 1] = z end
    for _, z in ipairs(alle) do
        if z.an and not z.gescheitert then
            for _, t in ipairs(z.teile) do
                if t.art == "kauf" and not z.fertig then
                    local netto = BR.tierNetto(st, z)
                    if netto > (t.stand or 0) then t.stand = math.min(t.ziel, netto) end
                    geprueft(farmId, z)
                end
            end
        end
    end
end

local function tierSumme(st, seit)
    local n = 0
    for m, euro in pairs(st.tiere) do
        if m >= seit - W.verkaufZurueck then n = n + euro end
    end
    return n
end

-- Kaeufe ab dem Annehmen; Verkaeufe auch der drei Monate davor ziehen ab.
-- z.vorher = was beim Annehmen an Kaeufen schon da war
function BR.tierNetto(st, z)
    return math.max(0, tierSumme(st, z.seit) - (z.vorher or 0))
end

-- S: Jungtiere im Stall geboren
function BR.geboren(farmId, zahl)
    for _, z in ipairs(laufende(farmId)) do
        for _, t in ipairs(z.teile) do
            if t.art == "jung" then
                plus(t, zahl)
                geprueft(farmId, z)
            end
        end
    end
end

-- S: ein eigener Betrieb hat liter einer Ware hergestellt
function BR.hergestellt(farmId, ware, liter)
    if ware == nil or (liter or 0) <= 0 or not HW.vehicles.isRealFarm(farmId) then return end
    local st = BR.hof(farmId)
    st.erzeugt[ware], st.gemacht[ware] = HW.month(), true
    for _, z in ipairs(laufende(farmId)) do
        for _, t in ipairs(z.teile) do
            if t.art == "herstellen" and t.ware == ware then
                t.gemessen = (t.gemessen or 0) + liter
                if t.gemessen > (t.stand or 0) then t.stand = math.min(t.ziel, t.gemessen) end
                geprueft(farmId, z)
            end
        end
    end
end

-- ------------------------------------------------------------------ Messen im Takt (nur bei laufenden Zetteln)

local function fahrzeuge(farmId)
    local out = {}
    local sys = g_currentMission.vehicleSystem
    for _, v in pairs(sys ~= nil and sys.vehicles or {}) do
        if v.ownerFarmId == farmId and not HW.vehicles.istPalette(v) then out[#out + 1] = v end
    end
    return out
end

local function tankStand(v)
    if v.getConsumerFillUnitIndex == nil or v.getFillUnitFillLevel == nil or FillType == nil then return nil end
    for _, art in ipairs({ FillType.DIESEL or false, FillType.METHANE or false }) do
        if art then
            local i = v:getConsumerFillUnitIndex(art)
            if i ~= nil then return v:getFillUnitFillLevel(i) end
        end
    end
    return nil
end

local function werkstatt(farmId)
    BR.letzte[farmId] = BR.letzte[farmId] or {}
    local alt = BR.letzte[farmId]
    local tank, rep, lack = 0, 0, 0
    local gesehen = {}
    for _, v in ipairs(fahrzeuge(farmId)) do
        local uid = BR.uid(v)
        local jetzt = { s = v.getDamageAmount ~= nil and v:getDamageAmount() or 0,
            l = v.getWearTotalAmount ~= nil and v:getWearTotalAmount() or 0, t = tankStand(v) }
        local war = alt[uid]
        if war ~= nil then
            if war.s >= W.schadenAb and jetzt.s < 0.02 then rep = rep + 1 end
            if war.l >= W.schadenAb and jetzt.l < 0.02 then lack = lack + 1 end
            if war.t ~= nil and jetzt.t ~= nil and jetzt.t > war.t + 0.5 then tank = tank + jetzt.t - war.t end
        end
        gesehen[uid] = jetzt
    end
    BR.letzte[farmId] = gesehen
    return tank, rep, lack
end

local function staelle(farmId)
    local out = {}
    for _, p in ipairs(BR.placeables(farmId)) do
        local s = BR.stall(p)
        if s ~= nil then out[#out + 1] = s end
    end
    return out
end

local function futter(s)
    local p = s.obj
    if p.getTotalFood ~= nil then return p:getTotalFood() or 0 end
    return 0
end

function BR.messenHof(farmId)
    local zettel = laufende(farmId)
    if #zettel == 0 then
        BR.letzte[farmId], BR.troege[farmId] = nil, nil
        BR.stellen[farmId], BR.halt[farmId] = nil, nil
        return
    end
    local brauchtW, brauchtT, brauchtH = false, false, false
    for _, z in ipairs(zettel) do
        for _, t in ipairs(z.teile) do
            if t.art == "tank" or t.art == "rep" or t.art == "lack" then brauchtW = true end
            if t.art == "trog" then brauchtT = true end
            if t.art == "herstellen" then brauchtH = true end
        end
    end
    -- ohne passenden Zettel keinen alten Stand aufheben: beim naechsten Annehmen wird neu gemessen
    if not brauchtW then BR.letzte[farmId] = nil end
    if not brauchtT then BR.troege[farmId] = nil end
    local tank, rep, lack = 0, 0, 0
    if brauchtW then tank, rep, lack = werkstatt(farmId) end
    local dazu, leer = 0, false
    if brauchtT then
        local alt = BR.troege[farmId] or {}
        local neu = {}
        for _, s in ipairs(staelle(farmId)) do
            local l = futter(s)
            if alt[s.id] ~= nil then
                if l > alt[s.id] + 0.5 then dazu = dazu + l - alt[s.id] end
                if alt[s.id] > 0 and l <= 0 and s.tiere > 0 then leer = true end
            end
            neu[s.id] = l
        end
        BR.troege[farmId] = neu
    end
    local bestand = nil
    if brauchtH then bestand = BR.lagerBestand(farmId) end         -- nicht das ganze Hofbild: das laeuft alle 5 s
    local zaun = nil
    for _, z in ipairs(zettel) do
        for _, t in ipairs(z.teile) do
            if t.art == "tank" then plus(t, tank)
            elseif t.art == "rep" then plus(t, rep)
            elseif t.art == "lack" then plus(t, lack)
            elseif t.art == "trog" then
                plus(t, dazu)
                if leer and not t.darfLeer and z.fremd == nil then
                    z.gescheitert = true
                    BR.schmutzig[farmId] = true
                    post(farmId, "info", "hw_brett_msg_leer", BR.titel(z))
                end
            elseif t.art == "zaun" then
                if zaun == nil then zaun = BR.zaunHof(farmId) or 0 end
                -- Monatsbedingung: hier darf der Stand auch wieder fallen. Fremde Zettel zaehlen nur aufwaerts
                local neu = math.max(0, math.min(t.ziel, math.floor(zaun - (t.start or 0))))
                if z.fremd ~= nil then neu = math.max(t.stand or 0, neu) end
                t.stand = neu
            elseif t.art == "bestand" then
                local jetzt, ballen = BR.vorrat(farmId, t.waren)
                local mehr = jetzt - (t.start or 0)
                -- ohne selbst gepresst zu haben, sind neue Ballen gekauft
                if not t.gepresst then mehr = mehr - math.max(0, ballen - (t.startBallen or 0)) end
                mehr = math.min(mehr, (t.mahd or 0) * W.heuJeHa)    -- nur aus eigener Mahd
                if mehr > (t.stand or 0) then t.stand = math.min(t.ziel, math.floor(mehr)) end
            elseif t.art == "herstellen" and bestand ~= nil then
                -- Rueckfall ohne Messung am Betrieb: mehr auf Lager als beim Annehmen
                local mehr = (bestand[t.ware] or 0) - (t.start or 0)
                if mehr > (t.stand or 0) then t.stand = math.min(t.ziel, mehr) end
            end
        end
        geprueft(farmId, z)
    end
    BR.orte(farmId, zettel)
end

-- ------------------------------------------------------------------ Annehmen und Abgeben

-- Tierzahl je Stall beim Annehmen, fuer Zettel, die eine Herde pflegen
-- T04: die kranken Herden, T03: alle
function BR.herde(farmId, z)
    local gesund, trog = false, false
    for _, t in ipairs(z.teile) do
        if t.art == "gesund" then gesund = true end
        if t.art == "trog" and not t.darfLeer and BR.amMonatsende(z) then trog = true end
    end
    if not gesund and not trog then return nil end
    local out = {}
    for _, s in ipairs(staelle(farmId)) do
        if s.tiere > 0 and (trog or s.gesund < W.gesundZiel) then out[s.id] = s.tiere end
    end
    return out
end

-- Ist eine gemerkte Herde noch da? T04: nicht deutlich kleiner, sonst: nicht leer
local function herdeDa(farmId, z)
    if z.herde == nil then return true end
    local jetzt = {}
    for _, s in ipairs(staelle(farmId)) do jetzt[s.id] = s.tiere end
    local anteil = 0
    for _, t in ipairs(z.teile) do
        if t.art == "gesund" then anteil = W.herdeBleibt end
    end
    for id, vorher in pairs(z.herde) do
        local n = jetzt[id] or 0
        if n <= 0 or n < vorher * anteil then return false end
    end
    return true
end

-- was die Staelle jetzt noch fassen, plus ein Monatsverbrauch; nil, wenn das Spiel es nicht sagt
function BR.trogPlatz(farmId)
    local platz, da = 0, false
    for _, s in ipairs(staelle(farmId)) do
        local p, spec = s.obj, s.obj.spec_husbandryFood
        local fasst = p.getFoodCapacity ~= nil and p:getFoodCapacity() or spec ~= nil and spec.capacity or nil
        if s.tiere > 0 and type(fasst) == "number" and fasst > 0 then
            platz, da = platz + math.max(0, fasst - futter(s)) + s.verbrauch, true
        end
    end
    if not da then return nil end
    return math.max(100, math.floor(platz / 100) * 100)
end

local function startwerte(farmId, z)
    z.seit = HW.month()
    -- ein neuer Patenwald beginnt mit der ersten Pflanzung im Fruehjahr
    if z.kid == "F21" and z.satz == nil then BR.hof(farmId).patenwald = {} end
    z.vorher, z.herde = nil, BR.herde(farmId, z)
    for _, t in ipairs(z.teile) do
        if t.art == "kauf" then z.vorher = math.max(0, tierSumme(BR.hof(farmId), z.seit)) end
        t.stand, t.gemessen = t.art == "erledigt" and t.ziel or 0, nil
        if t.art == "trog" then t.ziel = math.min(t.ziel, BR.trogPlatz(farmId) or t.ziel) end
        t.je, t.orte, t.mahd, t.gepresst, t.lag = nil, nil, nil, nil, nil
        if t.art == "zaun" then t.start = BR.zaunStart(farmId) end
        if t.art == "bestand" then t.start, t.startBallen = BR.vorrat(farmId, t.waren) end
        if t.art == "ort" and t.was == "stamm" then t.lag = BR.liegendeStaemme(t.x, t.z, W.ortRadius) end
        if t.art == "ort" and t.was == "ballen" then t.lag = BR.liegendeBallen(t.x, t.z, W.ortRadius) end
        if t.art == "herstellen" then t.start = BR.lagerBestand(farmId)[t.ware] or 0 end
    end
    -- Ausgangsstand fuer Tank, Schaeden und Troege sofort festhalten
    for _, t in ipairs(z.teile) do
        if (t.art == "tank" or t.art == "rep" or t.art == "lack") and BR.letzte[farmId] == nil then werkstatt(farmId) end
        if t.art == "trog" then
            BR.troege[farmId] = BR.troege[farmId] or {}
            for _, s in ipairs(staelle(farmId)) do
                if BR.troege[farmId][s.id] == nil then BR.troege[farmId][s.id] = futter(s) end
            end
        end
    end
end

-- S: Messung eines fremden Zettels beginnen (auch fuer die naechste Etappe). Alle Staende werden 0.
-- Ob der Anbieter z schon in seiner Liste hat oder erst danach aufnimmt, ist gleich. false = Brett ruht
function BR.starten(farmId, z)
    if not BR.laeuft() or type(z) ~= "table" or type(z.teile) ~= "table" then return false end
    z.an = false            -- noch nicht mitzaehlen, waehrend der alte Stand abgerechnet wird
    BR.messenHof(farmId)
    startwerte(farmId, z)
    z.an, z.fertig, z.gescheitert = true, nil, nil
    gemeldet[z] = nil
    HW.flaeche.scan()
    return true
end

-- Liefert true oder false und den Grund
function BR.annehmen(farmId, id)
    if not BR.laeuft() then return false, "aus" end
    local z = BR.zettel(farmId, id)
    if z == nil or z.an then return false, "weg" end
    local st = BR.hof(farmId)
    local monat = HW.month()
    if not BR.kasseLeer(farmId) and BR.genug(farmId, z) then return false, "genug" end
    if not z.bes then
        if BR.nochFrei(farmId) <= 0 then return false, "voll" end
        st.angenommen = st.angenommen or {}
        local neu = { monat }
        for _, m in ipairs(st.angenommen) do if m == monat then neu[#neu + 1] = m end end
        st.angenommen = neu
    end
    BR.messenHof(farmId)      -- erst zaehlen, was bis jetzt lief
    local ohneGeld = BR.kasseLeer(farmId) or nil     -- vor z.an: der Zettel zaehlt sich nicht selbst
    z.an, z.angenommenIm = true, monat
    z.ohneGeld = ohneGeld
    -- Monatsbedingungen enden am naechsten Wechsel, alles andere am Ende des Folgemonats des Aushangs
    z.bis = BR.amMonatsende(z) and monat or (z.monat + 1)
    startwerte(farmId, z)
    HW.flaeche.scan()
    BR.melde(farmId)
    return true
end

function BR.abgeben(farmId, id)
    if not BR.laeuft() then return false, "aus" end
    local z, i = BR.zettel(farmId, id)
    if z == nil or not z.an or z.fertig then return false, "weg" end
    local st = BR.hof(farmId)
    local monat = HW.month()
    local nichts = BR.fortschritt(z) <= 0 and not z.gescheitert
    if nichts then
        if not z.bes and z.angenommenIm == monat then
            for k, m in ipairs(st.angenommen or {}) do
                if m == monat then table.remove(st.angenommen, k) break end
            end
        end
        if z.monat == monat then
            z.an, z.angenommenIm, z.bis, z.seit, z.ohneGeld, z.vorher, z.herde = nil, nil, nil, nil, nil, nil, nil
        else
            table.remove(st.zettel, i)
        end
    else
        table.remove(st.zettel, i)      -- schon etwas geschafft: der Platz bleibt belegt
    end
    BR.melde(farmId)
    return true
end

-- S: Klick eines Spielers. Der Hof kommt aus der Verbindung (HW.net), hier nur noch die Mitgliedschaft.
function BR.aktion(farmId, name, args, connection)
    if not HW.vehicles.isRealFarm(farmId) then return false end
    if connection ~= nil and not (type(connection.getIsServer) == "function" and connection:getIsServer()) then
        local von = nil
        local map = g_currentMission.connectionsToPlayer
        local spieler = map ~= nil and map[connection] or nil
        if spieler ~= nil then von = spieler.farmId end
        if von ~= farmId then
            HW.log("brett", "Klick abgelehnt: Spieler von Hof " .. tostring(von) .. " fuer Hof " .. tostring(farmId))
            return false
        end
    end
    local id = type(args) == "table" and args[1] or nil
    if type(id) ~= "string" then return false end
    if name == "annehmen" then
        local ok = BR.annehmen(farmId, id)
        local z = ok and BR.zettel(farmId, id) or nil
        if z ~= nil then
            local wer = HW.net.userOf(connection)
            z.macher = wer ~= "" and wer or nil
            BR.melde(farmId)
        end
        return ok
    end
    if name == "abgeben" then return (BR.abgeben(farmId, id)) end
    return false
end

-- ------------------------------------------------------------------ Monatswechsel

local function pruefeEnde(farmId, z)
    if z.kid == "T04" or BR.amMonatsende(z) then
        local ok = herdeDa(farmId, z)
        for _, t in ipairs(z.teile) do
            if t.art == "gesund" then
                for _, s in ipairs(staelle(farmId)) do
                    if s.tiere > 0 and s.gesund < W.gesundZiel then ok = false end
                end
                t.stand = ok and 1 or 0
            elseif t.art == "trog" then
                if (t.stand or 0) < t.ziel then ok = false end
                if not t.darfLeer then
                    for _, s in ipairs(staelle(farmId)) do
                        if s.tiere > 0 and futter(s) <= 0 then ok = false end
                    end
                end
            elseif t.art == "zaun" then
                t.stand = math.max(0, math.min(t.ziel, math.floor((BR.zaunHof(farmId) or 0) - (t.start or 0))))
                if t.stand < t.ziel then ok = false end
            elseif t.art == "stehen" then
                local n = 0
                for _, p in ipairs(BR.hof(farmId).patenwald) do
                    if BR.baumSteht(p[1], p[2]) then n = n + 1 end
                end
                t.stand = math.min(t.ziel, n)
                if t.stand < t.ziel then ok = false end
            elseif t.steht then
                -- Zwischenfrucht: am Monatswechsel muss sie noch auf dem Feld stehen
                local n = 0
                for _, f in ipairs(BR.felder(farmId)) do
                    if f.zwischen and t.je ~= nil and t.je[tostring(f.land)] ~= nil then n = n + math.min(t.je[tostring(f.land)], f.ha) end
                end
                if n + 0.001 < t.ziel then ok = false end
            elseif (t.stand or 0) < t.ziel then ok = false end
        end
        if ok then
            z.fertig = true
            geschafft(farmId)
        end
    end
end

-- Geld oder Chronik fuer einen erfuellten Zettel. true = abgeschlossen
local function abschliessen(farmId, st, z, monat)
    if z.bezahlt then return true end
    local euro = z.ohneGeld and 0 or z.wert
    if z.zuschuss and not z.ohneGeld then
        local netto = BR.tierNetto(st, z)
        if netto < z.teile[1].ziel then
            post(farmId, "info", "hw_brett_msg_tiereweg", BR.titel(z))
            return true
        end
        euro = math.floor(math.min(z.wert, W.zuschussAnteil * netto) + 0.5)
    end
    z.bezahlt = true      -- erst merken, dann buchen: auch bei einem Absturz dazwischen nie doppelt
    if euro > 0 then
        local gebucht = HW.money.book(farmId, euro, "brett_dank")
        if gebucht == nil or gebucht == 0 then
            z.bezahlt = nil
            return false
        end
        st.zahlungen[monat] = (st.zahlungen[monat] or 0) + euro
        post(farmId, artDank(), "hw_brett_msg_danke", BR.absender(z), { geld = euro })
    else
        post(farmId, artDank(), "hw_brett_msg_chronik", BR.absender(z))
    end
    table.insert(st.chronik, 1, { monat = monat, kid = BR.textKid(z), wert = euro, wer = z.wer, name = z.name,
        person = z.person })
    while #st.chronik > W.chronikHoechstens do table.remove(st.chronik) end
    local ok, err = pcall(BR.dorfGutschrift, z)
    if not ok then HW.warnOnce("brett:dorf", "Dorfprojekt: " .. tostring(err)) end
    return true
end

function BR.monatHof(farmId)
    local st = BR.hof(farmId)
    local monat = HW.month()
    local bleibt = {}
    BR.messenHof(farmId)
    for _, z in ipairs(st.zettel) do
        local behalten = true
        if z.an and not z.gescheitert then
            if not z.fertig and monat > z.angenommenIm then pruefeEnde(farmId, z) end
            if z.fertig then
                if not (z.zuschuss and z.zahltAb ~= nil and monat < z.zahltAb) then
                    behalten = not abschliessen(farmId, st, z, monat)
                end
            elseif monat > (z.bis or z.monat) then
                behalten = false
                post(farmId, "info", "hw_brett_msg_abgehaengt", BR.absender(z))
            end
        elseif z.gescheitert then
            if monat > z.angenommenIm then
                behalten = false
                post(farmId, "info", "hw_brett_msg_abgehaengt", BR.absender(z))
            end
        elseif monat > z.monat then
            behalten = false      -- nicht angenommen: verschwindet still
        end
        if behalten then bleibt[#bleibt + 1] = z end
    end
    st.zettel = bleibt
    for m in pairs(st.zahlungen) do if m <= monat - 12 then st.zahlungen[m] = nil end end
    for m in pairs(st.tiere) do if m < monat - 12 then st.tiere[m] = nil end end
    for land, m in pairs(st.gemaeht) do if m < monat - 12 then st.gemaeht[land] = nil end end
    for m in pairs(st.zaunMax) do if m <= monat - 12 then st.zaunMax[m] = nil end end
end

BR.leerSeit = {}            -- Hof -> g_time, seit wann dort nichts ist (nicht gespeichert)

-- S: Monatslauf und Aufhaengen nachholen. Darf beliebig oft aufgerufen werden.
function BR.pruefen()
    if not BR.laeuft() then return end
    local monat = HW.month()
    if monat <= 0 then return end
    for _, farmId in ipairs(BR.hoefe()) do
        local st = BR.hof(farmId)
        if st.monat ~= nil and monat > st.monat then
            st.monat = monat
            BR.monatHof(farmId)
            BR.haengen(farmId)
            BR.melde(farmId)
        else
            st.monat = monat
            -- ein Hof ohne Feld, Stall und Betrieb: nicht alle fuenf Sekunden das ganze Hofbild rechnen, einmal je Minute reicht
            local jetzt = g_time or 0
            local seit = BR.leerSeit[farmId]
            if not (st.leer and seit ~= nil and jetzt >= seit and jetzt - seit < 60000) then
                BR.haengen(farmId)
                BR.leerSeit[farmId] = st.leer and jetzt or nil
            end
        end
    end
end

-- wer ist gerade da?
function BR.anwesende()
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

local function anwesenheit()
    for farmId in pairs(BR.anwesende()) do
        if HW.vehicles.isRealFarm(farmId) then BR.hof(farmId).anwesend = HW.month() end
    end
end

function BR.tick()
    BR.flagge()
    if not BR.laeuft() then return end
    anwesenheit()
    for _, farmId in ipairs(BR.hoefe()) do BR.zaunMerken(farmId) end
    BR.pruefen()
    local ok, err = pcall(BR.dorfTick)
    if not ok then HW.warnOnce("brett:dorf", "Dorfprojekt: " .. tostring(err)) end
    for _, farmId in ipairs(BR.hoefe()) do
        BR.messenHof(farmId)
        if BR.schmutzig[farmId] then BR.melde(farmId) end
    end
    HW.flaeche.scan()
end

function BR.update(dt)
    if not BR.gestartet or not HW.isServer() then return end
    if next(BR.warten) ~= nil then
        local ok, err = pcall(BR.pruefeBaeume, dt)
        if not ok then HW.warnOnce("brett:baum", "Dorfbrett, Baeume: " .. tostring(err)) end
    end
    BR.haltUhr = BR.haltUhr + dt
    if BR.haltUhr >= 1000 then
        if next(BR.stellen) ~= nil then
            local ok, err = pcall(BR.haltPruefen, BR.haltUhr)
            if not ok then HW.warnOnce("brett:halt", "Dorfbrett, Halt: " .. tostring(err)) end
        end
        BR.haltUhr = 0
    end
    BR.uhr = (BR.uhr or 0) + dt
    if BR.sofort or BR.uhr >= W.takt then
        BR.uhr, BR.sofort = 0, false
        local ok, err = pcall(BR.tick)
        if not ok then HW.warnOnce("brett:tick", "Dorfbrett: " .. tostring(err)) end
    end
end

-- Abgleich: einmal je Minute, dazu sofort nach Klicks und Meilensteinen
function BR.minute()
    if not BR.gestartet then return end
    for _, farmId in ipairs(BR.hoefe()) do BR.melde(farmId) end
end

-- eigenes Abo: der Lauf selbst passiert im naechsten Takt, nachdem alle anderen ihren Wechsel hatten
function BR.onPeriodChanged()
    BR.sofort = true
end

-- ------------------------------------------------------------------ Haken


function BR.haken()
    if BR.gehakt or HW.hooks == nil then return end
    BR.gehakt = true
    if SellingStation ~= nil and SellingStation.sellFillType ~= nil then
        HW.hooks.wrap(SellingStation, "sellFillType", "brett", function(orig, station, farmId, liters, fillTypeIndex, ...)
            local auftrag = false
            pcall(function()
                local fn = g_currentMission.hofBuchLiefert
                if fn ~= nil then auftrag = fn(farmId, fillTypeIndex, station) == true end
            end)
            local r1, r2, r3 = orig(station, farmId, liters, fillTypeIndex, ...)
            pcall(function()
                BR.verkauft(farmId, BR.stationId(station), BR.warenName(fillTypeIndex), liters, auftrag)
            end)
            return r1, r2, r3
        end, { label = "SellingStation.sellFillType (Dorfbrett)", lean = true })
    end
    if Farm ~= nil and Farm.changeBalance ~= nil and MoneyType ~= nil then
        HW.hooks.wrap(Farm, "changeBalance", "brett", function(orig, farm, amount, moneyType, ...)
            local r1, r2 = orig(farm, amount, moneyType, ...)
            pcall(function()
                if moneyType ~= nil and (moneyType == MoneyType.NEW_ANIMALS_COST or moneyType == MoneyType.SOLD_ANIMALS) then
                    BR.tierGeld(farm.farmId, -amount)
                end
            end)
            return r1, r2
        end, { label = "Farm.changeBalance (Dorfbrett)", lean = true })
    end
    if FarmManager ~= nil and FarmManager.updateFarmStats ~= nil then
        HW.hooks.wrap(FarmManager, "updateFarmStats", "brett", function(orig, self, farmId, name, value, ...)
            local r1 = orig(self, farmId, name, value, ...)
            pcall(function()
                if type(name) == "string" and string.sub(name, 1, 5) == "breed" and (value or 0) > 0 then
                    BR.geboren(farmId, value)
                elseif name == "baleCount" and (value or 0) > 0 then
                    BR.ballen(farmId, "ballen", value)
                elseif name == "wrappedBales" and (value or 0) > 0 then
                    BR.ballen(farmId, "wickel", value)
                end
            end)
            return r1
        end, { label = "FarmManager.updateFarmStats (Dorfbrett)", lean = true })
    end
    -- M5 (vermutet): Ausstoss = Zuwachs im Lager des Betriebs waehrend updateProduction. Der Rumpf der
    -- Spielfunktion liegt nicht im Quelltext vor. Rueckfall: Lagerbestand (siehe messenHof).
    if ProductionPoint ~= nil and ProductionPoint.updateProduction ~= nil then
        HW.hooks.wrap(ProductionPoint, "updateProduction", "brett", function(orig, pp, ...)
            local vorher = nil
            pcall(function()
                if pp.storage == nil then return end
                vorher = {}
                for _, line in ipairs(pp.activeProductions or {}) do
                    for _, o in ipairs(line.outputs or {}) do vorher[o.type] = pp.storage:getFillLevel(o.type) or 0 end
                end
            end)
            local r1 = orig(pp, ...)
            if vorher ~= nil then
                pcall(function()
                    local farmId = pp.getOwnerFarmId ~= nil and pp:getOwnerFarmId() or pp.ownerFarmId
                    for index, l in pairs(vorher) do
                        local mehr = (pp.storage:getFillLevel(index) or 0) - l
                        if mehr > 0 then BR.hergestellt(farmId, BR.warenName(index), mehr) end
                    end
                end)
            end
            return r1
        end, { label = "ProductionPoint.updateProduction (Dorfbrett)", lean = true })
    end
    if HW.vehicles.onZukauf ~= nil then
        HW.vehicles.onZukauf(function(farmId, preis, liste)
            pcall(function()
                for _, v in ipairs(liste or {}) do
                    if v.spec_fillUnit ~= nil then
                        for _, u in pairs(v.spec_fillUnit.fillUnits or {}) do
                            BR.zugekauft(farmId, BR.warenName(u.fillType), u.fillLevel)
                        end
                    end
                end
            end)
        end)
    end
end

function BR.onStart()
    BR.letzte, BR.troege, BR.schmutzig = {}, {}, {}
    BR.pressZeit, BR.gefallen = {}, {}
    BR.warten, BR.stellen, BR.halt, BR.haltUhr = {}, {}, {}, 0
    BR.gestartet = true
    BR.anbieten()
    if not HW.isServer() then return end
    BR.haken()
    BR.arbeitHaken()
    -- sofort, noch bevor ServerRules das erste Mal nach den Hoefen sieht
    BR.flagge()
    if g_messageCenter ~= nil and MessageType ~= nil and MessageType.PERIOD_CHANGED ~= nil then
        g_messageCenter:subscribe(MessageType.PERIOD_CHANGED, BR.onPeriodChanged, BR)
    end
    BR.sofort = true
end

BR.letzte, BR.troege, BR.schmutzig = {}, {}, {}
BR.pressZeit, BR.gefallen = {}, {}

-- ------------------------------------------------------------------ Speichern

function BR.save(xml, key)
    setXMLString(xml, key .. "#daten", HW.codec.encode(BR.s))
end

-- ein kaputter Abschnitt darf den Spielstand nicht sperren: dann faengt das Brett neu an
function BR.load(xml, key)
    local ok, data = pcall(function() return HW.codec.decode(getXMLString(xml, key .. "#daten")) end)
    if ok and type(data) == "table" and type(data.farms) == "table" then
        BR.s = data
    else
        HW.log("brett", "Abschnitt brett nicht lesbar, das Dorfbrett faengt neu an")
        BR.s = { farms = {} }
    end
    -- Zaun-Zettel gibt es nicht mehr; angenommene bleiben, wie sie sind (sie zahlen Geld)
    for _, st in pairs(BR.s.farms) do
        for i = #(st.zettel or {}), 1, -1 do
            local z = st.zettel[i]
            if not z.an and (z.kid == "T12" or z.kid == "BT4") then table.remove(st.zettel, i) end
        end
    end
end
