-- DARLEHEN 1.2.0: Zweck "Maschinen" (2) gibt es fuer neue Antraege nicht mehr, ein Darlehen zur Zeit (ein zweiter
-- Antrag ist erst nach 12 Monaten als Aufstocken moeglich) - die Faelle unten benutzen Zweck 1 bzw. stocken auf.
-- Bank: Hofkredit direkt bei unserer Bank (BankHofkredit.lua, Entwurf entwurf-hofkredit.md) und ein Dauerlauf
-- ueber 60 Monate mit zufaelligen Aktionen (fester Startwert), Speichern und Laden mittendrin.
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
local function anzahlKredite()
    local n = 0
    for _, loan in pairs(B.kredite(1, mgr.repository)) do
        if not loan.paidOff then n = n + 1 end
    end
    return n
end

-- speichern und neu laden; BankCredits eigene Datei (hier: derselbe Darlehensbestand) kommt mit
local function neuLaden()
    Stub.save()
    local monat, repo, fahrzeuge = HW.month(), mgr.repository, g_currentMission.vehicleSystem.vehicles
    local darlehen = {}
    for _, l in pairs(repo:getActive()) do darlehen[#darlehen + 1] = l end
    local ids = repo.nextId
    laden({ keepFiles = true })
    g_currentMission.environment.currentPeriod = ((monat - 3) % 12) + 1
    g_currentMission.environment.currentYear = math.floor((monat - 3) / 12) + 1
    g_currentMission.vehicleSystem.vehicles = fahrzeuge
    local vorher = Mission00.loadMission00Finished
    Mission00.loadMission00Finished = function(...)
        vorher(...)
        local r = g_currentMission.bankManager.repository
        for _, l in ipairs(darlehen) do r:add(l) end
        r.nextId = ids
    end
    Stub.start()
    B, Q, mgr, f1 = HWBank, HWBankBonitaet, Bank.mgr(), Bank.farm(1)
    K, V, F = B.hk, B.verzug, B.finanz
    st = B.hof(1)
    conn = Stub.newConnection(1, false)
end

-- ------------------------------------------------------------------ Sicherheiten
setup(40000, 3, true)
T.eq(K.sicherheiten(1, st), 0, "Karte ohne Farmlands und Gebaeude: 0, kein Fehler")
setup()
T.eq(K.sicherheiten(1, st), 400000 * 0.6 + 200000 * 0.5, "eigenes Land 60 %, eigene Gebaeude 50 %")
local m = Stub.vehicle(1, XML, 100000); m.propertyState = VehiclePropertyState.OWNED; m.sellPrice = 50000
T.eq(K.sicherheiten(1, st), 340000 + 20000, "eigene Maschine 40 % vom Verkaufswert")
st.fz = { { id = 1, uid = m.uniqueId, rest = 1000, rate = 100 } }
T.eq(K.sicherheiten(1, st), 340000, "finanzierte Maschine zaehlt nicht")

-- ------------------------------------------------------------------ Antrag: wer darf, ungueltige Wahl
setup()
local mitglied = Stub.newConnection(1, false)
mitglied.verboten = { [Farm.PERMISSION.TRANSFER_MONEY] = true }
T.ok(not aktion("hk_antrag", { zweck = 1, betrag = 100000, jahre = 10 }, mitglied), "Mitglied ohne Leitung: kein Antrag")
T.eq(st.hkAngebot, nil, "nichts angelegt")
T.ok(not aktion("hk_antrag", { zweck = 9, betrag = 100000, jahre = 10 }), "unbekannter Zweck")
T.ok(not aktion("hk_antrag", { zweck = 2, betrag = 100000, jahre = 10 }), "Zweck Maschinen: dafuer gibt es die Raten im Kauffenster")
T.ok(not aktion("hk_antrag", { zweck = 1, betrag = 123456, jahre = 10 }), "Betrag nicht aus der Liste")
T.ok(not aktion("hk_antrag", { zweck = 1, betrag = 100000, jahre = 7 }), "Laufzeit nicht aus der Liste")
T.ok(not aktion("hk_antrag", { zweck = 1, betrag = 1 / 0, jahre = 10 }), "unendlich")
T.eq(st.hkAngebot, nil, "immer noch nichts"); T.eq(f1.money, 500000, "nichts gebucht")
HW.settings.setOn("B9", false)
T.ok(not aktion("hk_antrag", { zweck = 1, betrag = 100000, jahre = 10 }), "Baustein aus: kein Antrag")
T.ok(hat("hw_bankv_hk_aus"), "mit Grund")
HW.settings.setOn("B9", true)

-- ------------------------------------------------------------------ Angebot und Annahme
setup()
T.ok(aktion("hk_antrag", { zweck = 1, betrag = 100000, jahre = 10 }), "Antrag angenommen")
local a = K.angebot(st)
T.ok(a ~= nil and a.betrag == 100000 and a.monate == 120 and a.zweck == 1, "Angebot wie beantragt")
T.ok(brief("hw_bankv_hk_antwort_zusage") ~= nil, "Antwort in der Bankpost")
local fenster = hat("hw_bankv_hk_antwort_zusage")
T.ok(fenster ~= nil and fenster.event.stufe == "fenster", "und als Fenster beim Anfrager")
T.eq(f1.money, 500000, "noch nichts ausgezahlt"); T.eq(anzahlKredite(), 0, "noch kein Kredit")
T.ok(a.gebuehr > 0 and a.gedeckt == 100000 and a.ungedeckt == 0, "Gebuehr " .. a.gebuehr .. ", voll gedeckt")
T.ok(not aktion("hk_annehmen", {}, mitglied), "Mitglied ohne Leitung nimmt nicht an")
local rate, gebuehr = a.rate, a.gebuehr
T.ok(aktion("hk_annehmen"), "angenommen")
T.eq(f1.money, 500000 + 100000 - gebuehr, "ausgezahlt, Gebuehr abgebucht")
local loan = kredit()
T.ok(loan ~= nil and loan.amount == 100000 and loan.type == 1 and loan.duration == 120, "Kredit steht in BankCredits Verwaltung")
T.ok(math.abs(loan.monthlyPayment - rate) < 1, "mit der angebotenen Rate: " .. loan.monthlyPayment .. " / " .. rate)
T.near(loan.interestRate, a.zins100 / 100, "und dem angebotenen Zins")
local kr = st.kredite[loan.id]
T.ok(kr ~= nil and kr.hk == 1 and kr.zweck == 1 and kr.gebuehr == gebuehr, "unsere Angaben dazu")
T.eq(st.hkAngebot, nil, "Angebot verbraucht")
T.eq(B.hkFreigabe, nil, "Freigabe wieder geschlossen")
T.ok(brief("hw_bankv_hk_ausgezahlt") ~= nil, "Brief zur Auszahlung")
T.ok(not aktion("hk_annehmen"), "ein zweites Mal gibt es nicht"); T.ok(hat("hw_bankv_hk_kein_angebot"), "mit Grund")
T.eq(anzahlKredite(), 1, "genau ein Kredit")

-- Gegenangebot: es laesst sich genau so annehmen
setup(8000, 2)
local gefunden = false
for _, betrag in ipairs(K.BETRAEGE) do
    st.hkAngebot = nil
    conn.sent = {}
    aktion("hk_antrag", { zweck = 1, betrag = betrag, jahre = 3 })
    if st.hkAngebot ~= nil and (st.hkAngebot.betrag ~= betrag or st.hkAngebot.monate ~= 36) then gefunden = true break end
end
T.ok(gefunden, "ein Gegenangebot laesst sich erzeugen")
if gefunden then
    T.ok(hat("hw_bankv_hk_antwort_gegen"), "als Gegenangebot benannt")
    local soll = st.hkAngebot.betrag
    local vorher = f1.money
    T.ok(aktion("hk_annehmen"), "das Gegenangebot laesst sich annehmen")
    T.ok(f1.money > vorher and kredit() ~= nil and kredit().amount == soll, "genau dieser Betrag")
end
-- Ablehnung: nichts liegen lassen, Grund in Worten
setup()
st.mahn.stufe = 2
T.ok(not aktion("hk_antrag", { zweck = 1, betrag = 100000, jahre = 10 }), "Mahnung offen: abgelehnt")
T.eq(st.hkAngebot, nil, "kein Angebot"); T.ok(brief("hw_bankv_hk_antwort_nein") ~= nil, "Ablehnung in der Bankpost")
-- zwischen Angebot und Annahme geaendert
setup()
aktion("hk_antrag", { zweck = 1, betrag = 100000, jahre = 10 })
st.mahn.stufe = 2
T.ok(not aktion("hk_annehmen"), "Lage geaendert: nicht ausgezahlt"); T.ok(hat("hw_bankv_hk_f_geaendert"), "mit Grund")
T.eq(f1.money, 500000, "nichts gebucht"); T.eq(anzahlKredite(), 0, "kein Kredit")
-- Kasse der Bank leer
setup()
aktion("hk_antrag", { zweck = 1, betrag = 100000, jahre = 10 })
mgr.ledger.totalOutstanding = 5000000
T.ok(not aktion("hk_annehmen"), "Kasse voll: nicht ausgezahlt"); T.ok(hat("hw_bankv_hk_bank_voll"), "mit Grund")
T.eq(f1.money, 500000, "nichts gebucht"); T.eq(B.hkFreigabe, nil, "Freigabe geschlossen")
-- verwerfen und verfallen
setup()
aktion("hk_antrag", { zweck = 1, betrag = 100000, jahre = 10 })
T.ok(aktion("hk_verwerfen"), "verwerfen"); T.eq(st.hkAngebot, nil, "weg")
aktion("hk_antrag", { zweck = 1, betrag = 100000, jahre = 10 })
Stub.nextMonth(1)
T.eq(st.hkAngebot, nil, "nicht angenommen: mit dem Monatswechsel verfallen"); T.ok(brief("hw_bankv_hk_verfallen") ~= nil, "Brief")
T.eq(anzahlKredite(), 0, "kein Kredit")

-- ------------------------------------------------------------------ Rate, Sondertilgung, Abloesen (kostenlos)
setup()
aktion("hk_antrag", { zweck = 1, betrag = 100000, jahre = 10 }); aktion("hk_annehmen")
loan = kredit()
rate = loan.monthlyPayment
local rest = loan.restAmount
Stub.nextMonth(1)
T.ok(loan.restAmount < rest, "die Monatsrate tilgt"); rest = loan.restAmount
local geld = f1.money
T.ok(aktion("hk_sonder", { id = loan.id, betrag = 10000 }), "Sondertilgung")
T.near(f1.money, geld - 10000, "genau der Betrag, keine Gebuehr")
T.near(loan.restAmount, rest - 10000, "Restschuld sinkt"); T.near(loan.monthlyPayment, rate, "Rate bleibt")
T.eq(g_currentMission.bankSettings.earlyRepaymentPenalty, 3.0, "BankCredits Einstellung bleibt wie sie war")
T.ok(not aktion("hk_sonder", { id = loan.id, betrag = 0 }), "0: nichts")
T.ok(not aktion("hk_sonder", { id = 999, betrag = 1000 }), "unbekannter Kredit: nichts")
T.ok(not aktion("hk_sonder", { id = loan.id, betrag = 1000 }, mitglied), "ohne Recht 'Geld ueberweisen': nichts")
f1.money = 100
T.ok(not aktion("hk_abloesen", { id = loan.id }), "ohne Guthaben nicht"); T.ok(hat("hw_bankv_hk_geld"), "mit Grund")
f1.money = 500000
local getilgt = st.getilgt or 0
rest = loan.restAmount
T.ok(aktion("hk_abloesen", { id = loan.id }), "abloesen")
T.near(f1.money, 500000 - rest, "genau die Restschuld"); T.ok(loan.paidOff, "erledigt")
T.eq(st.getilgt, getilgt + 1, "zaehlt als getilgt"); T.ok(brief("hw_bankv_hk_abbezahlt") ~= nil, "Brief")

-- ------------------------------------------------------------------ alte Kreditlinie: nur zurueck und schliessen
setup()
local linie = Bank.kredit(1, 100000, 0, 8.5, 3)
linie.restAmount = 20000
T.ok(aktion("hk_linie_zurueck", { id = linie.id, betrag = 5000 }), "zurueckzahlen")
T.eq(linie.restAmount, 15000, "gezogen sinkt"); T.eq(f1.money, 495000, "vom Konto")
T.ok(not aktion("hk_sonder", { id = linie.id, betrag = 1000 }), "Sondertilgung ist nichts fuer Linien")
T.ok(aktion("hk_linie_schliessen", { id = linie.id }), "schliessen zahlt den Rest und macht zu")
T.ok(linie.paidOff, "Linie geschlossen"); T.eq(f1.money, 480000, "Rest vom Konto")

-- ------------------------------------------------------------------ BankCredits eigener Antrag
setup()
offen = {}
Stub.BC.BankFrame:onClickNewLoan()
T.eq(#offen, 0, "BankCredits Assistent geht nicht auf, solange unsere Bank die Hofkredite macht")
HW.settings.setOn("B9", false)
Stub.BC.BankFrame:onClickNewLoan()
T.eq(#offen, 1, "Baustein aus: BankCredit wie gewohnt")
HW.settings.setOn("B9", true)

-- ------------------------------------------------------------------ BankCredits eigene Menueseite
setup()
T.ok(not B.alteSeite(), "ohne Menue passiert nichts")
local seite, andere, gezeichnet = {}, {}, 0
Stub.BC.BankCredit = { frame = seite }
g_inGameMenu = { pageEnablingPredicates = { [seite] = function() return true end, [andere] = function() return true end }, updatePages = function() gezeichnet = gezeichnet + 1 end }
T.ok(B.alteSeite(), "Seite gefunden"); T.eq(gezeichnet, 0, "das geschlossene Menue wird nicht neu aufgebaut, sonst haengt der Spieler in der Karte")
local frage = g_inGameMenu.pageEnablingPredicates
T.eq(frage[seite](), false, "alte Bank-Seite ausgeblendet"); T.eq(frage[andere](), true, "andere Seiten bleiben")
local vorher = frage[seite]; T.ok(B.alteSeite(), "zweiter Aufruf"); T.ok(frage[seite] == vorher, "nicht doppelt eingehaengt")
HW.settings.setOn("B9", false); T.eq(frage[seite](), true, "Baustein aus: Seite wieder da"); HW.settings.setOn("B9", true)
B.alteSeiteFertig = nil; g_inGameMenu = { pageEnablingPredicates = {} }
T.ok(not B.alteSeite(), "Seite nicht angemeldet: bleibt sichtbar, kein Fehler")
g_inGameMenu = nil; Stub.BC.BankCredit = nil

-- ------------------------------------------------------------------ Anzeige
local function einJahr()
    for _ = 1, 12 do Bank.einnahme(1, 40000); Stub.nextMonth(1) end
end
setup()
T.ok(aktion("hk_antrag", { zweck = 3, betrag = 50000, jahre = 3 }) and aktion("hk_annehmen"), "erstes Darlehen (Betriebsmittel, ohne Zweckbindung)")
einJahr()
T.ok(aktion("hk_antrag", { zweck = 1, betrag = 100000, jahre = 10 }), "nach einem Jahr: Aufstocken geht")
linie = Bank.kredit(1, 100000, 0, 8.5, 3); linie.restAmount = 3000
HW.menu.client[1] = HW.codec.decode(HW.menu.encode(1))
local titel, texte = {}, {}
for _, e in ipairs(HW.menu.entries(1, "bank", false)) do
    titel[#titel + 1] = e.titel
    for _, row in ipairs(e.rows or {}) do texte[#texte + 1] = tostring(row.c1) .. "|" .. tostring(row.c2) .. "|" .. tostring(row.c3) end
    for _, x in ipairs(e.actions or {}) do texte[#texte + 1] = tostring(x.titel) .. "|" .. tostring(x.folge) end
    texte[#texte + 1] = tostring(e.titel) .. "|" .. tostring(e.status) .. "|" .. tostring(e.desc)
end
local alle = table.concat(texte, "\n")
T.ok(string.find(table.concat(titel, "|"), "Neues Hofdarlehen", 1, true) ~= nil, "Eintrag Neues Hofdarlehen")
T.ok(string.find(table.concat(titel, "|"), "Angebot der Bank", 1, true) ~= nil, "Eintrag Angebot")
T.ok(string.find(table.concat(titel, "|"), "Hofdarlehen Nr. 1", 1, true) ~= nil, "je Kredit ein Eintrag: " .. table.concat(titel, "|"))
T.ok(string.find(table.concat(titel, "|"), "Kreditlinie Nr. 2", 1, true) ~= nil, "die Linie als solche benannt")
T.ok(string.find(alle, "Missing", 1, true) == nil, "kein fehlender Text")
T.ok(string.find(alle, "hw_", 1, true) == nil, "kein roher Schluessel: " .. (string.match(alle, "[^\n]*hw_[^\n]*") or ""))
T.ok(string.find(alle, "%s", 1, true) == nil and string.find(alle, "%d", 1, true) == nil, "kein offener Platzhalter")
T.ok(string.find(alle, "Restschuld nach 1 Jahr|", 1, true) ~= nil, "Tilgungsplan mit Jahreszahl")

-- ------------------------------------------------------------------ Speichern und Laden
setup()
aktion("hk_antrag", { zweck = 3, betrag = 100000, jahre = 3 }); aktion("hk_annehmen")
einJahr()
aktion("hk_antrag", { zweck = 1, betrag = 150000, jahre = 10 })
local angebot, id = st.hkAngebot, kredit().id
local k0 = st.kredite[id]
T.ok(angebot ~= nil, "Angebot offen")
neuLaden()
T.ok(st.hkAngebot ~= nil and st.hkAngebot.betrag == angebot.betrag and st.hkAngebot.rate == angebot.rate
    and st.hkAngebot.zins100 == angebot.zins100 and st.hkAngebot.zweck == angebot.zweck, "Angebot geladen")
local k1 = st.kredite[id]
T.ok(k1 ~= nil and k1.hk == 1 and k1.zweck == k0.zweck and k1.gedeckt == k0.gedeckt and k1.gebuehr == k0.gebuehr, "Angaben zum Kredit geladen")

-- ------------------------------------------------------------------ Dauerlauf: 60 Monate, fester Startwert
local saat = 4711
local function wuerfel(n)                      -- kleiner eigener Zufall: jeder Lauf ist gleich
    saat = (saat * 75 + 74) % 65537
    return (math.floor(saat / 16) % n) + 1
end
local function waehle(liste) return liste[wuerfel(#liste)] end

setup(40000, 3)
local start, extern = f1.money, 0
f1.booked = {}
local function setzeGeld(neu)                  -- Geld, das der Test selbst bewegt (Ernte, Ausgaben)
    extern = extern + (neu - f1.money)
    f1.money = neu
end
local fehler, gezaehlt = {}, { hk = 0, fz = 0, sonder = 0, abloesen = 0, rueckstand = 0, geladen = 0, still = 0, stufe = 0 }
local function pruefe(wo)
    local function nein(text) if #fehler < 8 then fehler[#fehler + 1] = wo .. ": " .. text end end
    for _, f in ipairs(st.fz or {}) do
        if not (f.rest >= 0) then nein("Restsumme negativ " .. tostring(f.rest)) end
        if not ((f.rueck or 0) >= 0) then nein("Rueckstand negativ") end
        if (f.rueck or 0) > f.rest + 0.5 then nein("Rueckstand " .. f.rueck .. " groesser als Restsumme " .. f.rest) end
        if (f.rueckZins or 0) > (f.rueck or 0) + 0.5 then nein("Verzugsanteil groesser als Rueckstand") end
        if not (f.rate > 0) then nein("Rate " .. tostring(f.rate)) end
        if f.rest == 0 then nein("bezahlter Vertrag noch da") end
    end
    for _, loan in pairs(B.kredite(1, mgr.repository)) do
        if not (loan.restAmount >= 0) then nein("Kredit-Rest negativ") end
        if loan.paidOff and loan.restAmount ~= 0 then nein("erledigter Kredit mit Rest") end
        if loan.restAmount > loan.amount + 0.5 then nein("Kredit-Rest ueber dem Betrag") end
    end
    local stufe = V.stufe(st)
    if stufe < 0 or stufe > 5 then nein("Mahnstufe " .. stufe) end
    if f1.money ~= f1.money or math.abs(f1.money) > 1e9 then nein("Konto kaputt") end
    local gebucht = 0
    for _, b in ipairs(f1.booked) do gebucht = gebucht + b.amount end
    if math.abs(f1.money - (start + extern + gebucht)) > 1 then
        nein(string.format("Geld verschwunden oder erfunden: Konto %.2f, erwartet %.2f", f1.money, start + extern + gebucht))
    end
    if B.hkFreigabe ~= nil then nein("Freigabe blieb offen") end
    if HW.vehicles.vorschuss.liste[1] ~= nil then nein("Vorschuss blieb offen") end
end

local function zug(nr)
    local was = wuerfel(12)
    if was == 1 then
        if aktion("hk_antrag", { zweck = waehle(K.ZWECKE), betrag = waehle({ 25000, 50000, 100000, 250000 }), jahre = waehle(K.JAHRE) }) and wuerfel(3) > 1 then
            if aktion("hk_annehmen") then gezaehlt.hk = gezaehlt.hk + 1 end
        end
    elseif was == 2 or was == 3 then
        local ok = aktion("fz_antrag", { xml = XML, anzahlung = waehle({ 0, 20, 30, 50 }), monate = waehle({ 12, 24, 48 }), cfg = {} })
        if ok then gezaehlt.fz = gezaehlt.fz + 1 end
    elseif was == 4 then
        local loan = kredit()
        if loan ~= nil and aktion("hk_sonder", { id = loan.id, betrag = waehle({ 1000, 5000, 25000 }) }) then gezaehlt.sonder = gezaehlt.sonder + 1 end
    elseif was == 5 then
        local f = (st.fz or {})[1]
        if f ~= nil and aktion("fz_sonder", { id = f.id, betrag = waehle({ 1000, 5000, 25000 }) }) then gezaehlt.sonder = gezaehlt.sonder + 1 end
    elseif was == 6 then
        local loan, f = kredit(), (st.fz or {})[1]
        if loan ~= nil and wuerfel(2) == 1 then
            if aktion("hk_abloesen", { id = loan.id }) then gezaehlt.abloesen = gezaehlt.abloesen + 1 end
        elseif f ~= nil then
            if aktion("fz_abloesen", { id = f.id }) then gezaehlt.abloesen = gezaehlt.abloesen + 1 end
        end
    elseif was == 7 then
        if aktion("fz_rueckstand", {}) then gezaehlt.rueckstand = gezaehlt.rueckstand + 1 end
    elseif was == 8 then
        local f = (st.fz or {})[1]
        if f ~= nil then aktion(waehle({ "fz_pause", "fz_strecken", "fz_rueckgabe" }), { id = f.id }) end
    else
        setzeGeld(f1.money + waehle({ 2000, 10000, 30000, 80000 }))
        Bank.einnahme(1, waehle({ 0, 5000, 40000 }))
    end
    pruefe("Monat " .. nr .. " Zug " .. was)
end

for nr = 1, 60 do
    Bank.einnahme(1, 30000)                                          -- der Hof erntet
    if nr % 14 >= 9 then setzeGeld(-9000 - wuerfel(30000)) end      -- schlechte Monate: Konto tief im Minus
    zug(nr); zug(nr)
    local altStufe = V.stufe(st)
    Stub.nextMonth(1)
    pruefe("Monatswechsel " .. nr)
    if V.stufe(st) > altStufe then gezaehlt.stufe = gezaehlt.stufe + 1 end
    if nr == 30 then
        local vorher = { fz = #(st.fz or {}), rest = F.restSumme(1), stufe = V.stufe(st), kredite = anzahlKredite(), geld = f1.money }
        local buchungen = f1.booked
        neuLaden()
        g_farmlandManager = { getFarmlands = function() return { [1] = { id = 1, price = 400000 } } end, getFarmlandOwner = function() return 1 end }
        HW.settings.setOn("B4", false)
        Bank.ohneGebuehr()
        f1.money, f1.booked = vorher.geld, buchungen
        gezaehlt.geladen = 1
        T.eq(#(st.fz or {}), vorher.fz, "Dauerlauf: Finanzierungen nach dem Laden")
        T.near(F.restSumme(1), vorher.rest, "Dauerlauf: Restschuld nach dem Laden")
        T.eq(V.stufe(st), vorher.stufe, "Dauerlauf: Mahnstufe nach dem Laden")
        T.eq(anzahlKredite(), vorher.kredite, "Dauerlauf: Hofkredite nach dem Laden")
    end
end
T.eq(table.concat(fehler, " / "), "", "Dauerlauf: Geld- und Restschuld-Regeln halten in jedem Zug")
T.ok(gezaehlt.geladen == 1, "Dauerlauf: einmal gespeichert und geladen")
T.ok(gezaehlt.hk >= 1 and gezaehlt.fz >= 2, "Dauerlauf: es wurde wirklich etwas abgeschlossen (" .. gezaehlt.hk .. " Hofkredite, " .. gezaehlt.fz .. " Finanzierungen)")
T.ok(gezaehlt.sonder + gezaehlt.abloesen >= 2 and gezaehlt.stufe >= 1, "Dauerlauf: auch zurueckgezahlt (" .. (gezaehlt.sonder + gezaehlt.abloesen)
    .. ") und gemahnt (" .. gezaehlt.stufe .. ")")
T.ok(not T.logHas("wirft"), "Dauerlauf: kein Haken und keine Aktion hat geworfen")
