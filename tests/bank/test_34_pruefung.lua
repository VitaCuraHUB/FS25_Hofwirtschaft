-- Bank 1.2.0, Nachbesserung nach der Pruefung: Befunde strafen-1 bis -5 und -7 bis -9 (Schulden folgen der Person,
-- Festgeld und Teilzahlungen im Verzug, Verwertung). Startpaket-Testdaten aus gruender_attrappe.lua.
loadFileFn(MOD_ROOT .. "tests/bank/gruender_attrappe.lua")
local setup, waehle, darl, vertrag = Gr.setup, Gr.waehle, Gr.darl, Gr.vertrag
local brief = Gr.brief

-- ein Hof ohne Startpaket, mit Ratenplan ueber "schuld", komplett im Rueckstand, Mahnstufe "stufe"
local function plan(schuld, stufe, konto)
    setup()
    local f = V.neuerPlan(1, st, schuld, "hw_bankv_plan_konto")
    f.rueck = f.rest
    st.mahn.stufe = stufe
    f1.money = konto
    return f
end
local function festgeld(betrag, ende)
    st.festgeldNr = (st.festgeldNr or 0) + 1
    st.festgeld[#st.festgeld + 1] = { id = st.festgeldNr, betrag = betrag, laufzeit = 12, start = HW.month(),
        ende = ende or HW.month() + 12, satz100 = 250 }
end
local function einzug() return V.einzug(1, st, HW.month()) end
local function anlegen(betrag)
    HW.settings.setOn("B4", true)
    B.onAction(1, "festgeld_neu", { betrag = betrag, laufzeit = 12 }, false, conn)
    return st.antwort
end

-- ------------------------------------------------------------------ strafen-1: die Altschuld folgt auch neben einem neuen Gruender
setup()
B.gruenderKonten["spieler-a"] = true
B.schulden["spieler-a"] = 90000
st.gruend = { ab = HW.month(), aktiv = 0, wer = "", nein = false }
f1.players = { { uniqueUserId = "spieler-a" }, { uniqueUserId = "spieler-neu" } }
B.gruender.kennen(1, st)
T.eq(st.gruend.wer, "spieler-neu", "Gruenderrecht nur fuer den Neuen"); T.ok(not st.gruend.nein, "der Hof hat es")
T.eq(B.schulden["spieler-a"], nil, "die Schuld ist uebernommen")
T.ok(D.insolvent(st), "und der Hof ist im Verfahren"); T.eq(darl().ins.schuld, 90000, "mit der Summe")

-- ------------------------------------------------------------------ strafen-2: gesunder Hof mit erfuelltem Paket -> Ratenplan
local function aufloesen(vorbereiten)
    setup()
    T.ok(waehle("klein"), "Paket")
    darl().stand = "fertig"
    if vorbereiten ~= nil then vorbereiten() end
    local rest = vertrag().rest
    D.hofGeloescht(1, st)
    T.eq(B.schulden["spieler-a"], rest, "die Schuld bleibt bei der Person")
    return (B.schuldenSanft["spieler-a"] or 0) == rest
end
T.ok(aufloesen(), "erfuelltes Paket: Ratenplan, kein Verfahren")
T.ok(aufloesen(function() darl().stand = "frei" end), "ausgestiegen: ebenso")
T.ok(aufloesen(function()
    local b = A.von(1, st)
    b.eintraege[1] = { art = "r", gewicht = 5, frist = 24, t = 2 }
    b.eintraege[2] = { art = "k", gewicht = 10, frist = 36, t = 20 }
end), "freiwillige Rueckgabe und alte Kuendigung zaehlen nicht")
T.ok(not aufloesen(function() A.paketEintrag(1, st, 24) end), "frische Strafe: Verfahren")
T.ok(not aufloesen(function() darl().stand = "offen" end), "offenes Paket: Verfahren")
T.ok(not aufloesen(function() st.mahn.stufe = 3 end), "Mahnstufe 3: Verfahren")

-- ------------------------------------------------------------------ strafen-3: kein neues Festgeld, solange die Bank wartet
setup()
T.eq(anlegen(30000), "hw_bank_antwort_fg_ja", "ohne Verzug geht es")
plan(100000, 0, 90000)
T.eq(anlegen(30000), "hw_bank_antwort_fg_verzug", "Rueckstand: nein"); T.eq(#st.festgeld, 0, "nichts angelegt")
T.ok(HW.menu.text("hw_bank_antwort_fg_verzug") ~= "hw_bank_antwort_fg_verzug", "eigener Text")
plan(1000, 2, 90000); st.fz[1].rueck = 0
T.eq(anlegen(30000), "hw_bank_antwort_fg_verzug", "Mahnstufe: nein")
setup()
T.ok(waehle("klein"), "Paket"); D.beginneVerfahren(darl(), 5000); f1.money = 90000
T.eq(anlegen(30000), "hw_bank_antwort_fg_verzug", "im Verfahren: nein")

-- ab Stufe 4: Teilzahlung aus Konto (bis zur Linie) und Festgeld
local f = plan(100000, 4, 90000)
local linie = B.linie(st)
T.eq(linie, 10000, "Linie wie erwartet")
local stat = einzug()
T.ok(f.rueck > 0 and f.rueck < 5000, "fast alles bezahlt, Rest " .. f.rueck)
T.ok(math.abs(f1.money + linie) < 1, "Konto steht an der Linie: " .. f1.money)
T.ok(stat.teil > 95000 and stat.teil <= stat.summe, "Teilzahlung vermerkt (nach der laufenden Rate): " .. stat.teil)
T.ok(brief("hw_bankv_vz_teil") ~= nil, "Brief")
T.ok(HW.menu.cell(brief("hw_bankv_vz_teil")):find("%%s") == nil, "Text vollstaendig")

f = plan(100000, 4, 0)
festgeld(30000)
local rueck0 = f.rueck
einzug()
T.eq(#st.festgeld, 0, "Festgeld aufgeloest, obwohl es nicht fuer alles reicht")
T.ok(rueck0 - f.rueck >= 38000 and f.rueck > 60000, "Festgeld plus Linie gebucht: " .. (rueck0 - f.rueck))

f = plan(100000, 3, 90000)
rueck0 = f.rueck
einzug()
T.ok(f.rueck >= rueck0 and f1.money > 85000, "unter Stufe 4 weiter ganz oder gar nicht (nur die laufende Rate): " .. f1.money)

f = plan(100000, 4, -10000)
rueck0 = f.rueck
einzug()
T.ok(f.rueck >= rueck0, "nichts da: nichts gebucht")

f = plan(20000, 4, 90000)
einzug()
T.eq(f.rueck, 0, "ganz bezahlt")

-- kein Stillstand, solange Festgeld oder Guthaben da sind
f = plan(100000, 4, 5000)
T.ok(V.etwasZuHolen(1, st), "Guthaben ist zu holen")
f1.money = -10000
T.ok(not V.etwasZuHolen(1, st), "an der Linie: nichts mehr")
festgeld(30000)
T.ok(V.etwasZuHolen(1, st), "Festgeld ist zu holen")

-- Pfaendung: die Teilzahlung des Monats zaehlt an, das Konto rutscht nicht zusaetzlich unter die Linie
plan(500000, 4, 0)
A.einnahmen(st)[HW.month() - 1] = 30000
f1.money = 30000
einzug()
T.ok(math.abs(f1.money + B.linie(st)) < 1, "nach der Teilzahlung an der Linie")
V.leiter(1, st, HW.month(), true)
T.eq(V.stufe(st), 5, "Pfaendung")
T.ok(f1.money >= -B.linie(st) - 1, "kein zweiter Abzug: " .. f1.money)

-- faelliges Festgeld wird im Verzug nicht verlaengert
plan(500000, 2, -10000)
HW.settings.setOn("B4", true)
festgeld(30000, HW.month())
Stub.nextMonth(1)
T.eq(#st.festgeld, 0, "ausgezahlt statt neu festgelegt")

-- ------------------------------------------------------------------ strafen-4: das Insolvenzverfahren verwertet auch das Festgeld
setup()
T.ok(waehle("klein"), "Paket")
local schuld = vertrag().rest
f1.money = 25000
festgeld(60000)
T.ok(D.insolvenz(1, st, darl()), "Verfahren")
T.eq(#st.festgeld, 0, "Festgeld weg"); T.eq(f1.money, 25000, "Start mit 25.000")
T.eq(darl().ins.schuld, schuld - 60000, "an die Schuld gerechnet")

-- ------------------------------------------------------------------ strafen-5: Hof geloescht - Festgeld gegen die Schuld
local function weg(fest)
    setup()
    local p = V.neuerPlan(1, st, 20000, "hw_bankv_plan_konto")
    p.werId = "spieler-a"
    festgeld(fest)
    B.darlehen.hofGeloescht(1, st)
    return B.schulden["spieler-a"]
end
T.eq(weg(100000), nil, "genug Festgeld: keine Schuld")
T.eq(weg(5000), 15000, "der Rest bleibt")
T.ok(T.logHas("Festgeld gegen die Schuld"), "steht im Log")

-- ------------------------------------------------------------------ strafen-7: Monate ohne Besuch zaehlen erst ab dem Verzug
setup()
local p = V.neuerPlan(1, st, 100000, "hw_bankv_plan_konto")
for _ = 1, 14 do V.leiter(1, st, HW.month(), false) end
T.eq(st.mahn.weg, 0, "ohne Verzug zaehlt nichts")
p.rueck = p.rest
for _ = 1, 6 do V.leiter(1, st, HW.month(), false) end
T.eq(st.mahn.weg, 6, "ab dem Verzug"); T.eq(V.stufe(st), 3, "ohne Besuch hoechstens letzte Warnung")
T.eq(#A.von(1, st).eintraege, 0, "kein Eintrag")

-- ------------------------------------------------------------------ strafen-8: ein gewaehltes Paket wird nie ueberschrieben
local function alsAdmin()
    setup()
    conn.isAdmin, conn.uid = true, "spieler-a"
    st.gruend = { ab = HW.month(), aktiv = 0, wer = "", nein = false }
end
alsAdmin()
T.ok(waehle("klein"), "Paket (noch ohne Schuld)")
T.eq(st.gruend.wer, "", "der Admin zaehlt vor dem ersten Geschaeft nicht")
B.schulden["spieler-a"] = 40000
B.gruender.kennen(1, st)
T.eq(darl().paket, "klein", "Paket bleibt"); T.eq(darl().stand, "offen", "kein Verfahren")
T.eq(B.schulden["spieler-a"], nil, "uebernommen")
local neu = st.fz[#st.fz]
T.ok(neu.plan == 1 and neu.betrag == 40000, "als Ratenplan")
T.ok(brief("hw_bankv_post_uebernahme_hart") ~= nil and brief("hw_bankv_post_uebernahme_plan") == nil, "ohne 'kein schlechter Eintrag'")
T.ok(HW.menu.cell(brief("hw_bankv_post_uebernahme_hart")):find("%%s") == nil, "Text vollstaendig")
alsAdmin()
B.schulden["spieler-a"] = 40000
T.ok(not waehle("klein"), "harte Altschuld: kein Paket"); T.ok(Gr.meldung("hw_bankv_gr_altschuld") ~= nil, "mit Grund")
alsAdmin()
B.schulden["spieler-a"], B.schuldenSanft["spieler-a"] = 40000, 40000
T.ok(waehle("klein"), "Schuld aus einem gesunden Hof sperrt nicht")

-- ------------------------------------------------------------------ strafen-9: Hinweis beim Wiederkommen
T.eq(B.post.art("hw_bankv_vz_4_plan"), "kuendigung", "Kuendigung Ratenplan")
T.eq(B.post.art("hw_bankv_vz_4_konto"), "kuendigung", "Kuendigung Konto")
T.eq(B.post.art("hw_bankv_vz_4"), "kuendigung", "Kuendigung Fahrzeug")
T.eq(B.post.art("hw_bankv_vz_verwertung_plan"), "mahnung", "versteigert")
T.eq(B.post.art("hw_bankv_vz_luecke"), "vertrag", "neuer Ratenplan")
T.eq(B.post.art({ key = "hw_bankv_vz_teil" }), "mahnung", "Teilzahlung")
