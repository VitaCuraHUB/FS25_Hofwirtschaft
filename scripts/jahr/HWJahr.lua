-- FS25_Hofwirtschaft - Jahresprogramm (Modul 7), Kuerzel "jahr".
-- Ein Vorhaben ueber mehrere Etappen, am Ende eine Maschine. Gemessen wird mit dem Dorfbrett (BR.fremd), die
-- Maschine liefert Auftragsketten (g_currentMission.hofMaschine), die Karten stehen in "Besonderes".
-- Fehlt eins davon, wird nur nichts angeboten.
--   JPOrte.lua      Orte und Leute der gemessenen Karte
--   JPVorhaben.lua  was es gibt (Daten)
--   JPZeilen.lua    die Wege je Etappe (Daten)
--   JPAbwechslung.lua  mehr Aufgaben je Etappe, Reihenfolge, Jahreszeit
--   JPAuswahl.lua   Maschinenwahl mit Groesse, Art und Seiten (nur Server)
--   JPMotor.lua     Zustaende, Angebot, Rechnung, Geld, Lieferung, Speichern (nur Server)
--   JPAnzeige.lua   Karten in "Besonderes", Liste "Heute", Abgleich zum Spieler-PC
--   JPUebergabe.lua die Uebergabe als Moment (Schleife, Taufe)
--   JPJahrbuch.lua  der Jahresbrief
--   JPFiguren.lua   die Dorfbewohner als Figuren
--   JPGespraech.lua das Gespraechsfenster
--   JPGespraechDaten.lua die Gespraechsbaeume
--   JPSchau.lua     die ausgesuchte Maschine beim Herrichten
--   JPFenster.lua   das Fenster "Vorhaben" (Maschinenwahl, Stand)
-- Nur ASCII. Im Spiel gesehen (02.01.2027): Figuren, Gespraeche, Fenster, Uebergabe; offen sind zwei Spieler und die uebrigen sechs Vorhaben.

HW.jahr = {
    ID = "jahr",
    s = { farms = {} },        -- S: Spielstand (Abschnitt hofwirtschaft.jahr)
    client = {},               -- C: farmId -> Sicht vom Server
    VORHABEN = {},             -- JPVorhaben.lua
    ZEILEN = {},               -- JPZeilen.lua
}

local JP = HW.jahr

-- ALLE Zahlen stehen hier.
JP.WERTE = {
    -- Neupreis-Rahmen aus dem Umsatz
    nAnteil = 0.60, nMin = 150000, nMax = 450000, nRunde = 5000,
    nMaxSpaet = 600000, abJahrSpaet = 5, eigenSpaet = 0.25,
    eigen = 0.20,                 -- Eigenanteil
    rechnungRunde = 100,
    rabatt = 0.25,                -- freude "rabatt": naechste Rechnung kleiner
    sperre = 24,                  -- Monate Verkaufsgrenze
    zurueck = 0.5,                -- Anteil zurueck bei "Doch nicht"
    kaufMin = 0.25,               -- Kaufpreis mindestens so viel vom Gebrauchtwert
    takt = 10, taktNach = 2, festSchiebt = 6,      -- 10 statt 12: sonst faellt jedes Angebot in denselben Monat und manche Geschichte nie
    warteNeu = 9,                 -- so viele Monate wartet der Hof auf jemanden, der noch nie da war
    liegen = 3, paareMax = 2, paarFenster = 12,
    wieder = 48,
    hofAlter = 6, uMin = 120000,
    gBasis = 160000, gMax = 2.2,
    fundPause = 12, grossFund = 6,
    fAnteil = 0.30, fMin = 60000, fMax = 200000,
    festDeckel = 0.30,            -- Einweihung: ein Verkauf bringt hoechstens so viel vom Wert
    anwesendMonate = 2,
    freudeMax = 2,
    waschenSchaden = 0.05,
    gesundZiel = 80, tiereMin = 5,
    stehenAnteil = 2 / 3,
    vorratWaren = { "DRYGRASS_WINDROW", "SILAGE", "STRAW" },
    nameMax = 24,
    takt_ms = 5000,
    suchPause_ms = 60000,         -- passt gerade nichts: erst dann wieder den Hof ansehen
    stallVorn_m = 12,             -- Herdbuch-Schild vor dem Stall, wenn die Gebaeudegroesse unbekannt ist
    stallVornMax_m = 40,
    glueckChance = 25,            -- Prozent je Etappe mit "glueck", hoechstens einmal je Vorhaben
    glueckRabatt = 0.1,           -- glueck "rechnung": naechste Rechnung kleiner
    jahrestag = 12,               -- Monate nach der Uebergabe
    lackNachlass = 0.3,           -- "Wie frueher": letzte Rechnung so viel kleiner
    teilFaktor = 0.5,             -- regel "eine": beide Seiten machen ihren Teil, je so gross
    wartetNach = 2,               -- Monate, bis das liegengebliebene Startangebot kommt
    bewaehrMin = 30,              -- Minuten Betrieb mit der neuen Maschine bis zur Einladung
    werNah_m = 80,                -- so nah an der Arbeit: wer den Teil gemacht hat
    liefernNah_m = 60,            -- nimmt eine Verkaufsstelle so nah am Ort die Ware an, geht sie dorthin
}

-- Saetze fuer Mengen (bei Mengenfaktor 1), benutzt von den Zeilen
JP.SATZ = {
    lieferJeMin = 270,        -- Euro Warenwert je Minute
    flaecheMin = 8,           -- Minuten je ha
    ballenMin = 2.5, wickelMin = 2.5, faellenMin = 4, pflanzMin = 1.5, repMin = 10, lackMin = 20, jungMin = 5,
    herstellenLiter = 500, herstellenMin = 30,
    ortWertMax = 2000,        -- verschenkte Ware: Warenwert hoechstens (mal g)
}

HW.money.registerKind("jahr_teile", { eigen = true, stat = "hwVorhaben", tax = "ausgabe", bonitaet = false,
    textKey = "hw_jp_ui_fin" })
-- die Rueckgabe zaehlt als Einnahme: so hebt sie die abgesetzte Ausgabe wieder auf
HW.money.registerKind("jahr_zurueck", { eigen = true, stat = "hwVorhabenZurueck", tax = "einnahme", bonitaet = false,
    textKey = "hw_jp_ui_fin_zurueck" })

local function lade(datei)
    local ok, err = pcall(HW.include, "jahr", datei)
    if not ok then HW.log("jahr", datei .. " nicht ladbar: " .. tostring(err)) end
end

lade("JPOrte.lua")
lade("JPVorhaben.lua")
lade("JPZeilen.lua")
lade("JPVorhaben2.lua")
lade("JPZeilen2.lua")
lade("JPAbwechslung.lua")  -- weitere Aufgaben je Etappe und ihre Reihenfolge
lade("JPMotor.lua")
lade("JPAuswahl.lua")      -- Maschinenwahl: Groesse, Art, Seiten
lade("JPAnzeige.lua")
lade("JPUebergabe.lua")    -- rote Schleife, Namensfrage, Name beim Einsteigen
lade("JPJahrbuch.lua")     -- der Brief im Januar
lade("JPFiguren.lua")      -- die Leute als Figuren (nur Anzeige)
lade("JPGespraech.lua")    -- eigenes Gespraechsfenster mit Blick auf die Person
lade("JPGespraechDaten.lua")  -- was die Leute sagen und was man antwortet
lade("JPSchau.lua")        -- die ausgesuchte Maschine steht bei der Person (nur Anzeige)
lade("JPTaten.lua")        -- Aktionen vom Gespraech, Zusatzsicht fuer den Spieler-PC
lade("JPFenster.lua")      -- Fenster "Vorhaben": Maschinenwahl und Stand

HW.registerModule({
    id = "jahr",
    bausteine = { "J1", "J2" },   -- J2 aus: keine neuen Angebote, Laufendes geht zu Ende
    saveVersion = 1,
    reconcile = function() return true end,
    onStart = function() JP.onStart() end,
    onMinute = function() JP.minute() end,
    onSave = function(xml, key) JP.save(xml, key) end,
    onLoad = function(xml, key) JP.load(xml, key) end,
    onAction = function(farmId, name, args, isAdmin, connection) return JP.aktion(farmId, name, args, connection) end,
    encodeState = function(farmId) return JP.encode(farmId) end,
    applyState = function(farmId, text) return JP.apply(farmId, text) end,
    onFarmDeleted = function(farmId) JP.hofWeg(farmId) end,
    teardown = function() JP.abbau() JP.ortsNamenNeu() end,
})

addModEventListener({ update = function(_, dt)
    JP.update(dt)
    JP.ortsNamenTakt(dt)
end })
