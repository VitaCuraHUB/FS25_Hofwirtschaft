-- FS25_Hofwirtschaft - Bank: Startpakete messen - Besitz, Einnahmen, "allein". Nur Server.
-- Besitz: es zaehlt der kleinste Monatsendwert der letzten Monate (B.GRUENDER_REGELN.messMonate), damit kurz vorher
-- Gekauftes nicht reicht. Einnahmen: eigene Zaehlung je aktivem Monat ueber die Statistik der Buchung; Tierhandel nur
-- als Gewinn, Zukauf von Paletten und Ballen wird abgezogen.
--   d.q[quelle] = Werte je aktivem Monat (hoechstens 12), d.pm[quelle] = laufender Monat,
--   d.m[ziel] = Monatsendwerte des Besitzes, d.leute = je aktivem Monat die Kennungen der Spieler ("a,b"),
--   st.gruend.kauf[fahrzeug] = bezahlter Preis, st.gruend.geschenk[fahrzeug] = geschenkt (zaehlt nicht)
-- Spieltests: Pruefbefehle 137 bis 175, 495 bis 622, 649 bis 659 und 701 bis 710 (Dedicated Server und Bild); mit echtem zweiten PC noch offen.

local B = HWBank

local D = {}
B.darlehen = D

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

local function darlehenVon(st)
    return st ~= nil and st.gruend ~= nil and st.gruend.d or nil
end

local function anhaengen(reihe, wert, laenge)
    reihe[#reihe + 1] = wert
    while #reihe > laenge do table.remove(reihe, 1) end
end

-- ------------------------------------------------------------------ Maschinen

-- S: bezahlter Preis eines Kaufs (Haken des Kerns), nur fuer neu gegruendete Hoefe
function D.gekauft(farmId, vehicle, preis)
    local st = B.farms[farmId]
    if st == nil or st.gruend == nil or type(preis) ~= "number" or preis <= 0 then return end
    local uid = HW.vehicles.identify(vehicle)
    if uid == nil then return end
    st.gruend.kauf = st.gruend.kauf or {}
    st.gruend.kauf[tostring(uid)] = round(preis)
    D.mutKauf(farmId, vehicle, uid)
end

-- gekauft und noch da: ohne Miete, Leasing und Leihgeraete
local function eigen(farmId, v)
    return v.ownerFarmId == farmId and v.isDeleted ~= true and HW.vehicles.verwertbar(v)
        and (VehiclePropertyState == nil or v.propertyState == nil or v.propertyState == VehiclePropertyState.OWNED)
end

-- so viel Prozent vom bezahlten Preis zaehlt eine selbst gekaufte Maschine mindestens, egal wie alt sie wird: sonst stuende
-- das Ziel am ersten Tag auf "geschafft" und waere nach einem Jahr nur durch das Altern verfehlt
local MINDESTENS = 85

-- fuer wie viel man einkaufen muss, damit das Ziel sicher bleibt
function D.einkauf(ziel) return math.ceil((tonumber(ziel) or 0) * 100 / MINDESTENS / 1000) * 1000 end

-- Verkaufswert der eigenen Maschinen, je hoechstens der bezahlte Preis, finanzierte nur abzueglich Restschuld.
-- Liefert die Summe und die davon abgezogene Restschuld.
function D.maschinen(farmId, st)
    local schuld = {}
    for _, f in ipairs(st.fz or {}) do
        if (f.uid or "") ~= "" then schuld[f.uid] = (schuld[f.uid] or 0) + (f.rest or 0) end
    end
    local kauf = st.gruend ~= nil and st.gruend.kauf or {}
    local geschenk = st.gruend ~= nil and st.gruend.geschenk or {}
    local summe, abzug = 0, 0
    for _, v in pairs(g_currentMission.vehicleSystem.vehicles) do
        if eigen(farmId, v) and geschenk[tostring(HW.vehicles.identify(v))] ~= true then
            local wert = HW.vehicles.valueOf(v)
            local uid = HW.vehicles.identify(v)
            local gekauft = uid ~= nil and kauf[tostring(uid)] or nil
            local bezahlt = gekauft or tonumber(v.price)
            if bezahlt ~= nil and bezahlt > 0 then wert = math.min(wert, bezahlt) end
            if gekauft ~= nil then wert = math.max(wert, gekauft * MINDESTENS / 100) end
            local weg = math.min(wert, uid ~= nil and schuld[uid] or 0)
            summe, abzug = summe + wert - weg, abzug + weg
        end
    end
    return summe, abzug
end

-- ------------------------------------------------------------------ Land, Tiere, Fabriken

local function besitzer(o)
    if type(o.getOwnerFarmId) == "function" then return o:getOwnerFarmId() end
    return o.ownerFarmId
end

function D.gebaeude(farmId, fn)
    local system = g_currentMission.placeableSystem
    for _, o in pairs((system ~= nil and system.placeables) or {}) do
        if besitzer(o) == farmId then fn(o) end
    end
end

-- gepachtete Flaechen eines Hofs (FieldLeasing setzt den Hof als Eigentuemer, sie zaehlen trotzdem nicht)
function D.pachtland(farmId)
    local out = {}
    if BtrGame ~= nil then
        pcall(function()
            for _, v in ipairs(BtrGame.pachtVertraege(farmId)) do out[v.farmlandId] = true end
        end)
    end
    return out
end

local function land(farmId)
    local ha, pacht = 0, D.pachtland(farmId)
    for _, l in pairs(g_farmlandManager:getFarmlands()) do
        if g_farmlandManager:getFarmlandOwner(l.id) == farmId and not pacht[l.id] then ha = ha + (tonumber(l.areaInHa) or 0) end
    end
    return ha
end

-- Tiere eines Stalls, die zaehlen: ab dem Mindestalter der Art, ohne die ausgenommene Rasse (Ziegen sind
-- im Spiel eine Sorte der Schafe)
local function zaehlende(o, art, k)
    local mindest, ohne = k.alter ~= nil and k.alter[art] or nil, k.ohne
    if mindest == nil and ohne == nil then return o:getNumOfAnimals() or 0 end
    local ok, zahl = pcall(function()
        local n = 0
        for _, c in pairs(o:getClusters()) do
            local passt = mindest == nil or (tonumber(c.age) or 0) >= mindest
            if passt and ohne ~= nil then
                local sorte = g_currentMission.animalSystem:getSubTypeByIndex(c.subTypeIndex).name
                passt = string.find(sorte, ohne, 1, true) == nil
            end
            if passt then n = n + (tonumber(c.numAnimals) or (c.getNumAnimals ~= nil and c:getNumAnimals()) or 0) end
        end
        return n
    end)
    if ok then return zahl end
    HW.warnOnce("grtiere", "Startpaket: Alter und Rasse der Tiere nicht lesbar, alle zaehlen: " .. tostring(zahl))
    return o:getNumOfAnimals() or 0
end

-- Tiere je Art (nach den Regeln des Ziels k) und Staelle je Art (ab dem Mindestpreis)
local function tiere(farmId, k)
    local zahl, staelle = {}, {}
    D.gebaeude(farmId, function(o)
        if o.spec_husbandryAnimals == nil then return end
        local art = nil
        pcall(function() art = g_currentMission.animalSystem:getTypeByIndex(o:getAnimalTypeIndex()).name end)
        if art == nil then return end
        local preis = tonumber(o.price)
        if k.mindestpreis == nil or preis == nil or preis >= k.mindestpreis then staelle[art] = (staelle[art] or 0) + 1 end
        zahl[art] = (zahl[art] or 0) + zaehlende(o, art, k)
    end)
    return zahl, staelle
end

local function summeArten(zahlen, arten)
    local s = 0
    for _, art in ipairs(arten or {}) do s = s + (zahlen[art] or 0) end
    return s
end

-- nur Anzeige: Tiere der Zielarten, die nur noch zu jung sind (die ausgenommene Rasse zaehlt nie)
function D.zuJung(farmId, k)
    if k.id ~= "tiere" or k.alter == nil then return 0 end
    local ok, n = pcall(function()
        local alle = summeArten((tiere(farmId, { ohne = k.ohne })), k.tier)
        return math.max(0, alle - summeArten((tiere(farmId, k)), k.tier))
    end)
    return ok and n or 0
end

local function fabriken(farmId)
    local alle = 0
    D.gebaeude(farmId, function(o)
        if o.spec_productionPoint ~= nil and o.spec_productionPoint.productionPoint ~= nil then alle = alle + 1 end
    end)
    return alle
end

-- ------------------------------------------------------------------ Einnahmen

-- Statistik der Buchung -> Quelle. tierkauf und zukauf sind Abzuege.
D.QUELLEN = { harvestIncome = "ernte", soldMilk = "milch", soldProducts = "produkte",
    soldWood = "holz", soldBales = "ballen", incomeBga = "bga", missionIncome = "auftraege", soldAnimals = "tiere" }
D.ABZUEGE = { newAnimalsCost = "tierkauf", purchasePallets = "zukauf", purchaseBales = "zukauf" }
local ZAEHLT = { "ernte", "milch", "produkte", "holz", "ballen", "bga", "auftraege" }
local ALLE = { "ernte", "milch", "produkte", "holz", "ballen", "bga", "auftraege", "tiere", "tierkauf", "zukauf", "auftragszahl",
    "lohnfabrik", "wolle" }
-- zaehlt zu den Einnahmen insgesamt, aber nicht zu diesem Ziel: Geld aus Lohnfabriken der Karte, Wolle
local OHNE_IM_ZIEL = { auftraege = "lohnfabrik", produkte = "wolle" }
-- bekannt und bewusst NICHT gezaehlt: Darlehen, Ueberweisungen, Zuschuesse, Rechnungen, Verkauf von Sachen
local OHNE = { other = true, soldVehicles = true, soldBuildings = true, soldLand = true, fieldSelling = true,
    fieldPurchase = true, soldHandTools = true, propertyIncome = true, invoiceIncome = true, schemePayout = true,
    grantReceived = true, loan = true, loanInterest = true, transferMoney = true, constructionCost = true,
    newVehiclesCost = true }

local function plus(d, quelle, betrag)
    d.pm[quelle] = (d.pm[quelle] or 0) + betrag
end

local function laufend(farmId)
    local d = darlehenVon(B.farms[farmId])
    if d ~= nil and d.stand == "offen" then return d end
    return nil
end

-- S: jede Gutschrift (Haken an BankCredits Einkommenszaehlung, BankHaken.lua)
function D.einnahme(farmId, betrag, statistik)
    -- im Insolvenzverfahren zaehlt jede Einnahme (nur nicht das Geld der Bank)
    local x = darlehenVon(B.farms[farmId])
    if x ~= nil and x.stand == "insolvent" and type(betrag) == "number" and betrag > 0 then
        if statistik ~= "loan" and not (HW.money.ownStats or {})[statistik]
            and string.sub(tostring(statistik), 1, 4) ~= "bank" then
            x.ins.ein = x.ins.ein + round(betrag)
        end
        return
    end
    local d = laufend(farmId)
    if d == nil or type(betrag) ~= "number" or betrag <= 0 then return end
    local quelle = D.QUELLEN[statistik]
    if quelle ~= nil then
        plus(d, quelle, betrag)
        if quelle == "auftraege" then plus(d, "auftragszahl", 1) end
    elseif statistik ~= nil and not OHNE[statistik] and not (HW.money.ownStats or {})[statistik]
        and string.sub(statistik, 1, 4) ~= "bank" then
        -- nicht still verlieren: eine neue Quelle (andere Mod, anderer Name) steht einmal im Log
        HW.warnOnce("grquelle:" .. tostring(statistik), string.format(
            "Startpaket: Einnahmeart '%s' ist unbekannt und zaehlt nicht zum Ziel", tostring(statistik)))
    end
end

-- S: Lohn einer Kartenfabrik (Auftragsmod, Vertragsart "toll"): wurde schon als Auftrag gezaehlt
function D.lohnfabrik(farmId, betrag)
    local d = laufend(farmId)
    if d == nil or type(betrag) ~= "number" or betrag <= 0 then return end
    plus(d, "lohnfabrik", betrag)
    plus(d, "auftragszahl", -1)
end

-- S: Erloes aus verkaufter Wolle (laeuft im Spiel unter soldProducts)
function D.wolle(farmId, betrag)
    local d = laufend(farmId)
    if d ~= nil and type(betrag) == "number" and betrag > 0 then plus(d, "wolle", betrag) end
end

-- S: Tierkauf oder Zukauf (betrag negativ, Belastungs-Filter des Kerns; aendert nichts)
function D.ausgabe(farmId, betrag, statistik)
    local x = darlehenVon(B.farms[farmId])
    if x ~= nil and x.stand == "insolvent" then
        if D.ABZUEGE[statistik] ~= nil and type(betrag) == "number" and betrag < 0 then x.ins.aus = x.ins.aus - round(betrag) end
        return nil
    end
    local d, quelle = laufend(farmId), D.ABZUEGE[statistik]
    if d ~= nil and quelle ~= nil and type(betrag) == "number" and betrag < 0 then plus(d, quelle, -betrag) end
    return nil
end

-- S: im Laden gekaufte Ballen, Paletten und BigBags. Jeder Kauf zaehlt genau einmal: Ballen (und alles, was das Spiel
-- als Paletten-Kauf bucht) kommen schon ueber D.ausgabe an; Duenger, Saatgut und Setzlinge sind Betriebsmittel und kein
-- Handel. Hier bleibt nur der Kauf ohne eigene Finanzart, und davon nur der Anteil Handelsware.
function D.zukauf(farmId, preis, liste, finanzart)
    if type(preis) ~= "number" or preis <= 0 then return end
    local stat = HW.vehicles.finanzStatistik(finanzart)
    local x = darlehenVon(B.farms[farmId])
    if x ~= nil and x.stand == "insolvent" then
        -- im Verfahren zaehlt jede Ausgabe, auch Betriebsmittel
        if D.ABZUEGE[stat] == nil then x.ins.aus = x.ins.aus + round(preis) end
        return
    end
    local d = laufend(farmId)
    if d == nil or B.kaufSchonGebucht(finanzart) then return end
    if type(liste) == "table" and #liste > 0 then
        local n = 0
        for _, v in ipairs(liste) do
            if B.istHandelsware(v) then n = n + 1 end
        end
        preis = round(preis * n / #liste)
    end
    if preis > 0 then plus(d, "zukauf", preis) end
end

-- ------------------------------------------------------------------ Reparatur: Ballen wurden doppelt gezaehlt

-- Ballenkaeufe je Spielmonat aus der Finanzuebersicht des Hofs (heute und die aufgehobenen Tage davor, das Spiel
-- speichert vier). Liefert monat -> Betrag (positiv), oder nil, wenn die Uebersicht nicht lesbar ist.
local function ballenJeMonat(farmId)
    local farm = g_farmManager ~= nil and g_farmManager:getFarmById(farmId) or nil
    local stats = type(farm) == "table" and farm.stats or nil
    if type(stats) ~= "table" or type(stats.finances) ~= "table" then return nil end
    local env = g_currentMission ~= nil and g_currentMission.environment or {}
    local proMonat = math.max(1, tonumber(env.daysPerPeriod) or 1)
    local tag = math.max(1, tonumber(env.currentDayInPeriod) or 1)
    local out, jetzt = {}, HW.month()
    local verlauf = type(stats.financesHistory) == "table" and stats.financesHistory or {}
    for k = 0, #verlauf do
        local f = k == 0 and stats.finances or verlauf[#verlauf - k + 1]
        local betrag = -(type(f) == "table" and tonumber(f.purchaseBales) or 0)
        if betrag > 0 then
            local monat = k < tag and jetzt or jetzt - math.floor((k - tag) / proMonat) - 1
            out[monat] = (out[monat] or 0) + betrag
        end
    end
    return out
end

-- zieht den Betrag einmal ab, aber nur, wenn mindestens das Doppelte dasteht
local function einmalAb(tafel, i, betrag)
    local v = tafel ~= nil and i ~= nil and tonumber(tafel[i]) or nil
    if v == nil or v < 2 * round(betrag) - 1 then return false end
    tafel[i] = math.max(0, v - round(betrag))
    return true
end

-- S, einmal je Hof beim Laden: alte Staende haben Ballenkaeufe beim Startpaket doppelt als Zukauf und in der Bankakte
-- zusaetzlich als laufende Kosten. Der Merker st.zukaufRein wird mit dem Hof gespeichert.
function D.zukaufReparatur(farmId, st)
    if st.zukaufRein then return end
    st.zukaufRein = true
    local ballen = ballenJeMonat(farmId)
    if ballen == nil then
        HW.log(B.ID, string.format("Hof %d: Ballen-Korrektur nicht moeglich, die Finanzuebersicht ist nicht lesbar", farmId))
        return
    end
    local jetzt, d, b = HW.month(), darlehenVon(st), st.bon
    for monat, betrag in pairs(ballen) do
        local ok, laeuft = false, d ~= nil and d.stand ~= "insolvent" and monat >= (d.start or jetzt)
        if laeuft then
            if monat == jetzt then
                ok = einmalAb(d.pm, "zukauf", betrag)
            elseif d.aktiv == jetzt - d.start then
                -- jeder Monat seit der Unterschrift war gezaehlt: die Reihen lassen sich Monaten zuordnen
                local vorher = jetzt - 1 - monat
                local q = d.q.zukauf
                ok = einmalAb(q, q ~= nil and #q - vorher or nil, betrag)
                for _, e in ipairs(d.et or {}) do
                    local eq = e.q ~= nil and e.q.zukauf or nil
                    einmalAb(eq, eq ~= nil and #eq - vorher or nil, betrag)
                end
            else
                HW.log(B.ID, string.format("Hof %d: Ballen-Korrektur Monat %d nicht zuzuordnen, Startpaket bleibt", farmId, monat))
            end
            if ok then
                d.beste = math.max(d.beste or 0, D.einnahmen(d))
                HW.log(B.ID, string.format("Hof %d: Ballen-Korrektur Monat %d: %d Zukauf weniger beim Startpaket", farmId, monat, round(betrag)))
            end
        end
        -- steht der Ballenkauf beim laufenden Startpaket nur einmal da, war dieser Stand schon berichtigt (Merker verloren, weil
        -- dazwischen eine aeltere Fassung gespeichert hat): dann auch die Kosten in Ruhe lassen
        if (ok or not laeuft) and type(b) == "table" and type(b.kosten) == "table" and type(b.ware) == "table"
            and (b.ware[monat] or 0) >= betrag - 1 and (b.kosten[monat] or 0) >= betrag - 1 then
            b.kosten[monat] = math.max(0, b.kosten[monat] - betrag)
            HW.log(B.ID, string.format("Hof %d: Ballen-Korrektur Monat %d: %d laufende Kosten weniger", farmId, monat, round(betrag)))
        end
    end
end

local function reihe(d, quelle)
    local s = 0
    for _, x in ipairs(d.q[quelle] or {}) do s = s + x end
    return s
end

-- Einnahmen der letzten 12 aktiven Monate; quelle = nur diese (abzueglich Zukauf)
function D.einnahmen(d, quelle)
    local s = 0
    if quelle ~= nil then
        s = reihe(d, quelle) - reihe(d, "zukauf")
        if OHNE_IM_ZIEL[quelle] ~= nil then s = s - reihe(d, OHNE_IM_ZIEL[quelle]) end
    else
        for _, x in ipairs(ZAEHLT) do s = s + reihe(d, x) end
        s = s + math.max(0, reihe(d, "tiere") - reihe(d, "tierkauf")) - reihe(d, "zukauf")
    end
    return math.max(0, round(s))
end

-- nur Anzeige: dieselbe Rechnung ueber die letzten n abgeschlossenen Monate (die Reihen enden beim neuesten Monat)
function D.einnahmenLetzte(d, quelle, n)
    local q = {}
    for name, r in pairs(d.q or {}) do
        local t = {}
        for i = math.max(1, #r - n + 1), #r do t[#t + 1] = r[i] end
        q[name] = t
    end
    return D.einnahmen({ q = q }, quelle)
end

-- nur Anzeige: was im laufenden Monat schon dazugekommen ist
function D.einnahmenLaufend(d, quelle)
    local q = {}
    for name, v in pairs(d.pm or {}) do q[name] = { v } end
    return D.einnahmen({ q = q }, quelle)
end

function D.auftraege(d) return reihe(d, "auftragszahl") end

-- ------------------------------------------------------------------ allein oder zu mehreren

local function merkeSpieler(farmId, d)
    d.jetzt = d.jetzt or {}
    pcall(function()
        for conn, player in pairs(g_currentMission.connectionsToPlayer or {}) do
            if player.farmId == farmId then
                local _, id = HW.net.userOf(conn)
                if id ~= "" then d.jetzt[id] = true end
            end
        end
    end)
end

-- S: jede Minute
function D.minute()
    if not HW.isServer() then return end
    for farmId in pairs(B.farms) do
        local d = laufend(farmId)
        if d ~= nil then merkeSpieler(farmId, d) end
    end
end

-- S: jede echte Minute. Nur fuers Protokoll (wie lang ist ein Spielmonat wirklich?), daran haengt nichts.
function D.spielMinute()
    if not HW.isServer() then return end
    local da = {}
    pcall(function()
        for _, player in pairs(g_currentMission.connectionsToPlayer or {}) do
            if player.farmId ~= nil then da[player.farmId] = true end
        end
    end)
    for farmId in pairs(da) do
        local st = B.farms[farmId]
        if st ~= nil then st.spielMin = (st.spielMin or 0) + 1 end
    end
end

-- war in den letzten 12 aktiven Monaten nur eine Person da? Nichts gesehen: nein (die hoeheren Zahlen gelten).
function D.allein(d)
    local ids, n = {}, 0
    local function nimm(id)
        if not ids[id] then ids[id], n = true, n + 1 end
    end
    for _, monat in ipairs(d.leute or {}) do
        for id in string.gmatch(monat, "[^,]+") do nimm(id) end
    end
    for id in pairs(d.jetzt or {}) do nimm(id) end
    return n == 1
end

-- die Zahl, die fuer diesen Hof gilt
function D.soll(d, k)
    if k.allein ~= nil and D.allein(d) then return k.allein end
    return k.wert or 0
end

-- ------------------------------------------------------------------ Kriterien

-- id -> { geld = Betrag statt Zahl, besitz = kleinster Monatsendwert zaehlt, wert(farmId, st, d, k) }
D.KRITERIEN = {
    maschinenNetto = { geld = true, besitz = true, wert = function(farmId, st) return round((D.maschinen(farmId, st))) end },
    hektarEigen = { besitz = true, wert = function(farmId) return math.floor(land(farmId) * 10 + 0.5) / 10 end },
    tiere = { besitz = true, wert = function(farmId, _, _, k) return summeArten((tiere(farmId, k)), k.tier) end },
    staelle = { besitz = true, wert = function(farmId, _, _, k)
        local _, staelle = tiere(farmId, k)
        return summeArten(staelle, k.tier)
    end },
    fabrikenBesitz = { besitz = true, wert = function(farmId) return fabriken(farmId) end },
    einnahmen = { geld = true, wert = function(_, _, d, k) return D.einnahmen(d, k.quelle) end },
    -- erledigte Auftraege der letzten 12 aktiven Monate
    auftraege = { wert = function(_, _, d) return D.auftraege(d) end },
}

function D.kritName(k)
    local name = k.id
    if k.tier ~= nil then name = name .. "_" .. table.concat(k.tier, "_") end
    if k.quelle ~= nil then name = name .. "_" .. k.quelle end
    return name
end

local function jetzt(farmId, st, d, k)
    local art = D.KRITERIEN[k.id]
    if art == nil then
        HW.warnOnce("grkrit:" .. tostring(k.id), "Startpaket-Ziel: Kriterium unbekannt: " .. tostring(k.id))
        return nil
    end
    local ok, res = pcall(art.wert, farmId, st, d, k)
    if ok then return res end
    HW.warnOnce("grkrit:" .. tostring(k.id), "Startpaket-Ziel nicht messbar: " .. tostring(res))
    return nil
end

-- Ist-Wert, ob "soll" erreicht ist und wie weit es ist (Prozent). kleinster = beim Besitz den kleinsten Stand der
-- letzten Monate nehmen. Fehler beim Lesen: nicht erfuellt.
function D.messen(farmId, st, d, k, soll, kleinster)
    local wert = jetzt(farmId, st, d, k)
    if wert == nil then return 0, false, 0 end
    if kleinster and D.KRITERIEN[k.id].besitz then
        for _, x in ipairs((d.m or {})[D.kritName(k)] or {}) do wert = math.min(wert, x) end
    end
    soll = soll or k.wert or 0
    return wert, wert >= soll, math.floor(wert * 100 / math.max(1, soll))
end

-- S: der abgelaufene Monat war aktiv: Einnahmen, Besitz und Spieler festhalten
function D.buchen(farmId, st, d)
    d.q, d.m, d.leute = d.q or {}, d.m or {}, d.leute or {}
    for _, quelle in ipairs(ALLE) do
        d.q[quelle] = d.q[quelle] or {}
        anhaengen(d.q[quelle], round(d.pm[quelle] or 0), 12)
    end
    -- in der Nachfrist zaehlt nur, was ab dann neu verdient wird
    for _, e in ipairs(d.et) do
        if e.s == "nachfrist" then
            e.q = e.q or {}
            for _, quelle in ipairs(ALLE) do
                e.q[quelle] = e.q[quelle] or {}
                anhaengen(e.q[quelle], round(d.pm[quelle] or 0), 12)
            end
        end
    end
    d.beste = math.max(d.beste or 0, D.einnahmen(d))
    merkeSpieler(farmId, d)
    local ids = {}
    for id in pairs(d.jetzt) do ids[#ids + 1] = id end
    table.sort(ids)
    anhaengen(d.leute, table.concat(ids, ","), 12)
    d.jetzt = nil
    local schon = {}
    for _, e in ipairs(d.et) do
        for _, k in ipairs(e.k) do
            local name = D.kritName(k)
            if D.KRITERIEN[k.id] ~= nil and D.KRITERIEN[k.id].besitz and not schon[name] then
                schon[name] = true
                d.m[name] = d.m[name] or {}
                anhaengen(d.m[name], jetzt(farmId, st, d, k) or 0, B.GRUENDER_REGELN.messMonate)
            end
        end
    end
end
