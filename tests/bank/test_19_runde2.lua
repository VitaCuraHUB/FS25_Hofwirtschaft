local B, Q, A, V, P, F, mgr, f1, st, conn
local XML = "data/vehicles/test/traktor.xml"
loadFileFn(MOD_ROOT .. "tests/bank/kauf_attrappe.lua")
local function aktion(farmId, name, args, conn) return AktionMitKauf(farmId, name, args, conn) end
local function admin(fall) local _, text = HW.call("bank", "onAction", 1, "test", { fall }, true); return tostring(text) end
local function setup(umsatz, stufe)
    reloadMod{}
    Stub.start()
    B, Q, mgr, f1 = HWBank, HWBankBonitaet, Bank.mgr(), Bank.farm(1)
    A, V, P, F = B.akte, B.verzug, B.post, B.finanz
    HW.settings.setOn("B4", false)
    Bank.ohneEinfuehrung()
    g_storeManager.items[XML] = { xmlFilename = XML, price = 100000, name = "Testtraktor", species = "vehicle" }
    st = B.hof(1)
    Bank.kunde(1, umsatz or 40000, stufe or 3)
    Bank.ohneGebuehr()
    f1.money = 500000
    conn = Stub.newConnection(1, false)
end
local function finanziere(pct, monate)
    T.ok(aktion(1, "fz_antrag", { xml = XML, anzahlung = pct or 20, monate = monate or 48, cfg = {} }, conn), "Finanzierung laeuft")
    local f = st.fz[#st.fz]
    local v = HW.vehicles.find(1, f.uid)
    v.sellPrice = 80000
    return f, v
end
local function hat(key)
    for _, pk in ipairs(conn.sent) do if pk.className == "HWNoticeEvent" and pk.event.textKey == key then return true end end
    return false
end
local function gebucht(stat, betrag)
    local n = 0
    for _, b in ipairs(f1.booked) do if b.stat == stat and (betrag == nil or b.amount == betrag) then n = n + 1 end end
    return n
end
local function brief(key)
    for _, p in ipairs(st.post or {}) do if type(p.text) == "table" and p.text.key == key then return p end end
end

-- ------------------------------------------------------------------ A1: angehaengtes Geraet schuetzt nicht
local function geraet(zug, name)
    local g = Stub.vehicle(1, "data/vehicles/test/pflug.xml", 5000)
    zug.dran = zug.dran or {}
    table.insert(zug.dran, { object = g })
    g.zug = zug
    function zug:getAttachedImplements() return self.dran end
    function zug:detachImplementByObject(obj)
        for i, impl in ipairs(self.dran) do
            if impl.object == obj then table.remove(self.dran, i) obj.zug = nil end
        end
    end
    function g:getAttacherVehicle() return self.zug end
    return g
end
local function kuendigen() admin("verzug"); admin("mahn"); admin("mahn"); admin("mahn"); admin("mahn") end

setup()
local f, v = finanziere()
local g1, g2 = geraet(v), geraet(v)
kuendigen()
T.ok(v.deleted and f.uid == "", "A1: die Bank kuppelt ab und holt das Fahrzeug")
T.ok(not g1.deleted and not g2.deleted and g1.zug == nil and g2.zug == nil, "A1: die Geraete bleiben stehen")
T.eq(g1.ownerFarmId, 1, "A1: und gehoeren weiter dem Hof")

-- das finanzierte Fahrzeug haengt selbst an einem Zugfahrzeug
setup()
f, v = finanziere()
local zug = Stub.vehicle(1, "data/vehicles/test/zug.xml", 50000)
zug.dran = { { object = v } }
v.zug = zug
function zug:getAttachedImplements() return self.dran end
function zug:detachImplementByObject(obj) if obj == v then self.dran = {} v.zug = nil end end
function v:getAttacherVehicle() return self.zug end
local sitzt = true
function zug:getIsControlled() return sitzt end
kuendigen()
T.ok(not v.deleted and f.pfand == 1 and v.zug == zug, "A1: jemand sitzt im ziehenden Fahrzeug - die Bank wartet und kuppelt nicht ab")
sitzt = false
function zug:getIsAIActive() return true end
F.minute()
T.ok(not v.deleted, "A1: ein Helfer faehrt das Gespann - die Bank wartet")
function zug:getIsAIActive() return false end
F.minute()
T.ok(v.deleted and v.zug == nil and not zug.deleted, "A1: frei - abgekuppelt und abgeholt, das Zugfahrzeug bleibt")

-- jemand sitzt im angehaengten Geraet (selbstfahrendes Anbaugeraet)
setup()
f, v = finanziere()
g1 = geraet(v)
function g1:getIsControlled() return true end
kuendigen()
T.ok(not v.deleted, "A1: jemand sitzt irgendwo im Gespann - die Bank wartet")
T.ok(not aktion(1, "fz_rueckgabe", { id = f.id }, conn), "A1: auch keine Rueckgabe")

-- Verwertung wegen Kontoverzug
setup()
local frei = Stub.vehicle(1, "data/vehicles/test/haenger.xml", 40000)
HW.vehicles.verwertbar = function() return true end
HW.vehicles.istZugfahrzeug = function() return false end
g1 = geraet(frei)
g1.sellPrice = 0      -- das Geraet selbst ist hier kein Kandidat
f1.money = -50000
f1.booked = {}
T.ok(V.verwerten(1, st, 1000), "A1: Verwertung trotz angehaengtem Geraet")
T.ok(frei.deleted and not g1.deleted and g1.zug == nil, "A1: Geraet abgekuppelt und noch da")
-- ------------------------------------------------------------------ A5: eigene Geldart fuer den Erloes
T.eq(gebucht("hwBankVersteigerung"), 1, "A5: der Erloes laeuft als Versteigerung")
T.eq(gebucht("bankLoanPrincipal"), 0, "A5: nicht als Darlehenskapital")
T.eq(g_i18n:getText("finance_hwBankVersteigerung"), "Versteigerung durch die Bank", "A5: Name auf der Finanzseite")
T.ok(HW.money.ownStats.hwBankVersteigerung.tax == "neutral" and HW.money.ownStats.hwBankVersteigerung.bonitaet == false, "A5: keine Betriebseinnahme")
-- Ueberschuss nach der Abholung
setup()
f, v = finanziere(50, 48)
v.sellPrice = 200000
f1.booked = {}
kuendigen()
T.ok(v.deleted and gebucht("hwBankVersteigerung") == 1, "A5: auch der Ueberschuss nach der Abholung")

-- ------------------------------------------------------------------ A6: grosse Sondertilgung, ein Brief
setup()
st.bon.hk[9], st.bon.hk[10] = 350000, 50000
local function marken()
    local n = 0
    for _, p in ipairs(st.post or {}) do if type(p.text) == "table" and p.text.key == "hw_bank_post_hk" then n = n + 1 end end
    return n
end
P.monat(1, st, mgr, 10, { stufe = st.bon.stufe, saetze = st.bon.saetze }, {})
T.eq(marken(), 1, "A6: drei uebersprungene Marken, ein Brief")
T.ok(st.marken["hk:300000"] and st.marken["hk:200000"] and st.marken["hk:100000"], "A6: alle gelten als gemeldet")
st.bon.hk[10], st.bon.hk[11] = 350000, 150000
P.monat(1, st, mgr, 11, { stufe = st.bon.stufe, saetze = st.bon.saetze }, {})
T.eq(marken(), 1, "A6: nach Aufstocken kommt dieselbe Marke nicht noch einmal")

-- ------------------------------------------------------------------ B5: Jahresgespraech mit Strichen, Akte gross
local texte = g_i18n.texts["FS25_Hofwirtschaft"]
for _, k in ipairs({ "hw_bank_post_jahr_gut", "hw_bank_post_jahr_schlecht" }) do
    T.ok(string.find(texte[k], "\n\226\128\147 %s\n", 1, true) ~= nil and string.sub(texte[k], -6) == "\226\128\147 %s", "B5: jede Zeile mit Strich " .. k)
end
T.ok(string.sub(texte.hw_bank_post_jahr_nichts, 1, 2) == "Im", "B5: kein doppelter Strich")
for key, text in pairs(texte) do
    if string.sub(key, 1, 13) == "hw_bank_akte_" then
        T.ok(not string.find(text, "^%l"), "B5: Akte-Eintrag beginnt gross: " .. key)
    end
end

-- ------------------------------------------------------------------ B4: Betraege als Geld, nicht als Text mit Zeichen dahinter
for _, k in ipairs({ "festgeld_verlaengert", "festgeld_frei", "warn_grenze", "dispo_weniger", "steuer_vorwarnung" }) do
    T.ok(not string.find(texte["hw_bank_msg_" .. k], "\226\130\172", 1, true), "B4: kein Waehrungszeichen im Text " .. k)
end

-- ------------------------------------------------------------------ B6: Spielraum ausgeschoepft wird erklaert
local function grundZeile()
    for _, r in ipairs(B.hk.zeilen(1)) do
        if r[1] == "hw_bankv_hk_neu" then
            for _, z in ipairs(r.zeilen) do if z.text == "hw_bankv_hk_zu_grund" then return true end end
        end
    end
    return false
end
st.bon.hkStatus = "zu"
T.ok(grundZeile(), "B6: warum und was hilft")
st.bon.hkStatus = "frei"
T.ok(not grundZeile(), "B6: sonst keine Zeile")

-- A7: auch die Bank rundet Betraege mit Preisniveau glatt
reloadMod{}
Stub.start()
HW._index = 1.024
HW.settings.set("B7", "mahnGebuehr", 1200)
T.eq(HWBank.euroCfg("B7", "mahnGebuehr"), 1250, "1.228,80 wird 1.250")
