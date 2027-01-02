-- Abbruch in jedem Zustand, Speichern und Laden, fehlende Teile, Hof geloescht
reloadMod{ dedicated = true }
local JP = JStub.setup()
local J = JStub

-- Laden nach jedem Zustand
local function neuladen()
    local vorher = HW.codec.encode(JP.s)
    Stub.save()
    JP = JStub.setup({ keepFiles = true })
    J = JStub
    local nachher = JP.s.farms[1]
    local alt = HW.codec.decode(vorher).farms[1]
    T.eq(nachher.reihe and nachher.reihe.zustand, alt.reihe and alt.reihe.zustand, "Zustand nach dem Laden")
    T.eq(nachher.reihe and nachher.reihe.bezahlt, alt.reihe and alt.reihe.bezahlt, "bezahlt nach dem Laden")
    T.eq(#nachher.fertig, #alt.fertig, "fertig nach dem Laden")
    return nachher
end

local st = JP.hof(1)
g_farmManager:getFarmById(1).money = 500000
st = neuladen()
T.ok(st.angebot ~= nil, "Angebot bleibt")
T.ok(J.knopf("angebot:scheune:1", "ja"), "angenommen")
st = neuladen()
T.ok(J.karte("wahl:reihe:1") ~= nil, "Wahl nach dem Laden")
T.ok(J.knopf("wahl:reihe:1", "wahl"), "gewaehlt")
st = neuladen()
T.eq(#HW.brett.fremd.jahr.liste(1), 2, "Zettel wieder gemeldet")
T.ok(J.knopf("etappe:reihe", "zahlen"), "bezahlt")
st = neuladen()
J.liefereAlles(1)
st = neuladen()
J.monat(1)
st = neuladen()
T.eq(st.reihe.etappe, 2, "Etappe 2")

local function abbruch(zustand)
    local v = JP.hof(1).reihe
    T.eq(v.zustand, zustand, "Abbruch im Zustand " .. zustand)
    local vorher, bezahlt = J.geld(), v.bezahlt
    local k = JP.karten(1)
    local confirm
    for _, e in ipairs(k) do
        for _, b in ipairs(e.buttons) do if b.id == "nein" then confirm, J.neinKey = b.confirm, e.key end end
    end
    T.ok(confirm ~= nil, zustand .. ": Rueckfrage")
    if bezahlt > 0 then T.ok(string.find(confirm, "$" .. bezahlt / 2, 1, true) ~= nil, "Betrag genannt: " .. confirm) end
    T.ok(J.knopf(J.neinKey, "nein"), zustand .. ": abgebrochen")
    T.eq(J.geld(), vorher + bezahlt / 2, zustand .. ": Haelfte zurueck")
    T.eq(JP.hof(1).reihe, nil, "Platz frei")
    T.ok(JP.hof(1).gesperrt[v.id] == HW.month() + 48, "gesperrt")
    T.ok(JP.hof(1).naechstesAb >= HW.month() + 2, "Takt nach Abbruch")
    T.eq(#HW.brett.fremd.jahr.liste(1), 0, "keine Zettel mehr")
end

local function bis(zustand)
    local h = JP.hof(1)
    h.reihe, h.gesperrt = nil, {}
    h.angebot = { paar = { "scheune:1" }, seit = HW.month() }
    T.ok(J.knopf("angebot:scheune:1", "ja"), "ja")
    if zustand == "wahl" then return end
    T.ok(J.knopf("wahl:reihe:1", "wahl"), "wahl")
    if zustand == "etappe" then T.ok(J.knopf("etappe:reihe", "zahlen"), "zahlen") return end
    for _ = 1, 3 do
        local v = h.reihe
        if v.zustand == "warten" then J.monat(1) end
        if not v.rechnung.ok then T.ok(J.knopf("etappe:reihe", "zahlen"), "zahlen") end
        J.liefereAlles(1)
        if zustand == "warten" and v.zustand == "warten" then return end
    end
    if zustand == "uebergabe" and h.reihe.zustand == "warten" then J.monat(1) end
end

abbruch("etappe")
for _, z in ipairs({ "wahl", "etappe", "warten", "uebergabe" }) do
    bis(z)
    st = neuladen()
    abbruch(z)
end

-- Neustart waehrend einer Kauf-Lieferung: Kaufpreis zurueck
st = JP.hof(1)
st.angebot = { paar = { "nachbar:1" }, seit = HW.month() }
T.ok(J.knopf("angebot:nachbar:1", "ja"), "nachbar")
T.ok(J.knopf("wahl:reihe:1", "wahl"), "wahl")
st.reihe.zustand, st.reihe.geschafft = "uebergabe", 0
J.spaeter = true
g_farmManager:getFarmById(1).money = 300000
T.ok(J.knopf("uebergabe:reihe", "abholen"), "bestellt")
T.eq(J.geld(), 200000, "gebucht")
st = neuladen()
T.eq(J.geld(), 100000 + 100000, "nach dem Laden erstattet (Attrappe startet mit 100.000)")
T.eq(st.erstatten, nil, "nur einmal")
T.eq(st.reihe.liefert, nil, "wieder abholbar")

-- Auftragsketten fehlt: nichts angeboten, Laufendes wartet, kein Fehler
g_currentMission.hofMaschine = nil
local ok, text = J.knopf("uebergabe:reihe", "abholen")
T.ok(not ok and text == "!hw_jp_ui_missing", "ohne Auftragsketten")
JP.hof(1).reihe, JP.hof(1).naechstesAb, JP.hof(1).gesperrt, JP.hof(1).angebot = nil, nil, {}, nil
J.monat(3)
T.eq(JP.hof(1).angebot, nil, "kein Angebot ohne hofMaschine")
-- Dorfbrett ohne BR.fremd
J.einbauen()
HW.brett.fremd = nil
J.monat(1)
T.eq(JP.hof(1).angebot, nil, "kein Angebot ohne BR.fremd")
HW.brett = nil
J.monat(1)
T.eq(JP.hof(1).angebot, nil, "kein Angebot ohne Dorfbrett")
T.ok(not T.logHas("Jahresprogramm "), "keine Warnungen")

-- Angebot: Bedingungen einzeln
J.einbauen()
J.takt()
local h = JP.hof(1)
local function frisch()
    h.angebot, h.paare, h.paareAb, h.naechstesAb, h.start, h.anwesend = nil, 0, nil, nil, HW.month() - 6, HW.month()
    J.fund, J.umsatz = nil, 300000
end
local function angebot() JP.angebotPruefen(1) return h.angebot ~= nil end
frisch(); T.ok(angebot(), "alles passt")
frisch(); h.start = HW.month() - 5; T.ok(not angebot(), "Hof zu jung")
-- ein Hof, der beim Einspielen schon laenger laeuft, bekommt sein erstes Angebot sofort; ein neuer wartet
frisch(); h.start, h.erstesWar, J.umsatz = nil, nil, 50000; JP.tick(); T.eq(h.start, HW.month(), "neuer Hof beginnt heute"); T.eq(h.angebot, nil, "kein Angebot")
frisch(); h.start, h.erstesWar = nil, nil; JP.tick(); T.ok(h.angebot ~= nil, "bestehender Hof: Angebot sofort")
frisch(); J.umsatz = 119999; T.ok(not angebot(), "Umsatz zu klein")
frisch(); h.anwesend = HW.month() - 3; T.ok(not angebot(), "lange niemand da")
frisch(); h.naechstesAb = HW.month() + 1; T.ok(not angebot(), "Takt")
frisch(); J.fund = 5; T.ok(not angebot(), "grosser Fund vor 5 Monaten")
frisch(); J.fund = 6; T.ok(angebot(), "nach 6 Monaten")
frisch(); h.paare, h.paareAb = 2, HW.month() - 11; T.ok(not angebot(), "hoechstens zwei Paare im Jahr")
frisch(); angebot(); h.angebot.seit = HW.month() - 3; h.naechstesAb = HW.month() + 1
JP.angebotPruefen(1); T.eq(h.angebot, nil, "nach 3 Monaten abgehaengt")
frisch(); angebot(); HW.settings.isOnAlt = HW.settings.isOn
HW.settings.isOn = function(b) if b == "J2" then return false end return HW.settings.isOnAlt(b) end
JP.angebotPruefen(1); T.eq(h.angebot, nil, "J2 aus: keine neuen Angebote")
HW.settings.isOn = HW.settings.isOnAlt

-- spaeter: groesserer Rahmen, groessere Mengen
h.start = HW.month() - 48
J.umsatz = 2000000
local n, e, g = JP.zahlen(1, JP.def("scheune", 1))
T.eq(n, 600000, "Obergrenze spaet"); T.eq(e, 150000, "Viertel Eigenanteil"); T.eq(g, 2.2, "Mengenfaktor begrenzt")
h.start = HW.month()
n, e = JP.zahlen(1, JP.def("scheune", 1))
T.eq(n, 450000, "vorher 450.000"); T.eq(e, 90000, "20 Prozent")
local r = JP.rechnungen(JP.def("scheune", 1), 30100)
T.eq(r[1] + r[2] + r[3], 30100, "Rechnungen gehen auf")

-- keine Maschine: nicht angenommen
frisch(); angebot()
h.angebot, h.gesperrt = { paar = { "scheune:1" }, seit = HW.month() }, {}
J.liste = {}
ok, text = J.knopf("angebot:scheune:1", "ja")
T.ok(not ok and text == "!hw_jp_ui_keine", "keine passende Maschine")
T.ok(h.reihe == nil and h.angebot ~= nil, "Angebot bleibt")

-- Hof geloescht
HW.each("onFarmDeleted", 1)
T.eq(JP.s.farms[1], nil, "alles weg")
