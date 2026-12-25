-- Bank: Akte und Einstufung im Betrieb (BankAkte.lua, ab 0.3.99): Uebernahme alter Staende, Monatslauf,
-- Kuendigung, Tierkaeufe, Speichern/Laden, Vorab-Auskunft, fester Zufall, Einstellungen nur auf dem Server.
local B, Q, A, F, mgr, f1, st
local XML = "data/vehicles/test/traktor.xml"
local KLEIN = "data/vehicles/test/klein.xml"
local function setup(o)
    reloadMod(o or {})
    Stub.start()
    B, Q, A, F, mgr, f1 = HWBank, HWBankBonitaet, HWBank.akte, HWBank.finanz, Bank.mgr(), Bank.farm(1)
    HW.settings.setOn("B4", false)
    Bank.ohneEinfuehrung()
    g_storeManager.items[XML] = { xmlFilename = XML, price = 100000, name = "Testtraktor", species = "vehicle" }
    g_storeManager.items[KLEIN] = { xmlFilename = KLEIN, price = 16000, name = "Kleingeraet", species = "vehicle" }
    st = B.hof(1)
end
local function aktion(farmId, name, args, conn) return HW.net.runAction("bank", name, args or {}, farmId, false, conn) end
local function hatSatz(b, key)
    for _, s in ipairs(b.saetze or {}) do if s == "hw_bank_akte_" .. key then return true end end
    return false
end

-- ------------------------------------------------------------------ Uebernahme eines alten Stands (0.3.98)
setup()
st.bon = nil
st.score = 70
st.einnahmen = {}
for m = HW.month() - 5, HW.month() - 1 do st.einnahmen[m] = 20000 end
st.festgeld[1] = { id = 1, betrag = 30000, laufzeit = 12, start = 1, ende = 99, satz100 = 250 }
local b = A.von(1, st)
T.eq(b.alter, 5, "Uebernahme: Kundenalter = bekannte Monate"); T.eq(b.gutschrift, 5, "alter Punktwert 70: Gutschrift 5")
T.eq(#b.eintraege, 0, "kein Eintrag"); T.ok(b.saat > 0, "Kennung fuer den festen Zufall gesetzt")
T.eq(b.fg[HW.month()], 30000, "Festgeld-Reihe beginnt mit dem heutigen Stand"); T.eq(b.fg[HW.month() - 5], 30000, "fuer sechs Monate")
T.ok(T.logHas("Akte angelegt (Uebernahme)"), "steht im Log")
T.ok(A.von(1, st) == b, "zweiter Zugriff: dieselbe Akte, keine zweite Uebernahme")
-- viele Monate bekannt: hoechstens 12; schwacher alter Punktwert: nichts (fruehere Mahnungen zaehlen nicht)
st.bon, st.score = nil, 20
for m = HW.month() - 24, HW.month() - 1 do st.einnahmen[m] = 20000 end
b = A.von(1, st)
T.eq(b.alter, 12, "Kundenalter bei der Uebernahme hoechstens 12"); T.eq(b.gutschrift, 0, "schwacher alter Punktwert: keine Gutschrift")
T.eq(#b.eintraege, 0, "und kein Eintrag - Mahnungen hinterlassen nichts")
-- die Bank hatte schon ein Fahrzeug versteigert: erledigter Kuendigungs-Eintrag
st.bon = nil
st.fz = { { id = 1, uid = "", name = "weg", rest = 5000, rate = 300, zins100 = 600, pfand = 2 } }
b = A.von(1, st)
T.ok(#b.eintraege == 1 and b.eintraege[1].art == "k" and b.eintraege[1].t == 0, "fruehere Versteigerung: ein erledigter Kuendigungs-Eintrag")
st.fz = {}
-- neuer Hof
local neu = A.von(2, B.hof(2))
T.eq(neu.alter, 0, "neuer Hof: Kundenalter 0")
A.rechne(2, B.hof(2), mgr, HW.month(), false)
T.eq(neu.stufe, 1, "neuer Hof: Einstufung vorsichtig"); T.ok(hatSatz(neu, "leer"), "die Akte ist noch duenn")

-- ------------------------------------------------------------------ Monatslauf: aktiv, Kundenalter, Serie, Konto
setup()
Bank.kunde(1, 30000, 2)
b = st.bon
Bank.kredit(1, 100000, 120)
f1.money = 500000
local alter0, serie0 = b.alter, b.serie
Stub.nextMonth(1)
T.eq(b.alter, alter0, "Monat ohne verbundenen Spieler: Kundenalter bleibt"); T.eq(b.serie, serie0, "und die Serie auch")
T.ok(T.logHas("(Monat ohne Spieler)"), "steht im Log")
local conn = Stub.newConnection(1, false)
Stub.nextMonth(1)
T.eq(b.alter, alter0 + 1, "jemand vom Hof ist verbunden: Kundenalter + 1"); T.eq(b.serie, serie0 + 1, "Hofkredit-Rate lief: Serie + 1")
T.eq(b.konto[HW.month() - 1], 0, "Konto im Plus: nichts vermerkt")
T.ok(b.hk[HW.month()] ~= nil and b.hk[HW.month()] > 0, "Hofkredit-Restschuld in der Reihe")
-- der Merker haelt, auch wenn am Monatswechsel niemand mehr da ist
g_currentMission.connectionsToPlayer[conn] = nil
b.aktiv = false
g_currentMission.connectionsToPlayer[conn] = { farmId = 1 }
A.minute()
T.ok(b.aktiv, "Minutenlauf setzt den Merker 'Hof war online'")
g_currentMission.connectionsToPlayer[conn] = nil
Stub.nextMonth(1)
T.eq(b.alter, alter0 + 2, "der Monat zaehlt als aktiv"); T.eq(b.aktiv, false, "Merker danach geloescht")
g_currentMission.connectionsToPlayer[conn] = { farmId = 1 }
-- Kontotief im Monat: im Minus ohne Dispo
Bank.setzeKonto(1, -3000)
A.minute()
Bank.setzeKonto(1, 500000)
Stub.nextMonth(1)
T.eq(b.konto[HW.month() - 1], 2, "Konto war im Monat im Minus (ohne Dispo): vermerkt, auch wenn es am Monatswechsel wieder im Plus ist")
local _, _, _, x = A.rechne(1, st, mgr, HW.month(), false)
T.eq(x.faktoren.konto, -1.5, "ein Monat im Minus ohne Dispo kostet hoechstens anderthalb Punkte")   -- K6
-- ein neuer Hofkredit zaehlt als neuer Vertrag
local vorher = #b.vertraege
Bank.kredit(1, 20000, 60)
Stub.nextMonth(1)
T.eq(#b.vertraege, vorher + 1, "neuer Hofkredit: als neuer Vertrag vermerkt")
-- Anzeige: Worte, keine Punkte
local zeilen = A.zeilen(1)
local zn = Bank.zeile(zeilen, "hw_bank_row_note")
T.eq(zeilen[1].text, "hw_bank_k_einstufung", "erste Zeile: Ueberschrift"); T.eq(zn.a, "hw_bank_note_" .. b.stufe, "Einstufung in Worten")
T.eq(zn.w, zn.a, "als Wert rechts")
for _, z in ipairs(zeilen) do
    T.ok(string.find(g_i18n:getText(z.text, HW.modName), "Missing", 1, true) == nil, "Text vorhanden: " .. z.text)
    T.ok(type(z.a) ~= "number" and type(z.b) ~= "number", "keine Zahl in der Zeile " .. z.text)
end
HW.settings.setOn("B6", false)
T.eq(#A.zeilen(1), 0, "B6 aus: keine Einstufung in der Anzeige")
A.auffrischen(1)
T.eq(b.stufe, 2, "B6 aus: jeder Hof gilt als solide")
HW.settings.setOn("B6", true)

-- ------------------------------------------------------------------ Tierkaeufe werden von den Einnahmen abgezogen
-- KERN 1.2.0 (einnahmen-1, gewollt geaendert): der Abzug im Kaufmonat gilt nur noch als Rueckfall, wenn der Haken auf
-- BankCredits Einkommenszaehlung nicht sitzt
setup()
T.ok(B.tierHaken, "der Haken auf die Einkommenszaehlung sitzt")
Bank.kunde(1, 30000, 2)
local m0 = HW.month() - 1
local ohne = A.lage(1, st, mgr, HW.month()).umsatz
st.einnahmen[m0] = st.einnahmen[m0] + 60000      -- Auftraege und Milch
st.bon.tier[m0] = 80000                          -- im selben Monat Kuehe gekauft
T.eq(A.lage(1, st, mgr, HW.month()).umsatz, ohne + 60000, "Tierkauf loescht keine anderen Einnahmen")
B.tierHaken = false
Bank.kunde(1, 30000, 2)
local monat = HW.month()
local umsatzVor = A.lage(1, st, mgr, monat).umsatz
st.einnahmen[monat - 1] = 30000 + 200000        -- 200.000 "Umsatz" aus Tieren, die im selben Monat gekauft wurden
T.eq(A.lage(1, st, mgr, monat).umsatz, umsatzVor + 200000, "ohne Abzug stiege der Umsatz")
st.bon.tier[monat - 1] = 199000
T.eq(A.lage(1, st, mgr, monat).umsatz, umsatzVor + 1000, "mit Abzug bleibt nur die Differenz")
st.bon.tier[monat - 1] = 999999
T.eq(A.lage(1, st, mgr, monat).umsatz, umsatzVor - 15000, "nie unter null fuer den Monat (der Monat zaehlt 0; es gilt die Haelfte der letzten 24 Monate)")
A.tierkauf(1, -5000); A.tierkauf(1, -2500)
T.eq(st.bon.tier[monat], 7500, "Tierkaeufe des laufenden Monats werden mitgezaehlt")
T.eq(A.tierkauf(1, -100), nil, "der Filter veraendert den Betrag nicht")

-- ------------------------------------------------------------------ Kuendigung: Eintrag, Note, Verblassen
setup()
Bank.kunde(1, 30000, 3)
b = st.bon
conn = Stub.newConnection(1, false)
f1.money = 500000
A.kuendigung(1, st)
A.kuendigung(1, st)
T.eq(#b.eintraege, 1, "eine Verzugskette: ein Eintrag, auch bei zwei Fahrzeugen"); T.eq(b.serie, 0, "Serie beginnt neu")
A.auffrischen(1)
T.ok(b.stufe < 3, "abwaerts sofort (Einstufung " .. b.stufe .. ")")
T.ok(hatSatz(b, "kuendigung_offen"), "Akte: Vertrag gekuendigt, Zahlungen offen")
st.fz = { { id = 1, uid = "", name = "Restschuld", rest = 5000, rate = 300, zins100 = 600, rueck = 300, plan = 1, verpasst = 1, gezahlt = 3, pfand = 2 } }
f1.money = -9900           -- der Verzug besteht noch: die Rate laesst sich nicht einziehen
Stub.nextMonth(1)
T.eq(b.eintraege[1].t, nil, "solange der Verzug besteht, bleibt der Eintrag offen (volles Gewicht)")
f1.money = 500000
Stub.nextMonth(1)
T.eq(b.eintraege[1].t, 0, "Verzug weg: der Eintrag beginnt zu verblassen")
Stub.nextMonth(3)
T.eq(b.eintraege[1].t, 3, "mit jedem aktiven Monat"); T.ok(hatSatz(b, "kuendigung"), "Akte: erledigt, verliert an Gewicht")
-- danach eine Finanzierung sauber beendet: "hat sich gefangen"
A.beendet(1, st, { betrag = 16000, gezahlt = 12 })
T.ok(b.eintraege[1].gefangen, "nach dem Eintrag wieder sauber getilgt: vermerkt")
A.auffrischen(1)
T.ok(hatSatz(b, "gefangen"), "Akte: hat sich gefangen")
b.eintraege[1].t = b.eintraege[1].frist - 1
Stub.nextMonth(1)
T.eq(#b.eintraege, 0, "nach der Frist verschwindet der Eintrag")

-- ------------------------------------------------------------------ Speichern und Laden
setup()
Bank.kunde(1, 30000, 3)
b = st.bon
b.eintraege = { { art = "k", gewicht = 45, frist = 36, t = 7, gefangen = true } }
b.tier[HW.month()] = 1234
b.konto[HW.month() - 1] = 2
b.aktiv, b.tief = true, -500
A.vertrag(1, st, true)
local saat, alter, serie = b.saat, b.alter, b.serie
Stub.save()
local monatVorher = HW.month()
reloadMod{ keepFiles = true }
g_currentMission.environment.currentPeriod = ((monatVorher - 3) % 12) + 1
g_currentMission.environment.currentYear = math.floor((monatVorher - 3) / 12) + 1
Stub.start()
B, A = HWBank, HWBank.akte
b = B.farms[1].bon
T.ok(type(b) == "table", "Akte geladen")
T.eq(b.saat, saat, "Kennung fuer den Zufall bleibt (sonst liesse sich durch Neuladen neu wuerfeln)")
T.eq(b.alter, alter, "Kundenalter"); T.eq(b.serie, serie, "Serie"); T.eq(#b.beendet, 1, "beendete Finanzierungen")
T.ok(b.eintraege[1].t == 7 and b.eintraege[1].gefangen == true and b.eintraege[1].art == "k", "Eintrag mit Stand")
T.eq(b.tier[monatVorher], 1234, "Tierkaeufe"); T.eq(b.konto[monatVorher - 1], 2, "Kontofuehrung")
T.eq(b.aktiv, true, "Merker 'war online'"); T.eq(b.tief, -500, "Kontotief des laufenden Monats")
T.eq(#b.vertraege, 1, "neue Vertraege"); T.eq(#b.ausweg, 1, "kleine Geschaefte")
T.ok(not T.logHas("Akte angelegt (Uebernahme)"), "keine zweite Uebernahme nach dem Laden")
-- kaputte Akte in der Datei: wird neu uebernommen, nichts wirft
local datei = VFS["save/savegame9/hofwirtschaft.xml"]
datei["hofwirtschaft.bank.hof(0)#bon"] = "kaputt"
reloadMod{ keepFiles = true }
Stub.start()
T.eq(HW.state(), "normal", "kaputte Akte: Laden ohne Schutzschicht")
T.ok(type(HWBank.farms[1].bon) == "table" and HWBank.farms[1].bon.saat > 0, "die Akte wurde neu angelegt")

-- ------------------------------------------------------------------ Vorab-Auskunft: kostet nichts, legt nichts an
setup()
Bank.kunde(1, 12000, 2)
f1.money = 500000
conn = Stub.newConnection(1, false)
local kollege = Stub.newConnection(1, false)
local function antwort(c)
    for i = #c.sent, 1, -1 do
        local pk = c.sent[i]
        if pk.className == "HWNoticeEvent" and pk.event.stufe == "antwort" then return HW.codec.decode(pk.event.argText), pk.event.textKey end
    end
end
local vertraege = #st.bon.vertraege
T.ok(aktion(1, "fz_auskunft", { xml = XML, anzahlung = 20, monate = 24, cfg = {}, preis = 100000, nr = 7 }, conn), "Auskunft beantwortet")
local a, name = antwort(conn)
T.eq(name, "fz_auskunft", "Antwort traegt den Namen der Auskunft"); T.eq(a.nr, 7, "und die Nummer der Frage")
T.eq(a.ampel, "gelb", "Trecker 100.000 mit 20 % ueber 24 Monate: geht mit Aenderung"); T.eq(a.text.key, "hw_bank_bon_a_anz", "Gegenangebot als Text"); T.eq(a.text[1], 50, "mit 50 % Anzahlung (1.2.0: Maschinen-Deckel)")
T.eq(a.anzahlung, 20000, "Zahlen der gewaehlten Kombination: Anzahlung"); T.eq(a.betrag, 80000, "Kredit")
T.ok(a.rate > 3400 and a.rate < 3800 and a.zins > 6 and a.zins < 9, "Rate und Zins: " .. a.rate .. " / " .. a.zins)
T.eq(a.gebuehr, 800, "Vertragsgebuehr 1 %"); T.ok(a.gesamt > 100000, "Gesamtzahlung einschliesslich Gebuehr")
T.eq(antwort(kollege), nil, "die Antwort geht nur an den, der fragt")
T.eq(#(st.fz or {}), 0, "nichts angelegt"); T.eq(f1.money, 500000, "nichts gebucht"); T.eq(#st.bon.vertraege, vertraege, "zaehlt nirgends")
T.eq(#g_currentMission.vehicleSystem.vehicles, 0, "kein Fahrzeug geliefert")
aktion(1, "fz_auskunft", { xml = XML, anzahlung = 50, monate = 48, cfg = {}, preis = 100000, nr = 8 }, conn)
a = antwort(conn)
T.eq(a.ampel, "gruen", "mit 50 %: geht"); T.eq(a.text.key, "hw_bank_bon_z_ok", "Zusage in Worten")
aktion(1, "fz_auskunft", { xml = XML, anzahlung = 0, monate = 12, cfg = {}, preis = 100000, nr = 9 }, conn)
a = antwort(conn)
T.eq(a.ampel, "gelb", "ohne Anzahlung: Gegenangebot (Mindest-Anzahlung der Einstufung)"); T.eq(a.text.key, "hw_bank_bon_a_lz", "mit laengerer Laufzeit")
aktion(1, "fz_auskunft", { xml = "gibts/nicht.xml", anzahlung = 0, monate = 12, nr = 10 }, conn)
a = antwort(conn)
T.eq(a.ampel, "rot", "unbekanntes Fahrzeug: rot"); T.eq(a.text.key, "hw_bank_fin_unbekannt", "mit Grund"); T.eq(a.rate, nil, "ohne Zahlen")
aktion(1, "fz_auskunft", { xml = XML, anzahlung = 7, monate = 12, nr = 11 }, conn)
T.eq(antwort(conn).ampel, "rot", "ungueltige Wahl: rot")
-- der Antrag mit der gezeigten Rate geht durch; mit einer anderen nicht
aktion(1, "fz_auskunft", { xml = XML, anzahlung = 50, monate = 48, cfg = {}, preis = 100000, nr = 12 }, conn)
a = antwort(conn)
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 50, monate = 48, cfg = {}, preis = 100000, rate = a.rate + 1 }, conn), "andere Rate als gezeigt: abgelehnt")
Bank.kaufBereit()
T.ok(aktion(1, "fz_antrag", { xml = XML, anzahlung = 50, monate = 48, cfg = {}, preis = 100000, rate = a.rate }, conn), "gezeigte Rate: angenommen")
Bank.kaufe(1)
T.eq(f1.money, 500000 - 50000 - 500, "abgebucht: Anzahlung und Vertragsgebuehr")
T.eq(st.fz[1].rate, a.rate, "Vertrag mit der gezeigten Rate"); T.eq(#st.bon.vertraege, vertraege + 1, "jetzt zaehlt er als neuer Vertrag")
local gebuehr = 0
for _, bk in ipairs(f1.booked) do if bk.stat == "bankLoanInterest" and bk.amount == -500 then gebuehr = gebuehr + 1 end end
T.eq(gebuehr, 1, "Gebuehr als Kreditkosten gebucht")
-- zu wenig Geld fuer Anzahlung UND Gebuehr
st.fz = {}       -- KERN 1.2.0 (K7): das erste Geraet ist bezahlt - in der Fruehphase laeuft nur eines zur Zeit
f1.money = 8099
T.ok(not aktion(1, "fz_antrag", { xml = KLEIN, anzahlung = 50, monate = 24, cfg = {} }, conn), "Anzahlung 8.000 plus Gebuehr 100 nicht gedeckt: abgelehnt")
T.eq(Bank.letzte(conn), "hw_bank_fin_anzahlung", "mit Grund")
f1.money = 8200
T.ok(aktion(1, "fz_antrag", { xml = KLEIN, anzahlung = 50, monate = 24, cfg = {} }, conn), "mit 100 mehr geht es")
Bank.kaufe(1)
T.eq(f1.money, 100, "Anzahlung 8.000 und Mindestgebuehr 100 gebucht")
-- ohne Kaufrecht: weder Auskunft noch Antrag
local ohne = Stub.newConnection(1, false)
ohne.verboten = { [Farm.PERMISSION.BUY_VEHICLE] = true }
aktion(1, "fz_auskunft", { xml = XML, anzahlung = 50, monate = 48, nr = 13 }, ohne)
T.eq(antwort(ohne).text.key, "hw_bank_fin_recht", "ohne Kaufrecht: die Auskunft sagt es")
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 50, monate = 48 }, ohne), "und der Antrag wird abgelehnt")

-- ------------------------------------------------------------------ fester Zufall: nicht neu wuerfelbar
setup()
local echt = HWBankBonitaet.zufall
Bank.kunde(1, 12000, 2)
HWBankBonitaet.zufall = echt
local fzg = F.fahrzeug(1, { xml = XML, cfg = {} })
T.ok(fzg ~= nil and fzg.wert == 85000 and fzg.wertQuelle == "Annahme", "ohne Auskunft des Spiels: Verkaufswert 85 % (Annahme)")
local r1 = F.entscheide(1, st, fzg, 40, 48)
local gleich = true
for i = 1, 20 do
    local r = F.entscheide(1, st, fzg, 40, 48)
    if r.art ~= r1.art or r.pct ~= r1.pct or r.kulanz ~= r1.kulanz then gleich = false end
end
T.ok(gleich, "zwanzigmal dieselbe Frage im selben Monat: zwanzigmal dieselbe Antwort")
local z = Q.zufall(st.bon.saat, 1, fzg.xml, HW.month(), "kulanz")
T.ok(z ~= Q.zufall(st.bon.saat, 1, fzg.xml, HW.month() + 1, "kulanz"), "im naechsten Monat ein anderer Wert")
T.ok(z ~= Q.zufall(st.bon.saat, 1, KLEIN, HW.month(), "kulanz"), "fuer ein anderes Fahrzeug auch")
-- das Spiel nennt den Verkaufswert: der wird benutzt (neu und gebraucht), nie mehr als der bezahlte Preis
Vehicle = Vehicle or {}
local altFn = Vehicle.calculateSellPrice
Vehicle.calculateSellPrice = function(item, alter, zeit, preis, reparatur, lack) return preis * (alter > 0 and 0.5 or 0.76) - reparatur - lack end
fzg = F.fahrzeug(1, { xml = XML, cfg = {} })
T.ok(fzg.wert == 76000 and fzg.wertQuelle == "Spiel", "Verkaufswert aus dem Spiel: " .. tostring(fzg.wert))
g_currentMission.vehicleSaleSystem.items = { { id = 5, xmlFilename = XML, price = 40000, configurations = {}, age = 30, damage = 0, wear = 0, operatingTime = 100 } }
fzg = F.fahrzeug(1, { xml = XML, sale = { id = 5, preis = 40000, op = 100 } })
T.ok(fzg.gebraucht and fzg.preis == 40000 and fzg.wert == 40000, "gebraucht: Wert aus Neupreis, Alter und Stunden, hoechstens der bezahlte Preis: " .. tostring(fzg.wert))
Vehicle.calculateSellPrice = function() error("gibt es nicht") end
fzg = F.fahrzeug(1, { xml = XML, cfg = {} })
T.ok(fzg.wert == 85000 and fzg.wertQuelle == "Annahme", "wirft die Rechnung des Spiels: Annahme")
Vehicle.calculateSellPrice = altFn

-- ------------------------------------------------------------------ Einstellungen der Bank bleiben auf dem Server
setup()
T.ok(HW.settings.set("B6", "bon_sockel", 5000), "Einstellung der Bonitaet setzbar")
T.eq(A.p().sockel, 5000, "die Pruefung rechnet mit dem eingestellten Wert")
T.eq(HW.settings.publicValues()["B6|bon_sockel"], nil, "sie reist nicht zum Spieler-PC")
T.ok(string.find(HW.settings.encodeCore(), "bon_sockel", 1, true) == nil, "auch nicht im Zustand core")
HW.settings.set("B3", "ueberzugMax", 12000)
T.eq(HW.settings.publicValues()["B3|ueberzugMax"], 12000, "andere Einstellungen reisen weiter")
T.eq(A.p().auslastung[3], 60, "Felder je Einstufung kommen aus den Einstellungen")
HW.settings.set("B6", "bon_auslastung3", 55)
T.eq(A.p().auslastung[3], 55, "und sind einzeln einstellbar")
T.eq(A.p().kulanzMax, Q.P.kulanzMax, "nicht gesetzte Werte: Startzahl")

-- ------------------------------------------------------------------ Fenster auf dem Spieler-PC: Zeilen aus der Auskunft
setup({ server = false, dedicated = false })
local S = HW.shop
local t = S.zeilen(100000, 48, nil, true)
T.ok(t.antwort ~= "" and not t.okAktiv and t.werte.rate == "-", "ohne Antwort: nur 'die Bank rechnet'")
t = S.zeilen(100000, 48, { ampel = "gelb", text = { key = "hw_bank_bon_a_anz", 50 }, anzahlung = 30000, betrag = 70000, zins = 7.57, rate = 1697, gebuehr = 700, gesamt = 112156 }, true)
T.ok(string.find(t.werte.rate, "1697", 1, true) ~= nil and string.find(t.werte.zins, "7,57", 1, true) ~= nil, "Rate und Zins aus der Antwort des Servers")
T.ok(string.find(t.werte.gebuehr, "700", 1, true) ~= nil and string.find(t.werte.gesamt, "112156", 1, true) ~= nil, "Gebuehr und Gesamtkosten")
T.ok(string.find(t.antwort, "Mit 50 % Anzahlung sind wir dabei", 1, true) ~= nil, "Antwort der Bank in Worten: " .. t.antwort)
t = S.zeilen(100000, 48, { ampel = "rot", text = { key = "hw_bank_fin_unbekannt" } }, true)
T.ok(t.werte.rate == "-" and #t.antwort > 20 and not t.okAktiv, "Ablehnung ohne Zahlen: nur die Antwort")
for _, key in ipairs({ "hw_core_fin_d_wartet", "hw_core_fin_antwort", "hw_core_fin_l_gesamt", "hw_core_fin_ok_gruen", "hw_core_fin_zusammen_kurz" }) do
    T.ok(string.find(g_i18n:getText(key, HW.modName), "Missing", 1, true) == nil, "Text vorhanden: " .. key)
end
-- der Anbieter der Bank liefert die Zahlen nicht mehr selbst
T.ok(S.provider ~= nil and S.provider.auskunft == "fz_auskunft" and S.provider.rechne == nil, "Anbieter: Zahlen kommen als Vorab-Auskunft vom Server")
local st2 = S.provider.stufen(1, 100000)
T.eq(#st2.anzahlungen, 6, "waehlbar: 0 bis 50 % in Zehnerschritten"); T.eq(st2.laufzeiten[#st2.laufzeiten], 84, "bis 84 Monate"); T.eq(st2.laufzeiten[6], 72, "72 Monate sind neu")
-- Empfang: nur die Antwort auf die letzte Frage zaehlt
local gezeigt = {}
S.dialog = { hwCtx = {}, hwFrage = 5, hwZeigen = function(self) gezeigt[#gezeigt + 1] = self.hwAntwort end }
S.installed = false
T.ok(HW.net.onReply("fz_auskunft", function(daten)
    local d = S.dialog
    if type(daten) == "table" and tonumber(daten.nr) == d.hwFrage then d.hwAntwort = daten; d:hwZeigen() end
end), "Empfaenger angemeldet")
HW.net.receiveNotice(1, "antwort", "fz_auskunft", HW.codec.encode({ nr = 4, ampel = "gruen" }))
T.eq(#gezeigt, 0, "veraltete Antwort wird uebergangen")
HW.net.receiveNotice(1, "antwort", "fz_auskunft", HW.codec.encode({ nr = 5, ampel = "gruen" }))
T.eq(#gezeigt, 1, "die Antwort auf die letzte Frage kommt an"); T.eq(#HW.net.notices, 0, "eine Antwort mit Daten ist keine Meldung")
S.dialog = nil
