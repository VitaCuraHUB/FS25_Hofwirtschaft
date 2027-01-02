-- Rueckmeldung bei den Aufgaben: jeder gezaehlte Baum und Stamm wird bestaetigt, am Ende steht, was noch fehlt.
reloadMod{ dedicated = true }
local JP = JStub.setup({ dedicated = false })
local R = JP.rueck
T.ok(R ~= nil and JP.ablade ~= nil, "geladen")

-- wann lohnt eine Meldung?
T.ok(not R.faellig(2, 2, 6, true), "nichts getan: nichts sagen")
T.ok(R.faellig(0, 1, 6, true) and R.faellig(3, 4, 6, true) and R.faellig(5, 6, 6, true), "bei sechs Baeumen zaehlt jeder")
T.ok(R.faellig(0, 1, 40, true) and not R.faellig(1, 2, 40, true), "bei vierzig Setzlingen nicht jeder")
T.ok(R.faellig(19, 20, 40, true) and not R.faellig(20, 21, 40, true) and R.faellig(39, 40, 40, true), "aber Haelfte und Ende")
T.ok(R.faellig(0, 0.1, 3, false) and not R.faellig(0.1, 0.2, 3, false) and not R.faellig(1.6, 2.1, 3, false), "Hektar: erstes Stueck")
T.ok(R.faellig(1.4, 1.6, 3, false) and R.faellig(2.9, 3, 3, false), "Hektar: Haelfte und Ende")
T.ok(not R.faellig(3, 1, 6, true), "weniger als vorher: nichts")

-- ein Takt nach dem anderen
local gesagt = {}
R.zeige = function(text) gesagt[#gesagt + 1] = text end
local br = HW.brett
local altStelle = br.stellenName
br.stellenName = function(t) return t.sname end
local function jahr(o)
    return { reihe = { id = "scheune", kapitel = 1, zustand = o.zustand or "etappe", etappe = o.etappe or 1, ok = o.ok or 0, soll = 2,
        betrag = 2500, bezahlt = o.bezahlt == true, wege = {
            { kid = "JF_holzofen", seite = "feld", ok = o.feld == true, zahlen = { { o.baum or 0, 6 }, { o.stamm or 0, 1 } },
                teile = { { key = "hw_brett_s_faellen", o.baum or 0, 6 },
                    { key = (o.stamm or 0) >= 1 and "hw_brett_s_stammDa" or "hw_brett_s_stamm", "Wagonbauer" } } },
            { kid = "JT_aufnahme", seite = "tiere", ok = o.tiere == true, zahlen = { { o.futter or 0, 8500 } },
                teile = { { key = "hw_brett_s_trog", o.futter or 0, 8500 } } } } } }
end
local function takt(o)
    gesagt = {}
    return R.pruefe(1, nil, jahr(o))
end
local function T_(key, ...) return HW.menu.cell({ key = key, ... }) end
T.eq(takt({ baum = 2 }), 0, "beim ersten Mal wird nur gemerkt")
takt({ baum = 3 })
T.ok(#gesagt == 1 and gesagt[1] == T_("hw_brett_s_faellen", 3, 6), "Baum gezaehlt: " .. tostring(gesagt[1]))
T.eq(takt({ baum = 3 }), 0, "nichts Neues, nichts sagen")
takt({ baum = 3, stamm = 1 })
T.ok(#gesagt == 1 and gesagt[1] == T_("hw_brett_s_stammDa", "Wagonbauer"), "Stamm angekommen, obwohl Baeume fehlen: " .. tostring(gesagt[1]))
takt({ baum = 6, stamm = 1, feld = true, ok = 1 })
T.ok(#gesagt == 1, "fertig: nur ein Satz, nicht auch noch der letzte Baum")
T.ok(string.find(gesagt[1], T_("hw_jf_rueck_rest_tiere", T_("hw_jp_z_JT_aufnahme_t")), 1, true) ~= nil, "und was noch fehlt: " .. tostring(gesagt[1]))
T.ok(string.find(gesagt[1], T_("hw_jf_rueck_oder"), 1, true) == nil, "ohne bezahlte Rechnung kein Mach du den Rest")
T.eq(takt({ baum = 6, stamm = 1, feld = true, ok = 1 }), 0, "nur einmal")
takt({ baum = 6, stamm = 1, feld = true, ok = 2, tiere = true, futter = 8500 })
T.ok(#gesagt == 1 and string.find(gesagt[1], T_("hw_jf_rueck_rechnung", HW.menu.cell({ geld = 2500 })), 1, true) ~= nil, "dann fehlt die Rechnung: " .. tostring(gesagt[1]))
T.eq(takt({ zustand = "warten" }), 0, "Etappe vorbei: das meldet der Server")
T.eq(takt({ etappe = 2, baum = 1 }), 0, "neue Etappe: nur gemerkt")
takt({ etappe = 2, baum = 0 })
T.eq(#gesagt, 0, "zurueck: still")
R.pruefe(2, nil, jahr({ baum = 5 }))
T.eq(#gesagt, 0, "anderer Hof: von vorn")
takt({ baum = 1, bezahlt = true }); takt({ baum = 1, futter = 300, bezahlt = true })
T.ok(#gesagt == 1 and gesagt[1] == T_("hw_brett_s_trog", 300, 8500), "erstes Futter: " .. tostring(gesagt[1]))
takt({ baum = 6, stamm = 1, feld = true, tiere = true, ok = 2, futter = 8500, bezahlt = true })
T.ok(#gesagt == 2, "zwei auf einmal: zwei Saetze")
T.ok(string.find(gesagt[1], "hw_", 1, true) == nil, "kein roher Schluessel: " .. tostring(gesagt[1]))

-- ist die Rechnung bezahlt, steht der Ausweg dabei, und es wird die Arbeit genannt, nicht die Geschichte
do
    local function lauf(vor, nach)
        R.weg(); gesagt = {}
        R.pruefe(1, nil, vor); R.pruefe(1, nil, nach)
        return gesagt[1] or ""
    end
    local a, b = jahr({ baum = 5, bezahlt = true }), jahr({ baum = 6, stamm = 1, feld = true, ok = 1, bezahlt = true })
    b.reihe.kannRest = true
    T.ok(string.find(lauf(a, b), T_("hw_jf_rueck_oder"), 1, true) ~= nil, "Mach du den Rest: " .. tostring(gesagt[1]))
    T.ok(string.find(gesagt[1], T_("hw_jp_z_JF_holzofen_t"), 1, true) ~= nil, "nennt die Arbeit")
end

-- Dorfbrett-Zettel: Fortschritt ja, "fertig" meldet der Server
local function zettel(o)
    return { zettel = { { id = 7, an = o.an ~= false, fertig = o.fertig, teile = { { art = "faellen", ziel = 4, stand = o.n or 0 } } } } }
end
local altZelle = br.standZelle
br.standZelle = function(_, t) return { key = "hw_brett_s_" .. t.art, t.stand, t.ziel } end
R.weg(); gesagt = {}
R.pruefe(1, zettel({ n = 0 }), nil); R.pruefe(1, zettel({ n = 1 }), nil)
T.ok(#gesagt == 1 and gesagt[1] == T_("hw_brett_s_faellen", 1, 4), "Zettel: " .. tostring(gesagt[1]))
gesagt = {}
R.pruefe(1, zettel({ n = 4, fertig = true }), nil)
T.eq(#gesagt, 0, "fertiger Zettel: der Server sagt es")
R.pruefe(1, zettel({ n = 1, an = false }), nil); R.pruefe(1, zettel({ n = 2, an = false }), nil)
T.eq(#gesagt, 0, "nicht angenommen: still")

br.standZelle = altZelle
br.stellenName = altStelle

-- ein kaputter Datensatz reisst nichts mit
T.ok(pcall(R.pruefe, 1, nil, { reihe = { zustand = "etappe", wege = { { kid = "x" } } } }), "halbe Daten: kein Fehler")

-- genau eine fehlende Aufgabe: Einzahl
do
    R.weg(); gesagt = {}
    local a, b = jahr({ baum = 5 }), jahr({ baum = 6, stamm = 1 })
    a.reihe.soll, b.reihe.soll = 1, 1
    b.reihe.wege[3] = { kid = "JT_aufnahme", seite = "tiere", ok = false, zahlen = { { 0, 1 } }, teile = { { key = "hw_brett_s_trog", 0, 1 } } }
    a.reihe.wege[3] = b.reihe.wege[3]
    b.reihe.wege[1].ok = true
    R.pruefe(1, nil, a); R.pruefe(1, nil, b)
    T.ok(gesagt[1] ~= nil and string.find(gesagt[1], T_("hw_jf_rueck_rest_eine"), 1, true) ~= nil, "eine Aufgabe fehlt: " .. tostring(gesagt[1]))
end
