-- Finanzierungsfenster (Zeilen, Hauptaktion, Vorschlag der Bank), Verkaufs-Bestaetigung ohne Rueckruf (pk-05),
-- Fahrzeug-Dienste: Preis wie der Laden, Finanzierbarkeit, echte Hoefe, Zugfahrzeug, Verwertbarkeit
local P
-- Texte von kern-kauf (dist/final), bis die Bauleitung sie in l10n/parts uebernimmt
local function texte()
    local f = io.open(MOD_ROOT .. "dist/final/texte-kern-kauf.xml", "r")
    if f == nil then return end
    local block = string.match(f:read("*a"), '<texts lang="de">(.-)</texts>') or ""
    f:close()
    for name, text in string.gmatch(block, '<text name="([^"]+)" text="([^"]*)"') do
        g_i18n.texts.FS25_Hofwirtschaft[name] = (string.gsub(text, "&#10;", "\n"))
    end
end
local function el() return { setText = function(e, t) e.text = t end, setDisabled = function(e, d) e.disabled = d end, setVisible = function(e, v) e.visible = v end,
    setTextColor = function(e, r) e.rot = r end } end
local function setup(o)
    o = o or {}
    o.afterCore = function() P = Stub.probeModule(); HW.registerModule(P) end
    reloadMod(o)
    if HW.dispo == nil then loadFileFn(MOD_ROOT .. "scripts/core/HWDispo.lua") end
    texte()
    local orig = g_gui.loadGui        -- die Elemente des neuen Fensters
    g_gui.loadGui = function(self, path, name, frame)
        orig(self, path, name, frame)
        if name ~= "HWFinanzDialog" then return end
        for i = 1, 7 do frame["hwfL" .. i], frame["hwfW" .. i] = el(), el() end
        frame.hwfHint, frame.hwfAnswer, frame.hwfOk = el(), el(), el()
    end
    Stub.start()
end

local XML = "data/vehicles/test/traktor.xml"
local item = { xmlFilename = XML, price = 100000, name = "Testtraktor", species = "vehicle" }

-- ------------------------------------------------------------------ Fenster mit Vorab-Auskunft der Bank
setup({ server = false, dedicated = false })
g_storeManager.items[XML] = item
HW.shop.setProvider("probe", { aktion = "fz_antrag", auskunft = "fz_auskunft",
    stufen = function() return { anzahlungen = { 0, 10, 20, 30 }, laufzeiten = { 24, 36, 48, 60, 72 } } end })
local screen = ShopConfigScreen.new()
screen:setStoreItem(item)
Stub.toServer = {}
screen.hwFinanceButton.onClickCallback()
local dlg = HW.shop.dialog
T.eq(dlg.hwAnzIndex, 3, "Start mit 20 % Anzahlung (B-05)"); T.eq(dlg.hwLzIndex, 4, "Start mit 60 Monaten")
local frage = HW.codec.decode(Stub.toServer[#Stub.toServer].event.argText)
T.ok(frage.anzahlung == 20 and frage.monate == 60, "Vorab-Auskunft mit dieser Wahl")
for i, label in ipairs({ "Kaufpreis", "Anzahlung jetzt", "Die Bank zahlt", "Monatsrate", "Zins im Jahr", "Gebühr (sofort, einmalig)", "Gesamtkosten" }) do
    T.eq(dlg["hwfL" .. i].text, label, "Zeile " .. i)
end
T.eq(dlg.hwfOk.disabled, true, "ohne Antwort ist die Hauptaktion gesperrt")
T.eq(dlg.hwfAnswer.text, "Die Bank rechnet …", "Warten sichtbar")
dlg:onClickOk()
T.eq(#Stub.toServer, 1, "Klick ohne Antwort sendet nichts")
T.ok(string.find(dlg.hwfHint.text, "Farbe und Kennzeichen übernehmen wir aus deiner Auswahl", 1, true) ~= nil, "Hinweis zu Farbe und Kennzeichen")

local function antworte(a) a.nr = dlg.hwFrage; dlg:hwAuskunft(a) end
antworte({ ampel = "gelb", text = { key = "hw_core_fin_d_wartet" }, anzahlung = 20000, betrag = 80000, zins = 8.5, rate = 1641, gebuehr = 500,
    gesamt = 118960, gegenPct = 30, gegenMonate = 48 })
T.eq(dlg.hwfW1.text, "100000 EUR", "Preis"); T.eq(dlg.hwfW2.text, "20000 EUR", "Anzahlung"); T.eq(dlg.hwfW3.text, "80000 EUR", "Bank")
T.eq(dlg.hwfW4.text, "1641 EUR, 60 Monate", "Rate"); T.eq(dlg.hwfW5.text, "8,50 %", "Zins mit Dezimalkomma")
T.eq(dlg.hwfW6.text, "500 EUR", "Gebuehr"); T.eq(dlg.hwfW7.text, "118960 EUR (davon Aufpreis 18960 EUR)", "Gesamtkosten")
T.ok(string.find(dlg.hwfAnswer.text, "Antwort der Bank: ", 1, true) == 1, "Antwort der Bank")
T.eq(dlg.hwfOk.text, "Vorschlag übernehmen", "gelb: Vorschlag uebernehmen"); T.eq(dlg.hwfOk.disabled, false, "aktiv")
dlg:onClickOk()
frage = HW.codec.decode(Stub.toServer[#Stub.toServer].event.argText)
T.ok(frage.anzahlung == 30 and frage.monate == 48, "Vorschlag in die Auswahl uebernommen und neu gefragt")
T.eq(dlg.hwfAnz.state, 4, "Auswahlfeld Anzahlung zeigt ihn"); T.eq(dlg.hwfLz.state, 3, "Auswahlfeld Laufzeit zeigt ihn")
T.eq(dlg.closed, nil, "Fenster bleibt offen")
antworte({ ampel = "rot", text = { key = "hw_core_fin_nicht" } })
T.eq(dlg.hwfOk.text, "Nicht möglich", "Nein: keine Hauptaktion"); T.eq(dlg.hwfOk.disabled, true, "gesperrt"); T.eq(dlg.hwfW4.text, "-", "keine Zahlen ohne Angebot")
antworte({ ampel = "gelb", text = { key = "hw_core_fin_nicht" } })
T.eq(dlg.hwfOk.disabled, true, "gelb ohne uebernehmbaren Vorschlag: gesperrt")
T.eq(dlg.hwfHint.visible, false, "D3: bei Nein kein Hinweis zu Farbe und Kennzeichen")
antworte({ ampel = "gruen", text = { key = "hw_core_fin_nicht" }, anzahlung = 30000, betrag = 70000, zins = 8, rate = 1700, gebuehr = 0, gesamt = 111600 })
T.eq(dlg.hwfOk.text, "Finanzierung abschließen", "Zusage: abschliessen")
Stub.toServer = {}
dlg:onClickOk()
local antrag = HW.codec.decode(Stub.toServer[1].event.argText)
T.ok(antrag.anzahlung == 30 and antrag.monate == 48 and antrag.rate == 1700 and antrag.preis == 100000 and type(antrag.nr) == "number", "Antrag mit Nummer")
T.eq(dlg.closed, 1, "Fenster zu")
-- Hofwechsel bei offenem Fenster: es schliesst (MP-13)
dlg.hwOffen = true
g_currentMission.ownFarmId = 2
HW.vehicles.update(16)
T.eq(dlg.closed, 2, "Fenster beim Hofwechsel geschlossen")
g_currentMission.ownFarmId = 1

-- ------------------------------------------------------------------ Verkaufs-Bestaetigung ohne Rueckruf (pk-05)
HW.vehicles.setSellConfirm("probe", function() return { erlaubt = true, text = "Restsumme" } end)
local sc = g_client:getServerConnection()
local fz = Stub.vehicle(1, XML, 100000)
YesNoDialog.INSTANCE = { isOpen = true }
Stub.toServer = {}
sc:sendEvent(SellVehicleEvent.new(fz, 25000))
sc:sendEvent(SellVehicleEvent.new(fz, 25000))
local erstes = Stub.dialog
HW.vehicles.update(1000)
T.ok(HW.vehicles.confirmOpen and #HW.vehicles.confirmQueue == 1, "Fenster offen: warten, zweiter Verkauf in der Schlange")
YesNoDialog.INSTANCE.isOpen = false
Stub.sellAnswers = {}
HW.vehicles.update(300)
T.eq(#Stub.sellAnswers, 0, "kurz geschlossen: noch warten")
HW.vehicles.update(300)
T.eq(#Stub.sellAnswers, 1, "ohne Antwort geschlossen: der Verkauf wird abgesagt")
T.ok(Stub.dialog ~= erstes and #HW.vehicles.confirmQueue == 0, "und der naechste wird gefragt")
erstes.cb(true)
T.eq(#Stub.toServer, 0, "ein spaeter Rueckruf des alten Fensters verkauft nicht")
YesNoDialog.INSTANCE.isOpen = true
Stub.dialog.cb(true)
T.eq(#Stub.toServer, 1, "der zweite Verkauf geht nach Ja zum Server")
YesNoDialog.INSTANCE = nil

-- ------------------------------------------------------------------ Server: Preis, Finanzierbarkeit, echte Hoefe
setup()
g_storeManager.items[XML] = item
g_currentMission.economyManager = { getBuyPrice = function(_, it, cfg, sale) return (sale ~= nil and sale.price or it.price) + (cfg.extra or 0), 0 end }
T.eq(HW.vehicles.priceOf(XML, { extra = 2500 }, true), 102500, "neu: wie der Laden rechnet (getBuyPrice)")
T.eq(HW.vehicles.priceOf(XML, { extra = 10 }, true, { price = 61000 }), 61010, "Gebrauchtangebot mit Aufruestung")
g_currentMission.economyManager = nil
T.eq(HW.vehicles.priceOf(XML, {}, true, { price = 61000 }), 61000, "ohne Preisrechnung des Ladens: der Angebotspreis")
g_storeManager.items.hand = { xmlFilename = "hand", price = 5, species = "handTool" }
g_storeManager.items.versteckt = { xmlFilename = "versteckt", price = 5, species = "vehicle", showInStore = false }
T.eq(select(3, HW.vehicles.priceOf("hand", {}, true)), "artikel", "Handwerkzeug wird nicht finanziert (MP-11b)")
T.eq(select(3, HW.vehicles.priceOf("versteckt", {}, true)), "artikel", "nicht im Laden: nicht neu finanzierbar")
T.eq(HW.vehicles.priceOf("versteckt", {}, true, { price = 4 }), 4, "als Gebrauchtangebot schon")

T.ok(HW.vehicles.isRealFarm(1) and HW.vehicles.isRealFarm(2), "Hoefe 1 und 2 gibt es")
T.ok(not HW.vehicles.isRealFarm(0) and not HW.vehicles.isRealFarm(8) and not HW.vehicles.isRealFarm(15), "nicht: 0, fehlender Hof, ungueltig 15")
g_farmManager.farmIdToFarm[14] = Farm.new(14, 0)
T.ok(not HW.vehicles.isRealFarm(14), "Rundgang-Hof 14, auch wenn es ihn gibt (ab-01)")
local f2 = g_farmManager:getFarmById(2)
f2.players = {}
T.ok(not HW.vehicles.isRealFarm(2), "Server: ein Hof ohne ein einziges Mitglied zaehlt nicht")
f2.players = { { uniqueUserId = "u" } }
T.ok(HW.vehicles.isRealFarm(2), "mit Mitglied (auch offline) zaehlt er")
f2.players = nil

-- ------------------------------------------------------------------ Zugfahrzeug und Verwertbarkeit
AttacherJoints = { JOINTTYPE_IMPLEMENT = 1, JOINTTYPE_TRAILER = 2, JOINTTYPE_TRAILERLOW = 3, JOINTTYPE_SEMITRAILER = 4, JOINTTYPE_CUTTER = 5, JOINTTYPE_WHEELLOADER = 6 }
local function art(name, kat) g_storeManager.items[name] = { xmlFilename = name, price = 1, species = "vehicle", categoryName = kat } end
art("trak", "TRACTORSM"); art("lkw", "TRUCKS"); art("lader", "WHEELLOADERVEHICLES"); art("pkw", "CARS"); art("maeh", "HARVESTERS")
art("mod", "MODKATEGORIE"); art("haenger", "TRAILERS")
local function wagen(name, joint, extra)
    local x = Stub.vehicle(1, name, 1000)
    x.spec_motorized, x.spec_drivable = {}, {}
    if joint ~= nil then x.spec_attacherJoints = { attacherJoints = { { jointType = joint } } } end
    for k, v in pairs(extra or {}) do x[k] = v end
    return x
end
T.ok(HW.vehicles.istZugfahrzeug(wagen("trak", 1)), "Traktor"); T.ok(HW.vehicles.istZugfahrzeug(wagen("lkw", 4)), "Lkw")
T.ok(not HW.vehicles.istZugfahrzeug(wagen("lader", 6)), "Radlader ist kein Ersatz"); T.ok(not HW.vehicles.istZugfahrzeug(wagen("pkw", 2)), "Pkw/Quad nicht")
T.ok(not HW.vehicles.istZugfahrzeug(wagen("maeh", 5)), "Maehdrescher nicht")
T.ok(HW.vehicles.istZugfahrzeug(wagen("mod", 1)), "fremde Kategorie mit Dreipunkt zaehlt")
T.ok(not HW.vehicles.istZugfahrzeug(wagen("mod", 6)), "ohne Zugkupplung nicht")
local h = wagen("trak", 1); h.spec_motorized = nil
T.ok(not HW.vehicles.istZugfahrzeug(h), "ohne Motor nicht")
local t = wagen("haenger", nil, { propertyState = VehiclePropertyState.OWNED }); t.spec_motorized, t.spec_drivable = nil, nil
T.ok(HW.vehicles.verwertbar(t), "Anhaenger im Eigentum ist verwertbar")
T.ok(not HW.vehicles.verwertbar(wagen("trak", 1, { propertyState = VehiclePropertyState.LEASED })), "geleast nicht")
T.ok(not HW.vehicles.verwertbar(wagen("trak", 1, { propertyState = VehiclePropertyState.MISSION })), "Auftragsfahrzeug nicht")
T.ok(not HW.vehicles.verwertbar(wagen("trak", 1, { spec_pallet = {} })), "Palette nicht")
T.ok(not HW.vehicles.verwertbar(wagen("trak", 1, { spec_locomotive = {} })), "Zug nicht")
T.ok(not HW.vehicles.verwertbar(wagen("trak", 1, { getCanBeSold = function() return false end })), "unverkaeuflich nicht")
