-- Modul Richtlinien gegen den Vertrag: Anmeldung, feste IDs, Texte, Einstellungen, Zeilen der Tabelle R1
local function setup(o)
    o = o or {}
    o.rl = true
    reloadMod(o)
end

setup()
T.ok(HW.modules.rl ~= nil, "Modul rl ist angemeldet")
T.eq(HW.moduleStatus.rl, "an", "Modul rl ist an (RedTape da)")
Stub.start()
T.ok(T.logHas("Richtlinie 1002/1003/1004/1006 registriert (Server)"), "Log: Richtlinien registriert")
for _, id in ipairs({ 1002, 1003, 1004, 1006 }) do
    local e = Stub.RT.RTPolicies[id]
    T.ok(e ~= nil and not e.hwPlaceholder, "Richtlinie " .. id .. " ist eingetragen und kein Platzhalter")
end
T.eq(HWIds.get("RL_R2_DUENGEOBERGRENZE"), 1002, "feste ID R2")
T.eq(Stub.RT.RTPolicySystem.DESIRED_POLICY_COUNT, 14, "Platz fuer 10 Originale und 4 eigene")
for _, b in ipairs({ "R1", "R2", "R3", "R4", "R6" }) do T.ok(HW.settings.isOn(b), "Baustein " .. b .. " an") end

-- Einstellungen sind angemeldet und lesbar
T.eq(HW.settings.get("R3", "minHa"), 30, "R3 ab 30 ha")
T.eq(HW.settings.get("R3", "minArten"), 3, "R3 3 Arten")
T.eq(HW.settings.get("R3", "maxAnteilProzent"), 75, "R3 75 Prozent")
T.eq(HW.settings.get("R4", "maxNacktProzent"), 40, "R4 40 Prozent")
T.eq(HW.settings.get("R6", "schadenProzent"), 50, "R6 50 Prozent")
T.eq(HW.settings.get("R6", "minPreis"), 20000, "R6 ab 20000")
T.eq(HW.settings.get("R6", "bussgeldMax"), 2500, "R6 Bussgeld hoechstens 2500")
T.eq(HW.settings.get("R6", "jahresDeckel"), 10000, "R6 Jahresdeckel 10000")
T.eq(HW.settings.get("R2", "bussgeld"), 0, "R2 startet ohne Bussgeld (Punkte-Richtlinie)")
T.eq(HW.settings.get("R1", "achtungProzent"), 80, "Achtung ab 80 Prozent")

-- Texte: jeder Schluessel aus dem Code steht in rl_de.xml und rl_en.xml
local function lies(pfad)
    local f = io.open(pfad, "rb")
    if f == nil then return nil end
    local s = f:read("*a")
    f:close()
    return s
end
local de = lies(MOD_ROOT .. "l10n/parts/rl_de.xml")
local en = lies(MOD_ROOT .. "l10n/parts/rl_en.xml")
T.ok(de ~= nil and en ~= nil, "Textdateien da")
local fehlt = {}
local dyn = { "hw_rl_a_tiere", "hw_rl_a_acker", "hw_rl_a_mist", "hw_rl_a_wald", "hw_rl_a_maschinen" }
for _, b in ipairs({ "r2", "r3", "r4", "r6" }) do
    dyn[#dyn + 1] = "hw_rl_" .. b .. "_name"
    dyn[#dyn + 1] = "hw_rl_" .. b .. "_desc"
    dyn[#dyn + 1] = "hw_rl_" .. b .. "_report"
end
local keys = {}
for _, k in ipairs(dyn) do keys[k] = true end
for _, datei in ipairs({ "HWRichtlinien", "RLRechnen", "RLStatus", "RLTexte", "RLDaten", "RLRichtlinien", "RLAmt", "RLGruppen" }) do
    local src = lies(MOD_ROOT .. "scripts/richtlinien/" .. datei .. ".lua")
    for k in string.gmatch(src, "\"(hw_rl_[a-z0-9_]+)\"") do
        if k ~= "hw_rl_" and k ~= "hw_rl_a_" then keys[k] = true end
    end
end
local n = 0
for k in pairs(keys) do
    n = n + 1
    if not string.find(de, 'name="' .. k .. '"', 1, true) then fehlt[#fehlt + 1] = "de:" .. k end
    if not string.find(en, 'name="' .. k .. '"', 1, true) then fehlt[#fehlt + 1] = "en:" .. k end
end
T.ok(n > 80, "mehr als 80 Textschluessel im Code (" .. n .. ")")
T.eq(table.concat(fehlt, ","), "", "alle Textschluessel haben de und en")
-- und umgekehrt: keine ungenutzten Schluessel in de
local unused = {}
for k in string.gmatch(de, 'name="(hw_rl_[a-z0-9_]+)"') do
    if not keys[k] and not keys[(string.gsub(k, "_kurz$", ""))] then unused[#unused + 1] = k end
end
T.eq(table.concat(unused, ","), "", "keine ungenutzten Textschluessel")

-- Zeilen der Tabelle R1 fuer einen Hof ohne alles
setup()
Stub.start()
local rows, m = HW.rl.zeilenFuer(1)
T.eq(#rows, 14, "14 Zeilen (10 RedTape, 4 eigene)")
local byNr = {}
for _, z in ipairs(rows) do byNr[z.nr] = z end
for nr = 1, 14 do
    local z = byNr[nr]
    T.ok(z ~= nil and z.status == "nicht", "Hof ohne alles: Richtlinie " .. nr .. " nicht betroffen")
    local t = HW.rl.zeileText(z, HW.month())
    T.ok(string.len(t.warum) > 10 and string.sub(t.warum, 1, 7) ~= "nicht b", "Warum erklaert, ohne den Status zu wiederholen (" .. nr .. "): " .. t.warum)
    T.ok(t.ausloeser ~= "" and not string.find(t.ausloeser, "Missing", 1, true), "Ausloeser lesbar (" .. nr .. "): " .. t.ausloeser)
    T.ok(not string.find(t.warum, "Missing", 1, true), "Warum ohne fehlenden Text (" .. nr .. ")")
end
T.eq(byNr[3].ausloeser[1], "hw_rl_a_tiere", "Tiere: Ausloeser")
T.eq(byNr[8].ausloeser[1], "hw_rl_a_mist", "Mist: Ausloeser")
T.eq(byNr[3].warum[1], "hw_rl_w_tiere_nicht", "Warum ohne Tiere")

-- Hof mit Tieren: Zeilen 3 bis 7 und 9 aktiv, Mist nur bei Mist
Stub.rl.addStall(1, 12)
Stub.rl.addStall(1, 8)
rows = HW.rl.zeilenFuer(1)
byNr = {}
for _, z in ipairs(rows) do byNr[z.nr] = z end
for _, nr in ipairs({ 3, 4, 5, 6, 7, 9 }) do T.eq(byNr[nr].status, "aktiv", "mit Tieren: Richtlinie " .. nr .. " gilt") end
T.eq(byNr[8].status, "nicht", "Mist-Richtlinie gilt nicht ohne Mist")
T.ok(string.find(HW.rl.text(byNr[3].warum), "Tiere: 20, St", 1, true) ~= nil, "Warum nennt Tiere und Staelle: " .. HW.rl.text(byNr[3].warum))
Stub.rl.farm(1).currentManureLevel = 3000
rows = HW.rl.zeilenFuer(1)
byNr = {}
for _, z in ipairs(rows) do byNr[z.nr] = z end
T.eq(byNr[8].status, "aktiv", "Mist auf dem Hof: Mist-Richtlinie gilt auch ohne Tiere-Regel")
Stub.rl.farm(1).currentManureLevel = 4500
rows = HW.rl.zeilenFuer(1)
byNr = {}
for _, z in ipairs(rows) do byNr[z.nr] = z end
T.eq(byNr[8].status, "achtung", "Mist ueber 80 Prozent der Grenze: Achtung")
Stub.rl.farm(1).currentManureLevel = 6000
rows = HW.rl.zeilenFuer(1)
byNr = {}
for _, z in ipairs(rows) do byNr[z.nr] = z end
T.eq(byNr[8].droht, 5000, "Mist ueber der Grenze: 5000 Euro drohen")
T.eq(byNr[8].naechste, 5, "Mist: naechste Pruefung im Mai (Monat 5)")

-- Zaehler im laufenden Monat: Achtung und Droht
Stub.rl.farm(1).monthlyEmptyStrawCount = 5
rows = HW.rl.zeilenFuer(1)
byNr = {}
for _, z in ipairs(rows) do byNr[z.nr] = z end
T.eq(byNr[3].status, "achtung", "Strohverstoesse im Monat: Achtung")
T.eq(byNr[3].droht, 0, "erster Verstoss-Monat: nur Verwarnung, 0 Euro")
Stub.RT.RTPolicySystem.warnings = { { farmId = 1, policyIndex = 3, warningCount = 1 } }
rows = HW.rl.zeilenFuer(1)
byNr = {}
for _, z in ipairs(rows) do byNr[z.nr] = z end
T.eq(byNr[3].droht, 250, "nach Verwarnung: 5 x 50 Euro")
T.ok(string.find(HW.rl.text(byNr[3].stand), "in diesem Monat: 5 ", 1, true) ~= nil and string.find(HW.rl.text(byNr[3].stand), "Verwarnungen: 1 von 1", 1, true) ~= nil, "Stand lesbar: " .. HW.rl.text(byNr[3].stand))

-- eigene Richtlinien in der Tabelle
setup()
Stub.start()
Stub.rl.addAcker(1, 3, 10, { [3] = "WHEAT", [4] = "WHEAT" }, { "WHEAT", "WHEAT" })
rows = HW.rl.zeilenFuer(1)
byNr = {}
for _, z in ipairs(rows) do byNr[z.nr] = z end
T.eq(byNr[1].status, "achtung", "Fruchtwechsel: zweimal Weizen -> Achtung")
T.eq(byNr[1].drohtPunkte, -200, "Fruchtwechsel: 200 Punkte drohen")
T.eq(byNr[11].status, "aktiv", "R2 gilt mit Acker")
T.eq(byNr[12].status, "nicht", "R3 gilt nicht unter 30 ha")
Stub.rl.addAcker(1, 4, 21, { [3] = "WHEAT" }, {})
Stub.rl.keineEinfuehrung()
rows = HW.rl.zeilenFuer(1)
byNr = {}
for _, z in ipairs(rows) do byNr[z.nr] = z end
T.eq(byNr[12].status, "achtung", "R3 gilt ab 30 ha, nur eine Fruchtart: Achtung")
T.eq(byNr[12].drohtPunkte, -30, "R3: 30 Punkte drohen")
T.eq(byNr[12].droht, 0, "R3: im ersten Verstossjahr kein Bussgeld")
T.ok(string.find(HW.rl.text(byNr[12].stand), "1 von 3", 1, true) ~= nil, "R3-Stand nennt x von 3: " .. HW.rl.text(byNr[12].stand))
