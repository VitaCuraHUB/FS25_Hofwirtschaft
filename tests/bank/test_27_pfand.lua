-- Bank: Startpakete, Pfand und Insolvenz (BankPfand.lua). Testdaten aus gruender_attrappe.lua.
loadFileFn(MOD_ROOT .. "tests/bank/gruender_attrappe.lua")
local setup, waehle, darl, vertrag, maschine, monate, sauber = Gr.setup, Gr.waehle, Gr.darl, Gr.vertrag, Gr.maschine, Gr.monate, Gr.sauber
local brief = Gr.brief

local function zug(wert, id)
    return maschine(wert, id, 1, { spec_motorized = {}, spec_drivable = {},
        getAttacherJoints = function() return {} end })
end
local function hat(v)
    for _, x in ipairs(g_currentMission.vehicleSystem.vehicles) do
        if x == v then return true end
    end
    return false
end
local function lage()
    setup()
    for i = 1, 40 do g_farmlandManager.besitz[i] = nil end
    T.ok(waehle("klein"), "klein")
    for _, e in ipairs(darl().et) do e.nach = 100 end
end
local function ziehen()
    local alt = HW.vehicles.remove
    HW.vehicles.remove = function(v)
        for i, x in ipairs(g_currentMission.vehicleSystem.vehicles) do
            if x == v then table.remove(g_currentMission.vehicleSystem.vehicles, i) return true end
        end
        return false
    end
    HW.vehicles.verwertbar = function(v) return v.ownerFarmId == 1 end
    HW.vehicles.istZugfahrzeug = function(v) return v.spec_motorized ~= nil end
end

-- ------------------------------------------------------------------ Pfand: erst Maschinen, nie der letzte Traktor
lage(); ziehen()
local t = zug(30000, "traktor")
local g1, g2 = maschine(4000, "g1"), maschine(9000, "g2")
g_farmlandManager.besitz[3], g_farmlandManager.besitz[4] = 1, 1
st.mahn.stufe = 4
vertrag().rueck = 1500
T.ok(D.pfaende(1, st), "etwas geholt")
T.ok(not hat(g1) and hat(g2) and hat(t), "die kleinste Sache, die den Rueckstand deckt")
T.eq(vertrag().rueck, 0, "Rueckstand bezahlt")
vertrag().rueck = 99000
T.ok(D.pfaende(1, st), "naechste"); T.ok(not hat(g2) and hat(t), "Maschine vor Land")
vertrag().rueck = 99000
local alt = BtrGame
BtrGame = { pachtVertraege = function() return { { farmlandId = 3 } } end }
T.ok(D.pfaende(1, st), "jetzt Land"); T.eq(g_farmlandManager.besitz[4], nil, "Flaeche weg")
T.eq(g_farmlandManager.besitz[3], 1, "gepachtete bleibt"); T.ok(hat(t), "letzter Traktor bleibt")
T.ok(brief("hw_bank_gr_post_pfand") ~= nil, "Brief")
T.ok(not D.pfaende(1, st), "nichts mehr")
BtrGame = alt
T.ok(D.pfandLand(1)[1] ~= nil, "ohne Pacht waere sie Pfand")
g_farmlandManager:getFarmlandById(3).defaultFarmProperty = true
T.eq(#D.pfandLand(1), 0, "Hofplatz nie")
g_farmlandManager:getFarmlandById(3).defaultFarmProperty = nil
local o = Gr.gebaeude({ farmlandId = 3 })
T.eq(#D.pfandLand(1), 0, "bebaute Flaeche nie")
sauber("pfand")

-- ------------------------------------------------------------------ Vorwarnung, Insolvenz, Pfaendung, Befreiung
lage(); ziehen()
local letzter = zug(30000, "traktor")
st.mahn.stufe = 4
vertrag().rueck = 2000
local monat = HW.month()
D.pfandMonat(1, st, monat, false); T.eq(darl().pleite, nil, "ohne Spieler nichts")
D.pfandMonat(1, st, monat, true)
T.ok(brief("hw_bank_gr_post_pleite_bald") ~= nil, "ein Monat Vorwarnung"); T.eq(darl().stand, "offen", "noch nicht")
f1.money = 10000
local schuld = vertrag().rest
D.pfandMonat(1, st, monat + 1, true)
T.eq(darl().stand, "insolvent", "Verfahren"); T.ok(not hat(letzter), "auch der letzte Traktor geht")
T.eq(f1.money, 25000, "Neuanfang mit 25.000"); T.eq(#st.fz, 0, "Vertraege zu")
T.eq(darl().ins.schuld, schuld - 15000, "Schuld minus Erloes")
T.ok(B.akte.sperre(st), "kein neuer Kredit"); T.ok(D.offeneSache(st), "keine Ueberweisungen")
T.ok(not waehle("klein"), "nie wieder ein Paket")
local rest = darl().ins.schuld
Stub.save(); setup({ keepFiles = true, welt = "alt" })
T.eq(darl().stand, "insolvent", "geladen"); T.eq(darl().ins.schuld, rest, "Schuld geladen")
-- Jahreskonto: je 12 aktive Monate alles ueber 96.000, Zukauf abgezogen
Gr.buche(120000, "harvestIncome"); Gr.buche(-4000, "newAnimalsCost")
monate(11)
T.eq(darl().ins.bezahlt, 0, "erst nach einem Jahr")
f1.money = 1000
monate(1)
T.eq(darl().ins.bezahlt, 1000, "eingezogen, was da ist"); T.eq(darl().ins.offen, math.min(19000, darl().ins.offen), "Rest offen")
T.ok(darl().ins.offen > 0, "nichts verfaellt"); T.ok(brief("hw_bank_gr_post_jahr") ~= nil, "Brief")
f1.money = 100000
monate(1)
T.eq(darl().ins.bezahlt, math.min(20000, rest), "das Offene kommt nach")
darl().ins.schuld, darl().ins.bezahlt, darl().ins.monate, darl().ins.offen = 50000, 0, 35, 9000
f1.money = 2000
monate(1)
T.eq(darl().stand, "insolvent", "nach 36 Monaten noch offen: bleibt"); T.eq(darl().ins.offen, 7000, "Rest")
f1.money = 100000; monate(1)
T.eq(darl().stand, "befreit", "dann frei"); T.ok(brief("hw_bank_gr_post_befreit") ~= nil, "Brief")
T.ok(not B.akte.sperre(st), "Sperre weg"); T.ok(not D.offeneSache(st), "frei")
T.ok(not waehle("klein"), "auch danach kein Paket")
-- frueher frei, wenn alles bezahlt ist
darl().stand, darl().ins = "insolvent", { schuld = 3000, bezahlt = 0, monate = 11, ein = 0, aus = 0, jahr = 0, offen = 0 }
Gr.buche(150000, "harvestIncome"); monate(1)
T.eq(darl().stand, "befreit", "alles bezahlt"); T.eq(darl().ins.bezahlt, 3000, "nicht mehr als die Schuld")

-- ------------------------------------------------------------------ 1.2.0 (S3): Pfand erst, wenn wieder jemand da war
lage(); ziehen()
local t3 = zug(30000, "traktor3")
local g3 = maschine(4000, "g3")
st.mahn.stufe, st.mahn.weg = 4, 5
vertrag().rueck = 1500
D.pfandMonat(1, st, HW.month(), false)
T.ok(hat(g3), "S3: ohne Besuch holt die Bank kein Pfand")
st.mahn.weg = 12
D.pfandMonat(1, st, HW.month(), false)
T.ok(not hat(g3) and hat(t3), "nach zwoelf Monaten ohne Besuch doch")
