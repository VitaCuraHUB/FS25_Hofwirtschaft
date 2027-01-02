-- FS25_Hofwirtschaft - Dorfbrett (Modul 6), Kuerzel "brett".
-- Drei Zettel im Monat (Feld, Tiere, Beide), in manchen Monaten ein besonderer. Eigener Motor: eigenes Abo auf den
-- Monatswechsel, eigene Zaehler. Kein Red Tape noetig.
--   BRKatalog.lua  Werte je Zettel, Voraussetzungen, Auswahl (nur Server)
--   BRLeute.lua    bekannte Gesichter aus dem Jahresprogramm: eigener Name und Satz
--   BRHof.lua      was der Hof hat (nur Server, liest das Spiel)
--   BRMotor.lua    Monatslauf, Annehmen, Zaehlen, Zahlen, Speichern (nur Server)
--   BRDorf.lua     Dorfprojekt: Material auf die Baustelle (nur Server), Zeile in Heute
--   BRAnzeige.lua  Liste "Heute", Hofchronik, Abgleich zum Spieler-PC
-- Nur ASCII. Alles im Spiel UNGETESTET.

HW.brett = {
    ID = "brett",
    s = { farms = {}, lauf = nil },     -- S: Spielstand (Abschnitt hofwirtschaft.brett)
    client = {},                        -- C: farmId -> Sicht vom Server
}

local BR = HW.brett

-- ALLE Zahlen stehen hier. Wer eine Vorgabe aendert, aendert nur diese Tabelle.
BR.WERTE = {
    -- Zettel und Fristen
    plaetze = 2,                -- normale Zettel je Monat, die der Hof annehmen kann
    plaetzeBremse = 1,          -- ab dem Bremsanteil des Jahresdeckels
    offenHoechstens = 3,        -- angenommene normale Zettel gleichzeitig
    pauseMonate = 6,            -- dieselbe Zettelart fruehestens wieder nach
    -- Dankeschoen
    jeMinute = 120, wertMin = 1500, wertMax = 3000, rundung = 100,
    faktorBasis = 120000, faktorMin = 1.0, faktorMax = 1.6,
    -- Jahresdeckel (gleitend 12 Monate)
    deckelAnteil = 0.30, deckelMin = 15000, deckelMax = 100000, bremse = 0.70,
    offenEuro = 16000,          -- zugesagt und noch nicht bezahlt, hoechstens (mal Hoffaktor)
    kleinUmsatz = 30000, kleinDeckel = 5000,   -- kleiner Hof: enger Deckel, kein besonderer Zettel
    oftHoechstens = 3,          -- dieselbe Zettelart in zwoelf Monaten hoechstens so oft
    -- Liefermengen: Warenwert in Euro je 10 bis 15 Minuten
    warenwert = 4000, warenwertKorb = 1000, warenMin = 100,
    -- Zuschuss (Tiere)
    zuschussAnteil = 0.25, zuschussMax = 3000, zuschussKaufMin = 6000, haltenMonate = 2, verkaufZurueck = 3,
    tierPreisSchaetzung = 1000,     -- freie Plaetze: Mindestkauf / Schaetzpreis (Annahme)
    -- Liefermengen nie ueber Bestand plus Erzeugung im Zeitfenster
    lieferMonate = 2, lieferSicher = 0.75,
    lieferAnteil = 0.4, lieferAnteilBes = 0.8,   -- so viel der Menge muss erreichbar sein, sonst andere Zeile
    -- Erzeugung je Tier und Monat: Alter in Monaten, Liter (Werte aus animals.xml des Spiels)
    jeTier = { WOOL = { { 6, 10 }, { 18, 60 } }, GOATMILK = { { 6, 5 }, { 10, 25 } }, MILK = { { 12, 150 } },
        BUFFALOMILK = { { 12, 30 } }, EGG = { { 6, 5 } } },
    herdeBleibt = 0.75,         -- kranke Herde (T04): so viele Tiere muessen am Ende noch da sein
    saegeLiter = 2000,
    -- Werkstatt
    schadenAb = 0.10, tankLiter = 300,
    -- Trog
    trogMin = 2000, trogAnteil = 0.5, gesundUnter = 60, gesundZiel = 80, jungtiere = 3,
    herstellenNeu = 500,
    -- Feldarbeit: A = Anteil der eigenen Flaeche, gedeckelt
    flaecheAnteil = 0.4, flaecheMin = 0.5, flaecheMax = 6,
    -- Ballen: gepresst zaehlt nur so lange nach Pressarbeit auf eigenem Land (ms)
    ballenNach = 60000,
    -- Dorf: Umkreis um die Stelle (m), Liter einer Fuhre, Mindestgewicht eines Stamms (t)
    ortRadius = 30, fuhreLiter = 3000, stammAb = 0.15,
    stammNah = 8,               -- so nah (m) muss der Stamm an einem eigenen Fahrzeug oder Anhaenger liegen
    zaunMeter = 40,
    -- Winterfutter (T13): Reichweite unter so vielen Monaten; Liter je ha Mahd hoechstens
    reichweiteHeu = 8, heuJeHa = 40000, heuWaren = { "DRYGRASS_WINDROW", "SILAGE" },
    -- besonderer Zettel
    besonders = true,           -- Schalter
    besChance = 0.25,           -- je Monat, ab zwei Monaten Abstand
    besAbstandMin = 2, besAbstandMax = 6,
    besVon = 5000, besBis = 10000, besSchritt = 500, besFaktorMax = 1.0, besJeMinute = 165, besMinutenMin = 30, besMinutenMax = 60,
    -- Dorfprojekt: Material je geschafftem Zettel, in Bauzustaenden
    dorfNormal = 0.5, dorfBesonders = 1.0,
    -- Takt (ms)
    takt = 5000,
    anwesendMonate = 2,         -- Brett nur, wenn in den letzten Monaten jemand da war
    chronikHoechstens = 60,
}

HW.include("brett", "BRKatalog.lua")
HW.include("brett", "BRLeute.lua")
HW.include("brett", "BRHof.lua")
HW.include("brett", "BRArbeit.lua")
HW.include("brett", "BRMotor.lua")
HW.include("brett", "BRDorf.lua")
HW.include("brett", "BRAnzeige.lua")

HW.money.registerKind("brett_dank", { eigen = true, stat = "hwDorfbrett", tax = "einnahme", bonitaet = false,
    textKey = "hw_brett_fin" })

HW.registerModule({
    id = "brett",
    bausteine = { "Z1", "Z2" },   -- Z2 aus: keine neuen Zettel, angenommene laufen zu Ende
    saveVersion = 1,
    reconcile = function() return true end,
    onRegister = function() BR.register() end,
    onStart = function() BR.onStart() end,
    onMinute = function() BR.minute() end,
    onSave = function(xml, key) BR.save(xml, key) end,
    onLoad = function(xml, key) BR.load(xml, key) end,
    onAction = function(farmId, name, args, isAdmin, connection) return BR.aktion(farmId, name, args, connection) end,
    encodeState = function(farmId) return BR.encode(farmId) end,
    applyState = function(farmId, text) return BR.apply(farmId, text) end,
    onFarmDeleted = function(farmId)
        BR.s.farms[farmId], BR.client[farmId] = nil, nil
        if BR.letzte ~= nil then BR.letzte[farmId] = nil end
        if BR.troege ~= nil then BR.troege[farmId] = nil end
    end,
    teardown = function()
        BR.abmelden()
        HW.flaeche.abmelden("brett")
        if g_currentMission ~= nil then g_currentMission.hofBrettAktiv = nil end
        BR.gestartet = false
        BR.s = { farms = {}, lauf = nil }
    end,
})

addModEventListener({ update = function(_, dt) BR.update(dt) end })
