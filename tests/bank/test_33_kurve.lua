-- Bank 1.2.0: die Kurve (Alex, 25.12.2026: nichts geschenkt, nicht nach zwei Abenden alles finanziert, im Verhaeltnis zum Umsatz).
-- Maschinen auf Raten haben einen eigenen Deckel unter dem Gesamtschulden-Deckel; dauerndes Minus und zu hohe Kosten zaehlen dort eine Stufe tiefer.
loadFileFn(MOD_ROOT .. "tests/bank/kauf_attrappe.lua")
local B, F, Q, f1, st
local PREISE = { 15000, 40000, 80000, 120000, 160000, 200000, 250000, 300000, 400000, 600000 }
local function xml(p) return "data/vehicles/test/k" .. p .. ".xml" end
local function setup(umsatzMonat, stufe, alter)
    reloadMod({})
    Stub.start()
    B, F, Q, f1 = HWBank, HWBank.finanz, HWBankBonitaet, Bank.farm(1)
    Bank.ohneEinfuehrung()
    for _, p in ipairs(PREISE) do g_storeManager.items[xml(p)] = { xmlFilename = xml(p), price = p, name = "M" .. p, species = "vehicle" } end
    st = B.hof(1)
    Bank.kunde(1, umsatzMonat, stufe, alter)
    F.liste(1)
    f1.money = 1000000
end
local function groesste()
    local best = 0
    for _, p in ipairs(PREISE) do
        for _, a in ipairs(F.ANZAHLUNGEN) do
            for _, m in ipairs(F.LAUFZEITEN) do
                if a <= 30 then
                    local r = F.entscheide(1, st, { xml = xml(p), preis = p, wert = p * 0.85, gebraucht = false }, a, m)
                    if r.art == "zusage" and not r.ausweg then best = math.max(best, p) end
                end
            end
        end
    end
    return best
end
-- derselbe Umsatz, bessere Einstufung: mehr geht. Die Reihe muss steigen und im Verhaeltnis bleiben (20.000 im Monat)
local reihe = {}
for stufe = 1, 3 do setup(20000, stufe, 24) reihe[stufe] = groesste() end
T.ok(reihe[1] <= 120000 and reihe[1] > 0, "vorsichtig: klein (" .. reihe[1] .. ")")
T.ok(reihe[2] >= reihe[1] and reihe[2] <= 160000, "solide: mittel (" .. reihe[2] .. ")")
T.ok(reihe[3] > reihe[2] and reihe[3] <= 300000, "gut: gross (" .. reihe[3] .. ")")
-- mehr Umsatz, gleiche Einstufung: mehr geht
setup(10000, 3, 24) local wenig = groesste()
setup(40000, 3, 24) local viel = groesste()
T.ok(viel >= 2 * wenig, "vierfacher Umsatz: mindestens doppelt so grosse Maschine (" .. wenig .. " / " .. viel .. ")")
-- reine Funktionen
setup(20000, 3, 24)
local p = B.akte.p()
T.eq(Q.maschinenDeckel(240000, 3, p), 192000, "Deckel fuer Maschinen: 0,8 Jahresumsaetze bei gut")
T.ok(Q.maschinenDeckel(240000, 3, p) < Q.schuldenDeckel(240000, 3, p), "enger als der Deckel fuer alle Schulden")
T.eq(Q.maschinenDeckel(0, 1, p), p.sockelKreditMax, "ohne Umsatz bleibt der Sockel"); T.eq(Q.maschinenDeckel(240000, 0, p), 0, "kritisch: nichts")
-- nach dem Aufstieg waechst der Spielraum Punkt fuer Punkt hinein, kein Sprung
local letzter = Q.maschinenDeckel(240000, 2, p, 64.9)
T.ok(math.abs(Q.maschinenDeckel(240000, 3, p, 65) - letzter) <= 1000, "der Aufstieg selbst verdoppelt nichts")
for n = 65, 90 do
    local d = Q.maschinenDeckel(240000, 3, p, n)
    T.ok(d >= letzter and d - letzter <= 240000 * 0.04, "waechst schrittweise (" .. n .. ")")
    letzter = d
end
T.eq(letzter, 192000, "und erreicht den vollen Wert")
-- laufende Raten zaehlen gegen den Deckel, und der Grund wird genannt
local vorher = groesste()
T.ok(AktionMitKauf(1, "fz_antrag", { xml = xml(160000), anzahlung = 30, monate = 60, cfg = {} }), "160.000 mit 30 % auf Raten")
T.ok(groesste() < vorher, "danach geht weniger")
local r = F.entscheide(1, st, { xml = xml(200000), preis = 200000, wert = 170000, gebraucht = false }, 30, 60)
T.eq(r.art, "nein", "eine zweite grosse Maschine: nein"); T.eq(r.gruende[1], "schulden", "wegen der Schulden")
-- das Startpaket zaehlt zu den Gesamtschulden, aber nicht zu den Maschinen
setup(25000, 3, 24)
local ohne = B.akte.lage(1, st, Bank.mgr(), HW.month())
B.darlehen.neuerVertrag(st, 1, "Startpaket", 150000, 500, 1500, 120, 0, "", "")
local mit = B.akte.lage(1, st, Bank.mgr(), HW.month())
T.eq(mit.schulden - ohne.schulden, 150000, "Startpaket in den Gesamtschulden"); T.eq(mit.maschSchulden, ohne.maschSchulden, "aber keine Maschine")
-- dauernd im Minus oder zu hohe Kosten: fuer die Deckel eine Stufe tiefer
-- 1.2.0 Nachbesserung: es zaehlt die Lage (b.schwach), nicht ob der Noten-Deckel gegriffen hat
T.eq(B.akte.deckelStufe({ stufe = 3 }), 3, "ohne Anlass die Einstufung"); T.eq(B.akte.deckelStufe({ stufe = 3, schwach = true }), 2, "Minus oder Kosten")
T.eq(B.akte.deckelStufe({ stufe = 2, schwach = true }), 1, "auch bei solide"); T.eq(B.akte.deckelStufe({ stufe = 1, schwach = true }), 1, "nie unter vorsichtig")
T.eq(B.akte.deckelStufe({ stufe = 3, deckelGrund = "einnahmen" }), 3, "kleiner Umsatz: der Deckel haengt schon am Umsatz")
