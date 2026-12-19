-- HW.hooks.wrap: Kette, Fehlerfall, nie doppelt, ruhend, immer Tabelle
reloadMod{ skipModules = true, rt = false, bc = false }
local K = { calls = 0 }
function K.f(self, x) K.calls = K.calls + 1; return x * 2, "zwei" end

T.ok(HW.hooks.wrap(K, "f", "a", function(orig, self, x) local r, s = orig(self, x + 1); return r, s end), "Huelle a gesetzt")
local r, s = K.f(K, 1)
T.eq(r, 4, "Huelle veraendert das Argument"); T.eq(s, "zwei", "zweiter Rueckgabewert bleibt")
T.ok(HW.hooks.wrap(K, "f", "b", function(orig, self, x) return orig(self, x * 10) end), "Huelle b gesetzt")
T.eq(K.f(K, 1), 22, "Kette: b aussen, a innen")

-- gleicher Besitzer ersetzt (Neuverbinden ohne Spielneustart)
local _, how = HW.hooks.wrap(K, "f", "b", function(orig, self, x) return orig(self, x * 100) end)
T.eq(how, "ersetzt", "gleicher Besitzer wird ersetzt")
K.calls = 0
T.eq(K.f(K, 1), 202, "ersetzte Huelle wirkt"); T.eq(K.calls, 1, "Original laeuft genau einmal")

-- Fehler vor dem Original: Original laeuft mit den urspruenglichen Argumenten
HW.hooks.wrap(K, "f", "b", function(orig, self, x) error("kaputt") end)
K.calls = 0
T.eq(K.f(K, 1), 4, "Fehler im Haken: der Rest der Kette laeuft"); T.eq(K.calls, 1, "Original einmal")
T.ok(T.logHas("Haken f (b) wirft"), "Fehler einmal gemeldet")

-- Fehler NACH dem Original: kein zweiter Aufruf, Ergebnis des Originals gilt
HW.hooks.wrap(K, "f", "b", function(orig, self, x) local v = orig(self, x); error("danach kaputt") end)
K.calls = 0
T.eq(K.f(K, 1), 4, "Fehler nach dem Original: Ergebnis bleibt"); T.eq(K.calls, 1, "Original NICHT doppelt")

-- ruhend: abgeschalteter Besitzer reicht durch, die Huelle bleibt
HW.hooks.wrap(K, "f", "b", function(orig, self, x) return orig(self, x) + 1000 end)
T.eq(K.f(K, 1), 1004, "b aktiv")
HW.hooks.setEnabled("b", false)
T.eq(K.f(K, 1), 4, "b ruht, a laeuft"); T.ok(HW.hooks.isWrapped(K, "f"), "Huelle bleibt")
HW.hooks.setEnabled("b", true)

-- fremder spaeterer Haken (wie RT/BC) bleibt erhalten
K.f = Utils.appendedFunction(K.f, function() K.fremd = (K.fremd or 0) + 1 end)
K.f(K, 1)
HW.hooks.wrap(K, "f", "c", function(orig, self, x) return orig(self, x) end)
K.f(K, 1)
T.eq(K.fremd, 2, "spaeter angehaengter Fremd-Haken laeuft weiter")

-- Zustand "schutz": fachliche Haken ruhen, Besitzer guard nicht
local G = { n = 0 }
function G.f() G.n = G.n + 1; return "orig" end
HW.hooks.wrap(G, "f", "guard", function(orig) orig(); return "guard" end)
HW.hooks.wrap(G, "f", "x", function(orig) orig(); return "fach" end)
T.eq(G.f(), "fach", "normal: fachlicher Haken aktiv")
HW.setState("schutz", "Test")
T.eq(G.f(), "guard", "schutz: nur die Schutzschicht")
T.ok(not HW.setState("normal"), "aus schutz geht es in der Sitzung nicht zurueck")

-- Zielfunktion fehlt
T.ok(not HW.hooks.wrap(G, "gibtsnicht", "x", function() end), "fehlende Zielfunktion: kein Haken, kein Fehler")

-- ensureTable (evaluate-Huelle)
reloadMod{ skipModules = true, rt = false, bc = false }
local E = {}
function E.evaluate() return nil end
HW.hooks.wrap(E, "evaluate", "rl", function(orig, ...) return orig(...) end, { ensureTable = true })
T.eq(type(E.evaluate()), "table", "nil wird zur Tabelle")
function E.boom() error("Original wirft") end
HW.hooks.wrap(E, "boom", "rl", function(orig, ...) return orig(...) end, { ensureTable = true })
-- ohne ensureTable bleibt ein Fehler des Originals der Fehler des Originals
local F = {}
function F.boom() error("fremder Fehler") end
HW.hooks.wrap(F, "boom", "rl", function(orig, ...) return orig(...) end)
local okF, errF = pcall(F.boom)
T.ok(not okF and string.find(tostring(errF), "fremder Fehler", 1, true) ~= nil, "Fehler des Originals geht unveraendert weiter")
T.ok(not T.logHas("Haken boom"), "Haken wird nicht beschuldigt")
local ok, res = pcall(E.boom)
T.ok(ok and type(res) == "table", "Original wirft: trotzdem Tabelle, kein Fehler nach aussen")
