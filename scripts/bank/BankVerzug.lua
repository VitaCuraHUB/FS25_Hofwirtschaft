-- FS25_Hofwirtschaft - Bank: Raten-Einzug, Rueckstand und die EINE Mahnleiter je Hof (ab 0.4.90). Nur Server.
-- Regelwerk Abschnitt 10 und 11 (HOFWIRTSCHAFT-BONITAET-REGELWERK.md, Fassung 2).
--   * Eine Rate wird ganz oder gar nicht eingezogen: bis zur Linie (Dispo + geduldeter Ueberzug), sonst aus dem
--     Festgeld, sonst wird sie Rueckstand des Vertrags (in Euro, mit Verzugszins).
--   * Eine Mahnleiter je Hof fuer Konto und Finanzierungen. Sie steigt nur an einem Monatswechsel mit Verzug in einem
--     Monat, in dem jemand vom Hof online war:  1 Erinnerung, 2 Mahnung (Gebuehr, kein neues Geschaeft),
--     3 letzte Warnung (Dispo gekuendigt), 4 Kuendigung (Fahrzeug wird geholt, Eintrag in der Akte), 5 Pfaendung.
--   * Mahnungen hinterlassen nichts in der Akte. Erst die Kuendigung (Entscheidung Alex 20.12.2026).
--   * Nach der Abholung bleibt der Rest als Restschuldplan mit festen Raten.
--   * Freiwillige Rueckgabe, "Rueckstand jetzt zahlen" und das Bankgespraech (Tilgungspause oder Streckung).
-- Reiner Kontoverzug (ohne Rueckstand aus Finanzierungen) endet bei Stufe 3: Die Verwertung nicht finanzierter
-- Fahrzeuge ist NICHT gebaut (wartet auf Alex' Entscheidung F-20).
-- Felder je Vertrag (st.fz): rueck (Rueckstand in Euro, in rest enthalten), plan (1 = Restschuldplan),
--   pause (Monate Tilgungspause uebrig), gespraech (1 = Bankgespraech genutzt), brauchte (1 = ohne Ruecklage abgelehnt)
-- UNGETESTET im Spiel: alles hier.

local B = HWBank
local Q = HWBankBonitaet

local V = {}
B.verzug = V

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

-- ------------------------------------------------------------------ Linie, Rueckstand

-- so weit darf das Konto ins Minus: bewilligter Dispo plus geduldeter Ueberzug
function B.linie(st)
    local geduldet = B.euroCfg("B3", "ueberzugMax")
    if B.an("B3") and st.dispo.bewilligt then return (st.dispo.rahmen or 0) + geduldet end
    return geduldet
end

-- Der Rueckstand ist Teil der Restsumme und nie groesser als sie (Durchsicht S2: sonst buchte die Bank mehr ab als geschuldet)
function V.kappen(f)
    if (f.rueck or 0) > (f.rest or 0) then f.rueck = math.max(0, f.rest or 0) end
    if (f.rueck or 0) < 0 then f.rueck = 0 end
end

function V.rueckSumme(st)
    local s = 0
    for _, f in ipairs((st and st.fz) or {}) do s = s + (f.rueck or 0) end
    return s
end

-- Verzug des Hofs: Rueckstand aus Finanzierungen oder Konto jenseits der Linie
function V.lage(farmId, st)
    local rueck = V.rueckSumme(st)
    local unter = math.max(0, -B.kontostand(farmId) - B.linie(st))
    return rueck > 0 or unter > 0, rueck, unter
end

function V.stufe(st)
    return (st.mahn ~= nil and st.mahn.stufe) or 0
end

-- ------------------------------------------------------------------ Festgeld als Reserve der Bank

-- Loest Festgeld auf (juengste Anlage zuerst), bis "betrag" bis zur Linie aufs Konto passt. Liefert true, wenn es reicht.
function V.ausFestgeld(farmId, st, betrag)
    local genommen = 0
    while #st.festgeld > 0 and B.kontostand(farmId) - betrag < -B.linie(st) do
        local fg = st.festgeld[#st.festgeld]
        if HW.money.book(farmId, fg.betrag, "bank_festgeld") ~= fg.betrag then break end
        table.remove(st.festgeld, #st.festgeld)
        genommen = genommen + fg.betrag
        HW.log(B.ID, string.format("Hof %d: Festgeld %d (%d) aufgeloest - die Bank greift darauf zu, bevor ein Rueckstand entsteht", farmId, fg.id, fg.betrag))
    end
    if genommen > 0 then
        HW.notify(farmId, "wichtig", "hw_bank_vz_festgeld", { geld = genommen })
        B.post.brief(farmId, st, { key = "hw_bank_vz_festgeld", { geld = genommen } })
    end
    return B.kontostand(farmId) - betrag >= -B.linie(st), genommen
end

local function passt(farmId, st, betrag)
    if B.kontostand(farmId) - betrag >= -B.linie(st) then return true end
    return (V.ausFestgeld(farmId, st, betrag))
end

-- ------------------------------------------------------------------ Raten-Einzug (Monatswechsel)

-- Liefert stat = { raten, summe, geplatzt, fertig } fuer den Monatsbrief
function V.einzug(farmId, st, monat)
    local stat = { raten = 0, summe = 0, geplatzt = 0, fertig = 0 }
    if not B.an("B9") then return stat end
    local F = B.finanz
    local aufschlag = B.cfg("B7", "verzugAufschlag") or 5
    local liste = {}
    for _, f in ipairs(st.fz or {}) do liste[#liste + 1] = f end
    table.sort(liste, function(a, b) return (a.id or 0) < (b.id or 0) end)        -- aeltester Vertrag zuerst
    for _, f in ipairs(liste) do
        local zins = f.zins100 / 100
        f.rueck = f.rueck or 0
        -- 1 Rueckstand samt Verzugszins
        if f.rueck > 0 then
            local vz = round(f.rueck * (zins + aufschlag) / 100 / 12)
            f.rest, f.rueck = f.rest + vz, f.rueck + vz
            V.kappen(f)
            if passt(farmId, st, f.rueck) and HW.money.book(farmId, -f.rueck, "bank_fz_tilgung") ~= 0 then
                HW.log(B.ID, string.format("Hof %d: Rueckstand %d der Finanzierung %d eingezogen", farmId, f.rueck, f.id))
                stat.summe = stat.summe + f.rueck
                f.rest, f.rueck = f.rest - f.rueck, 0
            end
        end
        -- 2 laufende Rate (in der Tilgungspause nur der Zins)
        local z, tilgung, zahlung, neu = F.monatsschritt(f.rest, zins, f.rate)
        local pause = (f.pause or 0) > 0
        if pause then tilgung, zahlung, neu = 0, z, f.rest end
        if pause and zahlung <= 0 then f.pause = f.pause - 1 end     -- Zins rundet auf 0: die Pause zaehlt trotzdem herunter (Durchsicht K7)
        if zahlung > 0 and passt(farmId, st, zahlung) then
            local zOk = z <= 0 or HW.money.book(farmId, -z, "bank_fz_zins") ~= 0
            local tOk = zOk and (tilgung <= 0 or HW.money.book(farmId, -tilgung, "bank_fz_tilgung") ~= 0)
            if zOk and tOk then
                f.rest = neu
                if pause then f.pause = f.pause - 1 else f.gezahlt = (f.gezahlt or 0) + 1 end
                stat.raten, stat.summe = stat.raten + 1, stat.summe + zahlung
            else
                HW.warnOnce("fzbuchung", string.format("Hof %d: Rate der Finanzierung %d nicht buchbar - Restsumme bleibt", farmId, f.id))
            end
        elseif zahlung > 0 then
            -- geplatzt: der Zins laeuft auf die Restsumme auf, die Rate wird Rueckstand
            f.rest, f.rueck = f.rest + z, f.rueck + zahlung
            V.kappen(f)
            if pause then f.pause = f.pause - 1 end
            f.verpasst = (f.verpasst or 0) + 1
            stat.geplatzt = stat.geplatzt + 1
            local gebuehr = B.euroCfg("B7", "ruecklastGebuehr")
            if gebuehr > 0 then HW.money.book(farmId, -gebuehr, "bank_mahngebuehr") end
            HW.log(B.ID, string.format("Hof %d: Rate der Finanzierung %d geplatzt (Konto %d, faellig %d, Linie %d): Rueckstand %d", farmId, f.id,
                round(B.kontostand(farmId)), zahlung, B.linie(st), f.rueck))
        end
        if f.rest <= 0 then
            for i, g in ipairs(st.fz) do
                if g == f then
                    if (f.plan or 0) == 1 then
                        HW.notify(farmId, "hinweis", "hw_bank_vz_plan_fertig", tostring(f.name))
                    else
                        HW.notify(farmId, "hinweis", "hw_bank_fin_fertig", tostring(f.name))
                        B.post.meilenstein(farmId, st, "ende:" .. tostring(f.id), { key = "hw_bank_post_ende", tostring(f.name) })
                    end
                    F.schliessen(farmId, st, i, (f.plan or 0) == 1 and "Restschuld bezahlt" or "abbezahlt", (f.plan or 0) ~= 1)
                    stat.fertig = stat.fertig + 1
                    break
                end
            end
        end
    end
    -- Konto jenseits der Linie und Festgeld da: aufloesen, bis die Linie erreicht ist
    if B.kontostand(farmId) < -B.linie(st) and #st.festgeld > 0 then V.ausFestgeld(farmId, st, 0) end
    return stat
end

-- ------------------------------------------------------------------ Mahnleiter (Monatswechsel)

local function mitFahrzeug(farmId, st)
    local bester = nil
    for _, f in ipairs(st.fz or {}) do
        if (f.rueck or 0) > 0 and (f.uid or "") ~= "" and (f.pfand or 0) == 0 then
            if bester == nil or f.rueck > bester.rueck then bester = f end
        end
    end
    return bester
end

local function wartetAufAbholung(st)
    for _, f in ipairs(st.fz or {}) do
        if f.pfand == 1 then return true end
    end
    return false
end

-- Pfaendung: ein Teil der Betriebseinnahmen des abgelaufenen Monats geht an die Bank, ohne Ruecksicht auf die Linie
local function pfaendung(farmId, st, monat)
    for _, f in ipairs(st.fz or {}) do V.kappen(f) end
    local rueck = V.rueckSumme(st)
    local einnahme = (B.akte.einnahmen(st))[monat - 1] or 0
    local betrag = math.min(rueck, round(einnahme * (B.cfg("B7", "pfandQuote") or 30) / 100))
    if betrag <= 0 then return 0 end
    if HW.money.book(farmId, -betrag, "bank_fz_tilgung") == 0 then return 0 end
    local uebrig = betrag
    for _, f in ipairs(st.fz or {}) do
        V.kappen(f)
        local teil = math.min(uebrig, f.rueck or 0)
        if teil > 0 then
            f.rest, f.rueck, uebrig = f.rest - teil, f.rueck - teil, uebrig - teil
        end
    end
    HW.log(B.ID, string.format("Hof %d: Pfaendung: %d von %d Einnahmen einbehalten, Rueckstand jetzt %d", farmId, betrag, round(einnahme), V.rueckSumme(st)))
    return betrag
end

-- aktiv = im abgelaufenen Monat war jemand vom Hof online. erzwingen = Test-Knopf: Stufe steigt auch ohne Verzug nicht,
-- aber ohne auf einen aktiven Monat zu warten.
function V.leiter(farmId, st, monat, aktiv)
    if not B.an("B7") then
        st.mahn.stufe = 0
        return
    end
    local verzug, rueck, unter = V.lage(farmId, st)
    local alt = V.stufe(st)
    st.ueber = round(unter)
    if not verzug then
        if alt > 0 then
            st.mahn.stufe = 0
            HW.log(B.ID, string.format("Hof %d: kein Verzug mehr - Mahnstufe %d -> 0", farmId, alt))
            HW.notify(farmId, "wichtig", "hw_bank_vz_0")
            B.post.brief(farmId, st, { key = "hw_bank_vz_0" })
        end
        return
    end
    -- Schonung abwesender Hoefe hat eine Grenze: Ab drei Raten Rueckstand bei einem Vertrag laeuft die Leiter auch
    -- ohne Anwesenheit (Durchsicht S3: sonst behaelt ein Hof, auf dem niemand spielt, sein finanziertes Fahrzeug fuer immer)
    if not aktiv and (B.cfg("B7", "schonungRaten") or 3) > 0 then
        for _, f in ipairs(st.fz or {}) do
            if (f.rueck or 0) >= (B.cfg("B7", "schonungRaten") or 3) * (f.rate or 0) and (f.rate or 0) > 0 then aktiv = true end
        end
    end
    if not aktiv then
        HW.log(B.ID, string.format("Hof %d: Verzug (Rueckstand %d, Konto %d ueber der Linie), aber im Monat war niemand vom Hof online - Mahnstufe bleibt %d", farmId, rueck, round(unter), alt))
        return
    end
    -- hoechste Stufe: ohne Rueckstand aus Finanzierungen 3; 5 nur, wenn kein Fahrzeug mehr zu holen ist
    local neu = math.min(alt + 1, 4)
    local verwertung = rueck <= 0 and alt >= 3 and (B.cfg("B7", "verwertung") or 0) >= 1
    if rueck <= 0 then neu = verwertung and 4 or math.min(neu, 3) end
    -- wartet die Bank auf ein besetztes Fahrzeug, pfaendet sie inzwischen (Durchsicht M6: sonst liess sich die Abholung
    -- mit einem angehaengten Geraet auf Dauer aufhalten)
    if alt >= 4 and rueck > 0 and mitFahrzeug(farmId, st) == nil then neu = 5 end
    st.mahn.stufe = neu
    HW.log(B.ID, string.format("Hof %d: Mahnstufe %d -> %d (Rueckstand %d, Konto %d ueber der Linie)", farmId, alt, neu, rueck, round(unter)))
    if neu == 1 then
        HW.notify(farmId, "wichtig", "hw_bank_vz_1")
        B.post.brief(farmId, st, { key = "hw_bank_vz_1" })
    elseif neu == 2 then
        local gebuehr = alt < 2 and B.euroCfg("B7", "mahnGebuehr") or 0
        if gebuehr > 0 then gebuehr = -HW.money.book(farmId, -gebuehr, "bank_mahngebuehr") end
        HW.notify(farmId, "fenster", "hw_bank_vz_2", { geld = gebuehr })
        B.post.brief(farmId, st, { key = "hw_bank_vz_2", { geld = gebuehr } })
    elseif neu == 3 then
        if alt < 3 then
            if st.dispo.bewilligt then
                st.dispo.bewilligt, st.dispo.rahmen, st.dispo.neu = false, 0, nil
                HW.log(B.ID, string.format("Hof %d: Dispo gekuendigt (letzte Warnung)", farmId))
            end
            HW.notify(farmId, "fenster", rueck > 0 and "hw_bank_vz_3" or "hw_bank_vz_3_konto")
            B.post.brief(farmId, st, { key = rueck > 0 and "hw_bank_vz_3" or "hw_bank_vz_3_konto" })
        end
    elseif neu == 4 then
        -- Kuendigung: Eintrag in der Akte (einer je Kette), dann holt die Bank je aktivem Monat ein Fahrzeug
        B.akte.kuendigung(farmId, st)
        if verwertung then V.verwerten(farmId, st, unter) end
        local f = mitFahrzeug(farmId, st)
        if f ~= nil then
            f.pfand = 1
            HW.log(B.ID, string.format("Hof %d: Kuendigung der Finanzierung %d (Rueckstand %d) - die Bank holt das Fahrzeug", farmId, f.id, f.rueck))
            B.finanz.pfaenden(farmId, st, f)
        end
    elseif neu == 5 then
        local betrag = pfaendung(farmId, st, monat)
        HW.notify(farmId, "fenster", "hw_bank_vz_5", { geld = betrag })
        B.post.brief(farmId, st, { key = "hw_bank_vz_5", { geld = betrag } })
    end
end

-- Verwertung bei reinem Kontoverzug (Schalter B7 | verwertung, Standard AUS - wartet auf Alex' Entscheidung F-20):
-- Die Bank nimmt EIN nicht finanziertes Fahrzeug des Hofs - das mit dem kleinsten Erloes, der die Luecke bis zur
-- Linie deckt, sonst das wertvollste -, versteigert es zum selben Kurs wie bei der Abholung und schreibt den Erloes gut.
function V.verwerten(farmId, st, luecke)
    local finanziert = {}
    for _, f in ipairs(st.fz or {}) do
        if (f.uid or "") ~= "" then finanziert[f.uid] = true end
    end
    local anteil = (100 - (B.cfg("B9", "fzPfandVerlust") or 50)) / 100
    local wahl, wahlErloes = nil, 0
    pcall(function()
        for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
            local uid = HW.vehicles.identify(vehicle)
            local eigen = vehicle.ownerFarmId == farmId and (VehiclePropertyState == nil or vehicle.propertyState == VehiclePropertyState.OWNED)
            if eigen and uid ~= nil and not finanziert[uid] and not HW.vehicles.inUse(vehicle) then
                local erloes = round(HW.vehicles.valueOf(vehicle) * anteil)
                if erloes > 0 then
                    local besser = wahl == nil
                        or (wahlErloes < luecke and erloes > wahlErloes)                    -- noch nichts deckt: das wertvollste
                        or (erloes >= luecke and (wahlErloes < luecke or erloes < wahlErloes))  -- deckt: das kleinste, das deckt
                    if besser then wahl, wahlErloes = vehicle, erloes end
                end
            end
        end
    end)
    if wahl == nil then
        HW.log(B.ID, string.format("Hof %d: Verwertung: kein freies, nicht finanziertes Fahrzeug da", farmId))
        return false
    end
    local _, name = HW.vehicles.identify(wahl)
    HW.vehicles.fireSold(farmId, wahl, 0)
    if not HW.vehicles.remove(wahl) then return false end
    HW.money.book(farmId, wahlErloes, "bank_fz_tilgung")
    HW.log(B.ID, string.format("Hof %d: Verwertung wegen Kontoverzug: %s versteigert, %d gutgeschrieben (Luecke war %d)", farmId, tostring(name), wahlErloes, round(luecke)))
    HW.notify(farmId, "fenster", "hw_bank_vz_verwertung", tostring(name), { geld = wahlErloes })
    B.post.brief(farmId, st, { key = "hw_bank_vz_verwertung", tostring(name), { geld = wahlErloes } })
    return true
end

-- nach einer Zahlung: ist kein Verzug mehr da, faellt die Stufe sofort auf 0
function V.pruefeFrei(farmId, st)
    if V.stufe(st) > 0 and not V.lage(farmId, st) then
        HW.log(B.ID, string.format("Hof %d: Rueckstand ausgeglichen - Mahnstufe %d -> 0", farmId, V.stufe(st)))
        st.mahn.stufe = 0
        HW.notify(farmId, "wichtig", "hw_bank_vz_0")
        B.post.brief(farmId, st, { key = "hw_bank_vz_0" })
    end
end

-- ------------------------------------------------------------------ Aktionen des Spielers

local function finde(st, id)
    for i, f in ipairs(st.fz or {}) do
        if f.id == tonumber(id) then return f, i end
    end
end

-- "Rueckstand jetzt zahlen": alle Rueckstaende des Hofs (oder eines Vertrags) vom Guthaben
function V.zahlen(farmId, st, id)
    local summe = 0
    for _, f in ipairs(st.fz or {}) do V.kappen(f) end
    for _, f in ipairs(st.fz or {}) do
        if (id == nil or f.id == tonumber(id)) and (f.rueck or 0) > 0 then summe = summe + f.rueck end
    end
    if summe <= 0 then
        HW.notify(farmId, "hinweis", "hw_bank_vz_zahlen_nichts")
        return false
    end
    if B.kontostand(farmId) < summe then
        HW.notify(farmId, "hinweis", "hw_bank_vz_zahlen_geld", { geld = summe })
        return false
    end
    if HW.money.book(farmId, -summe, "bank_fz_tilgung") == 0 then return false end
    for i = #st.fz, 1, -1 do
        local f = st.fz[i]
        if (id == nil or f.id == tonumber(id)) and (f.rueck or 0) > 0 then
            f.rest, f.rueck = f.rest - f.rueck, 0
            if f.rest <= 0 then B.finanz.schliessen(farmId, st, i, "mit dem Rueckstand bezahlt", (f.plan or 0) ~= 1) end
        end
    end
    HW.log(B.ID, string.format("Hof %d: Rueckstand %d bezahlt", farmId, summe))
    HW.notify(farmId, "hinweis", "hw_bank_vz_zahlen_ok", { geld = summe })
    V.pruefeFrei(farmId, st)
    return true
end

-- Rest eines Vertrags nach Abzug eines Erloeses: bezahlt (Ueberschuss aufs Konto) oder Restschuldplan mit festen Raten
function V.nachVerwertung(farmId, st, f, erloes, grund, abholung)
    local rest = f.rest - erloes
    -- pfand = 2 heisst "von der Bank versteigert" - nur nach einer Abholung, nicht nach freiwilliger Rueckgabe (Durchsicht K2)
    f.uid, f.pfand, f.pfandGemeldet, f.pause = "", abholung and 2 or 0, nil, 0
    if rest <= 0 then
        f.rest, f.rueck = 0, 0
        if rest < 0 then HW.money.book(farmId, -rest, "bank_fz_tilgung") end
        for i, g in ipairs(st.fz) do
            if g == f then B.finanz.schliessen(farmId, st, i, grund .. ", Schuld gedeckt", false) break end
        end
        return 0, -rest
    end
    f.rest, f.rueck, f.plan = rest, 0, 1
    f.rate = Q.rate(rest, f.zins100 / 100, B.cfg("B7", "planMonate") or 36)
    HW.log(B.ID, string.format("Hof %d: Finanzierung %d: %s - Restschuld %d als Plan mit Rate %d", farmId, f.id, grund, rest, f.rate))
    return rest, 0
end

-- freiwillige Rueckgabe: die Bank nimmt das Fahrzeug zu einem besseren Kurs als bei der Abholung
function V.rueckgabe(farmId, st, id)
    local f = finde(st, id)
    if f == nil or (f.uid or "") == "" then return false end
    if V.stufe(st) >= 4 then
        HW.notify(farmId, "hinweis", "hw_bank_vz_rueckgabe_spaet")
        return false
    end
    local vehicle = HW.vehicles.find(farmId, f.uid)
    if vehicle == nil then
        HW.notify(farmId, "hinweis", "hw_bank_vz_rueckgabe_fehlt", tostring(f.name))
        return false
    end
    if HW.vehicles.inUse(vehicle) then
        HW.notify(farmId, "hinweis", "hw_bank_vz_rueckgabe_belegt", tostring(f.name))
        return false
    end
    local wert = HW.vehicles.valueOf(vehicle)
    local erloes = round(wert * (B.cfg("B7", "rueckgabeAnteil") or 70) / 100)
    local uid = f.uid
    f.uid = ""
    HW.vehicles.fireSold(farmId, vehicle, 0)
    if not HW.vehicles.remove(vehicle) then
        f.uid = uid
        return false
    end
    local name = tostring(f.name)
    local rest, ueber = V.nachVerwertung(farmId, st, f, erloes, "Fahrzeug freiwillig zurueckgegeben")
    B.akte.rueckgabe(farmId, st)
    HW.log(B.ID, string.format("Hof %d: Rueckgabe %s: Wert %d, angerechnet %d, Restschuld %d, Ueberschuss %d", farmId, name, wert, erloes, rest, ueber))
    HW.notify(farmId, "fenster", rest > 0 and "hw_bank_vz_rueckgabe_rest" or "hw_bank_vz_rueckgabe_ok", name, { geld = erloes }, { geld = rest > 0 and rest or ueber })
    B.post.brief(farmId, st, { key = rest > 0 and "hw_bank_vz_rueckgabe_rest" or "hw_bank_vz_rueckgabe_ok", name, { geld = erloes }, { geld = rest > 0 and rest or ueber } })
    V.pruefeFrei(farmId, st)
    return true
end

-- Bankgespraech, einmal je Vertrag: "pause" = einige Monate nur Zinsen; "strecken" = laengere Laufzeit, kleinere Rate
function V.gespraech(farmId, st, id, art)
    local f = finde(st, id)
    if f == nil or (f.plan or 0) == 1 then return false end
    if (f.gespraech or 0) == 1 then
        HW.notify(farmId, "hinweis", "hw_bank_vz_gespraech_schon")
        return false
    end
    if V.stufe(st) >= 3 then
        HW.notify(farmId, "hinweis", "hw_bank_vz_gespraech_spaet")
        return false
    end
    if art == "pause" then
        if (f.rueck or 0) > 0 then
            HW.notify(farmId, "hinweis", "hw_bank_vz_pause_rueck")
            return false
        end
        f.pause = B.cfg("B7", "pauseMonate") or 3
        HW.notify(farmId, "fenster", "hw_bank_vz_pause_ok", tostring(f.name), f.pause)
    elseif art == "strecken" then
        local zins = f.zins100 / 100
        local restMonate = B.finanz.plan(f.rest - (f.rueck or 0), zins, f.rate)
        local gebuehr = math.max(B.akte.p().gebuehrMin, round(f.rest * 0.01))
        if B.kontostand(farmId) - gebuehr < -B.linie(st) then
            HW.notify(farmId, "hinweis", "hw_bank_vz_strecken_geld", { geld = gebuehr })
            return false
        end
        HW.money.book(farmId, -gebuehr, "bank_fz_gebuehr")
        f.zins100 = f.zins100 + round((B.cfg("B7", "streckZins") or 0.5) * 100)
        f.rueck = 0         -- der Rueckstand geht in der Restschuld auf: damit endet der Verzug dieses Vertrags
        local monate = math.min(600, restMonate) + (B.cfg("B7", "streckMonate") or 24)
        f.rate = Q.rate(f.rest, f.zins100 / 100, monate)
        HW.notify(farmId, "fenster", "hw_bank_vz_strecken_ok", tostring(f.name), { geld = f.rate }, monate, { geld = gebuehr })
    else
        return false
    end
    f.gespraech = 1
    B.akte.gespraech(farmId, st)
    HW.log(B.ID, string.format("Hof %d: Bankgespraech (%s) zur Finanzierung %d: Rate %d, Zins %.2f, Pause %d", farmId, art, f.id, f.rate, f.zins100 / 100, f.pause or 0))
    V.pruefeFrei(farmId, st)
    return true
end

-- ------------------------------------------------------------------ Test-Knoepfe (nur Admin, Reiter Verwaltung)

-- "verzug": die naechste Rate der juengsten Finanzierung mit Fahrzeug gilt als geplatzt (ohne Monatswechsel)
function V.testVerzug(farmId, st)
    local f = nil
    for _, g in ipairs(st.fz or {}) do
        if (g.uid or "") ~= "" and (g.plan or 0) ~= 1 then f = g end
    end
    if f == nil then return "kein finanziertes Fahrzeug - erst eines finanzieren" end
    f.rest = f.rest + round(f.rest * f.zins100 / 100 / 100 / 12)
    f.rueck = (f.rueck or 0) + f.rate
    V.kappen(f)
    f.verpasst = (f.verpasst or 0) + 1
    HW.log(B.ID, string.format("TEST: Hof %d: Rate der Finanzierung %d als geplatzt gesetzt, Rueckstand %d", farmId, f.id, f.rueck))
    return string.format("Rate von '%s' als geplatzt gesetzt (Rueckstand %d). Jetzt 'mahn' druecken.", tostring(f.name), f.rueck)
end

-- "mahn": die Mahnleiter einen Schritt weiter, als waere ein Monat mit Spieler vergangen (ohne Raten-Einzug)
function V.testMahn(farmId, st)
    local alt = V.stufe(st)
    V.leiter(farmId, st, HW.month(), true)
    local text = string.format("TEST: Hof %d: Mahnleiter %d -> %d (Rueckstand %d)", farmId, alt, V.stufe(st), V.rueckSumme(st))
    HW.log(B.ID, text)
    return text
end
