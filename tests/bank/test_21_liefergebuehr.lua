-- Zusammenfuehren: die Deckungspruefung der Bank kennt die Liefergebuehr der Mod FS25_storeDeliveries
local XML = "data/vehicles/test/traktor.xml"
loadFileFn(MOD_ROOT .. "tests/bank/kauf_attrappe.lua")
local conn, f1
local function setup(mitMod)
    reloadMod{}
    FS25_storeDeliveries = nil
    if mitMod then
        g_modIsLoaded.FS25_storeDeliveries = true
        FS25_storeDeliveries = { StoreDeliveries = { isLoaded = true, money = { delivery = { rate = 0.025, maxCharge = 5000 } } } }
    end
    Stub.start()
    HW.settings.setOn("B4", false)
    Bank.ohneEinfuehrung()
    g_storeManager.items[XML] = { xmlFilename = XML, price = 100000, name = "Testtraktor", species = "vehicle" }
    Bank.kunde(1, 40000, 3)
    Bank.ohneGebuehr()
    f1 = Bank.farm(1)
    conn = Stub.newConnection(1, false)
end
local function auskunft()
    local antwort
    HW.net.reply = function(_, _, name, daten) if name == "fz_auskunft" then antwort = daten end end
    HWBank.finanz.auskunft(1, { xml = XML, anzahlung = 20, monate = 48, cfg = {} }, conn)
    return antwort
end
local function antrag()
    return AktionMitKauf(1, "fz_antrag", { xml = XML, anzahlung = 20, monate = 48, cfg = {} }, conn)
end

-- Konto reicht fuer Anzahlung und Gebuehr, aber nicht fuer die 2500 Lieferung
setup(true)
f1.money = 21000
local a = auskunft()
T.eq(a.ampel, "rot", "Auskunft: nicht gedeckt")
T.eq(a.text.key, "hw_bank_fin_anzahlung", "Auskunft: Grund")
T.eq(a.text[1].geld, 22500, "Betrag samt Liefergebuehr")
antrag()
T.eq(#(HWBank.hof(1).fz or {}), 0, "Antrag abgelehnt")
T.eq(f1.money, 21000, "nichts gebucht")

setup(true)
f1.money = 22500
T.eq(auskunft().ampel, "gruen", "genau gedeckt: Zusage")

setup(false)
f1.money = 21000
T.eq(auskunft().ampel, "gruen", "ohne Liefer-Mod wie bisher")
FS25_storeDeliveries = nil
