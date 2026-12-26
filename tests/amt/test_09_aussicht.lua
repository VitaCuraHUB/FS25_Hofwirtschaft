-- Amt: Aussicht beim Bau-Zuschuss, Bestandsschutz, fester Zufall, Foerderhoehe
local RTG, conn, NOTES
local WURF

local function setup(o)
    reloadMod(o or {})
    Stub.start()
    Stub.amt.useLoop()
    Stub.amt.endIntro()
    Stub.amt.setMonth(39)
    Stub.amt.setLand(1, 1)
    Stub.amt.tier = 4
    HW.facts = { get = function(name, farmId) if name == "mahnstufe" then return Stub.amt.mahn[farmId] or 0 end end }
    RTG = g_currentMission.RedTape.GrantSystem
    NOTES = {}
    local origSammel = HW.sammel
    HW.sammel = function(farmId, key, ...)
        NOTES[#NOTES + 1] = { key = key, args = { ... } }
        return origSammel(farmId, key, ...)
    end
    conn = Stub.newConnection(1, false)
    g_farmManager:getFarmById(1).money = 144000
    g_storeManager.items["stall.xml"] = { name = "Grosser Schafstall", categoryName = "ANIMALPENS" }
    g_currentMission.husbandrySystem = { placeables = { {
        getOwnerFarmId = function() return 1 end, getNumOfAnimals = function() return 42 end } } }
    WURF = 0.999                                   -- Wurf verloren, falls gewuerfelt wird
    HWBankBonitaet = { zufall = function(_, _, _, _, salz) if salz == "bau" then return WURF end return 0.5 end }
end

local function apply(price)
    local ev = Stub.RT.RTGrantApplicationEvent.new(1, "stall.xml", price or 97000)
    ev:run(conn)
    return ev.grantId
end
local function status(id) return RTG.grants[id].status end
local function note(key)
    for _, n in ipairs(NOTES) do if n.key == key then return n end end
end
-- Antrag wie aus der alten Fassung: kein Merker
local function alt(id) HW.amt.S.grants[id].neu = nil end

local R

-- ------------------------------------------------------------------ Rechnung
setup()
R = HW.amt.rules
local basis = { thema = "tier", tiere = 42, ha = 1, alter = 1, konto = 143861, rahmen = 0, bausumme = 97000 }
local a = R.aussicht(basis)
T.eq(a.prozent, 81, "Schafstall: 30 + 30 + 1 + 20")
T.eq(a.wort, "sehrgut", "Wort"); T.eq(#a.sperre, 0, "Pflicht erfuellt")
basis.fruehere = 2
T.eq(R.aussicht(basis).prozent, 61, "zwei fruehere Zusagen: -20")
basis.fruehere = 5
T.eq(R.aussicht(basis).prozent, 61, "hoechstens -20")
T.eq(R.aussicht({ thema = "sonst", konto = 0, bausumme = 100, fruehere = 2 }).prozent, 20, "Grund 30 + 10 - 20")
T.eq(R.aussicht({ thema = "tier", tiere = 99, alter = 99, konto = 100, bausumme = 100, bankStufe = 4 }).prozent, 90, "Deckel 90")
T.eq(R.thema("SILOS"), "acker", "Silo"); T.eq(R.thema("productionPoints"), "verarbeitung", "Fabrik")
T.eq(R.thema("gibtsnicht"), "sonst", "unbekannt")
for _, rt in ipairs({ 0.2, 0.3, 0.375, 0.4, 0.6 }) do
    for _, z in ipairs({ 0, 0.5, 0.999 }) do
        local p = R.foerderProzent(rt, z, false)
        T.ok(p >= 0.25 and p <= 0.45, "Foerderhoehe im Rahmen")
        T.ok(R.foerderProzent(rt, z, true) >= rt, "Bestand: nie unter dem alten Satz")
    end
end

-- ------------------------------------------------------------------ Schafstall: Bestandsantrag, 1 ha
setup()
local id = apply()
T.eq(HW.amt.S.grants[id].neu, true, "neuer Antrag bekommt den Merker")
alt(id)
Stub.nextMonth(3)
T.eq(status(id), RTG.STATUS.APPROVED, "Bestandsantrag: Zusage ohne Wurf")
T.ok(RTG.grants[id].amount >= math.floor(97000 * 0.30), "nicht weniger als nach altem Recht (Stufe D)")
T.eq(#HW.amt.S.bauHist[1], 1, "Zusage gemerkt")

-- derselbe Antrag als neuer Antrag: Wurf entscheidet, keine Nachfrist
setup()
id = apply()
Stub.nextMonth(3)
T.eq(status(id), RTG.STATUS.REJECTED, "neu, Wurf verloren: abgelehnt")
local n = note("hw_amt_abgelehnt_aussicht")
T.ok(n ~= nil, "eigene Meldung"); T.eq(n.args[2], 80, "Aussicht gerundet")
local satz = HW.net.formatNotice("hw_amt_abgelehnt_aussicht", n.args)
T.ok(string.find(satz, "%s", 1, true) == nil, "ganzer Satz: " .. satz)
T.ok(HW.isRot("hw_amt_abgelehnt_aussicht"), "rot")

setup()
WURF = 0.5
id = apply()
Stub.nextMonth(3)
T.eq(status(id), RTG.STATUS.APPROVED, "neu, Wurf gewonnen (50 < 81): Zusage")

-- alte Regel (6 ha, 50 % Eigenanteil): gilt nur noch fuer Bestandsantraege
local function sechsHektarOhneThema()
    setup()
    Stub.amt.setLand(1, 6)
    g_farmManager:getFarmById(1).money = 49000          -- 50 % von 97.000 nach der Gebuehr
    g_storeManager.items["stall.xml"] = { name = "Wohnhaus", categoryName = "farmhouses" }
    g_currentMission.husbandrySystem = { placeables = {} }
    return apply()
end
id = sechsHektarOhneThema()
Stub.nextMonth(3)
T.eq(status(id), RTG.STATUS.REJECTED, "neuer Antrag, 6 ha, unpassendes Thema: nicht automatisch sicher")
id = sechsHektarOhneThema()
alt(id)
Stub.nextMonth(3)
T.eq(status(id), RTG.STATUS.APPROVED, "Bestandsantrag: alte Regel wie bisher")

-- Verwarnung bzw. Mahnung: Nachfrist, auch beim Bestandsantrag
setup()
Stub.amt.mahn[1] = 1
id = apply()
alt(id)
Stub.nextMonth(3)
T.eq(status(id), RTG.STATUS.PENDING, "noch offen")
T.ok((HW.amt.S.grants[id].nachfristBis or 0) > 0, "Nachfrist")

-- ------------------------------------------------------------------ Speichern und Laden: alt bleibt alt, neu bleibt neu
setup()
local ida = apply()
alt(ida)
local idn = apply()
HW.amt.S.bauHist[1] = { 30, 38 }
local h = createXMLFile("x", "amt.xml", "amt")
HW.amt.onSave(h, "amt")
HW.amt.S.reset()
HW.amt.onLoad(h, "amt", 1)
T.eq(HW.amt.S.grants[ida].neu, nil, "alter Antrag hat nach dem Laden keinen Merker")
T.eq(HW.amt.S.grants[idn].neu, true, "neuer Antrag behaelt ihn")
T.eq(#HW.amt.S.bauHist[1], 2, "fruehere Zusagen geladen")
T.eq(HW.amt.grants.fruehere(1, 39), 2, "beide innerhalb von 24 Monaten")
T.eq(HW.amt.grants.fruehere(1, 54), 1, "die aeltere zaehlt nicht mehr")

-- gleicher Antrag, gleiches Ergebnis (echter Zufall)
setup()
HWBankBonitaet = nil
local g = { id = "abc", farmId = 1, assessmentMonth = 42 }
T.eq(HW.amt.rules.foerderProzent(0.35, 0.5), 0.35, "Mitte = RedTapes Satz")
T.eq(HW.amt.grants.zufall(g, "bau"), HW.amt.grants.zufall(g, "bau"), "gleicher Antrag, gleicher Wurf")

-- ------------------------------------------------------------------ Seite
setup()
id = apply()
local keys, zeilen = {}, {}
for _, r in ipairs(HW.amt.grants.rows(1)) do
    keys[r[1].key] = r
    zeilen[#zeilen + 1] = HW.menu.cell(r[1]) .. " | " .. HW.menu.cell(r[2])
end
T.ok(keys.hw_amt_r_hebt ~= nil and keys.hw_amt_r_senkt ~= nil, "was hebt und senkt")
T.ok(keys.hw_amt_r_stand_sicherha == nil and keys.hw_amt_r_sicher == nil, "neuer Antrag: keine Feldflaechen-Zeile")
T.ok(keys.hw_amt_r_amt_kopf ~= nil and keys.hw_amt_r_thema_tier ~= nil and keys.hw_amt_r_hoehe ~= nil, "Block des Amts")
T.ok(keys.hw_amt_r_aussicht ~= nil and keys.hw_amt_r_teil_thema ~= nil, "Aussicht zum laufenden Antrag")
for _, z in ipairs(zeilen) do
    T.ok(string.find(z, "%s", 1, true) == nil and string.find(z, "hw_amt_", 1, true) == nil, "Zeile uebersetzt: " .. z)
end

-- ------------------------------------------------------------------ sicher ab 90 Punkten; Werte aus der echten Akte der Bank
local function mitAkte(alter, stufe)
    setup({ mit = "bank" })
    local st = HWBank.hof(1)
    st.bon = nil
    local b = HWBank.akte.von(1, st)                    -- echte Struktur aus BankAkte
    b.alter, b.stufe = alter, stufe
    return b
end
mitAkte(10, 1)
local inp = HW.amt.grants.gather(1, 97000)
local ai = HW.amt.grants.aussichtInp(1, inp, "tier", 39)
T.eq(ai.alter, 10, "bon.alter gelesen"); T.eq(ai.bankStufe, 1, "bon.stufe gelesen")
local a90 = HW.amt.rules.aussicht(ai)
T.ok(a90.sicher and a90.wort == "sicher" and a90.prozent == 90, "30 + 30 + 10 + 20 = 90: sicher")
id = apply()
Stub.nextMonth(3)
T.eq(status(id), RTG.STATUS.APPROVED, "ab 90 Punkten Zusage trotz verlorenem Wurf")
local r = HW.amt.rules
T.eq(r.aussicht({ thema = "tier", tiere = 30, alter = 9, konto = 100, bausumme = 100 }).sicher, false, "89 Punkte: nicht sicher")
T.eq(r.aussicht({ thema = "tier", tiere = 30, alter = 10, konto = 100, bausumme = 100, verwarnungen = 1 }).sicher, false, "Pflicht offen: nie sicher")
for stufe, punkte in pairs({ [1] = 0, [2] = 5, [3] = 10, [4] = 10 }) do
    mitAkte(1, stufe)
    local x = HW.amt.rules.aussicht(HW.amt.grants.aussichtInp(1, HW.amt.grants.gather(1, 97000), "tier", 39))
    T.eq(x.teile.bank, punkte, "Bankstufe " .. stufe .. " (solide = 2, gut = 3)")
end

-- ------------------------------------------------------------------ Mindestbausumme und wo man beantragt
setup()
Stub.RT.RTGrantSystem.MIN_PRICE_FOR_GRANT = 80000
local zeilen = HW.amt.grants.rows(1)
local nr = {}
for i, r in ipairs(zeilen) do nr[r[1].key] = i end
T.ok(nr.hw_amt_r_mindest ~= nil and nr.hw_amt_r_wo ~= nil and nr.hw_amt_r_mindest < nr.hw_amt_r_amt_kopf, "Mindestbausumme oben auf der Seite")
T.eq(zeilen[nr.hw_amt_r_mindest][2].geld, 80000, "Wert aus RedTape")

-- ------------------------------------------------------------------ Foerderhoehe neuer Antraege: ohne math.random
local function betrag()
    setup()
    g_currentMission.RedTape.GrantSystem.getGrantPercentageForTier = function() return 0.30 + math.random() * 0.05 end
    local id = apply()
    WURF = 0
    Stub.nextMonth(3)
    return RTG.grants[id].amount, id
end
local b1 = betrag()
math.random()
local b2 = betrag()
T.eq(b1, b2, "gleicher Stand, gleicher Betrag")
T.eq(b1, math.floor(97000 * 0.325), "Stufe D: Mitte der Spanne, Abweichung 0 bei z = 0,5")
