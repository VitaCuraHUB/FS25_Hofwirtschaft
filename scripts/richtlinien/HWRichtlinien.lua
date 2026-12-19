-- FS25_Hofwirtschaft - Richtlinien (Modul 1), Kuerzel "rl". Einstieg des Moduls (steht fest in modDesc.xml).
-- Weitere Dateien dieses Moduls werden mit HW.include("rl", "Datei.lua") aus scripts/richtlinien/ nachgeladen.
-- Dateien: RLRechnen (reine Rechenfunktionen), RLStatus (Katalog, Tabelle R1), RLTexte (Text-Listen),
-- RLDaten (Messung aus Spiel und RedTape), RLRichtlinien (Wirkung auf RedTape, Zustand, Menue).
-- Regeln: MODULE-ANLEITUNG.md. Bauplan: docs/HOFWIRTSCHAFT-BAUPLAN.md Abschnitt 3 "Modul 1".

-- Marke der Offline-Tests: tests/rl/stubs.lua setzt sie fuer Testdateien, die das Modul NICHT laden sollen
-- (Kern-Tests rechnen mit leeren Modulen).
if HW_RL_TEST_LEER == true then return end

HW.include("rl", "RLRechnen.lua")
HW.include("rl", "RLStatus.lua")
HW.include("rl", "RLTexte.lua")
HW.include("rl", "RLDaten.lua")
HW.include("rl", "RLRichtlinien.lua")

local RL = HW.rl

HW.registerModule({
    id = "rl",
    bausteine = { "R1", "R2", "R3", "R4", "R6" },
    needs = { redTape = true, bankCredit = false },
    saveVersion = 1,
    settings = RL.SETTINGS,
    onRegister = RL.onRegister,
    onStart = RL.onStart,
    onMonth = RL.onMonth,
    onHour = RL.onHour,
    onSave = RL.onSave,
    onLoad = RL.onLoad,
    reconcile = RL.reconcile,
    encodeState = RL.encodeState,
    applyState = RL.applyState,
    onAction = RL.onAction,
    selfTest = RL.selfTest,
    teardown = RL.teardown,
})
