-- FS25_Hofwirtschaft - Bank: die Startpakete - Waehlen, Vertrag, Etappen. Ein neu gegruendeter Hof darf in seinen
-- ersten aktiven Monaten (BankGruender.lua: G.wahlRest) einmal eines der Pakete aus BankPakete.lua waehlen; es
-- ersetzt die Sonderrechte des Gruenderjahrs. Nur der Hofleiter, der Server entscheidet.
-- Das Darlehen ist ein Vertrag der Bank wie eine Finanzierung ohne Fahrzeug (st.fz, gr = 1): Raten, Pause,
-- Rueckstand, Mahnleiter und "zaehlt als Schuld" kommen von dort.
--   st.gruend.d = { paket, sp (Schwerpunkt oder "alle"), betrag, fz (Nummer des Vertrags), aktiv (aktive Monate seit
--                   Unterschrift), start (Monat), frist, strafe, geschenk, gebuehrHalb, gebuehrSpaet,
--                   stand = "offen" | "fertig" | "frei",
--                   et = Etappen, beim Waehlen aus dem Paket kopiert (spaetere Datenaenderungen wirken nicht auf
--                        laufende Vertraege), je mit s = "offen" | "nachfrist" | "ok" | "verfehlt" | "gescheitert" }
-- UNGETESTET im Spiel: alles hier.

local B = HWBank
local Q = HWBankBonitaet
local D = B.darlehen

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

local function darlehenVon(st)
    return st ~= nil and st.gruend ~= nil and st.gruend.d or nil
end

local function vertrag(st, id)
    for i, f in ipairs(st.fz or {}) do
        if f.id == id and (f.gr or 0) == 1 then return f, i end
    end
    return nil
end

local function laeuft(d) return d ~= nil and d.stand == "offen" end
local function offen(e) return e.s == "offen" or e.s == "nachfrist" end
local function euro(x) return x ~= nil and HW.preis(x, HW.index()) or nil end

D.von, D.vertrag, D.laeuft, D.offen, D.euro = darlehenVon, vertrag, laeuft, offen, euro

function D.paket(id)
    for _, p in ipairs(B.PAKETE) do
        if p.id == id then return p end
    end
    return nil
end

function D.freigegeben(def, p) return def.frei == true or (p.grAlle or 0) >= 1 end

-- ------------------------------------------------------------------ Waehlen

-- nil = darf waehlen, sonst der Textschluessel des Grunds
function D.hindernis(farmId, st, p)
    if (p.grAn or 0) < 1 or darlehenVon(st) ~= nil or B.gruender.wahlRest(farmId, st, p) <= 0 then return "hw_bank_gr_nicht" end
    if B.gruender.hilfe(farmId, st) ~= nil then return "hw_bank_gr_schon_hilfe" end
    if B.akte.sperre(st) or (st.mahn ~= nil and (st.mahn.stufe or 0) > 0) then return "hw_bank_gr_sperre" end
    return nil
end

local function nein(connection, farmId, key)
    HW.notifyTo(connection, farmId, "hinweis", key)
    return false
end

-- ein Vertrag der Bank ohne Fahrzeug. art: 1 Darlehen des Pakets, 2 Strafe, 3 Rueckzahlplan
function D.neuerVertrag(st, art, name, betrag, zins100, rate, monate, pause, wer, werId)
    st.fz = st.fz or {}
    st.fzNr = (st.fzNr or 0) + 1
    local f = { id = st.fzNr, uid = "", name = name, xml = "", preis = 0, anzahlung = 0, betrag = betrag, rest = betrag,
        zins100 = zins100, rate = rate, monate = monate, start = HW.month(), gezahlt = 0, verpasst = 0, offen = 0,
        ausweg = 0, rueck = 0, rueckZins = 0, plan = 0, pause = pause, gespraech = 0, brauchte = 0, gr = art,
        wer = wer, werId = werId }
    st.fz[#st.fz + 1] = f
    return f
end

local function folgenKopie(liste)
    if liste == nil then return nil end
    local out = {}
    for i, x in ipairs(liste) do
        out[i] = { art = x.art, plus = x.plus, anteil = x.anteilRestschuld, monate = x.monate, raten = x.raten, betrag = euro(x.betrag),
            best = x.anteilBestesEinnahmenJahr, hoechstens = euro(x.hoechstens) }
    end
    return out
end

-- die Etappen eines Pakets fuer diesen Schwerpunkt, als eigene Kopie mit Preisen von heute
local function kopie(def, sp)
    local out = {}
    for i, e in ipairs(def.etappen[sp] or {}) do
        local n = { id = e.id, nach = e.nach, frueh = e.frueh == true, auszahlung = e.auszahlung or 0, s = "offen", k = {},
            geschafft = folgenKopie(e.geschafft), geschafftNachFrist = folgenKopie(e.geschafftNachFrist),
            verfehlt = folgenKopie(e.verfehlt), unter50 = folgenKopie(e.unter50) }
        for j, k in ipairs(e.k) do
            local geld = D.KRITERIEN[k.id] ~= nil and D.KRITERIEN[k.id].geld
            local tier = nil
            if k.tier ~= nil then
                tier = {}
                for t, art in ipairs(k.tier) do tier[t] = art end
            end
            n.k[j] = { id = k.id, tier = tier, quelle = k.quelle,
                wert = geld and euro(k.wert) or k.wert, allein = geld and euro(k.allein) or k.allein }
        end
        if e.nachfrist ~= nil then n.nachfrist = { monate = e.nachfrist.monate, ab = e.nachfrist.ab } end
        out[i] = n
    end
    return out
end

function D.zinsVon(def) return math.max(0, B.basisZins(B.manager()) + (def.zins or 0)) end

-- args = { paket = Kennung, schwerpunkt = Kennung (nur bei Paketen mit Wahl) }
function D.waehlen(farmId, args, connection)
    if not HW.isServer() then return false end
    if not HW.net.isFarmManager(connection, farmId) then return nein(connection, farmId, "hw_bankv_hk_nur_leiter") end
    local p = B.akte.p()
    local st = B.hof(farmId)
    local def, sp = D.paket(args.paket), "alle"
    if def ~= nil and def.schwerpunkte ~= nil then
        sp = nil
        for _, x in ipairs(def.schwerpunkte) do
            if x == args.schwerpunkt then sp = x end
        end
    end
    if def == nil or sp == nil then return nein(connection, farmId, "hw_bankv_hk_fehler") end
    local grund = D.hindernis(farmId, st, p)
    if grund ~= nil then return nein(connection, farmId, grund) end
    if not D.freigegeben(def, p) then return nein(connection, farmId, "hw_bank_gr_spaeter") end
    local wer, werId = HW.net.userOf(connection)
    if werId ~= "" and B.gruenderKonten["d:" .. werId] then return nein(connection, farmId, "hw_bank_gr_schon") end

    local betrag = euro(def.betrag)
    local sofort = round(betrag * (def.sofort or 100) / 100)
    local zins = D.zinsVon(def)
    local rate = Q.rate(sofort, zins, def.laufzeit)
    if HW.money.book(farmId, sofort, "bank_fz_auszahlung") == 0 then return nein(connection, farmId, "hw_bankv_hk_fehler") end
    local f = D.neuerVertrag(st, 1, HW.menu.text("hw_bank_gr_name"), sofort, round(zins * 100), rate, def.laufzeit, def.pause or 0, wer, werId)
    local d = { paket = def.id, sp = sp, betrag = betrag, fz = f.id, aktiv = 0, start = HW.month(), frist = def.frist,
        beste = 0, geschenk = euro(def.geschenk), gebuehrHalb = euro(def.gebuehrHalb),
        gebuehrSpaet = euro(def.gebuehrSpaet), stand = "offen", u = {}, q = {}, pm = {}, et = kopie(def, sp) }
    if #d.et == 0 then d.stand = "fertig" end
    st.gruend.d = d
    if werId ~= "" then B.gruenderKonten["d:" .. werId] = true end
    HW.log(B.ID, string.format("Hof %d: Startpaket %s / %s: %d (sofort %d), Zins %.2f, gewaehlt von '%s'",
        farmId, def.id, sp, betrag, sofort, zins, wer))
    pcall(B.akte.vertrag, farmId, st, false)
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_start", { key = "hw_bank_gr_paket_" .. def.id, { geld = betrag } }, { geld = sofort } })
    HW.notify(farmId, "hinweis", "hw_bank_gr_gezahlt", { geld = sofort })
    return true
end

-- ------------------------------------------------------------------ Schutz des Geldes

-- Darf der Vertrag noch nicht ganz zurueckgezahlt werden? (Ziel laeuft, noch keine 12 aktiven Monate)
function D.gebunden(farmId, st)
    local d = darlehenVon(st)
    return laeuft(d) and d.aktiv < 12
end

-- Solange eine Etappe laeuft, geht an andere Hoefe nur, was ueber der offenen Restschuld des Darlehens liegt
function D.darfUeberweisen(connection, betrag)
    local farmId = nil
    pcall(function()
        local userId = g_currentMission.userManager:getUserIdByConnection(connection)
        farmId = g_farmManager:getFarmByUserId(userId).farmId
    end)
    local st = farmId ~= nil and B.farms[farmId] or nil
    local d = darlehenVon(st)
    if not laeuft(d) then return true end
    local f = vertrag(st, d.fz)
    if f == nil then return true end
    betrag = tonumber(betrag)
    if betrag ~= nil and B.kontostand(farmId) - betrag >= f.rest then return true end
    HW.log(B.ID, string.format("Hof %d: Ueberweisung %s abgelehnt (Startpaket laeuft, Restschuld %d)", farmId, tostring(betrag), f.rest))
    HW.notifyTo(connection, farmId, "fenster", "hw_bank_gr_ueberweisen", { geld = f.rest })
    return false
end

-- Vertrag weg = zurueckgezahlt: keine Etappen mehr, keine Folgen, keine Auszahlung
function D.pruefeAbgeloest(farmId, st)
    local d = darlehenVon(st)
    if not laeuft(d) or vertrag(st, d.fz) ~= nil then return false end
    d.stand = "frei"
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_abgeloest" })
    HW.log(B.ID, string.format("Hof %d: Startpaket zurueckgezahlt - keine Etappen mehr", farmId))
    return true
end

-- ------------------------------------------------------------------ Auszahlung und Folgen

function D.neueRate(f)
    f.rate = Q.rate(f.rest, f.zins100 / 100, math.max(1, f.monate - (f.gezahlt or 0)))
end

local function auszahlen(farmId, st, d, f, prozent)
    local betrag = math.min(round(d.betrag * prozent / 100), d.betrag - f.betrag)
    if betrag <= 0 or HW.money.book(farmId, betrag, "bank_fz_auszahlung") == 0 then return end
    f.betrag, f.rest = f.betrag + betrag, f.rest + betrag
    D.neueRate(f)
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_teil2", { geld = betrag }, { geld = f.rate } })
    HW.sammel(farmId, "hw_bank_gr_s_teil2", { geld = betrag })
    HW.log(B.ID, string.format("Hof %d: Startpaket: weiterer Teil %d ausgezahlt, Rate jetzt %d", farmId, betrag, f.rate))
end

-- der Strafen-Eintrag des Stichtags (Folgen "verfehlt"), egal ob aus den Daten oder aus der Kopie
function D.strafEintrag(etappen)
    for _, e in ipairs(etappen or {}) do
        if e.id == "stichtag" then
            for _, x in ipairs(e.verfehlt or {}) do
                if x.art == "strafe" then return x end
            end
        end
    end
    return nil
end

-- Hoehe der Strafe: der Mindestbetrag, bei viel Umsatz ein Anteil der besten 12 Monate seit Unterschrift, gedeckelt
function D.strafHoehe(d, x)
    if x == nil then return 0 end
    local mindest = x.betrag or 0
    if x.best == nil then return mindest end
    local anteil = math.floor((d.beste or 0) * x.best / 100)
    return math.max(mindest, math.min(x.hoechstens or anteil, anteil))
end

-- art -> fn(farmId, st, d, f (Darlehen, kann nil sein), x (Folge aus der Kopie))
D.FOLGEN = {
    strafe = function(farmId, st, d, _, x)
        local hoehe, raten = D.strafHoehe(d, x), math.max(1, x.raten or 1)
        local s = D.neuerVertrag(st, 2, HW.menu.text("hw_bank_gr_strafe_name"), hoehe, 0, math.ceil(hoehe / raten), raten, 0, "", "")
        s.plan, s.zinsOffen = 1, hoehe
    end,
    zins = function(_, _, _, f, x)
        if f == nil then return end
        f.zins100 = math.max(0, f.zins100 + round(x.plus * 100))
        D.neueRate(f)
    end,
}

local function folgen(farmId, st, d, liste)
    for _, x in ipairs(liste or {}) do
        local fn = D.FOLGEN[x.art]
        if fn ~= nil then fn(farmId, st, d, (vertrag(st, d.fz)), x)
        else HW.warnOnce("grfolge:" .. tostring(x.art), "Startpaket: Folge unbekannt: " .. tostring(x.art)) end
    end
end

-- ------------------------------------------------------------------ Monatswechsel

local MONATE = 12

local function anhaengen(reihe, wert)
    reihe[#reihe + 1] = round(wert)
    while #reihe > MONATE do table.remove(reihe, 1) end
end

function D.frist(e)
    return e.nach + (e.s == "nachfrist" and e.nachfrist.monate or 0)
end

-- die Zahl, die fuer diesen Hof gilt
function D.soll(d, k) return k.wert or 0 end

-- alle Kriterien einer Etappe: erfuellt, schwaechster Stand in Prozent
function D.etappeStand(farmId, st, d, e)
    local alle, tief = true, 100
    for _, k in ipairs(e.k) do
        local _, ok, prozent = D.messen(farmId, st, d, k, D.soll(d, k))
        alle, tief = alle and ok, math.min(tief, prozent)
    end
    return alle, tief
end

local function erfuellt(farmId, st, d, e)
    local nachfrist = e.s == "nachfrist"
    e.s = "ok"
    local f = vertrag(st, d.fz)
    if e.auszahlung > 0 and f ~= nil then auszahlen(farmId, st, d, f, e.auszahlung) end
    if e.id ~= "stichtag" then return end
    folgen(farmId, st, d, nachfrist and e.geschafftNachFrist or e.geschafft)
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_erfuellt" })
    HW.notify(farmId, "fenster", "hw_bank_gr_erfuellt")
end

local function verfehlt(farmId, st, d, e, tief)
    local liste = e.verfehlt
    e.s = "verfehlt"
    if tief < 50 and e.unter50 ~= nil then liste, e.s = e.unter50, "gescheitert" end
    if liste == nil then return end
    folgen(farmId, st, d, liste)
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_" .. e.s })
    HW.notify(farmId, "fenster", "hw_bank_gr_verfehlt")
end

-- jetzt = abrechnen, auch ohne Nachfrist (Hoechstdauer)
local function etappe(farmId, st, d, e, aktiv, jetzt)
    local alle, tief = D.etappeStand(farmId, st, d, e)
    local amStichtag = jetzt or (aktiv and d.aktiv >= D.frist(e))
    if alle and (amStichtag or (e.frueh and not B.akte.sperre(st))) then
        erfuellt(farmId, st, d, e)
    elseif amStichtag then
        if e.frueh then
            e.s = "verfehlt"
        elseif not jetzt and e.s == "offen" and e.nachfrist ~= nil and tief >= e.nachfrist.ab then
            e.s = "nachfrist"
            B.post.brief(farmId, st, { key = "hw_bank_gr_post_nachfrist", e.nachfrist.monate })
            HW.notify(farmId, "fenster", "hw_bank_gr_nachfrist", e.nachfrist.monate)
        else
            verfehlt(farmId, st, d, e, tief)
        end
        HW.log(B.ID, string.format("Hof %d: Startpaket, Etappe %s nach %d Monaten: %s (schwaechstes Kriterium %d %%)",
            farmId, tostring(e.id), d.aktiv, e.s, tief))
    elseif aktiv and e.id == "stichtag" then
        -- Erinnerung bei halber Zeit sowie 6 und 3 Monate vor dem Ende
        local rest = D.frist(e) - d.aktiv
        local halb = d.aktiv >= math.floor(e.nach / 2) and not e.halb
        local sechs = rest <= 6 and not e.sechs
        local drei = rest <= 3 and not e.drei
        if halb or sechs or drei then
            e.halb = e.halb or halb
            e.sechs = e.sechs or sechs
            e.drei = e.drei or drei
            B.post.brief(farmId, st, { key = "hw_bank_gr_post_erinnerung", rest })
            HW.sammel(farmId, "hw_bank_gr_s_erinnerung", rest)
        end
    end
end

-- was der abgelaufene aktive Monat gebracht hat
function D.buchen(farmId, st, d, monat)
    local b = st.bon or {}
    local roh = (B.akte.einnahmen(st))[monat - 1] or 0
    if b.tierZaehlt then roh = roh + ((b.tierVk or {})[monat - 1] or 0) - ((b.tier or {})[monat - 1] or 0) end
    d.u = d.u or {}
    anhaengen(d.u, roh)
    local jahr = 0
    for _, x in ipairs(d.u) do jahr = jahr + x end
    d.beste = math.max(d.beste or 0, jahr)
    for _, quelle in pairs(D.QUELLEN or {}) do
        d.q[quelle] = d.q[quelle] or {}
        anhaengen(d.q[quelle], d.pm[quelle] or 0)
    end
end

-- S: je Monatswechsel, vor dem Raten-Einzug. aktiv = im abgelaufenen Monat war jemand vom Hof online.
function D.monat(farmId, st, monat, aktiv)
    local d = darlehenVon(st)
    if not laeuft(d) or D.pruefeAbgeloest(farmId, st) then return end
    if aktiv then
        d.aktiv = d.aktiv + 1
        D.buchen(farmId, st, d, monat)
    end
    d.pm = {}
    for _, e in ipairs(d.et) do
        if offen(e) and d.stand == "offen" then
            etappe(farmId, st, d, e, aktiv)
            -- der Stichtag beendet das Paket
            if e.id == "stichtag" and not offen(e) then
                d.stand = "fertig"
                for _, x in ipairs(d.et) do
                    if offen(x) then x.s = "verfehlt" end
                end
            end
        end
    end
end

-- ------------------------------------------------------------------ Laden

function D.lesen(text)
    local d = HW.codec.decode(text)
    if type(d) ~= "table" or type(d.paket) ~= "string" or type(d.stand) ~= "string" then return nil end
    d.u = type(d.u) == "table" and d.u or {}
    d.q = type(d.q) == "table" and d.q or {}
    d.pm = type(d.pm) == "table" and d.pm or {}
    d.aktiv = tonumber(d.aktiv) or 0
    d.start = tonumber(d.start) or HW.month()
    d.beste = tonumber(d.beste) or 0
    local et = {}
    for _, e in ipairs(type(d.et) == "table" and d.et or {}) do
        e.k, e.auszahlung = e.k or {}, e.auszahlung or 0
        et[#et + 1] = e
    end
    d.et = et
    return d
end

-- ------------------------------------------------------------------ Anzeige

local function zahl(k, x)
    if D.KRITERIEN[k.id] ~= nil and D.KRITERIEN[k.id].geld then return { geld = x } end
    return tostring(x)
end

local function kritName(k)
    local name = k.id
    if k.tier ~= nil then name = name .. "_" .. table.concat(k.tier, "_") end
    if k.quelle ~= nil then name = name .. "_" .. k.quelle end
    return name
end
D.kritName = kritName

-- "nach 24 Monaten: 5 ha, Einnahmen 120.000"
local function zielZelle(e)
    local zelle = { key = "hw_bank_gr_liste_" .. #e.k, tostring(e.nach) }
    for _, k in ipairs(e.k) do
        local geld = D.KRITERIEN[k.id] ~= nil and D.KRITERIEN[k.id].geld
        zelle[#zelle + 1] = { key = "hw_bank_gr_s_" .. kritName(k), zahl(k, geld and euro(k.wert) or k.wert) }
    end
    return zelle
end

-- "60.000 bis 90.000 Strafe, je nach euren Einnahmen" bzw. der feste Betrag
function D.strafZelle(x)
    if x == nil then return "hw_bank_gr_f_keine" end
    if x.best == nil then return { key = "hw_bank_gr_f_strafe", { geld = x.betrag } } end
    return { key = "hw_bank_gr_f_spanne", { geld = x.betrag }, { geld = x.hoechstens } }
end

local function angebot(def, p)
    local betrag = euro(def.betrag)
    local zins = D.zinsVon(def)
    local zeilen = {
        { text = "hw_bank_gr_z_sofort", w = { geld = round(betrag * (def.sofort or 100) / 100) } },
        { text = "hw_bank_gr_z_zins", w = B.prozent(zins) .. " %" },
        { text = "hw_bank_gr_z_pause", w = { geld = B.finanz.zinsMonat(betrag, zins) } },
        { text = "hw_bank_gr_z_rate", w = { geld = Q.rate(betrag, zins, def.laufzeit) } },
    }
    for _, sp in ipairs(def.schwerpunkte or { "alle" }) do
        for _, e in ipairs(def.etappen[sp] or {}) do
            if e.id == "stichtag" then zeilen[#zeilen + 1] = { text = "hw_bank_gr_sp_" .. sp, w = zielZelle(e) } end
        end
    end
    local x = D.strafEintrag(def.etappen[(def.schwerpunkte or { "alle" })[1]])
    local strafe = D.strafZelle(x ~= nil and { betrag = euro(x.betrag), best = x.anteilBestesEinnahmenJahr, hoechstens = euro(x.hoechstens) } or nil)
    zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_sonst", w = strafe }
    local titel = { key = "hw_bank_gr_paket_" .. def.id, { geld = betrag } }
    local aktion = { name = "gr_waehlen", titel = "hw_bank_gr_btn", args = { paket = def.id }, confirm = true, recht = "TRANSFER_MONEY",
        aus = not D.freigegeben(def, p) and "hw_bank_gr_spaeter" or nil,
        folge = { key = "hw_bank_gr_folge_ziel", titel, def.frist, strafe } }
    if def.schwerpunkte ~= nil then
        local namen = {}
        for i, sp in ipairs(def.schwerpunkte) do namen[i] = "hw_bank_gr_sp_" .. sp end
        aktion.wahl = { { name = "schwerpunkt", titel = "hw_bank_gr_wahl_sp", werte = def.schwerpunkte, texte = namen } }
    end
    return { titel, { key = "hw_bank_gr_ziel_nach", def.frist }, "hw_bank_gr_text",
        eintrag = true, zeilen = zeilen, aktionen = { aktion } }
end

local function fortschritt(farmId, st, d)
    if d.stand == "frei" then return { { text = "hw_bank_gr_ende_frei" } } end
    local zeilen = {}
    for _, e in ipairs(d.et) do
        if e.frueh then
            if offen(e) and e.auszahlung > 0 then
                zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_teil2", w = { geld = round(d.betrag * e.auszahlung / 100) } }
            end
        elseif not offen(e) then
            zeilen[#zeilen + 1] = { text = "hw_bank_gr_ende_" .. e.s }
        else
            zeilen[#zeilen + 1] = { text = e.s == "nachfrist" and "hw_bank_gr_z_nachfrist" or "hw_bank_gr_z_noch",
                w = { key = "hw_bank_fin_monate", math.max(0, D.frist(e) - d.aktiv) } }
            for _, k in ipairs(e.k) do
                local soll = D.soll(d, k)
                local ist = D.messen(farmId, st, d, k, soll)
                zeilen[#zeilen + 1] = { text = "hw_bank_gr_k_" .. kritName(k), w = { key = "hw_bank_gr_von", zahl(k, ist), zahl(k, soll) } }
            end
        end
    end
    return zeilen
end

-- Abschnitt "Startpaket" im Reiter "Bank und Vertraege". Ohne Recht und ohne Paket: leer (erscheint nicht).
function D.zeilen(farmId)
    local st = B.farms[farmId]
    if st == nil or st.gruend == nil or B.manager() == nil then return {} end
    local d = darlehenVon(st)
    if d ~= nil then return fortschritt(farmId, st, d) end
    local p = B.akte.p()
    if D.hindernis(farmId, st, p) ~= nil then return {} end
    local rows = { { text = "hw_bank_gr_waehlbar", w = { key = "hw_bank_fin_monate", B.gruender.wahlRest(farmId, st, p) } } }
    for _, def in ipairs(B.PAKETE) do rows[#rows + 1] = angebot(def, p) end
    return rows
end
