-- FS25_Hofwirtschaft - Bank: das Jahresziel. Ab Einstufung "gut" schlaegt die Bank nach dem Jahresgespraech bis zu
-- drei Ziele vor; der Hof darf EINES waehlen (freiwillig). Geschafft: ein Jahr lang etwas weniger Zins, als monatliche
-- Gutschrift (die Vertraege selbst bleiben, wie sie sind; das Hofdarlehen fuehrt BankCredit). Verfehlt: nur ein Brief.
--   st.ziel = { ab (Monat des Vorschlags), ids = { Vorschlaege }, wahl, base, schulden, grenze, hk, betrag (Ausgang),
--               reihe (monat -> Schulden), fremd (von anderen Hoefen ueberwiesen), minus, leer (nicht mehr zu schaffen),
--               zuletzt (zuletzt gewaehlt), bonus = { bis, satz100, summe } }
-- Nicht ausnutzbar: Ausgangswerte stehen beim Vorschlag fest, waehlen nur in den ersten Monaten, Schulden zaehlen auch
-- im Schnitt der letzten Monate (und mit dem Minus), Festgeld an jedem Monatswechsel, Ueberweisungen anderer Hoefe
-- zaehlen nicht. Entscheiden und melden nur auf dem Server.

local B = HWBank

local Z = {}
B.ziel = Z

local WAHL_MONATE = 3       -- so lange kann gewaehlt werden
local SENKEN = 0.85         -- "Schulden senken": hoechstens so viel von dem, was die Raten allein uebrig liessen
local SCHNITT = 6           -- ... auch im Schnitt der letzten so vielen Monatswechsel
local AUFTRAG_MONATE = 6
local FESTGELD = { 25000, 50000, 100000, 250000, 500000 }
local ARTEN = { "mehr", "schulden", "ruecklage", "ohneminus", "auftraege" }

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

local function einnahmen(st, von, bis)
    return B.akte.netto(st.bon or {}, B.akte.einnahmen(st), von, bis)
end

-- alle Schulden samt Minus auf dem Konto
local function schuldenHeute(farmId, st, monat)
    local l = B.akte.lage(farmId, st, B.manager(), monat)
    return round(l.schulden + math.max(0, -B.kontostand(farmId))), round(l.hkRest)
end

-- was die laufenden Raten in zwoelf Monaten von selbst tilgen (Tilgungspause: nichts)
local function planTilgung(farmId, st)
    local summe = 0
    local function dazu(rest, zins, rate, pause)
        rest = rest or 0
        for i = 1, 12 do
            if i > (pause or 0) then
                local tilg = math.max(0, math.min(rest, (rate or 0) - rest * (zins or 0) / 1200))
                rest, summe = rest - tilg, summe + tilg
            end
        end
    end
    for _, f in ipairs(st.fz or {}) do dazu(f.rest, (f.zins100 or 0) / 100, f.rate, f.pause) end
    local mgr = B.manager()
    for _, loan in pairs(B.kredite(farmId, mgr ~= nil and mgr.repository or nil)) do
        if not loan.paidOff then dazu(loan.restAmount, loan.interestRate, loan.monthlyPayment) end
    end
    return round(summe)
end

-- Festgeld, das wirklich eigenes ist: neues Bargeld aus Hofdarlehen, Minus und Ueberweisungen zaehlen nicht
local function eigenesFestgeld(farmId, st, z)
    local hk = round(B.akte.lage(farmId, st, B.manager(), HW.month()).hkRest)
    return B.festgeldSumme(st) - math.max(0, hk - (z.hk or 0)) - (z.fremd or 0) - math.max(0, -B.kontostand(farmId))
end

local function auftragMonate(st, von, bis)
    local n = 0
    for m = von, bis do
        if (((st.bon or {}).auftrag or {})[m] or 0) > 0 then n = n + 1 end
    end
    return n
end

local function festgeldZiel(st, umsatz)
    local mindest = B.euroCfg("B4", "festgeldMin")
    local betrag = mindest
    for _, x in ipairs(FESTGELD) do
        local w = HW.preis(x)
        if w >= mindest and w <= 0.15 * umsatz then betrag = w end
    end
    -- was schon angelegt ist, waere kein Ziel: eine Groesse mehr
    local hat = B.festgeldSumme(st)
    if hat >= betrag then
        betrag = hat + mindest
        for i = #FESTGELD, 1, -1 do
            local w = HW.preis(FESTGELD[i])
            if w > hat then betrag = w end
        end
    end
    return betrag
end

-- drei aus den passenden, jedes Jahr um eines weiter
local function waehleDrei(passt, jahr, zuletzt)
    if #passt <= 3 then return passt end
    local ids, n = {}, #passt
    for i = 0, n - 1 do
        local id = passt[(jahr + i) % n + 1]
        if #ids < 3 and id ~= zuletzt then ids[#ids + 1] = id end
    end
    return ids
end

-- S: nach dem Jahresgespraech
function Z.jahr(farmId, st, mgr, monat)
    local b = st.bon
    if b == nil or not B.an("B6") or (b.stufe or 0) < 3 or B.akte.sperre(st) then return false end
    local alt = st.ziel
    if alt ~= nil and alt.ids ~= nil then return false end      -- ein Ziel laeuft noch
    local l = B.akte.lage(farmId, st, mgr, monat)
    local z = { ab = monat, fremd = 0, reihe = {}, zuletzt = alt ~= nil and alt.zuletzt or nil,
        bonus = alt ~= nil and alt.bonus or nil }
    z.base = round(einnahmen(st, monat - 12, monat - 1))
    z.schulden, z.hk = schuldenHeute(farmId, st, monat)
    z.betrag = festgeldZiel(st, l.umsatz)
    z.grenze = math.floor(math.max(0, z.schulden - planTilgung(farmId, st)) * SENKEN)
    local geht = {
        mehr = z.base > 0,
        schulden = z.schulden >= HW.preis(20000) and z.grenze >= HW.preis(10000),
        ruecklage = B.an("B4") and l.umsatz >= z.betrag,
        ohneminus = B.kontostand(farmId) >= 0,
        auftraege = auftragMonate(st, monat - 12, monat - 1) >= 1,
    }
    local passt = {}
    for _, id in ipairs(ARTEN) do
        if geht[id] then passt[#passt + 1] = id end
    end
    if #passt == 0 then return false end
    z.ids = waehleDrei(passt, HW.yearOf(monat), z.zuletzt)
    st.ziel = z
    B.post.brief(farmId, st, { key = "hw_bank_post_ziel_frage" })
    HW.notify(farmId, "hinweis", "hw_bank_ziel_msg_frage")
    HW.log(B.ID, string.format("Hof %d: Jahresziel vorgeschlagen: %s", farmId, table.concat(z.ids, ", ")))
    return true
end

-- ------------------------------------------------------------------ Monatswechsel

local function geschafft(farmId, st, z, monat)
    local art = z.wahl
    if art == "mehr" then return einnahmen(st, z.ab, monat - 1) > z.base end
    if art == "auftraege" then return auftragMonate(st, z.ab, monat - 1) >= AUFTRAG_MONATE end
    if art == "ruecklage" then return not z.leer end
    if art == "ohneminus" then return not z.minus end
    local grenze = z.grenze - (z.fremd or 0)
    local summe, n = 0, 0
    for m = monat - SCHNITT + 1, monat do
        if z.reihe[m] ~= nil then summe, n = summe + z.reihe[m], n + 1 end
    end
    return n > 0 and (z.reihe[monat] or math.huge) <= grenze and summe / n <= grenze
end

-- die Zinsgutschrift des Monats: weniger Zins auf Fahrzeugfinanzierungen und das Hofdarlehen, nie unter ZINS_MIN
function Z.gutschrift(farmId, st, satz)
    local summe = 0
    local function dazu(rest, zins)
        summe = summe + (rest or 0) * math.max(0, math.min(satz, (zins or 0) - B.ZINS_MIN)) / 100 / 12
    end
    for _, f in ipairs(st.fz or {}) do
        if (f.gr or 0) == 0 and (f.plan or 0) ~= 1 then dazu(f.rest, (f.zins100 or 0) / 100) end
    end
    local mgr = B.manager()
    for _, loan in pairs(B.kredite(farmId, mgr ~= nil and mgr.repository or nil)) do
        local kr = (st.kredite or {})[loan.id]
        if not loan.paidOff and type(kr) == "table" and kr.hk == 1 then dazu(loan.restAmount, loan.interestRate) end
    end
    return round(summe)
end

-- S: je Monatswechsel, vor dem Monatslauf der Akte (er setzt das Kontotief zurueck)
function Z.monat(farmId, st, monat)
    local z = st.ziel
    if z == nil then return end
    local bonus = z.bonus
    if bonus ~= nil then
        if monat <= bonus.bis and B.verzug.rueckSumme(st) <= 0 then
            local betrag = Z.gutschrift(farmId, st, bonus.satz100 / 100)
            if betrag > 0 then bonus.summe = (bonus.summe or 0) + HW.money.book(farmId, betrag, "bank_erstattung") end
        end
        if monat >= bonus.bis then z.bonus = nil end
    end
    if z.ids == nil then return end
    local stand = B.kontostand(farmId)
    local tief = math.min((st.bon or {}).tief or stand, stand)
    if tief < 0 then z.minus = true end
    z.reihe[monat] = schuldenHeute(farmId, st, monat)
    if monat >= z.ab + WAHL_MONATE and eigenesFestgeld(farmId, st, z) < z.betrag then z.leer = true end
    if monat >= z.ab + 12 then
        if z.wahl ~= nil then
            local name = "hw_bank_ziel_n_" .. z.wahl
            if geschafft(farmId, st, z, monat) then
                local p = B.akte.p()
                local satz = ((st.bon or {}).stufe or 0) >= 4 and p.zielZinsTop or p.zielZins
                z.bonus = { bis = monat + 12, satz100 = round(satz * 100), summe = 0 }
                B.post.brief(farmId, st, { key = "hw_bank_post_ziel_ja", name, { monat = z.bonus.bis - 1 } })
                HW.notify(farmId, "hinweis", "hw_bank_ziel_msg_ja")
            else
                B.post.brief(farmId, st, { key = "hw_bank_post_ziel_nein", name })
                HW.notify(farmId, "hinweis", "hw_bank_ziel_msg_nein")
            end
            HW.log(B.ID, string.format("Hof %d: Jahresziel %s abgerechnet", farmId, z.wahl))
            z.zuletzt = z.wahl
        end
        z.ids, z.wahl = nil, nil
    elseif z.wahl == nil and monat >= z.ab + WAHL_MONATE then
        z.ids = nil         -- nicht gewaehlt: der Vorschlag verfaellt still
    end
end

-- S: Geld von einem anderen Hof zaehlt fuer das Ziel nicht
function Z.erhalten(farmId, betrag)
    local st = B.farms[farmId]
    local z = st ~= nil and st.ziel or nil
    if z ~= nil and z.ids ~= nil and betrag > 0 then
        z.fremd = (z.fremd or 0) + round(betrag)
        if B.kontostand(farmId) - betrag < 0 then z.minus = true end      -- aus dem Minus geholfen: es war da
    end
end

-- ------------------------------------------------------------------ Aktion (Server)

function Z.waehlen(farmId, args, connection)
    if not HW.net.hasPermission(connection, farmId, "TRANSFER_MONEY") then
        HW.log(B.ID, string.format("Hof %d: Jahresziel abgelehnt (kein Recht fuer Geld im Hof)", farmId))
        HW.notifyTo(connection, farmId, "fenster", "hw_bank_ziel_recht")
        return false
    end
    local st = B.farms[farmId]
    local z = st ~= nil and st.ziel or nil
    local id = nil
    for _, x in ipairs(z ~= nil and z.ids or {}) do
        if x == args.ziel then id = x end
    end
    if id == nil or z.wahl ~= nil or tonumber(args.ab) ~= z.ab or HW.month() >= z.ab + WAHL_MONATE then
        B.sende(farmId)
        return false
    end
    z.wahl = id
    HW.notify(farmId, "hinweis", "hw_bank_ziel_msg_gewaehlt", "hw_bank_ziel_n_" .. id)
    HW.log(B.ID, string.format("Hof %d: Jahresziel gewaehlt: %s", farmId, id))
    B.sende(farmId)
    return true
end

-- ------------------------------------------------------------------ Menue (Seite "Bank und Vertraege")

local function satzZelle(z, id)
    local key = "hw_bank_ziel_s_" .. id
    if id == "schulden" then return { key = key, { geld = z.grenze } } end
    if id == "ruecklage" then return { key = key, { geld = z.betrag } } end
    return key
end

-- "schon erreicht" erst, wenn auch der Schnitt am Ende passt, falls die Schulden so bleiben wie heute
local function schuldenErreicht(farmId, st, z, monat)
    local heute = schuldenHeute(farmId, st, monat)
    local summe, n = 0, 0
    for m = z.ab + 12 - SCHNITT + 1, z.ab + 12 do
        local wert = z.reihe[m]
        if m > monat then wert = heute end
        if wert ~= nil then summe, n = summe + wert, n + 1 end
    end
    local grenze = z.grenze - (z.fremd or 0)
    return heute <= grenze and (n == 0 or summe / n <= grenze)
end

-- der Stand in Worten
function Z.stand(farmId, st, z)
    local art, monat = z.wahl, HW.month()
    local function wort(ok) return ok and "hw_bank_ziel_w_erreicht" or "hw_bank_ziel_w_offen" end
    if art == "mehr" then return wort(einnahmen(st, z.ab, monat - 1) > z.base) end
    if art == "schulden" then return wort(schuldenErreicht(farmId, st, z, monat)) end
    if art == "auftraege" then
        local n = auftragMonate(st, z.ab, monat - 1)
        if n < AUFTRAG_MONATE and n + z.ab + 12 - monat < AUFTRAG_MONATE then return "hw_bank_ziel_w_vorbei" end
        return wort(n >= AUFTRAG_MONATE)
    end
    if (art == "ohneminus" and z.minus) or (art == "ruecklage" and z.leer) then return "hw_bank_ziel_w_vorbei" end
    if art == "ruecklage" and eigenesFestgeld(farmId, st, z) < z.betrag then return "hw_bank_ziel_w_festgeld" end
    if art == "ohneminus" and B.kontostand(farmId) < 0 then return "hw_bank_ziel_w_vorbei" end
    return "hw_bank_ziel_w_gut"
end

function Z.zeilen(farmId)
    local st = B.farms[farmId]
    local z = st ~= nil and st.ziel or nil
    if z == nil or B.manager() == nil then return {} end
    local zeilen = {}
    if z.ids ~= nil and z.wahl ~= nil then
        zeilen[#zeilen + 1] = { text = satzZelle(z, z.wahl) }
        zeilen[#zeilen + 1] = { text = "hw_bank_ziel_stand", w = Z.stand(farmId, st, z) }
        zeilen[#zeilen + 1] = { text = "hw_bank_ziel_ende", w = { monat = z.ab + 12 } }
        zeilen[#zeilen + 1] = { text = "hw_bank_ziel_lohn" }
    elseif z.ids ~= nil and HW.month() < z.ab + WAHL_MONATE then
        zeilen[1] = { text = "hw_bank_ziel_frage" }
        zeilen[2] = { text = "hw_bank_ziel_lohn" }
        local texte = {}
        for i, id in ipairs(z.ids) do
            texte[i] = satzZelle(z, id)
            zeilen[#zeilen + 1] = { text = texte[i] }
        end
        zeilen[#zeilen + 1] = { text = "hw_bank_ziel_fremd" }
        local namen = {}
        for i, id in ipairs(z.ids) do namen[i] = "hw_bank_ziel_n_" .. id end
        zeilen[#zeilen + 1] = { text = "hw_bank_ziel_bis", a = { monat = z.ab + WAHL_MONATE - 1 }, aktion = "ziel_waehlen",
            aktionTitel = "hw_bank_ziel_btn", args = { ab = z.ab }, confirm = true, folge = "hw_bank_ziel_folge",
            recht = "TRANSFER_MONEY",
            wahl = { { name = "ziel", titel = "hw_bank_ziel_wahl", werte = z.ids, texte = namen } } }
    end
    if z.bonus ~= nil then
        zeilen[#zeilen + 1] = { text = "hw_bank_ziel_bonus", a = { monat = z.bonus.bis - 1 }, b = round(z.bonus.summe), stil = "ok" }
    end
    return zeilen
end

-- ------------------------------------------------------------------ Speichern und Laden

function Z.save(xml, key, st)
    if type(st.ziel) == "table" then setXMLString(xml, key .. "#ziel", HW.codec.encode(st.ziel)) end
end

function Z.load(xml, key, st)
    local text = getXMLString(xml, key .. "#ziel")
    local z = type(text) == "string" and text ~= "" and HW.codec.decode(text) or nil
    st.ziel = nil
    if type(z) ~= "table" or type(z.ab) ~= "number" then return end
    for _, name in ipairs({ "base", "schulden", "hk", "betrag", "fremd" }) do z[name] = tonumber(z[name]) or 0 end
    z.reihe = type(z.reihe) == "table" and z.reihe or {}
    z.grenze = tonumber(z.grenze) or math.floor(z.schulden * SENKEN)
    if type(z.ids) ~= "table" then z.ids, z.wahl = nil, nil end
    if type(z.bonus) ~= "table" or type(z.bonus.bis) ~= "number" or type(z.bonus.satz100) ~= "number" then z.bonus = nil end
    st.ziel = z
end

-- ------------------------------------------------------------------ Anmeldung

local HAKEN = "bank_ziel"

function Z.register()
    HW.menu.registerSection(B.ID, { key = "bank:ziel", reiter = "bank", titel = "hw_bank_ziel_titel", gruppe = "hw_core_g_sparen", reihenfolge = 60,
        rows = Z.zeilen, actions = {} })
    HW.hooks.wrap(B.post, "jahr", HAKEN, function(orig, farmId, st, mgr, monat)
        local vorher = st.bon ~= nil and st.bon.jahr or nil
        orig(farmId, st, mgr, monat)
        if st.bon ~= nil and st.bon.jahr ~= vorher then
            local ok, err = pcall(Z.jahr, farmId, st, mgr, monat)
            if not ok then HW.warnOnce("zieljahr", "Bank: Jahresziel nicht vorgeschlagen: " .. tostring(err)) end
        end
    end, { label = "HW.bank.post.jahr (Jahresziel)" })
    HW.hooks.wrap(B, "onAction", HAKEN, function(orig, farmId, name, args, isAdmin, connection)
        if name == "ziel_waehlen" then
            if not HW.isServer() or farmId == nil or farmId <= 0 then return false end
            return Z.waehlen(farmId, type(args) == "table" and args or {}, connection)
        end
        return orig(farmId, name, args, isAdmin, connection)
    end, { label = "HWBank.onAction (Jahresziel)" })
    -- Ueberweisungen zwischen Hoefen: was ankommt, merken (ueber den Kontostand, ohne Feldnamen des Ereignisses)
    if type(TransferMoneyEvent) == "table" and type(TransferMoneyEvent.run) == "function" then
        HW.hooks.wrap(TransferMoneyEvent, "run", HAKEN, function(orig, self, connection, ...)
            if not HW.isServer() then return orig(self, connection, ...) end
            local vorher = {}
            for _, id in ipairs(B.hofIds()) do vorher[id] = B.kontostand(id) end
            local ergebnis = orig(self, connection, ...)
            for id, geld in pairs(vorher) do Z.erhalten(id, B.kontostand(id) - geld) end
            return ergebnis
        end, { label = "TransferMoneyEvent.run (Jahresziel)" })
    end
end
