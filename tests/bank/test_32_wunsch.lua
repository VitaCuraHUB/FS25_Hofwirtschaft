-- Bank: die Wunschmaschine (1.2.0). Ein Hof merkt genau eine neue Maschine vor; die Bank sagt in Worten, wie weit er
-- davon entfernt ist, meldet sich beim Wechsel und streicht den Wunsch beim Kauf oder wenn es die Maschine nicht mehr gibt.
local B, W, F, f1, st
local XML = "data/vehicles/test/traktor.xml"
local XML2 = "data/vehicles/test/drescher.xml"
local function setup(o)
    reloadMod(o or {})
    Stub.start()
    B, W, F, f1 = HWBank, HWBank.wunsch, HWBank.finanz, Bank.farm(1)
    HW.settings.setOn("B4", false)
    Bank.ohneEinfuehrung()
    g_storeManager.items[XML] = { xmlFilename = XML, price = 100000, name = "Testtraktor", species = "vehicle" }
    g_storeManager.items[XML2] = { xmlFilename = XML2, price = 200000, name = "Drescher", species = "vehicle" }
    st = B.hof(1)
    Bank.kunde(1, 1000000, 4)
    Bank.ohneGebuehr()
end
loadFileFn(MOD_ROOT .. "tests/bank/kauf_attrappe.lua")

local function meldungen(conn, key)
    local n = 0
    for _, p in ipairs(conn.sent) do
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
local function setzen(args, conn) return HW.net.runAction("bank", "wunsch_setzen", args or { xml = XML, cfg = {} }, 1, false, conn) end

-- die Antwort der Bank steuern: preisMax = bis zu diesem Preis sagt sie zu (0 = nie)
local preisMax, gefragt = 0, {}
local function steuern()
    B.finanz.entscheide = function(farmId, s, fzg, pct, monate)
        gefragt[#gefragt + 1] = { preis = fzg.preis, pct = pct, monate = monate }
        local anz = math.floor(fzg.preis * pct / 100)
        local w = { pct = pct, monate = monate, anzahlung = anz, betrag = fzg.preis - anz, zins = 4, rate = 1500, gebuehr = 0 }
        local ok = fzg.preis <= preisMax
        return { art = ok and "zusage" or "nein", pct = pct, monate = monate, anzahlung = anz, rate = 1500, gebuehr = 0,
            gruende = ok and {} or { "einnahmen" }, wahl = w }, st.bon, 0
    end
end

-- ------------------------------------------------------------------ Merken: Server bestimmt Fahrzeug und Preis
setup()
steuern()
preisMax = 0
local conn = Stub.newConnection(1, false)
T.ok(setzen({ xml = XML, cfg = {}, preis = 100000 }, conn), "gemerkt")
T.eq(st.wunsch.xml, XML, "Fahrzeug"); T.eq(st.wunsch.name, "Testtraktor", "Name aus dem Laden"); T.eq(st.wunsch.preis, 100000, "Preis des Servers")
T.eq(st.wunsch.stand, "anfang", "am Anfang"); T.eq(meldungen(conn, "hw_bank_wunsch_msg_gemerkt"), 1, "Meldung: gemerkt")
for _, g in ipairs(gefragt) do T.ok(g.pct <= 30 and g.monate == 84, "bis 30 % Anzahlung, laengste erlaubte Laufzeit") end
T.ok(not setzen({ xml = XML, preis = 1 }, conn), "gezeigter Preis weicht ab: nicht gemerkt")
T.ok(setzen({ xml = XML2, preis = 200000 }, conn), "ein neuer Wunsch ueberschreibt den alten")
T.eq(st.wunsch.name, "Drescher", "genau einer je Hof")
T.ok(not setzen({ xml = "gibts/nicht.xml" }, conn), "unbekanntes Fahrzeug")
g_storeManager.items["g.xml"] = { xmlFilename = "g.xml", price = 5000, name = "Halle", species = "placeable" }
g_storeManager.items["p.xml"] = { xmlFilename = "p.xml", price = 900, name = "Saatgut", species = "vehicle", categoryName = "bigbags" }
StoreSpecies = StoreSpecies or { VEHICLE = "vehicle" }
T.ok(not setzen({ xml = "g.xml" }, conn), "keine Gebaeude")
T.ok(not setzen({ xml = "p.xml" }, conn), "keine BigBags und Paletten")
T.eq(st.wunsch.name, "Drescher", "abgelehnte Versuche aendern nichts")
B.akte.rechne(1, st, Bank.mgr(), HW.month(), false)

-- Rechte: nur mit "Fahrzeuge kaufen", nur fuer den eigenen Hof
local recht = HW.net.hasPermission
HW.net.hasPermission = function(c, farmId, name) return name ~= "BUY_VEHICLE" end
T.ok(not setzen({ xml = XML }, conn), "ohne Recht: nicht gemerkt"); T.eq(st.wunsch.name, "Drescher", "alter Wunsch bleibt")
T.ok(not HW.net.runAction("bank", "wunsch_weg", {}, 1, false, conn), "ohne Recht: nicht gestrichen")
HW.net.hasPermission = recht
T.ok(not HW.net.runAction("bank", "wunsch_weg", {}, 2, false, Stub.newConnection(2, false)), "fremder Hof hat keinen Wunsch")
T.ok(st.wunsch ~= nil, "der Wunsch des ersten Hofs bleibt")
T.ok(not HW.net.runAction("bank", "wunsch_weg", { xml = XML }, 1, false, conn), "Knopf zeigte einen anderen Wunsch: nichts tun")
T.ok(HW.net.runAction("bank", "wunsch_weg", { xml = XML2 }, 1, false, conn), "streichen")
T.eq(st.wunsch, nil, "weg"); T.eq(#W.zeilen(1), 0, "ohne Wunsch keine Zeilen (Abschnitt reist nicht mit)")

-- ------------------------------------------------------------------ weit -> nah -> geht
setup()
steuern()
preisMax = 0
f1.money = 500000
conn = Stub.newConnection(1, false)
local conn2 = Stub.newConnection(1, false)
setzen({ xml = XML }, conn)
local z = W.zeilen(1)
T.eq(z[1].aktion, "wunsch_weg", "Knopf 'Wunsch streichen'"); T.eq(z[1].a, "Testtraktor", "Zeile nennt die Maschine"); T.eq(z[1].b, 100000, "und den Preis")
T.eq(z[2].a, "hw_bank_wunsch_stand_anfang", "am Anfang"); T.eq(z[3].a, "hw_bank_mittel_einnahmen", "was hilft")
preisMax = 70000
Stub.nextMonth(1)
T.eq(st.wunsch.stand, "nah", "eine Preisklasse darunter ginge"); T.eq(briefe("hw_bank_post_wunsch_nah"), 1, "Satz in der Bankpost")
T.eq(meldungen(conn, "hw_bank_wunsch_msg_nah"), 1, "kurze Meldung")
Stub.nextMonth(1)
T.eq(briefe("hw_bank_post_wunsch_nah"), 1, "nah wird nicht wiederholt")
preisMax = 1000000
Stub.nextMonth(1)
T.eq(st.wunsch.stand, "geht", "jetzt moeglich"); T.eq(briefe("hw_bank_post_wunsch_geht"), 1, "eigener Brief")
T.ok(meldungen(conn, "hw_bank_wunsch_msg_geht") == 1 and meldungen(conn2, "hw_bank_wunsch_msg_geht") == 1, "Meldung an alle Mitglieder")
z = W.zeilen(1)
T.eq(z[2].stil, "ok", "Zeile gruen"); T.eq(z[3].text, "hw_bank_wunsch_machbar", "Anzahlung und Rate"); T.eq(z[3].b, 1500, "Rate")
Stub.nextMonth(1)
preisMax = 0
Stub.nextMonth(2)
preisMax = 1000000
Stub.nextMonth(1)
T.eq(briefe("hw_bank_post_wunsch_geht"), 1, "zwei Monate nicht machbar: kein zweiter Brief")
preisMax = 0
Stub.nextMonth(3)
preisMax = 1000000
Stub.nextMonth(1)
T.eq(briefe("hw_bank_post_wunsch_geht"), 2, "nach drei Monaten ohne wird wieder gemeldet")

-- nur noch das Geld fuer die Anzahlung fehlt
setup()
steuern()
preisMax = 1000000
B.finanz.sofort = function() return 30000 end
f1.money = 10000
setzen({ xml = XML }, conn)
T.eq(st.wunsch.stand, "nah", "nur die Anzahlung fehlt"); T.eq(st.wunsch.grund, "anzahlung", "Grund")
T.eq(W.zeilen(1)[3].text, "hw_bank_wunsch_fehlt", "die Zeile sagt es"); T.eq(W.zeilen(1)[3].a, 30000, "mit Betrag")
f1.money = 40000
W.monat(1, st)
T.eq(st.wunsch.stand, "geht", "Geld da: machbar")

-- Preisaenderung: geprueft wird zum aktuellen Ladenpreis
setup()
steuern()
preisMax = 120000
f1.money = 500000
setzen({ xml = XML }, conn)
T.eq(st.wunsch.stand, "geht", "machbar: sofort Brief")
T.eq(briefe("hw_bank_post_wunsch_geht"), 1, "Brief schon beim Merken")
g_storeManager.items[XML].price = 250000
Stub.nextMonth(1)
T.eq(st.wunsch.preis, 250000, "neuer Preis"); T.eq(st.wunsch.stand, "weg", "und neuer Stand (auf dem Weg: ein Drittel ginge)")

-- mit den echten Regeln: ein starker Hof kann, ein Hof ohne Einnahmen nicht
setup()
f1.money = 100000
setzen({ xml = XML }, conn)
T.eq(st.wunsch.stand, "geht", "starker Hof: machbar (echte Regeln)")
T.ok(st.wunsch.rate > 0 and st.wunsch.anz >= 0, "Anzahlung und Rate gemerkt")
setup()
Bank.kunde(1, 0, 1)
f1.money = 1000
setzen({ xml = XML2 }, conn)
T.eq(st.wunsch.stand, "anfang", "ohne Einnahmen: am Anfang (echte Regeln)")
T.ok(string.find(W.zeilen(1)[3].a, "^hw_bank_") ~= nil, "ein Satz, was hilft: " .. tostring(W.zeilen(1)[3].a))

-- ------------------------------------------------------------------ Kauf erfuellt den Wunsch
setup()
steuern()
conn = Stub.newConnection(1, false)
setzen({ xml = XML }, conn)
HW.vehicles.fireBought(1, { configFileName = XML2, ownerFarmId = 1 }, 200000)
T.ok(st.wunsch ~= nil, "eine andere Maschine erfuellt nichts")
HW.vehicles.fireBought(1, { configFileName = XML, ownerFarmId = 1 }, 100000)
T.eq(st.wunsch, nil, "bar gekauft (oder gebraucht): Wunsch erfuellt")
T.eq(meldungen(conn, "hw_bank_wunsch_msg_erfuellt"), 1, "Meldung 'Wunsch erfuellt'")
setup()
f1.money = 30000
conn = Stub.newConnection(1, false)
setzen({ xml = XML }, conn)
T.ok(AktionMitKauf(1, "fz_antrag", { xml = XML, anzahlung = 20, monate = 48, cfg = {} }, conn), "auf Raten gekauft")
HW.vehicles.fireBought(1, g_currentMission.vehicleSystem.vehicles[1], 100000)
T.eq(st.wunsch, nil, "auch die Finanzierung erfuellt den Wunsch")

-- ------------------------------------------------------------------ Mod entfernt oder gesperrt
setup()
steuern()
setzen({ xml = XML }, conn)
g_storeManager.items[XML] = nil
Stub.nextMonth(1)
T.eq(st.wunsch, nil, "nicht mehr im Laden: still gestrichen"); T.eq(briefe("hw_bank_post_wunsch_weg"), 1, "Zeile in der Bankpost")
setup()
steuern()
setzen({ xml = XML }, conn)
local darf = HW.vehicles.rulesAllow
HW.vehicles.rulesAllow = function() return false end
Stub.nextMonth(1)
T.eq(st.wunsch, nil, "gesperrt: gestrichen")
T.ok(not setzen({ xml = XML }, conn), "gesperrte Maschine laesst sich nicht merken")
HW.vehicles.rulesAllow = darf

-- ------------------------------------------------------------------ Speichern, Laden, Abgleich
setup()
steuern()
setzen({ xml = XML }, conn)
local alt = st.wunsch
local h = createXMLFile("t", "wunsch.xml", "hw")
B.onSave(h, "hw.bank")
B.onLoad(h, "hw.bank", B.SAVE_VERSION)
st = B.farms[1]
T.ok(st.wunsch ~= nil and st.wunsch.xml == alt.xml and st.wunsch.stand == alt.stand and st.wunsch.preis == alt.preis, "Speichern und Laden")
local leer = createXMLFile("t", "alt.xml", "hw")
local neu = { wunsch = { xml = "x" } }
W.load(leer, "hw.k", neu)
T.eq(neu.wunsch, nil, "alter Spielstand: kein Wunsch")
setXMLString(leer, "hw.k#wunsch", "kaputt")
W.load(leer, "hw.k", neu)
T.eq(neu.wunsch, nil, "kaputte Daten brechen nichts")

-- ------------------------------------------------------------------ Menue und Laden
T.ok(HW.shop.provider.wunsch ~= nil and HW.shop.provider.wunsch.aktion == "wunsch_setzen", "der Knopf im Laden ist angemeldet")
local seite = false
for _, s in ipairs(HW.menu.collect(1)) do
    if s.key == "bank:wunsch" then seite = s.reiter == "bank" and #s.rows == 3 end
end
T.ok(seite, "Abschnitt auf der Seite 'Bank und Vertraege'")
