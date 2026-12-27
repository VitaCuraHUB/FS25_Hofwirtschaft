-- Bank: Startpakete (BankPakete/BankDarlehen): Waehlen, Sonderrechte, Entweder-oder, Etappen, Speichern.
-- Geprueft wird die Mechanik mit TESTDATEN (gruender_attrappe.lua). Messen, Folgen, Pfand, Neuanfang: eigene Dateien.
loadFileFn(MOD_ROOT .. "tests/bank/gruender_attrappe.lua")
local setup, meldung, brief, waehle, darl, vertrag = Gr.setup, Gr.meldung, Gr.brief, Gr.waehle, Gr.darl, Gr.vertrag
local land, maschine, monate, sauber = Gr.land, Gr.maschine, Gr.monate, Gr.sauber

-- ------------------------------------------------------------------ Auswahl aus den Daten
setup()
local z = D.zeilen(1)
T.eq(#z, 8, "drei Hinweise, Normal starten, drei Gesichter, das Kleingedruckte")
T.eq(z[4].aktionen[1].name, "gr_normal", "Normal starten zuerst")
T.eq(z[5][1], "hw_bank_gr_sp_alle", "Gesicht"); T.eq(#z[5].aktionen, 2, "je Groesse ein Knopf")
T.eq(z[5].aktionen[1].titel, "hw_bank_gr_btn_klein", "klein")
T.eq(z[7][1], "hw_bank_gr_sp_milch", "Milch"); T.eq(z[7].aktionen[1].args.schwerpunkt, "milch", "mit Schwerpunkt")
T.eq(z[7].aktionen[1].wahl[1].name, "v1", "eine Frage je Versprechen")
T.eq(table.concat(z[7].aktionen[1].wahl[1].werte, " "), "tiere_COW tiere_PIG_SHEEP auftraege", "Liste nach Schwerpunkt gefiltert")
local frage = z[7].aktionen[1].wahl[2]
T.eq(frage.name, "mut", "als letzte Frage die Mutkarte"); T.eq(frage.werte[1], "keine", "ueberspringbar")
T.eq(table.concat(frage.werte, " "), "keine bunterAcker winterfest alterFreund schuldenbremse", "ohne Auftragsbuch nur diese")
T.eq(#z[5].aktionen[2].wahl, 3, "gross: zwei Karten und Mutkarte")
T.ok(z[5].aktionen[1].confirm, "mit Rueckfrage")
T.eq(z[5].aktionen[2].aus, "hw_bank_gr_spaeter", "nicht freigegeben: grau")
T.eq(z[8][1], "hw_bank_gr_klein_titel", "Regeln stehen einmal am Ende"); T.eq(#z[8].aktionen, 0, "nur zum Lesen")
for i = 5, 7 do
    for _, x in ipairs(z[i].zeilen) do T.ok(x.text ~= "hw_bank_gr_kopf_regeln" and x.text ~= "hw_bank_gr_kopf_mut", "Gesicht ohne Kleingedrucktes") end
end
sauber("Auswahl")

-- ------------------------------------------------------------------ Waehlen: Rechte, Eingaben, einmalig, alter Hof
local gast = Stub.newConnection(1, false)
local leiter = HW.net.isFarmManager
HW.net.isFarmManager = function(c) return c ~= gast end
T.ok(not waehle("klein", nil, gast), "kein Hofleiter: nein"); T.ok(meldung("hw_bankv_hk_nur_leiter", gast) ~= nil, "und er erfaehrt warum")
HW.net.isFarmManager = leiter
T.ok(not waehle("riesig"), "unbekanntes Paket"); T.ok(not waehle("mittel", "tiere"), "unbekannter Schwerpunkt"); T.ok(not waehle("mittel"), "ohne Schwerpunkt nicht")
T.ok(not waehle("gross"), "nicht freigegeben"); T.ok(meldung("hw_bank_gr_spaeter") ~= nil, "mit Grund")
T.eq(f1.money, 100000, "kein Geld")
T.ok(waehle("klein"), "gewaehlt")
T.eq(f1.money, 200000, "Betrag auf dem Konto"); T.eq(vertrag().pause, 3, "Pause aus den Daten"); T.eq(vertrag().monate, 60, "Laufzeit")
T.eq(vertrag().zins100, math.floor((B.basisZins(Bank.mgr()) + 2) * 100 + 0.5), "Zinsaufschlag aus den Daten")
T.ok(not waehle("klein"), "nur einmal"); T.eq(#st.fz, 1, "ein Vertrag")
T.eq(B.finanz.restSumme(1), 100000, "zaehlt als Schuld")
setup()
HW.settings.values = HW.settings.values or {}
local alt = A.p
A.p = function() local p = alt() p.grAlle = 1 return p end
T.ok(waehle("gross"), "Schalter grAlle: zum Testen waehlbar")
A.p = alt
setup({ welt = "alt" })
T.eq(#D.zeilen(1), 0, "bestehender Hof bekommt nichts"); T.ok(not waehle("klein"), "auch der Server sagt nein"); T.eq(f1.money, 100000, "kein Geld")

-- ------------------------------------------------------------------ Wahlfenster: 3 aktive Monate
setup()
monate(2); T.eq(#D.zeilen(1), 8, "im dritten Monat noch waehlbar")
monate(1); T.eq(#D.zeilen(1), 0, "danach nicht mehr"); T.ok(not waehle("klein"), "auch der Server nicht")
T.eq(B.gruender.wahlRest(1, st, A.p()), 0, "Fenster zu")
T.ok(B.gruender.boden(1, st, A.p()) ~= nil, "die Starthilfe des Gruenderjahrs bleibt")
setup()
Bank.farm(1).players = {}; g_currentMission.connectionsToPlayer = {}
Stub.nextMonth(5); Bank.farm(1).players = { { uniqueUserId = "spieler-a" } }
T.ok(B.gruender.wahlRest(1, st, A.p()) > 0, "Monate ohne Spieler zaehlen nicht")

-- ------------------------------------------------------------------ Standard: entweder Maschinen ODER Hofdarlehen
local function hofdarlehen(betrag)
    Bank.ohneGebuehr()
    return B.hk.antrag(1, { zweck = 1, betrag = betrag, jahre = 5 }, conn) and B.hk.annehmen(1, conn, {})
end
local function trecker() return B.finanz.antrag(1, { xml = "x", anzahlung = 20, monate = 48 }, conn) end
setup()
T.ok(hofdarlehen(50000), "Hofdarlehen 50.000 ohne Einnahmen")
T.eq(st.gruend.hilfe, "hk", "gemerkt")
T.ok(not trecker(), "dann keine Maschinenfinanzierung"); T.ok(meldung("hw_bank_gr_nur_eins_fz") ~= nil, "mit Grund")
T.eq(D.hindernis(1, st, A.p()), "hw_bank_gr_schon_hilfe", "und kein Paket mehr (Luecke zu)")
T.ok(not waehle("klein"), "Server lehnt ab"); T.eq(#D.zeilen(1), 0, "nicht angeboten")
setup()
B.gruender.merkeHilfe(1, st, "fz", A.p())
T.ok(not hofdarlehen(50000), "nach Maschinenfinanzierung kein Hofdarlehen"); T.ok(meldung("hw_bank_gr_nur_eins_hk") ~= nil, "mit Grund")
T.eq(B.gruender.boden(1, st, A.p()), nil, "keine Untergrenze mehr")
setup()
local offenV = HW.vehicles.vorschussOffen
HW.vehicles.vorschussOffen = function() return true end
T.ok(not hofdarlehen(50000), "waehrend ein finanzierter Kauf laeuft auch nicht")
T.ok(not waehle("klein"), "und kein Paket")
HW.vehicles.vorschussOffen = offenV
setup()
st.gruend.aktiv = 12
T.eq(B.gruender.nurEins(1, st, "hk", A.p()), false, "nach dem Gruenderjahr keine Sperre")
setup({ welt = "alt" })
T.eq(B.gruender.nurEins(1, st, "hk", A.p()), false, "alte Hoefe nie")

-- ------------------------------------------------------------------ Paket ersetzt die Sonderrechte
setup()
T.ok(waehle("klein"), "klein")
T.eq(B.gruender.boden(1, st, A.p()), nil, "keine 50.000 mehr dazu")
B.gruender.merkeHilfe(1, st, "hk", A.p()); T.eq(st.gruend.hilfe, nil, "normale Bankgeschaefte zaehlen nicht als Starthilfe")
T.eq(B.gruender.nurEins(1, st, "fz", A.p()), false, "und sperren sich nicht")

-- ------------------------------------------------------------------ Versprechen waehlen, alles sofort, Stichtag
setup()
T.ok(not waehle("mittel", "acker", nil, { "tiere_COW" }), "passt nicht zum Schwerpunkt")
T.ok(not waehle("mittel", "acker", nil, { "gibtsNicht" }), "unbekannt")
T.ok(meldung("hw_bank_gr_wahl_falsch") ~= nil, "mit Grund"); T.eq(f1.money, 100000, "kein Geld")
T.ok(not D.waehlen(1, { paket = "mittel", schwerpunkt = "acker" }, conn), "ohne Versprechen nicht")
T.ok(waehle("mittel", "acker", nil, { "auftraege" }), "Ackerbau mit Auftraegen")
T.eq(f1.money, 300000, "alles sofort"); T.eq(vertrag().betrag, 200000, "voller Vertrag")
T.eq(#darl().et[1].k, 2, "Pflicht und Wahl"); T.eq(darl().et[1].k[1].id, "einnahmen", "Pflicht"); T.eq(darl().et[1].k[2].id, "auftraege", "Wahl")
for _ = 1, 3 do Gr.buche(10, "missionIncome") end
monate(2, 5000); T.eq(darl().et[1].s, "offen", "ein Ziel zaehlt erst am Stichtag")
monate(4, 5000)
T.eq(darl().et[1].s, "ok", "am Stichtag geschafft"); T.eq(darl().stand, "fertig", "Paket zu Ende")
sauber("geschafft")
setup()
local p = A.p; A.p = function() local x = p() x.grAlle = 1 return x end
T.ok(not waehle("gross", nil, nil, { "fabrikenBesitz", "fabrikenBesitz" }), "nicht zweimal dasselbe")
T.ok(waehle("gross"), "zwei verschiedene"); T.eq(#darl().et[1].k, 2, "beide")

-- ------------------------------------------------------------------ verfehlt, Nachfrist, gescheitert
setup()
T.ok(waehle("klein"), "klein")
maschine(42000, "m1")
monate(6); T.eq(darl().et[1].s, "nachfrist", "84 %: Nachfrist"); sauber("Nachfrist")
maschine(8000, "m2")
monate(2); T.eq(darl().et[1].s, "nachfrist", "kurz vorher gekauft reicht nicht")
monate(1); T.eq(darl().et[1].s, "ok", "in der Nachfrist geschafft"); T.eq(vertrag(2), nil, "keine Strafe")
setup()
T.ok(waehle("klein"), "klein"); maschine(42000, "m1")
monate(8); T.eq(darl().et[1].s, "nachfrist", "noch Zeit"); monate(1)
T.eq(darl().et[1].s, "verfehlt", "keine zweite Nachfrist")
setup()
T.ok(waehle("klein"), "klein"); maschine(30000, "m1")
local satz = vertrag().zins100
monate(6)
T.eq(darl().et[1].s, "verfehlt", "60 %: gleich verfehlt"); T.eq(vertrag().zins100, satz + 200, "Zins hoeher")
T.eq(darl().stand, "fertig", "Ende"); T.ok(Gr.meldung("hw_bank_gr_verfehlt") ~= nil, "Meldung"); sauber("verfehlt")
setup()
T.ok(waehle("klein"), "klein")
monate(6)
T.eq(darl().et[1].s, "gescheitert", "unter der Haelfte"); sauber("gescheitert")

-- ------------------------------------------------------------------ Jahrespruefung
setup()
T.ok(waehle("mittel", "milch"), "Milch")
satz = vertrag().zins100
monate(3)
T.eq(darl().et[1].s, "verfehlt", "ohne Einnahmen")
T.eq(vertrag().zins100, satz + 200, "Zins zwei Punkte hoeher"); T.eq(darl().stand, "offen", "sonst passiert nichts")

-- ------------------------------------------------------------------ Monate ohne Spieler
setup()
T.ok(waehle("klein"), "klein")
monate(2)
Bank.farm(1).players = {}; g_currentMission.connectionsToPlayer = {}
Stub.nextMonth(8)
T.eq(darl().aktiv, 2, "nur gespielte Monate"); T.eq(vertrag(2), nil, "keine Folgen ohne Spieler")

-- ------------------------------------------------------------------ Speichern und Laden mittendrin
setup()
T.ok(waehle("mittel", "milch"), "Milch")
monate(2, 2000)
local vorher = { rest = vertrag().rest, aktiv = darl().aktiv }
Stub.save()
setup({ keepFiles = true, welt = "alt" })
T.ok(darl().paket == "mittel" and darl().sp == "milch" and darl().aktiv == vorher.aktiv, "Paket geladen")
T.eq(#darl().et, 2, "Etappen"); T.eq(darl().et[2].k[2].tier[1], "COW", "Tierliste"); T.eq(D.strafEintrag(darl().et).betrag, 10000, "Zahlen")
T.eq(darl().et[2].unter50[4].anteil, 25, "Folgen")
T.ok(vertrag() ~= nil and vertrag().rest == vorher.rest, "Vertrag bleibt Paketdarlehen")
T.ok(B.gruenderKonten["spieler-a"] == true, "Spieler gemerkt")
setup()
T.ok(hofdarlehen(50000), "Hofdarlehen"); Stub.save()
setup({ keepFiles = true, welt = "alt" })
T.eq(st.gruend.hilfe, "hk", "Starthilfe gemerkt")

-- ------------------------------------------------------------------ Datenaenderung, zweiter Hof
setup()
T.ok(waehle("klein"), "klein")
B.PAKETE[1].liste[1].wert = 1
T.eq(darl().et[1].k[1].wert, 50000, "beim Waehlen kopiert")
local st2 = B.hof(2)
T.ok(D.waehlen(2, Gr.args("klein"), Stub.newConnection(2, false)), "Hof 2 waehlt fuer sich"); T.eq(#st2.fz, 1, "eigener Vertrag")
T.eq(#st.fz, 1, "Hof 1 unveraendert")

-- ------------------------------------------------------------------ die echten Daten sind vollstaendig (ohne Zahlen zu pruefen)
setup({ echt = true })
T.eq(#D.zeilen(1), #B.GESICHTER + 5, "jedes Gesicht wird angeboten")
T.eq(B.GESICHTER[1], "lohn", "Lohnunternehmer zuerst")
-- das Kleingedruckte nennt je Groesse nur eine Fassung: sie muss fuer jedes Gesicht dieser Groesse stimmen
for _, def in ipairs(B.PAKETE) do
    local muster = nil
    for _, sp in ipairs(def.schwerpunkte or { "alle" }) do
        for _, e in ipairs(def.etappen[sp]) do
            if e.id == "stichtag" then
                local teile = {}
                for _, name in ipairs({ "verfehlt", "unter50" }) do
                    for _, x in ipairs(e[name] or {}) do
                        if x.art == "rueckzahlplan" then teile[#teile + 1] = name .. x.anteilRestschuld .. "/" .. x.monate end
                        if x.art == "zusatzrate" then teile[#teile + 1] = name .. x.prozent .. "/" .. x.freibetrag .. "/" .. x.monate end
                    end
                end
                local text = table.concat(teile, " ")
                muster = muster or text
                T.eq(text, muster, "gleiche Folgen fuer alle Gesichter: " .. def.id .. " " .. sp)
            end
        end
    end
end
for _, r in ipairs(D.zeilen(1)) do if r.eintrag then T.ok(#r.zeilen <= 32, "Seite bleibt kurz: " .. tostring(r[1]) .. " " .. #r.zeilen) end end
sauber("echte Auswahl")
for _, def in ipairs(B.PAKETE) do
    for _, sp in ipairs(def.schwerpunkte or { "alle" }) do
        setup({ echt = true })
        local p = A.p; A.p = function() local x = p() x.grAlle = 1 return x end
        T.ok(waehle(def.id, sp), "waehlbar: " .. def.id .. " " .. sp)
        T.ok(#darl().et > 0, "hat Etappen")
        local stichtag = false
        for _, e in ipairs(darl().et) do
            T.ok(#e.k >= 1 and #e.k <= 4, "ein bis vier Kriterien")
            for _, k in ipairs(e.k) do T.ok(D.KRITERIEN[k.id] ~= nil, "Kriterium bekannt: " .. tostring(k.id)) end
            for _, name in ipairs({ "geschafft", "verfehlt", "unter50" }) do
                for _, x in ipairs(e[name] or {}) do
                    T.ok(({ schuldErlass = 1, strafe = 1, zins = 1, eintragBankakte = 1, rueckzahlplan = 1, zusatzrate = 1 })[x.art] ~= nil, "Folge bekannt")
                end
            end
            stichtag = stichtag or e.id == "stichtag"
        end
        T.ok(stichtag, "mit Stichtag")
        sauber("echter Stand " .. def.id .. " " .. sp)
    end
end

-- ------------------------------------------------------------------ Netz: der Mitspieler sieht den Fortschritt
setup()
T.ok(waehle("klein"), "klein")
conn.sent = {}
Stub.nextMonth(1)
local paket = nil
for _, p in ipairs(conn.sent) do
    if p.className == "HWStateEvent" and p.event.modulId == "menu" then paket = p end
end
T.ok(paket ~= nil, "Menue geht an den Mitspieler")
GR24_PAKET = paket
reloadMod{ server = false }
Stub.start()
Stub.deliver(GR24_PAKET, Stub.serverConnection)
local text = {}
local function sammle(v)
    if type(v) == "string" then text[#text + 1] = v
    elseif type(v) == "table" then for _, y in pairs(v) do sammle(y) end end
end
sammle(HW.menu.get(1))
T.ok(string.find(table.concat(text, "|"), "hw_bank_gr_k_maschinenNetto", 1, true) ~= nil
    or string.find(table.concat(text, "|"), "Eigene Maschinen", 1, true) ~= nil, "Fortschritt beim Mitspieler sichtbar")

-- ------------------------------------------------------------------ Reiter "Startpaket" (1.3.0): Gruppen, verschwindet nach der Abrechnung
setup({ echt = true })
HW.menu.apply(1, HW.menu.encode(1))
local liste = {}
for _, e in ipairs(HW.menu.entries(1, "start", false)) do liste[#liste + 1] = (e.kopf and "#" or "") .. e.titel end
T.eq(table.concat(liste, "|"), "#Startpaket|Worum geht's?|#Ohne Versprechen|Normal starten|#Mit Versprechen|Lohnunternehmer|Jungbauer|Milchbäuerin|Müllerin|Viehhalter|Molkerei-Vertrag|#Nachlesen|Das Kleingedruckte", "Startpaket in Gruppen")
for _, e in ipairs(HW.menu.entries(1, "bank", false)) do T.ok(e.titel ~= "Lohnunternehmer" and e.titel ~= "Startpaket", "die Bankliste bleibt frei davon") end
T.ok(table.concat(HW.menu.tabs(false, 1), ","):find("start", 1, true) ~= nil, "Reiter da")
T.ok(waehle("klein", "lohn"), "gewaehlt")
HW.menu.apply(1, HW.menu.encode(1))
T.eq(HW.menu.entries(1, "start", false)[2].titel, "Euer Versprechen", "danach der eigene Stand")
darl().stand = "fertig"
HW.menu.apply(1, HW.menu.encode(1))
T.ok(table.concat(HW.menu.tabs(false, 1), ","):find("start", 1, true) == nil, "abgerechnet: Reiter weg")
-- Klein, Mittel, Gross stehen im Verhaeltnis: mehr Geld heisst mehr Einnahmen und mehr Besitz
local wert = {}
for _, def in ipairs(B.PAKETE) do
    for _, sp in ipairs(def.schwerpunkte or {}) do
        wert[sp] = wert[sp] or {}
        local w = {}
        for _, e in ipairs(def.etappen[sp]) do if e.id == "stichtag" then w.einnahmen = e.k[1].wert end end
        for _, k in ipairs(def.liste) do if k.sp ~= nil and k.sp[1] == sp and k.id ~= "tiere" and k.id ~= "einnahmen" then w[k.id] = k.wert end end
        for _, alt in ipairs(wert[sp]) do
            T.ok(w.einnahmen >= alt.einnahmen * 1.35, sp .. " " .. def.id .. ": deutlich mehr Einnahmen als die Groesse davor")
            for _, id in ipairs({ "maschinenNetto", "hektarEigen" }) do T.ok((w[id] or 0) > (alt[id] or 0), sp .. " " .. def.id .. ": mehr " .. id) end
        end
        table.insert(wert[sp], w)
        T.ok(w.hektarEigen == nil or w.hektarEigen <= 2.6 or w.hektarEigen >= 3.4, "keine Landzahl knapp ueber dem Starthof")
    end
end

-- ------------------------------------------------------------------ Liste "Heute": das Startpaket nennt seine Zahlen und mahnt nicht zu frueh
do
    local function zeile() for _, r in ipairs(B.heuteZeilen(1)) do if r.key == "bank:startpaket" then return r end end end
    local altStand, altWort, altFrist, altRest = D.kritStand, D.wortSeite, D.frist, B.HEUTE_ENDSPURT
    setup(); T.ok(waehle("klein"), "Paket fuer die Heute-Zeile")
    D.kritStand = function() return 30, 220 end
    D.wortSeite = function() return "hw_bank_gr_w_gefahr" end
    D.frist = function() return darl().aktiv + 15 end
    local r = zeile()
    T.eq(r.block, "lang", "Rueckstand, aber noch 15 Monate: keine Nachfrage vor jedem Schlafen")
    T.eq(r.text, "hw_bank_heute_sp_rueck", "trotzdem: ihr liegt zurueck"); T.eq(r.folge, "hw_bank_heute_sp_folge", "mit Folge")
    T.ok(#r.zeilen >= 1 and r.zeilen[1][1]:find("^hw_bank_gr_k_") ~= nil and r.zeilen[1][2].key == "hw_bank_gr_von", "Ziel mit Zahlen im Blatt")
    D.frist = function() return darl().aktiv + B.HEUTE_ENDSPURT end
    T.eq(zeile().block, "muss", "im Rueckstand und Endspurt: Muss sein")
    D.wortSeite = function() return "hw_bank_gr_w_gut" end
    r = zeile()
    T.eq(r.block, "lang", "im Plan: nie Muss"); T.eq(r.folge, nil, "keine Drohung"); T.eq(r.text, "hw_bank_heute_sp", "naechster Stichtag")
    D.kritStand, D.wortSeite, D.frist = altStand, altWort, altFrist
end
