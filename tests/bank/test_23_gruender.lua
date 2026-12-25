-- Bank: Gruenderjahr mit eingeschaltetem Schalter bon_gruender (Vorgabe aus): Neue Welten starten mit 100.000 statt 500.000 Euro; ein neu gegruendeter Hof bekommt in seinen
-- ersten 12 aktiven Monaten (hoechstens 24 Spielmonate) eine grosszuegigere Fahrzeugfinanzierung mit 12 Monaten ohne
-- Tilgung - einmal je Spieler, nie beim Hofkredit. Hoefe aus aelteren Staenden bekommen nichts.
local B, F, V, A, G, f1, st, conn
loadFileFn(MOD_ROOT .. "tests/bank/kauf_attrappe.lua")

local function xmlFuer(preis)
    local x = "data/vehicles/test/g" .. preis .. ".xml"
    g_storeManager.items[x] = { xmlFilename = x, price = preis, name = "Geraet " .. preis, species = "vehicle" }
    return x
end

-- o: welt = "neu" | "alt" (Vorgabe neu), aus = Schalter aus, keepFiles, wer = Kennung des Spielers
local function setup(o)
    o = o or {}
    reloadMod{ keepFiles = o.keepFiles }
    g_currentMission.missionInfo.isValid = o.welt == "alt"
    for _, farm in ipairs(g_farmManager.farms) do farm.players = { { uniqueUserId = farm.farmId == 1 and (o.wer or "spieler-a") or "spieler-b" } } end
    if not o.keepFiles then VFS = {} end
    Stub.start()
    B, F, V, A, G, f1 = HWBank, HWBank.finanz, HWBank.verzug, HWBank.akte, HWBank.gruender, Bank.farm(1)
    HWBankBonitaet.zufall = function() return 0 end     -- keine Kulanz, Gegenangebot wird genannt
    HW.settings.setOn("B4", false)
    Bank.ohneEinfuehrung()
    if not o.aus then HW.settings.set("B6", "bon_gruender", 1) end
    st = B.hof(1)
    if not o.keepFiles then f1.money = 100000 end
    conn = Stub.newConnection(1, false)
    g_currentMission.vehicleSystem.vehicles = {}
end

local function fzg(preis, gebraucht)
    return { preis = preis, wert = math.floor(preis * 0.85), xml = xmlFuer(preis), gebraucht = gebraucht == true }
end
local function frage(preis, pct, monate, gebraucht) return F.entscheide(1, st, fzg(preis, gebraucht), pct, monate) end
local function kaufe(preis, pct, monate)
    return AktionMitKauf(1, "fz_antrag", { xml = xmlFuer(preis), anzahlung = pct, monate = monate, cfg = {} }, conn)
end
local function meldung(key)
    for i = #conn.sent, 1, -1 do
        local pk = conn.sent[i]
        if pk.className == "HWNoticeEvent" and pk.event.textKey == key then return HW.codec.decode(pk.event.argText) or {} end
    end
    return nil
end
local function auskunft(preis, pct, monate)
    conn.sent = {}
    F.auskunft(1, { xml = xmlFuer(preis), anzahlung = pct, monate = monate, cfg = {} }, conn)
    return meldung("fz_auskunft")
end
local function hinweis()
    for _, z in ipairs(B.zeilenKonto(1)) do
        if z.text == "hw_bank_gr_hinweis" or z.text == "hw_bank_gr_hinweis_1" then return z end
    end
    return nil
end
local function zeile(eintrag, text)
    for _, z in ipairs(eintrag.zeilen) do
        if z[1] == text then return z end
    end
    return nil
end
local function knopf(eintrag, name)
    for _, k in ipairs(eintrag.aktionen) do
        if k.name == name then return k end
    end
    return nil
end
local function rest() return G.rest(1, st) end

-- ------------------------------------------------------------------ Kette in Monat 0, Startgeld 100.000
setup()
T.ok(st.gruend ~= nil and st.gruend.ab == HW.month(), "neue Welt: der Hof ist Gruender")
T.eq(rest(), 12, "zwoelf Monate"); T.eq(hinweis().a, "3", "Hinweis: Paketwahl noch drei Monate")
local r = frage(45000, 20, 48); T.eq(r.art, "zusage", "Trecker 45.000 mit 20 %")
T.ok(kaufe(45000, 20, 48), "Trecker gekauft")
r = frage(25500, 20, 48); T.eq(r.art, "zusage", "Saemaschine 25.500"); T.ok(kaufe(25500, 20, 48), "Saemaschine gekauft")
r = frage(9500, 20, 36); T.eq(r.art, "zusage", "Grubber 9.500"); T.ok(kaufe(9500, 20, 36), "Grubber gekauft")
r = frage(60000, 20, 48, true); T.eq(r.art, "gegen", "gebrauchter Drescher 60.000: Gegenangebot"); T.eq(r.pct, 40, "mit 40 % Anzahlung")
r = frage(60000, 40, 48, true); T.eq(r.art, "zusage", "gebrauchter Drescher mit 40 % geht")
local veh = { configFileName = xmlFuer(60000), ownerFarmId = 1, uniqueId = "gebraucht1", getSellPrice = function() return 51000 end,
    getName = function() return "Drescher" end }
table.insert(g_currentMission.vehicleSystem.vehicles, veh)
F.vertragAnlegen(1, { a = r, fzg = fzg(60000, true), monate = 48, pause = 12, brauchte = 0, conn = conn }, { veh })
f1.money = f1.money - r.anzahlung - r.gebuehr
local summe = 0
for _, f in ipairs(st.fz) do summe = summe + f.rest; T.eq(f.pause, 12, "12 Monate ohne Tilgung: " .. f.name) end
T.eq(summe, 100000, "zusammen 100.000 Kredit")
T.ok(f1.money > 55000 and f1.money < 62000, "Kasse danach rund 59.000: " .. f1.money)
r = frage(135000, 20, 60); T.eq(r.art, "nein", "zweiter grosser Kauf 135.000 bleibt Nein")
r = frage(135000, 50, 60); T.eq(r.art, "nein", "auch mit 50 %")
T.ok(not B.akte.sperre(st), "keine Sperre")

-- ------------------------------------------------------------------ Schalter aus = genau wie heute = alter Hof
local function reihe()
    local out = {}
    for _, k in ipairs({ { 45000, 48 }, { 25500, 48 }, { 9500, 36 }, { 60000, 48, true }, { 135000, 60 } }) do
        local x, _, pause = F.entscheide(1, st, fzg(k[1], k[3]), 20, k[2])
        out[#out + 1] = string.format("%s %d %d %d %d %s", x.art, x.pct, x.betrag, x.rate, pause, table.concat(x.gruende, ","))
    end
    return table.concat(out, " | ")
end
setup({ welt = "alt" })
T.eq(st.gruend, nil, "bestehende Welt: der vorhandene Hof ist kein Gruender")
T.eq(rest(), 0, "kein Recht"); T.eq(hinweis(), nil, "kein Hinweis")
local heute = reihe()
T.ok(string.find(heute, "^gegen 40 27000") ~= nil, "heute: Trecker nur mit 40 %: " .. heute)
setup({ aus = true })
T.ok(st.gruend ~= nil, "Vorgabe: die Gruendung wird gemerkt"); T.eq(rest(), 12, "das Gruenderjahr laeuft")
-- "Normal starten" verspricht Maschinen auf Raten bis 52.000, auch ohne den Schalter bon_gruender
do
    local x, _, pause = F.entscheide(1, st, fzg(65000), 20, 48)
    T.eq(x.art, "zusage", "neuer Hof: 65.000 mit 20 %% Anzahlung und 52.000 Kredit wird zugesagt")
    T.eq(x.betrag, 52000, "Kredit 52.000"); T.eq(pause, 12, "12 Monate nur Zinsen")
    x = F.entscheide(1, st, fzg(100000), 20, 48)
    T.ok(x.art ~= "zusage" and (x.art ~= "gegen" or x.betrag <= 52000), "darueber nicht: " .. x.art .. " " .. tostring(x.betrag))
    local text = B.gruender.mitWarnung(1, st, { key = "hw_bank_fin_aus" })
    T.eq(text.key, "hw_bank_gr_dannkein", "Zusage warnt: danach kein Startpaket")
    st.gruend.hilfe = "hk"
    x, _, pause = F.entscheide(1, st, fzg(65000), 20, 48)
    T.ok(x.art ~= "zusage" and pause == 0, "nach dem Hofdarlehen gilt das nicht mehr")
    T.eq(B.gruender.mitWarnung(1, st, "x"), "x", "ohne offene Wahl keine Warnung")
    st.gruend.hilfe = nil
end

-- ------------------------------------------------------------------ nie eine stumme Ablehnung
setup()
HWBankBonitaet.zufall = function(_, _, _, _, salz) return salz == "gegen" and 0.99 or 0 end
local gegen, stumme = 0, 0
for preis = 40000, 400000, 10000 do
    local x = frage(preis, 20, 48)
    if x.art == "gegen" then gegen = gegen + 1 end
    if x.stumm then stumme = stumme + 1 end
end
T.ok(gegen > 0, "Gruender: auch bei Pech beim Wuerfeln nennt die Bank ihr Gegenangebot")
T.eq(stumme, 0, "nie stumm")
setup({ welt = "alt" })
HWBankBonitaet.zufall = function(_, _, _, _, salz) return salz == "gegen" and 0.99 or 0 end
Bank.kunde(1, 40000, 2)
HWBankBonitaet.zufall = function(_, _, _, _, salz) return salz == "gegen" and 0.99 or 0 end
local stumm = false
for preis = 60000, 400000, 10000 do
    local x = frage(preis, 20, 48)
    if x.stumm then stumm = true end
end
-- 1.2.0 Nachbesserung: auch ein alter Hof wird nicht mehr stumm abgelehnt (gegenBasis 100)
T.ok(not stumm, "auch ein alter Hof bekommt das Gegenangebot genannt")

-- ------------------------------------------------------------------ Ende: 12 aktive bzw. 24 Spielmonate
setup()
st.gruend.aktiv = 2; T.eq(hinweis().text, "hw_bank_gr_hinweis_1", "Einzahl")
st.gruend.aktiv = 11; T.eq(rest(), 1, "im 12. aktiven Monat noch"); T.eq(hinweis(), nil, "Wahlfenster laengst zu")
st.gruend.aktiv = 12; T.eq(rest(), 0, "danach nicht mehr"); T.eq(hinweis(), nil, "Hinweis weg")
r = frage(45000, 20, 48); T.eq(r.art, "gegen", "wieder die normalen Regeln")
st.gruend.aktiv = 0
local ab = st.gruend.ab
st.gruend.ab = HW.month() - 23; T.eq(rest(), 1, "24. Spielmonat")
st.gruend.ab = HW.month() - 24; T.eq(rest(), 0, "nach 24 Spielmonaten Schluss, auch ohne gespielt zu haben")
st.gruend.ab = ab
Stub.nextMonth(3)
T.eq(st.gruend.aktiv, 3, "gespielte Monate zaehlen"); T.eq(rest(), 9, "noch neun")
g_currentMission.connectionsToPlayer = {}
Stub.nextMonth(2)
T.eq(st.gruend.aktiv, 3, "Monate ohne Spieler zaehlen nicht")

-- ------------------------------------------------------------------ tilgungsfreie Zeit: Zins wird gebucht, Pause zaehlt herunter
setup()
T.ok(kaufe(45000, 20, 48), "Vertrag")
local f = st.fz[1]
local zins = F.zinsMonat(f.rest, f.zins100 / 100)
local args = meldung("hw_bankv_fz_vertrag_pause")
T.ok(args ~= nil and args[2] == 12 and args[3].geld == zins and args[4].geld == f.rate, "Meldung nennt Pause, Zins und Rate danach")
local e = F.zeilen(1)[1]
T.ok(e[2].key == "hw_bank_fin_kurz" and e[2][1].geld == zins, "Kurzzeile zeigt, was jetzt faellig ist")
T.eq(zeile(e, "hw_bank_fin_z_rate")[2].geld, zins, "Monatsrate jetzt = Zins")
T.eq(zeile(e, "hw_bank_fin_z_rate_danach")[2].geld, f.rate, "Rate danach")
T.eq(zeile(e, "hw_bank_fin_z_laufzeit")[2][1], 60, "Restlaufzeit 12 + 48")
T.eq(knopf(e, "fz_pause").aus, "hw_bank_vz_pause_laeuft", "keine zweite Pause obendrauf")
T.ok(not V.gespraech(1, st, f.id, "pause", conn), "auch der Server lehnt ab"); T.eq(f.pause, 12, "nichts veraendert"); T.eq(f.gespraech, 0, "Gespraech nicht verbraucht")
local plan = B.ratenPlan(1, st, 14)
T.eq(plan[12].fz, zins, "Faelligkeiten: in der Pause nur der Zins"); T.eq(plan[13].fz, f.rate, "danach die Rate")
f1.money = 100000
f1.booked = {}
Stub.nextMonth(1)
T.eq(f.pause, 11, "Pause zaehlt herunter"); T.eq(f.rest, 36000, "Restsumme bleibt"); T.eq(f.gezahlt, 0, "keine Tilgungsrate")
local gebucht = 0
for _, b in ipairs(f1.booked) do if b.stat == "bankLoanInterest" then gebucht = gebucht - b.amount end end
T.eq(gebucht, zins, "der Zins wird gebucht")
Stub.nextMonth(11)
T.eq(f.pause, 0, "nach zwoelf Monaten vorbei"); T.eq(f.rest, 36000, "noch nichts getilgt")
Stub.nextMonth(1)
T.eq(f.gezahlt, 1, "erste volle Rate"); T.eq(f.rest, 36000 - (f.rate - zins), "tilgt")
T.eq(F.plan(f.rest, f.zins100 / 100, f.rate), 47, "der Vertrag laeuft um die Pause laenger: 12 + 48")

-- ------------------------------------------------------------------ Vorab-Auskunft und Finanzierungsfenster
setup()
local a = auskunft(45000, 20, 48)
T.ok(a.ampel == "gruen" and a.pause == 12, "Auskunft nennt die Pause")
T.eq(a.zinsRate, F.zinsMonat(a.betrag, a.zins), "und den Zins je Monat darin")
local _, raten = F.plan(a.betrag, a.zins, a.rate)
T.eq(a.gesamt, a.anzahlung + a.gebuehr + raten + 12 * a.zinsRate, "Gesamtkosten samt Zinsen der Pause")
local t = HW.shop.zeilen(45000, 48, a, true)
T.ok(string.find(t.werte.rate, "12 Monate je", 1, true) ~= nil and string.find(t.werte.rate, "48 Monate je", 1, true) ~= nil, "Rate vorher und nachher: " .. t.werte.rate)
T.ok(string.find(t.antwort, "nur die Zinsen", 1, true) ~= nil, "Fenster nennt die tilgungsfreie Zeit: " .. t.antwort)
setup({ welt = "alt" })
a = auskunft(9500, 50, 36)
T.eq(a.pause, nil, "alter Hof: keine Pause")
t = HW.shop.zeilen(9500, 36, a, true)
T.eq(string.find(t.antwort, "nur die Zinsen", 1, true), nil, "und kein Satz dazu")

-- ------------------------------------------------------------------ Sondertilgung, Abloesen, Verkauf, Rueckgabe in der Pause
setup()
T.ok(kaufe(45000, 20, 48), "Vertrag"); f = st.fz[1]
f1.money = 100000
T.ok(F.sonder(1, f.id, 10000, conn), "Sondertilgung in der Pause"); T.eq(f.rest, 26000, "Rest sinkt"); T.eq(f.pause, 12, "Pause bleibt")
local s = meldung("hw_bank_fin_sonder_ok")
T.eq(s[3], F.plan(f.rest, f.zins100 / 100, f.rate) + 12, "genannte Laufzeit samt Pause")
T.ok(F.abloesen(1, f.id, conn), "Abloesen in der Pause"); T.eq(#st.fz, 0, "weg"); T.eq(f1.money, 100000 - 36000, "genau die Restsumme, keine Raten im Voraus")

setup()
T.ok(kaufe(45000, 20, 48), "Vertrag"); f = st.fz[1]
f1.money = 1000
local v = g_currentMission.vehicleSystem.vehicles[1]
T.ok(F.verkaufErlaubt(1, v, 38000), "Verkauf: Erloes deckt die Restsumme")
T.ok(not F.verkaufErlaubt(1, v, 30000), "sonst nicht")
f1.money = 40000
F.verkauft(1, v, 38000)
T.eq(#st.fz, 0, "Verkauf in der Pause beendet den Vertrag"); T.eq(f1.money, 4000, "Restsumme an die Bank")

setup()
T.ok(kaufe(45000, 20, 48), "Vertrag"); f = st.fz[1]
T.ok(V.rueckgabe(1, st, f.id, conn), "Rueckgabe in der Pause")
T.eq(st.fz[1].pause, 0, "Restschuld ohne Pause"); T.eq(st.fz[1].plan, 1, "als Ratenplan"); T.ok(st.fz[1].rest < 36000, "kleinere Schuld")

setup()
T.ok(kaufe(45000, 20, 48), "Vertrag"); f = st.fz[1]
T.ok(V.gespraech(1, st, f.id, "strecken", conn), "laengere Laufzeit in der Pause")
T.eq(f.pause, 12, "die Pause bleibt")
local g = meldung("hw_bankv_vz_strecken_ok")
T.eq(g[3], F.plan(f.rest, f.zins100 / 100, f.rate) + 12, "genannte Laufzeit samt Pause")

-- ------------------------------------------------------------------ Speichern und Laden mitten in der Pause
setup()
T.ok(kaufe(45000, 20, 48), "Vertrag")
f1.money = 100000
Stub.nextMonth(2)
local restVor, rateVor = st.fz[1].rest, st.fz[1].rate
Stub.save()
setup({ keepFiles = true, welt = "alt" })
T.ok(st.fz[1].pause == 10 and st.fz[1].rest == restVor and st.fz[1].rate == rateVor, "Vertrag samt Pause geladen")
T.ok(st.gruend ~= nil and st.gruend.aktiv == 2 and st.gruend.wer == "spieler-a", "Gruenderrecht geladen")
T.ok(B.gruenderKonten["spieler-a"] == true, "Spielerliste geladen")
T.eq(rest(), 10, "noch zehn Monate")

-- ------------------------------------------------------------------ Altstand: nichts rueckwirkend
setup({ welt = "alt" })
Stub.save()
setup({ keepFiles = true, welt = "alt" })
T.eq(st.gruend, nil, "Hof aus einem Stand ohne Gruendervermerk")
T.eq(rest(), 0, "bleibt ohne")

-- ------------------------------------------------------------------ neuer Hof nach dem Start; Loeschen und Neugruenden
local function neuerHof(farmId, wer)
    local farm = g_farmManager:getFarmById(farmId)
    if farm == nil then
        farm = Farm.new(farmId, 100000)
        g_farmManager.farmIdToFarm[farmId] = farm
        table.insert(g_farmManager.farms, farm)
    end
    farm.players = { { uniqueUserId = wer } }
    return B.hof(farmId)
end
setup({ welt = "alt" })
local n = neuerHof(3, "spieler-c")
T.ok(n.gruend ~= nil, "nach dem Start gegruendet: Gruender"); T.eq(G.rest(3, n), 12, "gilt")
HW.onFarmDeleted(3)
n = neuerHof(3, "spieler-c")
T.eq(G.rest(3, n), 0, "geloescht und neu gegruendet: nicht noch einmal"); T.eq(n.gruend.nein, true, "vermerkt")
n = neuerHof(4, "spieler-d")
T.eq(G.rest(4, n), 12, "ein anderer Spieler bekommt es")
n = neuerHof(5, "spieler-d")
T.eq(G.rest(5, n), 0, "zweiter Hof desselben Spielers: nein")
HW.onFarmDeleted(1)
n = neuerHof(1, "spieler-a")
T.eq(G.rest(1, n), 12, "wer einen alten Hof hatte und jetzt zum ersten Mal gruendet, bekommt es")
Stub.save()
setup({ keepFiles = true, welt = "alt", wer = "spieler-a" })
T.ok(B.gruenderKonten["spieler-c"] == true and B.gruenderKonten["spieler-d"] == true, "die Liste ueberlebt das Laden, auch fuer geloeschte Hoefe")

-- ------------------------------------------------------------------ Hofkredit bleibt, wie er ist
setup()
local bGr = A.rechne(1, st, Bank.mgr(), HW.month(), false)
local luft = bGr.hkLuft
setup({ welt = "alt" })
T.ok(A.rechne(1, st, Bank.mgr(), HW.month(), false).hkLuft <= luft, "im Gruenderjahr beim Hofkredit nicht weniger als sonst")

-- ------------------------------------------------------------------ Netz: der Mitspieler sieht denselben Stand
setup()
T.ok(kaufe(45000, 20, 48), "Vertrag")
conn.sent = {}
Stub.nextMonth(1)
local paket = nil
for _, p in ipairs(conn.sent) do
    if p.className == "HWStateEvent" and p.event.modulId == "menu" then paket = p end
end
T.ok(paket ~= nil, "Menue geht an den Mitspieler")
GR_PAKET = paket
reloadMod{ server = false }
Stub.start()
Stub.deliver(GR_PAKET, Stub.serverConnection)
local text = {}
local function sammle(v)
    if type(v) == "string" then text[#text + 1] = v
    elseif type(v) == "table" then for _, x in pairs(v) do sammle(x) end end
end
sammle(HW.menu.get(1))
text = table.concat(text, "|")
T.ok(string.find(text, "hw_bank_fin_z_rate_danach", 1, true) ~= nil, "Vertrag mit Rate danach beim Mitspieler")
