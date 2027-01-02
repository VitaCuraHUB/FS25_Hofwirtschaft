-- Pruefer: wer mehrere Vorhaben hat, redet vom richtigen; Betraege stehen hinter der Zahl; Lack nach dem Bezahlen.

reloadMod{}
local JP = HW.jahr
local G = JP.gespraech

local gesendet, DATEN = {}, {}
HW.net.sendAction = function(_, name, args) gesendet[#gesendet + 1] = { name, args } end
HW.net.ownFarmId = function() return 1 end
JP.daten = function() return DATEN end
JP.figuren.spielerPos = function() return 0, 0, 0 end
JP.restAbgeben = function() end
G.andere = function() return {} end
-- wie im Spiel: das vierte Argument stellt das Zeichen VOR die Zahl
g_i18n.formatMoney = function(_, v, _, _, davor)
    if davor == false then return string.format("%d \226\130\172", v) end
    return string.format("\226\130\172%d", v)
end

local function angebotKnoten(wer, id, kapitel, knoten)
    DATEN = { fertig = {}, angebote = { { wer = wer, slot = "reihe", id = id, kapitel = kapitel, anteil = 36000 } } }
    local ctx = { wer = wer, slot = "reihe", p = { wer = wer } }
    return G.BAUM[wer].knoten(knoten or "angebot", ctx)
end
local function hatText(s, teil) return string.find(s, teil, 1, true) ~= nil end

T.ok(hatText(angebotKnoten("gemeinde", "fest", 1).text, "Speicher"), "Einweihung: der Speicher")
T.ok(not hatText(angebotKnoten("gemeinde", "muehle", 1).text, "Speicher"), "Muehle: nicht der Speicher")
T.ok(not hatText(angebotKnoten("feuerwehr", "dorffest", 1).text, "Wasser"), "Dorffest: kein Hochwasser")
T.ok(not hatText(angebotKnoten("foerster", "sturm", 2).text, "Sturm hat"), "zweiter Wald: kein neuer Sturm")
T.ok(not hatText(angebotKnoten("werkstatt", "scheune", 2).text, "Plane"), "Maras Maschine: keine Plane")
local k = angebotKnoten("zuchtwartin", "herdbuch", 2)
T.ok(not hatText(k.text, "neue Herdbuchbetriebe"), "Landesschau: " .. k.text)
T.eq(k.antworten[1].zu, "geschichte1", "zweites Kapitel erzaehlt seine eigene Geschichte")
k = angebotKnoten("zuchtwartin", "herdbuch", 2, "geschichte1")
T.ok(hatText(k.text, "mein Notizbuch"), "in eigenen Worten: " .. k.text)
k = angebotKnoten("feuerwehr", "hochwasser", 1, "geschichte1")
T.ok(not hatText(k.text, "Okafor"), "Okafor redet nicht ueber Okafor: " .. k.text)
T.ok(not hatText(angebotKnoten("gemeinde", "fest", 1, "zusage").text, "sucht ihr zuerst aus"), "Einweihung ohne Auswahl")
T.ok(hatText(angebotKnoten("werkstatt", "scheune", 1, "zusage").text, "Sucht euch"), "Scheune: Auswahl")

-- Betrag
k = angebotKnoten("werkstatt", "scheune", 1, "plan")
T.ok(hatText(k.text, "36000 \226\130\172"), "Zeichen hinter der Zahl: " .. k.text)

-- Lack: waehrend des Redens bezahlt
local function etappe(bezahlt)
    DATEN = { fertig = {}, reihe = { id = "scheune", kapitel = 1, slot = "reihe", etappen = 5, etappe = 5, zustand = "etappe",
        betrag = 6100, bezahlt = bezahlt, wege = {}, extra = {} } }
end
local ctx = { wer = "werkstatt", slot = "reihe", p = {} }
etappe(true)
T.eq(G.TAT.lack(ctx, "lack_ok", "alt"), "lack_zu_spaet", "bezahlt: nicht mehr billiger")
T.eq(#gesendet, 0, "nichts gesendet")
T.ok(not hatText(G.BAUM.werkstatt.knoten("lack_alt", ctx).text, "billiger"), "verspricht nichts")
T.ok(G.BAUM.werkstatt.knoten("lack_zu_spaet", ctx).text ~= nil, "Satz da")

-- Anlasser: das zweite Kapitel hat keinen
DATEN = { fertig = {}, reihe = { id = "scheune", kapitel = 2, slot = "reihe", etappen = 5, etappe = 4, zustand = "warten",
    geschafft = 3, datei = "x.xml", wege = {}, extra = {} } }
JP.schau = JP.schau or {}
local l = G.BAUM.werkstatt.knoten("warten", { wer = "werkstatt", slot = "reihe", p = { wer = "werkstatt", s = DATEN.reihe } }).antworten
for _, a in ipairs(l) do T.ok(a.zu ~= "anlasser", "kein Anlasser bei Maras Maschine") end
JP.restAbgeben = nil
