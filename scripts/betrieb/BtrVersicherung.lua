-- FS25_Hofwirtschaft - Betrieb (btr): V1 Versicherungen mit Schadensereignissen.
-- Pakete (Jahresplanung "btr_versicherung"): keine | basis (Maschinenbruch) | voll (+ Hagel + Tier).
-- Wahl gilt ab dem naechsten Januar; wer noch keine Versicherung hat, steigt zum naechsten Monatswechsel ein
-- (Rest des Jahres anteilig). Kuendigen heisst: im Januar "keine" waehlen.
-- Maschinenbruch greift als EINZIGES Ereignis ins Spiel ein (Schadenssprung an einem eigenen Fahrzeug).
-- Hagel und Tier sind reine Geldschaeden, nie ein Eingriff in Feld oder Tiere. Diebstahl: aus.
-- Buchungen nur ueber HW.money.book. Zufall ueber V.rng (in Tests ersetzbar).

HWBtr = HWBtr or {}
HWBtr.Vers = {}
local V = HWBtr.Vers

V.rng = function() return math.random() end

local function s(name) return HW.settings.get("V1", name) end

-- Einstellungen in der Form, die BtrCalc erwartet
function V.calcSettings()
    return {
        maschPromille = s("maschPromille"), minBasis = s("minBasis"), hagelHa = s("praemieHagelHa"),
        tierProTier = s("praemieTier"), sfProKlasse = s("sfProKlasse"), sfMax = s("sfMax"), huRabatt = s("huRabatt"),
        selbstbehaltBasis = s("selbstbehaltBasis"), selbstbehaltVoll = s("selbstbehaltVoll"),
    }
end

function V.planPaket(farmId)
    local p = HW.plan.get(farmId, "btr_versicherung")
    if p == nil or not BtrCalc.istPaket(p) then return "keine" end
    return p
end

function V.planZahlweise(farmId)
    local z = HW.plan.get(farmId, "btr_zahlweise")
    if z ~= "jaehrlich" then return "monatlich" end
    return "jaehrlich"
end

-- optionale Anbindung an Modul 1 (R6/HU): Dienst HW.tuev, siehe KERN-WUNSCH.md. Fehlt er, gilt: kein HU-Rabatt,
-- keine Freistellung (die HU-Freistellung merkt sich btr trotzdem selbst, siehe HWBtr.huFreiBis).
local function tuev(name, ...)
    if HW.tuev == nil or type(HW.tuev[name]) ~= "function" then return nil end
    local ok, res = pcall(HW.tuev[name], ...)
    if ok then return res end
    HW.warnOnce("btr:tuev:" .. name, "btr: HW.tuev." .. name .. " wirft: " .. tostring(res))
    return nil
end

-- optionale Anbindung an Modul 4 (Mahnstufe), siehe KERN-WUNSCH.md
local function mahnstufe(farmId)
    if HW.dunning == nil or type(HW.dunning.level) ~= "function" then return 0 end
    local ok, res = pcall(HW.dunning.level, farmId)
    if ok and type(res) == "number" then return res end
    return 0
end

-- Bis zu welchem Monat ist ein Fahrzeug von der HU befreit? (fuer Modul 1, sonst nil)
function HWBtr.huFreiBis(farmId, uniqueId)
    local f = HWBtr.Z.farms[farmId]
    if f == nil then return nil end
    return f.huFrei[uniqueId]
end

-- ------------------------------------------------------------------ Praemie

-- Jahrespraemie fuer ein Paket heute: Eingangswerte aus dem Spiel
function V.praemie(farmId, paket, sf)
    local f = HWBtr.Z.farm(farmId)
    local p = {
        flottenwert = BtrGame.flottenwert(farmId),
        -- Hagelpraemie nach Feldflaeche, nicht nach dem, was gerade steht. Gibt es auf dieser Karte oder in diesem Spielstand
        -- keinen Hagel (Katastrophen aus, Karte ohne Hagelwetter, kein Rueckfall), wird er auch nicht berechnet.
        hektar = (HWBtr.Wetter.lage().hagel ~= "keiner") and BtrGame.feldHa(farmId) or 0,
        tiere = BtrGame.tiere(farmId),
        sfKlasse = sf or f.sf,
        huBonus = tuev("bestanden", farmId) == true,
        index = HW.index(),
    }
    return BtrCalc.jahrespraemie(paket, p, V.calcSettings())
end

local function bucheRate(farmId, betrag, masch, gesamt)
    if betrag <= 0 then return 0 end
    local m = gesamt > 0 and BtrCalc.rund(betrag * masch / gesamt) or betrag
    local sa = betrag - m
    local summe = 0
    if m > 0 then summe = summe - HW.money.book(farmId, -m, "btr_praemie_masch") end
    if sa > 0 then summe = summe - HW.money.book(farmId, -sa, "btr_praemie_sach") end
    return summe     -- positiv: was wirklich gebucht wurde
end

-- ------------------------------------------------------------------ Monatslauf

-- Vertragsmodell (Entscheidung Alex, 19.12.2026): Ein Vertrag laeuft IMMER ein Jahr ab seinem Beginn.
-- Kuendigen oder Wechseln geht nur zum Laufzeitende und nur, wenn die neue Wahl spaetestens "kuendigungsfrist"
-- Monate vorher in der Jahresplanung stand - sonst verlaengert sich der Vertrag um ein weiteres Jahr.
-- Mitten im Jahr gibt es keine Kuendigung und keine Erstattung. Die Zahlweise gilt je Vertragsjahr.
-- f.vertragBis = fortlaufender Monat, an dessen Monatswechsel das Vertragsjahr endet.
local function beginn(farmId, f, monat, paket, verlaengert)
    if f.paket ~= "keine" then
        f.sf = BtrCalc.sfNeu(f.sf, true, f.schadenImJahr, s("sfMax"))     -- Schadenfreiheit je abgelaufenem Vertragsjahr
    end
    f.schadenImJahr = false
    f.paket = paket
    f.zahlweise = V.planZahlweise(farmId)
    f.bezahlt = 0
    f.wunsch, f.wunschSeit = nil, 0
    if paket == "keine" then
        f.jahrespraemie, f.praemieMasch, f.restMonate, f.vertragBis = 0, 0, 0, 0
        HW.log("btr", string.format("Hof %d: Versicherung zum Laufzeitende beendet (Monat %d)", farmId, monat))
        return
    end
    local gesamt, masch = V.praemie(farmId, paket)
    f.jahrespraemie, f.praemieMasch, f.restMonate = gesamt, masch, 12
    f.vertragBis = monat + 12
    HW.log("btr", string.format("Hof %d: Versicherung %s %s in Monat %d, laeuft bis Monat %d, Praemie %s Euro (%s), Schadenfreiheit Klasse %d",
        farmId, paket, verlaengert and "verlaengert" or "beginnt", monat, f.vertragBis, BtrCalc.eur(gesamt), f.zahlweise, f.sf))
end

-- letzter Monat, in dem eine Kuendigung/ein Wechsel fuer das laufende Vertragsjahr noch zaehlt (0 = kein Vertrag)
function V.kuendbarBis(f)
    if f.paket == "keine" or (f.vertragBis or 0) <= 0 then return 0 end
    return f.vertragBis - (s("kuendigungsfrist") or 1) - 1
end

local function vertragslauf(farmId, f, monat)
    local wunsch = V.planPaket(farmId)
    if f.paket == "keine" then
        if wunsch ~= "keine" then beginn(farmId, f, monat, wunsch, false) end
        return
    end
    if (f.vertragBis or 0) <= 0 then
        -- Altbestand ohne Laufzeit (Spielstand aus einer frueheren Testversion): laeuft bis zum Ende der offenen Raten
        f.vertragBis = monat + math.max(f.restMonate or 0, 1)
    end
    -- merken, seit wann eine abweichende Wahl in der Jahresplanung steht
    if wunsch ~= f.paket then
        if f.wunsch ~= wunsch then f.wunsch, f.wunschSeit = wunsch, monat end
    else
        f.wunsch, f.wunschSeit = nil, 0
    end
    if monat >= f.vertragBis then
        local frist = s("kuendigungsfrist") or 1
        if f.wunsch ~= nil and (f.vertragBis - (f.wunschSeit or monat)) >= frist then
            beginn(farmId, f, monat, f.wunsch, false)
        else
            if f.wunsch ~= nil then
                HW.sammel(farmId, "hw_btr_vertrag_verlaengert_frist", "hw_btr_opt_" .. f.paket, { monat = monat + 12 })
            end
            beginn(farmId, f, monat, f.paket, true)
        end
    end
end

local function zahle(farmId, f)
    if f.paket == "keine" or f.restMonate <= 0 or f.jahrespraemie <= 0 then return end
    if f.zahlweise == "jaehrlich" then
        local pct = (HW.settings.isOn("V5") and HW.settings.get("V5", "skontoProzent")) or 0
        local netto, ersparnis = BtrCalc.skonto(f.jahrespraemie, pct)
        local gebucht = bucheRate(farmId, netto, f.praemieMasch, f.jahrespraemie)
        if gebucht > 0 then
            f.bezahlt = f.jahrespraemie
            f.restMonate = 0
            HWBtr.merkeErsparnis(farmId, ersparnis)
        else
            HW.log("btr", string.format("Hof %d: Jahrespraemie konnte nicht gebucht werden", farmId))
        end
    else
        local offen = f.jahrespraemie - f.bezahlt
        local rate = (f.restMonate == 1) and offen or BtrCalc.rund(offen / f.restMonate)
        local gebucht = bucheRate(farmId, rate, f.praemieMasch, f.jahrespraemie)
        if gebucht > 0 then
            f.bezahlt = f.bezahlt + rate
            f.restMonate = f.restMonate - 1
        else
            HW.log("btr", string.format("Hof %d: Monatsrate konnte nicht gebucht werden", farmId))
        end
    end
end

-- S: pro Hof und Monat
function V.monatslauf(farmId, monat)
    if not HW.settings.isOn("V1") then return end
    local f = HWBtr.Z.farm(farmId)
    vertragslauf(farmId, f, monat)
    zahle(farmId, f)
    V.ereignisLauf(farmId, monat)
    local okW, errW = pcall(HWBtr.Wetter.monatslauf, farmId, monat)    -- nur der Rueckfall-Wuerfel ohne Hagelwetter
    if not okW then HW.warnOnce("btr:wetterMonat", "btr: Wetter-Monatslauf wirft: " .. tostring(errW)) end
    -- abgelaufene HU-Freistellungen aufraeumen
    for uid, bis in pairs(f.huFrei) do
        if bis < monat then f.huFrei[uid] = nil end
    end
end

-- ------------------------------------------------------------------ Schadensereignisse

-- Der Takt (BtrCalc.ereignisErlaubt) und das Wuerfeln (BtrCalc.ereignisWahl) sind rein; hier nur die Zufuhr.
function V.ereignisLauf(farmId, monat)
    local f = HWBtr.Z.farm(farmId)
    if f.paket == "keine" and s("ereignisOhne") ~= 1 then return end
    local start = HW.settings.introStart["V1"] or monat
    local erlaubt, grund = BtrCalc.ereignisErlaubt({
        intro = HW.intro("V1"), monat = monat, sperreEnde = start + (s("ereignisSperre") or 6),
        letzter = (f.letztesEreignis >= 0) and f.letztesEreignis or nil, abstand = s("ereignisAbstand") or 3,
        mahnstufe = mahnstufe(farmId),
    })
    if not erlaubt then return nil, grund end
    local moy = HW.monthOfYear(monat)
    -- Hagel kommt aus dem Spielwetter (BtrWetter.lua); gewuerfelt wird nur noch bei wetterAn = 0
    local verf = {
        maschine = #BtrGame.bruchKandidaten(farmId) > 0,
        hagel = HWBtr.Wetter.lage().hagel == "wuerfel" and BtrCalc.hagelMonat(moy) and BtrGame.bestellteHa(farmId) > 0,
        tier = BtrGame.tiere(farmId) > 0,
    }
    local art = BtrCalc.ereignisWahl(verf, s("ereignisChance") or 0, V.rng)
    if art == nil then return nil, "kein Ereignis" end
    return V.ausfuehren(farmId, art, monat)
end

-- Fuehrt ein Ereignis aus (Zufall oder hwTest). opt = { ha = <Test-Flaeche>, tiere = <Test-Zahl> }.
-- Liefert eine Tabelle { art, schaden, erstattung, selbstbehalt, fahrzeug } oder nil, Grund.
function V.ausfuehren(farmId, art, monat, opt)
    opt = opt or {}
    local f = HWBtr.Z.farm(farmId)
    local paket = f.paket
    local index = HW.index()
    local res = { art = art, schaden = 0, erstattung = 0, selbstbehalt = 0 }
    local sb = BtrCalc.selbstbehalt(paket, V.calcSettings(), index)
    res.selbstbehalt = sb

    if art == "maschine" then
        local liste = BtrGame.bruchKandidaten(farmId)
        if #liste == 0 then return nil, "kein Fahrzeug" end
        local idx = math.min(#liste, math.floor(V.rng() * #liste) + 1)
        local v = liste[idx]
        local vorher = BtrGame.reparaturPreis(v)
        local d = BtrGame.schaden(v) or 0
        local neu = BtrCalc.schadenssprung(d, s("schadenMinPct") or 15, s("schadenMaxPct") or 35, V.rng())
        if not BtrGame.setSchaden(v, neu) then return nil, "Schaden nicht setzbar" end
        local nachher = BtrGame.reparaturPreis(v)
        res.fahrzeug = BtrGame.fahrzeugName(v)
        res.uid = BtrGame.fahrzeugId(v)
        res.schaden = (vorher ~= nil and nachher ~= nil) and math.max(0, BtrCalc.rund(nachher - vorher)) or 0
        res.erstattung = BtrCalc.erstattung(paket, "maschine", res.schaden, sb)
    elseif art == "hagel" then
        local ha = opt.ha or BtrGame.bestellteHa(farmId)
        res.schaden = BtrCalc.hagelSchaden(ha, s("hagelJeHa") or 150, s("hagelDeckel") or 15000, index)
        if res.schaden <= 0 then return nil, "keine Flaeche" end
        HW.money.book(farmId, -res.schaden, "btr_schaden")
        res.erstattung = BtrCalc.erstattung(paket, "hagel", res.schaden, sb)
    elseif art == "tier" then
        local n = opt.tiere or BtrGame.tiere(farmId)
        res.schaden = BtrCalc.tierSchaden(n, s("tierJeTier") or 25, s("tierDeckel") or 8000, index)
        if res.schaden <= 0 then return nil, "keine Tiere" end
        -- Ursache nachvollziehbar: Seuche oder Stallbrand, deterministisch aus Monat, Hof und Tierzahl (steht im Log)
        local ursache, wurf = BtrWetterCalc.tierUrsache(monat or HW.month(), farmId, n)
        res.ursache = "hw_btr_ursache_" .. ursache
        res.wurf = wurf
        HW.money.book(farmId, -res.schaden, "btr_schaden")
        res.erstattung = BtrCalc.erstattung(paket, "tier", res.schaden, sb)
    else
        return nil, "unbekannte Art"
    end

    f.letztesEreignis = monat or HW.month()
    local gebucht = 0
    if res.erstattung > 0 then
        gebucht = HW.money.book(farmId, res.erstattung, "btr_auszahlung")
        res.erstattung = gebucht
        if gebucht > 0 then
            f.schadenImJahr = true
            if art == "maschine" and res.uid ~= nil then
                local bis = BtrCalc.huFreiBis(f.letztesEreignis, s("huFreiMonate"))
                f.huFrei[res.uid] = bis
                tuev("freistellen", farmId, res.uid, bis)
            end
        end
    end
    V.melde(farmId, res, paket)
    HW.log("btr", string.format("Hof %d: Schadensereignis %s%s%s, Schaden %s Euro, Erstattung %s Euro (Selbstbehalt %s, Paket %s)",
        farmId, art, res.fahrzeug and (" an " .. res.fahrzeug) or "",
        res.ursache and string.format(" (%s, Wurf %.3f)", res.ursache, res.wurf or 0) or "", BtrCalc.eur(res.schaden),
        BtrCalc.eur(res.erstattung), BtrCalc.eur(sb), paket))
    return res
end

-- Schadensfaelle gehen in die EINE Sammelmeldung am Monatswechsel (rot, weil der Schluessel "schaden" enthaelt);
-- sie stehen auch in der Meldungsliste des Hofs. Betraege setzt der Client ({ geld = n }).
function V.melde(farmId, res, paket)
    local schaden, erstattung = { geld = res.schaden }, { geld = res.erstattung }
    -- ausserhalb des Monatslaufs gibt es keine Sammelmeldung: dann sofort als wichtige Einblendung
    local function sende(key, ...)
        HW.sammel(farmId, key, ...)
        if HW.monthRun == nil or (HW.monthRun.running or 0) <= 0 then HW.notifyTo(nil, farmId, "wichtig", key, ...) end
    end
    if res.art == "maschine" then
        if paket ~= "keine" and res.erstattung > 0 then
            sende("hw_btr_schaden_masch", res.fahrzeug or "?", schaden, erstattung, { geld = res.selbstbehalt })
        elseif paket ~= "keine" then
            sende("hw_btr_schaden_masch_klein", res.fahrzeug or "?", schaden)
        else
            sende("hw_btr_schaden_masch_ohne", res.fahrzeug or "?", schaden)
        end
        return
    end
    local key = (res.art == "hagel") and "hw_btr_schaden_hagel" or "hw_btr_schaden_tier"
    local args = {}
    if res.art == "tier" then args[1] = res.ursache or "hw_btr_ursache_seuche" end    -- Ursache als erstes Argument
    args[#args + 1] = schaden
    if res.erstattung > 0 then
        args[#args + 1] = erstattung
    elseif BtrCalc.gedeckt(paket, res.art) then
        key = key .. "_klein"
    else
        key = key .. "_ohne"
    end
    sende(key, unpack(args))
end

-- ------------------------------------------------------------------ Faelligkeiten

-- naechster Januar als fortlaufender Monat
function V.naechsterJanuar(monat)
    local moy = HW.monthOfYear(monat)
    local bis = (13 - moy) % 12
    if bis == 0 then bis = 12 end
    return monat + bis
end

-- Welches Paket gilt nach dem Ende der Laufzeit? (Kuendigungsfrist wie in vertragslauf)
function V.paketNachLaufzeit(farmId, f)
    local wunsch = V.planPaket(farmId)
    if wunsch == f.paket then return f.paket end
    local seit = (f.wunsch == wunsch and (f.wunschSeit or 0) > 0) and f.wunschSeit or (HW.month() + 1)
    if (f.vertragBis or 0) - seit >= (s("kuendigungsfrist") or 1) then return wunsch end
    return f.paket
end

function V.faellig(farmId)
    local rows = {}
    local f = HWBtr.Z.farms[farmId]
    if f == nil or not HW.settings.isOn("V1") then return rows end
    local monat = HW.month()
    if f.paket ~= "keine" and f.restMonate > 0 and f.zahlweise == "monatlich" then
        -- wie die Raten der Bank: die naechsten drei Monate, gerechnet wie bei der Abbuchung
        local offen, rest = f.jahrespraemie - f.bezahlt, f.restMonate
        for voraus = 1, math.min(3, rest) do
            local rate = (rest == 1) and offen or BtrCalc.rund(offen / rest)
            rows[#rows + 1] = { monat = monat + voraus, text = "hw_btr_due_praemie", betrag = -rate }
            offen, rest = offen - rate, rest - 1
        end
    end
    if f.paket ~= "keine" and (f.vertragBis or 0) > 0 then
        local naechstes = V.paketNachLaufzeit(farmId, f)
        if naechstes ~= "keine" then
            -- genau das, was im Erneuerungsmonat gebucht wird: neue Klasse, bei Monatszahlung nur die erste Rate
            local sf = BtrCalc.sfNeu(f.sf, true, f.schadenImJahr, s("sfMax"))
            local jahresbeitrag = V.praemie(farmId, naechstes, sf)
            local key, faellig = "hw_btr_due_erneuerung_monatlich", BtrCalc.rund(jahresbeitrag / 12)
            if V.planZahlweise(farmId) == "jaehrlich" then
                local pct = (HW.settings.isOn("V5") and HW.settings.get("V5", "skontoProzent")) or 0
                key, faellig = "hw_btr_due_erneuerung", (BtrCalc.skonto(jahresbeitrag, pct))
            end
            rows[#rows + 1] = { monat = math.max(f.vertragBis, monat + 1), text = key, betrag = -faellig }
        end
    end
    return rows
end
