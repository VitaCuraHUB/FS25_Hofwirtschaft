-- FS25_Hofwirtschaft - Bank: Gruenderdarlehen mit Etappen. Ein neu gegruendeter Hof darf im Gruenderjahr
-- (BankGruender.lua) einmal eines der Pakete aus BankPakete.lua waehlen. Nur der Hofleiter, der Server entscheidet.
-- Das Darlehen ist ein Vertrag der Bank wie eine Finanzierung ohne Fahrzeug (st.fz, gr = 1): Raten, Pause,
-- Rueckstand, Mahnleiter und "zaehlt als Schuld" kommen von dort. Eine Strafe ist ein Vertrag mit einer Rate.
--   st.gruend.d = { paket, sp (Schwerpunkt oder "alle"), betrag, fz (Nummer des Vertrags), aktiv,
--                   stand = "offen" | "fertig" | "frei", sperre (keine Auszahlung mehr),
--                   u = Umsatz je aktivem Monat (hoechstens 12), q[quelle] = dasselbe je Quelle,
--                   pm[quelle] = laufender Monat, auftraege,
--                   et = Etappen, beim Waehlen aus dem Paket kopiert (spaetere Datenaenderungen wirken nicht auf
--                        laufende Vertraege), je mit s = "offen" | "nachfrist" | "ok" | "verfehlt" }
-- UNGETESTET im Spiel: alles hier, besonders das Zaehlen von Maschinen, Land, Tieren, Fabriken und Auftraegen.

local B = HWBank
local Q = HWBankBonitaet

local D = {}
B.darlehen = D

local MONATE = 12                      -- Umsatz: so viele aktive Monate
D.QUELLEN = { soldProducts = "produkte", missionIncome = "auftraege", harvestIncome = "ernte" }
-- Gewicht je Tier in Zehnteln ("Tierpunkte"); Stallart KLEIN = Schwein, Schaf oder Huhn
D.PUNKTE = { PIG = 10, SHEEP = 10, CHICKEN = 1 }

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

local function darlehenVon(st)
    return st ~= nil and st.gruend ~= nil and st.gruend.d or nil
end

local function vertrag(st, id)
    for i, f in ipairs(st.fz or {}) do
        if f.id == id and (f.gr or 0) == 1 then return f, i end
    end
    return nil
end

local function laeuft(d) return d ~= nil and d.stand == "offen" end
local function offen(e) return e.s == "offen" or e.s == "nachfrist" end
local function euro(x) return HW.preis(x, HW.index()) end

function D.paket(id)
    for _, p in ipairs(B.PAKETE) do
        if p.id == id then return p end
    end
    return nil
end

-- ------------------------------------------------------------------ Pruef-Funktionen (Kriterien)

local function besitzer(o)
    if type(o.getOwnerFarmId) == "function" then return o:getOwnerFarmId() end
    return o.ownerFarmId
end

local function gebaeude(farmId, fn)
    local system = g_currentMission.placeableSystem
    for _, o in pairs((system ~= nil and system.placeables) or {}) do
        if besitzer(o) == farmId then fn(o) end
    end
end

-- eigene Maschinen zum Verkehrswert; gemietete und geleaste zaehlen nicht. Liefert Summe und den finanzierten Teil.
function D.maschinen(farmId, st)
    local finanziert = {}
    for _, f in ipairs(st.fz or {}) do
        if (f.uid or "") ~= "" then finanziert[f.uid] = true end
    end
    local summe, davon = 0, 0
    for _, v in pairs(g_currentMission.vehicleSystem.vehicles) do
        if v.ownerFarmId == farmId and v.isDeleted ~= true and HW.vehicles.verwertbar(v)
            and (VehiclePropertyState == nil or v.propertyState == nil or v.propertyState == VehiclePropertyState.OWNED) then
            local wert = HW.vehicles.valueOf(v)
            summe = summe + wert
            local uid = HW.vehicles.identify(v)
            if uid ~= nil and finanziert[uid] then davon = davon + wert end
        end
    end
    return summe, davon
end

local function land(farmId)
    local ha, wert = 0, 0
    for _, l in pairs(g_farmlandManager:getFarmlands()) do
        if g_farmlandManager:getFarmlandOwner(l.id) == farmId then
            ha, wert = ha + (tonumber(l.areaInHa) or 0), wert + (tonumber(l.price) or 0)
        end
    end
    return ha, wert
end

local function tiere(farmId)
    local zahl, staelle = {}, {}
    gebaeude(farmId, function(o)
        if o.spec_husbandryAnimals == nil then return end
        local art = nil
        pcall(function() art = g_currentMission.animalSystem:getTypeByIndex(o:getAnimalTypeIndex()).name end)
        if art == nil then return end
        staelle[art] = (staelle[art] or 0) + 1
        zahl[art] = (zahl[art] or 0) + (o:getNumOfAnimals() or 0)
    end)
    return zahl, staelle
end

local function fabriken(farmId)
    local alle, inBetrieb = 0, 0
    gebaeude(farmId, function(o)
        local punkt = o.spec_productionPoint ~= nil and o.spec_productionPoint.productionPoint or nil
        if punkt == nil then return end
        alle = alle + 1
        if next(punkt.activeProductions or {}) ~= nil then inBetrieb = inBetrieb + 1 end
    end)
    return alle, inBetrieb
end

local function restschuld(farmId)
    local mgr = B.manager()
    return B.restschuld(farmId, mgr ~= nil and mgr.repository or nil) + B.finanz.restSumme(farmId)
end

local function summe(reihe)
    local s = 0
    for _, x in ipairs(reihe or {}) do s = s + x end
    return math.max(0, round(s))
end

-- id -> { geld = Betrag statt Zahl, hoechstens = der Wert darf nicht darueber liegen, wert(farmId, st, d, k) }
D.KRITERIEN = {
    maschinen = { geld = true, wert = function(farmId, st, _, k)
        local alle, finanziert = D.maschinen(farmId, st)
        return round(k.ohneFinanzierte and alle - finanziert or alle)
    end },
    hektar = { wert = function(farmId) return math.floor(land(farmId) * 10 + 0.5) / 10 end },
    tiere = { wert = function(farmId, _, _, k) return tiere(farmId)[k.art] or 0 end },
    tierpunkte = { wert = function(farmId)
        local zahl, punkte = tiere(farmId), 0
        for art, je in pairs(D.PUNKTE) do punkte = punkte + (zahl[art] or 0) * je end
        return math.floor(punkte / 10)
    end },
    staelle = { wert = function(farmId, _, _, k)
        local _, staelle = tiere(farmId)
        if k.art ~= "KLEIN" then return staelle[k.art] or 0 end
        local n = 0
        for art in pairs(D.PUNKTE) do n = n + (staelle[art] or 0) end
        return n
    end },
    umsatz = { geld = true, wert = function(_, _, d, k)
        if k.quelle == nil then return summe(d.u) end
        return summe((d.q or {})[k.quelle])
    end },
    auftraege = { wert = function(_, _, d) return d.auftraege or 0 end },
    fabriken = { wert = function(farmId) local _, an = fabriken(farmId) return an end },
    fabrikenBesitz = { wert = function(farmId) return (fabriken(farmId)) end },
    restschuld = { geld = true, hoechstens = true, wert = function(farmId) return round(restschuld(farmId)) end },
    eigenkapital = { geld = true, wert = function(farmId, st)
        local _, landWert = land(farmId)
        local bauten = 0
        gebaeude(farmId, function(o)
            if type(o.getSellPrice) == "function" then bauten = bauten + math.max(0, tonumber((o:getSellPrice())) or 0) end
        end)
        return round(B.kontostand(farmId) + B.festgeldSumme(st) + landWert + bauten + D.maschinen(farmId, st) - restschuld(farmId))
    end },
}

-- Liefert den Ist-Wert, ob das Kriterium erfuellt ist und wie weit es ist (Prozent). Fehler beim Lesen: nicht erfuellt.
function D.messen(farmId, st, d, k)
    local art = D.KRITERIEN[k.id]
    local wert = nil
    if art ~= nil then
        local ok, res = pcall(art.wert, farmId, st, d, k)
        if ok then wert = res else HW.warnOnce("grkrit:" .. tostring(k.id), "Gruenderziel nicht messbar: " .. tostring(res)) end
    else
        HW.warnOnce("grkrit:" .. tostring(k.id), "Gruenderziel: Kriterium unbekannt: " .. tostring(k.id))
    end
    if wert == nil then return 0, false, 0 end
    local soll = k.wert or 0
    if art.hoechstens then
        return wert, wert <= soll, wert <= soll and 100 or math.floor(soll * 100 / math.max(1, wert))
    end
    return wert, wert >= soll, math.floor(wert * 100 / math.max(1, soll))
end

-- alle Kriterien einer Etappe: erfuellt, schwaechster Stand in Prozent
local function etappeStand(farmId, st, d, e)
    local alle, tief = true, 100
    for _, k in ipairs(e.k) do
        local _, ok, prozent = D.messen(farmId, st, d, k)
        alle, tief = alle and ok, math.min(tief, prozent)
    end
    return alle, tief
end

-- S: Haken an BankCredits Einkommenszaehlung (BankHaken.lua)
function D.einnahme(farmId, betrag, statistik)
    local d = darlehenVon(B.farms[farmId])
    local quelle = D.QUELLEN[statistik]
    if not laeuft(d) or quelle == nil or type(betrag) ~= "number" or betrag <= 0 then return end
    d.pm[quelle] = (d.pm[quelle] or 0) + betrag
    if quelle == "auftraege" then d.auftraege = (d.auftraege or 0) + 1 end
end

-- ------------------------------------------------------------------ Waehlen

-- nil = darf waehlen, sonst der Textschluessel des Grunds
function D.hindernis(farmId, st, p)
    if (p.grAn or 0) < 1 or darlehenVon(st) ~= nil or B.gruender.rest(farmId, st, p) <= 0 then return "hw_bank_gr_nicht" end
    if B.akte.sperre(st) or (st.mahn ~= nil and (st.mahn.stufe or 0) > 0) then return "hw_bank_gr_sperre" end
    return nil
end

local function nein(connection, farmId, key)
    HW.notifyTo(connection, farmId, "hinweis", key)
    return false
end

local function neuerVertrag(st, name, betrag, zins100, rate, monate, pause, wer, werId)
    st.fz = st.fz or {}
    st.fzNr = (st.fzNr or 0) + 1
    local f = { id = st.fzNr, uid = "", name = name, xml = "", preis = 0, anzahlung = 0, betrag = betrag, rest = betrag,
        zins100 = zins100, rate = rate, monate = monate, start = HW.month(), gezahlt = 0, verpasst = 0, offen = 0,
        ausweg = 0, rueck = 0, rueckZins = 0, plan = 0, pause = pause, gespraech = 0, brauchte = 0, wer = wer, werId = werId }
    st.fz[#st.fz + 1] = f
    return f
end

-- die Etappen eines Pakets fuer diesen Schwerpunkt, als eigene Kopie mit Preisen von heute
local function kopie(def, sp)
    local out = {}
    for i, e in ipairs(def.etappen[sp] or {}) do
        local n = { nach = e.nach, frueh = e.frueh == true, s = "offen", k = {}, ok = {}, nein = {} }
        for j, k in ipairs(e.k) do
            local geld = D.KRITERIEN[k.id] ~= nil and D.KRITERIEN[k.id].geld
            n.k[j] = { id = k.id, art = k.art, quelle = k.quelle, ohneFinanzierte = k.ohneFinanzierte, wert = geld and euro(k.wert) or k.wert }
        end
        if e.ok ~= nil then n.ok = { auszahlung = e.ok.auszahlung, zins = e.ok.zins } end
        for j, x in ipairs(e.nein or {}) do
            n.nein[j] = { art = x.art, plus = x.plus, anteil = x.anteil, betrag = x.betrag ~= nil and euro(x.betrag) or nil }
        end
        if e.nachfrist ~= nil then n.nachfrist = { monate = e.nachfrist.monate, ab = e.nachfrist.ab } end
        out[i] = n
    end
    return out
end

local function zinsVon(def) return math.max(0, B.basisZins(B.manager()) + (def.zins or 0)) end

-- args = { paket = Kennung, schwerpunkt = Kennung (nur bei Paketen mit Wahl) }
function D.waehlen(farmId, args, connection)
    if not HW.isServer() then return false end
    if not HW.net.isFarmManager(connection, farmId) then return nein(connection, farmId, "hw_bankv_hk_nur_leiter") end
    local p = B.akte.p()
    local st = B.hof(farmId)
    local def, sp = D.paket(args.paket), "alle"
    if def ~= nil and def.schwerpunkte ~= nil then
        sp = nil
        for _, x in ipairs(def.schwerpunkte) do
            if x == args.schwerpunkt then sp = x end
        end
    end
    if def == nil or sp == nil then return nein(connection, farmId, "hw_bankv_hk_fehler") end
    local grund = D.hindernis(farmId, st, p)
    if grund ~= nil then return nein(connection, farmId, grund) end
    local wer, werId = HW.net.userOf(connection)
    if werId ~= "" and B.gruenderKonten["d:" .. werId] then return nein(connection, farmId, "hw_bank_gr_schon") end

    local betrag = euro(def.betrag)
    local sofort = round(betrag * (def.sofort or 100) / 100)
    local zins = zinsVon(def)
    local rate = Q.rate(sofort, zins, def.laufzeit)
    if HW.money.book(farmId, sofort, "bank_fz_auszahlung") == 0 then return nein(connection, farmId, "hw_bankv_hk_fehler") end
    local f = neuerVertrag(st, HW.menu.text("hw_bank_gr_name"), sofort, round(zins * 100), rate, def.laufzeit, def.pause or 0, wer, werId)
    f.gr = 1
    local d = { paket = def.id, sp = sp, betrag = betrag, fz = f.id, aktiv = 0, stand = "offen", sperre = false,
        u = {}, q = {}, pm = {}, auftraege = 0, et = kopie(def, sp) }
    if #d.et == 0 then d.stand = "fertig" end
    st.gruend.d = d
    if werId ~= "" then B.gruenderKonten["d:" .. werId] = true end
    HW.log(B.ID, string.format("Hof %d: Gruenderdarlehen %s / %s: %d (sofort %d), Zins %.2f, gewaehlt von '%s'",
        farmId, def.id, sp, betrag, sofort, zins, wer))
    pcall(B.akte.vertrag, farmId, st, false)
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_start", { key = "hw_bank_gr_paket_" .. def.id, { geld = betrag } }, { geld = sofort } })
    HW.notify(farmId, "hinweis", "hw_bank_gr_gezahlt", { geld = sofort })
    return true
end

-- ------------------------------------------------------------------ Schutz des Geldes

-- Darf der Vertrag noch nicht ganz zurueckgezahlt werden? (Ziel laeuft, noch keine 12 aktiven Monate)
function D.gebunden(farmId, st)
    local d = darlehenVon(st)
    return laeuft(d) and d.aktiv < MONATE
end

-- Solange eine Etappe laeuft, geht an andere Hoefe nur, was ueber der offenen Restschuld des Darlehens liegt
function D.darfUeberweisen(connection, betrag)
    local farmId = nil
    pcall(function()
        local userId = g_currentMission.userManager:getUserIdByConnection(connection)
        farmId = g_farmManager:getFarmByUserId(userId).farmId
    end)
    local st = farmId ~= nil and B.farms[farmId] or nil
    local d = darlehenVon(st)
    if not laeuft(d) then return true end
    local f = vertrag(st, d.fz)
    if f == nil then return true end
    betrag = tonumber(betrag)
    if betrag ~= nil and B.kontostand(farmId) - betrag >= f.rest then return true end
    HW.log(B.ID, string.format("Hof %d: Ueberweisung %s abgelehnt (Gruenderziel laeuft, Restschuld %d)", farmId, tostring(betrag), f.rest))
    HW.notifyTo(connection, farmId, "fenster", "hw_bank_gr_ueberweisen", { geld = f.rest })
    return false
end

-- Vertrag weg = zurueckgezahlt: keine Etappen mehr, keine Folgen, keine Auszahlung
function D.pruefeAbgeloest(farmId, st)
    local d = darlehenVon(st)
    if not laeuft(d) or vertrag(st, d.fz) ~= nil then return false end
    d.stand = "frei"
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_abgeloest" })
    HW.log(B.ID, string.format("Hof %d: Gruenderdarlehen zurueckgezahlt - keine Etappen mehr", farmId))
    return true
end

-- ------------------------------------------------------------------ Folgen

local function neueRate(f)
    f.rate = Q.rate(f.rest, f.zins100 / 100, math.max(1, f.monate - (f.gezahlt or 0)))
end

local function zinsAendern(f, punkte)
    f.zins100 = math.max(0, f.zins100 + round(punkte * 100))
    neueRate(f)
end

local function auszahlen(farmId, st, d, f, prozent)
    local betrag = math.min(round(d.betrag * prozent / 100), d.betrag - f.betrag)
    if betrag <= 0 or HW.money.book(farmId, betrag, "bank_fz_auszahlung") == 0 then return end
    f.betrag, f.rest = f.betrag + betrag, f.rest + betrag
    neueRate(f)
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_teil2", { geld = betrag }, { geld = f.rate } })
    HW.sammel(farmId, "hw_bank_gr_s_teil2", { geld = betrag })
    HW.log(B.ID, string.format("Hof %d: Gruenderdarlehen weiterer Teil %d ausgezahlt, Rate jetzt %d", farmId, betrag, f.rate))
end

local FOLGEN = {
    -- eine Rate, ohne Zins, als Kreditkosten gebucht (zinsOffen). Reicht das Konto nicht, wird sie Rueckstand
    strafe = function(farmId, st, _, _, x)
        local s = neuerVertrag(st, HW.menu.text("hw_bank_gr_strafe_name"), x.betrag, 0, x.betrag, 1, 0, "", "")
        s.plan, s.zinsOffen = 1, x.betrag
    end,
    zins = function(_, _, _, f, x) zinsAendern(f, x.plus) end,
    sperre = function(_, _, d) d.sperre = true end,
    -- Teil der Restschuld sofort faellig: Rueckstand, Einzug und Mahnleiter wie bei jeder Rate
    faellig = function(_, _, _, f, x)
        f.rueck = math.min(f.rest, (f.rueck or 0) + round(f.rest * x.anteil / 100))
    end,
    -- Teil der Restschuld wird abgebucht, auch ins Minus: dann greift die Verwertung des Verzugsverfahrens
    verwertung = function(farmId, _, _, f, x)
        B.verzug.bezahle(farmId, f, round(f.rest * x.anteil / 100))
        if f.rest > 0 then neueRate(f) end
    end,
}

local function folgeZelle(x)
    return { key = "hw_bank_gr_f_" .. x.art, x.betrag ~= nil and { geld = x.betrag } or tostring(x.plus or x.anteil or "") }
end

local function folgenZelle(liste)
    local zelle = { key = "hw_bank_gr_folgen_" .. math.max(1, math.min(3, #liste)) }
    for i = 1, math.min(3, #liste) do zelle[i] = folgeZelle(liste[i]) end
    return zelle
end

-- ------------------------------------------------------------------ Monatswechsel

local function anhaengen(reihe, wert)
    reihe[#reihe + 1] = round(wert)
    while #reihe > MONATE do table.remove(reihe, 1) end
end

local function frist(e)
    return e.nach + (e.s == "nachfrist" and e.nachfrist.monate or 0)
end

local function erfuellt(farmId, st, d, f, e)
    e.s = "ok"
    if e.ok.zins ~= nil then
        zinsAendern(f, e.ok.zins)
        B.post.brief(farmId, st, { key = "hw_bank_gr_post_ok", B.prozent(f.zins100 / 100), { geld = f.rate } })
        HW.notify(farmId, "fenster", "hw_bank_gr_ok", B.prozent(f.zins100 / 100))
    elseif #e.nein > 0 then
        B.post.brief(farmId, st, { key = "hw_bank_gr_post_erfuellt" })
        HW.notify(farmId, "fenster", "hw_bank_gr_erfuellt")
    end
    if e.ok.auszahlung ~= nil and not d.sperre then auszahlen(farmId, st, d, f, e.ok.auszahlung) end
end

local function etappe(farmId, st, d, f, e, aktiv)
    local alle, tief = etappeStand(farmId, st, d, e)
    local amStichtag = aktiv and d.aktiv >= frist(e)
    if alle and (amStichtag or (e.frueh and not B.akte.sperre(st))) then
        erfuellt(farmId, st, d, f, e)
    elseif amStichtag then
        if e.s == "offen" and e.nachfrist ~= nil and tief >= e.nachfrist.ab then
            e.s = "nachfrist"
            B.post.brief(farmId, st, { key = "hw_bank_gr_post_nachfrist", e.nachfrist.monate })
            HW.notify(farmId, "fenster", "hw_bank_gr_nachfrist", e.nachfrist.monate)
        else
            e.s = "verfehlt"
            for _, x in ipairs(e.nein) do
                if FOLGEN[x.art] ~= nil then FOLGEN[x.art](farmId, st, d, f, x) end
            end
            if #e.nein > 0 then
                B.post.brief(farmId, st, { key = "hw_bank_gr_post_verfehlt", folgenZelle(e.nein) })
                HW.notify(farmId, "fenster", "hw_bank_gr_verfehlt")
            end
        end
        HW.log(B.ID, string.format("Hof %d: Gruender-Etappe nach %d Monaten: %s (schwaechstes Kriterium %d %%)", farmId, e.nach, e.s, tief))
    elseif aktiv and #e.nein > 0 then
        -- Erinnerung bei halber Zeit und 6 Monate vor dem Ende
        local halb = d.aktiv >= math.floor(e.nach / 2) and not e.halb
        local kurz = d.aktiv >= frist(e) - 6 and not e.kurz
        if halb or kurz then
            if halb then e.halb = true end
            if kurz then e.kurz = true end
            local rest = frist(e) - d.aktiv
            B.post.brief(farmId, st, { key = "hw_bank_gr_post_erinnerung", rest })
            HW.sammel(farmId, "hw_bank_gr_s_erinnerung", rest)
        end
    end
end

-- S: je Monatswechsel, vor dem Raten-Einzug. aktiv = im abgelaufenen Monat war jemand vom Hof online.
function D.monat(farmId, st, monat, aktiv)
    local d = darlehenVon(st)
    if not laeuft(d) or D.pruefeAbgeloest(farmId, st) then return end
    local f = vertrag(st, d.fz)
    if aktiv then
        local b = st.bon or {}
        local roh = (B.akte.einnahmen(st))[monat - 1] or 0
        if b.tierZaehlt then roh = roh + ((b.tierVk or {})[monat - 1] or 0) - ((b.tier or {})[monat - 1] or 0) end
        d.aktiv = d.aktiv + 1
        anhaengen(d.u, roh)
        for _, quelle in pairs(D.QUELLEN) do
            d.q[quelle] = d.q[quelle] or {}
            anhaengen(d.q[quelle], d.pm[quelle] or 0)
        end
    end
    d.pm = {}
    local nochOffen = false
    for _, e in ipairs(d.et) do
        if offen(e) then etappe(farmId, st, d, f, e, aktiv) end
    end
    -- eine Etappe ohne Folgen haelt das Darlehen nicht offen
    for _, e in ipairs(d.et) do
        if offen(e) and #e.nein > 0 then nochOffen = true end
    end
    if not nochOffen then
        d.stand = "fertig"
        for _, e in ipairs(d.et) do
            if offen(e) then e.s = "verfehlt" end
        end
    end
end

-- ------------------------------------------------------------------ Laden

function D.lesen(text)
    local d = HW.codec.decode(text)
    if type(d) ~= "table" or type(d.paket) ~= "string" or type(d.stand) ~= "string" then return nil end
    d.u = type(d.u) == "table" and d.u or {}
    d.q = type(d.q) == "table" and d.q or {}
    d.pm = type(d.pm) == "table" and d.pm or {}
    d.aktiv = tonumber(d.aktiv) or 0
    local et = {}
    for _, e in ipairs(type(d.et) == "table" and d.et or {}) do
        e.k, e.ok, e.nein = e.k or {}, e.ok or {}, e.nein or {}
        et[#et + 1] = e
    end
    d.et = et
    return d
end

-- ------------------------------------------------------------------ Anzeige

local function zahl(k, x)
    if D.KRITERIEN[k.id] ~= nil and D.KRITERIEN[k.id].geld then return { geld = x } end
    return tostring(x)
end

local function kritName(k)
    local zusatz = k.art or k.quelle
    return k.id .. (zusatz ~= nil and ("_" .. zusatz) or "")
end

-- "nach 24 Monaten: 5 ha, Umsatz 120.000"
local function zielZelle(e, preise)
    local zelle = { key = "hw_bank_gr_liste_" .. #e.k, tostring(e.nach) }
    for _, k in ipairs(e.k) do
        local geld = D.KRITERIEN[k.id] ~= nil and D.KRITERIEN[k.id].geld
        zelle[#zelle + 1] = { key = "hw_bank_gr_s_" .. kritName(k), zahl(k, (geld and preise) and euro(k.wert) or k.wert) }
    end
    return zelle
end

local function angebot(def)
    local betrag = euro(def.betrag)
    local zins = zinsVon(def)
    local zeilen = {
        { text = "hw_bank_gr_z_sofort", w = { geld = round(betrag * (def.sofort or 100) / 100) } },
        { text = "hw_bank_gr_z_zins", w = B.prozent(zins) .. " %" },
        { text = "hw_bank_gr_z_pause", w = { geld = B.finanz.zinsMonat(betrag, zins) } },
        { text = "hw_bank_gr_z_rate", w = { geld = Q.rate(betrag, zins, def.laufzeit) } },
    }
    -- je Schwerpunkt die Etappen mit Folgen; die Frist und die Folge der ersten stehen oben in der Rueckfrage
    local nach, folge = nil, nil
    local sps = def.schwerpunkte or { "alle" }
    for _, sp in ipairs(sps) do
        for _, e in ipairs(def.etappen[sp] or {}) do
            if e.nein ~= nil and #e.nein > 0 then
                zeilen[#zeilen + 1] = { text = "hw_bank_gr_sp_" .. sp, w = zielZelle(e, true) }
                if folge == nil then
                    nach, folge = e.nach, {}
                    for i, x in ipairs(e.nein) do
                        folge[i] = { art = x.art, plus = x.plus, anteil = x.anteil, betrag = x.betrag ~= nil and euro(x.betrag) or nil }
                    end
                end
            end
        end
    end
    local titel = { key = "hw_bank_gr_paket_" .. def.id, { geld = betrag } }
    local aktion = { name = "gr_waehlen", titel = "hw_bank_gr_btn", args = { paket = def.id }, confirm = true, recht = "TRANSFER_MONEY" }
    if folge ~= nil then
        zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_sonst", w = folgenZelle(folge) }
        aktion.folge = { key = "hw_bank_gr_folge_ziel", titel, nach, folgenZelle(folge) }
    else
        aktion.folge = { key = "hw_bank_gr_folge_frei", titel }
    end
    if def.schwerpunkte ~= nil then
        local namen = {}
        for i, sp in ipairs(def.schwerpunkte) do namen[i] = "hw_bank_gr_sp_" .. sp end
        aktion.wahl = { { name = "schwerpunkt", titel = "hw_bank_gr_wahl_sp", werte = def.schwerpunkte, texte = namen } }
    end
    return { titel, nach ~= nil and { key = "hw_bank_gr_ziel_nach", nach } or "hw_bank_gr_ohne_ziel", "hw_bank_gr_text",
        eintrag = true, zeilen = zeilen, aktionen = { aktion } }
end

local function fortschritt(farmId, st, d)
    if d.stand == "frei" then return { { text = "hw_bank_gr_ende_frei" } } end
    local zeilen = {}
    for i, e in ipairs(d.et) do
        if #e.nein > 0 or e.ok.zins ~= nil then
            if not offen(e) then
                zeilen[#zeilen + 1] = { text = "hw_bank_gr_ende_" .. e.s }
            else
                zeilen[#zeilen + 1] = { text = e.s == "nachfrist" and "hw_bank_gr_z_nachfrist" or "hw_bank_gr_z_noch",
                    w = { key = "hw_bank_fin_monate", math.max(0, frist(e) - d.aktiv) } }
                for _, k in ipairs(e.k) do
                    local ist = D.messen(farmId, st, d, k)
                    zeilen[#zeilen + 1] = { text = "hw_bank_gr_k_" .. kritName(k),
                        w = { key = "hw_bank_gr_von", zahl(k, ist), zahl(k, k.wert) } }
                    if k.id == "maschinen" and not k.ohneFinanzierte then
                        local _, finanziert = D.maschinen(farmId, st)
                        if finanziert > 0 then zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_finanziert", w = { geld = round(finanziert) } } end
                    end
                end
                if #e.nein > 0 then zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_sonst", w = folgenZelle(e.nein) } end
            end
        elseif e.ok.auszahlung ~= nil and offen(e) and not d.sperre then
            zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_teil2", w = { geld = round(d.betrag * e.ok.auszahlung / 100) } }
        end
    end
    return zeilen
end

-- Abschnitt "Gruenderdarlehen" im Reiter "Bank und Vertraege". Ohne Recht und ohne Darlehen: leer (erscheint nicht).
function D.zeilen(farmId)
    local st = B.farms[farmId]
    if st == nil or st.gruend == nil or B.manager() == nil then return {} end
    local d = darlehenVon(st)
    if d ~= nil then return fortschritt(farmId, st, d) end
    local p = B.akte.p()
    if D.hindernis(farmId, st, p) ~= nil then return {} end
    local rows = { { text = "hw_bank_gr_waehlbar", w = { key = "hw_bank_fin_monate", B.gruender.rest(farmId, st, p) } } }
    for _, def in ipairs(B.PAKETE) do rows[#rows + 1] = angebot(def) end
    return rows
end
