-- Bank: Faelligkeiten und Ampel (B12), Steuer-Vorwarnung, Menue-Zustand, Abbau, Betrieb ohne BankCredit
local B, R, mgr, f1, st
local function setup(o)
    reloadMod(o or {})
    Stub.start()
    B, R, mgr, f1 = HWBank, HWBankRegeln, Bank.mgr(), Bank.farm(1)
    HW.settings.setOn("B4", false)
    Bank.ohneEinfuehrung()
    st = B.hof(1)
end
local function due(farmId, text, monat)
    for _, z in ipairs(HW.due.collect(farmId)) do
        -- ein einzelner Hofkredit hat seit 0.3.93 einen eigenen Text (Einzahl)
        local t = z.text == "hw_bank_due_rate_1" and "hw_bank_due_raten" or z.text
        if t == text and (monat == nil or z.monat == monat) then return z end
    end
    return nil
end

-- ------------------------------------------------------------------ Faelligkeiten der Kredite
setup()
local jetzt = HW.month()
T.eq(#HW.due.collect(1), 0, "ohne Kredit und ohne Minus: nichts faellig")
local kurz = Bank.kredit(1, 12000, 2, 0)            -- 2 Raten zu 6.000
local lang = Bank.kredit(1, 60000, 60, 0)           -- Rate 1.000
T.eq(due(1, "hw_bank_due_raten", jetzt + 1).betrag, -7000, "naechster Monatswechsel: beide Raten")
T.eq(due(1, "hw_bank_due_raten", jetzt + 1).a, "2", "zwei Hofkredite"); T.eq(due(1, "hw_bank_due_raten", jetzt + 1).modul, "bank", "Zeile gehoert dem Bank-Modul")
T.eq(due(1, "hw_bank_due_raten", jetzt + 2).betrag, -7000, "uebernaechster: beide")
T.eq(due(1, "hw_bank_due_raten", jetzt + 3).betrag, -1000, "danach ist der kurze Kredit getilgt")
T.eq(due(1, "hw_bank_due_raten", jetzt + 4), nil, "nur die naechsten drei Monate")
local bullet = Bank.kredit(1, 40000, 2, 6, 2)       -- endfaellig: Zins 200, am Ende 40.000 dazu
T.eq(due(1, "hw_bank_due_raten", jetzt + 1).betrag, -7200, "endfaelliger Kredit: erst nur Zins")
T.eq(due(1, "hw_bank_due_raten", jetzt + 2).betrag, -47200, "Schlussrate mit Tilgung")
bullet.paidOff = true
local linie = Bank.kredit(1, 100000, 0, 9, 3)
linie.restAmount = 20000
T.eq(due(1, "hw_bank_due_raten", jetzt + 1).betrag, -7150, "Kreditlinie: Zins auf den gezogenen Betrag (150)")
linie.paidOff = true
T.eq(#HW.due.collect(2), 0, "Hof 2: nichts faellig")

-- Uebersicht: diesen Monat, naechste 3 Monate, Ampel
local function uebersicht() return B.zeilenLiquiditaet(1) end
local function betrag(key)                          -- Wert rechts: Summe ohne Vorzeichen, die Richtung sagt die Zeile
    local z = Bank.zeile(uebersicht(), key)
    return z ~= nil and z.w.geld or nil
end
T.eq(betrag("hw_bank_row_faellig_monat"), 7000, "diesen Monat faellig")
T.eq(betrag("hw_bank_row_faellig_3"), 15000, "naechste 3 Monate")
local ampel = Bank.zeile(uebersicht(), "hw_bank_row_ampel_gruen")
T.ok(ampel ~= nil, "100.000 auf dem Konto: gruen"); T.eq(ampel.a, 85000, "Rest nach 3 Monaten"); T.eq(ampel.stil, "ok", "Stil ok")
Bank.setzeKonto(1, 17000)
ampel = Bank.zeile(uebersicht(), "hw_bank_row_ampel_gelb")
T.ok(ampel ~= nil, "17.000 bei 15.000 Abfluss: knapp"); T.eq(ampel.a, 2000, "Rest 2.000"); T.eq(ampel.stil, "warn", "Stil warn")
Bank.setzeKonto(1, 9000)
ampel = Bank.zeile(uebersicht(), "hw_bank_row_ampel_rot")
T.ok(ampel ~= nil, "9.000 reichen nicht: rot"); T.eq(ampel.a, 6000, "es fehlen 6.000 (als positiver Betrag)"); T.eq(ampel.stil, "rot", "Stil rot")
-- Faelligkeiten anderer Module zaehlen in der Ampel mit
Bank.setzeKonto(1, 100000)
HW.due.add("btr", function(farmId) return { { monat = HW.month() + 2, text = "hw_btr_versicherung", betrag = -90000 } } end)
T.ok(Bank.zeile(uebersicht(), "hw_bank_row_ampel_rot") ~= nil, "Versicherung eines anderen Moduls kippt die Ampel")
T.eq(betrag("hw_bank_row_faellig_3"), 105000, "Summe ueber alle Module")
T.eq(betrag("hw_bank_row_faellig_monat"), 7000, "diesen Monat unveraendert")
HW.due.add("btr", function() return {} end)
-- Sollzins als Faelligkeit, wenn das Konto im Minus ist
Bank.setzeKonto(1, -6000)
T.eq(due(1, "hw_bank_due_sollzins", jetzt + 1).betrag, -125, "Faelligkeit: Sollzins 25 % auf 6.000")
T.ok(Bank.zeile(uebersicht(), "hw_bank_row_ampel_rot") ~= nil, "Konto im Minus: rot")
Bank.setzeKonto(1, 100000)
-- Festgeld
HW.settings.setOn("B4", true)
HW.net.runAction("bank", "festgeld_3", {}, 1, false, nil)
T.eq(due(1, "hw_bank_due_festgeld_zins", jetzt + 3).betrag, 93, "Faelligkeit: Festgeld-Zins (verlaengert sich)")
HW.plan.set(1, "bank_festgeld", "auslaufen")
T.eq(due(1, "hw_bank_due_festgeld_frei", jetzt + 3).betrag, 25093, "Faelligkeit: Festgeld wird frei (Zufluss)")
T.eq(betrag("hw_bank_row_zufluss_3"), 25093 - 15000, "Zufluss zaehlt in der Summe mit: dann steht dort Gutschriften")
-- B12 aus: keine Zeilen vom Bank-Modul
HW.settings.setOn("B12", false)
T.eq(#B.faellig(1), 0, "B12 aus: keine Faelligkeiten"); T.eq(#B.zeilenLiquiditaet(1), 0, "B12 aus: keine Uebersicht")
HW.settings.setOn("B12", true)

-- ------------------------------------------------------------------ Steuer von RedTape: Zeile und Vorwarnung
setup()
local conn = Stub.newConnection(1, false)
T.eq(B.steuerZeile(1), nil, "kein Bescheid: keine Zeile")
Stub.RT.RTTaxSystem.TAX_PAYMENT_MONTH = 9
g_currentMission.RedTape.TaxSystem.taxStatements = { { farmId = 2, paid = false, totalTax = 500 }, { farmId = 1, paid = false, totalTax = 12000 } }
T.eq(HW.month(), 3, "Monat 3 (Maerz)")
local steuer = due(1, "hw_bank_due_steuer")
T.eq(steuer.monat, 9, "Steuer wird am Wechsel in den September gebucht"); T.eq(steuer.betrag, -12000, "Betrag laut Bescheid")
Stub.nextMonth(4)
-- die Vorwarnung steht in der Sammelmeldung zum Monatswechsel (nicht als eigene Einblendung)
local function vorwarnungen()
    local n = 0
    for _, x in ipairs(HW.notices(1)) do
        if x.key == "hw_bank_msg_steuer_vorwarnung" then n = n + 1 end
    end
    return n
end
T.eq(vorwarnungen(), 0, "Monat 7: noch keine Vorwarnung")
T.eq(Bank.zeile(B.zeilenLiquiditaet(1), "hw_bank_row_achtung_steuer"), nil, "noch keine Achtung-Zeile")
Stub.nextMonth(1)
T.eq(vorwarnungen(), 1, "Monat 8: Vorwarnung einen Monat vor der Abbuchung")
T.eq(Bank.zeile(B.zeilenLiquiditaet(1), "hw_bank_row_achtung_steuer").a, 12000, "Achtung-Zeile mit Betrag")
g_currentMission.RedTape.TaxSystem.taxStatements[2].paid = true
T.eq(B.steuerZeile(1), nil, "bezahlt: keine Zeile mehr")
Stub.nextMonth(1)
T.eq(vorwarnungen(), 1, "keine zweite Vorwarnung")
-- ohne RedTape: keine Steuerzeile, kein Fehler
setup({ rt = false })
Bank.kredit(1, 12000, 2, 0)
T.eq(B.steuerZeile(1), nil, "ohne RedTape: keine Steuerzeile")
T.eq(due(1, "hw_bank_due_raten", HW.month() + 1).betrag, -6000, "ohne RedTape: Kreditraten stehen trotzdem da")
Stub.nextMonth(2)
T.eq(HW.moduleStatus.bank, "an", "Bank laeuft ohne RedTape"); T.ok(not T.logHas("wirft"), "nichts wirft")

-- ------------------------------------------------------------------ Menue-Zustand kommt beim Client an
setup()
conn = Stub.newConnection(1, false)
Bank.kredit(1, 60000, 60, 0)
Stub.nextMonth(1)
local paket = nil
for _, p in ipairs(conn.sent) do
    if p.className == "HWStateEvent" and p.event.modulId == "menu" then paket = p end
end
T.ok(paket ~= nil, "Menue-Zustand geht nach dem Monatslauf an den Hof")
WIRE_MENU = paket
setup({ server = false })
Stub.deliver(WIRE_MENU, Stub.serverConnection)
local m = HW.menu.get(1)
local konto, liq, sek = nil, nil, {}
for _, s in ipairs(m.sections) do
    if s.key == "bank:konto" then konto = s end
    sek[s.key] = s
    if s.key == "bank:liquiditaet" then liq = s end
end
T.eq(konto.reiter, "bank", "Abschnitt Konto im Reiter Bank"); T.eq(liq.reiter, "uebersicht", "Abschnitt Liquiditaet in der Uebersicht")
T.eq(konto.actions[1].name, "dispo_antrag", "Knopf: Dispo beantragen"); T.eq(#konto.actions, 4, "beim Konto: Dispo beantragen, halbieren, zurueckgeben, Rueckstaende zahlen")
T.eq(#sek["bank:festgeld"].actions, 2, "Festgeld: anlegen (Betrag und Laufzeit per Auswahl) und aufloesen"); T.eq(sek["bank:festgeld"].actions[1].name, "festgeld_neu", "anlegen zuerst")
T.eq(#sek["bank:festgeld"].actions[1].wahl, 2, "zwei Fragen: Betrag, Laufzeit")
T.eq(Bank.zeile(konto.rows, "hw_bank_row_score"), nil, "die Zahlungshistorie steht nicht mehr beim Konto")
T.eq(Bank.zeile(sek["bank:historie"].rows, "hw_bank_row_score"), nil, "kein Punktwert in der Anzeige")
T.ok(string.sub(Bank.zeile(sek["bank:historie"].rows, "hw_bank_row_note").a, 1, 13) == "hw_bank_note_", "Einstufung in Worten kommt an")
T.ok(Bank.zeile(sek["bank:hofkredite"].rows, "hw_bank_row_hofkredite") ~= nil, "Zeile Hofkredite kommt an")
T.ok(Bank.zeile(liq.rows, "hw_bank_row_ampel_gruen") ~= nil, "Ampel kommt an")
T.eq(m.due[1].text, "hw_bank_due_rate_1", "Faelligkeiten reisen mit (ein Hofkredit: Einzahl)")
-- jeder Textschluessel, den das Modul verwendet, hat einen deutschen Text
local texte = g_i18n.texts["FS25_Hofwirtschaft"]
for _, s in ipairs(m.sections) do
    if s.modul == "bank" then
        T.ok(texte[s.titel] ~= nil, "Text vorhanden: " .. s.titel)
        for _, a in ipairs(s.actions) do T.ok(texte[a.titel] ~= nil, "Text vorhanden: " .. a.titel) end
        for _, z in ipairs(s.rows) do
            local schluessel = z.text or z[1]
            if type(schluessel) == "table" then schluessel = schluessel.key end      -- Zelle mit Platzhaltern
            -- hw_bankv_*: Texte der Hofkredit-Seite (l10n/parts/bankv_*), dort geprueft
            if schluessel ~= nil and string.sub(schluessel, 1, 9) ~= "hw_bankv_" then
                T.ok(texte[schluessel] ~= nil, "Text vorhanden: " .. tostring(schluessel))
            end
            for _, feld in ipairs({ "a", "b", "c" }) do
                if type(z[feld]) == "string" and string.sub(z[feld], 1, 3) == "hw_" then
                    T.ok(texte[z[feld]] ~= nil, "Text vorhanden: " .. z[feld])
                end
            end
        end
    end
end

-- alle im Code genannten Textschluessel gibt es auch in der Textdatei (und umgekehrt keine Waisen bei Antworten)
setup()
local quelle = {}
for _, datei in ipairs({ "HWBank", "BankZustand", "BankHaken", "BankMonat", "BankAktionen", "BankAnzeige" }) do
    local f = io.open(MOD_ROOT .. "scripts/bank/" .. datei .. ".lua", "r")
    quelle[#quelle + 1] = f:read("*a")
    f:close()
end
local code = table.concat(quelle, "\n")
texte = g_i18n.texts["FS25_Hofwirtschaft"]
local fehlend = {}
for key in string.gmatch(code, '"(hw_bank_[%w_]+)"') do
    local letzter = string.sub(key, -1)
    if letzter ~= "_" and texte[key] == nil then fehlend[#fehlend + 1] = key end
end
T.eq(table.concat(fehlend, " "), "", "jeder Textschluessel aus dem Code hat einen Text")
for _, grund in ipairs({ "schon", "sperrfrist", "mahnung", "historie", "umsatz", "entwicklung" }) do
    T.ok(texte["hw_bank_antwort_dispo_" .. grund] ~= nil, "Antworttext fuer Dispo-Grund " .. grund)
end
for _, k in ipairs({ "gruen", "gelb", "rot" }) do T.ok(texte["hw_bank_row_ampel_" .. k] ~= nil, "Ampeltext " .. k) end
for i = 1, 5 do T.ok(texte["hw_bank_row_stufe_" .. i] ~= nil, "Text zur Mahnstufe " .. i) end
T.eq(g_i18n:getText("finance_hwBankZinsertrag"), texte.hw_bank_fin_zinsertrag, "Finanzseite: Text fuer den Zinsertrag")
T.eq(g_i18n:getText("finance_hwBankFestgeld"), texte.hw_bank_fin_festgeld, "Finanzseite: Text fuers Festgeld")
-- Meldungstexte lassen sich mit den gelieferten Platzhaltern bilden
T.ok(pcall(string.format, texte.hw_bankv_vz_gebuehr, "250"), "Mahntext mit der Gebuehr")
T.ok(pcall(string.format, texte.hw_bank_w_ueberzug, "10.000", "25,00 %"), "Wert mit Betrag und Zins")
T.eq(B.euro(1234567), "1.234.567", "Betrag mit Tausenderpunkten"); T.eq(B.euro(-950), "-950", "negativ"); T.eq(B.euro(0), "0", "null")
T.eq(B.prozent(8.5), "8,50", "Zinssatz mit Komma")

-- ------------------------------------------------------------------ Abbau
setup()
HW.settings.setOn("B4", true)
mgr.rateModel.currentRate = 4.5
HW.net.runAction("bank", "festgeld_12", {}, 1, false, nil)      -- 25.000 zu 3,5 %
st.dispo.bewilligt, st.dispo.rahmen, st.sperre = true, 30000, true
Bank.setzeKonto(1, 0)
HW.settings.setOn("B4", false)
Stub.nextMonth(6)
local vor = f1.money
local lines = HW.main.teardown()
T.ok(string.find(table.concat(lines, "|"), "Abbau bank: ok", 1, true) ~= nil, "Abbau des Bank-Moduls meldet ok")
T.eq(f1.money, vor + 25000 + R.festgeldZins(25000, 3.5, 6), "Festgeld ausgezahlt, Zins anteilig fuer 6 Monate")
T.eq(next(B.farms), nil, "eigener Zustand ist leer"); T.eq(HW.state(), "abgebaut", "Zustand abgebaut")
T.ok(T.logHas("Abbau: Hof 1, Festgeld 1 ausgezahlt") and T.logHas("Dispo/Mahnstufe/Kreditsperre aufgehoben"), "Abbau steht im Log")
T.eq(mgr.bankService:getConcentrationLimit(), 1250000, "abgebaut: BankCredit rechnet wieder allein")
T.ok(mgr.loanService:canDisburse(1, 50000, 1, 60).ok, "abgebaut: keine Sperre mehr")
local geld = f1.money
Stub.nextMonth(2)
T.eq(f1.money, geld, "abgebaut: der Monatslauf bucht nichts mehr")
T.eq(VFS["save/savegame9/hofwirtschaft.xml"]["hofwirtschaft.bank.hof(0)#id"], nil, "abgebaut: kein Bank-Abschnitt in der Datei")

-- ------------------------------------------------------------------ ohne BankCredit / Version nicht freigegeben
reloadMod{ bc = false }
local ok, err = pcall(Stub.start)
T.ok(ok, "Start ohne BankCredit ohne Fehler: " .. tostring(err))
T.eq(HW.moduleStatus.bank, "aus: BankCredit fehlt", "Modul ruht ohne BankCredit")
ok, err = pcall(Stub.nextMonth, 2)
T.ok(ok, "Monatswechsel ohne BankCredit: " .. tostring(err))
T.eq(#HW.due.collect(1), 0, "ruhendes Modul liefert keine Faelligkeiten")
T.ok(not T.logHas("WARNUNG"), "ohne BankCredit: keine Warnung")
T.ok(not HW.net.runAction("bank", "dispo_antrag", {}, 1, false, nil), "ruhendes Modul nimmt keine Aktion an")

reloadMod{ bcVersion = "1.2.0.0" }
ok, err = pcall(Stub.start)
T.ok(ok, "Start mit nicht freigegebener BankCredit-Version: " .. tostring(err))
T.eq(HW.moduleStatus.bank, "aus: Version von BankCredit nicht freigegeben", "Modul ruht bei fremder Version")
T.eq(Bank.mgr().bankService:getConcentrationLimit(), 1250000, "keine fachlichen Haken bei fremder Version")
Bank.setzeKonto(1, -50000)
ok, err = pcall(Stub.nextMonth, 2)
T.ok(ok, "Monatswechsel bei fremder Version: " .. tostring(err))
T.eq(Bank.farm(1).money, -50000, "bei fremder Version wird nichts gebucht")
