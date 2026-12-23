-- btr: neue Vorgaben (Eichung ab-05) und je behobenem Befund ein Test (ab-10, ab-12, ab-13, Hof geloescht, ab-01)
local farm
local function neu(o)
    o = o or {}
    o.neueVorgaben = true
    reloadMod(o)
    Stub.start()
    Stub.einfuehrungAus()
    HW.settings.setOn("V4", false)
    HW.settings.set("V1", "ereignisChance", 0)
    Stub.fuhrpark()
    farm = g_farmManager:getFarmById(1)
    farm.booked = {}
end

-- ------------------------------------------------------------------ Vorgaben
neu()
T.eq(HW.settings.get("V1", "maschPromille"), 3.5, "Maschinenpraemie 3,5 Promille")
T.eq(HW.settings.get("V1", "minBasis"), 300, "Mindestpraemie 300")
T.eq(HW.settings.get("V1", "praemieTier"), 15, "je Tier 15")
T.eq(HW.settings.get("V1", "selbstbehaltBasis"), 500, "Selbstbehalt Basis 500")
T.eq(HW.settings.get("V1", "praemieHagelHa"), 55, "Hagel je ha 55")
T.eq(HWBtr.Vers.praemie(1, "basis"), 1050, "300.000 Zeitwert: 1.050 im Jahr")

-- ------------------------------------------------------------------ Folge in der Rueckfrage (Server und Spieler-PC)
neu()
local folge = HWBtr.versicherungFolge(1)
T.eq(folge.key, "hw_btr_folge_versicherung_preis", "mit Preisen")
local satz = HW.menu.cell(folge)
T.ok(string.find(satz, "%s", 1, true) == nil, "ohne offenen Platzhalter: " .. satz)
T.ok(string.find(satz, "1050 EUR", 1, true) ~= nil, "nennt die Jahrespraemie als Geld")
T.ok(string.find(HW.menu.cell(HWBtr.zahlweiseFolge()), "%s", 1, true) == nil, "Folge der Zahlweise")
local text = HWBtr.versicherungText(1)
T.ok(string.find(HW.menu.cell(text), "%s", 1, true) == nil, "Erklaertext ohne offenen Platzhalter: " .. HW.menu.cell(text))

-- ------------------------------------------------------------------ ab-10: Erneuerung im richtigen Monat, nicht bei "keine"
neu()
HW.plan.set(1, "btr_versicherung", "basis"); Stub.nextMonth(1)
local function erneuerung()
    for _, r in ipairs(HWBtr.Vers.faellig(1)) do if r.text == "hw_btr_due_erneuerung_monatlich" then return r end end
    return nil
end
local r = erneuerung()
T.ok(r ~= nil and r.monat == HWBtr.Z.farms[1].vertragBis, "Erneuerung im Monat des Laufzeitendes")
HW.plan.set(1, "btr_versicherung", "keine")
T.eq(erneuerung(), nil, "Kuendigung rechtzeitig vorgemerkt: keine Erneuerung ueber 0")

-- ------------------------------------------------------------------ ab-12: Stundensatz aus dem Spiel
neu()
g_currentMission.economyManager = g_currentMission.economyManager or {}
local alt = EconomyManager
EconomyManager = { getCostMultiplier = function() return 1.4 end }
T.eq(math.floor(HWBtr.Lohn.grundlohnStunde() + 0.5), 2520, "1.800 je Stunde mal Schwierigkeitsfaktor")
EconomyManager = alt
T.eq(HWBtr.Lohn.grundlohnStunde(), 1800, "ohne EconomyManager: Vorgabe 1.800")

-- ------------------------------------------------------------------ ab-01: Hof ohne Mitglieder ruht, Stand bleibt
neu()
HW.plan.set(1, "btr_versicherung", "basis"); Stub.nextMonth(1)
g_farmManager:getFarmById(1).players = {}
farm.booked = {}
Stub.nextMonth(2)
local summe = 0
for _, b in ipairs(farm.booked) do summe = summe + b.amount end
T.eq(summe, 0, "Hof ohne Mitglieder: keine Buchung")
T.ok(HWBtr.Z.farms[1] ~= nil, "Stand bleibt fuer die Rueckkehr erhalten")
Stub.save()
reloadMod{ keepFiles = true, neueVorgaben = true }
g_farmManager:getFarmById(1).players = {}
Stub.start()
T.ok(HWBtr.Z.farms[1] ~= nil and HWBtr.Z.farms[1].paket == "basis", "nach dem Laden noch da (reconcile loescht nur fehlende Hoefe)")

-- ------------------------------------------------------------------ Hof geloescht: Stand weg
neu()
HW.plan.set(1, "btr_versicherung", "basis"); Stub.nextMonth(1)
HW.onFarmDeleted(1)
T.eq(HWBtr.Z.farms[1], nil, "Stand des geloeschten Hofs ist weg")

-- ------------------------------------------------------------------ ab-13: Testfaelle nur in der Testversion
neu({ testVersion = false })
T.ok(not HW.isTestVersion(), "fertige Version")
T.ok(not HW.net.runAction("btr", "test", { "hagel" }, 1, true, nil), "keine Testfaelle in der fertigen Version")
