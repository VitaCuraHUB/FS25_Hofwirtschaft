-- FS25_Hofwirtschaft - Jahresprogramm: Taten (Aktionen vom Gespraech, Fenster und Menue) und die Zusatzsicht
-- fuer den Spieler-PC. Der Server entscheidet, die PCs zeigen an. Im Spiel gesehen (02.01.2027): Annehmen, Waehlen, Bezahlen; die uebrigen Taten sind offen.
--
-- FORM VON JP.sichtExtra(farmId, v, slot)  (Server; steht fuer jeden Platz auch flach in data[slot] der Sicht):
--   teile        { feld = "offen"|"fertig", tiere = "offen"|"fertig" }  nur laufende Etappe (fehlt eine Seite: nil)
--   zwei         true, wenn beide Teile noetig sind (neue Regel); alte laufende Etappen: false
--   rest         Monat, in dem "Mach du den Rest" gedrueckt wurde, sonst nil
--   kannRest     true, wenn der Knopf jetzt geht (Rechnung bezahlt und genau ein Teil fertig)
--   wer          { feld = Spielername, tiere = Spielername }  wer den Teil fertig gemacht hat (kann leer sein)
--   gem          { art = "suche", ort = Ortsname, orte = { a, b }, wer = Personschluessel, ok = bool } oder nil
--   griff        { [etappe] = Spielername oder "" }  gemachte Handgriffe
--   griffHier    Name des Handgriffs dieser Etappe ("plane", "haube", ...) oder nil
--   griffGemacht true, wenn der Handgriff dieser Etappe schon gemacht ist
--   moment       { anlasser = { monat, zuZweit, wer = { "A", "B" } } } oder {}
--   momentFaellig "anlasser", wenn der Moment jetzt dran ist und noch nicht war, sonst nil
--   lack         "alt" | "neu" | nil
--   lackFrage    true, wenn in dieser Etappe noch gewaehlt werden kann
--   ersparnis    Euro, die "Wie frueher" spart bzw. gespart hat (0, wenn nicht mehr moeglich)
--   anteil       Eigenanteil des Hofs (v.e)
--   rechnung     Betrag der laufenden Rechnung (0 ohne)
--   stall        { tiere, gesund, trog = bool, ok = bool } der letzten Stallpruefung, sonst nil
--   stallFaellig true, wenn Dr. Sommer jetzt pruefen kann
-- Weil "wer" in der Sicht schon der Personschluessel ist (data[slot].wer), heisst die Tabelle dort "teilWer";
-- data[slot].extra ist die vollstaendige Tabelle wie oben.
-- data.fertig[i] bekommt: bewaehrt (false = wartet auf 30 Minuten Betrieb, nil = alter Eintrag), ausfahrt (Monat).
-- data.wartet = { id, kapitel, ab } fuer das liegengebliebene Startangebot.
--
-- Aktionen (HW.net.sendAction("jahr", name, args), Argumente als Liste):
--   gAnnehmen{slot,id,kapitel}  gWaehlen{slot,i,kennung}  gAuswahl{slot,groesse,art,seite}  gTausch{slot,i,kid}
--   gAbholen{slot}  gRest{slot}  gGriff{slot}  gFund{slot,ort}
--   gMoment{slot,art,zuZweit}   gPruefung{slot}   gLack{slot,wahl}  gAusfahrt{index}

local JP = HW.jahr

local function kopie(t)
    local out = {}
    for k, v in pairs(t or {}) do
        out[k] = type(v) == "table" and kopie(v) or v
    end
    return out
end

-- wie viele Etappen sind vorbei
local function vorbei(v, d)
    if v.zustand == "etappe" then return math.max(0, (v.etappe or 1) - 1) end
    if v.zustand == "uebergabe" then return #d.etappen end
    return v.etappe or 0
end

-- der Moment, der jetzt dran ist (Name) oder nil
function JP.momentFaellig(v, d)
    if v == nil or d == nil or (v.zustand ~= "etappe" and v.zustand ~= "warten" and v.zustand ~= "uebergabe") then return nil end
    for i = 1, vorbei(v, d) do
        local art = d.etappen[i] ~= nil and d.etappen[i].moment or nil
        if art ~= nil and (v.moment or {})[art] == nil then return art end
    end
    return nil
end

-- was "Wie frueher" an der laufenden Rechnung spart
function JP.ersparnis(v, d)
    local et = d ~= nil and d.etappen[v.etappe or 0] or nil
    if et == nil or not et.lack or v.zustand ~= "etappe" or v.rechnung == nil then return 0 end
    if v.lack == "alt" then return (v.rechnung.voll or v.rechnung.betrag) - v.rechnung.betrag end
    if v.lack ~= nil or v.rechnung.ok then return 0 end
    return v.rechnung.betrag - JP.runde(v.rechnung.betrag * (1 - JP.WERTE.lackNachlass), JP.WERTE.rechnungRunde)
end

function JP.sichtExtra(farmId, v, slot)
    local d = JP.defVon(v)
    if d == nil then return {} end
    local et = v.zustand == "etappe" and d.etappen[v.etappe] or nil
    local out = { zwei = v.zwei == true, rest = v.rest, wer = kopie(v.wer), griff = kopie(v.griff), moment = kopie(v.moment),
        lack = v.lack, anteil = v.e, rechnung = v.rechnung ~= nil and v.rechnung.betrag or 0, kannRest = false,
        lackFrage = false, ersparnis = JP.ersparnis(v, d), momentFaellig = JP.momentFaellig(v, d), stallFaellig = false,
        griffGemacht = false }
    if v.gem ~= nil then out.gem = kopie(v.gem) end
    if v.stall ~= nil then out.stall = kopie(v.stall) end
    local nr = v.etappe or 0
    local griffDef = d.etappen[nr] ~= nil and d.etappen[nr].griff or nil
    if griffDef ~= nil and (v.zustand == "etappe" or v.zustand == "warten") then
        out.griffHier, out.griffGemacht = griffDef, (v.griff or {})[nr] ~= nil
    end
    if et ~= nil then
        out.teile = {}
        for _, w in ipairs(v.wege or {}) do
            if w.seite == "feld" or w.seite == "tiere" then out.teile[w.seite] = w.ok and "fertig" or "offen" end
        end
        out.kannRest = JP.kannRest(v)
        out.lackFrage = et.lack == true and v.lack == nil
        if et.pruefung == "stall" then
            for _, w in ipairs(v.wege or {}) do
                if w.seite == "tiere" and not w.ok then out.stallFaellig = true end
            end
        end
    end
    return out
end

-- ------------------------------------------------------------------ Sicht anreichern

local sichtBasis = JP.sicht
JP.sicht = function(farmId)
    local data = sichtBasis(farmId)
    local st = JP.hof(farmId)
    for _, slot in ipairs(JP.SLOTS) do
        local s, v = data[slot], st[slot]
        if s ~= nil and v ~= nil then
            local extra = JP.sichtExtra(farmId, v, slot)
            s.extra = extra
            for k, wert in pairs(extra) do
                if k ~= "wer" then s[k] = wert end
            end
            local d = JP.defVon(v)
            s.wer, s.teilWer = d ~= nil and d.wer or s.wer, extra.wer
        end
    end
    for i, f in ipairs(st.fertig) do
        local s = data.fertig ~= nil and data.fertig[i] or nil
        if s ~= nil then s.bewaehrt, s.ausfahrt = f.bewaehrt, f.ausfahrt end
    end
    if st.wartet ~= nil then data.wartet = kopie(st.wartet) end
    return data
end

-- ------------------------------------------------------------------ Taten (Server)

local PLAETZE = { reihe = true, fest = true }

-- Geld und Zusagen nur, wer im Hof ueberweisen darf (ohne Verbindung: Server)
local function darf(farmId, connection)
    if connection == nil or HW.net == nil or HW.net.hasPermission == nil then return true end
    return HW.net.hasPermission(connection, farmId, "TRANSFER_MONEY")
end

local function platz(farmId, slot)
    if not PLAETZE[slot] then return nil end
    local v = JP.hof(farmId)[slot]
    return v, JP.defVon(v)
end

local function userIdVon(connection)
    local _, userId = JP.spielerName(connection)
    return userId
end

-- die Gesundheit und die Troege, wie Dr. Sommer sie sieht: schlechtester Stall zaehlt
local function stallZahlen(hb)
    local tiere, gesund, trog = 0, nil, true
    for _, s in ipairs(hb.staelle or {}) do
        if (s.tiere or 0) > 0 then
            tiere = tiere + s.tiere
            gesund = math.min(gesund or 100, s.gesund or 0)
            local futter = 0
            pcall(function() futter = s.obj:getTotalFood() or 0 end)
            if futter <= 0 then trog = false end
        end
    end
    return tiere, math.floor((gesund or 0) + 0.5), trog
end

local TATEN = {}
JP.TATEN = TATEN

-- Reihenfolge der Argumente: siehe Dateikopf. Jede Tat prueft alles neu und wirkt nur einmal.
TATEN.gAnnehmen = function(farmId, args, connection)
    if not PLAETZE[args[1]] or not darf(farmId, connection) then return false end
    return JP.annehmen(farmId, args[1], args[2], tonumber(args[3]))
end

-- abgelehnt: dem Hof sagen, warum (das Fenster sieht sonst nur, dass nichts passiert)
local function sagen(farmId, ok, text)
    local key = not ok and type(text) == "string" and string.match(text, "^!([^|]+)") or nil
    if key then JP.post(farmId, "quittung", key) end
    return ok
end

TATEN.gWaehlen = function(farmId, args, connection)
    if not PLAETZE[args[1]] or not darf(farmId, connection) then return false end
    return sagen(farmId, JP.waehlen(farmId, args[1], tonumber(args[2]), args[3]))
end

TATEN.gAuswahl = function(farmId, args, connection)
    if not PLAETZE[args[1]] or not darf(farmId, connection) then return false end
    return sagen(farmId, JP.auswaehlen(farmId, args[1], args[2], args[3], args[4]))
end

TATEN.gTausch = function(farmId, args, connection)
    if not PLAETZE[args[1]] or not darf(farmId, connection) then return false end
    return sagen(farmId, JP.tauschen(farmId, args[1], tonumber(args[2]), args[3]))
end

TATEN.gAbholen = function(farmId, args, connection)
    if not PLAETZE[args[1]] or not darf(farmId, connection) then return false end
    local ok, text = JP.abholen(farmId, args[1], userIdVon(connection))
    local key = not ok and type(text) == "string" and string.match(text, "^!([^|]+)") or nil
    if key then JP.post(farmId, "quittung", key) end
    return ok
end

TATEN.gRest = function(farmId, args, connection)
    if not PLAETZE[args[1]] or not darf(farmId, connection) then return false end
    return JP.restAbgeben(farmId, args[1])
end

TATEN.gGriff = function(farmId, args, connection)
    local v, d = platz(farmId, args[1])
    if d == nil or (v.zustand ~= "etappe" and v.zustand ~= "warten") then return false end
    local nr = v.etappe or 0
    if d.etappen[nr] == nil or d.etappen[nr].griff == nil or (v.griff or {})[nr] ~= nil then return false end
    v.griff = v.griff or {}
    v.griff[nr] = JP.spielerName(connection) or ""
    JP.melde(farmId)
    return true
end

TATEN.gFund = function(farmId, args)
    local v = platz(farmId, args[1])
    if v == nil or v.gem == nil or (v.zustand ~= "etappe" and v.zustand ~= "warten") or args[2] ~= v.gem.ort then
        return false
    end
    return JP.gemErledigt(farmId, args[1])
end

TATEN.gMoment = function(farmId, args, connection)
    local v, d = platz(farmId, args[1])
    local art = args[2]
    if d == nil or art == nil or JP.momentFaellig(v, d) ~= art then return false end
    local wer, leute = {}, JP.spielerDesHofs(farmId)
    local ich = JP.spielerName(connection)
    -- zu zweit nur, wenn wirklich zwei vom Hof da sind
    local zuZweit = (args[3] == true or args[3] == "true" or args[3] == 1) and #leute >= 2
    if zuZweit then
        for i = 1, math.min(2, #leute) do wer[i] = leute[i].name end
    elseif ich ~= nil then
        wer[1] = ich
    end
    v.moment = v.moment or {}
    v.moment[art] = { monat = HW.month(), zuZweit = zuZweit, wer = wer }
    JP.melde(farmId)
    return true
end

TATEN.gPruefung = function(farmId, args)
    local v, d = platz(farmId, args[1])
    if d == nil or v.zustand ~= "etappe" or d.etappen[v.etappe] == nil or d.etappen[v.etappe].pruefung ~= "stall" then
        return false
    end
    local offen = false
    for _, w in ipairs(v.wege or {}) do
        if w.seite == "tiere" and not w.ok then offen = true end
    end
    if not offen then return false end
    local hb = JP.hofbild(farmId)
    if hb == nil then return false end
    local tiere, gesund, trog = stallZahlen(hb)
    local ok = JP.monatStimmt(farmId, v, "stall", hb) == true
    v.stall = { tiere = tiere, gesund = gesund, trog = trog, ok = ok, monat = HW.month() }
    if ok then JP.teilErledigt(farmId, args[1], "tiere") end
    JP.melde(farmId)
    return true
end

TATEN.gLack = function(farmId, args, connection)
    local v, d = platz(farmId, args[1])
    local wahl = args[2]
    if d == nil or v.zustand ~= "etappe" or d.etappen[v.etappe] == nil or not d.etappen[v.etappe].lack
        or v.lack ~= nil or (wahl ~= "alt" and wahl ~= "neu") or not darf(farmId, connection) then
        return false
    end
    if wahl == "alt" then
        -- die Ersparnis gibt es nur, solange die Rechnung offen ist
        local r = v.rechnung
        if r == nil or r.ok or r.betrag <= 0 then return false end
        r.voll = r.betrag
        r.betrag = JP.runde(r.betrag * (1 - JP.WERTE.lackNachlass), JP.WERTE.rechnungRunde)
    end
    v.lack = wahl
    JP.melde(farmId)
    return true
end

TATEN.gAusfahrt = function(farmId, args)
    local f = JP.hof(farmId).fertig[tonumber(args[1]) or 0]
    if f == nil or not f.bewaehrt or f.ausfahrt ~= nil then return false end
    f.ausfahrt = HW.month()
    JP.melde(farmId)
    return true
end

local aktionBasis = JP.aktion
JP.aktion = function(farmId, name, args, connection)
    local tat = TATEN[name]
    if tat == nil then return aktionBasis(farmId, name, args, connection) end
    if not JP.laeuft() or not HW.vehicles.isRealFarm(farmId) then return false end
    -- nur das Ja oder Nein: die Folge sieht der PC an der neuen Sicht
    return (tat(farmId, args or {}, connection)) == true
end

-- ------------------------------------------------------------------ Karten im Auftragsbuch

-- Bei der neuen Regel stimmt der Satz "einer der beiden Wege reicht" nicht, und der Rest-Knopf gehoert dazu
local kartenBasis = JP.karten
JP.karten = function(farmId)
    local out = kartenBasis(farmId)
    local st = JP.s.farms[farmId]
    for _, e in ipairs(out) do
        local slot = string.match(tostring(e.key), "^etappe:(%a+)$")
        local v = slot ~= nil and st ~= nil and st[slot] or nil
        if v ~= nil and v.zwei then
            for i, zeile in ipairs(e.lines or {}) do
                if zeile == "!hw_jp_ui_eine" then e.lines[i] = "!hw_jt_beide" end
            end
            if JP.kannRest(v) then
                local da = false
                for _, b in ipairs(e.buttons) do
                    if b.id == "rest" then da = true end
                end
                if not da then
                    e.buttons[#e.buttons + 1] = { id = "rest", text = "!hw_jt_btn_rest", confirm = "!hw_jt_frage_rest" }
                end
            end
        end
    end
    return out
end

local karteBasis = JP.karteAktion
JP.karteAktion = function(farmId, key, id, userId)
    local ok, text = karteBasis(farmId, key, id, userId)
    -- der Bestand kennt "rest" nicht, hat aber Hof und Recht schon geprueft ("weg_nicht" kommt erst danach)
    local slot = string.match(tostring(key), "^etappe:(%a+)$")
    if not ok and id == "rest" and text == "!hw_jp_ui_weg_nicht" and PLAETZE[slot] then
        return JP.restAbgeben(farmId, slot)
    end
    return ok, text
end
