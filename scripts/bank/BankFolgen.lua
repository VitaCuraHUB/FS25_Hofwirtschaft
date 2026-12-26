-- FS25_Hofwirtschaft - Bank: was am Ende eines Startpakets passiert - Geschenk, Strafe, Zins, Eintrag,
-- Rueckzahlplan -, der Ausstieg und der Schutz gegen das Wegschieben von Geld. Nur Server.
-- Vertraege in st.fz: gr = 1 Darlehen, gr = 2 Strafe, gr = 3 Rueckzahlplan (2 und 3 sind Plaene mit festen Raten).
-- Spieltests: Pruefbefehle 137 bis 175, 495 bis 622, 649 bis 659 und 701 bis 710 (Dedicated Server und Bild); mit echtem zweiten PC noch offen.

local B = HWBank
local Q = HWBankBonitaet
local D = B.darlehen

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

local function schliessen(farmId, st, f, grund)
    for i, g in ipairs(st.fz) do
        if g == f then return B.finanz.schliessen(farmId, st, i, grund, false) end
    end
end

local function zumRest(farmId, st, f, grund)
    B.verzug.kappen(f)
    if f.rest <= 0 then schliessen(farmId, st, f, grund) else D.neueRate(f) end
end

-- Raten der Folgen: dieselben Rechnungen fuer das Buchen und fuer die Vorwarnungen
local function strafRate(d, x)
    local hoehe, raten = D.strafHoehe(d, x), math.max(1, x.raten or 1)
    return math.ceil(hoehe / raten), hoehe, raten
end

-- feste Rate aus dem besten Jahr, damit Lagern oder Umleiten danach nichts mehr bringt
local function zusatzRate(d, x)
    local rate = round(math.max(0, (d.beste or 0) / 12 - (x.freibetrag or 0)) * (x.prozent or 0) / 100)
    return rate, math.max(1, x.monate or 1)
end

local function planRate(f, x, zins100)
    local teil = round((f.rest - (f.rueck or 0)) * x.anteil / 100)
    if teil <= 0 then return 0, 0, 0 end
    local monate = math.max(1, x.monate or 12)
    return Q.rate(teil, zins100 / 100, monate), teil, monate
end

-- Was ein Verfehlen am Stichtag an Raten im Monat verlangt (Strafe, Rueckzahlplan, Zusatzrate), nach heutigem Stand,
-- auf 100 gerundet. 0 = keine Raten.
function D.verfehltMonat(st, d, e)
    local f = D.vertrag(st, d.fz)
    local summe, zins100 = 0, f ~= nil and f.zins100 or 0
    for _, x in ipairs(e.verfehlt or {}) do
        if x.art == "strafe" then summe = summe + strafRate(d, x)
        elseif x.art == "zins" then zins100 = math.max(0, zins100 + round(x.plus * 100))
        elseif x.art == "rueckzahlplan" and f ~= nil then summe = summe + planRate(f, x, zins100)
        elseif x.art == "zusatzrate" then summe = summe + zusatzRate(d, x) end
    end
    return round(summe / 100) * 100
end

-- art -> fn(farmId, st, d, f (Darlehen, kann nil sein), x (Folge aus der Kopie))
D.FOLGEN = {
    schuldErlass = function(farmId, st, _, f, x)
        if f == nil then return end
        local weg = math.min(x.betrag, f.rest)
        f.rest = f.rest - weg
        HW.log(B.ID, string.format("Hof %d: Startpaket: die Bank streicht %d Schuld", farmId, weg))
        B.post.brief(farmId, st, { key = "hw_bank_gr_post_erlass", { geld = weg } })
        zumRest(farmId, st, f, "Rest erlassen")
    end,
    strafe = function(farmId, st, d, _, x)
        local rate, hoehe, raten = strafRate(d, x)
        if hoehe <= 0 then return end
        local s = D.neuerVertrag(st, 2, HW.menu.text("hw_bank_gr_strafe_name"), hoehe, 0, rate, raten, 0, "", "")
        s.plan, s.zinsOffen = 1, hoehe
        B.post.brief(farmId, st, { key = "hw_bank_gr_post_strafe", { geld = hoehe }, { geld = rate }, raten })
    end,
    zins = function(_, _, _, f, x)
        if f == nil then return end
        f.zins100 = math.max(0, f.zins100 + round(x.plus * 100))
        D.neueRate(f)
    end,
    zusatzrate = function(farmId, st, d, _, x)
        local rate, monate = zusatzRate(d, x)
        if rate <= 0 then return end
        local s = D.neuerVertrag(st, 2, HW.menu.text("hw_bank_gr_zusatz_name"), rate * monate, 0, rate, monate, 0, "", "")
        s.plan, s.zinsOffen = 1, rate * monate
        B.post.brief(farmId, st, { key = "hw_bank_gr_post_zusatz", { geld = rate }, monate })
    end,
    eintragBankakte = function(farmId, st) B.akte.paketEintrag(farmId, st, B.GRUENDER_REGELN.neuanfangAkte) end,
    -- ein Anteil der Restschuld wird in festen Raten zurueckverlangt
    rueckzahlplan = function(farmId, st, _, f, x)
        if f == nil then return end
        local rate, teil, monate = planRate(f, x, f.zins100)
        if teil <= 0 then return end
        local s = D.neuerVertrag(st, 3, HW.menu.text("hw_bank_gr_plan_name"), teil, f.zins100, rate, monate, 0, f.wer, f.werId)
        s.plan = 1
        f.rest = f.rest - teil
        B.post.brief(farmId, st, { key = "hw_bank_gr_post_plan", { geld = teil }, { geld = rate }, monate })
        zumRest(farmId, st, f, "ganz im Rueckzahlplan")
    end,
}

-- Stichtag entschieden: alle anderen Hoefe erfahren, ob das Versprechen gehalten wurde
function D.meldeAlle(farmId, gehalten)
    local name = nil
    pcall(function() name = g_farmManager:getFarmById(farmId).name end)
    local key = gehalten and "hw_bank_gr_an_alle_ja" or "hw_bank_gr_an_alle_nein"
    for _, id in ipairs(B.hofIds()) do
        if id ~= farmId then
            local zelle = { key = key, tostring(name or farmId) }
            B.post.brief(id, B.hof(id), zelle)
            HW.sammel(id, key, tostring(name or farmId))
        end
    end
end

-- ------------------------------------------------------------------ Ausstieg

-- Gebuehr, wenn das Darlehen jetzt ganz zurueckgezahlt wird (0 = Paket laeuft nicht mehr)
function D.gebuehr(d)
    if not D.laeuft(d) or d.vorzeitig == "verfehlt" then return 0 end
    local nach = nil
    for _, e in ipairs(d.et) do
        if e.id == "stichtag" then nach = e.nach end
    end
    if nach == nil then return 0 end
    if d.aktiv < nach / 2 then return d.gebuehrHalb or 0 end
    return d.gebuehrSpaet or D.strafHoehe(d, D.strafEintrag(d.et))
end

-- Vertrag weg = zurueckgezahlt: keine Etappen mehr, kein Geschenk, dafuer die Ausstiegsgebuehr
function D.pruefeAbgeloest(farmId, st)
    local d = D.von(st)
    if not D.laeuft(d) or D.vertrag(st, d.fz) ~= nil then return false end
    D.mutBrechen(farmId, st, d)
    if d.vorzeitig == "verfehlt" then
        d.stand = "fertig"
        for _, e in ipairs(d.et) do
            if D.offen(e) then
                if e.id == "stichtag" then D.verfehltStichtag(farmId, st, d, e, 100) else e.s = "verfehlt" end
            end
        end
        HW.log(B.ID, string.format("Hof %d: Startpaket vorzeitig zurueckgezahlt - zaehlt wie verfehlt", farmId))
        return true
    end
    local gebuehr = D.gebuehr(d)
    if gebuehr > 0 then HW.money.book(farmId, -gebuehr, "bank_fz_gebuehr") end
    d.stand = "frei"
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_abgeloest", { geld = gebuehr } })
    HW.log(B.ID, string.format("Hof %d: Startpaket zurueckgezahlt, Ausstiegsgebuehr %d", farmId, gebuehr))
    return true
end

-- ------------------------------------------------------------------ Schutz des Geldes

-- Paket, Strafe, Rueckzahlplan oder Insolvenz offen?
function D.offeneSache(st)
    local d = D.von(st)
    if d == nil then return false end
    if d.stand == "offen" or d.stand == "insolvent" then return true end
    for _, f in ipairs(st.fz or {}) do
        if (f.gr or 0) >= 2 and (f.rest or 0) > 0 then return true end
    end
    return false
end

-- Solange etwas offen ist, geht kein Geld an andere Hoefe
function D.darfUeberweisen(connection, betrag)
    local farmId = nil
    pcall(function()
        local userId = g_currentMission.userManager:getUserIdByConnection(connection)
        farmId = g_farmManager:getFarmByUserId(userId).farmId
    end)
    if farmId == nil then return true end
    local key = D.ueberweisSperre(farmId, B.farms[farmId], betrag)
    if key == nil then return true end
    HW.log(B.ID, string.format("Hof %d: Ueberweisung %s abgelehnt (%s)", farmId, tostring(betrag), key))
    HW.notifyTo(connection, farmId, "fenster", key)
    return false
end

-- Warum geht gerade kein Geld an andere Hoefe? Textschluessel oder nil. Geliehenes Geld soll nicht weitergereicht
-- werden, waehrend die Bank auf ihres wartet.
function D.ueberweisSperre(farmId, st, betrag)
    if D.offeneSache(st) then return "hw_bank_gr_ueberweisen" end
    if st ~= nil then
        if B.verzug.stufe(st) > 0 then return "hw_bankv_ueberweisen_mahnung" end
        if B.verzug.rueckSumme(st) > 0 then return "hw_bankv_ueberweisen_rueck" end
        for _, f in ipairs(st.fz or {}) do
            if (f.plan or 0) == 1 and (f.rest or 0) > 0 then return "hw_bankv_ueberweisen_plan" end
        end
        -- Bau-Darlehen noch nicht verbaut: sonst liefe die Zweckbindung ueber einen zweiten Hof ins Leere
        local p = B.akte.p()
        for _, kr in pairs(st.kredite or {}) do
            local bind = kr.bind
            if type(bind) == "table" and not bind.ende and B.hk.offen(bind) > (bind.soll or 0) * p.hkBindToleranz / 100
                and (bind.fremd or HW.month() < (bind.ab or 0) + p.hkBindMonate) then return "hw_bankv_ueberweisen_bau" end
        end
    end
    if B.verfuegbar(farmId) - math.max(0, tonumber(betrag) or 0) < 0 then return "hw_bankv_ueberweisen_minus" end
    return nil
end
