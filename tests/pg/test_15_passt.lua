-- "Passt zu eurem Hof" vor der Anmeldung, und die Antragsfrist von 3 Monaten
reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
Stub.start()

HW.rl = HW.rl or {}
HW.rl.daten = { tiere = function() return 0, 0 end }
local function prog(n) return PG.byProg[n] end
local offen = { props = {}, farmId = -1 }
local function passt(n, sch) return (PG.passtNicht(1, prog(n), sch or offen)) end
local function zeile(n, sch) return PG.passtZeile(prog(n), sch or offen, 1) end

Stub.pgFlaechen(1, {})
T.eq(passt("p3_kultur"), "hw_pg_passt_flaeche", "Kultur: ohne Felder noch nicht")
T.eq(passt("p4_bluehstreifen"), "hw_pg_passt_feld", "Bluehstreifen: ohne Feld noch nicht")
T.eq(passt("p9_tierwohl"), "hw_pg_passt_tiere", "Tierwohl: ohne Tiere noch nicht")
T.eq(passt("p1_schlepper"), nil, "Test: nichts im Weg")
T.eq(zeile("p11_diesel"), nil, "Diesel hat keine Bedingung: keine Zeile")
T.ok(string.find(zeile("p9_tierwohl"), "noch nicht: keine Tiere", 1, true) ~= nil, zeile("p9_tierwohl"))
T.eq(zeile("p9_tierwohl", { props = {}, farmId = 1 }), nil, "laufendes Programm: keine Zeile")

local felder = PG.eigeneFelder
PG.eigeneFelder = function() return { 8 } end
T.eq(passt("p3_kultur"), nil, "8 ha reichen fuer die Kultur")
T.eq(passt("p4_bluehstreifen"), "hw_pg_passt_feld", "ein 8-ha-Feld ist fuer den Bluehstreifen zu gross")
PG.eigeneFelder = function() return { 8, 2 } end
T.eq(passt("p4_bluehstreifen"), nil, "ein kleines Feld passt")
T.ok(string.find(zeile("p4_bluehstreifen"), "Passt zu eurem Hof: ja", 1, true) ~= nil, zeile("p4_bluehstreifen"))
PG.eigeneFelder = felder

local tiere = HW.rl.daten.tiere
HW.rl.daten.tiere = function() return 12, 1 end
T.eq(passt("p9_tierwohl"), nil, "mit Tieren passt Tierwohl")
HW.rl.daten.tiere = tiere

local aktive = PG.aktive
local laeuft = { prog = prog("p2_boden"), scheme = { props = {} } }
PG.aktive = function() return { laeuft } end
T.eq(passt("p1_schlepper"), nil, "ein Bodengeraet im Test: der Schlepper dazu geht")
T.eq(passt("p1_boden"), "hw_pg_passt_gruppe", "zweites Bodengeraet geht nicht")
T.eq(PG.belegtDurch(1, prog("p1_boden"), offen), laeuft, "dieselbe Pruefung wie bei der Anmeldung")
PG.aktive = aktive

local rolle = PG.rolleErlaubt
PG.rolleErlaubt = function() return false end
T.eq(passt("p1_schlepper", { props = { leihPfad = "x.xml" }, farmId = -1 }), "hw_pg_passt_rolle", "Hofrolle")
T.eq(passt("p1_schlepper"), nil, "altes Angebot ohne Pfad: keine Aussage zur Rolle")
PG.rolleErlaubt = rolle

T.eq(PG.cfg("P8", "antragMonate"), 3, "Antragsfrist 3 Monate")
T.ok(PGR.p8AntragOffen(HW.month() - 2, HW.month(), PG.cfg("P8", "antragMonate")), "Kauf von vor zwei Monaten noch beantragbar")

-- die Zeile steht in der Beschreibung des offenen Angebots (eigener Hof des Spielers)
g_currentMission.getFarmId = function() return 1 end
HW.rl.daten = { tiere = function() return 0, 0 end }
local angebot = Stub.pgAngebot(HWIds.get("PG_P9_TIERWOHL"))
T.ok(string.find(angebot:getDescription(), "Passt zu eurem Hof: noch nicht: keine Tiere", 1, true) ~= nil, angebot:getDescription())
