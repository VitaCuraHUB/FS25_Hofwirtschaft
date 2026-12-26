-- Tempo 2 Monate je Abend: Kundenalter 0,0,4,8,16, alte Einstellungsdatei, Vertragsziele aus dem Spielstand, Messzeile
reloadMod{ bank = true }
Stub.start()
local B, Q, S = HWBank, HWBankBonitaet, HW.settings
local alter = B.akte.p().alter
T.eq(table.concat(alter, ","), "0,0,4,8,16", "Kundenalter je Stufe")

-- Einstellungsdatei mit den alten, nie veraenderten Vorgaben: die neuen gelten; ein geaenderter Wert bleibt
local d3 = S.declared["B6|bon_alter3"]
T.eq(d3.vorgabe, 4, "Vorgabe solide")
S.set("B6", "bon_alter3", 4)
local _, pfad = S.path()
local function datei(baustein, name, wert, vorgabe)
    d3.vorgabe = vorgabe
    S.set(baustein, name, wert)
    d3.vorgabe = 4
    S.load()
    return S.get(baustein, name)
end
T.eq(datei("B6", "bon_alter3", 6, 6), 4, "alte Vorgabe in der Datei: neue gilt")
T.eq(datei("B6", "bon_alter3", 10, 6), 10, "selbst geaenderter Wert bleibt")
S.set("B6", "bon_alter3", 4)

-- Messzeile: echte Minuten mit Spielern je Hof, ueberlebt Speichern und Laden
local st = B.hof(1)
local alt = g_currentMission.connectionsToPlayer
g_currentMission.connectionsToPlayer = { a = { farmId = 1 }, b = { farmId = 1 } }
for _ = 1, 3 do B.darlehen.spielMinute() end
g_currentMission.connectionsToPlayer = {}
B.darlehen.spielMinute()
g_currentMission.connectionsToPlayer = alt
T.eq(st.spielMin, 3, "je Minute einmal je Hof, leer zaehlt nicht")
local xml = createXMLFile("t", "tempo.xml", "w")
B.onSave(xml, "w.bank")
B.onLoad(xml, "w.bank", B.SAVE_VERSION)
T.eq(B.hof(1).spielMin, 3, "Zaehler nach dem Laden")
Stub.nextMonth()
T.ok(T.logHas("3 echte Minuten mit Spielern"), "Protokollzeile beim Monatswechsel")
T.eq(B.hof(1).spielMin, 0, "danach von vorn")

-- Laufende Startpaket-Vertraege: Ziele aus der Kopie im Spielstand, nicht live aus B.PAKETE
loadFileFn(MOD_ROOT .. "tests/bank/gruender_attrappe.lua")
Gr.setup()
T.ok(Gr.waehle("klein"), "klein gewaehlt")
local e = Gr.darl().et[1]
local vorher, nach = e.k[1].wert, e.nach
for _, def in ipairs(HWBank.PAKETE) do
    for _, liste in pairs(def.etappen) do
        for _, x in ipairs(liste) do
            x.nach = 99
            for _, k in ipairs(x.k) do k.wert = 999999 end
        end
    end
end
T.eq(Gr.darl().et[1].k[1].wert, vorher, "Ziel unveraendert")
T.eq(Gr.darl().et[1].nach, nach, "Frist unveraendert")

-- Statuswort: vor drei gemessenen Monaten "noch frueh", die Rechnung (D.wort) bleibt
local D = HWBank.darlehen
local e2, k = { id = "stichtag", s = "offen", nach = 12 }, { id = "tiere" }
T.eq(D.wortSeite({ aktiv = 2 }, e2, k, 16, 220), "hw_bank_gr_w_frueh", "zwei Monate: noch frueh")
T.eq(D.wortSeite({ aktiv = 2 }, e2, k, 220, 220), "hw_bank_gr_w_geschafft", "geschafft bleibt")
T.eq(D.wortSeite({ aktiv = 3 }, e2, k, 100, 220), D.wort({ aktiv = 3 }, e2, k, 100, 220), "ab drei Monaten wie immer")
T.ok(D.wort({ aktiv = 1 }, e2, k, 100, 220) ~= "hw_bank_gr_w_frueh", "D.wort unveraendert")
