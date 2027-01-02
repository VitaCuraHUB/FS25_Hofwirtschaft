-- Pruefer: was schiefgeht, wenn waehrend des Redens etwas passiert (zweiter Spieler, Rechte, Fenster, alte Eintraege).

reloadMod{}
local JP = HW.jahr
local G = JP.gespraech

local gesendet, DATEN = {}, {}
HW.net.sendAction = function(_, name, args) gesendet[#gesendet + 1] = { name, args } end
HW.net.ownFarmId = function() return 1 end
JP.daten = function() return DATEN end
JP.figuren.spielerPos = function() return 0, 0, 0 end
JP.restAbgeben = function() end
JP.kannRest = JP.kannRest or function() return false end
G.ich = function() return "Anna" end
G.andere = function() return {} end

local function wege(a, b)
    return { { seite = "feld", kid = "JF_acker", ok = a, teile = {} }, { seite = "tiere", kid = "JT_trog", ok = b, teile = {} } }
end
local function sicht(o)
    local s = { id = o.id or "scheune", kapitel = 1, slot = "reihe", etappen = 5, zustand = "etappe", etappe = 2,
        betrag = 2500, bezahlt = false, wege = wege(false, false), regel = "eine" }
    for k, v in pairs(o) do s[k] = v end
    return s
end
local function antwort(k, key)
    for _, a in ipairs(k.antworten or {}) do
        if a.text == JP.spur.text(key) then return a end
    end
    return nil
end
local function knoten(id, ctx) return G.BAUM.werkstatt.knoten(id, ctx) end
local function ctxNeu() return { wer = "werkstatt", slot = "reihe", p = { wer = "werkstatt", slot = "reihe" } } end

-- Rechnung: der andere hat bezahlt
DATEN = { fertig = {}, reihe = sicht({}) }
local ctx = ctxNeu()
local knopf = antwort(knoten("fehlt", ctx), "hw_jd_alle_bezahlen")
T.ok(knopf ~= nil, "Bezahlknopf da")
DATEN.reihe = sicht({ bezahlt = true })
T.eq(knopf.tu(ctx), "schon_bezahlt", "schon bezahlt")
T.eq(#gesendet, 0, "nichts gesendet")
-- das Vorhaben ist inzwischen weiter: der alte Knopf zahlt nicht die neue Rechnung
DATEN.reihe = sicht({ etappe = 3, betrag = 6100 })
T.eq(knopf.tu(ctx), "ueberholt", "neue Etappe")
T.eq(#gesendet, 0, "die neue Rechnung bleibt liegen")
T.ok(knoten("schon_bezahlt", ctx).text ~= nil and knoten("ueberholt", ctx).text ~= nil, "Saetze da")

-- Rest und Lack: schon erledigt
DATEN.reihe = sicht({ bezahlt = true, wege = wege(true, true) })
T.eq(G.TAT.rest(ctx, "rest_ok"), "ueberholt", "Rest nicht mehr moeglich")
DATEN.reihe = sicht({ extra = { lack = "neu" } })
T.eq(G.TAT.lack(ctx, "lack_ok", "alt"), "ueberholt", "Lack schon gewaehlt")
T.eq(#gesendet, 0, "nichts gesendet")

-- Zusage: der andere war schneller
DATEN = { fertig = {}, angebote = { { wer = "werkstatt", slot = "reihe", id = "scheune", kapitel = 1, anteil = 100 } } }
ctx = ctxNeu()
T.eq(G.start(ctx), "angebot", "Angebot")
DATEN = { fertig = {}, reihe = sicht({ zustand = "wahl" }) }
T.eq(G.TAT.annehmen(ctx, function() end), "wart", "weiter statt Fehlersatz")
T.eq(#gesendet, 0, "nicht doppelt angenommen")

-- ohne Freigabe zum Ueberweisen: ausgegraut mit Grund
local darf = g_currentMission.getHasPlayerPermission
g_currentMission.getHasPlayerPermission = function() return false end
DATEN = { fertig = {}, reihe = sicht({ zustand = "uebergabe" }) }
for _, p in ipairs({ { "zusage", "hw_jd_werkstatt_zusage_ja" }, { "rest", "hw_jd_alle_rest_ja" },
    { "lack_neu", "hw_jd_werkstatt_lack_so" }, { "uebergabe", "hw_jd_alle_abholen" } }) do
    local a = antwort(knoten(p[1], ctxNeu()), p[2])
    T.ok(a ~= nil and a.aus == true and a.grund ~= nil, "gesperrt ohne Recht: " .. p[1])
end
g_currentMission.getHasPlayerPermission = darf

-- Stallpruefung mit den Zahlen aus JPTaten (extra.stall)
DATEN = { fertig = {}, reihe = sicht({ id = "herdbuch" }) }
ctx = { wer = "zuchtwartin", slot = "reihe", p = {} }
local sprung
local springe = G.springe
G.springe = function(id) sprung = id end
T.eq(G.TAT.pruefung(ctx, "pruef_ok"), "wart", "wartet")
DATEN.reihe = sicht({ id = "herdbuch", extra = { stall = { tiere = 245, gesund = 63, trog = true, ok = false, monat = 30 } } })
T.ok(ctx.wart.pruef(), "neue Zahlen sind da")
ctx.wart.dann()
T.eq(sprung, "pruef_krank", "krank")
local text = G.BAUM.zuchtwartin.knoten("pruef_krank", ctx).text
T.ok(string.find(text, "63", 1, true) ~= nil, "Zahl im Satz: " .. text)
-- dieselben Zahlen beim zweiten Versuch: nach der Wartezeit dieselbe Auskunft
G.TAT.pruefung(ctx, "pruef_ok")
T.eq(ctx.wart.sonst, "pruef_nicht", "Rueckfall")
text = G.BAUM.zuchtwartin.knoten("pruef_nicht", ctx).text
T.ok(string.find(text, "63", 1, true) ~= nil, "wieder mit Zahl: " .. text)
G.springe = springe

-- "das war du" gibt es nicht
DATEN = { fertig = {}, reihe = sicht({ wege = wege(true, false), extra = { wer = { feld = "Anna" } } }) }
text = knoten("fehlt", ctxNeu()).text
T.ok(string.find(text, "warst du", 1, true) ~= nil, "das warst du: " .. text)
G.gehoert = {}
DATEN = { fertig = {}, reihe = sicht({ zustand = "warten", extra = { wer = { feld = "Anna", tiere = "Bert" } } }) }
local monat = HW.month
for m = 1, 3 do
    HW.month = function() return m end
    text = knoten("warten", ctxNeu()).text
    T.ok(string.sub(text, 1, 3) ~= "du ", "gross am Satzanfang: " .. text)
end
HW.month = monat

-- ein alter fertiger Eintrag (ohne bewaehrt) wird nicht zum Taufen geschickt
DATEN = { fertig = { { id = "scheune", kapitel = 1, name = "Fendt", taufe = "Lotte" } } }
ctx = { wer = "werkstatt", index = 1, p = { wer = "werkstatt", f = DATEN.fertig[1] } }
T.ok(knoten("danach", ctx).text ~= G.satz("werkstatt", "taufe", { t = "Lotte" }), "kein ewiges Einfahren")

-- das Fenster geht nicht auf: die Person verweist aufs Auftragsbuch
JP.fenster = { wahl = function() return false end }
local mit
local echt = JP.besuch.gespraech
JP.besuch.gespraech = function(_, start) mit = start end
G.spaeter = nil
G.TAT.wahlFenster(ctxNeu())
T.ok(G.spaeter ~= nil, "meldet sich wieder")
G.spaeter.fn()
T.eq(mit, "buch", "Auftragsbuch")
-- Fenster ging von selbst zu, weil der andere gewaehlt hat
local fertig
JP.fenster = { wahl = function(_, fn) fertig = fn return true end }
DATEN = { fertig = {}, reihe = sicht({ zustand = "etappe" }) }
G.TAT.wahlFenster(ctxNeu())
fertig(nil)
G.spaeter.fn()
T.eq(mit, "gewaehlt", "nicht 'keine genommen'")
JP.besuch.gespraech, JP.fenster, G.spaeter = echt, nil, nil
JP.restAbgeben = nil
