-- btr V4: Inflation, Leitzins, Wirtschaftsnachricht
local gesendet
local function neu(o)
    reloadMod(o or {})
    Stub.start()
    Stub.einfuehrungAus()
    Stub.fuhrpark()
    gesendet = {}
    HW.net.sendNotice = function(farmId, stufe, key, args) gesendet[#gesendet + 1] = { farmId = farmId, stufe = stufe, key = key, args = args } end
    HWBtr.Infl.rng = function() return 0.5 end
end
local function zumJanuar() g_currentMission.environment.currentPeriod = 10 end

neu()
T.near(HW.index(), 1.0, "Start: Preisniveau 1,0")
Stub.bcLeitzins(3.75)
HW.settings.set("V1", "ereignisChance", 0)
zumJanuar(); Stub.nextMonth(1)
T.near(HW.index(), 1.02, "Januar: Preisniveau +2 %")
T.eq(HWBtr.Z.global.inflationJahr, HW.yearOf(), "Jahr gemerkt"); T.near(HWBtr.Z.global.rate, 2.0, "Rate gemerkt"); T.near(HWBtr.Z.global.leitzins, 3.75, "Leitzins aus BankCredit gelesen")
T.ok(T.logHas("Preisniveau jetzt 1.0200"), "Faktor steht im Log")
T.ok(T.logHas("Januar: Inflation 2,0 %"), "Inflation im Log")
-- Nachricht an jeden Hof, einmal
local hof1, hof2 = 0, 0
for _, n in ipairs(gesendet) do
    if n.key == "hw_btr_nachricht_inflation" then
        if n.farmId == 1 then hof1 = hof1 + 1 end
        if n.farmId == 2 then hof2 = hof2 + 1 end
        T.eq(n.stufe, "hinweis", "Wirtschaftsnachricht ist eine ruhige Einblendung (Stufe hinweis, Vertrag v3)")
        local text = string.format(g_i18n:getText(n.key, "FS25_Hofwirtschaft"), unpack(n.args))
        T.ok(string.find(text, "2,0 %", 1, true) ~= nil and string.find(text, "3,75 %", 1, true) ~= nil, "Text nennt Preise und Leitzins: " .. text)
    end
end
T.eq(hof1, 1, "Nachricht an Hof 1"); T.eq(hof2, 1, "Nachricht an Hof 2")
-- zweiter Lauf im selben Jahr: nichts
HWBtr.Infl.jahreslauf(HW.month())
T.near(HW.index(), 1.02, "kein zweites Mal im selben Jahr")
-- naechstes Jahr
local nachrichten = #gesendet
zumJanuar(); Stub.nextMonth(12)
Stub.nextMonth(1)
T.near(HW.index(), 1.0404, "naechster Januar: noch einmal +2 %")

-- Beitraege der Hofwirtschaft wachsen mit: Lohn und Praemie
neu()
HW.settings.set("V1", "ereignisChance", 0)
HW.plan.set(1, "btr_versicherung", "basis")
zumJanuar(); Stub.nextMonth(1)
local f = HWBtr.Z.farms[1]
T.eq(f.jahrespraemie, 3060, "Januar: Praemie 3.000 x 1,02")
local farm = g_farmManager:getFarmById(1)
local vorher = farm.money
g_currentMission:addMoney(-1000, 1, MoneyType.AI, true, true)
T.near(farm.money, vorher - 2040, "Helferlohn 1.000 x 2,0 x 1,02")

-- keine Eingriffe in Verkaufspreise: nur HW.index veraendert sich, Ernteerloese bleiben
neu()
farm = g_farmManager:getFarmById(1)
zumJanuar(); Stub.nextMonth(1)
vorher = farm.money
g_currentMission:addMoney(5000, 1, MoneyType.HARVEST_INCOME, true, true)
T.near(farm.money, vorher + 5000, "Ernteeinnahmen laufen nach dem Januar unveraendert durch (keine Preiseingriffe)")
g_currentMission:addMoney(-777, 1, MoneyType.SHOP_VEHICLE_BUY, true, true)
T.near(farm.money, vorher + 5000 - 777, "Fahrzeugkaeufe unveraendert")

-- Leitzins unbekannt (BankCredit ohne rateModel): andere Nachricht, kein Fehler
neu()
zumJanuar(); Stub.nextMonth(1)
local ohne = 0
for _, n in ipairs(gesendet) do if n.key == "hw_btr_nachricht_inflation_ohne" then ohne = ohne + 1 end end
T.eq(ohne, 2, "ohne Leitzins: Nachricht ohne Zinsangabe")
-- ohne BankCredit
neu({ bc = false })
zumJanuar(); Stub.nextMonth(1)
T.near(HW.index(), 1.02, "ohne BankCredit: Inflation laeuft trotzdem")

-- Schwankung: Wurf 0 -> 1,5 %, Wurf 1 -> 2,5 %
neu()
HWBtr.Infl.rng = function() return 0 end
zumJanuar(); Stub.nextMonth(1)
T.near(HW.index(), 1.015, "unterer Wurf: +1,5 %")
neu()
HWBtr.Infl.rng = function() return 0.999 end
zumJanuar(); Stub.nextMonth(1)
T.near(HW.index(), 1.025, "oberer Wurf: +2,5 %")
-- Band 0..4
neu()
HW.settings.set("V4", "inflationProzent", 4); HW.settings.set("V4", "inflationSchwankung", 2)
HWBtr.Infl.rng = function() return 1 end
zumJanuar(); Stub.nextMonth(1)
T.near(HW.index(), 1.04, "nie ueber 4 %")
T.near(HW.settings.get("V4", "inflationProzent"), 4, "Einstellung hoechstens 4")
HW.settings.set("V4", "inflationProzent", 9)
T.near(HW.settings.get("V4", "inflationProzent"), 4, "Einstellung wird auf 4 gekappt")

-- V4 aus: Preisniveau bleibt
neu()
HW.settings.setOn("V4", false)
zumJanuar(); Stub.nextMonth(1)
T.near(HW.index(), 1.0, "V4 aus: kein Preisniveau-Sprung")
T.eq(#gesendet, 0, "V4 aus: keine Nachricht")

-- nur im Januar
neu()
Stub.nextMonth(5)
T.near(HW.index(), 1.0, "Maerz bis August: kein Preisniveau-Sprung")

-- Kern: Preisniveau reist zum Client und ins Spielstandabbild
neu()
zumJanuar(); Stub.nextMonth(1)
Stub.save()
local gespeichert = VFS["save/savegame9/hofwirtschaft.xml"]
T.ok(tostring(gespeichert["hofwirtschaft.core#index"]) == "1.020000", "Preisniveau wird gespeichert")
