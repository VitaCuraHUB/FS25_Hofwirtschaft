-- FS25_Hofwirtschaft - Amt (Modul 3): Steuer-Vorauszahlungen (S7) und Steuerberater (S9).
--
-- RedTape (TaxSystem.lua 1.0.3.0): Steuerjahr April bis Maerz, Bescheid im April (createAnnualTaxStatements),
-- Abbuchung im September (processTaxStatements). Ein Bescheid je Hof, jeder April ersetzt ihn.
--
-- S7  Vier Vorauszahlungen je Steuerjahr (Mai, August, November, Februar) zu je 20 % des letzten Bescheids.
--     Erst ab dem zweiten Bescheid wirksam (die erste Vorauszahlung braucht einen Bescheid als Grundlage),
--     Hoefe mit Vorjahressteuer unter 10.000 sind befreit. Im September kuerzt HW den Bescheid voruebergehend um die
--     Vorauszahlungen, bevor RT abbucht; ein Ueberschuss kommt als Erstattung zurueck.
--     Gebucht wird mit Statistik taxCost (RT ignoriert sie bei der Steuer - eine Vorauszahlung ist keine Ausgabe).
-- S9  Steuerberater, zwei Stufen: ohne (kein Nachteil) oder mit. Mit: Honorar im Januar, 5 % weniger Steuer im
--     Bescheid, Steuerprognose. Wahl ueber die Jahresplanung (HW.plan "steuerberater"), automatische Verlaengerung.
-- UNGETESTET im Spiel: die Huellen um generateTaxStatement/processTaxStatements, die Abbuchung, die Anzeige auf dem Client.

HW.amt = HW.amt or {}
local A = HW.amt
local R = A.rules
local S = A.S

A.tax = {}
local T = A.tax

local unpackFn = unpack or table.unpack

function T.system()
    local rt = HW.access.rt()
    if rt == nil then return nil end
    return rt.TaxSystem
end

function T.registerKinds()
    HW.money.registerKind("amt_vorauszahlung", { stat = "taxCost" })
    HW.money.registerKind("amt_erstattung", { stat = "taxCost" })
    HW.money.registerKind("amt_berater", { stat = "propertyMaintenance" })
end

-- ------------------------------------------------------------------ Huellen (Server und Client)

-- Bescheid und Schaetzung. Auf dem Client rechnet RT die Jahresschaetzung selbst (MenuRedTape), deshalb gilt der
-- Berater-Nachlass auch dort; der Hinweis zu den Vorauszahlungen kommt nur in den echten Bescheid (Server).
function T.hookGenerate(orig, self, farmId, startMonth, endMonth, finalizeRollover, ...)
    local st = orig(self, farmId, startMonth, endMonth, finalizeRollover, ...)
    if type(st) ~= "table" or HW.state() ~= "normal" then return st end
    if type(st.notes) ~= "table" then return st end

    if HW.settings.isOn("S9") and A.beraterAktiv(farmId) and (st.totalTax or 0) > 0 then
        local neu, nachlass = R.beraterSteuer(st.totalTax, A.cfg("S9", "rabattProzent", 5))
        if nachlass > 0 then
            st.totalTax = neu
            table.insert(st.notes, A.text("hw_amt_note_berater", A.cfg("S9", "rabattProzent", 5), A.money(nachlass)))
        end
    end

    if finalizeRollover == true and HW.isServer() then
        local jahr = R.statementTaxYear(st.month or HW.month())
        local gezahlt = A.vzGezahlt(farmId, jahr)
        if gezahlt > 0 then
            local ab = R.vzAbrechnung(st.totalTax or 0, gezahlt)
            if ab.rest >= 0 then
                table.insert(st.notes, A.text("hw_amt_note_vz_rest", A.money(gezahlt), A.money(ab.rest)))
            else
                table.insert(st.notes, A.text("hw_amt_note_vz_erstattung", A.money(gezahlt), A.money(ab.erstattung)))
            end
        end
    end
    return st
end

-- September: RT bucht totalTax ab. HW kuerzt vorher um die Vorauszahlungen und stellt den Bescheid danach wieder her.
-- RTTaxStatementPaidEvent liest den Betrag beim Anlegen (new), die Rueckstellung beeinflusst es nicht.
function T.hookProcess(orig, self, ...)
    if not HW.isServer() or HW.state() ~= "normal" then return orig(self, ...) end
    local saved = {}
    for _, st in ipairs(self.taxStatements or {}) do
        if not st.paid then
            local jahr = R.statementTaxYear(st.month or 0)
            local gezahlt = A.vzGezahlt(st.farmId, jahr)
            if gezahlt > 0 then
                local ab = R.vzAbrechnung(st.totalTax or 0, gezahlt)
                saved[#saved + 1] = { st = st, tax = st.totalTax, ab = ab, farm = st.farmId, jahr = jahr, gezahlt = gezahlt }
                st.totalTax = ab.zahlen
            end
        end
    end
    local res = { pcall(orig, self, ...) }
    for _, e in ipairs(saved) do e.st.totalTax = e.tax end      -- Bescheid bleibt, wie er war
    if not res[1] then error(res[2], 0) end
    for _, e in ipairs(saved) do T.abrechnen(e) end
    return unpackFn(res, 2)
end

-- nach RTs Abbuchung: Erstattung buchen, Vorauszahlungen als abgerechnet markieren, melden
function T.abrechnen(e)
    local v = (S.vz[e.farm] or {})[e.jahr]
    if v ~= nil then v.abgerechnet = true end
    if e.ab.erstattung > 0 then
        local booked = HW.money.book(e.farm, e.ab.erstattung, "amt_erstattung")
        HW.notify(e.farm, "sammel", "hw_amt_vz_erstattet", A.money(e.gezahlt), A.money(e.tax or 0), A.money(booked))
        HW.log("amt", string.format("Steuer Hof %s Steuerjahr %d: Erstattung %d (Vorauszahlungen %d, Bescheid %d)", tostring(e.farm), e.jahr, booked, e.gezahlt, e.tax or 0))
    else
        HW.notify(e.farm, "sammel", "hw_amt_vz_verrechnet", A.money(e.gezahlt), A.money(e.ab.zahlen))
        HW.log("amt", string.format("Steuer Hof %s Steuerjahr %d: Vorauszahlungen %d verrechnet, Rest %d", tostring(e.farm), e.jahr, e.gezahlt, e.ab.zahlen))
    end
    A.push(e.farm)
end

function T.install()
    local cls = HW.access.env(HW.access.RT, "RTTaxSystem")
    if type(cls) ~= "table" then return end
    HW.hooks.wrap(cls, "generateTaxStatement", "amt", T.hookGenerate, { label = "RTTaxSystem.generateTaxStatement" })
    if HW.isServer() then
        HW.hooks.wrap(cls, "processTaxStatements", "amt", T.hookProcess, { label = "RTTaxSystem.processTaxStatements" })
    end
end

-- ------------------------------------------------------------------ Monatslauf (Server)

-- Vorauszahlungen in einem Terminmonat
function T.vorauszahlungen(monat)
    local ts = T.system()
    if ts == nil or not HW.settings.isOn("S7") or HW.state() ~= "normal" then return end
    local moy = R.moyOf(monat)
    local jahr = R.taxYear(monat)
    local intro = HW.intro("S7")
    for _, st in ipairs(ts.taxStatements or {}) do
        local farmId = st.farmId
        -- Grundlage ist der Bescheid fuer das Vorjahr (April dieses Steuerjahres erstellt)
        if farmId ~= nil and R.statementTaxYear(st.month or 0) == jahr - 1 then
            S.vz[farmId] = S.vz[farmId] or {}
            local v = S.vz[farmId][jahr]
            if v == nil then
                local freibetrag = A.cfg("S7", "freibetrag", 10000) * A.index()
                local basis = st.totalTax or 0
                local rate = R.vzRate(basis, A.cfg("S7", "quartalProzent", 20), freibetrag)
                v = { basis = basis, rate = rate, befreit = rate == 0, summe = 0, gezahlt = {}, abgerechnet = false }
                S.vz[farmId][jahr] = v
                HW.log("amt", string.format("Steuer Hof %s Steuerjahr %d: Vorauszahlung %s (Grundlage %d, Rate %d)",
                    tostring(farmId), jahr, v.befreit and "befreit" or "gilt", basis, rate))
                if v.befreit then
                    HW.notify(farmId, "sammel", "hw_amt_vz_befreit", A.money(freibetrag))
                end
            end
            if not v.befreit and v.gezahlt[moy] == nil then
                if intro then
                    if A.einmal(farmId, "vzintro:" .. tostring(jahr), monat) then
                        HW.notify(farmId, "sammel", "hw_core_einfuehrung", A.monthName(R.moyOf(HW.settings.introEnd("S7"))),
                            A.text("hw_amt_intro_s7", A.money(v.rate)))
                    end
                else
                    local booked = HW.money.book(farmId, -v.rate, "amt_vorauszahlung")
                    if booked ~= 0 then
                        v.gezahlt[moy] = -booked
                        v.summe = v.summe - booked
                        local n = 0
                        for _ in pairs(v.gezahlt) do n = n + 1 end
                        HW.notify(farmId, "sammel", "hw_amt_vz_gebucht", n, A.money(-booked))
                    end
                end
            end
        end
    end
end

-- Steuerberater: nur im Januar wechseln (Jahresplanung). Gebucht wird das Honorar fuer das Kalenderjahr.
function T.beraterSync(farmId, monat)
    if not HW.isServer() or HW.state() ~= "normal" or not HW.settings.isOn("S9") then return end
    if R.moyOf(monat) ~= 1 then return end
    local jahr = R.yearOf(monat)
    local wahl = HW.plan.get(farmId, "steuerberater")
    local b = S.berater[farmId]
    if wahl == "ja" then
        if b == nil or not b.aktiv or b.jahr ~= jahr then
            local fee = math.floor(A.cfg("S9", "honorar", 2500) * A.index() + 0.5)
            local booked = HW.money.book(farmId, -fee, "amt_berater")
            if booked ~= 0 then
                S.berater[farmId] = { aktiv = true, jahr = jahr, gezahlt = -booked }
                HW.notify(farmId, "sammel", "hw_amt_berater_an", A.money(-booked))
                HW.log("amt", string.format("Steuerberater Hof %s fuer Jahr %d beauftragt (Honorar %d)", tostring(farmId), jahr, -booked))
                A.push(farmId)
            end
        end
    elseif b ~= nil and b.aktiv then
        if b.jahr == jahr and (b.gezahlt or 0) > 0 then
            HW.money.book(farmId, b.gezahlt, "amt_berater")      -- im Januar noch umentschieden: Honorar zurueck
            HW.notify(farmId, "sammel", "hw_amt_berater_zurueck", A.money(b.gezahlt))
        end
        b.aktiv, b.gezahlt = false, 0
        HW.log("amt", string.format("Steuerberater Hof %s beendet", tostring(farmId)))
        A.push(farmId)
    end
end

function T.onMonth(monat)
    local moy = R.moyOf(monat)
    if R.vzTermin(moy) then T.vorauszahlungen(monat) end
    if moy == 1 then
        for _, farmId in ipairs(A.farmIds()) do T.beraterSync(farmId, monat) end
    end
end

-- im Januar auch zwischen den Monatswechseln: die Wahl in der Jahresplanung wird erst im Spiel getroffen
function T.onHour()
    if R.moyOf(HW.month()) ~= 1 then return end
    for _, farmId in ipairs(A.farmIds()) do T.beraterSync(farmId, HW.month()) end
end

-- ------------------------------------------------------------------ Anzeige (Server)

function T.statementOf(farmId)
    local ts = T.system()
    if ts == nil then return nil end
    for _, st in ipairs(ts.taxStatements or {}) do
        if st.farmId == farmId then return st end
    end
    return nil
end

-- Steuer seit April (RT-Schaetzung, mit Berater-Nachlass) oder nil
function T.steuerBisher(farmId)
    local ts = T.system()
    if ts == nil then return nil end
    local ok, st = pcall(function() return ts:getCurrentYearTaxToDate(farmId) end)
    if ok and type(st) == "table" then return st.totalTax or 0 end
    return nil
end

function T.prognose(farmId)
    local bisher = T.steuerBisher(farmId)
    if bisher == nil then return nil end
    local monat = HW.month()
    local gezahlt = A.vzGezahlt(farmId, R.taxYear(monat))
    return R.prognose(bisher, R.monateSeitApril(R.moyOf(monat)), gezahlt)
end

local row = function(...) return A.row(...) end

function T.rows(farmId)
    local rows = {}
    rows[#rows + 1] = row("kopf", "hw_amt_r_steuer")
    local monat = HW.month()
    local jahr = R.taxYear(monat)

    -- Berater
    if HW.settings.isOn("S9") then
        local b = S.berater[farmId]
        if b ~= nil and b.aktiv then
            rows[#rows + 1] = row("zeile", "hw_amt_r_berater_an", { A.cfg("S9", "rabattProzent", 5) }, b.gezahlt, true)
        else
            local fee = math.floor(A.cfg("S9", "honorar", 2500) * A.index() + 0.5)
            rows[#rows + 1] = row("zeile", "hw_amt_r_berater_aus", { A.money(fee), A.cfg("S9", "rabattProzent", 5) }, fee, false)
        end
        rows[#rows + 1] = row("hinweis", "hw_amt_r_berater_info")
    end

    -- Vorauszahlungen
    if HW.settings.isOn("S7") then
        if HW.intro("S7") then
            rows[#rows + 1] = row("hinweis", "hw_amt_r_intro", { A.monthName(R.moyOf(HW.settings.introEnd("S7"))) })
        end
        local v = (S.vz[farmId] or {})[jahr]
        local st = T.statementOf(farmId)
        if v ~= nil then
            if v.befreit then
                rows[#rows + 1] = row("zeile", "hw_amt_r_vz_befreit", { A.money(A.cfg("S7", "freibetrag", 10000) * A.index()) })
            else
                rows[#rows + 1] = row("zeile", "hw_amt_r_vz_rate", { A.money(v.rate), A.cfg("S7", "quartalProzent", 20) }, v.rate)
                rows[#rows + 1] = row("zeile", "hw_amt_r_vz_bisher", { A.money(v.summe or 0) }, v.summe or 0)
            end
        elseif st == nil then
            rows[#rows + 1] = row("hinweis", "hw_amt_r_vz_noch_nicht")
        else
            rows[#rows + 1] = row("hinweis", "hw_amt_r_vz_naechstes_jahr")
        end
        rows[#rows + 1] = row("hinweis", "hw_amt_r_vz_info")
        if st ~= nil and not st.paid then
            local ab = R.vzAbrechnung(st.totalTax or 0, A.vzGezahlt(farmId, R.statementTaxYear(st.month or 0)))
            if ab.rest >= 0 then
                rows[#rows + 1] = row("warn", "hw_amt_r_sept_zahlen", { A.money(ab.zahlen), A.monthName(9) }, -ab.zahlen)
            else
                rows[#rows + 1] = row("zeile", "hw_amt_r_sept_erstattung", { A.money(ab.erstattung), A.monthName(9) }, ab.erstattung)
            end
        end
    end
    return rows
end

-- Faelligkeiten (B12). Abfluesse negativ.
function T.due(farmId)
    local list = {}
    local monat = HW.month()
    if HW.settings.isOn("S7") then
        local st = T.statementOf(farmId)
        if st ~= nil and not st.paid then
            local ab = R.vzAbrechnung(st.totalTax or 0, A.vzGezahlt(farmId, R.statementTaxYear(st.month or 0)))
            list[#list + 1] = { monat = R.nextMonthWith(monat - 1, 9),
                text = A.text(ab.rest >= 0 and "hw_amt_due_steuer" or "hw_amt_due_erstattung"), betrag = -ab.rest }
        end
        if st ~= nil then
            local nm = R.naechsterVzTermin(monat - 1)       -- einschliesslich des laufenden Monats
            local v = (S.vz[farmId] or {})[R.taxYear(nm)]
            local rate = v ~= nil and v.rate or nil
            local befreit = v ~= nil and v.befreit
            if v == nil and R.statementTaxYear(st.month or 0) == R.taxYear(nm) - 1 then
                rate = R.vzRate(st.totalTax or 0, A.cfg("S7", "quartalProzent", 20), A.cfg("S7", "freibetrag", 10000) * A.index())
                befreit = rate == 0
            end
            if rate ~= nil and rate > 0 and not befreit and not HW.intro("S7") then
                list[#list + 1] = { monat = nm, text = A.text("hw_amt_due_vz"), betrag = -rate }
            end
        end
    end
    if HW.settings.isOn("S9") and HW.plan.get(farmId, "steuerberater") == "ja" then
        local nm = R.nextMonthWith(monat - 1, 1)
        local b = S.berater[farmId]
        if not (b ~= nil and b.aktiv and b.jahr == R.yearOf(nm)) then
            list[#list + 1] = { monat = nm, text = A.text("hw_amt_due_berater"),
                betrag = -math.floor(A.cfg("S9", "honorar", 2500) * A.index() + 0.5) }
        end
    end
    return list
end
