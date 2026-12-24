-- Andere Karten haben andere Saat- und Erntezeiten: das Programm "Kultur des Jahres" muss den Kalender der Karte nehmen
reloadMod{ rt = true }
Stub.start()

-- ft wie im Spiel: Periode 1 = Maerz
local function frucht(name, saat, ernte, extra)
    local s, e = {}, {}
    for _, p in ipairs(saat) do s[p] = true end
    for _, p in ipairs(ernte) do e[p] = true end
    local ft = { name = name, allowsSeeding = true, fillType = { title = name },
        getIsPlantableInPeriod = function(_, _, p) return s[p] == true end,
        getIsHarvestableInPeriod = function(_, _, p) return e[p] == true end }
    for k, v in pairs(extra or {}) do ft[k] = v end
    return ft
end

g_currentMission.missionInfo = g_currentMission.missionInfo or {}
g_currentMission.missionInfo.growthMode = 1

local liste = {
    frucht("BARLEY", { 7, 8 }, { 3, 4 }),             -- Wintergerste (Schwesing): Saat Sep/Okt, Ernte Mai/Juni
    frucht("SUMMERBARLEY", { 1, 2 }, { 4, 5 }),       -- Saat Maerz/April, Ernte Juni/Juli
    frucht("RYE", { 7, 8 }, { 4, 5 }),
    frucht("WHEAT", { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 }, { 5, 6 }),     -- Pallegney: ganzjaehrig saebar
    frucht("NIEMALS", {}, { 4 }),
    frucht("ZWISCHEN", { 1, 2 }, { 4 }, { isCatchCrop = true }),
}
g_fruitTypeManager.fruitTypes, g_fruitTypeManager.nameToFruitType = liste, {}
for _, ft in ipairs(liste) do g_fruitTypeManager.nameToFruitType[ft.name] = ft end

local pool = table.concat(PG.kulturPoolSpiel(), ",")
T.eq(pool, "BARLEY,RYE,SUMMERBARLEY,WHEAT", "Pool: ohne Zwischenfrucht und ohne nie saebare Frucht")

local info = PG.kulturInfo("BARLEY")
T.eq(info.ernte, 5, "Wintergerste: Maschine ab Mai"); T.eq(info.saatEnde, 10, "Wintergerste: Saat bis Oktober")
T.eq(info.maschine, "drescher", "Maschine bleibt Drescher")
info = PG.kulturInfo("SUMMERBARLEY")
T.eq(info.ernte, 6, "Sommergerste: Ernte ab Juni"); T.eq(info.saatEnde, 4, "Sommergerste: Saat bis April")
T.eq(PG.kulturInfo("RYE").saatEnde, 10, "Roggen (nicht in der Tabelle): Saat bis Oktober")
info = PG.kulturInfo("WHEAT")
T.eq(info.saatEnde, 10, "ganzjaehrig saebar: Fenster wie in der Tabelle"); T.eq(info.ernte, 7, "Ernte ab Juli (Periode 5)")

-- Suedhalbkugel: Erntezeitraum ueber den Dezember/Januar hinweg
T.eq(PGR.kalender("WHEAT", { [8] = true }, { [12] = true, [1] = true, [2] = true }).ernte, 1, "Ernte ueber den Jahreswechsel")
T.eq(PGR.kalender("MAIZE", nil, nil).ernte, 10, "ohne Angaben: Tabelle")

-- ohne Kalenderfunktionen (alte Attrappe) bleibt alles wie bisher
g_fruitTypeManager.nameToFruitType.OAT = { name = "OAT" }
T.eq(PG.kulturInfo("OAT").ernte, 8, "ohne Spielfunktion: Tabelle")
