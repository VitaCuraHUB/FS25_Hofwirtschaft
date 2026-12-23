-- FS25_Hofwirtschaft - Betrieb (btr): V1 Unwetter - Anbindung ans Spiel (Entscheidung 3, 23.12.2026).
-- Hagel und Sturm haengen an den echten Unwettern der Karte:
--   * Beginn: MessageType.WEATHER_CHANGED (Weather:onWeatherChanged) und, als Netz, jede Stunde ein Blick in die Vorhersage
--     (weather.forecastItems). Jedes Unwetter wird ueber seine Kennung (startDay, startDayTime) genau einmal behandelt
--     und die letzte Kennung wird gespeichert (Neustart mitten im Hagel zaehlt nicht doppelt).
--   * Hagel: abstrakter Ertragsschaden je Hof an stehender, empfindlicher Frucht (Wert aus Spieldaten), Jahresmittel
--     unabhaengig von Tagen je Monat und Karte. Wird gebucht (btr_schaden) UND, bei Paket Voll, nach Eigenanteil erstattet.
--   * Sturm (Twister): nur wo er wirklich vorbeikommt (Lage des Twisters wird mitgelesen); das Spiel zerstoert die Frucht dort
--     schon selbst, darum wird NICHTS zusaetzlich abgebucht - die Versicherung ersetzt nur den Wert der zerstoerten Frucht.
--   * Naturkatastrophen aus (DisasterDestructionState.DISABLED) oder Karte ohne Hagel: kein Schaden, keine Praemie dafuer;
--     auf Wunsch (Einstellung hagelRueckfall) ein Wuerfel-Hagel mit gleichem Jahresmittel.
-- Alles Rechnen steht in BtrWetterCalc.lua (rein); der Spielzugriff in BtrGame.lua. UNGETESTET im Spiel.

HWBtr = HWBtr or {}
HWBtr.Wetter = {}
local W = HWBtr.Wetter
local K = BtrWetterCalc

W.rng = function() return math.random() end    -- nur fuer den Rueckfall-Wuerfel; in Tests ersetzbar

local function s(name) return HW.settings.get("V1", name) end

local STUNDE = 3600000

-- ------------------------------------------------------------------ Lage

-- Was gibt es auf dieser Karte und in diesem Spielstand? Wird bei Bedarf frisch berechnet (billig).
-- Felder: katastrophen, nHagel, nSturm (Ereignisse je Jahr laut Karte), hagel ("wetter"|"rueckfall"|"wuerfel"|"keiner"),
--         sturm ("wetter"|"keiner"), nHagelWirk (Ereignisse je Jahr, mit denen gerechnet wird), windMittel, dauerMittelMs, tage
function W.lage()
    local saisons, info = BtrGame.saisons()
    local tage = BtrGame.tageProMonat()
    local l = {
        katastrophen = BtrGame.katastrophen(),
        rueckfall = s("hagelRueckfall") or 0,
        wetterAn = s("wetterAn") or 1,
        nHagel = K.jahresEreignisse(saisons, "HAIL", tage),
        nSturm = K.jahresEreignisse(saisons, "TWISTER", tage),
        windMittel = (info.windGewicht > 0) and (info.windSumme / info.windGewicht) or nil,
        dauerMittelMs = info.dauerStd and (info.dauerStd * STUNDE) or nil,
        tage = tage,
    }
    local weather = BtrGame.wetter()
    if weather ~= nil and weather.twister == nil then l.nSturm = 0 end      -- ohne Twister-Objekt kann kein Sturm kommen
    l.hagel, l.sturm = K.modus(l)
    if l.hagel == "wetter" then
        l.nHagelWirk = l.nHagel
    elseif l.hagel == "rueckfall" then
        l.nHagelWirk = s("hagelRueckfallN") or 2
    else
        l.nHagelWirk = 0
    end
    return l
end

-- Darf in diesem Monat Geld bewegt werden? (Einfuehrungsphase und Sperrfrist wie bei den anderen Ereignissen)
function W.erlaubt(monat)
    local start = HW.settings.introStart["V1"] or monat
    return BtrCalc.ereignisErlaubt({ intro = HW.intro("V1"), monat = monat, sperreEnde = start + (s("ereignisSperre") or 6),
        letzter = nil, abstand = 1, mahnstufe = 0 })
end

-- ------------------------------------------------------------------ Regulierung (Buchung, Meldung, Log)

local function eur(n) return BtrCalc.eur(n) end

-- Meldungen (Bauauftrag A7): die Zeile steht in der Sammelmeldung am Monatswechsel und in der Liste des Hofs.
-- Ein echtes, groesseres Unwetter kommt zusaetzlich sofort als wichtige Einblendung (nicht gespeichert).
local function melden(farmId, sofort, key, ...)
    HW.sammel(farmId, key, ...)
    if sofort then HW.notifyTo(nil, farmId, "wichtig", key, ...) end
end

local function meldeHagel(farmId, paket, n, anzahlFelder, schaden, erstattung)
    local key = "hw_btr_wetter_hagel"
    local sofort = schaden >= (s("wetterMeldung") or 0) * HW.index()
    if erstattung > 0 then
        melden(farmId, sofort, key, n, anzahlFelder, { geld = schaden }, { geld = erstattung }, s("wetterEigenanteil"))
    elseif BtrCalc.gedeckt(paket, "hagel") then
        melden(farmId, sofort, key .. "_klein", n, anzahlFelder, { geld = schaden })
    else
        melden(farmId, sofort, key .. "_ohne", n, anzahlFelder, { geld = schaden })
    end
end

local function meldeSturm(farmId, paket, n, schaden, erstattung)
    local key = "hw_btr_wetter_sturm"
    -- ein Sturm ist selten und sichtbar: immer auch sofort
    if erstattung > 0 then
        melden(farmId, true, key, n, { geld = schaden }, { geld = erstattung }, s("wetterEigenanteil"))
    elseif BtrCalc.gedeckt(paket, "sturm") then
        melden(farmId, true, key .. "_klein", n, { geld = schaden })
    else
        melden(farmId, true, key .. "_ohne", n, { geld = schaden })
    end
end

-- Bucht Schaden (nur wenn buchen = true) und Leistung; merkt das Ereignis fuers Menue. Liefert die gebuchte Leistung.
function W.regulieren(farmId, art, schaden, buchen)
    local f = HWBtr.Z.farm(farmId)
    local paket = f.paket
    if buchen and schaden > 0 then HW.money.book(farmId, -schaden, "btr_schaden") end
    local idx = HW.index()
    local erst = K.erstattung(BtrCalc.gedeckt(paket, art), schaden, s("wetterEigenanteil"), s("wetterBagatell") * idx)
    local gebucht = 0
    if erst > 0 then gebucht = HW.money.book(farmId, erst, "btr_auszahlung") end
    f.letztesWetter = { art = art, monat = HW.month(), schaden = schaden, erstattung = gebucht }
    return gebucht, paket
end

-- ------------------------------------------------------------------ Hagel

-- Ein Hagelereignis fuer einen Hof. it = { key, typ = "HAIL", dauerMs, windKmh }. opt.erzwingen: Sperrfrist ignorieren (Pruefstand).
-- Liefert eine Tabelle mit dem Ergebnis oder nil, Grund.
function W.hagelFuerHof(farmId, it, lage, opt)
    opt = opt or {}
    local monat = HW.month()
    local f = HWBtr.Z.farm(farmId)
    if f.paket == "keine" and s("ereignisOhne") ~= 1 and not opt.erzwingen then return nil, "ohne Versicherung verschont" end
    local felder = {}
    for _, fe in ipairs(BtrGame.feldStand(farmId, s("ertragErsatz"))) do
        if fe.anfaellig and fe.wert > 0 then felder[#felder + 1] = fe end
    end
    if #felder == 0 then return nil, "keine empfindliche Frucht" end
    local erlaubt, grund = W.erlaubt(monat)
    if not erlaubt and not opt.erzwingen then
        HW.notify(farmId, "still", "hw_btr_wetter_schonzeit")
        HW.log("btr", string.format("Hof %d: Hagel (Kennung %d) in der Schonzeit (%s) - kein Schaden", farmId, it.key, tostring(grund)))
        return nil, "schonzeit"
    end
    local n = lage.nHagelWirk
    if n <= 0 then return nil, "kein Hagel moeglich" end
    local rate = K.jeEreignis(s("hagelJahr"), n)
    local fv, fd = K.schwere(it.windKmh, lage.windMittel, it.dauerMs, lage.dauerMittelMs)
    local res = K.hagel(felder, { key = it.key, farmId = farmId, fv = fv, fd = fd, rate = rate },
        { treffer = s("hagelTreffer"), feldMax = s("hagelFeldMax"), ereignisMax = s("hagelEreignisMax") })
    res.art = "hagel"
    if res.felder == 0 or res.schaden <= 0 then
        HW.notify(farmId, "still", "hw_btr_wetter_hagel_verschont")
        HW.log("btr", string.format("Hof %d: Hagel (Kennung %d, Wind %s, Dauer %d min): %d empfindliche Felder, keines getroffen (Rate %.4f, %.2f Ereignisse/Jahr)",
            farmId, it.key, tostring(it.windKmh), (it.dauerMs or 0) / 60000, #felder, rate, n))
        res.erstattung = 0
        return res
    end
    local gebucht, paket = W.regulieren(farmId, "hagel", res.schaden, true)
    res.erstattung = gebucht
    meldeHagel(farmId, paket, res.felder, #felder, res.schaden, gebucht)
    HW.log("btr", string.format("Hof %d: Hagel (Kennung %d, Wind %s, Dauer %d min): %d von %d empfindlichen Feldern getroffen, Schaden %s Euro, Erstattung %s Euro (Paket %s, fv %.2f, fd %.2f, Rate %.4f, %.2f Ereignisse/Jahr)",
        farmId, it.key, tostring(it.windKmh), (it.dauerMs or 0) / 60000, res.felder, #felder, eur(res.schaden), eur(gebucht), paket, fv, fd, rate, n))
    return res
end

-- Rueckfall ohne Wetter: einmal im Monat wuerfeln, mit dem Jahresmittel hagelRueckfallN (nur Maerz bis August)
function W.rueckfallLauf(farmId, monat, lage)
    if lage.hagel ~= "rueckfall" then return nil end
    if not K.rueckfallMonat(HW.monthOfYear(monat)) then return nil end
    if W.rng() >= K.rueckfallChance(lage.nHagelWirk, 6) then return nil end
    local it = { key = K.kennung(monat, 0), typ = "HAIL", dauerMs = 2 * STUNDE, windKmh = nil }
    HW.log("btr", string.format("Hof %d: Rueckfall-Hagel (kein Hagelwetter auf der Karte), Monat %d", farmId, monat))
    return W.hagelFuerHof(farmId, it, lage)
end

-- ------------------------------------------------------------------ Sturm (Twister)

local function sturmFelder()
    -- alle Felder aller Hoefe mit Lage; nur zum Erkennen der Treffer (Werte werden erst am Ende gelesen)
    local liste = {}
    for _, farmId in ipairs(BtrGame.farmIds()) do
        for _, fe in ipairs(BtrGame.feldStand(farmId, s("ertragErsatz"))) do
            if fe.x ~= nil and fe.z ~= nil then
                liste[#liste + 1] = { farmId = farmId, id = fe.id, ha = fe.ha, x = fe.x, z = fe.z }
            end
        end
    end
    return liste
end

function W.sturmStart(it)
    local g = HWBtr.Z.global
    g.sturm = { key = it.key, ende = it.key + (it.dauerMs or 4 * STUNDE), lx = nil, lz = nil, treffer = {} }
    W.sturmCache = nil
    HW.log("btr", string.format("Sturm (Twister) beginnt, Kennung %d, Dauer %d min", it.key, (it.dauerMs or 0) / 60000))
    W.sturmSchritt()
end

-- liest die Lage des Twisters und merkt getroffene Felder; am Ende (Zeit um) wird reguliert
function W.sturmSchritt()
    local g = HWBtr.Z.global
    local st = g.sturm
    if st == nil then return end
    local x, z = BtrGame.twisterPos()
    if x ~= nil then
        if W.sturmCache == nil then W.sturmCache = sturmFelder() end
        local ax, az = st.lx or x, st.lz or z
        for _, fe in ipairs(W.sturmCache) do
            local k = fe.farmId .. ":" .. tostring(fe.id)
            if not st.treffer[k] and K.sturmTrifft(fe, ax, az, x, z, s("sturmSchneise")) then
                st.treffer[k] = true
                HW.log("btr", string.format("Sturm trifft Feld %s von Hof %d (Twister bei %.0f/%.0f)", tostring(fe.id), fe.farmId, x, z))
            end
        end
        st.lx, st.lz = x, z
    end
    local jetzt = BtrGame.jetzt()
    if jetzt ~= nil and jetzt >= st.ende then W.sturmEnde() end
end

function W.sturmEnde()
    local g = HWBtr.Z.global
    local st = g.sturm
    if st == nil then return end
    g.sturm = nil
    W.sturmCache = nil
    local proHof = {}
    for k in pairs(st.treffer) do
        local farmId, id = string.match(k, "^(%d+):(.+)$")
        farmId = tonumber(farmId)
        if farmId ~= nil then
            proHof[farmId] = proHof[farmId] or {}
            proHof[farmId][id] = true
        end
    end
    local ids = {}
    for farmId in pairs(proHof) do ids[#ids + 1] = farmId end
    table.sort(ids)
    for _, farmId in ipairs(ids) do
        local felder = {}
        for _, fe in ipairs(BtrGame.feldStand(farmId, s("ertragErsatz"))) do
            if proHof[farmId][tostring(fe.id)] and fe.fruit > 0 and fe.wert > 0 then felder[#felder + 1] = fe end
        end
        local res = K.sturm(felder, s("sturmGrad") / 100)
        if res.felder > 0 and res.schaden > 0 then
            local gebucht, paket = W.regulieren(farmId, "sturm", res.schaden, false)
            meldeSturm(farmId, paket, res.felder, res.schaden, gebucht)
            HW.log("btr", string.format("Hof %d: Sturm, %d Felder mit Frucht, zerstoert ca. %s Euro, Erstattung %s Euro (Paket %s)",
                farmId, res.felder, eur(res.schaden), eur(gebucht), paket))
        else
            HW.log("btr", string.format("Hof %d: Sturm ueber Felder ohne Frucht - nichts zu ersetzen", farmId))
        end
    end
    if #ids == 0 then HW.log("btr", "Sturm vorbei: kein Feld getroffen") end
end

-- ------------------------------------------------------------------ Erkennung

-- Netz und Hauptweg: schaut in die Vorhersage und behandelt jedes begonnene, noch nicht behandelte Unwetter genau einmal
function W.pruefe()
    if not HW.isServer() or HW.state() ~= "normal" or not HW.settings.isOn("V1") then return end
    local g = HWBtr.Z.global
    if g == nil then return end
    local jetzt = BtrGame.jetzt()
    if jetzt == nil then return end
    local lage = W.lage()
    local items = BtrGame.vorhersage(4)
    if (g.wetterLetzte or -1) < 0 then
        -- erster Start in diesem Spielstand: was schon laeuft, zaehlt nicht mehr
        local jungste = -1
        for _, it in ipairs(items) do
            if it.key <= jetzt and it.key > jungste then jungste = it.key end
        end
        g.wetterLetzte = jungste
        if jungste < 0 then g.wetterLetzte = jetzt end
        HW.log("btr", string.format("Wetter: Beobachtung beginnt, was bis Kennung %d lief, zaehlt nicht", g.wetterLetzte))
    end
    local gesucht = { HAIL = true, TWISTER = true }
    local sicher = 0
    while sicher < 6 do
        sicher = sicher + 1
        local it = K.naechstesUnbehandeltes(items, jetzt, g.wetterLetzte, gesucht)
        if it == nil then break end
        g.wetterLetzte = it.key
        if it.typ == "HAIL" then
            if lage.hagel == "wetter" and lage.katastrophen ~= "sichtbar" then
                for _, farmId in ipairs(BtrGame.farmIds()) do
                    local ok, err = pcall(W.hagelFuerHof, farmId, it, lage)
                    if not ok then HW.warnOnce("btr:hagel", "btr: Hagel fuer Hof " .. tostring(farmId) .. " wirft: " .. tostring(err)) end
                end
            else
                HW.log("btr", string.format("Hagel (Kennung %d) ohne Wirkung: Modus %s, Katastrophen %s", it.key, lage.hagel, lage.katastrophen))
            end
        elseif it.typ == "TWISTER" then
            if lage.sturm == "wetter" and lage.katastrophen ~= "sichtbar" and HWBtr.Z.global.sturm == nil then
                W.sturmStart(it)
            else
                HW.log("btr", string.format("Twister (Kennung %d) ohne Wirkung: Modus %s, Katastrophen %s", it.key, lage.sturm, lage.katastrophen))
            end
        end
    end
    W.sturmSchritt()
end

-- WEATHER_CHANGED: callback(self, weatherObject). Der Inhalt zaehlt nicht, die Vorhersage ist die Quelle.
function W.onWeatherChanged()
    local ok, err = pcall(W.pruefe)
    if not ok then HW.warnOnce("btr:wetter", "btr: Wetterpruefung wirft: " .. tostring(err)) end
end

W.subscribed = false

-- onStart (Server)
function W.start()
    if W.subscribed then return end
    if g_messageCenter ~= nil and MessageType ~= nil and MessageType.WEATHER_CHANGED ~= nil then
        g_messageCenter:subscribe(MessageType.WEATHER_CHANGED, W.onWeatherChanged, W)
        W.subscribed = true
    else
        HW.log("btr", "Wetter: MessageType.WEATHER_CHANGED fehlt - nur die Stundenpruefung arbeitet")
    end
    W.onWeatherChanged()
end

function W.onHour() W.onWeatherChanged() end
function W.onMinute() if HWBtr.Z.global ~= nil and HWBtr.Z.global.sturm ~= nil then W.onWeatherChanged() end end

-- Monatslauf je Hof: nur der Rueckfall-Wuerfel
function W.monatslauf(farmId, monat)
    local lage = W.lage()
    if lage.hagel == "rueckfall" and BtrGame.bestellteHa(farmId) > 0 then return W.rueckfallLauf(farmId, monat, lage) end
    return nil
end

-- ------------------------------------------------------------------ Pruefstand (kein Menue, nur Lua-Befehl)

-- Hagel sofort fuer alle Hoefe (opt.erzwingen = Sperrfrist ignorieren); liefert Zeilen. Beispiel im Pruefstand:
--   return table.concat(FS25_Hofwirtschaft.HWBtr.Wetter.simuliere("HAIL", { erzwingen = true, wind = 57, dauerMin = 120 }), "\n")
function W.simuliere(typ, opt)
    opt = opt or {}
    local out = {}
    local jetzt = BtrGame.jetzt() or 0
    local lage = W.lage()
    if typ == "HAIL" then
        local it = { key = opt.key or (jetzt + 1), typ = "HAIL", dauerMs = (opt.dauerMin or 120) * 60000, windKmh = opt.wind }
        for _, farmId in ipairs(BtrGame.farmIds()) do
            local res, grund = W.hagelFuerHof(farmId, it, lage, opt)
            out[#out + 1] = string.format("Hof %d: %s", farmId, res and string.format("Schaden %d, Erstattung %d, %d Felder", res.schaden, res.erstattung or 0, res.felder) or tostring(grund))
        end
    end
    return out
end
