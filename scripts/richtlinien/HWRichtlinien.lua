-- FS25_Hofwirtschaft - Richtlinien (Modul 1), Kuerzel "rl". Einstieg des Moduls (steht fest in modDesc.xml).
-- Weitere Dateien dieses Moduls werden mit HW.include("rl", "Datei.lua") aus scripts/richtlinien/ nachgeladen.
-- Dateien: RLRechnen (reine Rechenfunktionen), RLStatus (Katalog, Tabelle R1), RLTexte (Text-Listen),
-- RLDaten (Messung aus Spiel und RedTape), RLRichtlinien (Wirkung auf RedTape, Zustand, Menue).
-- Regeln: MODULE-ANLEITUNG.md. Bauplan: docs/HOFWIRTSCHAFT-BAUPLAN.md Abschnitt 3 "Modul 1".


HW.include("btr", "HWPreis.lua")        -- gemeinsame Rundung mit Preisniveau
HW.include("rl", "RLRechnen.lua")
HW.include("rl", "RLStatus.lua")
HW.include("rl", "RLTexte.lua")
HW.include("rl", "RLDaten.lua")
HW.include("rl", "RLRichtlinien.lua")
HW.include("rl", "RLAmt.lua")           -- Post, Felder-Bruecke, RedTapes Seite
HW.include("rl", "RLGruppen.lua")       -- Anzeige in sechs Gruppen

local RL = HW.rl

HW.registerModule({
    id = "rl",
    tests = { "status", "messung", "zweige", "fahrzeuge" },    -- schreiben ins Server-Log; Zeilen im Reiter Verwaltung
    bausteine = { "R1", "R2", "R3", "R4", "R6" },
    -- Entscheidung Alex (19.12.2026): "Duengegrenze weglassen". R2 startet ausgeschaltet; die ID 1002 bleibt
    -- registriert (Wahrscheinlichkeit 0), der Code bleibt. Einschalten: Verwaltung oder hofwirtschaft.xml.
    bausteineAus = { "R2" },
    needs = { redTape = true, bankCredit = false },
    saveVersion = 1,
    settings = RL.SETTINGS,
    onRegister = RL.onRegister,
    onStart = RL.onStart,
    onMonth = RL.onMonth,
    onHour = RL.onHour,
    onMinute = RL.onMinute,
    onFarmDeleted = RL.onFarmDeleted,
    onSave = RL.onSave,
    onLoad = RL.onLoad,
    reconcile = RL.reconcile,
    encodeState = RL.encodeState,
    applyState = RL.applyState,
    onAction = RL.onAction,
    selfTest = RL.selfTest,
    teardown = RL.teardown,
})
