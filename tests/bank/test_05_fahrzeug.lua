-- Bank: Fahrzeugfinanzierung (B9) - eigene Zusage, getrennt vom Hofkredit gefuehrt, mit Haushaltspruefung des
-- ganzen Hofs. Die Regel wird nicht angezeigt: nur Ergebnis, grobe Begruendung, was stattdessen ginge.
local B, R, mgr, f1, st
local function setup(o)
    reloadMod(o or {})
    Stub.start()
    B, R, mgr, f1 = HWBank, HWBankRegeln, Bank.mgr(), Bank.farm(1)
    HW.settings.setOn("B4", false)
    Bank.ohneEinfuehrung()
    Stub.assets[1] = 100000
    st = B.hof(1)
    Bank.kunde(1, 200000, 2)        -- genug Einnahmen: die Auslastung steht den Tests des alten Fahrzeugkredits nicht im Weg
end
local function aktion(farmId, name, args) return HW.net.runAction("bank", name, args or {}, farmId, false, nil) end
local function fahrzeug(uid, name) return { uniqueId = uid, getFullName = function() return name end } end

-- ------------------------------------------------------------------ Zusage: das Fahrzeug sichert einen Teil selbst
setup()
T.ok(not mgr.loanService:canDisburse(1, 150000, 1, 60).ok, "als Hofkredit gaebe es 150.000 nicht (Sicherheiten 100.000)")
T.ok(aktion(1, "fahrzeugkredit", { betrag = 150000, jahre = 5 }), "Aktion angenommen")
T.eq(st.antwort, "hw_bank_antwort_fzk_ja", "Finanzierung zugesagt")
T.eq(B.fzAntrag, nil, "der Sonderfall fuer die Sicherheiten gilt nur waehrend der Pruefung")
T.eq(f1.money, 250000, "das Geld ist auf dem Konto (der Kauf im Laden scheitert sonst schon am Client)")
local loan = mgr.repository:getById(1)
T.ok(loan ~= nil and loan.farmId == 1, "BankCredit fuehrt den Kredit"); T.eq(loan.amount, 150000, "Betrag"); T.eq(loan.duration, 60, "5 Jahre")
local kr = st.kredite[loan.id]
T.ok(kr.fz, "bei Hofwirtschaft als Fahrzeugkredit markiert"); T.eq(kr.bis, HW.month() + 1, "Zusage gilt einen Monat"); T.eq(kr.uid, nil, "noch kein Fahrzeug")
local zeile = Bank.zeile(B.zeilenKonto(1), "hw_bank_row_fzk_zusage")
T.eq(zeile.a, 150000, "Anzeige: offene Zusage"); T.eq(zeile.b, "2", "Anzeige: Frist in Monaten (bis zum uebernaechsten Monatswechsel)")
aktion(1, "fahrzeugkredit", { betrag = 20000, jahre = 3 })
T.eq(st.antwort, "hw_bank_antwort_fzk_offen", "nur eine offene Zusage je Hof"); T.eq(mgr.repository:getById(2), nil, "kein zweiter Kredit")

-- Kauf bindet die Zusage an das Fahrzeug
T.eq(HW.vehicles.fireBought(0, fahrzeug("vorschau", "Vorschau"), 160000), 1, "Zuhoerer laeuft")
T.eq(kr.uid, nil, "Vorschau-Fahrzeug (Hof 0) zaehlt nicht")
HW.vehicles.fireBought(1, fahrzeug("klein", "Gewicht"), 2000)
T.eq(kr.uid, nil, "ein Kleinkauf verbraucht die Zusage nicht")
HW.vehicles.fireBought(2, fahrzeug("fremd", "Fremder Traktor"), 160000)
T.eq(kr.uid, nil, "Kauf eines anderen Hofs zaehlt nicht")
local drescher = fahrzeug("veh-77", "Claas Trion 750")
g_currentMission.vehicleSystem.vehicles = { drescher }
HW.vehicles.fireBought(1, drescher, 160000)
T.eq(kr.uid, "veh-77", "Zusage an das gekaufte Fahrzeug gebunden"); T.eq(kr.name, "Claas Trion 750", "Name gemerkt"); T.eq(kr.bis, 0, "Frist erledigt")
zeile = Bank.zeile(B.zeilenKonto(1), "hw_bank_row_fzk")
T.eq(zeile.a, "Claas Trion 750", "Anzeige: Fahrzeugkredit mit Namen"); T.eq(zeile.b, 150000, "Restschuld"); T.eq(zeile.c, "60", "Restlaufzeit")
T.eq(Bank.zeile(B.zeilenKonto(1), "hw_bank_row_hofkredite"), nil, "kein Hofkredit: getrennt gefuehrt")
local hof = Bank.kredit(1, 30000, 24)
T.eq(Bank.zeile(B.zeilenKonto(1), "hw_bank_row_hofkredite").b, 30000, "Hofkredite stehen als eigene Zeile daneben")
-- Faelligkeiten kennzeichnen finanzierte Fahrzeuge
local faellig = HW.due.collect(1)
local fz, hofRate = nil, nil
for _, z in ipairs(faellig) do
    if z.monat == HW.month() + 1 and z.text == "hw_bank_due_fzraten" then fz = z end
    if z.monat == HW.month() + 1 and (z.text == "hw_bank_due_raten" or z.text == "hw_bank_due_rate_1") then hofRate = z end
end
T.eq(fz.betrag, -R.round(loan.monthlyPayment), "Faelligkeit: Rate des Fahrzeugkredits"); T.eq(fz.kenn, "fahrzeug", "gekennzeichnet")
T.eq(hofRate.betrag, -R.round(hof.monthlyPayment), "Faelligkeit: Hofkredit getrennt")
-- Raten zaehlen fuer die Zahlungshistorie wie bei jedem Kredit
Stub.nextMonth(2)
T.eq(kr.raten, 2, "zwei Raten gezaehlt"); T.ok(kr.fz, "bleibt Fahrzeugkredit")

-- Verkauf: Erloes geht zuerst an die Bank, ohne Vorfaelligkeitsgebuehr; der Rest laeuft als normaler Kredit
local rest = loan.restAmount
local geld = f1.money
T.eq(Stub.bcPenalty, nil, "BankCredit nimmt 3 % Vorfaelligkeitsgebuehr (Vorgabe)")
HW.vehicles.fireSold(1, drescher, 90000)
T.near(loan.restAmount, rest - 90000, "90.000 getilgt")
T.eq(f1.money, geld - 90000, "es kostet genau die Tilgung - BankCredits Gebuehr (2.700) wurde erstattet")
T.ok(not kr.fz, "Rest laeuft als normaler Kredit weiter"); T.eq(kr.uid, nil, "Fahrzeug-Kennung geloest")
T.eq(Bank.zeile(B.zeilenKonto(1), "hw_bank_row_fzk"), nil, "kein Fahrzeugkredit mehr in der Anzeige")
T.ok(T.logHas("Fahrzeug zu Kredit 1 verkauft"), "steht im Log")
HW.vehicles.fireSold(1, drescher, 5000)
T.near(loan.restAmount, rest - 90000, "ein zweiter Verkauf desselben Fahrzeugs bucht nichts mehr")

-- Verkauf loest den Kredit ganz ab
setup()
aktion(1, "fahrzeugkredit", { betrag = 60000, jahre = 3 })
local ladewagen = fahrzeug("veh-9", "Ladewagen")
HW.vehicles.fireBought(1, ladewagen, 60000)
loan = mgr.repository:getById(1)
geld = f1.money
HW.vehicles.fireSold(1, ladewagen, 80000)
T.ok(loan.paidOff, "Erloes groesser als die Restschuld: Kredit abgeloest")
T.eq(f1.money, geld - 60000, "nur die Restschuld geht an die Bank, ohne Gebuehr")
Stub.nextMonth(1)
T.eq(st.score, 50, "sofort abgeloest: kein Schub fuer die Zahlungshistorie")

-- Zusage ohne Kauf laeuft ab: der Kredit wird ein normaler Hofkredit
setup()
aktion(1, "fahrzeugkredit", { betrag = 60000, jahre = 3 })
kr = st.kredite[1]
Stub.nextMonth(1)
T.ok(kr.fz and kr.bis > 0, "nach einem Monatswechsel gilt die Zusage noch")
local frist = nil
for _, z in ipairs(HW.due.collect(1)) do
    if z.text == "hw_bank_due_zusage" then frist = z end
end
T.eq(frist.monat, HW.month() + 1, "Faelligkeit: Zusage laeuft am naechsten Monatswechsel ab")
Stub.nextMonth(1)
T.ok(not kr.fz, "abgelaufen: normaler Hofkredit"); T.ok(T.logHas("Finanzierungszusage ohne Kauf abgelaufen"), "steht im Log")
aktion(1, "fahrzeugkredit", { betrag = 20000, jahre = 3 })
T.eq(st.antwort, "hw_bank_antwort_fzk_ja", "danach ist eine neue Zusage moeglich")

-- ------------------------------------------------------------------ Ablehnungen: Grund in Alltagssprache, was ginge
setup()
Bank.kunde(1, 5000, 2)
aktion(1, "fahrzeugkredit", { betrag = 150000, jahre = 5 })
T.eq(st.antwort, "hw_bank_antwort_fzk_laufzeit", "Raten zu hoch, aber mit laengerer Laufzeit ginge es")
T.eq(mgr.repository:getById(1), nil, "kein Kredit ausgezahlt"); T.eq(f1.money, 100000, "nichts gebucht")
aktion(1, "fahrzeugkredit", { betrag = 150000, jahre = 20 })
T.eq(st.antwort, "hw_bank_antwort_fzk_ja", "mit 20 Jahren klappt es wirklich")
setup()
Bank.kunde(1, 5000, 2)
Stub.assets[1] = 2000000
Bank.kredit(1, 400000, 240)             -- wer schon einen grossen Hofkredit hat ...
B.akte.auffrischen(1)
aktion(1, "fahrzeugkredit", { betrag = 200000, jahre = 5 })
T.eq(st.antwort, "hw_bank_antwort_fzk_betrag", "... bekommt nicht einfach noch einen 200.000-Euro-Drescher")
T.eq(f1.money, 100000, "nichts gebucht")
Bank.kunde(1, 100000, 2)
aktion(1, "fahrzeugkredit", { betrag = 200000, jahre = 5 })
T.eq(st.antwort, "hw_bank_antwort_fzk_ja", "nimmt der Hof genug ein, geht derselbe Kredit")
setup()
aktion(1, "fahrzeugkredit", { betrag = 400000, jahre = 5 })
T.eq(st.antwort, "hw_bank_antwort_fzk_sicherheit", "Sicherheiten reichen nicht")
aktion(1, "fahrzeugkredit", { betrag = 160000, jahre = 5 })
T.eq(st.antwort, "hw_bank_antwort_fzk_sicherheit", "BankCredit wuerde nur die Haelfte auszahlen (Risiko kritisch): lieber ablehnen")
T.eq(mgr.repository:getById(1), nil, "keine halbe Auszahlung")
st.mahn.stufe = 2
aktion(1, "fahrzeugkredit", { betrag = 50000, jahre = 5 })
T.eq(st.antwort, "hw_bank_antwort_fzk_sperre", "Kreditsperre")
st.mahn.stufe = 0
aktion(1, "fahrzeugkredit", { betrag = 100, jahre = 5 }); T.eq(st.antwort, "hw_bank_antwort_fzk_eingabe", "Betrag zu klein")
aktion(1, "fahrzeugkredit", { betrag = 50000, jahre = 30 }); T.eq(st.antwort, "hw_bank_antwort_fzk_eingabe", "Laufzeit zu lang")
aktion(1, "fahrzeugkredit", {}); T.eq(st.antwort, "hw_bank_antwort_fzk_eingabe", "ohne Betrag")
HW.settings.setOn("B9", false)
aktion(1, "fahrzeugkredit", { betrag = 50000, jahre = 5 }); T.eq(st.antwort, "hw_bank_antwort_aus", "B9 aus: keine Fahrzeugfinanzierung")
T.eq(B.fzAntrag, nil, "kein haengender Sonderfall")
-- BankCredit wirft mitten in der Pruefung: Sonderfall wird trotzdem aufgeraeumt
setup()
local orig = mgr.loanService.repository
mgr.loanService.repository = nil
aktion(1, "fahrzeugkredit", { betrag = 50000, jahre = 5 })
mgr.loanService.repository = orig
T.eq(B.fzAntrag, nil, "Fehler in der Pruefung: Sonderfall aufgeraeumt"); T.eq(f1.money, 100000, "nichts gebucht")

-- ------------------------------------------------------------------ Regel nicht anzeigen (MODULE-ANLEITUNG 7.2)
local texte = g_i18n.texts["FS25_Hofwirtschaft"]
local geprueft = 0
for key, text in pairs(texte) do
    if string.sub(key, 1, 20) == "hw_bank_antwort_fzk_" or string.sub(key, 1, 22) == "hw_bank_antwort_dispo_" then
        T.ok(string.find(text, "%d") == nil, "Antworttext nennt keine Zahl: " .. key)
        geprueft = geprueft + 1
    end
end
T.ok(geprueft >= 14, "alle Antworttexte geprueft (" .. geprueft .. ")")
for key, text in pairs(texte) do
    if string.sub(key, 1, 8) == "hw_bank_" then
        local klein = string.lower(text)
        T.ok(string.find(klein, "40 %", 1, true) == nil and string.find(klein, "quote", 1, true) == nil
            and string.find(klein, "einnahmen laut bank", 1, true) == nil and string.find(klein, "freie rate", 1, true) == nil,
            "Text verraet die Haushaltsregel nicht: " .. key)
    end
end
