-- Bank: Befunde der Pruefung nach 1.0.0 (Nummern wie in der Pruefung) und die Ablehnung beim zu kleinen Festgeld.
local B, Q, A, V, F, K, mgr, f1, st, conn
local XML = "data/vehicles/test/traktor.xml"
loadFileFn(MOD_ROOT .. "tests/bank/kauf_attrappe.lua")
local function aktion(name, args) return AktionMitKauf(1, name, args, conn) end
local function setup(festgeld)
    reloadMod{}
    Stub.start()
    B, Q, mgr, f1 = HWBank, HWBankBonitaet, Bank.mgr(), Bank.farm(1)
    A, V, F, K = B.akte, B.verzug, B.finanz, B.hk
    HW.settings.setOn("B4", festgeld == true)
    Bank.ohneEinfuehrung()
    g_storeManager.items[XML] = { xmlFilename = XML, price = 100000, name = "Testtraktor", species = "vehicle" }
    st = B.hof(1)
    Bank.kunde(1, 40000, 3)
    Bank.ohneGebuehr()
    f1.money = 500000
    f1.booked = {}
    conn = Stub.newConnection(1, false)
end
local function finanziere(pct, monate)
    T.ok(aktion("fz_antrag", { xml = XML, anzahlung = pct or 20, monate = monate or 48, cfg = {} }), "Finanzierung laeuft")
    f1.booked = {}
    return st.fz[#st.fz]
end
local function meldung(key)
    for i = #conn.sent, 1, -1 do
        local pk = conn.sent[i]
        if pk.className == "HWNoticeEvent" and pk.event.textKey == key then return HW.codec.decode(pk.event.argText) or {} end
    end
    return nil
end
local function brief(key)
    for _, p in ipairs(st.post or {}) do if type(p.text) == "table" and p.text.key == key then return p end end
end
local function summe(stat)
    local s = 0
    for _, b in ipairs(f1.booked) do if b.stat == stat then s = s + b.amount end end
    return s
end
local function abschnitt(key)
    for _, s in ipairs(HW.menu.collect(1)) do if s.key == key then return s end end
end
local function knopf(sec, name)
    for _, a in ipairs(sec.actions) do if a.name == name then return a end end
end

-- ------------------------------------------------------------------ 4: "Dispo halbieren" kuendigt nicht
setup()
st.dispo.bewilligt, st.dispo.rahmen = true, 18000
T.eq(knopf(abschnitt("bank:konto"), "dispo_halbieren").aus, "hw_bank_aus_dispo_klein", "4: Knopf grau mit Grund")
T.eq(knopf(abschnitt("bank:konto"), "dispo_kuendigen").aus, nil, "4: Zurueckgeben bleibt moeglich")
aktion("dispo_halbieren")
T.ok(st.dispo.bewilligt and st.dispo.rahmen == 18000, "4: der Dispo bleibt, wie er ist")
T.eq(st.antwort, "hw_bank_antwort_dispo_klein", "4: Antwort"); T.eq(st.dispo.sperrBis, 0, "4: keine Antragssperre")
st.dispo.rahmen = 20000
aktion("dispo_halbieren")
T.ok(st.dispo.bewilligt and st.dispo.rahmen == 10000, "4: ab 20.000 wird halbiert")

-- ------------------------------------------------------------------ 5: Festgeld bleibt, wenn es nicht reicht
setup()
st.festgeld = { { id = 1, betrag = 25000, laufzeit = 12, start = 0, ende = 99, satz100 = 100 } }
f1.money = -9000
T.ok(not V.ausFestgeld(1, st, 43000), "5: reicht nicht")
T.ok(#st.festgeld == 1 and f1.money == -9000, "5: nichts aufgeloest")
T.ok(V.ausFestgeld(1, st, 20000), "5: reicht mit Festgeld")
T.eq(#st.festgeld, 0, "5: dann wird aufgeloest")

-- ------------------------------------------------------------------ 6: keine Schlussrate von ein paar Euro
setup()
T.eq(F.plan(227585, 10.89, F.rate(227585, 10.89, 36)), 36, "6: 36 Monate bleiben 36")
local f = finanziere()
f.zins100, f.rest = 0, f.rate + 5
Stub.nextMonth(1)
T.eq(#st.fz, 0, "6: der Einzug nimmt den kleinen Rest gleich mit")

-- ------------------------------------------------------------------ 7: Verzugszins bleibt Zins
setup()
f = finanziere()
f.rest, f.rueck, f.rueckZins = f.rest + 300, 2000, 300
T.ok(V.gespraech(1, st, f.id, "strecken", conn), "7: gestreckt")
T.eq(f.zinsOffen, 300, "7: der Zins ist gemerkt")
local rest = f.rest
f1.booked = {}
F.sonder(1, f.id, 100, conn)
T.eq(summe("bankLoanInterest"), -100, "7: zuerst als Zins gebucht"); T.eq(summe("bankLoanPrincipal"), 0, "7: noch keine Tilgung")
F.abloesen(1, f.id, conn)
T.eq(summe("bankLoanInterest"), -300, "7: zusammen der ganze Zins"); T.eq(summe("bankLoanPrincipal"), -(rest - 300), "7: der Rest ist Tilgung")
-- der naechste Einzug
setup()
f = finanziere()
f.zinsOffen, f.zins100 = 50, 0
Stub.nextMonth(1)
T.eq(summe("bankLoanInterest"), -50, "7: auch die Monatsrate holt ihn nach"); T.eq(summe("bankLoanPrincipal"), -(f.rate - 50), "7: Rest Tilgung")
-- gespeichert und geladen
setup()
f = finanziere()
f.zinsOffen, f.weg = 123, 1
local xml = {}
local altInt, altGet, altHas = setXMLInt, getXMLInt, hasXMLProperty
setXMLInt = function(x, k, v) x[k] = v end
getXMLInt = function(x, k) return x[k] end
hasXMLProperty = function(x, k) return x[k .. "#id"] ~= nil end
local altS, altG = setXMLString, getXMLString
setXMLString = function(x, k, v) x[k] = v end
getXMLString = function(x, k) return x[k] end
F.save(xml, "k", st)
local neu = {}
F.load(xml, "k", neu)
T.ok(neu.fz[1].zinsOffen == 123 and neu.fz[1].weg == 1, "7/9: neue Felder im Spielstand")
xml["k.finanzierung(0)#zinsOffen"], xml["k.finanzierung(0)#weg"] = nil, nil
F.load(xml, "k", neu)
T.ok(neu.fz[1].zinsOffen == 0 and neu.fz[1].weg == 0, "7/9: aelterer Spielstand")
setXMLInt, getXMLInt, hasXMLProperty, setXMLString, getXMLString = altInt, altGet, altHas, altS, altG
-- Rueckgabe: der Erloes deckt den offenen Zins
setup()
f = finanziere()
f.zinsOffen = 400
HW.vehicles.find(1, f.uid).sellPrice = 80000
local konto = f1.money
T.ok(V.rueckgabe(1, st, f.id, conn), "7: Rueckgabe")
T.eq(summe("bankLoanInterest"), -400, "7: vom Erloes gedeckter Zins ist gebucht")
T.eq(f1.money, konto, "7: das Konto aendert sich dadurch nicht (Restschuld bleibt)")

-- ------------------------------------------------------------------ 8: Festgeldzins auf den Euro
T.eq(HWBankRegeln.festgeldZins(100000, 115 / 100, 6), 575, "8: 575 statt 574")

-- ------------------------------------------------------------------ 9: Fahrzeug weg - der Hof erfaehrt es
setup()
f = finanziere()
Stub.vehicle(1, "data/vehicles/test/anderes.xml", 1000)
HW.vehicles.find(1, f.uid):delete()
for _ = 1, 3 do F.minute() end
T.eq(f.uid, "", "9: Bindung geloest")
T.ok(brief("hw_bank_fin_fz_weg") ~= nil, "9: Bankbrief"); T.ok(meldung("hw_bankv_s_fz_weg") ~= nil, "9: Hinweis")
local gefunden = false
for _, z in ipairs(F.zeilen(1)[1].zeilen) do if z[1] == "hw_bank_fin_z_fz_weg" then gefunden = true end end
T.ok(gefunden, "9: Zeile im Menue")

-- ------------------------------------------------------------------ 12: angenommen wird nur das gezeigte Angebot
setup()
local function angebot(betrag, monate)
    st.hkAngebot = { zweck = 1, betrag = betrag, monate = monate, zins100 = 500, rate = 500, gebuehr = 0, monat = HW.month() }
end
angebot(25000, 60)
local gesehen
for _, r in ipairs(K.zeilen(1)) do
    for _, a in ipairs(r.aktionen or {}) do if a.name == "hk_annehmen" then gesehen = a.args end end
end
T.ok(gesehen ~= nil and gesehen.betrag == 25000, "12: der Knopf schickt das Angebot mit")
angebot(250000, 120)
T.ok(not aktion("hk_annehmen", gesehen), "12: anderes Angebot wird nicht angenommen")
T.ok(meldung("hw_bank_antwort_stand") ~= nil and st.hkAngebot ~= nil, "12: mit Grund, Angebot bleibt")
T.ok(not aktion("hk_verwerfen", gesehen), "12: auch nicht verworfen")
T.eq(st.hkAngebot.betrag, 250000, "12: noch da")
T.ok(aktion("hk_verwerfen", { zweck = 1, betrag = 250000, monate = 120, zins100 = 500, rate = 500 }), "12: das gezeigte schon")

-- ------------------------------------------------------------------ 15: Vorschuss ist nicht des Hofs Geld
setup(true)
HW.vehicles.vorschuss.liste[1] = { farmId = 1, betrag = 80000, art = "bank_fz_auszahlung", rest = 45000 }
f1.money = 110000
aktion("festgeld_neu", { betrag = 90000, laufzeit = 12 })
T.eq(#st.festgeld, 0, "15: kein Festgeld aus dem Vorschuss"); T.eq(st.antwort, "hw_bank_antwort_fg_wartet", "15: Grund")
aktion("festgeld_neu", { betrag = 25000, laufzeit = 12 })
T.eq(#st.festgeld, 1, "15: eigenes Geld geht")
st.fz = { { id = 1, rest = 50000, rate = 1000, zins100 = 500, uid = "", name = "x" } }
F.sonder(1, 1, 10000, conn)
T.eq(st.fz[1].rest, 50000, "15: auch keine Sondertilgung"); T.ok(meldung("hw_bank_fin_wartet") ~= nil, "15: Grund")
st.fz[1].rueck = 10000
T.ok(not V.zahlen(1, st, 1, conn), "15: auch kein Rueckstand")

-- ------------------------------------------------------------------ 16: Hofkredit-Knoepfe nur fuer den Hofleiter
setup()
angebot(25000, 60)
HW.menu.client[1] = { sections = HW.menu.collect(1), monat = HW.month() }
local function gruende()
    local n, frei = 0, 0
    for _, e in ipairs(HW.menu.entries(1, "bank", false)) do
        for _, a in ipairs(e.actions) do
            if string.sub(a.action.name or "", 1, 3) == "hk_" then
                if a.ausKey == "hw_bankv_hk_nur_leiter" then n = n + 1 else frei = frei + 1 end
            end
        end
    end
    return n, frei
end
local altServer, farm = HW.isServer, g_farmManager:getFarmById(1)
HW.isServer = function() return false end
farm.isUserFarmManager = function() return false end
local n, frei = gruende()
T.eq(n, 3, "16: Antrag, Annehmen, Verwerfen grau mit Grund")
farm.isUserFarmManager = function() return true end
n, frei = gruende()
T.ok(n == 0 and frei == 3, "16: der Hofleiter darf")
HW.isServer, farm.isUserFarmManager = altServer, nil

-- ------------------------------------------------------------------ 18 und 21: Betraege nennen, nichts Unbezahlbares vorschlagen
setup()
Bank.kunde(1, 1000000, 4)
HW.settings.set("B6", "bon_gebuehrMin", 100)
local function auskunft(pct, monate)
    conn.sent = {}
    F.auskunft(1, { xml = XML, anzahlung = pct, monate = monate, cfg = {} }, conn)
    return meldung("fz_auskunft")
end
f1.money = 1550
local a = auskunft(20, 48)
T.eq(a.text.key, "hw_bank_fin_anzahlung", "21: Text")
T.ok(a.text[1].geld == a.anzahlung + a.gebuehr and a.text[2].geld == 1550, "21: noetig und vorhanden")
a = auskunft(0, 48)
T.eq(a.ampel, "gruen", "21: ohne Gebuehr und ohne Anzahlung reicht es")
HW.settings.set("B6", "bon_gebuehrMin", 2000)
a = auskunft(0, 48)
T.eq(a.text.key, "hw_bank_fin_anzahlung_ohne", "21: weniger Anzahlung geht nicht mehr")
HW.settings.set("B6", "bon_gebuehrMin", 0)
f1.money = 1550
T.ok(not aktion("fz_antrag", { xml = XML, anzahlung = 20, monate = 48, cfg = {} }), "21: Antrag abgelehnt")
local args = meldung("hw_bank_fin_anzahlung")
T.ok(args ~= nil and args[2].geld == 1550, "21: auch die Ablehnung nennt die Betraege")
local altE = F.entscheide
F.entscheide = function()
    return { art = "gegen", pct = 30, monate = 48, anzahlung = 30000, betrag = 70000, zins = 5, rate = 1600, gebuehr = 100,
        wahl = { pct = 20, monate = 60, anzahlung = 20000, betrag = 80000, zins = 5, rate = 1500, gebuehr = 100 } }
end
f1.money = 25000
a = auskunft(20, 60)
T.eq(a.ampel, "rot", "18: nicht bezahlbarer Vorschlag ist kein Gelb"); T.eq(a.gegenPct, nil, "18: kein Knopf zum Uebernehmen")
T.ok(a.text.key == "hw_bank_fin_anzahlung_gegen" and a.text[3].geld == 30100, "18: nennt, was noetig ist")
f1.money = 40000
a = auskunft(20, 60)
T.ok(a.ampel == "gelb" and a.gegenPct == 30, "18: bezahlbar bleibt es ein Vorschlag")
F.entscheide = altE

-- ------------------------------------------------------------------ 23: Zins in der Auswahl, Ertrag in der Rueckfrage
setup(true)
local k = knopf(abschnitt("bank:festgeld"), "festgeld_neu")
local lz = k.wahl[2]
T.eq(lz.texte[3].key, "hw_bank_wahl_laufzeit_zins", "23: Laufzeit mit Zins")
T.ok(string.find(HW.menu.choiceTexts(lz)[3], "2,50 %", 1, true) ~= nil, "23: " .. HW.menu.choiceTexts(lz)[3])
local ein = { titel = "Festgeld anlegen", action = { modul = "bank", name = "festgeld_neu", wahl = k.wahl, folge = k.folge } }
local frage = HW.menu.confirmText(ein, { 1, 3 })
local ertrag = HW.menu.geld(HWBankRegeln.festgeldZins(25000, 2.5, 12))
T.ok(string.find(frage, ertrag, 1, true) ~= nil, "23: Rueckfrage nennt den Ertrag: " .. frage)

-- ------------------------------------------------------------------ 26: Dispo-Ablehnung ohne falschen Rat
local text = g_i18n.texts["FS25_Hofwirtschaft"].hw_bank_antwort_dispo_historie
T.ok(string.find(text, "besser kennen", 1, true) ~= nil and string.find(text, "Zahlen Sie", 1, true) == nil, "26: Text")
T.ok(string.find(text, "%d", 1) == nil, "26: keine Zahl")

-- ------------------------------------------------------------------ Festgeld: Mindestbetrag mit Preisniveau
setup(true)
HW.index = function() return 1.06 end
local min = B.euroCfg("B4", "festgeldMin")
T.eq(min, 26500, "Mindestbetrag steigt")
k = knopf(abschnitt("bank:festgeld"), "festgeld_neu")
T.ok(k.wahl[1].werte[1] == min and k.wahl[1].werte[2] == 50000, "Auswahl nur mit Betraegen, die angenommen werden")
for _, betrag in ipairs(k.wahl[1].werte) do T.ok(betrag >= min, "angenommen: " .. betrag) end
aktion("festgeld_neu", { betrag = 25000, laufzeit = 12 })
args = meldung("hw_bank_antwort_fg_min")
T.ok(args ~= nil and args[1] ~= nil and args[1].geld == min, "die Ablehnung nennt den Betrag")
local z = Bank.zeile(B.zeilenFestgeld(1), "hw_bank_row_antwort")
T.ok(z ~= nil, "die Antwort steht auf der Festgeld-Seite")
T.eq(Bank.zeile(B.zeilenKonto(1), "hw_bank_row_antwort"), nil, "und nicht beim Konto")
T.ok(type(z.a) == "table" and z.a[1].geld == min, "auch auf der Seite")
