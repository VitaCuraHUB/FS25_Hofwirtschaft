-- P8 Maschinen-Zuschuss: Konditionen je Kauf, alte Eintraege unveraendert, Karten der Seite Foerderung
local function neu(opts)
    opts = opts or {}
    opts.afterCore = Stub.pgAfterCore
    opts.pg = true
    reloadMod(opts)
    Stub.start()
end
local function farm1() return g_farmManager:getFarmById(1) end
local function fz(uid, name) return { uniqueId = uid, configFileName = "mods/x/" .. uid .. ".xml", getFullName = function() return name or uid end } end
local function antrag(args) return HW.modules.pg.onAction(1, "p8_beantragen", args, false) end

neu()
local k = PG.p8Karten(1)
T.eq(#k, 1, "nur die Erklaerkarte"); T.eq(k[1].id, "p8:info", "id"); T.eq(k[1].sorte, "maschine", "Sorte"); T.eq(k[1].reiter, "zuschuss", "Reiter")
T.ok(string.find(HW.menu.cell(k[1].bekommst), "20 Prozent", 1, true) ~= nil and string.find(HW.menu.cell(k[1].bekommst), "40000", 1, true) ~= nil, "Konditionen")

HW.vehicles.fireBought(1, fz("t1", "Traktor A"), 100000)
local kauf = PG.hof(1).p8.kaeufe[1]
T.eq(kauf.regel, 2, "neue Regel"); T.eq(kauf.prozent, 20, "fest 20 %"); T.eq(kauf.max, 40000, "Deckel gespeichert")
T.eq(kauf.halt, 24, "Haltefrist gespeichert"); T.eq(kauf.frist, 3, "Frist gespeichert"); T.eq(kauf.xml, "mods/x/t1.xml", "Bild")
T.eq(PG.p8Betrag({ preis = 500000, regel = 2, prozent = 20, max = 40000 }), 40000, "Deckel")

-- geaenderte Einstellungen wirken nicht auf diesen Kauf
local cfg = PG.cfg
PG.cfg = function(b, name)
    if name == "prozent" then return 10 end
    if name == "haltefrist" then return 48 end
    if name == "antragMonate" then return 1 end
    return cfg(b, name)
end
Stub.nextMonth(); Stub.nextMonth()
T.eq(#PG.hof(1).p8.kaeufe, 1, "Frist des Kaufs (3 Monate) gilt weiter")
k = PG.p8Karten(1)
T.eq(k[1].id, "p8:t1", "Kartenkennung"); T.eq(k[1].status, "endet", "letzter Monat"); T.eq(k[1].bild, "mods/x/t1.xml", "Bild")
T.eq(k[1].knoepfe[1].aktion, "p8_beantragen", "Knopf"); T.eq(k[1].bekommst[1].geld, 20000, "Betrag")
for _, feld in ipairs({ "von", "titel", "bekommst", "tust", "bis", "ende" }) do
    local text = HW.menu.cell(k[1][feld])
    T.ok(text ~= "" and string.find(text, "hw_", 1, true) == nil and string.find(text, "%s", 1, true) == nil, feld .. ": " .. text)
end
local frage = HW.menu.cell(k[1].knoepfe[1].frage)
T.ok(string.find(frage, "Traktor A", 1, true) ~= nil and string.find(frage, "%s", 1, true) == nil, "Rueckfrage: " .. frage)
T.ok(HW.codec.decode(HW.codec.encode(k)) ~= nil, "Karten reisen ueber den Codec")

T.ok(antrag({ id = "p8:t1" }), "Antrag ueber die Karten-Kennung")
T.eq(farm1().money, 100000 + 20000, "20 % wie beim Kauf")
local h = PG.hof(1).p8.halt[1]
T.eq(h.dauer, 24, "Haltefrist des Kaufs")
k = PG.p8Karten(1)
T.eq(k[1].status, "gezahlt", "laeuft"); T.eq(k[1].ende[1].geld, 20000, "Verkauf heute: alles")
HW.vehicles.fireBought(1, fz("t2", "Traktor B"), 100000)
k = PG.p8Karten(1)
T.eq(k[1].status, "gesperrt", "nur einer im Jahr"); T.eq(#k[1].knoepfe, 0, "kein Knopf")
for _ = 1, 6 do Stub.nextMonth() end
local vor = farm1().money
HW.vehicles.fireSold(1, fz("t1"), 1000)
T.eq(farm1().money, vor - 15000, "nach 6 von 24 Monaten: 18/24 zurueck, trotz geaenderter Einstellung")
PG.cfg = cfg

-- alte Eintraege (ohne regel) unveraendert: ihr Satz, Fristen aus den Einstellungen
neu()
PG.hof(1).p8.kaeufe[1] = { uid = "alt", name = "Altkauf", preis = 100000, monat = HW.month(), prozent = 23 }
T.ok(antrag({ uid = "alt" }), "alter Kauf beantragbar")
T.eq(farm1().money, 100000 + 23000, "sein Satz von damals")
T.eq(PG.hof(1).p8.halt[1].dauer, nil, "Haltefrist wie bisher")

-- Bild der Karte: der Mod-Ordner des Servers heisst beliebig, der Spieler-PC findet das Fahrzeug trotzdem
neu()
NetworkUtil.convertToNetworkFilename = function(f) return (string.gsub(f, "^S:/paket/aktiv/", "$moddir$")) end
HW.vehicles.fireBought(1, { uniqueId = "m1", configFileName = "S:/paket/aktiv/FS25_Traktor/t.xml",
    getFullName = function() return "Modtraktor" end }, 100000)
local karte = PG.p8Karten(1)[1]
T.eq(karte.bild, "/mods/FS25_Traktor/t.xml", "offener Kauf: kein Server-Ordner")
g_modNameToDirectory = { FS25_Traktor = "C:/spieler/mods/FS25_Traktor/" }
g_storeManager.items["C:/spieler/mods/FS25_Traktor/t.xml"] = { name = "Modtraktor", imageFilename = "bild.dds" }
T.ok(PG.shopEintrag(karte.bild) ~= nil, "Spieler-PC findet den Shop-Eintrag")
T.ok(antrag({ uid = "m1" }), "Antrag")
T.eq(PG.p8Karten(1)[1].bild, "/mods/FS25_Traktor/t.xml", "laufende Haltefrist ebenso")

-- Speichern und Laden
neu()
HW.vehicles.fireBought(1, fz("s1", "Speicher"), 100000)
Stub.save()
neu{ keepFiles = true }
local g = PG.hof(1).p8.kaeufe[1]
T.ok(g ~= nil and g.regel == 2 and g.max == 40000 and g.halt == 24 and g.xml == "mods/x/s1.xml", "Konditionen geladen")
