-- Monatslauf: genau einmal je Monat, Nachholen, Rueckfall, Fehler eines Moduls, Zustand schutz
local P
local function setup(o)
    o = o or {}
    o.afterCore = function() P = Stub.probeModule(o.extra); HW.registerModule(P) end
    reloadMod(o)
    Stub.start()
end

setup()
T.ok(HW.monthRun.rtHooked, "Monatslauf haengt an RTGrantSystem.periodChanged")
T.ok(HW.monthRun.bcHooked, "Bank-Monat haengt an LoanService.collectAll")
Stub.rtLog = {}
Stub.nextMonth()
T.eq(T.count(P.calls, "onMonth:4"), 1, "onMonth einmal")
T.eq(T.count(P.calls, "onBankMonth:4"), 1, "onBankMonth einmal")
-- onMonth liegt nach RTs Zuschuessen und vor dem Zuruecksetzen der Monatszaehler
local idxGrant, idxReset
for i, v in ipairs(Stub.rtLog) do if v == "grant" then idxGrant = i end; if v == "reset" then idxReset = i end end
T.ok(idxGrant ~= nil and idxReset == idxGrant + 1, "RT: grant direkt vor reset (HW dazwischen stoert die Reihenfolge nicht)")

-- derselbe Monat ein zweites Mal (z. B. RTs periodChanged beim Start einer neuen Welt): kein Doppel-Lauf
g_messageCenter:publish(MessageType.PERIOD_CHANGED)
T.eq(T.count(P.calls, "onMonth:4"), 1, "kein Doppel-Lauf onMonth")
T.eq(T.count(P.calls, "onBankMonth:4"), 1, "kein Doppel-Lauf onBankMonth")

-- ausgelassene Monate werden einzeln nachgeholt
Stub.skipMonths(2)
Stub.nextMonth()
T.eq(T.count(P.calls, "onMonth:5"), 1, "Monat 5 nachgeholt")
T.eq(T.count(P.calls, "onMonth:6"), 1, "Monat 6 nachgeholt")
T.eq(T.count(P.calls, "onMonth:7"), 1, "Monat 7 regulaer")
T.eq(HW.save.lastMonth["m:probe"], 7, "zuletzt verarbeiteter Monat gemerkt")

-- Zeit laeuft rueckwaerts (aelterer Spielstand): nichts
g_currentMission.environment.currentPeriod = 2
g_messageCenter:publish(MessageType.PERIOD_CHANGED)
T.eq(T.count(P.calls, "onMonth:4"), 1, "Monat 4 nicht noch einmal")

-- Fehler im Modul: RT und BC laufen, Monat gilt als verarbeitet (kein zweiter Lauf, keine Doppelbuchung)
setup({ extra = { onMonth = function(ctx, monat) error("Modul wirft im Monatslauf") end } })
Stub.rtLog = {}
local ok, err = pcall(Stub.nextMonth)
T.ok(ok, "Monatswechsel trotz Modulfehler: " .. tostring(err))
T.eq(T.count(Stub.rtLog, "reset"), 1, "RT vollstaendig")
T.eq(T.count(Stub.rtLog, "collectAll"), 1, "BC vollstaendig")
T.eq(HW.save.lastMonth["m:probe"], 4, "Monat als verarbeitet vorgemerkt")
T.ok(T.logHas("Modul probe.onMonth wirft"), "Fehler gemeldet")

-- BC wirft in collectAll: Fehler bleibt BCs Fehler, HW bucht dann nichts fuer den Bank-Monat
setup()
Stub.bcCollectThrows = true
local okBc, errBc = pcall(Stub.nextMonth)
T.ok(not okBc and string.find(tostring(errBc), "collectAll wirft", 1, true) ~= nil, "BCs Fehler bleibt BCs Fehler (geht unveraendert weiter)")
T.ok(not T.logHas("Haken LoanService.collectAll"), "der Haken wird nicht faelschlich beschuldigt")
T.eq(T.count(P.calls, "onBankMonth:4"), 0, "kein Bank-Monat, wenn BCs Einzug scheitert")
T.eq(T.count(P.calls, "onMonth:4"), 1, "RT-Monat davon unberuehrt")

-- ohne RT und ohne BC: eigenes Abo
setup({ rt = false, bc = false })
T.ok(not HW.monthRun.rtHooked and not HW.monthRun.bcHooked, "keine Fremd-Haken")
Stub.nextMonth(2)
T.eq(T.count(P.calls, "onMonth:4") + T.count(P.calls, "onMonth:5"), 2, "Rueckfall: onMonth je Monat einmal")
T.eq(T.count(P.calls, "onBankMonth:4") + T.count(P.calls, "onBankMonth:5"), 2, "Rueckfall: onBankMonth je Monat einmal")

-- nur BC: onMonth ueber das eigene Abo, onBankMonth ueber BC
setup({ rt = false })
Stub.nextMonth()
T.eq(T.count(P.calls, "onMonth:4"), 1, "nur BC: onMonth einmal"); T.eq(T.count(P.calls, "onBankMonth:4"), 1, "nur BC: onBankMonth einmal")

-- Zustand schutz: kein Monatslauf, RT laeuft
setup()
HW.setState("schutz", "Test")
Stub.rtLog = {}
Stub.nextMonth()
T.eq(#P.calls - T.count(P.calls, "onRegister") - T.count(P.calls, "onBankReady") - T.count(P.calls, "onStart") - T.count(P.calls, "reconcile"), 0, "schutz: keine Modul-Aufrufe")
T.eq(T.count(Stub.rtLog, "reset"), 1, "schutz: RT laeuft")

-- genau eine Sammelzeile je Hof und Monat
local conn
setup({ extra = { onMonth = function(ctx, monat)
    HW.money.book(1, -300, "probe_kosten"); HW.money.book(1, -200, "probe_kosten"); HW.money.book(1, 50, "probe_kosten")
end } })
HW.money.registerKind("probe_kosten", { stat = "vehicleRunningCost" })
conn = Stub.newConnection(1, false)
local other = Stub.newConnection(2, false)
Stub.nextMonth()
local notices = {}
for _, p in ipairs(conn.sent) do if p.className == "HWNoticeEvent" then notices[#notices + 1] = p end end
T.eq(#notices, 1, "eine Sammelzeile fuer Hof 1")
T.eq(notices[1].event.stufe, "sammel", "Stufe sammel")
local args = HW.codec.decode(notices[1].event.argText)
T.eq(args[1], -450, "Summe der Monatsabrechnung"); T.eq(args[2], 3, "Anzahl Posten")
local n2 = 0
for _, p in ipairs(other.sent) do if p.className == "HWNoticeEvent" then n2 = n2 + 1 end end
T.eq(n2, 0, "Hof 2 bekommt keine Zeile")
T.eq(g_farmManager:getFarmById(1).money, 100000 - 450, "Kontostand Hof 1")
