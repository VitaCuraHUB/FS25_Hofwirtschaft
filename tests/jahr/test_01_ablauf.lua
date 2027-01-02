-- Ein Geschenk-Vorhaben vom Angebot bis "Unsere Maschinen"
reloadMod{ dedicated = true }
local JP = JStub.setup()
local J = JStub
local st = JP.hof(1)
T.ok(J.bes ~= nil and J.besName == "jahr", "bei Besonderes angemeldet")
T.eq(J.bes.rang, 2, "Rang 2")
T.ok(HW.brett.fremd.jahr ~= nil, "beim Dorfbrett angemeldet")
T.ok(st.angebot ~= nil, "Angebot liegt")
T.eq(table.concat(st.angebot.paar, ","), "scheune:1,herdbuch:1", "das erste Paar ist fest")
local a = J.karte("angebot:scheune:1")
T.ok(a ~= nil and a.buttons[1].confirm ~= nil, "Karte mit Rueckfrage")
T.ok(J.karte("angebot:herdbuch:1") ~= nil, "zweite Karte")
T.eq(J.geld(), 500000, "Angebot kostet nichts")

local ok, text = J.knopf("angebot:scheune:1", "ja")
T.ok(ok, "angenommen: " .. tostring(text))
local v = st.reihe
T.eq(v.zustand, "wahl", "Wahl")
T.eq(v.n, 180000, "N = 60 Prozent vom Umsatz")
T.eq(v.e, 36000, "Eigenanteil 20 Prozent")
T.eq(J.wunsch.n, 180000, "Wunsch an Auftragsketten")
T.eq(J.wunsch.gespann, false, "gespann")
T.eq(#v.maschinen, 2, "Kandidaten gespeichert")
T.eq(st.angebot, nil, "Angebot weg")
T.eq(st.naechstesAb, HW.month() + JP.WERTE.takt, "Takt")
local w = J.karte("wahl:reihe:1")
T.ok(w ~= nil and w.image == "xml:m1.xml" and w.title == "Marke 1", "Wahlkarte mit Bild")

T.ok(J.knopf("wahl:reihe:2", "wahl"), "gewaehlt")
T.eq(v.zustand, "etappe", "Etappe 1")
T.eq(v.etappe, 1, "Nummer 1")
T.eq(v.rechnung.betrag, 10800, "erste Rechnung 30 Prozent")
T.eq(#v.wege, 2, "zwei Wege")
T.eq(v.wege[1].kid, "JF_a", "der Notnagel kommt zuletzt")
T.eq(#J.gestartet, 2, "BR.starten je Weg")
local z = J.gestartet[1].z
T.ok(z.fremd == "jahr" and z.an and z.sofort, "fremder Zettel, sofort angenommen")
T.eq(#HW.brett.fremd.jahr.liste(1), 2, "Anbieterliste")

-- Rechnung: ohne Geld kein Abzug
g_farmManager:getFarmById(1).money = 100
ok, text = J.knopf("etappe:reihe", "zahlen")
T.ok(not ok and text == "!hw_jp_ui_geld", "kein Geld")
T.eq(J.geld(), 100, "nichts gebucht")
g_farmManager:getFarmById(1).money = 500000
T.ok(J.knopf("etappe:reihe", "zahlen"), "bezahlt")
T.eq(J.geld(), 500000 - 10800, "Rechnung abgebucht")
T.eq(v.bezahlt, 10800, "gemerkt")
T.eq(v.zustand, "etappe", "Regel noch offen")
ok = J.knopf("etappe:reihe", "zahlen")
T.ok(not ok, "nicht zweimal")

-- Freude: waschen trifft das am staerksten beschaedigte Fahrzeug
local heil = Stub.vehicle(1, "x.xml", 1000)
local kaputt = Stub.vehicle(1, "y.xml", 1000)
heil:setDamageAmount(0.02)
kaputt:setDamageAmount(0.4)
local beide = HW.brett.fremd.jahr.liste(1)
local erster, zweiter = beide[1], beide[2]
zweiter.teile[1].stand = zweiter.teile[1].ziel
HW.brett.fremd.jahr.fertig(1, zweiter)
T.eq(v.zustand, "etappe", "ein Teil reicht nicht mehr")
erster.teile[1].stand = erster.teile[1].ziel
HW.brett.fremd.jahr.fertig(1, erster)
T.eq(v.zustand, "warten", "Etappe geschafft, weiter am Monatswechsel")
J.monat(1)
T.eq(v.etappe, 2, "Etappe 2 am naechsten Monatswechsel")
T.eq(kaputt:getDamageAmount(), 0, "repariert")
T.eq(heil:getDamageAmount(), 0.02, "das andere bleibt")
T.eq(v.freuden, 1, "eine Freude")
T.eq(v.geschafft, 1, "eine geschafft")

-- Etappe 2: erst die Lieferung, dann die Rechnung; Freude rabatt, ein Monat warten
J.liefereAlles(1)
T.eq(v.zustand, "etappe", "Rechnung fehlt noch")
T.ok(J.knopf("etappe:reihe", "zahlen"), "Rechnung 2")
T.eq(v.zustand, "warten", "warten")
T.eq(v.rabatt, 0.25, "Rabatt gemerkt")
T.ok(J.karte("warten:reihe").leise, "Wartekarte ist leise")
J.takt()
T.eq(v.zustand, "warten", "im selben Monat nichts")
J.monat(1)
T.eq(v.etappe, 3, "Etappe 3")
T.eq(v.rechnung.betrag, 10800, "Rest 14.400 ein Viertel kleiner")
T.ok(J.knopf("etappe:reihe", "zahlen"), "Rechnung 3")
J.liefereAlles(1)
J.monat(1)
T.eq(v.zustand, "uebergabe", "Uebergabe")
T.eq(v.bezahlt, 10800 * 3, "nur das wirklich Bezahlte")

-- Abholen
J.lieferErg, J.lieferGrund = false, "blocked"
ok, text = J.knopf("uebergabe:reihe", "abholen")
T.ok(not ok and text == "!hw_jp_ui_blocked", "kein Platz")
T.eq(st.reihe.zustand, "uebergabe", "bleibt")
J.lieferErg, J.spaeter = true, true
local vorher = J.geld()
T.ok(J.knopf("uebergabe:reihe", "abholen"), "unterwegs")
ok, text = J.knopf("uebergabe:reihe", "abholen")
T.ok(not ok and text == "!hw_jp_ui_busy", "nicht zweimal")
T.ok(not J.knopf("uebergabe:reihe", "nein"), "waehrend der Lieferung kein Abbruch")
T.eq(J.geliefert[1].o.deckel, 32400, "Verkaufsgrenze = bezahlt")
T.eq(J.geliefert[1].o.monate, 24, "24 Monate")
T.eq(J.geliefert[1].m.name, "Marke 2", "die gewaehlte")
J.fertig(true)
J.fertig(true)
T.eq(#st.fertig, 1, "ein Eintrag")
T.eq(st.reihe, nil, "Platz frei")
T.eq(J.geld(), vorher, "Geschenk kostet beim Abholen nichts")
T.ok(st.gesperrt.scheune == HW.month() + 48, "Sperre")
T.ok(g_currentMission.hofJahr.fundPause(1), "Fundpause")
T.ok(not g_currentMission.hofJahr.fundPause(2), "nur dieser Hof")

-- Taufe
T.ok(J.karte("maschinen") ~= nil, "Unsere Maschinen")
T.ok(J.knopf("maschinen", "name:1:  Dicke|Berta~# Äöü abcdefghijklmnopqrstuvwxyz "), "getauft")
T.eq(st.fertig[1].taufe, "DickeBerta Äöü abcdefghi", "gesaeubert, 24 Zeichen")
JP.aktion(1, "taufen", { 1, "Rosi" })
T.eq(st.fertig[1].taufe, "Rosi", "aenderbar")
J.monat(12)
T.ok(not g_currentMission.hofJahr.fundPause(1), "Fundpause vorbei")
