-- Finanzierungsfenster: der Knopf "Als Wunschmaschine merken" (Anbieter liefert provider.wunsch). Sichtbar bei Gelb und
-- Rot, bei Gruen nicht; bei Rot ersetzt er den toten Knopf "Nicht moeglich".
local P
local XML = "data/vehicles/test/traktor.xml"
local item = { xmlFilename = XML, price = 100000, name = "Testtraktor", species = "vehicle" }
local gemerkt = nil

reloadMod({ server = false, dedicated = false, afterCore = function() P = Stub.probeModule(); HW.registerModule(P) end })
local orig = g_gui.loadGui
g_gui.loadGui = function(self, path, name, frame)
    orig(self, path, name, frame)
    if name ~= "HWFinanzDialog" then return end
    local function el()
        return { setText = function(e, t) e.text = t end, setDisabled = function(e, d) e.disabled = d end,
            setVisible = function(e, v) e.visible = v end, setInputAction = function(e, a) e.action = a end }
    end
    for i = 1, 9 do frame["hwfL" .. i], frame["hwfW" .. i] = el(), el() end
    for _, id in ipairs({ "hwfHint", "hwfAnswer", "hwfOk", "hwfBack", "hwfSepOk", "hwfWunsch", "hwfSepWunsch" }) do frame[id] = el() end
    frame.hwfBack.parent = { invalidateLayout = function() end }
    frame:onLoad()
end
Stub.start()
g_storeManager.items[XML] = item

local def = { aktion = "fz_antrag", auskunft = "fz_auskunft",
    stufen = function() return { anzahlungen = { 0, 20 }, laufzeiten = { 24, 48 } } end }
T.ok(HW.shop.setProvider("probe", def), "Anbieter angemeldet")
def.wunsch = { aktion = "wunsch_setzen", ist = function(farmId, xml) return gemerkt == xml end }

-- reine Anzeige-Logik
local ctx = { provider = def, farmId = 1, xml = XML, preis = 100000 }
local function a(ampel) return { ampel = ampel, rate = 1500 } end
T.eq(HW.shop.wunschKnopf(ctx, a("gruen")), nil, "Gruen: kein Knopf")
T.eq(HW.shop.wunschKnopf(ctx, nil), nil, "Antwort fehlt noch: kein Knopf")
T.eq(HW.shop.wunschKnopf(ctx, { ampel = "rot" }), nil, "ohne gerechnetes Angebot (z. B. Kaufsperre): kein Knopf")
T.eq(HW.shop.wunschKnopf(ctx, a("gelb")).text, "Als Wunschmaschine merken", "Gelb: Knopf")
T.ok(HW.shop.wunschKnopf(ctx, a("rot")).aktiv, "Rot: Knopf, aktiv")
gemerkt = XML
local wk = HW.shop.wunschKnopf(ctx, a("rot"))
T.ok(wk.text == "Ist eure Wunschmaschine" and not wk.aktiv, "schon der Wunsch")
gemerkt = nil
ctx.sale = { id = 1 }
T.eq(HW.shop.wunschKnopf(ctx, a("rot")), nil, "gebraucht: kein Wunsch")
ctx.sale = nil

-- im Fenster
local screen = ShopConfigScreen.new()
screen.configurations = { motor = 2 }
screen:setStoreItem(item)
Stub.toServer = {}
screen.hwFinanceButton.onClickCallback()
local dlg = HW.shop.dialog
T.eq(dlg.hwfWunsch.action, "MENU_EXTRA_1", "eigene Taste fuer Tastatur und Controller")
T.eq(dlg.hwfWunsch.visible, false, "vor der Antwort der Bank kein Knopf")
local function antwort(ampel)
    dlg:hwAuskunft({ nr = dlg.hwFrage, ampel = ampel, text = "x", anzahlung = 0, betrag = 100000, zins = 5, rate = 1500, gebuehr = 0, gesamt = 1 })
end
antwort("gruen")
T.ok(dlg.hwfWunsch.visible == false and dlg.hwfOk.visible == true, "Gruen: nur abschliessen")
antwort("rot")
T.ok(dlg.hwfWunsch.visible == true and dlg.hwfOk.visible == false and dlg.hwfSepOk.visible == false, "Rot: Wunsch statt 'Nicht moeglich'")
T.ok(dlg.hwfWunsch.disabled == false, "aktiv")
dlg:hwAuskunft({ nr = dlg.hwFrage, ampel = "gelb", text = "x", anzahlung = 0, betrag = 100000, zins = 5, rate = 1500, gebuehr = 0, gesamt = 1, gegenPct = 20 })
T.ok(dlg.hwfWunsch.visible == true and dlg.hwfOk.visible == true, "Gelb: Vorschlag und Wunsch")
Stub.toServer = {}
dlg:onClickWunsch()
T.eq(#Stub.toServer, 1, "Klick schickt genau eine Aktion")
local sent = HW.codec.decode(Stub.toServer[1].event.argText)
T.ok(sent.xml == XML and sent.preis == 100000 and sent.cfg.motor == 2, "mit Fahrzeug, Preis und Ausstattung")
T.ok((dlg.closed or 0) >= 1, "Fenster schliesst")
gemerkt = XML
screen.hwFinanceButton.onClickCallback()
antwort("rot")
T.ok(dlg.hwfWunsch.visible == true and dlg.hwfWunsch.disabled == true, "schon gemerkt: Knopf grau")
Stub.toServer = {}
dlg:onClickWunsch()
T.eq(#Stub.toServer, 0, "und schickt nichts")
