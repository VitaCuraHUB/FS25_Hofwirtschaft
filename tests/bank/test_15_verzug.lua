-- Bank: Raten-Einzug, Rueckstand, Mahnleiter, Kuendigung, Rueckgabe, Bankgespraech, Pfaendung (BankVerzug.lua) und
-- Dispo, Bankpost, Jahresgespraech, Steuerberater-Auskunft, Testhilfen (BankPost.lua, BankAkte.lua) - ab 0.4.90.
local B, Q, A, V, P, F, mgr, f1, st, conn
local XML = "data/vehicles/test/traktor.xml"
loadFileFn(MOD_ROOT .. "tests/bank/kauf_attrappe.lua")
local function aktion(farmId, name, args, conn) return AktionMitKauf(farmId, name, args, conn) end
local function admin(fall) local _, text = HW.call("bank", "onAction", 1, "test", { fall }, true); return tostring(text) end
local function setup(umsatz, stufe)
    reloadMod{}
    Stub.start()
    B, Q, mgr, f1 = HWBank, HWBankBonitaet, Bank.mgr(), Bank.farm(1)
    A, V, P, F = B.akte, B.verzug, B.post, B.finanz
    HW.settings.setOn("B4", false)
    Bank.ohneEinfuehrung()
    g_storeManager.items[XML] = { xmlFilename = XML, price = 100000, name = "Testtraktor", species = "vehicle" }
    st = B.hof(1)
    Bank.kunde(1, umsatz or 40000, stufe or 3)
    Bank.ohneGebuehr()
    f1.money = 500000
    conn = Stub.newConnection(1, false)
end
local function finanziere(pct, monate)
    T.ok(aktion(1, "fz_antrag", { xml = XML, anzahlung = pct or 20, monate = monate or 48, cfg = {} }, conn), "Finanzierung laeuft")
    local f = st.fz[#st.fz]
    local v = HW.vehicles.find(1, f.uid)
    v.sellPrice = 80000
    return f, v
end
local function hat(key)
    for _, pk in ipairs(conn.sent) do if pk.className == "HWNoticeEvent" and pk.event.textKey == key then return true end end
    return false
end
local function gebucht(stat, betrag)
    local n = 0
    for _, b in ipairs(f1.booked) do if b.stat == stat and (betrag == nil or b.amount == betrag) then n = n + 1 end end
    return n
end
local function brief(key)
    for _, p in ipairs(st.post or {}) do if type(p.text) == "table" and p.text.key == key then return p end end
end

-- ------------------------------------------------------------------ Einzug bis zur Linie, dann Rueckstand; Mahnleiter
setup()
local f, v = finanziere()
local rate = f.rate
f1.money = -5000
Stub.nextMonth(1)
T.eq(f.gezahlt, 1, "Konto im Minus, aber innerhalb der Linie: die Rate wird eingezogen"); T.eq(f.rueck, 0, "kein Rueckstand")
T.eq(V.stufe(st), 0, "kein Verzug"); T.eq(brief("hw_bank_post_monat"), nil, "glatter Monat: kein Brief (Entscheidung 7)")
f1.money = -9500
f1.booked = {}
local restVor = f.rest
Stub.nextMonth(1)
T.eq(f.gezahlt, 1, "jenseits der Linie: die Rate platzt"); T.eq(f.rueck, rate, "sie ist Rueckstand in Euro"); T.ok(f.rest > restVor, "der Zins laeuft auf")
T.eq(gebucht("bankLoanInterest", -50), 1, "Ruecklastgebuehr 50"); T.eq(V.stufe(st), 1, "Stufe 1: Erinnerung"); T.ok(brief("hw_bankv_vz_1_rate") ~= nil, "Erinnerung in der Bankpost"); T.ok(not hat("hw_bankv_vz_1_rate"), "kein Fenster")
T.ok(A.sperre(st), "solange der Rueckstand offen ist: kein neues Geschaeft"); T.eq(#st.bon.eintraege, 0, "kein Eintrag in der Akte")
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 50, monate = 48, cfg = {} }, conn), "Antrag abgelehnt")
T.eq(Bank.grund(conn), "hw_bank_bon_g_sperre", "Grund: Zahlungen offen")
f1.money = -9500
f1.booked = {}
Stub.nextMonth(1)
T.eq(V.stufe(st), 2, "Stufe 2: Mahnung"); T.eq(gebucht("bankLoanInterest", -250), 1, "Mahngebuehr 250"); T.ok(brief("hw_bankv_vz_2_rate") ~= nil and not hat("hw_bankv_vz_2_rate"), "Mahnung als Brief, ohne Fenster")
T.ok(f.rueck > 2 * rate, "Rueckstand: zwei Raten plus Verzugszins"); T.eq(#st.bon.eintraege, 0, "eine Mahnung hinterlaesst nichts in der Akte")
local nVor = st.bon.n
st.dispo.bewilligt, st.dispo.rahmen = true, 0
f1.money = -9500
Stub.nextMonth(1)
T.eq(V.stufe(st), 3, "Stufe 3: letzte Warnung"); T.ok(not st.dispo.bewilligt, "Dispo gekuendigt"); T.ok(hat("hw_bankv_vz_3_rate") and brief("hw_bankv_vz_3_rate") ~= nil, "letzte Warnung: Fenster und Brief")
T.eq(#st.bon.eintraege, 0, "immer noch kein Eintrag")
f1.money = -9500
local rueckVor = f.rueck
Stub.nextMonth(1)
T.eq(V.stufe(st), 4, "Stufe 4: Kuendigung"); T.ok(v.deleted, "die Bank holt das Fahrzeug")
T.ok(#st.bon.eintraege == 1 and st.bon.eintraege[1].art == "k", "JETZT steht ein Eintrag in der Akte"); T.eq(st.bon.serie, 0, "die Serie beginnt neu")
T.ok(f.plan == 1 and f.uid == "" and f.rueck == 0, "der Rest ist ein Restschuldplan ohne Fahrzeug, der Rueckstand ist darin aufgegangen")
T.ok(f.rest > 0 and f.rate == Q.rate(f.rest, f.zins100 / 100, 36), "feste Raten ueber 36 Monate"); T.ok(brief("hw_bank_fin_pfand") ~= nil, "Brief mit Erloes und Restschuld")
T.ok(st.bon.stufe <= 1, "Einstufung faellt sofort (" .. st.bon.stufe .. ")")
-- zurueck: der Hof zahlt wieder
f1.money = 500000
Stub.nextMonth(1)
T.eq(V.stufe(st), 0, "kein Verzug mehr: Stufe sofort 0"); T.ok(brief("hw_bank_vz_0") ~= nil, "Brief: alles ausgeglichen")
T.eq(st.bon.eintraege[1].t, 0, "der Eintrag beginnt zu verblassen")
Stub.nextMonth(36)
T.eq(#st.fz, 0, "Restschuldplan bezahlt"); T.eq(#st.bon.beendet, 1, "ein gekuendigter Vertrag zaehlt nicht als sauber beendet (nur der des Testkunden)")

-- ------------------------------------------------------------------ Monat ohne Spieler: Stufe steigt nicht
setup()
f, v = finanziere()
g_currentMission.connectionsToPlayer[conn] = nil
f1.money = -9500
Stub.nextMonth(1)
T.ok(f.rueck > 0, "Rueckstand entsteht auch ohne Spieler"); T.eq(V.stufe(st), 0, "aber die Mahnstufe steigt nicht")
T.ok(T.logHas("niemand vom Hof online"), "steht im Log")
f1.money = -9500
Stub.nextMonth(1)
T.eq(V.stufe(st), 0, "auch im zweiten Monat nicht"); T.ok(not v.deleted, "wer kurz weg ist, verliert sein Fahrzeug nicht")
-- die Schonung hat eine Grenze: ab drei Raten Rueckstand laeuft die Leiter auch ohne Spieler (Durchsicht S3, Strohhof)
f1.money = -9500
Stub.nextMonth(1)
T.ok(f.rueck >= 3 * f.rate, "drei Raten Rueckstand"); T.eq(V.stufe(st), 1, "jetzt beginnt die Mahnleiter trotz Abwesenheit")
f1.money = -9500
Stub.nextMonth(3)
-- 1.2.0 (S3): ohne Besuch geht es hoechstens bis zur letzten Warnung; gekuendigt und geholt wird nichts
T.eq(V.stufe(st), 3, "ohne Besuch: hoechstens letzte Warnung"); T.ok(not v.deleted, "das Fahrzeug bleibt")
T.eq(#st.bon.eintraege, 0, "kein Eintrag"); T.eq(st.mahn.weg, 6, "Monate ohne Besuch gezaehlt")
f1.money = -9500
Stub.nextMonth(5)
T.eq(V.stufe(st), 3, "auch nach elf Monaten"); T.ok(not v.deleted, "noch nichts geholt")
f1.money = -9500
Stub.nextMonth(1)
T.eq(V.stufe(st), 4, "nach zwoelf Monaten ohne Besuch laeuft sie weiter"); T.ok(v.deleted, "ein geparkter Hof behaelt ein unbezahltes Fahrzeug nicht fuer immer")

-- wer nach der letzten Warnung wiederkommt, hat noch einen Monat
setup()
f, v = finanziere()
g_currentMission.connectionsToPlayer[conn] = nil
f1.money = -9500
Stub.nextMonth(8)
T.eq(V.stufe(st), 3, "abwesend bis zur letzten Warnung"); T.eq(st.mahn.weg, 8, "acht Monate weg")
Stub.newConnection(1, false)
f1.money = -9500
Stub.nextMonth(1)
T.eq(V.stufe(st), 4, "ein Monat mit Besuch nach der Warnung: Kuendigung"); T.ok(v.deleted, "jetzt wird geholt"); T.eq(st.mahn.weg, 0, "Zaehler wieder null")

-- ------------------------------------------------------------------ Festgeld: die Bank greift zu, bevor ein Rueckstand entsteht
setup()
f, v = finanziere()
st.festgeld[1] = { id = 1, betrag = 30000, laufzeit = 12, start = 1, ende = 99, satz100 = 250 }
st.festgeldNr = 1
f1.money = -9500
Stub.nextMonth(1)
T.eq(f.rueck, 0, "kein Rueckstand"); T.eq(f.gezahlt, 1, "die Rate ist bezahlt"); T.eq(#st.festgeld, 0, "aus dem Festgeld")
T.ok(brief("hw_bank_vz_festgeld") ~= nil, "Brief"); T.eq(V.stufe(st), 0, "keine Mahnstufe")

-- ------------------------------------------------------------------ Rueckstand jetzt zahlen
setup()
f, v = finanziere()
f1.money = -9500
Stub.nextMonth(2)
T.eq(V.stufe(st), 2, "Ausgangslage: Mahnung")
local rueck = f.rueck
f1.money = 100
T.ok(not aktion(1, "fz_rueckstand", { id = f.id }, conn), "ohne Guthaben geht es nicht"); T.ok(hat("hw_bank_vz_zahlen_geld"), "mit Grund")
f1.money = 50000
local rest = f.rest
T.ok(aktion(1, "fz_rueckstand", {}, conn), "alle Rueckstaende zahlen")
T.eq(f1.money, 50000 - rueck, "abgebucht: der Rueckstand"); T.eq(f.rueck, 0, "Rueckstand weg"); T.eq(f.rest, rest - rueck, "Restsumme sinkt mit")
T.eq(V.stufe(st), 0, "Mahnstufe sofort 0"); T.ok(not A.sperre(st), "neues Geschaeft wieder moeglich"); T.eq(#st.bon.eintraege, 0, "Akte sauber")
-- ohne Recht "Geld ueberweisen" nicht
local ohne = Stub.newConnection(1, false)
ohne.verboten = { [Farm.PERMISSION.TRANSFER_MONEY] = true }
T.ok(not aktion(1, "fz_rueckgabe", { id = f.id }, ohne), "Rueckgabe ohne das Recht 'Geld ueberweisen': abgelehnt")
T.ok(not v.deleted, "Fahrzeug bleibt")

-- ------------------------------------------------------------------ freiwillige Rueckgabe
setup()
f, v = finanziere()
v.getIsInUse = function() return true end
T.ok(not aktion(1, "fz_rueckgabe", { id = f.id }, conn), "besetztes Fahrzeug nimmt die Bank nicht"); T.ok(hat("hw_bank_vz_rueckgabe_belegt"), "mit Grund")
v.getIsInUse = function() return false end
T.ok(aktion(1, "fz_rueckgabe", { id = f.id }, conn), "Rueckgabe angenommen")
T.ok(v.deleted, "Fahrzeug weg"); T.eq(f.rest, 80000 - 56000, "angerechnet: 70 % vom Verkaufswert (80.000)")
T.ok(f.plan == 1 and f.rate == Q.rate(24000, f.zins100 / 100, 36), "Rest als Plan mit festen Raten")
T.ok(#st.bon.eintraege == 1 and st.bon.eintraege[1].art == "r" and st.bon.eintraege[1].t == 0, "leichter Eintrag, der sofort verblasst")
T.ok(hat("hw_bank_vz_rueckgabe_rest") and brief("hw_bank_vz_rueckgabe_rest") ~= nil, "Fenster und Brief")
-- Rueckgabe, die die Schuld deckt: Ueberschuss aufs Konto
setup()
f, v = finanziere(50, 48)
v.sellPrice = 100000
local geld = f1.money
T.ok(aktion(1, "fz_rueckgabe", { id = f.id }, conn), "Rueckgabe")
T.eq(#st.fz, 0, "Schuld gedeckt: Vertrag beendet"); T.eq(f1.money, geld + 20000, "Ueberschuss (70.000 - 50.000) aufs Konto")
T.eq(#st.bon.beendet, 1, "zaehlt nicht als sauber beendet (nur der eine des Testkunden)")

-- ------------------------------------------------------------------ Bankgespraech: Pause und Streckung, einmal je Vertrag
setup()
f, v = finanziere()
rest, rate = f.rest, f.rate
T.ok(aktion(1, "fz_pause", { id = f.id }, conn), "Tilgungspause bewilligt"); T.eq(f.pause, 3, "drei Monate"); T.eq(f.gespraech, 1, "vermerkt")
f1.booked = {}
Stub.nextMonth(1)
T.eq(f.rest, rest, "in der Pause wird nicht getilgt"); T.eq(gebucht("bankLoanPrincipal"), 0, "keine Tilgung gebucht"); T.ok(gebucht("bankLoanInterest") >= 1, "nur der Zins")
T.eq(f.pause, 2, "ein Monat der Pause ist um"); T.eq(V.stufe(st), 0, "kein Verzug")
T.ok(not aktion(1, "fz_strecken", { id = f.id }, conn), "ein zweites Entgegenkommen fuer denselben Vertrag gibt es nicht")
A.auffrischen(1)
local hatSatz = false
for _, key in ipairs(st.bon.saetze) do if key == "hw_bank_akte_aufschub" then hatSatz = true end end
T.ok(hatSatz, "Akte: hat um Aufschub gebeten")
Stub.nextMonth(3)
T.ok(f.rest < rest, "nach der Pause wird wieder getilgt")
-- Streckung mit Rueckstand
setup()
f, v = finanziere()
f1.money = -9500
Stub.nextMonth(1)
T.ok(f.rueck > 0 and V.stufe(st) == 1, "Ausgangslage: Rueckstand, Erinnerung")
T.ok(not aktion(1, "fz_pause", { id = f.id }, conn), "Pause gibt es mit Rueckstand nicht")
rate = f.rate
f1.money = -5000
T.ok(aktion(1, "fz_strecken", { id = f.id }, conn), "Streckung bewilligt")
T.ok(f.rate < rate, "kleinere Rate"); T.eq(f.rueck, 0, "der Rueckstand ist in der Restschuld aufgegangen"); T.eq(V.stufe(st), 0, "damit endet der Verzug")
T.ok(hat("hw_bankv_vz_strecken_ok"), "Fenster mit neuer Rate")

-- ------------------------------------------------------------------ Pfaendung: Restschuldplan wird nicht bedient
setup()
st.fz = { { id = 1, uid = "", name = "Restschuld", preis = 0, anzahlung = 0, betrag = 20000, rest = 20000, rate = 600, zins100 = 600, monate = 36, start = 1,
    gezahlt = 0, verpasst = 0, rueck = 5000, plan = 1, pfand = 2 } }
st.mahn.stufe = 4
st.einnahmen[HW.month()] = 10000        -- Einnahmen des Monats, der gleich abgeschlossen wird (aus BankCredits Zaehlung)
Bank.mgr().incomeTracker.history[1] = Bank.mgr().incomeTracker.history[1] or {}
Bank.mgr().incomeTracker.history[1][HW.month() + B.BC_INDEX_OFFSET] = 10000
f1.money = -9990
Stub.nextMonth(1)
T.eq(V.stufe(st), 5, "Stufe 5: Pfaendung (kein Fahrzeug mehr zu holen)"); T.ok(brief("hw_bankv_vz_5") ~= nil and not hat("hw_bankv_vz_5"), "Brief statt Fenster")
T.ok(T.logHas("Pfaendung: 3000 von 10000 Einnahmen einbehalten"), "30 % der Einnahmen des abgelaufenen Monats, hoechstens der Rueckstand")

-- ------------------------------------------------------------------ reiner Kontoverzug: endet bei Stufe 3; Verwertung nur mit Schalter
setup()
local eigen = Stub.vehicle(1, XML, 100000)
eigen.sellPrice = 60000
eigen.propertyState = VehiclePropertyState.OWNED
T.eq(HW.settings.get("B7", "verwertung"), 1, "Schalter Verwertung ist von Haus aus an (Entscheidung 6)")
HW.settings.set("B7", "verwertung", 0)
f1.money = -30000
Stub.nextMonth(5)
T.eq(V.stufe(st), 3, "Konto weit ueberzogen, keine Finanzierung: hoechstens Stufe 3"); T.ok(not eigen.deleted, "die Bank nimmt nichts weg")
T.ok(hat("hw_bankv_vz_3_konto"), "letzte Warnung fuers Konto"); T.eq(#st.bon.eintraege, 0, "kein Eintrag")
T.ok(HW.settings.set("B7", "verwertung", 1), "Schalter Verwertung an")
f1.money = -30000
Stub.nextMonth(1)
T.ok(eigen.deleted, "mit Schalter: ein nicht finanziertes Fahrzeug wird verwertet")
T.eq(#st.bon.eintraege, 1, "Eintrag in der Akte"); T.ok(brief("hw_bankv_vz_verwertung") ~= nil and not hat("hw_bankv_vz_verwertung"), "Brief statt Fenster"); T.ok(T.logHas("Verwertung wegen Kontoverzug"), "Log")

-- ------------------------------------------------------------------ Dispo auf Antrag
setup(40000, 2)
T.eq(B.linie(st), 10000, "ohne Dispo: nur der geduldete Ueberzug")
T.ok(aktion(1, "dispo_antrag", {}, conn), "Antrag")
T.eq(st.antwort, "hw_bank_antwort_dispo_ja", "bewilligt"); T.eq(st.dispo.rahmen, 80000, "Rahmen nach Einstufung solide (Regel der Akte)")
T.eq(B.linie(st), 90000, "Linie = Dispo + geduldeter Ueberzug"); T.ok(brief("hw_bank_post_dispo") ~= nil, "Brief")
aktion(1, "dispo_antrag", {}, conn)
T.eq(st.antwort, "hw_bank_antwort_dispo_sperrfrist", "nur ein Antrag je Monat")
local luftMit = st.bon.hkLuft
T.ok(aktion(1, "dispo_halbieren", {}, conn), "halbieren"); T.eq(st.dispo.rahmen, 40000, "Rahmen halbiert")
A.auffrischen(1)
T.ok(st.bon.hkLuft > luftMit, "weniger Dispo: mehr Spielraum fuer Kredite")
f1.money = -25000
aktion(1, "dispo_kuendigen", {}, conn)
T.eq(st.antwort, "hw_bank_antwort_dispo_minus", "zurueckgeben geht nicht, solange das Konto tiefer im Minus ist als danach erlaubt")
f1.money = 1000
aktion(1, "dispo_kuendigen", {}, conn)
T.ok(not st.dispo.bewilligt and st.antwort == "hw_bank_antwort_dispo_weg", "Dispo zurueckgegeben")
-- Ablehnungen
setup(40000, 1)
aktion(1, "dispo_antrag", {}, conn)
T.eq(st.antwort, "hw_bank_antwort_dispo_historie", "Einstufung unter solide: die Bank kennt den Hof noch nicht gut genug")
setup(40000, 2)
for m = HW.month() - 12, HW.month() - 1 do st.einnahmen[m] = (m % 4 == 0) and 160000 or 0 end
aktion(1, "dispo_antrag", {}, conn)
T.eq(st.antwort, "hw_bank_antwort_dispo_umsatz", "nur drei Monate mit Einnahmen: zu unregelmaessig")
setup(40000, 2)
for m = HW.month() - 12, HW.month() - 1 do st.einnahmen[m] = 20000 end
aktion(1, "dispo_antrag", {}, conn)
T.eq(st.antwort, "hw_bank_antwort_dispo_entwicklung", "Umsatz halbiert: Entwicklung zeigt nach unten")
setup(40000, 2)
st.mahn.stufe = 1
aktion(1, "dispo_antrag", {}, conn)
T.eq(st.antwort, "hw_bank_antwort_dispo_mahnung", "offene Erinnerung: kein Dispo")
-- Sollzins: Dispo guenstig, geduldeter Bereich teuer
setup(40000, 2)
aktion(1, "dispo_antrag", {}, conn)
f1.money = -85000
f1.booked = {}
Stub.nextMonth(1)
local soll = 0
for _, bk in ipairs(f1.booked) do if bk.stat == "bankLoanInterest" then soll = soll + bk.amount end end
T.eq(st.zinsSoll, math.floor(80000 * (3.5 + 7) / 100 / 12 + 5000 * 25 / 100 / 12 + 0.5), "80.000 im Dispo zu Bankzins + 7, 5.000 geduldet zu 25 %")
T.eq(V.stufe(st), 0, "innerhalb der Linie: kein Verzug")

-- ------------------------------------------------------------------ Jahresgespraech, Abschluss, Auskunft des Steuerberaters
setup(40000, 2)
aktion(1, "dispo_antrag", {}, conn)
local abschluss = { art = "kanzlei", gewinn = 300000, umsatz = 480000 }
HW.facts.register("test", "abschluss", function(farmId) return farmId == 1 and abschluss or nil end)
local zeilen = A.zeilen(1)
T.ok(Bank.zeile(zeilen, "hw_bank_sb_mittel") ~= nil, "Steuerberater: grobe Einschaetzung (solide = mittel)")
T.ok(Bank.zeile(zeilen, "hw_bank_sb_schwach") ~= nil, "Kanzlei: nennt den Punkt mit der meisten Luft nach oben")
local luft = false
for _, z in ipairs(zeilen) do
    if string.sub(z.text, 1, 16) == "hw_bank_sb_luft_" then luft = true end
    T.ok(string.find(g_i18n:getText(z.text, HW.modName), "Missing", 1, true) == nil, "Text vorhanden: " .. z.text)
    if type(z.a) == "string" and string.sub(z.a, 1, 3) == "hw_" then T.ok(string.find(g_i18n:getText(z.a, HW.modName), "Missing", 1, true) == nil, "Text vorhanden: " .. z.a) end
end
T.ok(luft, "Kanzlei: Luft fuer neue Raten in Worten")
while HW.monthOfYear(HW.month()) ~= 12 do Stub.nextMonth(1) end
T.eq(st.bon.abschluss, nil, "vor dem Jahresgespraech kennt die Bank den Abschluss nicht")
st.dispo.rahmen = 90000         -- mehr, als die Einstufung hergibt: wird mit Frist gekuerzt
Stub.nextMonth(1)
T.eq(HW.monthOfYear(HW.month()), 1, "Januar")
T.eq(st.bon.abschluss, "kanzlei", "Jahresgespraech: Abschluss uebernommen"); T.eq(st.bon.gewinn, 300000, "mit Gewinn")
T.ok(math.abs(A.lage(1, st, mgr, HW.month()).q - 0.625) < 1e-9, "die Bank rechnet mit der echten Gewinnquote (62,5 %)")
T.ok(brief("hw_bank_post_jahr_gut") ~= nil or brief("hw_bank_post_jahr_schlecht") ~= nil, "Brief zum Jahresgespraech")
T.ok(st.dispo.neu ~= nil and st.dispo.neu < 90000 and st.dispo.ab == HW.month() + 2, "Dispo-Kuerzung angekuendigt, wirksam in zwei Monaten")
T.eq(st.dispo.rahmen, 90000, "bis dahin gilt der alte Rahmen")
local _, _, _, x = A.rechne(1, st, mgr, HW.month(), false)
T.eq(x.faktoren.unterlagen, 6, "Kanzlei und Gewinn zaehlen in der Einstufung")
Stub.nextMonth(2)
T.ok(st.dispo.rahmen < 90000 and st.dispo.neu == nil, "nach der Frist ist der Dispo gekuerzt")
local jahr = st.bon.jahr
Stub.nextMonth(1)
T.eq(st.bon.jahr, jahr, "nur ein Jahresgespraech je Jahr")
-- Bankpost: neueste zuerst, hoechstens zwoelf, jeder Text vorhanden
local post = P.zeilen(1)
T.ok(#post >= 4 and #post <= 24 and #post % 2 == 0, "Bankpost: je Brief Ueberschrift und Text (" .. #post .. " Zeilen)")
for _, p in ipairs(st.post) do
    T.ok(string.find(g_i18n:getText(p.text.key, HW.modName), "Missing", 1, true) == nil, "Brieftext vorhanden: " .. p.text.key)
end
-- Speichern und Laden: Post, Marken, Dispo-Kuerzung, Rueckstand
st.fz = { { id = 3, uid = "", name = "Plan", preis = 0, anzahlung = 0, betrag = 9000, rest = 9000, rate = 300, zins100 = 600, monate = 36, start = 1, gezahlt = 2, verpasst = 1,
    rueck = 450, plan = 1, pause = 2, gespraech = 1, brauchte = 1, pfand = 2, ausweg = 0, offen = 0 } }
st.dispo.neu, st.dispo.ab = 30000, HW.month() + 2
st.mahn.stufe = 4
local briefe = #st.post
Stub.save()
local monatVorher = HW.month()
reloadMod{ keepFiles = true }
g_currentMission.environment.currentPeriod = ((monatVorher - 3) % 12) + 1
g_currentMission.environment.currentYear = math.floor((monatVorher - 3) / 12) + 1
Stub.start()
st = HWBank.farms[1]
T.eq(#st.post, briefe, "Bankpost geladen"); T.ok(type(st.post[1].text) == "table" and st.post[1].text.key ~= nil, "mit Text")
T.ok(st.dispo.neu == 30000 and st.dispo.ab == monatVorher + 2, "angekuendigte Dispo-Kuerzung geladen"); T.eq(st.mahn.stufe, 4, "Mahnstufe 4 geladen")
local g = st.fz[1]
T.ok(g.rueck == 450 and g.plan == 1 and g.pause == 2 and g.gespraech == 1 and g.brauchte == 1, "Vertrag: Rueckstand, Plan, Pause, Gespraech, Ruecklage geladen")
T.eq(HWBank.farms[1].bon.abschluss, "kanzlei", "Abschluss in der Akte geladen")

-- ------------------------------------------------------------------ Ruecklage abgezogen
setup(0, 2)
st.festgeld[1] = { id = 1, betrag = 200000, laufzeit = 12, start = 1, ende = 99, satz100 = 250 }
st.festgeldNr = 1
for m = HW.month() - 5, HW.month() do st.bon.fg[m] = 200000 end
T.ok(aktion(1, "fz_antrag", { xml = XML, anzahlung = 30, monate = 48, cfg = {} }, conn), "ohne Einnahmen, aber mit Festgeld: der Trecker geht")
T.eq(st.fz[1].brauchte, 1, "der Vertrag merkt sich: ohne die Ruecklage haette die Bank abgelehnt")
aktion(1, "festgeld_aufloesen", { id = 1 }, conn)
T.eq(st.antwort, "hw_bank_antwort_fg_gebunden", "das Festgeld ist gebunden, solange der Vertrag sich darauf stuetzt (Durchsicht S3)")
T.eq(#st.festgeld, 1, "es bleibt angelegt")
st.festgeld[1].ende = HW.month() + 1
HW.plan.choices = HW.plan.choices or {}
Stub.nextMonth(1)
T.eq(#st.festgeld, 1, "auch bei Faelligkeit: es verlaengert sich")
st.fz[1].brauchte = 0
aktion(1, "festgeld_aufloesen", { id = 1 }, conn)
T.eq(#st.festgeld, 0, "ohne gebundenen Vertrag laesst es sich aufloesen")

-- ------------------------------------------------------------------ Testhilfen im Reiter Verwaltung (nur Admin)
setup(0, 1)
HW.net.runAction("bank", "test", { "einnahmen" }, 1, false, conn)
T.eq(st.einnahmen[HW.month() - 1], 0, "ohne Admin-Recht keine Testhilfe")
T.eq(st.bon.stufe, 1, "Ausgangslage: vorsichtig, keine Einnahmen")
T.ok(string.find(admin("einnahmen"), "TESTHILFE", 1, true) ~= nil, "Einnahmen eintragen: deutlich als Testhilfe gekennzeichnet")
T.eq(st.einnahmen[HW.month() - 1], 20000, "12 Monate je 20.000"); admin("einnahmen")
T.eq(st.einnahmen[HW.month() - 12], 40000, "jeder weitere Druck: 20.000 mehr")
admin("alter"); admin("note")
T.ok(st.bon.stufe >= 2, "Kundenalter + 12 und neu gerechnet: Einstufung steigt (" .. st.bon.stufe .. ")")
admin("alter"); admin("note")
T.ok(st.bon.stufe >= 3, "noch einmal: gut oder besser (" .. st.bon.stufe .. ")")
T.ok(T.logHas("TEST: Hof 1: 12 Monate Einnahmen") and T.logHas("TEST: Hof 1: Kundenalter +12"), "jede Benutzung steht im Server-Log")
T.ok(string.find(admin("verzug"), "kein finanziertes Fahrzeug", 1, true) ~= nil, "Rueckstand erzeugen braucht eine Finanzierung")
f, v = finanziere(20, 48)
admin("verzug")
T.eq(f.rueck, f.rate, "Rueckstand erzeugt: eine Rate")
admin("mahn"); T.eq(V.stufe(st), 1, "Mahnleiter per Knopf: 1")
admin("mahn"); admin("mahn"); T.eq(V.stufe(st), 3, "3")
admin("mahn"); T.ok(v.deleted, "Abholung ohne Zeitraffer testbar"); T.eq(V.stufe(st), 0, "danach ist nichts mehr offen (Restschuldplan)")
admin("zurueck")
T.ok(V.stufe(st) == 0 and V.rueckSumme(st) == 0 and #st.bon.eintraege <= 1, "zuruecksetzen: Mahnstufe und Rueckstaende weg")
T.ok(string.find(admin("status"), "Einstufung", 1, true) ~= nil, "Status-Zeile")

-- ------------------------------------------------------------------ Kreditlinie von BankCredit: nur noch zurueckzahlen
setup()
local linie = Bank.kredit(1, 100000, 0, 8.5, 3)
linie.restAmount = 0
geld = f1.money
HW.settings.setOn("B9", false)
mgr.loanService:drawRevolving(linie, 5000)
T.eq(linie.restAmount, 5000, "B9 aus, ohne Verzug: Ziehen wie bei BankCredit")
st.mahn.stufe = 2
mgr.loanService:drawRevolving(linie, 5000)
T.eq(linie.restAmount, 5000, "Mahnung offen: kein weiteres Geld aus der Kreditlinie"); T.ok(T.logHas("Ziehen aus der Kreditlinie abgelehnt"), "steht im Log")
st.mahn.stufe = 0
HW.settings.setOn("B9", true)
mgr.loanService:drawRevolving(linie, 5000)
T.eq(linie.restAmount, 5000, "mit dem Hofkredit unserer Bank: aus alten Linien wird nicht mehr gezogen")

-- ------------------------------------------------------------------ Durchsicht S2: Tierhandel zaehlt nur netto ueber das Jahr
setup(30000, 2)
local monat = HW.month()
local umsatz0 = A.lage(1, st, mgr, monat).umsatz
-- Kreisverkehr ueber die Monatsgrenze: Kauf 150.000 im einen Monat, Verkauf 149.000 im naechsten
st.bon.tier[monat - 2] = 150000
A.tierverkauf(1, 1)                                 -- schaltet die Zaehlung der Tierverkaeufe ein
st.bon.tierVk = { [monat - 1] = 149000 }
st.einnahmen[monat - 1] = 30000 + 149000            -- BankCredit zaehlt den Verkauf als Einnahme
T.eq(A.lage(1, st, mgr, monat).umsatz, umsatz0, "Tiere kaufen und im naechsten Monat verkaufen: kein zusaetzlicher Umsatz")
-- der Maester: Kaelber fuer 50.000, Verkauf fuer 150.000 -> 100.000 zaehlen
st.bon.tier = { [monat - 8] = 50000 }
st.bon.tierVk = { [monat - 1] = 150000 }
st.einnahmen[monat - 1] = 30000 + 150000
T.eq(A.lage(1, st, mgr, monat).umsatz, umsatz0 + 100000, "Maester: die Spanne zaehlt als Umsatz")
-- Herdenaufbau: Kaeufe ohne Verkaeufe kosten keinen Ernte-Umsatz
st.bon.tier = { [monat - 3] = 200000 }
st.bon.tierVk = {}
st.einnahmen[monat - 1] = 30000
T.eq(A.lage(1, st, mgr, monat).umsatz, umsatz0, "Herdenaufbau: die Ernteeinnahmen bleiben voll angerechnet")

-- ------------------------------------------------------------------ Durchsicht S1: der Hofkredit zaehlt nach der Restschuld
setup(40000, 2)
local annu = Bank.kredit(1, 500000, 240, 4)             -- Annuitaet ueber 20 Jahre: kleine Rate
local hAnnu = A.lage(1, st, mgr, HW.month()).H
annu.paidOff = true
local bullet = Bank.kredit(1, 500000, 240, 4, 2)        -- endfaellig: nur Zinsen
T.near(A.lage(1, st, mgr, HW.month()).H, hAnnu, "dieselbe Schuld, dieselbe Last - egal ob Annuitaet oder endfaellig")
T.ok(math.abs(hAnnu - 5062) < 2, "500.000 zu 4 % zaehlen mit rund 5.062 im Monat (Norm-Laufzeit 120 Monate)")
bullet.restAmount = 100000
T.ok(math.abs(A.lage(1, st, mgr, HW.month()).H - 1012) < 2, "400.000 getilgt: ein Fuenftel der Last - Abbauen oeffnet")
-- Hof ohne Einnahmen: auch ein endfaelliger Hofkredit bleibt klein
setup(0, 2)
T.ok(st.bon.hkLuft < 400, "ohne nachgewiesene Einnahmen traegt die Bank nur einen kleinen neuen Hofkredit (Luft " .. st.bon.hkLuft .. ")")
T.ok(not mgr.loanService:canDisburse(1, 100000, 2, 240).ok, "100.000 endfaellig: abgelehnt")

-- ------------------------------------------------------------------ Durchsicht 0.4.90: S1 bis S3, M1, M6, K2
-- S1: die Bank wartet auf ein besetztes Fahrzeug; wird inzwischen gezahlt, holt sie es nicht mehr
setup()
f, v = finanziere()
v.getIsInUse = function() return true end
admin("verzug"); admin("mahn"); admin("mahn"); admin("mahn"); admin("mahn")
T.ok(V.stufe(st) == 4 and f.pfand == 1 and not v.deleted, "S1: Kuendigung, die Bank wartet auf das besetzte Fahrzeug")
T.ok(aktion(1, "fz_rueckstand", {}, conn), "S1: Rueckstand bezahlt"); T.eq(V.stufe(st), 0, "Stufe 0")
v.getIsInUse = function() return false end
F.minute()
T.ok(not v.deleted and f.pfand == 0 and f.uid ~= "", "S1: das Fahrzeug bleibt - die Abholung ist zurueckgenommen")
-- S2: der Rueckstand wird nie groesser als die Restsumme
setup()
f, v = finanziere(50, 12)
for i = 1, 14 do admin("verzug") end
T.ok(f.rueck <= f.rest, "S2: 14 geplatzte Raten: Rueckstand hoechstens die Restsumme (" .. f.rueck .. " / " .. f.rest .. ")")
local schuld = f.rest
f1.money = 500000
T.ok(aktion(1, "fz_rueckstand", {}, conn), "S2: zahlen")
T.eq(f1.money, 500000 - schuld, "S2: abgebucht wird die Schuld, nicht mehr"); T.eq(#st.fz, 0, "Vertrag bezahlt")
-- S3 und M1: Sondertilgung tilgt zuerst den Rueckstand; ist nichts mehr offen, fallen Mahnstufe und Sperre sofort
setup()
f, v = finanziere()
admin("verzug"); admin("mahn"); admin("mahn")
T.ok(V.stufe(st) == 2 and A.sperre(st), "Ausgangslage: Mahnung, Sperre")
local rueckVorher = f.rueck
T.ok(F.sonder(1, f.id, 50000), "Sondertilgung")
T.eq(f.rueck, 0, "S3: der Rueckstand (" .. rueckVorher .. ") ist mit getilgt"); T.eq(V.stufe(st), 0, "M1: Mahnstufe sofort 0"); T.ok(not A.sperre(st), "M1: Sperre weg")
admin("verzug"); admin("mahn"); admin("mahn")
T.ok(F.abloesen(1, f.id), "komplett abloesen"); T.eq(V.stufe(st), 0, "M1: nach dem Abloesen ist die Mahnstufe weg")
-- K2: freiwillige Rueckgabe gilt nicht als Versteigerung
setup()
f, v = finanziere()
aktion(1, "fz_rueckgabe", { id = f.id }, conn)
T.ok(f.plan == 1 and f.pfand == 0, "K2: Rueckgabe: Restschuldplan, aber nicht 'von der Bank versteigert'")
-- Schalter: Schonung abwesender Hoefe ohne Grenze
setup()
f, v = finanziere()
T.ok(HW.settings.set("B7", "schonungRaten", 0), "Schalter: Mahnleiter nie ohne Anwesenheit")
g_currentMission.connectionsToPlayer[conn] = nil
f1.money = -9500
Stub.nextMonth(6)
T.eq(V.stufe(st), 0, "mit Schalter 0: auch nach sechs Monaten ohne Spieler keine Mahnstufe"); T.ok(not v.deleted, "Fahrzeug bleibt")
-- Testhilfe zurueck: echte Einnahmen wieder da, Akte ohne Eintraege, Dispo-Sperre weg
setup(0, 1)
admin("einnahmen"); admin("alter"); admin("note"); admin("zurueck")
T.eq(st.einnahmen[HW.month() - 1], 0, "M2: 'zurueck' spielt die echten Einnahmen wieder ein")
T.ok(#st.bon.eintraege == 0 and st.dispo.sperrBis == 0 and st.dispo.antragMonat == -1, "M2: keine Eintraege, keine Dispo-Sperre")
T.ok(string.find(admin("status"), "Punkte", 1, true) == nil, "K5: die Status-Zeile nennt keine Punkte")

-- ------------------------------------------------------------------ 0.4.92: Darstellung, Testhilfen, Anmeldung, Bankpost
setup(0, 1)
HW.menu.client[1] = HW.codec.decode(HW.menu.encode(1))
local function eintrag(tab, titel)
    for _, x in ipairs(HW.menu.entries(1, tab, true)) do if x.titel == titel then return x end end
end
local einstufung = eintrag("bank", "Einstufung der Bank")
T.ok(einstufung ~= nil, "Eintrag 'Einstufung der Bank'")
local anzeige = HW.menu.displayRows(einstufung)
local arten, hatKopf, achtung = {}, false, false
for _, z in ipairs(anzeige) do
    arten[z.kind] = (arten[z.kind] or 0) + 1
    if z.kind == "kopf" then hatKopf = true end
    if string.find(z.c2 or "", "Achtung", 1, true) then achtung = true end
end
T.ok(hatKopf and (arten.zeile or 0) >= 3, "Einstufung: Ueberschriften und Zeilen mit Bezeichnung links und Wert rechts")
T.ok(not achtung, "keine Spalte 'Achtung' mitten in der Zeile")
local zNote
for _, z in ipairs(anzeige) do if z.kind == "zeile" and z.c1 == "Einstufung" then zNote = z end end
T.ok(zNote ~= nil and zNote.c2 == "vorsichtig", "Bezeichnung 'Einstufung', Wert 'vorsichtig'")
local zTendenz
for _, z in ipairs(anzeige) do if z.kind == "zeile" and z.c1 == "Tendenz" then zTendenz = z end end
T.ok(zTendenz ~= nil and string.find(zTendenz.c2, "(", 1, true) == nil, "Tendenz als eigene Zeile, nicht in Klammern")
-- Konto und Dispo: Bezeichnung links, Wert rechts; kein Satz wird in zwei Listenzeilen zerrissen
local konto = eintrag("bank", "Konto und Dispo")
local kzeilen = HW.menu.displayRows(konto)
local sperre
for _, z in ipairs(kzeilen) do
    if z.kind == "zeile" and z.c1 == "Minus ohne Dispo (geduldet)" then sperre = z end
    T.ok(#z.c1 <= 112, "Zeile nicht laenger als die Breite")
end
T.ok(sperre ~= nil and string.find(sperre.c2, "25", 1, true) ~= nil, "Geduldeter Ueberzug: Wert rechts")
-- Bankpost: Zusage und Dispo-Antwort stehen als Briefe da
f1.money = 500000
Bank.kunde(1, 40000, 2)
st.post = {}
aktion(1, "dispo_antrag", {}, conn)
local dj = false
for _, b in ipairs(st.post) do if b.text.key == "hw_bank_post_dispo" then dj = true end end
T.ok(dj, "die Antwort auf den Dispo-Antrag steht in der Bankpost")
finanziere(50, 48)
local zus = false
for _, b in ipairs(st.post) do if b.text.key == "hw_bankv_post_zusage" then zus = true end end
T.ok(zus, "die Zusage der Finanzierung steht in der Bankpost")
T.ok(T.logHas("Bankpost Hof 1: Brief hw_bankv_post_zusage"), "und im Server-Log")
-- Testhilfen: eigener Bereich, Alltagssprache, 3 Knoepfe je Eintrag, nur Admin
local liste = HW.menu.entries(1, "admin", true)
local th = {}
for _, x in ipairs(liste) do if x.gruppe == "Testhilfen Bank (nur zum Testen)" then th[#th + 1] = x end end
T.eq(#th, 4, "vier Eintraege Testhilfen Bank")
T.eq(liste[1].kopf, true, "ganz oben, mit Ueberschrift"); T.eq(liste[1].titel, "Testhilfen Bank (nur zum Testen)", "Ueberschrift")
local titel = {}
for _, x in ipairs(th) do
    T.ok(#x.actions <= 2, "hoechstens zwei Knoepfe, alle direkt in der Fussleiste: " .. x.titel)
    for _, a in ipairs(x.actions) do titel[#titel + 1] = a.titel end
end
local alle = table.concat(titel, "|")
T.ok(string.find(alle, "12 Monate gute Einnahmen eintragen", 1, true) and string.find(alle, "Eine Rate platzen lassen", 1, true)
    and string.find(alle, "Nächste Mahnstufe auslösen", 1, true) and string.find(alle, "Alles zurücksetzen", 1, true), "Knoepfe in Alltagssprache: " .. alle)
T.ok(string.find(alle, "einnahmen", 1, true) == nil and string.find(alle, "Modul", 1, true) == nil, "keine Kuerzel in den Knopfbeschriftungen")
local nichtAdmin = HW.menu.entries(1, "admin", false)
T.eq(#nichtAdmin, 1, "ohne Admin-Recht nur der Hinweis"); T.eq(#nichtAdmin[1].actions, 0, "kein Anmelde-Knopf mehr: der Hinweis nennt den Weg der Hofverwaltung")
T.ok(string.find(nichtAdmin[1].text, "Hofverwaltung", 1, true) ~= nil, "Hinweis nennt die Hofverwaltung")
-- Rueckmeldung nach dem Druck: Fenster mit Text und Lage
local fenster = nil
local altNotify = HW.notifyTo
HW.notifyTo = function(c, farm, stufe, key, text) if stufe == "fenster" and key == "hw_core_konsole" then fenster = text end return altNotify(c, farm, stufe, key, text) end
HW.call("bank", "onAction", 1, "test", { "einnahmen" }, true, conn)
T.ok(fenster ~= nil and string.find(fenster, "TESTHILFE", 1, true) and string.find(fenster, "Jetzt: Einstufung", 1, true), "nach dem Druck: Fenster mit Text und neuer Lage: " .. tostring(fenster))
T.ok(string.find(fenster, "Punkte", 1, true) == nil, "ohne Punkte")
HW.notifyTo = altNotify
admin("einnahmen"); admin("alter"); admin("note")
st.bon.jahr = nil
T.ok(string.find(admin("jahr"), "Jahresgespraech", 1, true) ~= nil and st.bon.jahr == HW.yearOf(HW.month()), "Testhilfe: Jahresgespraech jetzt fuehren")
T.ok(brief("hw_bank_post_jahr_gut") ~= nil or brief("hw_bank_post_jahr_schlecht") ~= nil, "mit Brief in der Bankpost")

-- ------------------------------------------------------------------ 0.4.93: Rueckmeldungen aus dem Test von 0.4.92
-- Warum bewegt sich die Einstufung nicht? Punkte reichen, aber Kundenalter fehlt
setup(0, 1)
b = st.bon
admin("einnahmen"); admin("einnahmen")
local antwort = admin("note")
T.ok(string.find(antwort, "Ein Jahr laenger Kunde sein", 1, true) ~= nil or b.stufe >= 2, "das Fenster sagt, was fehlt: " .. antwort)
admin("alter"); admin("alter")
antwort = admin("note")
T.ok(b.stufe >= 2, "mit Einnahmen UND Kundenalter steigt die Einstufung (" .. b.stufe .. ")")
-- Testhilfen schreiben Briefe, wenn sich die Akte aendert
setup(0, 1)
st.post = {}
admin("einnahmen")
local akteBrief = false
for _, p in ipairs(st.post) do if string.sub(p.text.key, 1, 17) == "hw_bank_post_akte" then akteBrief = true end end
T.ok(akteBrief, "neue Akte-Saetze: Brief 'Neu in deiner Akte'")
-- Steuerberater bestellt
setup(40000, 2)
HW.plan.choices = HW.plan.choices or {}
HW.plan.entries.steuerberater = HW.plan.entries.steuerberater or { key = "steuerberater", start = "nein", optionen = { "nein", "ja", "kanzlei" } }
HW.plan.choices[1] = { steuerberater = "ja" }
local sbz = P.auskunft(1, st, mgr)
T.ok(sbz[1] ~= nil and sbz[1].text == "hw_bank_sb_bestellt", "Steuerberater bestellt, noch kein Abschluss: 'ist bestellt'")
HW.plan.choices[1] = { steuerberater = "nein" }
sbz = P.auskunft(1, st, mgr)
T.ok(sbz[1] ~= nil and sbz[1].text == "hw_bank_sb_ohne", "ohne Steuerberater: der alte Hinweis")
-- kleines Geschaeft: zu teures Geraet nennt genau diesen Grund; Zaehler wird von 'zurueck' geleert
setup(0, 1)
Bank.kredit(1, 500000, 120, 4)
B.akte.auffrischen(1)
g_storeManager.items["data/vehicles/test/rex.xml"] = { xmlFilename = "data/vehicles/test/rex.xml", price = 70000, name = "Rex", species = "vehicle" }
g_storeManager.items["data/vehicles/test/klein.xml"] = { xmlFilename = "data/vehicles/test/klein.xml", price = 30000, name = "Klein", species = "vehicle" }
T.ok(not aktion(1, "fz_antrag", { xml = "data/vehicles/test/rex.xml", anzahlung = 30, monate = 48, cfg = {} }, conn), "70.000 mit 30 %: abgelehnt")
local g1, g2 = Bank.grund(conn)
T.ok(g1 == "hw_bank_bon_g_hof" or g1 == "hw_bank_bon_g_ausweg_gross" or g2 == "hw_bank_bon_g_ausweg_gross", "ein Grund nennt das kleine Geschaeft: " .. tostring(g1) .. ", " .. tostring(g2))
T.ok(aktion(1, "fz_antrag", { xml = "data/vehicles/test/klein.xml", anzahlung = 50, monate = 24, cfg = {} }, conn), "ein Geraet unter dem Deckel geht als kleines Geschaeft")
T.eq(#st.bon.ausweg, 1, "der Zaehler steht auf 1")
admin("zurueck")
T.eq(#st.bon.ausweg, 0, "Alles zuruecksetzen leert den Zaehler fuer das kleine Geschaeft")

-- ------------------------------------------------------------------ 1.0: Schutz des letzten Zugfahrzeugs
local function traktor(v)
    v.spec_motorized, v.spec_drivable = {}, {}
    return v
end
local function alsTraktor() g_storeManager.items[XML].categoryName = "tractorsm" end

setup()
alsTraktor()
f, v = finanziere()
traktor(v)
T.ok(HW.vehicles.istZugfahrzeug(v), "Ausgangslage: das finanzierte Fahrzeug ist ein Traktor")
for _ = 1, 4 do admin("verzug") admin("mahn") end
T.ok(not v.deleted, "1.0: das letzte Zugfahrzeug holt die Bank nie, auch nicht das finanzierte")
T.ok(f.plan == 1 and f.pfand == 0 and f.uid ~= "", "stattdessen feste Raten, das Fahrzeug bleibt Sicherheit")
T.ok(brief("hw_bankv_post_behalten") ~= nil, "mit Brief")

-- Verwertung bei Kontoverzug nimmt das Geraet, nie den einzigen Traktor
setup()
alsTraktor()
local tr = traktor(Stub.vehicle(1, XML, 100000))
tr.propertyState, tr.sellPrice = VehiclePropertyState.OWNED, 60000
g_storeManager.items["geraet"] = { xmlFilename = "geraet", price = 10000, name = "Pflug", categoryName = "plows", species = "vehicle" }
local pflug = Stub.vehicle(1, "geraet", 10000)
pflug.propertyState, pflug.sellPrice = VehiclePropertyState.OWNED, 6000
local function weg(x) local alt = x.delete; function x:delete() self.deleted, self.isDeleted = true, true if alt ~= nil then alt(self) end end end
weg(tr) weg(pflug)
f1.money = -60000
Stub.nextMonth(4)
T.ok(pflug.deleted, "das Geraet wird versteigert")
Stub.nextMonth(3)
T.ok(not tr.deleted, "1.0: der einzige Traktor bleibt, auch wenn das Konto weit im Minus ist")
-- Stillstand: nichts mehr zu holen -> keine Strafzinsen, ein Brief
T.ok(st.mahn.still == true, "Stillstand vermerkt")
local n = 0
for _, p in ipairs(st.post) do if p.text.key == "hw_bankv_vz_still" then n = n + 1 end end
T.eq(n, 1, "Stillstand: genau ein Brief")

-- ------------------------------------------------------------------ Verzugszins nicht doppelt
setup()
f, v = finanziere()
f1.money = -9500
Stub.nextMonth(1)
local r1, rest1, z = f.rueck, f.rest, f.zins100 / 100
f1.money = -9500
Stub.nextMonth(1)
local aufschlag = B.cfg("B7", "verzugAufschlag")
local vz = math.floor(r1 * aufschlag / 100 / 12 + 0.5)
local zins = math.floor((rest1 + vz) * z / 100 / 12 + 0.5)
T.eq(f.rest, rest1 + vz + zins, "auf die Restsumme: Aufschlag auf den Rueckstand und EINMAL der Vertragszins")

-- ------------------------------------------------------------------ letzte Warnung: Dispo nur nennen, wenn es einen gab
setup()
f, v = finanziere()
for _ = 1, 3 do admin("verzug") admin("mahn") end
local w = brief("hw_bankv_vz_3_rate")
T.ok(w ~= nil and w.text[2].key == "hw_bankv_vz_dispo_kein", "ohne Dispo kein 'Dispo gekuendigt'")

-- reiner Kontoverzug bei abwesendem Hof: erst schonen, dann mahnen
setup()
g_currentMission.connectionsToPlayer[conn] = nil
f1.money = -30000
Stub.nextMonth(2)
T.eq(V.stufe(st), 0, "Kontoverzug ohne Spieler: erst geschont")
Stub.nextMonth(2)
T.ok(V.stufe(st) >= 1, "nach drei Monaten im Minus laeuft die Leiter trotzdem")
T.ok(brief("hw_bankv_vz_1_konto") ~= nil, "mit dem Text fuer das Konto, nicht fuer Raten")
T.eq(brief("hw_bankv_vz_1_rate"), nil, "kein Raten-Text ohne Rate")

-- ------------------------------------------------------------------ Kauf abgebrochen (fz_storno), Rechte
setup()
HW.vehicles.vorschussBereit = true
T.ok(HW.net.runAction("bank", "fz_antrag", { xml = XML, anzahlung = 20, monate = 48, nr = 5 }, 1, false, conn), "Freigabe")
T.eq(f1.money, 580000, "die Bank hat ihren Teil gutgeschrieben")
T.ok(hat("fz_freigabe"), "der Spieler-PC bekommt die Freigabe zum Kaufen")
HW.net.runAction("bank", "fz_storno", { nr = 5 }, 1, false, conn)
T.eq(f1.money, 500000, "Storno: Gutschrift zurueck"); T.eq(#(st.fz or {}), 0, "kein Vertrag")
T.ok(hat("hw_bankv_fz_kein_kauf"), "mit Meldung")
setup()
f, v = finanziere()
local ohneGeld = Stub.newConnection(1, false)
ohneGeld.verboten = { [Farm.PERMISSION.TRANSFER_MONEY] = true }
local geld = f1.money
T.ok(not aktion(1, "fz_sonder", { id = f.id, betrag = 1000 }, ohneGeld), "ohne Recht keine Sondertilgung")
T.eq(f1.money, geld, "nichts gebucht")
local absage
for _, pk in ipairs(ohneGeld.sent) do if pk.event.textKey == "hw_bank_fin_recht_geld" then absage = pk.event.stufe end end
T.eq(absage, "fenster", "MP-12a: die Absage kommt beim Frager an")

-- ------------------------------------------------------------------ BV-05: kein hoeherer Dispo bei offenen Zahlungen
setup(40000, 2)
f, v = finanziere()
while HW.monthOfYear(HW.month()) ~= 12 do Stub.nextMonth(1) end
st.dispo.bewilligt, st.dispo.rahmen = true, 10000
st.post = {}
f1.money = -19500
Stub.nextMonth(1)
T.eq(HW.monthOfYear(HW.month()), 1, "Jahresgespraech")
T.ok(f.rueck > 0 and A.sperre(st), "Ausgangslage: Rueckstand, Sperre")
T.ok((st.dispo.rahmen or 0) <= 10000, "BV-05: der Dispo wird dabei nicht erhoeht (" .. tostring(st.dispo.rahmen) .. ")")
T.eq(brief("hw_bank_post_dispo_mehr"), nil, "und kein Brief darueber")

-- ------------------------------------------------------------------ Texte passen zur Lage: Restschuld ohne Fahrzeug
setup()
st.fz = { { id = 1, uid = "", name = "Restschuld", preis = 0, anzahlung = 0, betrag = 20000, rest = 20000, rate = 600, zins100 = 600, monate = 36, start = 1,
    gezahlt = 0, verpasst = 0, rueck = 1200, plan = 1, pfand = 2 } }
f1.money = -9500
Stub.nextMonth(3)
T.ok(brief("hw_bankv_vz_2_plan") ~= nil and brief("hw_bankv_vz_3_plan") ~= nil, "Restschuld: eigene Texte")
T.eq(brief("hw_bankv_vz_3_rate"), nil, "keine Abholung angedroht, wo es nichts abzuholen gibt")
for _, key in ipairs({ "hw_bankv_vz_2_plan", "hw_bankv_vz_3_plan" }) do
    T.ok(string.find(g_i18n:getText(key, HW.modName), "Fahrzeug", 1, true) == nil, "Text ohne Fahrzeug: " .. key)
end

-- ------------------------------------------------------------------ 1.2.0 (S1): offene Raten aus Ratenplaenen
local function geraet(name, preis, erloes)
    g_storeManager.items[name] = { xmlFilename = name, price = preis, name = name, categoryName = "plows", species = "vehicle" }
    local x = Stub.vehicle(1, name, preis)
    x.propertyState, x.sellPrice = VehiclePropertyState.OWNED, erloes
    function x:delete() self.deleted, self.isDeleted = true, true end
    return x
end
local function ratenplan(rest, rate, rueck)
    return { id = 1, uid = "", name = "Restschuld", preis = 0, anzahlung = 0, betrag = rest, rest = rest, rate = rate, zins100 = 600, monate = 36,
        start = 1, gezahlt = 0, verpasst = 0, offen = 0, ausweg = 0, rueck = rueck or 0, rueckZins = 0, plan = 1, pfand = 2, pause = 0 }
end
local function monate(n, konto) for _ = 1, n do f1.money = konto; Stub.nextMonth(1) end end

setup()
local a, b = geraet("pflug", 40000, 30000), geraet("egge", 60000, 50000)
st.fz = { ratenplan(30000, 900) }
monate(4, -9500)
T.eq(V.stufe(st), 4, "S1: Ratenplan nicht bedient, Kuendigung"); T.ok(brief("hw_bankv_vz_4_plan") ~= nil, "eigener Text ohne Fahrzeug")
T.ok(not a.deleted and not b.deleted, "vor Stufe 5 holt die Bank dafuer nichts")
T.ok(st.fz[1].rueck >= 3 * st.fz[1].rate, "mehr als drei Raten offen")
T.ok(V.etwasZuHolen(1, st), "es ist noch etwas zu holen: kein Stillstand")
monate(1, -9500)
T.eq(V.stufe(st), 5, "Stufe 5")
T.ok(a.deleted and not b.deleted, "das kleinste Fahrzeug, das reicht - und nur eines je Monat")
T.ok(brief("hw_bankv_vz_verwertung_plan") ~= nil, "mit Brief")
T.eq(st.fz[1].rueck, 0, "die offenen Raten sind bezahlt"); T.ok(st.mahn.still ~= true, "kein Stillstand")

-- ein Plan, der bis auf den Rest faellig ist, zaehlt auch ohne drei volle Raten; ohne Kandidaten: Stillstand
setup()
st.fz = { ratenplan(1500, 900, 1500) }
monate(5, -9500)
T.ok(V.stufe(st) == 5 and st.mahn.still == true, "S1: nichts da, was die Bank nehmen darf: Stillstand")

-- ------------------------------------------------------------------ 1.2.0 (S2): Dispo-Kuendigung, Mindestluecke, Uebergroesse
setup()
local gross = geraet("haecksler", 200000, 150000)
st.dispo.bewilligt, st.dispo.rahmen = true, 100000
monate(2, -111000)
T.eq(V.stufe(st), 2, "Ausgangslage: Mahnung")
monate(1, -111000)
T.eq(V.stufe(st), 3, "letzte Warnung"); T.ok(not st.dispo.bewilligt and st.dispo.rahmen == 0, "Dispo gekuendigt")
T.ok(#st.fz == 1 and st.fz[1].plan == 1 and st.fz[1].uid == "", "S2: der genutzte Dispo wird ein Ratenplan")
T.eq(st.fz[1].betrag, 100000, "so viel wie genutzt, hoechstens der Rahmen")
T.ok(st.fz[1].rate > 0 and st.fz[1].rate < 5000, "feste Raten")
T.ok(gebucht("loan", 100000) + gebucht("bankLoan", 100000) >= 0 and B.kontostand(1) > -20000, "das Konto ist damit entlastet")
local w3 = brief("hw_bankv_vz_3_konto")
T.ok(w3 ~= nil and w3.text[1].key == "hw_bankv_vz_dispo_plan", "die letzte Warnung nennt den Ratenplan")
monate(2, -5000)
T.ok(V.stufe(st) == 0 and st.fz[1].gezahlt == 2 and not gross.deleted, "wer die Raten zahlt, ist raus - die Maschine bleibt")

-- kleine Luecke (unter 5.000): keine Versteigerung, keine Kuendigung
setup()
gross = geraet("haecksler", 200000, 150000)
monate(7, -10900)
T.ok(not gross.deleted, "S2: eine kleine Luecke kostet keine Maschine")
T.eq(V.stufe(st), 3, "und keine Kuendigung"); T.eq(#st.bon.eintraege, 0, "kein Eintrag")
local w = brief("hw_bankv_vz_3_konto")
T.eq(w.text[2].key, "hw_bankv_vz_folge_sperre", "und es wird nichts angedroht, was nicht passiert")

-- Luecke ueber der Grenze, aber jede Maschine viel zu gross: einmal Ratenplan statt Versteigerung
setup()
gross = geraet("haecksler", 200000, 150000)
monate(3, -18000)
T.eq(V.stufe(st), 3, "letzte Warnung")
monate(1, -18000)
T.eq(V.stufe(st), 4, "Kuendigung"); T.ok(not gross.deleted, "S2: die viel zu grosse Maschine bleibt")
T.ok(brief("hw_bankv_vz_4_konto") ~= nil and brief("hw_bankv_vz_luecke") ~= nil, "Briefe dazu")
T.ok(#st.fz == 1 and st.fz[1].plan == 1 and st.fz[1].betrag >= 8000 and st.fz[1].betrag < 9000, "die Luecke ist ein Ratenplan (" .. tostring(st.fz[1] and st.fz[1].betrag) .. ")")
T.eq(st.mahn.luecke, st.fz[1].id, "gemerkt")
monate(1, -40000)
T.ok(gross.deleted, "nur einmal: beim naechsten Mal wird versteigert")

-- ------------------------------------------------------------------ 1.2.0 (S4): Pfaendung nimmt auch den Netto-Tierhandel
setup()
st.fz = { ratenplan(60000, 2000, 20000) }
st.mahn.stufe = 4
local m = HW.month()
st.bon.tierZaehlt, st.bon.tierVk, st.bon.tier = true, { [m - 1] = 8000 }, { [m - 1] = 3000 }
f1.money = -9500
V.leiter(1, st, m, true)
T.ok(T.logHas("Pfaendung: 11100 von 37000 Einnahmen einbehalten"), "S4: 40000 - 8000 Tierverkauf + 5000 netto")

-- ------------------------------------------------------------------ 1.2.0 (S8): ein Brief je Lauf, Kurzlage, Texte
setup()
f, v = finanziere()
f1.money = -9500
local stat = V.einzug(1, st, HW.month())
V.leiter(1, st, HW.month(), true)
T.ok(stat.geplatzt == 1 and stat.gemahnt == true, "S8: Mahnbrief im selben Lauf ist vermerkt")
f1.money = 500000
V.zahlen(1, st, nil, conn)
f1.money = -9500
stat = V.einzug(1, st, HW.month())
V.leiter(1, st, HW.month(), false)
T.ok(stat.gemahnt == nil, "ohne Mahnbrief kein Vermerk")
local k = V.kurzlage(1, st)
T.ok(k.offen > 0 and k.restschuld == math.floor(f.rest + 0.5) and k.rate == f.rate and k.holt == false, "S8: Kurzlage im Verzug")
for _ = 1, 4 do admin("verzug") admin("mahn") end
k = V.kurzlage(1, st)
T.ok(k.restschuld > 0 and k.rate > 0 and k.offen == 0 and k.holt == false, "nach der Kuendigung: Restschuld und Rate, nichts mehr zu holen")

local function zeichen(t) local n = 0 for c in string.gmatch(t, "[^\128-\191]") do n = n + 1 end return n end
local function text(key, ...) return string.format(g_i18n:getText(key, HW.modName), ...) end
local dispo = text("hw_bankv_vz_dispo_plan", "100.000 EUR", "3.050 EUR")
for _, t in ipairs({
    text("hw_bankv_vz_3_rate", "12.000 EUR", dispo),
    text("hw_bankv_vz_3_plan", "12.000 EUR", dispo),
    text("hw_bankv_vz_3_konto", dispo, text("hw_bankv_vz_folge_verwertung")),
}) do
    T.ok(zeichen(t) <= 320, "letzte Warnung bleibt kurz: " .. zeichen(t))
end
for _, key in ipairs({ "hw_bankv_vz_1_rate", "hw_bankv_vz_1_konto" }) do
    local t = g_i18n:getText(key, HW.modName)
    T.ok(string.find(t, "ohne Folgen", 1, true) == nil and string.find(t, "Eintrag in der Akte", 1, true) ~= nil, "Erinnerung ehrlich: " .. key)
end
for _, key in ipairs({ "hw_bankv_vz_4", "hw_bankv_vz_4_plan", "hw_bankv_vz_4_konto", "hw_bankv_vz_5", "hw_bankv_vz_5_ohne" }) do
    T.ok(string.find(g_i18n:getText(key, HW.modName), "So kommen Sie zurück", 1, true) ~= nil, "Weg zurueck steht drin: " .. key)
end
