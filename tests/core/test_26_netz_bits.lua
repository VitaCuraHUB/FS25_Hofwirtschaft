-- Netz bitgenau: Rundreise aller Ereignisse, Ausrichtung hintereinander, abgeschnittene und verfaelschte Daten,
-- vertauschte Reihenfolge, 6 Spieler. Die Item-Stroeme der Attrappe pruefen die Feldbreiten nicht - hier echte Bits.
local ueberlauf
local function bitStroeme()
    local function put(s, wert, n)
        s.bits = s.bits or {}      -- Stroeme, die die Attrappen-Verbindung selbst anlegt
        for _ = 1, n do s.bits[#s.bits + 1] = wert % 2; wert = math.floor(wert / 2) end
    end
    local function get(s, n)
        local wert, m = 0, 1
        for _ = 1, n do
            local b = s.bits[s.pos]
            if b == nil then ueberlauf = true; b = 0 end
            wert = wert + b * m; m = m * 2; s.pos = s.pos + 1
        end
        return wert
    end
    function streamWriteInt32(s, v) assert(v >= -2147483648 and v <= 2147483647 and v == math.floor(v), "Int32 " .. tostring(v)); put(s, v % 4294967296, 32) end
    function streamReadInt32(s) local v = get(s, 32); if v >= 2147483648 then v = v - 4294967296 end return v end
    function streamWriteBool(s, v) put(s, v and 1 or 0, 1) end
    function streamReadBool(s) return get(s, 1) == 1 end
    function streamWriteString(s, v)
        assert(type(v) == "string", "kein Text: " .. type(v)); assert(#v < 65536, "Text zu lang")
        put(s, #v, 16); for i = 1, #v do put(s, string.byte(v, i), 8) end
    end
    function streamReadString(s)
        local n = get(s, 16); local t = {}
        for i = 1, n do
            if s.pos > #s.bits then ueberlauf = true break end
            t[i] = string.char(get(s, 8))
        end
        return table.concat(t)
    end
    NetworkUtil = NetworkUtil or {}
    function NetworkUtil.writeNodeObject(s, obj) put(s, obj.objectId, 32) end
    function NetworkUtil.readNodeObject(s) return { objectId = get(s, 32) } end
end

local function strom() return { bits = {}, pos = 1 } end
local CLIENT_SEITE = { getIsServer = function() return true end }        -- der Spieler-PC liest vom Server
local function setup(o)
    reloadMod(o or { alle = true })
    bitStroeme()
    Stub.start()
    ueberlauf = false
end

-- ------------------------------------------------------------------ Rundreise und Ausrichtung
setup()
local langtext = string.rep("x", 899) .. "\195\164\195\182\195\188 " .. string.rep("Hof \195\164 ", 700)
local conn = Stub.newConnection(1, false)
local gesehen = {}
local function faengt(cls) local alt = cls.run; cls.run = function(self) gesehen[#gesehen + 1] = self end; return alt end
local KLASSEN = { HWOwnedEvent, HWStateEvent, HWRequestEvent, HWActionEvent, HWNoticeEvent }
local alt = {}
for i, cls in ipairs(KLASSEN) do alt[i] = faengt(cls) end
local beispiele = {
    { HWOwnedEvent, HWOwnedEvent.new({ { objectId = 7 }, { objectId = 4000000000 } }, 3), function(a)
        return a.farmId == 3 and #a.vehicles == 2 and a.vehicles[2].objectId == 4000000000 end },
    { HWStateEvent, HWStateEvent.new("bank", 8, 2147483647, langtext), function(a)
        return a.modulId == "bank" and a.farmId == 8 and a.rev == 2147483647 and a.text == langtext end },
    { HWStateEvent, HWStateEvent.new("menu", 0, 1, ""), function(a) return a.text == "" and a.farmId == 0 end },
    { HWRequestEvent, HWRequestEvent.new({ { "core", 0, 5 }, { "bank", 1, -1 } }), function(a)
        return #a.known == 2 and a.known[2][1] == "bank" and a.known[2][3] == -1 end },
    { HWActionEvent, HWActionEvent.new("bank", "festgeld_neu", HW.codec.encode({ betrag = 50000, laufzeit = 6, wer = "J\195\188rgen" })), function(a)
        local x = HW.codec.decode(a.argText); return a.name == "festgeld_neu" and x.betrag == 50000 and x.wer == "J\195\188rgen" end },
    { HWNoticeEvent, HWNoticeEvent.new(2, "fenster", "hw_core_ohne_hof", HW.codec.encode({ "\195\156", -5.5 })), function(a)
        local x = HW.codec.decode(a.argText); return a.farmId == 2 and a.stufe == "fenster" and x[1] == "\195\156" and x[2] == -5.5 end },
}
local alles = strom()
for i, b in ipairs(beispiele) do
    local s = strom()
    b[2]:writeStream(s, conn)
    b[2]:writeStream(alles, conn)
    gesehen, ueberlauf = {}, false
    local k = b[1].emptyNew(); k:readStream(s, conn)
    T.ok(gesehen[1] ~= nil and b[3](gesehen[1]), "Rundreise Ereignis " .. i)
    T.ok(s.pos == #s.bits + 1 and not ueberlauf, "Rundreise " .. i .. ": genau alle Bits gelesen")
end
gesehen, ueberlauf = {}, false
for _, b in ipairs(beispiele) do local k = b[1].emptyNew(); k:readStream(alles, conn) end
local gut = #gesehen == #beispiele
for i, b in ipairs(beispiele) do gut = gut and gesehen[i] ~= nil and b[3](gesehen[i]) end
T.ok(gut and alles.pos == #alles.bits + 1, "alle Ereignisse hintereinander in einem Strom bleiben ausgerichtet")

-- zu lange Listen duerfen das folgende Ereignis nicht verschieben
local function danach(ereignis, klasse)
    local s = strom()
    ereignis:writeStream(s, conn)
    HWNoticeEvent.new(1, "hinweis", "danach", ""):writeStream(s, conn)
    gesehen = {}
    klasse.emptyNew():readStream(s, conn)
    HWNoticeEvent.emptyNew():readStream(s, conn)
    return gesehen[2] ~= nil and gesehen[2].textKey == "danach" and s.pos == #s.bits + 1, gesehen[1]
end
local viele, known = {}, {}
for i = 1, 25 do viele[i] = { objectId = i } end
for i = 1, 205 do known[i] = { "m" .. i, 1, i } end
local ok, a = danach(HWOwnedEvent.new(viele, 1), HWOwnedEvent)
T.ok(ok, "25 Fahrzeuge: das naechste Ereignis bleibt lesbar")
T.eq(a ~= nil and #a.vehicles, 20, "hoechstens 20 Fahrzeuge je Ereignis")
ok = danach(HWRequestEvent.new(known), HWRequestEvent)
T.ok(ok, "205 bekannte Staende: das naechste Ereignis bleibt lesbar")
for i, cls in ipairs(KLASSEN) do cls.run = alt[i] end

-- ------------------------------------------------------------------ abgeschnitten: nie ein Fehler, nie eine Wirkung
local function geld() return g_farmManager:getFarmById(1).money, g_farmManager:getFarmById(2).money end
local function abschneiden(ereignis, klasse, seite, was)
    local voll = strom()
    ereignis:writeStream(voll, seite)
    local fehler, schritte = nil, 0
    for n = 0, #voll.bits - 1, 7 do
        local s = strom()
        for i = 1, n do s.bits[i] = voll.bits[i] end
        local ok2, err = pcall(function() klasse.emptyNew():readStream(s, seite) end)
        if not ok2 then fehler = fehler or (n .. " Bits: " .. tostring(err)) end
        schritte = schritte + 1
    end
    T.ok(fehler == nil and schritte > 0, "abgeschnitten ohne Fehler: " .. was .. " " .. tostring(fehler or ""))
end
setup()
conn = Stub.newConnection(1, false)
local g1, g2 = geld()
abschneiden(HWActionEvent.new("bank", "festgeld_neu", HW.codec.encode({ betrag = 50000, laufzeit = 6 })), HWActionEvent, conn, "Aktion")
abschneiden(HWRequestEvent.new({ { "core", 0, 5 }, { "bank", 1, 2 } }), HWRequestEvent, conn, "Nachfrage")
T.eq((select(1, geld())), g1, "abgeschnittene Aktion bucht nichts (Hof 1)")
T.eq((select(2, geld())), g2, "abgeschnittene Aktion bucht nichts (Hof 2)")

setup({ alle = true, server = false })
abschneiden(HWStateEvent.new("core", 0, 1, HW.codec.encode({ a = 1, b = string.rep("y", 1500) })), HWStateEvent, CLIENT_SEITE, "Stand")
abschneiden(HWStateEvent.new("menu", 1, 1, HW.codec.encode({ x = { 1, 2, 3 } })), HWStateEvent, CLIENT_SEITE, "Menue-Stand")
abschneiden(HWNoticeEvent.new(1, "hinweis", "hw_core_ohne_hof", HW.codec.encode({ "a" })), HWNoticeEvent, CLIENT_SEITE, "Meldung")
abschneiden(HWOwnedEvent.new({ { objectId = 7 } }, 1), HWOwnedEvent, CLIENT_SEITE, "Eigentum")

-- ------------------------------------------------------------------ Zufallsmuell
local saat = 12345
local function zufall(n) saat = (saat * 16807) % 2147483647; return saat % n end
local function muell()
    local s = strom()
    for i = 1, zufall(400) do s.bits[i] = zufall(2) end
    return s
end
local function fuzz(klasse, seite, was)
    local fehler = nil
    for i = 1, 300 do
        local ok2, err = pcall(function() klasse.emptyNew():readStream(muell(), seite) end)
        if not ok2 then fehler = fehler or (i .. ": " .. tostring(err)) end
    end
    T.ok(fehler == nil, "Zufallsdaten ohne Fehler: " .. was .. " " .. tostring(fehler or ""))
end
fuzz(HWStateEvent, CLIENT_SEITE, "Stand"); fuzz(HWNoticeEvent, CLIENT_SEITE, "Meldung"); fuzz(HWOwnedEvent, CLIENT_SEITE, "Eigentum")
setup()
conn = Stub.newConnection(1, false)
fuzz(HWActionEvent, conn, "Aktion"); fuzz(HWRequestEvent, conn, "Nachfrage")
local boese = { "", "n", "t999999;", "t1;t1;t1;", "s999999:x", "nnan;", "ninf;", "b", string.rep("t1;n1;", 100) }
for _, text in ipairs(boese) do
    local ok2 = pcall(function()
        local s = strom(); HWActionEvent.new("bank", "festgeld_neu", text):writeStream(s, conn); HWActionEvent.emptyNew():readStream(s, conn)
    end)
    T.ok(ok2, "kaputte Argumente: " .. string.sub(text, 1, 20))
end

-- ------------------------------------------------------------------ jede Aktion mit unsinnigen Werten
setup()
conn = Stub.newConnection(1, false)
local AKTIONEN = {
    bank = { "dispo_antrag", "dispo_halbieren", "dispo_kuendigen", "festgeld_12", "festgeld_3", "festgeld_6", "festgeld_aufloesen",
        "festgeld_neu", "fz_abloesen", "fz_antrag", "fz_auskunft", "fz_pause", "fz_rueckgabe", "fz_rueckstand", "fz_sonder",
        "fz_storno", "fz_strecken", "hk_abloesen", "hk_annehmen", "hk_antrag", "hk_linie_schliessen", "hk_linie_zurueck",
        "hk_sonder", "hk_verwerfen", "test" },
    pg = { "p8_beantragen", "test" }, rl = { "test" }, amt = { "test" }, btr = { "test" },
    core = { "abbau", "dump", "gelesen", "lieferinfo", "menu", "modul", "monat", "plan", "set", "status", "test", "umschalten", "wert", "zeitraffer" },
}
local WERTE = { "x", -1, 0, 1e18, 0.5, true, { {} }, "" }
local function args(v)
    return { v, v, v, id = v, betrag = v, laufzeit = v, zweck = v, jahre = v, monate = v, zins100 = v, rate = v, stand = v, nr = v,
        anzahlung = v, xml = v, cfg = v, sale = v, uid = v, key = v, wert = v, preis = v }
end
g1, g2 = geld()
local zustand, an = HW.state(), HW.codec.encode(HW.settings.on)
local fehler = nil
local function logFehler() local n = 0; for zeile in string.gmatch(modLog(), "[^\n]+") do if string.find(zeile, "FEHLER", 1, true) or string.find(zeile, "Error", 1, true) then n = n + 1; fehler = fehler or zeile end end return n end
local start = logFehler(); fehler = nil
for modul, namen in pairs(AKTIONEN) do
    for _, name in ipairs(namen) do
        for _, v in ipairs(WERTE) do
            local ok2, err = pcall(function()
                local s = strom(); HWActionEvent.new(modul, name, HW.codec.encode(args(v))):writeStream(s, conn); HWActionEvent.emptyNew():readStream(s, conn)
            end)
            if not ok2 then fehler = fehler or (modul .. "." .. name .. " " .. tostring(err)) end
        end
    end
end
local neu = logFehler() - start
T.ok(neu == 0 and fehler == nil, "unsinnige Werte: kein Fehler " .. tostring(fehler or ""))
local fest = 0
for _, fg in ipairs(HWBank.hof(1).festgeld or {}) do fest = fest + fg.betrag end
local konto1 = (select(1, geld()))
T.ok(konto1 >= 0 and konto1 + fest == g1, "Geld geht hoechstens als Festgeld weg, nichts entsteht oder verschwindet " .. konto1 .. "+" .. fest)
T.eq((select(2, geld())), g2, "unsinnige Werte bewegen kein Geld (Hof 2)")
T.eq(HW.state(), zustand, "ein Spieler ohne Admin baut nichts ab")
T.eq(HW.codec.encode(HW.settings.on), an, "und schaltet keinen Baustein um")

-- unlesbare Argumente sind keine leeren Argumente: sonst wuerde "Festgeld anlegen" den Mindestbetrag buchen
setup()
conn = Stub.newConnection(1, false)
g1 = (geld())
for _, text in ipairs({ "", "t2;s1:a", "Muell" }) do
    local s = strom(); HWActionEvent.new("bank", "festgeld_neu", text):writeStream(s, conn); HWActionEvent.emptyNew():readStream(s, conn)
end
T.eq((geld()), g1, "unlesbare Argumente: nichts gebucht")
T.eq(#(HWBank.hof(1).festgeld or {}), 0, "kein Festgeld angelegt")

-- ------------------------------------------------------------------ vertauschte Reihenfolge
setup()
conn = Stub.newConnection(1, false)
local function tu(c, name, a)
    local s = strom(); HWActionEvent.new("bank", name, HW.codec.encode(a or {})):writeStream(s, c); HWActionEvent.emptyNew():readStream(s, c)
end
g1 = (geld())
tu(conn, "hk_annehmen"); tu(conn, "hk_verwerfen"); tu(conn, "fz_storno", { nr = 1 }); tu(conn, "festgeld_aufloesen", { id = 1 })
tu(conn, "fz_sonder", { id = 1, betrag = 1000 }); tu(conn, "fz_abloesen", { id = 1 })
T.eq((select(1, geld())), g1, "Antwort vor der Frage: nichts gebucht")
local st = HWBank.hof(1)
T.eq(#(st.festgeld or {}), 0, "und nichts angelegt"); T.eq(st.hkAngebot, nil, "kein Angebot")

-- ------------------------------------------------------------------ 6 Spieler, zwei Hoefe
setup()
local spieler = {}
for i = 1, 6 do spieler[i] = Stub.newConnection(i <= 3 and 1 or 2, false); spieler[i].uid = "spieler" .. i end
for i = 1, 6 do Stub.join(spieler[i]) end
for f = 1, 2 do g_farmManager:getFarmById(f).money = 500000 end
for i = 1, 6 do tu(spieler[i], "festgeld_neu", { betrag = 50000, laufzeit = 6, stand = HWBank.hof(spieler[i].farmId).festgeldNr }) end
T.eq(#HWBank.hof(1).festgeld, 3, "Hof 1: drei Spieler nacheinander, drei Festgelder")
T.eq(#HWBank.hof(2).festgeld, 3, "Hof 2: ebenso")
local alt1, alt2 = HWBank.hof(1).festgeldNr, HWBank.hof(2).festgeldNr
for i = 1, 6 do tu(spieler[i], "festgeld_neu", { betrag = 50000, laufzeit = 6, stand = spieler[i].farmId == 1 and alt1 or alt2 }) end
T.eq(#HWBank.hof(1).festgeld, 4, "Hof 1: drei gleichzeitige Drucke ergeben EIN weiteres")
T.eq(#HWBank.hof(2).festgeld, 4, "Hof 2: ebenso")
HW.notify(1, "hinweis", "hw_core_speichern_fehler")
Stub.update(9000)
local fremd = nil
for i = 1, 6 do
    for _, p in ipairs(spieler[i].sent) do
        local f = p.event.farmId
        if f ~= nil and f ~= 0 and f ~= spieler[i].farmId then fremd = fremd or (i .. " " .. p.className .. " Hof " .. f) end
    end
end
T.ok(fremd == nil, "kein Spieler bekommt etwas vom anderen Hof " .. tostring(fremd or ""))
for i = 1, 6 do
    local n = 0
    for _, p in ipairs(spieler[i].sent) do if p.event.textKey == "hw_core_speichern_fehler" then n = n + 1 end end
    T.eq(n, i <= 3 and 1 or 0, "Meldung Hof 1 an Spieler " .. i)
end
