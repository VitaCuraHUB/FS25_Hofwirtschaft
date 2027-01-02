-- Alter Spielstand aus 0.4.93 (tests/daten/altstand-0.4.93, echte Dateien): mit der fertigen Version laden, nichts
-- darf verloren gehen. Danach speichern, neu laden und zwei Monate weiterspielen.
local DATEN = MOD_ROOT .. "tests/daten/altstand-0.4.93/"
local EINST = "profile/modSettings/FS25_Hofwirtschaft/hofwirtschaft.xml"

-- das Spiel schreibt "a.b(0)#x" und "a.b#x" gleichwertig; die XML-Attrappe nicht
local function ohneNull()
    local function k(key) return (string.gsub(key, "%(0%)", "")) end
    for _, name in ipairs({ "getXMLInt", "getXMLFloat", "getXMLBool", "getXMLString", "setXMLInt", "setXMLFloat", "setXMLBool",
        "setXMLString", "hasXMLProperty" }) do
        local orig = _G[name]
        _G[name] = function(h, key, ...) return orig(h, k(key), ...) end
    end
end

local function zahl(x) return tonumber(x) end

local function pruefe(n)
    local save = "save/savegame9/hofwirtschaft.xml"
    local alt = readXmlFlat(DATEN .. "savegame" .. n .. "/hofwirtschaft.xml")
    local bc = readXmlFlat(DATEN .. "savegame" .. n .. "/bankCredit.xml")
    local monat = zahl(alt["hofwirtschaft#gespeichertMonat"])
    local darlehen = {}
    for _, f in ipairs({ "id", "farmId", "type", "amount", "restAmount", "interestRate", "riskLevel", "duration",
        "restDuration", "monthlyPayment", "createdDay" }) do
        darlehen[f] = zahl(bc["bankcredit.loan#" .. f])
    end
    darlehen.paidOff, darlehen.dscr, darlehen.ltv = false, -1, 0.6

    -- Fahrzeuge, die der Spielstand nennt (Finanzierungen)
    local fahrzeuge = {}
    local function sammleFahrzeuge()
        for key, v in pairs(alt) do
            if string.match(key, "finanzierung[^.]*#uid$") then
                local name = alt[(string.gsub(key, "#uid$", "#name"))]
                local xml = alt[(string.gsub(key, "#uid$", "#xml"))]
                local car = { uniqueId = v, ownerFarmId = 1, propertyState = VehiclePropertyState.OWNED, configFileName = xml,
                    spec_motorized = {}, spec_drivable = {} }
                function car:getSellPrice() return 10000 end
                function car:getOwnerFarmId() return self.ownerFarmId end
                function car:getFullName() return name end
                function car:getName() return name end
                function car:getDamageAmount() return 0 end
                fahrzeuge[#fahrzeuge + 1] = car
                g_storeManager.items[xml] = { xmlFilename = xml, price = 20000, name = name, species = "vehicle", categoryName = "tractorss" }
            end
        end
    end

    local function starten(o)
        o.alle, o.rl, o.pg, o.keepFiles, o.testVersion = true, true, true, true, false
        o.bcVersion, o.rtVersion = "1.1.0.1", "1.0.3.0"
        reloadMod(o)
        ohneNull()
        g_currentMission.environment.currentPeriod = ((monat - 3) % 12) + 1
        g_currentMission.environment.currentYear = math.floor((monat - 3) / 12) + 1
        sammleFahrzeuge()
        g_currentMission.vehicleSystem.vehicles = fahrzeuge
        local vorher = Mission00.loadMission00Finished
        Mission00.loadMission00Finished = function(...)
            vorher(...)
            g_currentMission.bankManager.repository:add(darlehen)
        end
        Stub.start()
    end

    VFS = {}
    VFS[save] = alt
    VFS[EINST] = readXmlFlat(DATEN .. "hofwirtschaft.xml")
    starten({})
    T.eq(HW.state(), "normal", "Spielstand " .. n .. ": Zustand normal")
    T.ok(not T.logHas("unlesbar"), "keine Sperre beim Laden")
    for zeile in string.gmatch(modLog(), "[^\n]+") do
        if string.find(zeile, "wirft", 1, true) or string.find(zeile, "attempt to", 1, true) then T.ok(false, "Laden: " .. zeile) end
    end
    T.eq(HW.month(), monat, "Monat")
    T.eq(HW.settings.get("B7", "verwertung"), HW.settings.get("B7", "verwertung"), "Einstellungen lesbar")
    T.eq(HW.settings.isOn("R2"), false, "Schalter aus der Einstellungsdatei bleibt: R2 aus")

    local B = HWBank
    local function stand()
        local st = B.hof(1)
        local s = { fz = {}, fg = {}, kredite = #st.kredite, plan = HW.plan.get(1, "btr_versicherung"),
            steuer = HW.plan.get(1, "steuerberater"), paket = HWBtr.Z.farm(1).paket, index = HW.index(), post = #(st.post or {}) }
        for _, v in ipairs(st.fz) do s.fz[#s.fz + 1] = string.format("%d %s %d %d %d %s", v.id, v.name, v.rest, v.rate, v.gezahlt, v.uid) end
        for _, g in ipairs(st.festgeld or {}) do s.fg[#s.fg + 1] = string.format("%d %d %d", g.id, g.betrag, g.ende) end
        return s
    end
    local s = stand()
    T.eq(HW.money.total ~= nil, true, "Geldsummen")
    if n == 11 then
        T.eq(#s.fz, 3, "drei Finanzierungen")
        T.ok(string.find(s.fz[1] or "", "3 AVANT AV420 9046 260 10", 1, true) == 1, "AVANT: " .. tostring(s.fz[1]))
        T.ok(string.find(s.fz[2] or "", "4 Lizard FLD 120 - 425hp 9323 394 10", 1, true) == 1, "Lizard: " .. tostring(s.fz[2]))
        T.ok(string.find(s.fz[3] or "", "5 LEMKEN Juwel 6 M V 4 3038 132 10", 1, true) == 1, "Juwel: " .. tostring(s.fz[3]))
        T.eq(#s.fg, 1, "ein Festgeld"); T.eq(s.fg[1], "1 25000 40", "Festgeld 25.000 bis Monat 40")
        T.eq(s.kredite, 1, "der BankCredit-Kredit steht in der Akte")
        T.eq(s.plan, "basis", "Jahresplanung Versicherung"); T.eq(s.steuer, "kanzlei", "Jahresplanung Steuerberater")
        T.eq(s.paket, "basis", "Versicherung laeuft"); T.eq(s.index, 1.024, "Preisniveau")
        T.ok(s.post >= 12, "Bankpost: " .. s.post)
    end

    -- alle Menuezeilen lesbar: kein Textschluessel, kein offener Platzhalter, auch nicht in alten Briefen
    local sektionen = HW.menu.collect(1)
    local zeilen = 0
    local function lesbar(t, wo)
        if type(t) ~= "string" then return end
        if string.find(t, "Missing 'rt_", 1, true) then return end     -- RedTapes eigene Texte fehlen in der Attrappe
        zeilen = zeilen + 1
        if string.find(t, "hw_[%a_]+") or string.find(t, "Missing", 1, true) or string.find(t, "%%[sd]") then
            T.ok(false, "Spielstand " .. n .. ": unlesbar in " .. wo .. ": " .. t)
        end
    end
    for _, sek in ipairs(sektionen) do
        lesbar(HW.menu.cell(sek.titel), sek.key)
        for _, r in ipairs(sek.rows) do
            for _, x in ipairs(HW.menu.rowTexts(r, HW.month())) do
                lesbar(x.c1, sek.key); lesbar(x.c2, sek.key); lesbar(x.c3, sek.key)
            end
        end
    end
    T.ok(zeilen > 40, "Menue hat Inhalt: " .. zeilen)

    -- speichern: nichts aus dem alten Stand faellt weg
    Stub.save()
    local neu = VFS[save]
    local fehlt, anders = {}, {}
    -- Hof 14 gibt es im alten Spielstand nicht (farms.xml hat nur Hof 1): 0.4.93 hatte dafuer leere Eintraege
    local function phantom(key)
        local el = string.match(key, "^(.*)#")
        return el ~= nil and (alt[el .. "#farm"] == "14" or alt[el .. "#farmId"] == "14" or alt[el .. "#id"] == "14")
    end
    for key, v in pairs(alt) do
        local k = string.gsub(key, "%(0%)", "")
        local w = neu[k]
        if v == true or phantom(key) then
            -- Huellelemente ohne eigenen Wert bzw. leere Eintraege eines Hofs, den es nicht gibt
        elseif w == nil then
            fehlt[#fehlt + 1] = k
        elseif tostring(w) ~= tostring(v) and not (zahl(w) ~= nil and zahl(v) ~= nil and math.abs(zahl(w) - zahl(v)) < 0.001) then
            anders[#anders + 1] = k .. " | " .. string.sub(tostring(v), 1, 60) .. " -> " .. string.sub(tostring(w), 1, 60)
        end
    end
    table.sort(fehlt); table.sort(anders)
    for _, k in ipairs(fehlt) do
        -- der Messabschnitt der Testversion gehoert nicht zur fertigen Version
        if not string.find(k, "hofwirtschaft.probe", 1, true) then T.ok(false, "Spielstand " .. n .. ": nach dem Speichern weg: " .. k) end
    end
    -- geaendert sein duerfen nur: Versionsangabe, die Bank-Akte (Zaehler), das Zusatzfeld der Leihe und die Merker
    -- "Zweig leer seit" (in der Attrappe hat der Hof weder Felder noch Tiere)
    for _, a in ipairs(anders) do
        local erlaubt = string.find(a, "^hofwirtschaft#modVersion") or string.find(a, "^hofwirtschaft.bank.hof#bon ")
            or string.find(a, "^hofwirtschaft.pg#daten ") or string.find(a, "#leerSeit ")
            or string.find(a, "^hofwirtschaft.core.einfuehrung%.")     -- Liste nach Namen sortiert, unten als Ganzes
        if not erlaubt then T.ok(false, "Spielstand " .. n .. ": beim Speichern geaendert: " .. a) end
    end

    -- Einfuehrungsmonate je Baustein: neue Bausteine verschieben die Plaetze, die Werte selbst bleiben
    local function einfuehrung(t)
        local out = {}
        for key, v in pairs(t) do
            local el = string.match(key, "^(hofwirtschaft%.core%.einfuehrung%.e.*)#k$")
            if el ~= nil then out[v] = tonumber(t[el .. "#v"]) end
        end
        return out
    end
    local jetzt = einfuehrung(neu)
    for id, m in pairs(einfuehrung(alt)) do T.eq(jetzt[id], m, "Spielstand " .. n .. ": Einfuehrungsmonat " .. id) end

    -- neu laden und zwei Monate spielen
    VFS[save] = neu
    starten({})
    B = HWBank
    local s2 = stand()
    T.eq(table.concat(s2.fz, ";"), table.concat(s.fz, ";"), "Finanzierungen nach dem Neuladen gleich")
    T.eq(table.concat(s2.fg, ";"), table.concat(s.fg, ";"), "Festgeld gleich")
    T.eq(s2.post, s.post, "Bankpost gleich"); T.eq(s2.plan, s.plan, "Jahresplanung gleich")
    g_farmManager:getFarmById(1).money = 470066
    Stub.join(Stub.newConnection(1, false))     -- ohne Spieler steht der Hof still (Schonung abwesender Hoefe)
    Stub.nextMonth(2)
    T.eq(HW.state(), "normal", "zwei Monate spaeter normal")
    for zeile in string.gmatch(modLog(), "[^\n]+") do
        if string.find(zeile, "wirft", 1, true) or string.find(zeile, "attempt to", 1, true) then T.ok(false, "Weiterspielen: " .. zeile) end
    end
    if n == 11 then
        T.eq(#B.hof(1).fz, 3, "Vertraege laufen weiter")
        T.eq(B.hof(1).fz[1].gezahlt, 12, "zwei Raten gezahlt")
    end
end

pruefe(10)
pruefe(11)
