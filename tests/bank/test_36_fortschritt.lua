-- Bank: Startpaket finden, Weg zur naechsten Stufe, fuenf Woerter der Wunschmaschine, Halbzeit-Belohnung und das
-- Jahresziel.
local XML = "data/vehicles/test/traktor.xml"
local B, A, Q, st, f1, conn

local function setup()
    reloadMod({})
    Stub.start()
    B, A, Q, f1 = HWBank, HWBank.akte, HWBankBonitaet, Bank.farm(1)
    HW.settings.setOn("B4", false)
    Bank.ohneEinfuehrung()
    st = B.hof(1)
    f1.money = 100000
    conn = Stub.newConnection(1, false)
end

local function meldungen(c, key)
    local n = 0
    for _, p in ipairs(c.sent) do
        if p.className == "HWNoticeEvent" and p.event.textKey == key then n = n + 1 end
    end
    return n
end
local function briefe(key)
    local n = 0
    for _, b in ipairs(st.post or {}) do
        if b.text.key == key then n = n + 1 end
    end
    return n
end
local function abschnitt(key)
    for _, s in ipairs(HW.menu.collect(1)) do
        if s.key == key then return s end
    end
    return nil
end
local function eintraege(tab)
    HW.menu.apply(1, HW.menu.encode(1))
    return HW.menu.entries(1, tab, false)
end
local function eintrag(tab, anfang)
    for _, e in ipairs(eintraege(tab)) do
        if string.sub(e.titel, 1, #anfang) == anfang then return e end
    end
    return nil
end
local function lesbar(zeilen, wo)
    local alles = {}
    for _, r in ipairs(zeilen) do
        for _, x in ipairs(HW.menu.rowTexts(r, HW.month())) do
            local t = tostring(x.c1) .. " | " .. tostring(x.c2)
            T.ok(string.find(t, "hw_[%a_]+") == nil and string.find(t, "%%[sd]") == nil, wo .. " lesbar: " .. t)
            alles[#alles + 1] = t
        end
    end
    return table.concat(alles, "\n")
end

-- ------------------------------------------------------------------ 1 Startpaket finden
loadFileFn(MOD_ROOT .. "tests/bank/gruender_attrappe.lua")
Gr.setup()
st, conn = HWBank.hof(1), Stub.newConnection(1, false)
local s = abschnitt("bank:startpaket")
T.ok(s ~= nil and s.gruppe == "hw_bank_gr_titel" and #s.rows > 3, "Wahl als eigene Gruppe")
T.eq(abschnitt("bank:gruender"), nil, "kein zweiter Abschnitt, solange gewaehlt wird")
local liste = eintraege("bank")
T.ok(liste[1].kopf and liste[1].titel == "Startpaket" and liste[2].titel == "Startpaket", "ganz oben mit Ueberschrift")
local hin = eintrag("uebersicht", "Startpaket: noch")
T.ok(hin ~= nil and string.find(hin.titel, "wählbar", 1, true) ~= nil, "Eintrag in der Uebersicht")
T.ok(hin ~= nil and string.find(hin.text, "Bank und Verträge", 1, true) ~= nil, "mit dem Weg dorthin")
T.eq(eintraege("uebersicht")[2].titel, hin.titel, "steht oben")
T.ok(Gr.waehle("klein"), "klein gewaehlt")
T.eq(abschnitt("bank:startpaket"), nil, "gewaehlt: die Gruppe oben ist weg")
T.eq(eintrag("uebersicht", "Startpaket: noch"), nil, "der Hinweis auch")
T.ok(abschnitt("bank:gruender") ~= nil, "der Stand steht an seinem Platz")
Gr.setup()
conn = Stub.newConnection(1, false)
T.ok(HWBank.darlehen.normal(1, conn), "normal gestartet")
T.ok(abschnitt("bank:startpaket") == nil and eintrag("uebersicht", "Startpaket: noch") == nil, "abgelehnt: beides weg")
Gr.setup()
T.ok(abschnitt("bank:startpaket") ~= nil, "offen")
Gr.monate(8)
T.ok(abschnitt("bank:startpaket") == nil and eintrag("uebersicht", "Startpaket: noch") == nil, "abgelaufen: beides weg")

-- ------------------------------------------------------------------ 3 Halbzeit-Belohnung
Gr.setup()
st, B = HWBank.hof(1), HWBank
T.ok(Gr.waehle("klein"), "klein")
Gr.maschine(30000, "m")           -- 30.000 von 50.000 nach halber Zeit: auf Kurs
Gr.monate(3)
T.eq(st.gruend.d.zweit, 1, "auf Kurs zur Halbzeit: ein zweites kleines Geraet erlaubt")
T.ok(Gr.brief("hw_bank_gr_post_zweit") ~= nil, "Brief dazu")
T.ok(B.darlehen.zweitesKlein(st), "gilt")
Gr.sauber("Halbzeit")
Gr.monate(1)
local n = 0
for _, z in ipairs(st.post) do
    if z.text.key == "hw_bank_gr_post_zweit" then n = n + 1 end
end
T.eq(n, 1, "nur einmal")
B.darlehen.zweitesGenutzt(st)
T.ok(not B.darlehen.zweitesKlein(st), "genutzt: vorbei")
Gr.setup()
st, B = HWBank.hof(1), HWBank
T.ok(Gr.waehle("klein"), "klein")
Gr.monate(3)
T.eq(st.gruend.d.zweit, nil, "nicht auf Kurs: nichts")

-- Mahnung oder Rueckstand: kein Lob zur Halbzeit
for _, fall in ipairs({ "mahnung", "rueckstand" }) do
    Gr.setup()
    st, B = HWBank.hof(1), HWBank
    T.ok(Gr.waehle("klein"), "klein")
    Gr.maschine(30000, "m")
    Gr.monate(2)
    if fall == "mahnung" then
        st.mahn.stufe = 1
    else
        B.darlehen.neuerVertrag(st, 0, "T", 5000, 400, 0, 24, 0).rueck = 920
    end
    Gr.monate(1)
    T.ok(st.gruend.d.zweit == nil and Gr.brief("hw_bank_gr_post_zweit") == nil, fall .. ": keine Belohnung")
end
-- zur Belohnung kommt nicht der Brief "nur noch ein kleines Geraet"
Gr.setup()
st, B = HWBank.hof(1), HWBank
T.ok(Gr.waehle("klein"), "klein")
Gr.maschine(30000, "m")
Gr.monate(2)
st.bon.zutrauen, st.bon.zutrauenAlt = -1, 50000
Gr.monate(1)
T.eq(st.gruend.d.zweit, 1, "Belohnung")
T.eq(st.bon.zutrauenAlt, 0, "das kleine Geraet gilt als schon genannt")
T.eq(Gr.brief("hw_bank_post_sprosse_klein"), nil, "kein zweiter Brief")

-- die Pruefung selbst: nur das zweite, nur als kleines Geschaeft mit dessen Regeln
setup()
local p = A.p()
local function pruefe(o)
    local a = { preis = 30000, pct = 50, monate = 36, gebraucht = false, wertNeu = 25500, stufe = 2, n = 55, basisZins = 3.5,
        H = 0, vertraege = {}, maschinen = 1, R = 0, dispo = 0, umsatz = 60000, anzahlungen = { 0, 10, 20, 30, 40, 50 },
        laufzeiten = { 12, 24, 36, 48 }, z1 = 0, z2 = 0, auswegZahl = 0 }
    for k, v in pairs(o or {}) do a[k] = v end
    return Q.pruefe(a, p)
end
T.eq(pruefe().gruende[1], "eins", "ohne Belohnung: nur eine Maschine")
local r = pruefe({ zweites = true })
T.ok(r.art == "zusage" and r.ausweg and r.zweites, "mit Belohnung: kleines Geschaeft")
T.eq(pruefe({ zweites = true, maschinen = 2 }).gruende[1], "eins", "kein drittes")
r = pruefe({ zweites = true, pct = 20 })
T.ok(r.art == "gegen" and r.ausweg and r.pct == 50, "weniger angezahlt: Gegenangebot mit der Haelfte")
T.ok(pruefe({ zweites = true, preis = 90000, wertNeu = 76500 }).art == "nein", "zu teuer fuer das kleine Geschaeft")
T.ok(pruefe({ zweites = true, auswegZahl = p.auswegJahr }).art == "nein", "der Deckel je Jahr gilt weiter")
T.ok(pruefe({ zweites = true, sperre = true }).art == "nein", "Rueckstand sperrt weiter")

-- ------------------------------------------------------------------ 2 Weg zur naechsten Stufe
local function kunde(u, stufe, alter)
    local k = Bank.kunde(1, u, stufe, alter)
    A.rechne(1, st, Bank.mgr(), HW.month(), false)
    return k
end
local function weg(b)
    local t = {}
    for _, z in ipairs(b.weg or {}) do t[z.k] = z end
    return t
end
setup()
local b = kunde(1000, 1, 3)
T.ok(#b.weg >= 1 and #b.weg <= 4, "hoechstens vier Zeilen")
T.ok(weg(b).einnahmen ~= nil and weg(b).einnahmen.w == "hw_bank_weg_anfang", "12.000 von 60.000: am Anfang")
T.eq(weg(b).zeit.w.key, "hw_bank_weg_monate", "Zeit in Monaten"); T.eq(weg(b).zeit.w[1], 3, "noch drei")
T.ok(string.find(lesbar(A.zeilenWeg(st), "Weg"), "noch 3 gespielte Monate", 1, true) ~= nil, "nur gespielte Monate")
T.eq(Bank.zeile(A.zeilenWeg(st), "hw_bank_weg_bald"), nil, "noch nicht alles geschafft")
st.bon.weg = { { k = "zeit", ok = true, w = "hw_bank_weg_geschafft" } }
T.ok(string.find(lesbar(A.zeilenWeg(st), "Weg"), "in Kürze hoch", 1, true) ~= nil, "alles geschafft: Hinweis")
b = kunde(6000, 2, 12)
T.eq(weg(b).zeit.w, "hw_bank_weg_geschafft", "Zeit reicht")
T.eq(weg(b).einnahmen.w, "hw_bank_weg_halb", "72.000 von 150.000")
b = kunde(40000, 3, 30)
T.eq(weg(b).finanzierung.w, "hw_bank_weg_geschafft", "Finanzierung schon abbezahlt")
b.beendet, b.gutschrift = {}, 20
A.rechne(1, st, Bank.mgr(), HW.month(), false)
b.stufe = 3
A.rechne(1, st, Bank.mgr(), HW.month(), false)
T.eq(weg(b).finanzierung.w, "hw_bank_weg_anfang", "vor der besten Stufe: die Finanzierung")
T.ok(#b.weg <= 4, "hoechstens vier")
local zeilen = B.zeilenEinstufung(1)
local text = lesbar(zeilen, "Einstufung")
T.ok(string.find(text, "Bis zur nächsten Stufe", 1, true) ~= nil, "Abschnitt da")
T.ok(string.find(text, "ganz abbezahlt habt", 1, true) ~= nil, "Satz zur besten Stufe")
b.beendet = { { betrag = 50000, raten = 24, monat = HW.month() } }
T.ok(string.find(lesbar(B.zeilenEinstufung(1), "Einstufung"), "ganz abbezahlt habt", 1, true) == nil, "nur solange sie fehlt")
-- die Anzeige stimmt mit der Berechnung: sind alle Zeilen geschafft, gibt Q.noteRoh die naechste Stufe
for _, fall in ipairs({ { 2000, 1, 3 }, { 6000, 2, 12 }, { 14000, 2, 12 }, { 40000, 3, 30 }, { 14000, 3, 14 } }) do
    b = Bank.kunde(1, fall[1], fall[2], fall[3])
    A.rechne(1, st, Bank.mgr(), HW.month(), false)
    local alle = true
    for _, z in ipairs(b.weg or {}) do alle = alle and z.ok == true end
    local l, pp = A.lage(1, st, Bank.mgr(), HW.month())
    local roh = Q.noteRoh(b.n, b.alter, #b.beendet, pp, { umsatz = l.umsatz, stufe = b.stufe, kontoMinus = 0 })
    T.eq(alle, roh > b.stufe, "Zeilen und Berechnung einig: " .. fall[1] .. "/" .. fall[2])
end
b = kunde(60000, 4, 40)
T.eq(b.weg, nil, "beste Stufe: kein Abschnitt")
b = kunde(14000, 3, 30)
for _ = 1, 8 do b.konto[HW.month() - _] = 1 end
A.rechne(1, st, Bank.mgr(), HW.month(), false)
b.stufe = 2
A.rechne(1, st, Bank.mgr(), HW.month(), false)
T.ok(weg(b).konto ~= nil and not weg(b).konto.ok, "Minus zaehlt fuer die naechste Stufe")

-- ------------------------------------------------------------------ 2 Wunschmaschine: fuenf Woerter
setup()
local W = B.wunsch
g_storeManager.items[XML] = { xmlFilename = XML, price = 100000, name = "Testtraktor", species = "vehicle" }
Bank.kunde(1, 40000, 3)
local preisMax = 0
B.finanz.entscheide = function(farmId, x, fzg, pct, monate)
    local ok = fzg.preis <= preisMax
    return { art = ok and "zusage" or "nein", pct = pct, monate = monate, anzahlung = 0, rate = 1500, gebuehr = 0,
        gruende = ok and {} or { "einnahmen" } }, st.bon, 0
end
local function stand(max)
    preisMax = max
    return (W.lage(1, st, { xml = XML, preis = 100000, wert = 85000 }))
end
T.eq(stand(0), "anfang", "am Anfang"); T.eq(stand(30000), "weg", "auf dem Weg"); T.eq(stand(50000), "halb", "auf halbem Weg")
T.eq(stand(70000), "nah", "bald in Reichweite"); f1.money = 500000; T.eq(stand(100000), "geht", "jetzt machbar")

preisMax = 0
T.ok(HW.net.runAction("bank", "wunsch_setzen", { xml = XML, cfg = {} }, 1, false, conn), "gemerkt")
local function monat(max)
    preisMax = max
    Stub.nextMonth(1)
end
monat(30000)
T.eq(meldungen(conn, "hw_bank_wunsch_msg_weiter"), 1, "ein Wort weiter: kurze Meldung")
monat(50000)
T.eq(meldungen(conn, "hw_bank_wunsch_msg_weiter"), 1, "nicht oefter als alle zwei Monate")
monat(50000)
T.eq(meldungen(conn, "hw_bank_wunsch_msg_weiter"), 2, "dann kommt sie nach")
monat(30000); monat(50000)
T.eq(meldungen(conn, "hw_bank_wunsch_msg_weiter"), 2, "rueckwaerts und wieder dahin: nichts")
local key, args = Bank.letzte(conn)
for _, x in ipairs(conn.sent) do
    if x.className == "HWNoticeEvent" and x.event.textKey == "hw_bank_wunsch_msg_weiter" then
        local t = HW.net.formatNotice(x.event.textKey, HW.codec.decode(x.event.argText))
        T.ok(string.find(t, "Weg", 1, true) ~= nil and string.find(t, "hw_", 1, true) == nil, t)
    end
end
lesbar(W.zeilen(1), "Wunsch")
-- alte gespeicherte Werte
local h = createXMLFile("t", "w.xml", "hw")
setXMLString(h, "hw.k#wunsch", HW.codec.encode({ xml = XML, name = "T", preis = 1, stand = "weit", gemeldet = true }))
local alt = {}
W.load(h, "hw.k", alt)
T.eq(alt.wunsch.stand, "anfang", "weit -> am Anfang"); T.eq(alt.wunsch.told, 5, "schon gemeldet bleibt gemerkt")
setXMLString(h, "hw.k#wunsch", HW.codec.encode({ xml = XML, name = "T", preis = 1, stand = "nah", nahGemeldet = true }))
W.load(h, "hw.k", alt)
T.ok(alt.wunsch.stand == "nah" and alt.wunsch.told == 4, "nah bleibt")

-- ------------------------------------------------------------------ 4 Jahresziel
local Z
local function ziel(stufe, umsatz)
    setup()
    Z = B.ziel
    Bank.kunde(1, umsatz or 20000, stufe or 3, 30)
    f1.money = 100000
end
local function anbieten()
    st.bon.jahr = nil
    B.post.jahr(1, st, Bank.mgr(), HW.month())
end
local function hat(id)
    for _, x in ipairs(st.ziel.ids or {}) do
        if x == id then return true end
    end
    return false
end
local function waehle(id, c)
    return HW.net.runAction("bank", "ziel_waehlen", { ab = st.ziel.ab, ziel = id }, 1, false, c or conn)
end

ziel(2, 10000)
anbieten()
T.eq(st.ziel, nil, "unter 'gut' kein Jahresziel")
T.eq(abschnitt("bank:ziel"), nil, "und kein Eintrag")

ziel()
anbieten()
T.ok(st.ziel ~= nil and #st.ziel.ids >= 2 and #st.ziel.ids <= 3, "bis zu drei Vorschlaege")
T.eq(briefe("hw_bank_post_ziel_frage"), 1, "Brief")
local sec = abschnitt("bank:ziel")
T.ok(sec ~= nil and sec.reiter == "bank", "eigener Eintrag")
lesbar(sec.rows, "Vorschlaege")
local e = eintrag("bank", "Jahresziel")
T.ok(e ~= nil and #e.actions == 1, "ein Knopf zum Waehlen")
T.eq(#e.actions[1].action.wahl[1].werte, #st.ziel.ids, "mit Auswahl")
local erste = st.ziel.ids
local recht = HW.net.hasPermission
HW.net.hasPermission = function(c, farmId, name) return name ~= "TRANSFER_MONEY" end
T.ok(not waehle(st.ziel.ids[1]), "ohne Recht nicht")
HW.net.hasPermission = recht
T.ok(not waehle("gibtsnicht"), "nur Vorgeschlagenes")

-- das Jahr ohne Minus: geschafft, Gutschrift, Brief
st.ziel.ids = { "ohneminus", "mehr" }
T.ok(waehle("ohneminus"), "gewaehlt")
T.ok(not waehle("mehr"), "nur einmal")
lesbar(Z.zeilen(1), "laufend")
T.eq(Z.zeilen(1)[2].w, "hw_bank_ziel_w_gut", "Stand in Worten")
st.fz = { { id = 1, rest = 120000, zins100 = 400, rate = 3000, gr = 0, plan = 0 }, { id = 2, rest = 120000, zins100 = 400, gr = 1 } }
local start = st.ziel.ab
for m = start + 1, start + 12 do Z.monat(1, st, m) end
T.eq(briefe("hw_bank_post_ziel_ja"), 1, "Glueckwunsch")
T.ok(st.ziel.ids == nil and st.ziel.bonus ~= nil and st.ziel.bonus.satz100 == 25, "Belohnung laeuft")
T.eq(Z.gutschrift(1, st, 0.25), 25, "0,25 Punkte auf 120.000, ohne Startpaket")
st.fz[1].zins100 = 60
T.eq(Z.gutschrift(1, st, 0.25), 10, "nie unter die Untergrenze")
st.fz[1].zins100 = 400
local vorher = f1.money
for m = start + 13, start + 24 do Z.monat(1, st, m) end
T.eq(f1.money - vorher, 12 * 25, "zwoelf Gutschriften")
T.eq(st.ziel.bonus, nil, "dann ist Schluss")
lesbar(Z.zeilen(1), "danach")

-- verfehlt: nur ein Brief
ziel()
anbieten()
st.ziel.ids = { "ohneminus" }
T.ok(waehle("ohneminus"), "gewaehlt")
f1.money = -500
Z.monat(1, st, st.ziel.ab + 1)
f1.money = 100000
T.eq(Z.zeilen(1)[2].w, "hw_bank_ziel_w_vorbei", "nicht mehr zu schaffen")
vorher = f1.money
for m = st.ziel.ab + 2, st.ziel.ab + 12 do Z.monat(1, st, m) end
T.ok(briefe("hw_bank_post_ziel_nein") == 1 and st.ziel.bonus == nil and f1.money == vorher, "nichts Schlimmes, nur ein Brief")

-- Geld eines anderen Hofs ausgegeben, Konto immer im Plus: kein Minus
ziel()
anbieten()
st.ziel.ids = { "ohneminus" }
T.ok(waehle("ohneminus"), "gewaehlt")
f1.money = 250000
Z.erhalten(1, 150000)
f1.money = 90000
Z.monat(1, st, st.ziel.ab + 1)
T.ok(not st.ziel.minus, "Ueberweisung ausgegeben ist kein Minus")
f1.money = 4000                       -- vorher bei -1.000, ein anderer Hof hilft aus
Z.erhalten(1, 5000)
T.eq(st.ziel.minus, true, "aus dem Minus geholfen zaehlt nicht")

-- Festgeld nur am Stichtag zaehlt nicht, geliehenes auch nicht
ziel()
anbieten()
st.ziel.ids, st.ziel.betrag = { "ruecklage" }, 25000
T.ok(waehle("ruecklage"), "gewaehlt")
for m = st.ziel.ab + 1, st.ziel.ab + 11 do Z.monat(1, st, m) end
st.festgeld = { { id = 1, betrag = 25000, laufzeit = 12, start = 0, ende = 999, satz100 = 100 } }
Z.monat(1, st, st.ziel.ab + 12)
T.eq(briefe("hw_bank_post_ziel_nein"), 1, "erst am Ende angelegt: nicht geschafft")
ziel()
anbieten()
st.ziel.ids, st.ziel.betrag = { "ruecklage" }, 25000
waehle("ruecklage")
st.festgeld = { { id = 1, betrag = 25000, laufzeit = 12, start = 0, ende = 999, satz100 = 100 } }
for m = st.ziel.ab + 1, st.ziel.ab + 12 do Z.monat(1, st, m) end
T.eq(briefe("hw_bank_post_ziel_ja"), 1, "das ganze Jahr gehalten: geschafft")

-- Schulden senken: erst kurz vor Schluss zahlt nicht, Ueberweisung anderer Hoefe zaehlt nicht
local function schulden(verlauf, fremd)
    ziel()
    st.fz = { { id = 1, rest = 100000, zins100 = 400, rate = 3000, gr = 0, plan = 0 } }
    anbieten()
    st.ziel.ids = { "schulden" }
    T.ok(waehle("schulden"), "gewaehlt")
    for i = 1, 12 do
        st.fz[1].rest = verlauf(i)
        if i == 3 and fremd then Z.erhalten(1, fremd) end
        Z.monat(1, st, st.ziel.ab + i)
    end
    return briefe("hw_bank_post_ziel_ja")
end
T.eq(schulden(function(i) return i < 12 and 100000 or 50000 end), 0, "nur am Schluss gesenkt")
T.eq(st.ziel.grenze < 60000 and st.ziel.grenze > 55000, true, "unter dem, was die Raten allein ergeben")
local function nurRaten(i)
    local rest = 100000
    for _ = 1, i do rest = rest - (3000 - rest * 4 / 1200) end
    return math.floor(rest)
end
T.eq(schulden(nurRaten), 0, "nur die Raten: nicht geschafft")
T.eq(schulden(function() return 70000 end), 0, "zu wenig gesenkt")
T.eq(schulden(function() return 50000 end), 1, "frueh gesenkt")
T.eq(schulden(function() return 50000 end, 50000), 0, "mit Geld eines anderen Hofs: zaehlt nicht")

-- erst spaet abbezahlt: nicht "schon erreicht", solange der Schnitt nicht passt
ziel()
st.fz = { { id = 1, rest = 100000, zins100 = 400, rate = 3000, gr = 0, plan = 0 } }
anbieten()
st.ziel.ids = { "schulden" }
T.ok(waehle("schulden"), "gewaehlt")
for i = 1, 10 do
    Stub.nextMonth(1)
    st.fz[1].rest = 100000
    st.ziel.reihe[st.ziel.ab + i] = 100000
end
st.fz[1].rest = 0
T.eq(Z.stand(1, st, st.ziel), "hw_bank_ziel_w_offen", "Schnitt noch zu hoch")
for i = 7, 10 do st.ziel.reihe[st.ziel.ab + i] = 40000 end
T.eq(Z.stand(1, st, st.ziel), "hw_bank_ziel_w_erreicht", "bleibt es so, ist es geschafft")

-- mehr einnehmen: Vergleich mit dem Vorjahr
local function mehr(je)
    ziel()
    anbieten()
    st.ziel.ids = { "mehr" }
    waehle("mehr")
    local ab = st.ziel.ab
    for i = 1, 12 do
        st.einnahmen[ab + i - 1] = je
        Z.monat(1, st, ab + i)
    end
    return briefe("hw_bank_post_ziel_ja")
end
T.eq(mehr(25000), 1, "mehr als im Vorjahr"); T.eq(mehr(15000), 0, "weniger: nicht")

-- nicht gewaehlt: verfaellt; spaeter waehlen geht nicht
ziel()
anbieten()
for m = st.ziel.ab + 1, st.ziel.ab + 3 do Z.monat(1, st, m) end
T.eq(st.ziel.ids, nil, "nach drei Monaten weg")
T.eq(#Z.zeilen(1), 0, "kein Eintrag mehr")

-- jedes Jahr andere Vorschlaege, Ueberweisung, Speichern und Laden, alter Stand
ziel()
st.fz = { { id = 1, rest = 100000, zins100 = 400, rate = 3000, gr = 0, plan = 0 } }
HW.settings.setOn("B4", true)
st.bon.auftrag[HW.month() - 1] = 500
anbieten()
local a = table.concat(st.ziel.ids, ",")
st.ziel.ids = nil
for _ = 1, 12 do Stub.nextMonth(1) end
T.ok(st.ziel ~= nil, "Monatslauf mit Jahresziel laeuft")
st.bon.stufe, st.ziel.ids = 3, nil
st.bon.auftrag[HW.month() - 1] = 500
anbieten()
T.ok(st.ziel.ids ~= nil and table.concat(st.ziel.ids, ",") ~= a, "im naechsten Jahr andere")
local wahl = st.ziel.ids[1]
waehle(wahl)
local x = createXMLFile("t", "z.xml", "hw")
B.onSave(x, "hw.bank")
B.onLoad(x, "hw.bank", B.SAVE_VERSION)
st = B.farms[1]
T.ok(st.ziel ~= nil and st.ziel.wahl == wahl and #st.ziel.ids >= 2, "Speichern und Laden")
local leer = {}
B.ziel.load(createXMLFile("t", "l.xml", "hw"), "hw.k", leer)
T.eq(leer.ziel, nil, "alter Spielstand: kein Ziel")
TransferMoneyEvent = { run = function(self) Bank.farm(1).money = Bank.farm(1).money + 7000 end }
B.ziel.register()
TransferMoneyEvent.run({ amount = 7000 }, conn)
T.eq(st.ziel.fremd, 7000, "Ueberweisung gemerkt")
