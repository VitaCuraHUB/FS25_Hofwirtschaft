-- Befunde der zwei Pruefer: Muehle, Warenname, Stallaufgaben, Nachlass, Meldung, Etappenkarte, Stall-Spur.
loadFileFn(MOD_ROOT .. "tests/jahrdaten/lib.lua")
local frisch = L.frisch
function L.frisch()
    frisch()
    loadFileFn(MOD_ROOT .. "scripts/jahr/JPVorhaben2.lua")
    loadFileFn(MOD_ROOT .. "scripts/jahr/JPZeilen2.lua")
end
L.frisch()

-- Muehle: die drei Fuhren bleiben an der Muehle, obwohl Opa Hinrichs im Museum sitzt
local muehle = {}
do
    local hb, gg = L.hof("gross")
    loadFileFn(MOD_ROOT .. "scripts/jahr/JPOrte.lua")
    local J = HW.jahr
    g_currentMission.missionInfo = g_currentMission.missionInfo or {}
    g_currentMission.missionInfo.mapId = "MapUS"
    local merk = { getan = {}, waren = {}, baeume = {} }
    for _, kid in ipairs({ "JF_mu_gebaelk", "JF_mu_korn", "JT_mu_saecke" }) do
        local teile = JPteil(hb, kid, 50, gg, merk)
        T.ok(teile ~= false and teile ~= nil, kid .. " baubar")
        muehle[kid] = { teile = teile or {}, hb = hb }
    end
    -- Proviant ist Essen
    local teile = JPteil(hb, "JT_sb_proviant", 50, gg, merk)
    for _, t in ipairs(teile or {}) do
        if t.was == "ladung" then
            T.ok(t.waren[1] ~= "STRAW" and t.waren[1] ~= "SILAGE" and t.waren[1] ~= "DRYGRASS_WINDROW", "Proviant: " .. t.waren[1])
        end
    end
    T.ok(J.ZEILEN.JT_ballen.spaeter and J.ZEILEN.JT_werkstatt.spaeter, "Ballen und Werkstatt nur als Ersatz")
    -- auf jeder Etappe mit JT_ballen aus der Pruefung steht eine Stallaufgabe davor
    local soll = { scheune1 = { bergen = true }, sturm1 = { wege = true, angewachsen = true },
        hochwasser1 = { nacht = true }, nachbar1 = { fruehjahr = true }, sturm2 = { anzeichnen = true } }
    for _, v in ipairs(J.VORHABEN) do
        local s = soll[v.id .. v.kapitel]
        for _, e in ipairs(s ~= nil and v.etappen or {}) do
            if s[e.id] then
                local stall = false
                for _, kid in ipairs(e.tiere) do
                    local z = J.ZEILEN[kid]
                    if not z.notnagel and not z.spaeter then stall = true end
                end
                T.ok(stall, v.id .. " " .. e.id .. " Stallaufgabe")
            end
        end
        if v.id == "muehle" then
            for _, e in ipairs(v.etappen) do
                if e.id == "steine" then
                    for _, kid in ipairs(e.tiere) do T.ok(kid ~= "JT_werkstatt", "Muehlsteine: Werkstatt nicht doppelt") end
                end
            end
        end
    end
end

reloadMod{ dedicated = true }
g_currentMission.missionInfo = g_currentMission.missionInfo or {}
g_currentMission.missionInfo.mapId = "MapUS"
for kid, m in pairs(muehle) do
    HW.jahr.zurPerson(m.teile, { wer = "gemeinde" }, {}, nil, m.hb)
    local n = 0
    for _, t in ipairs(m.teile) do
        if t.art == "ort" then
            n = n + 1
            T.eq(t.station, "jp:muehle", kid .. " Stelle")
            T.eq(t.sname, "hw_jp_ort_muehle", kid .. " Name")
        end
    end
    T.ok(n >= 1, kid .. " hat eine Fuhre")
end

-- Standzeile nennt die Ware (Server: Tabelle, Spieler-PC: Text mit Leerzeichen)
reloadMod{ dedicated = true, mit = "brett" }
for _, waren in ipairs({ { "WOOL" }, "WOOL" }) do
    local c = HW.brett.standZelle({}, { art = "ort", was = "ladung", waren = waren, ziel = 900, stand = 0, sname = "Dorf" })
    T.eq(c.key, "hw_brett_s_ladungWare", "mit Ware")
    T.eq(c[3], "fillType_WOOL", "Ware")
end
for _, waren in ipairs({ { "BOARDS", "PLANKS" }, "BOARDS PLANKS" }) do
    local c = HW.brett.standZelle({}, { art = "ort", was = "ladung", waren = waren, ziel = 900, stand = 0, sname = "Dorf" })
    T.eq(c.key, "hw_brett_s_ladungWare", "mehrere Waren: alle genannt")
    T.eq(c[3].key, "hw_brett_liste2", "zwei Namen")
end

-- Nachlass, Meldung nach der Etappe, Etappenkarte, Stall-Spur, wiederholtes Vorhaben
local JP = JStub.setup{ vorStart = function() g_currentMission.missionInfo.mapId = "MapUS" end }
local s = JP.VORHABEN[1]
s.wer = "werkstatt"
s.etappen[1].freude, s.etappen[1].glueck = "rabatt", "rechnung"
JP.WERTE.glueckChance = 100
T.ok(JStub.knopf("angebot:scheune:1", "ja"), "angenommen")
T.ok(JStub.knopf("wahl:reihe:1", "wahl"), "gewaehlt")
local v = JP.hof(1).reihe
local karte = JStub.karte("etappe:reihe")
T.ok(table.concat(karte.lines, "\n"):find("!hw_jp_wer_werkstatt", 1, true) == 1, "Von: die Person steht zuerst")
T.ok(JP.bezahlen(1, "reihe"), "bezahlt")
JStub.liefereAlles(1)
local etappe, satz = false, false
for _, n in ipairs(HW.noteStore.farms[1] or {}) do
    if n.key == "hw_jp_ui_msg_etappe" then etappe = true end
    if n.key == "hw_jp_ui_msg_satz" then satz = true end
end
T.ok(etappe and not satz, "Meldung: Etappe geschafft")
JStub.monat(1)
T.eq(v.etappe, 2, "Etappe 2")
T.eq(v.rechnung.betrag, JP.runde(JP.rechnungen(JP.defVon(v), v.e)[2] * 0.75, 100), "nur der eine Nachlass")

-- Herdbuch: vor dem groessten Stall, das zweite Kapitel daneben
local altT, altD = getWorldTranslation, localDirectionToWorld
getWorldTranslation = function(n) if n == 91 then return 100, 50, 200 end return 0, 0, 0 end
localDirectionToWorld = function() return 0, 0, 1 end
JStub.hb = { staelle = { { tiere = 40, obj = { rootNode = 91 } } } }
local a = JP.spurFuer(1, { id = "herdbuch", kapitel = 1, wer = "zuchtwartin" })
T.ok(a ~= nil and a.ort == "stall" and a.x == 100 and a.z == 200 + JP.WERTE.stallVorn_m, "vor dem Stall")
local b = JP.spurFuer(1, { id = "herdbuch", kapitel = 2, wer = "zuchtwartin" })
T.eq(b.x, 102, "zweites Kapitel daneben")
local x, _, z = JP.spur.stelle({ id = "herdbuch", kapitel = 1, monat = HW.month(), spur = a })
T.ok(x == a.x and z == a.z, "Anzeige nimmt die Stall-Stelle")
getWorldTranslation, localDirectionToWorld = altT, altD

-- feste Stelle in der gemessenen Welt: nicht in der Hofmitte, nicht im Gebaeude
local o = JP.ORTE.wagner
x, _, z = JP.spur.stelle({ id = "scheune", kapitel = 1, monat = HW.month() })
T.ok(x == JP.spur.PLATZ.scheune.x and z == JP.spur.PLATZ.scheune.z, "feste Stelle am Zaun")

-- wiederholt: der juengste Durchgang zaehlt
local soll = {}
JP.spur.quellen[1]({ fertig = { { id = "scheune", kapitel = 1, monat = 1, taufe = "Alt" },
    { id = "scheune", kapitel = 1, monat = 60, taufe = "Neu" } } }, soll)
T.eq(soll["spur:scheune:1"].daten.taufe, "Neu", "Ansehen zeigt den letzten")
