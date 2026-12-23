-- FS25_Hofwirtschaft - Betrieb (btr): V1 Unwetter (Hagel, Sturm) - REINE Rechenlogik, kein Zugriff aufs Spiel.
-- Entscheidung 3 (23.12.2026): Hagel- und Sturmschaeden haengen an echten Unwettern der Karte statt an einem Wuerfel.
-- Alles hier ist ohne Spiel pruefbar (tests/btr/test_07_wetter.lua). Die Anbindung ans Spiel steht in BtrWetter.lua.
-- Zufall ist deterministisch aus (Ereignis, Hof, Feld): derselbe Spielstand liefert dasselbe Ergebnis, das Log laesst sich nachrechnen.

BtrWetterCalc = {}
local K = BtrWetterCalc

local function clamp(x, lo, hi)
    if x < lo then return lo end
    if x > hi then return hi end
    return x
end

local function rund(x)
    return math.floor(x + 0.5)
end

-- ------------------------------------------------------------------ Zufall (MINSTD, nur Ganzzahlen unter 2^47)

-- Zahl in (0,1) aus bis zu vier Ganzzahlen. Gleiche Eingabe = gleiches Ergebnis. Nichtlinear (h*h), damit zwei Aufrufe,
-- die sich nur im letzten Teil unterscheiden, nicht zusammenhaengen (ein reines MINSTD tat das: u2 = u1 + Konstante).
-- Grenzen: h < 94.906.249, also h*h + h*48.271 unter 2^53 (exakt in Lua-Zahlen).
local HM = 94906249

function K.hash01(a, b, c, d)
    local h = 1
    local teile = { a or 0, b or 0, c or 0, d or 0 }
    for i = 1, 4 do
        h = (h * h + h * 48271 + (math.floor(teile[i]) % HM) + 7919 * i + 1) % HM
    end
    for _ = 1, 4 do h = (h * h + h * 48271 + 12345) % HM end
    if h == 0 then h = 1 end
    return h / HM
end

-- ------------------------------------------------------------------ Ereignis-Kennung

K.TAG_MS = 86400000

-- fortlaufende Zeit in ms (Tag und Tageszeit wie in WeatherInstance.startDay / startDayTime)
function K.kennung(tag, tagesZeitMs)
    return (tag or 0) * K.TAG_MS + (tagesZeitMs or 0)
end

-- items = { { key = <Kennung>, typ = "HAIL" | "TWISTER" | ... }, ... } in Reihenfolge der Vorhersage;
-- jetzt = Kennung der aktuellen Spielzeit; letzte = zuletzt behandelte Kennung (oder nil);
-- gesucht = { HAIL = true, TWISTER = true }.
-- Liefert das erste Unwetter, das schon begonnen hat und noch nicht behandelt ist (oder nil).
function K.naechstesUnbehandeltes(items, jetzt, letzte, gesucht)
    for _, it in ipairs(items or {}) do
        if gesucht[it.typ] and it.key <= jetzt and (letzte == nil or it.key > letzte) then return it end
    end
    return nil
end

-- ------------------------------------------------------------------ Haeufigkeit aus den Wettertabellen der Karte

-- saisons = { { objekte = { { typ = "HAIL", gewicht = 5, dauerStd = 2.0, verfuegbar = true }, ... } }, ... }
-- Wie Weather:getRandomWeatherObjectVariation: je Wetterwechsel zieht das Spiel ein Objekt nach Gewicht (nur verfuegbare),
-- danach laeuft das Wetter dauerStd Stunden, dann der naechste Wechsel. Ereignisse je Spieltag = 24 / mittlere Dauer * Anteil.
-- Ein Jahr hat 12 Monate zu tageProMonat Tagen, verteilt gleichmaessig auf die Jahreszeiten der Karte.
function K.jahresEreignisse(saisons, typ, tageProMonat)
    local n = #saisons
    if n == 0 then return 0 end
    local tageSaison = 12 * (tageProMonat or 1) / n
    local summe = 0
    for _, s in ipairs(saisons) do
        local w, e, wTyp = 0, 0, 0
        for _, o in ipairs(s.objekte) do
            if o.verfuegbar ~= false and (o.gewicht or 0) > 0 then
                w = w + o.gewicht
                e = e + o.gewicht * (o.dauerStd or 1)
                if o.typ == typ then wTyp = wTyp + o.gewicht end
            end
        end
        if w > 0 and e > 0 then
            summe = summe + tageSaison * (24 / (e / w)) * (wTyp / w)
        end
    end
    return summe
end

-- ------------------------------------------------------------------ Lage (Rueckfall und Schalter)

-- l = { katastrophen = "an" | "aus" | "sichtbar" | "unbekannt", nHagel = <Ereignisse je Jahr laut Karte>, nSturm = ..., rueckfall = 0|1, wetterAn = 0|1 }
-- Liefert Hagel-Modus "wetter" | "rueckfall" | "wuerfel" (nur bei wetterAn = 0) | "keiner" und Sturm-Modus "wetter" | "keiner".
-- "keiner" heisst: kein Schaden, keine Praemie dafuer. Nur wenn der Spielstand Naturkatastrophen erlaubt (an/unbekannt).
function K.modus(l)
    if (l.wetterAn or 1) == 0 then return "wuerfel", "keiner" end      -- Schalter aus: alte Logik (Wuerfel, nur Hagel)
    local darf = (l.katastrophen == "an" or l.katastrophen == "unbekannt")
    local hagel, sturm = "keiner", "keiner"
    if darf then
        if (l.nHagel or 0) > 0 then
            hagel = "wetter"
        elseif (l.rueckfall or 0) == 1 then
            hagel = "rueckfall"
        end
        if (l.nSturm or 0) > 0 then sturm = "wetter" end
    end
    return hagel, sturm
end

-- ------------------------------------------------------------------ Schweregrad eines Hagelereignisses

-- windKmh: Windgeschwindigkeit der Variante, windMittel: Mittel aller Hagel-Varianten, dauerMs: Dauer laut Vorhersage,
-- dauerMittelMs: mittlere Dauer. Liefert fv (Wind) und fd (Dauer); 1 = durchschnittlich.
function K.schwere(windKmh, windMittel, dauerMs, dauerMittelMs)
    local fv, fd = 1, 1
    if type(windKmh) == "number" and type(windMittel) == "number" and windMittel > 0 then
        fv = clamp(windKmh / windMittel, 0.5, 1.6)
    end
    if type(dauerMs) == "number" and type(dauerMittelMs) == "number" and dauerMittelMs > 0 then
        fd = clamp(dauerMs / dauerMittelMs, 0.4, 1.6)
    end
    return fv, fd
end

-- Mittlerer relativer Schaden je Ereignis (Anteil am Wert der gefaehrdeten Fruechte), so dass der Jahresmittel
-- `jahrProzent` bleibt, egal wie viele Ereignisse die Karte oder die Tage je Monat bringen.
function K.jeEreignis(jahrProzent, nJahr)
    if nJahr == nil or nJahr <= 0 then return 0 end
    return (jahrProzent / 100) / nJahr
end

-- ------------------------------------------------------------------ Hagelschaden eines Hofs

-- felder = { { id = 7, ha = 12.5, wert = 37500 }, ... }   wert = Wert der stehenden, gefaehrdeten Frucht in Euro
-- ereignis = { key = <Kennung>, farmId = 1, fv = 1.1, fd = 0.9, rate = 0.0095 }
-- opt = { treffer = 25 (%), feldMax = 50 (%), ereignisMax = 15 (%) }
-- Liefert { schaden = Euro, felder = Zahl getroffener Felder, ha = getroffene Flaeche, haGesamt, wert, liste = { {id, grad, schaden} } }
function K.hagel(felder, ereignis, opt)
    local res = { schaden = 0, felder = 0, ha = 0, haGesamt = 0, wert = 0, liste = {} }
    local fvd = (ereignis.fv or 1) * (ereignis.fd or 1)
    local rate = ereignis.rate or 0
    local pBasis = clamp((opt.treffer or 25) / 100, 0.02, 1)
    local p = clamp(pBasis * fvd, 0.02, 0.95)              -- Trefferwahrscheinlichkeit je Feld
    local e = rate * fvd                                   -- Erwartung je Feld
    local mittelGrad = e / p                               -- Schadensgrad eines getroffenen Feldes im Mittel
    local feldMax = (opt.feldMax or 50) / 100
    local summe = 0
    for _, f in ipairs(felder) do
        if (f.wert or 0) > 0 and (f.ha or 0) > 0 then
            res.haGesamt = res.haGesamt + f.ha
            res.wert = res.wert + f.wert
            local u1 = K.hash01(ereignis.key, ereignis.farmId, f.id, 1)
            if u1 < p then
                local u2 = K.hash01(ereignis.key, ereignis.farmId, f.id, 2)
                local u3 = K.hash01(ereignis.key, ereignis.farmId, f.id, 3)
                -- 80 % leichte Schaeden (0,2 bis 0,8 des Mittels), 20 % schwere (2 bis 4 des Mittels): Mittel = 1
                local x
                if u2 < 0.8 then x = 0.2 + 0.6 * u3 else x = 2.0 + 2.0 * u3 end
                local grad = clamp(mittelGrad * x, 0, feldMax)
                local s = f.wert * grad
                summe = summe + s
                res.felder = res.felder + 1
                res.ha = res.ha + f.ha
                res.liste[#res.liste + 1] = { id = f.id, grad = grad, schaden = rund(s) }
            end
        end
    end
    local deckel = res.wert * (opt.ereignisMax or 15) / 100
    if summe > deckel then summe = deckel end
    res.schaden = rund(summe)
    return res
end

-- ------------------------------------------------------------------ Leistung der Versicherung

-- gedeckt: deckt das Paket diese Art? Eigenanteil in Prozent vom Schaden (Franchise), Bagatellgrenze in Euro (darunter zahlt niemand).
function K.erstattung(gedeckt, schaden, eigenanteilProzent, bagatell)
    if not gedeckt or schaden == nil or schaden <= 0 then return 0 end
    if schaden < (bagatell or 0) then return 0 end
    return rund(schaden * (1 - clamp((eigenanteilProzent or 0), 0, 100) / 100))
end

-- ------------------------------------------------------------------ Sturm (Twister)

-- Abstand eines Punktes zur Strecke a-b (alles in Metern)
function K.abstandStrecke(px, pz, ax, az, bx, bz)
    local dx, dz = bx - ax, bz - az
    local l2 = dx * dx + dz * dz
    local t = 0
    if l2 > 0 then t = clamp(((px - ax) * dx + (pz - az) * dz) / l2, 0, 1) end
    local cx, cz = ax + t * dx, az + t * dz
    local ex, ez = px - cx, pz - cz
    return math.sqrt(ex * ex + ez * ez)
end

-- Feld als Kreis (Mittelpunkt x/z, Flaeche in ha); der Twister trifft es, wenn die Strecke naeher kommt als Radius + Schneise.
function K.sturmTrifft(feld, ax, az, bx, bz, schneise)
    local r = math.sqrt((feld.ha or 0) * 10000 / math.pi)
    return K.abstandStrecke(feld.x, feld.z, ax, az, bx, bz) <= r + (schneise or 0)
end

-- Schaden an den getroffenen Feldern: zerstoerter Anteil `grad` (0..1) des Fruchtwerts. Nur zur Berechnung der Leistung.
function K.sturm(felder, grad)
    local res = { schaden = 0, felder = 0, ha = 0, wert = 0 }
    for _, f in ipairs(felder) do
        if (f.wert or 0) > 0 then
            res.felder = res.felder + 1
            res.ha = res.ha + (f.ha or 0)
            res.wert = res.wert + f.wert
            res.schaden = res.schaden + f.wert * grad
        end
    end
    res.schaden = rund(res.schaden)
    return res
end

-- ------------------------------------------------------------------ Wert der Frucht

-- Ertragswert eines Feldes in Euro: ha * Liter je qm * 10.000 * Preis je Liter. Fehlt etwas: Ersatzwert je ha.
function K.feldWert(ha, literJeQm, preisJeLiter, ersatzJeHa)
    if type(ha) ~= "number" or ha <= 0 then return 0 end
    if type(literJeQm) == "number" and literJeQm > 0 and type(preisJeLiter) == "number" and preisJeLiter > 0 then
        return rund(ha * literJeQm * 10000 * preisJeLiter)
    end
    return rund(ha * (ersatzJeHa or 0))
end

-- Ist der Fruchtstand empfindlich? state = Wachstumszustand des Feldes. desc = Frucht (min/max aus dem Spiel):
-- zwischen "minDisasterDestructionState" und dem Ende der Erntereife (maxHarvestingGrowthState). Nicht: abgeerntet, verdorrt.
function K.anfaellig(state, minStufe, maxErnte)
    if type(state) ~= "number" or type(minStufe) ~= "number" or type(maxErnte) ~= "number" then return false end
    return state >= minStufe and state <= maxErnte and state > 0
end

-- ------------------------------------------------------------------ Rueckfall ohne Wetter (Wuerfel mit gleichem Jahresmittel)

-- Wahrscheinlichkeit je Monat, dass der Rueckfall-Hagel kommt: nJahr Ereignisse im Jahr, verteilt auf die Hagelmonate
-- (hagelMonate = Zahl der Monate, in denen er moeglich ist, hier 6: Maerz bis August)
function K.rueckfallChance(nJahr, hagelMonate)
    if nJahr == nil or nJahr <= 0 or hagelMonate == nil or hagelMonate <= 0 then return 0 end
    return clamp(nJahr / hagelMonate, 0, 1)
end

-- Kalendermonate des Rueckfalls (Fruehling und Sommer der Nordhalbkugel, wie die Tabellen der Grundkarten): Maerz bis August
function K.rueckfallMonat(moy)
    return moy ~= nil and moy >= 3 and moy <= 8
end

-- ------------------------------------------------------------------ Ursache der Tierschaeden (nachvollziehbar)

K.TIER_URSACHEN = { "seuche", "brand" }

-- 70 % Seuche, 30 % Stallbrand; deterministisch aus Monat und Hof, damit das Log es erklaert
function K.tierUrsache(monat, farmId, tiere)
    local u = K.hash01(monat or 0, farmId or 0, tiere or 0, 7)
    if u < 0.7 then return "seuche", u end
    return "brand", u
end
