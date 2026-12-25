-- Mehrere Spieler: zwei druecken denselben Knopf im selben Moment, Vertrag schon weg, Spieler ohne Hof.
local B, Q, K, V, F, mgr, f1, st, conn
local XML = "data/vehicles/test/traktor.xml"
local offen = {}          -- was BankCredits Knopf "Neuer Kredit" geoeffnet hat
loadFileFn(MOD_ROOT .. "tests/bank/kauf_attrappe.lua")

-- BankCredit-Teile, die die gemeinsame Attrappe nicht hat
local function bcErgaenzen()
    local LS = Stub.BC.LoanService
    local alt = LS.earlyRepayment
    function LS:earlyRepayment(loan, amount)           -- wie im Spiel: die Gebuehr kommt aus den Bank-Einstellungen
        Stub.bcPenalty = g_currentMission.bankSettings.earlyRepaymentPenalty
        return alt(self, loan, amount)
    end
    function LS:repayRevolving(loan, amount)           -- LoanService.lua:422-459
        if loan.paidOff or loan.type ~= 3 or amount == nil or amount <= 0 then return end
        amount = math.min(amount, loan.restAmount)
        loan.restAmount = math.floor((loan.restAmount - amount) * 100 + 0.5) / 100
        g_currentMission:addMoney(-amount, loan.farmId, MoneyType.LOAN_PRINCIPAL, true, true)
    end
    function LS:closeRevolving(loan)                   -- LoanService.lua:461-
        if loan.paidOff or loan.type ~= 3 or loan.restAmount > 0 then return end
        loan.paidOff = true
    end
    Stub.BC.BankFrame = { onClickNewLoan = function() offen[#offen + 1] = true end }
end

local function laden(o)
    reloadMod(o or {})
    bcErgaenzen()
    g_currentMission.bankSettings = { earlyRepaymentPenalty = 3.0 }
    g_storeManager.items[XML] = { xmlFilename = XML, price = 100000, name = "Testtraktor", species = "vehicle" }
end

local function setup(umsatz, stufe, ohneLand)
    laden()
    Stub.start()
    B, Q, mgr, f1 = HWBank, HWBankBonitaet, Bank.mgr(), Bank.farm(1)
    K, V, F = B.hk, B.verzug, B.finanz
    HW.settings.setOn("B4", false)
    Bank.ohneEinfuehrung()
    st = B.hof(1)
    Bank.kunde(1, umsatz or 40000, stufe or 3)
    Bank.ohneGebuehr()
    f1.money = 500000
    if ohneLand then
        g_farmlandManager = nil
        g_currentMission.placeableSystem = nil
    else
        g_farmlandManager = { getFarmlands = function() return { [1] = { id = 1, price = 400000 }, [2] = { id = 2, price = 999999 } } end,
            getFarmlandOwner = function(_, id) return id == 1 and 1 or 0 end }
        g_currentMission.placeableSystem = { placeables = { { ownerFarmId = 1, getSellPrice = function() return 200000 end },
            { ownerFarmId = 2, getSellPrice = function() return 777000 end } } }
    end
    conn = Stub.newConnection(1, false)
end

local function aktion(name, args, c) return AktionMitKauf(1, name, args, c or conn) end
local function hat(key, c)
    for _, pk in ipairs((c or conn).sent) do if pk.className == "HWNoticeEvent" and pk.event.textKey == key then return pk end end
    return nil
end
local function brief(key)
    for _, p in ipairs(st.post or {}) do if type(p.text) == "table" and p.text.key == key then return p end end
    return nil
end
local function kredit()
    for _, loan in pairs(B.kredite(1, mgr.repository)) do
        if not loan.paidOff then return loan end
    end
    return nil
end

local function gesehen()
    local t = {}
    for _, abschnitt in ipairs(HW.menu.collect(1)) do
        for _, a in ipairs(abschnitt.actions) do t[a.name] = a end
        for _, z in ipairs(abschnitt.rows or {}) do
            for _, a in ipairs(z.aktionen or {}) do t[a.name] = a end
        end
    end
    return t
end
local function zahl(key, c)
    local n = 0
    for _, pk in ipairs(c.sent) do if pk.className == "HWNoticeEvent" and pk.event.textKey == key then n = n + 1 end end
    return n
end
local function druecken(name, args, c) return HW.net.runAction("bank", name, args or {}, 1, false, c) end

-- ------------------------------------------------------------------ Festgeld anlegen: zwei Spieler, ein Stand
setup()
HW.settings.setOn("B4", true)
local zwei = Stub.newConnection(1, false)
local args = gesehen().festgeld_neu.args or {}
T.eq(args.stand, st.festgeldNr, "der Knopf 'Festgeld anlegen' kennt den gesehenen Stand")
local w = { betrag = 50000, laufzeit = 6, stand = args.stand }
druecken("festgeld_neu", w, conn); druecken("festgeld_neu", w, zwei)
T.eq(#st.festgeld, 1, "zwei Spieler druecken gleichzeitig: nur ein Festgeld")
T.eq(zahl("hw_bank_antwort_stand", zwei), 1, "der zweite bekommt den Hinweis")
T.eq(zahl("hw_bank_antwort_stand", conn), 0, "der erste nicht")
druecken("festgeld_neu", { betrag = 50000, laufzeit = 6, stand = gesehen().festgeld_neu.args.stand }, zwei)
T.eq(#st.festgeld, 2, "nach neuem Blick auf die Seite geht ein zweites")

-- ------------------------------------------------------------------ Sondertilgung Finanzierung
setup()
zwei = Stub.newConnection(1, false)
T.ok(aktion("fz_antrag", { xml = XML, anzahlung = 20, monate = 48, cfg = {} }), "Finanzierung laeuft")
local f = st.fz[#st.fz]
local knopf = gesehen().fz_sonder
T.ok(knopf ~= nil and knopf.args.stand == f.rest, "der Knopf 'Sondertilgung' kennt die gesehene Restsumme")
local rest, konto = f.rest, f1.money
local s = { id = f.id, betrag = 10000, stand = knopf and knopf.args.stand or rest }
druecken("fz_sonder", s, conn); druecken("fz_sonder", s, zwei)
T.eq(f.rest, rest - 10000, "zwei Spieler: nur eine Sondertilgung")
T.eq(konto - f1.money, 10000, "Geld nur einmal abgebucht")
T.eq(zahl("hw_bank_antwort_stand", zwei), 1, "der zweite bekommt den Hinweis")
local abl = { id = f.id }
druecken("fz_abloesen", abl, conn)
T.eq(#st.fz, 0, "abgeloest")
druecken("fz_abloesen", abl, zwei)
T.eq(zahl("hw_bank_antwort_stand", zwei), 2, "Vertrag schon weg: Hinweis statt Schweigen")
for _, name in ipairs({ "fz_sonder", "fz_pause", "fz_strecken", "fz_rueckgabe" }) do
    local c = Stub.newConnection(1, false)
    druecken(name, { id = f.id, betrag = 10000 }, c)
    T.eq(zahl("hw_bank_antwort_stand", c), 1, name .. " auf einen Vertrag, den es nicht mehr gibt: Hinweis")
end

-- ------------------------------------------------------------------ Hofkredit
setup()
zwei = Stub.newConnection(1, false)
druecken("hk_antrag", { zweck = 1, betrag = 100000, jahre = 10 }, conn)
T.ok(st.hkAngebot ~= nil, "Angebot da")
druecken("hk_annehmen", {}, conn); druecken("hk_annehmen", {}, zwei)
T.eq(zahl("hw_bankv_hk_kein_angebot", zwei), 1, "zweites Annehmen: kein Angebot mehr")
local loan = nil
for _, l in pairs(B.kredite(1, mgr.repository)) do loan = l end
if T.ok(loan ~= nil, "genau ein Hofkredit") ~= false and loan ~= nil then
    local k = gesehen().hk_sonder
    T.ok(k ~= nil and k.args.stand ~= nil, "der Knopf 'Sondertilgung' kennt den gesehenen Rest")
    local r0, k0 = loan.restAmount, f1.money
    local a = { id = loan.id, betrag = 10000, stand = k and k.args.stand or nil }
    druecken("hk_sonder", a, conn); druecken("hk_sonder", a, zwei)
    T.eq(r0 - loan.restAmount, 10000, "zwei Spieler: nur eine Sondertilgung beim Hofkredit")
    T.eq(k0 - f1.money, 10000, "Geld nur einmal")
    druecken("hk_abloesen", { id = loan.id }, conn)
    local vorher = zahl("hw_bank_antwort_stand", zwei)
    druecken("hk_abloesen", { id = loan.id }, zwei)
    T.eq(zahl("hw_bank_antwort_stand", zwei) - vorher, 1, "Kredit schon weg: Hinweis")
    druecken("hk_sonder", { id = loan.id, betrag = 10000 }, zwei)
    T.eq(zahl("hw_bank_antwort_stand", zwei) - vorher, 2, "Sondertilgung auf einen abbezahlten Kredit: Hinweis")
end

-- ------------------------------------------------------------------ alte Kreditlinie: zwei zahlen gleichzeitig zurueck
setup()
zwei = Stub.newConnection(1, false)
local linie = Bank.kredit(1, 100000, 0, 8.5, 3)
linie.restAmount = 40000
local k = gesehen().hk_linie_zurueck
T.ok(k ~= nil and k.args.stand == 40000, "der Knopf 'Zurueckzahlen' kennt den gesehenen Stand")
local konto0 = f1.money
local a = { id = linie.id, betrag = 10000, stand = k and k.args.stand or nil }
druecken("hk_linie_zurueck", a, conn); druecken("hk_linie_zurueck", a, zwei)
T.eq(linie.restAmount, 30000, "zwei Spieler: nur eine Rueckzahlung auf die Kreditlinie")
T.eq(konto0 - f1.money, 10000, "Geld nur einmal")
T.eq(zahl("hw_bank_antwort_stand", zwei), 1, "der zweite bekommt den Hinweis")

-- ------------------------------------------------------------------ Spieler ohne Hof (Zuschauer): Antwort statt Schweigen
setup()
local zuschauer = Stub.newConnection(0, false)
T.eq(HW.net.runAction("bank", "dispo_antrag", {}, 0, false, zuschauer), false, "Zuschauer loest nichts aus")
T.eq(zahl("hw_core_ohne_hof", zuschauer), 1, "und bekommt gesagt, warum")
T.eq(HW.net.runAction("core", "plan", { key = "x", wert = "y" }, 0, false, zuschauer), false, "auch keine Jahresplanung")
T.eq(zahl("hw_core_ohne_hof", zuschauer), 2, "mit Antwort")

-- ------------------------------------------------------------------ 1.2.0 (S6): Hof geloescht - die Schuld folgt der Person
setup()
local alt = Bank.kredit(1, 50000, 48)
T.ok(aktion("fz_antrag", { xml = XML, anzahlung = 20, monate = 48, cfg = {} }), "S6: Finanzierung laeuft")
local f = st.fz[1]
f.werId = "spieler-x"
local v = HW.vehicles.find(1, f.uid)
v.sellPrice = 60000
B.akte.von(1, st)
B.akte.kuendigung(1, st)
local offenRest = f.rest
Bank.kredit(2, 7000, 12)             -- Hof 2 kennt die Bank noch nicht: seine Kredite verfallen trotzdem nicht an den Nachfolger
HW.onFarmDeleted(2)
T.eq(#B.kredite(2, mgr.repository) > 0 and B.kredite(2, mgr.repository)[1].paidOff, true, "S6: Kredit eines unbekannten Hofs erledigt")
HW.onFarmDeleted(1)
T.ok(alt.paidOff and alt.restAmount == 0 and alt.restDuration == 0, "S6: Hofkredit als erledigt markiert")
T.eq(kredit(), nil, "kein offener Kredit an der Hofnummer")
T.ok(v.deleted, "die finanzierte Maschine holt die Bank")
local erwartet = offenRest - 30000 + 50000
T.eq(B.schulden["spieler-x"], erwartet, "Hofkredit plus Rest der Finanzierung abzueglich der Maschine")
T.ok(B.vorbelastet["spieler-x"] ~= nil, "die frische Kuendigung geht mit")

Stub.save()
laden({ keepFiles = true })
g_currentMission.missionInfo.isValid = true
Stub.start()
B, mgr, f1 = HWBank, Bank.mgr(), Bank.farm(1)
T.eq(B.schulden["spieler-x"], erwartet, "gespeichert: Schuld")
T.ok(B.vorbelastet["spieler-x"] ~= nil and B.vorbelastet["spieler-x"].gewicht > 0, "gespeichert: Kuendigung")
local neu = B.hof(1)
neu.gruend = { ab = HW.month(), aktiv = 0, wer = "", nein = false }
f1.players = { { uniqueUserId = "spieler-x" } }
B.gruender.kennen(1, neu)
T.eq(B.akte.von(1, neu).eintraege[1].art, "k", "der neue Hof hat den Eintrag in der Akte")
T.ok(B.darlehen.insolvent(neu), "und faengt im Verfahren an")
T.eq(B.darlehen.von(neu).ins.schuld, erwartet, "mit der alten Summe")
T.eq(B.vorbelastet["spieler-x"], nil, "einmal uebernommen"); T.eq(B.schulden["spieler-x"], nil, "Schuld auch")

-- ein gesunder Hof wird nur aufgeloest (nie gemahnt, nie gekuendigt): kein Verfahren, die Schuld laeuft als Ratenplan weiter
setup()
Bank.kredit(1, 90000, 120)
B.akte.von(1, st)
st.gruend = { ab = HW.month(), aktiv = 0, wer = "spieler-y", nein = false }
HW.onFarmDeleted(1)
T.eq(B.schulden["spieler-y"], 90000, "S6: Schuld des gesunden Hofs gemerkt"); T.eq(B.schuldenSanft["spieler-y"], 90000, "als sanfte Schuld")
Stub.save()
laden({ keepFiles = true })
g_currentMission.missionInfo.isValid = true
Stub.start()
B, mgr, f1 = HWBank, Bank.mgr(), Bank.farm(1)
T.eq(B.schuldenSanft["spieler-y"], 90000, "sanft auch nach dem Laden")
neu = B.hof(1)
neu.gruend = { ab = HW.month(), aktiv = 0, wer = "", nein = false }
f1.players = { { uniqueUserId = "spieler-y" } }
B.gruender.kennen(1, neu)
T.ok(not B.darlehen.insolvent(neu), "kein Insolvenzverfahren")
T.eq(#neu.fz, 1, "ein Ratenplan"); T.eq(neu.fz[1].plan, 1, "als Plan"); T.eq(neu.fz[1].rest, 90000, "ueber die alte Summe")
T.ok(neu.fz[1].rate > 1500 and neu.fz[1].rate < 3500, "mit tragbarer Rate: " .. neu.fz[1].rate)
T.eq(B.schulden["spieler-y"], nil, "danach nichts mehr gemerkt"); T.eq(B.schuldenSanft["spieler-y"], nil, "auch nicht sanft")

-- ------------------------------------------------------------------ 1.2.0 (S7): Rechte ohne "im Zweifel ja"
setup()
local mit = Stub.newConnection(1, false)
mit.userId = 7
local perms = Farm.PERMISSION
Farm.PERMISSION = nil
local farm = g_farmManager:getFarmById(1)
farm.userIdToPlayer = { [g_currentMission.userManager:getUserIdByConnection(mit)] = { isFarmManager = true } }
T.ok(HW.net.hasPermission(mit, 1, "BUY_VEHICLE"), "S7: Recht nicht abfragbar: der Hofleiter darf")
farm.userIdToPlayer[g_currentMission.userManager:getUserIdByConnection(mit)].isFarmManager = false
T.ok(not HW.net.hasPermission(mit, 1, "BUY_VEHICLE"), "S7: wer nicht Hofleiter ist, darf nicht")
farm.userIdToPlayer = nil
mit.sent = {}
T.ok(not HW.net.hasPermission(mit, 1, "BUY_VEHICLE"), "S7: beides nicht abfragbar: nein")
T.ok(hat("hw_bankv_recht_unbekannt", mit) ~= nil, "mit Meldung"); T.ok(T.logHas("abgelehnt"), "und Log")
T.ok(not HW.net.isFarmManager(mit, 1), "auch die Hofleitung: nein")
T.ok(HW.net.hasPermission(nil, 1, "BUY_VEHICLE") and HW.net.isFarmManager(nil, 1), "ohne Verbindung weiter ja")
Farm.PERMISSION = perms
T.ok(HW.net.isFarmManager(mit, 1), "Hofleitung nicht abfragbar: es gilt das Recht Geld ueberweisen")
local _, _, text = HW.net.rechteTest()
T.ok(T.logHas("Rechte-Selbsttest") and string.find(text, "Hof-Rechte abfragbar", 1, true) ~= nil, "S7: Selbsttest schreibt eine Logzeile")

-- ------------------------------------------------------------------ 1.2.0: neue Felder der Mahnleiter ueberstehen das Speichern
setup()
st.mahn.stufe, st.mahn.weg, st.mahn.luecke, st.mahn.leute = 3, 4, 2, "spieler-a,spieler-b"
Stub.save()
laden({ keepFiles = true })
g_currentMission.missionInfo.isValid = true
Stub.start()
local m = HWBank.hof(1).mahn
T.ok(m.stufe == 3 and m.weg == 4 and m.luecke == 2 and m.leute == "spieler-a,spieler-b", "weg, luecke, leute gespeichert")
