-- Orte heissen wie ihr Gebaeude auf der Karte
reloadMod{}
local JP = HW.jahr
local function geb(datei, x, z, name) return { configFileName = "data/placeables/mapUS/x/" .. datei, rootNode = { x = x, z = z }, getName = function() return name end } end
local altW, altM, altS, altI = getWorldTranslation, JP.karteStimmt, g_currentMission.placeableSystem, g_i18n.texts
getWorldTranslation = function(n) return n.x, 0, n.z end
JP.karteStimmt = function() return true end
g_i18n.texts = { hw_jp_ort_wagner = "alt", hw_jp_ort_depot = "alt", hw_jp_ort_schule = "Schule" }
g_currentMission.placeableSystem = { placeables = { geb("wagonBuilder.xml", -271, -735, "Wagonbauer"), geb("warehouseLogisticUS.xml", 900, 900, "Depot fern"), geb("grainFlourMillUS.xml", 128, 54, "") } }
T.eq(JP.ortsNamen(), 1, "nur das Gebaeude am Ort zaehlt")
T.eq(g_i18n.texts.hw_jp_ort_wagner, "Wagonbauer", "Name von der Karte")
T.eq(g_i18n.texts.hw_jp_ort_depot, "alt", "gleiche Datei weit weg: Text der Mod bleibt")
T.eq(g_i18n.texts.hw_jp_ort_schule, "Schule", "ohne Gebaeude bleibt der Text")
for ort in pairs(JP.ORT_XML) do T.ok(JP.ORTE[ort] ~= nil, "Ort gibt es: " .. ort) end
JP.karteStimmt = function() return false end
T.eq(JP.ortsNamen(), 0, "andere Karte: nichts")
JP.karteStimmt, g_currentMission.placeableSystem, g_i18n.texts, getWorldTranslation = altM, altS, altI, altW
