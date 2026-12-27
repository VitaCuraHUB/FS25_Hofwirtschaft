-- Modul 2 (pg): Anmeldung, Programm-Katalog, Texte, Leihliste laden und pruefen, Wahrscheinlichkeiten
local GRUND = {
    { id = "L1", kategorie = "schlepper", stufen = "DCBA", datei = "vehicles/a/a.xml", mod = "FS25_testmod", marke = "FENDT", name = "Kleiner", preis = 40000 },
    { id = "L2", kategorie = "schlepper", stufen = "CBA", datei = "vehicles/a/b.xml", mod = "FS25_testmod", marke = "CLAAS", name = "Mittel", preis = 250000 },
    { id = "L3", kategorie = "drescher", stufen = "DCBA", datei = "vehicles/a/dr.xml", mod = "FS25_testmod", marke = "CLAAS", name = "Trion", preis = 329000, selbstfahrer = true,
      partner = { { mod = "FS25_testmod", datei = "vehicles/a/cutter.xml", name = "Schneidwerk", preis = 60000, fuer = "getreide" },
                  { mod = "FS25_testmod", datei = "vehicles/a/mais.xml", name = "Maisgebiss", preis = 50000, fuer = "mais" } } },
    { id = "L4", kategorie = "drescher", stufen = "BA", datei = "vehicles/a/dr2.xml", mod = "FS25_testmod", marke = "JD", name = "S790", preis = 590000, selbstfahrer = true,
      partner = { { mod = "FS25_testmod", datei = "vehicles/a/fehlt.xml", name = "Fehlt", preis = 1, fuer = "alle" } } },
}
local SHOP = { "mods/FS25_testmod/vehicles/a/a.xml", "mods/FS25_testmod/vehicles/a/b.xml", "mods/FS25_testmod/vehicles/a/dr.xml",
    "mods/FS25_testmod/vehicles/a/cutter.xml", "mods/FS25_testmod/vehicles/a/mais.xml", "mods/FS25_testmod/vehicles/a/dr2.xml" }

-- leerer Haendler: Programme sind angemeldet, die mit Leihe ruhen
reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
Stub.start()
T.eq(HW.moduleStatus.pg, "an", "Modul pg ist an")
local anzahl = 0
for _, p in ipairs(PG.PROGRAMME) do
    anzahl = anzahl + 1
    T.ok(HWIds.byId[p.id] ~= nil and HWIds.byId[p.id].modul == "pg", "feste ID aus HWIds fuer " .. p.prog)
    T.ok(HW.rt.schemes[p.id] ~= nil, "Programm registriert: " .. p.prog)
    local e = FS25_RedTape.RTSchemes[p.id]
    T.ok(e ~= nil and not e.hwPlaceholder, "Eintrag steht in RedTapes Tabelle (echt, kein Platzhalter): " .. p.prog)
    for t = 1, 4 do T.ok(e.tiers[t] ~= nil, p.prog .. " hat Stufe " .. t) end
end
T.eq(anzahl, 17, "17 Programme (Regeln 2: Saat- und Gruenland-Aufgabe dazu), P8 kommt ohne RT-Eintrag")
T.eq(FS25_RedTape.RTSchemes[HWIds.get("PG_P1_TEST_04")].selectionProbability, 0, "keine Maschine im Haendler -> Drescher-Test wird nie angeboten")
T.eq(FS25_RedTape.RTSchemes[HWIds.get("PG_P4_BLUEHSTREIFEN")].selectionProbability, 1, "P4 braucht keine Maschine")
local ok, text = HW.modules.pg.selfTest({})
T.ok(ok, "Selbsttest ohne Maschinen ist ok (Hinweis): " .. tostring(text))
T.ok(string.find(text, "keine Leihmaschine", 1, true) ~= nil, "Selbsttest nennt die fehlenden Maschinen")

-- mit Maschinen
reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
Stub.pgListe(GRUND)
Stub.pgShop(SHOP)
Stub.start()
T.ok(T.logHas("Leihmaschinen aus dem Haendler: 4"), "Liste gebaut")
T.eq(PGL.geladen, true, "geladen")
T.eq(PGL.anzahl({ "schlepper" }), 2, "zwei Schlepper gueltig")
T.eq(PGL.anzahl({ "drescher" }), 1, "ein Drescher gueltig (L4 hat keinen Partner im Shop)")
T.eq(PGL.gueltig["L4"], false, "L4 ungueltig: Partner fehlt")
T.eq(PGL.anzahl({ "schlepper" }, "D"), 1, "Stufe D: nur der Kleine")
T.eq(PGL.anzahl({ "drescher" }, "D"), 1, "Stufe D hat einen Drescher (geprueftes, gelockertes Band)")
T.ok(T.logHas("Leihmaschinen je Programm:"), "Log: gueltige Eintraege je Programm")
T.ok(T.logHas("p1_drescher=1"), "Log nennt p1_drescher=1")
T.ok(T.logHas("Stufe D: Schlepper 1, Drescher 1"), "Log je Stufe")
T.eq(FS25_RedTape.RTSchemes[HWIds.get("PG_P1_TEST_04")].selectionProbability, 1, "Drescher-Test wird angeboten")
T.eq(FS25_RedTape.RTSchemes[HWIds.get("PG_P1_TEST_05")].selectionProbability, 0, "Hackfrucht-Test: leer -> 0")
T.eq(FS25_RedTape.RTSchemes[HWIds.get("PG_P2_AUFLAGE_02")].selectionProbability, 1, "Erntetechnik-Dauertest hat einen Drescher")
ok, text = HW.modules.pg.selfTest({})
T.ok(ok and string.find(text, "4 Leihmaschinen", 1, true) ~= nil, "Selbsttest ok: " .. tostring(text))

-- Pfade: je Wahl der passende Vorsatz
local pfade, namen, fehlt = PGL.pfade(PGL.byId.L3)
T.eq(#pfade, 2, "Drescher + Schneidwerk"); T.ok(not fehlt, "nichts fehlt"); T.eq(namen[2], "Schneidwerk", "Partnername")
pfade = PGL.pfade(PGL.byId.L3, "MAIZE"); T.eq(pfade[2], "mods/FS25_testmod/vehicles/a/mais.xml", "Mais -> Maisgebiss")
T.eq(PGL.preis(PGL.byId.L3), 389000, "Preis Drescher + Schneidwerk"); T.eq(PGL.preis(PGL.byId.L3, "MAIZE"), 379000, "Preis mit Maisgebiss")
T.ok(PGL.kannFrucht(PGL.byId.L3, "MAIZE"), "L3 erntet Mais"); T.ok(PGL.kannFrucht(PGL.byId.L3, "BARLEY"), "L3 erntet Gerste")
T.ok(not PGL.kannFrucht(PGL.byId.L3, "SUGARBEET"), "L3 erntet keine Rueben")

-- eine alte leihliste.xml im modSettings-Ordner wird nicht gelesen
reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
VFS[getUserProfileAppPath() .. "modSettings/FS25_Hofwirtschaft/leihliste.xml"] = "KAPUTT"
local okStart, err = pcall(Stub.start)
T.ok(okStart, "alte Leihliste: Start ohne Fehler " .. tostring(err))
T.ok(not T.logHas("unlesbar"), "die alte Datei wird nicht angefasst")

-- alle Texte, die der Code verwendet, gibt es auf deutsch UND englisch (Build prueft zusaetzlich beide Dateien)
local function leseTexte(pfad)
    local f = io.open(MOD_ROOT .. pfad, "rb")
    if f == nil then return nil end
    local s = f:read("*a")
    f:close()
    local set = {}
    for k in string.gmatch(s, 'name="([^"]+)"') do set[k] = true end
    return set
end
local de, en = leseTexte("l10n/parts/pg_de.xml"), leseTexte("l10n/parts/pg_en.xml")
for k in pairs(leseTexte("l10n/parts/pgl_de.xml") or {}) do if de then de[k] = true end end
for k in pairs(leseTexte("l10n/parts/pgl_en.xml") or {}) do if en then en[k] = true end end
if de == nil then
    T.ok(true, "Textdateien im Test nicht lesbar (io fehlt) - Build prueft sie")
else
    for _, p in ipairs(PG.PROGRAMME) do
        for _, s in ipairs({ "name", "beschr", "auflage", "folge", "bericht" }) do
            T.ok(de[PG.textSchluessel(p, s)] and en[PG.textSchluessel(p, s)], "Text vorhanden: " .. PG.textSchluessel(p, s))
        end
    end
    for _, s in ipairs({ "name", "beschr" }) do T.ok(de["hw_pg_p8_zuschuss_" .. s] and en["hw_pg_p8_zuschuss_" .. s], "P8-Text: " .. s) end
    local fehlende = {}
    for _, datei in ipairs({ "scripts/programme/PGLogik.lua", "scripts/programme/PGProgramme.lua", "scripts/programme/HWProgramme.lua",
        "scripts/programme/PGLeihbuch.lua", "scripts/programme/PGAufgaben.lua" }) do
        local f = io.open(MOD_ROOT .. datei, "rb")
        local s = f:read("*a"); f:close()
        for k in string.gmatch(s, '"(hw_pgl?_[%w_]+)"') do
            if k ~= "hw_pg_" and k ~= "hw_pgl_" and not de[k] then fehlende[k] = true end
        end
    end
    local liste = {}
    for k in pairs(fehlende) do liste[#liste + 1] = k end
    table.sort(liste)
    T.eq(table.concat(liste, ","), "", "jeder im Code benutzte Textschluessel steht in pg_de.xml")
end
