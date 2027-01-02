-- Bank 1.0: eigene Raten in Faelligkeiten/Ampel, Kaufkraft aus dem Dispo, alter Spielstand, neuer Hof,
-- ruhige Bankpost und Pruefung des Hofkredits (Q.pruefeHof)
local B, Q, mgr, st, f1
local function setup(o)
    reloadMod(o or {})
    Stub.start()
    B, Q, mgr, f1 = HWBank, HWBankBonitaet, Bank.mgr(), Bank.farm(1)
    Bank.ohneEinfuehrung()
    st = B.hof(1)
end
local function zeile(zeilen, key) return Bank.zeile(zeilen, key) end
local function faellig(key, monat)
    for _, z in ipairs(B.faellig(1)) do
        if z.text == key and (monat == nil or z.monat == monat) then return z end
    end
    return nil
end

-- ------------------------------------------------------------------ B-01: eigene Finanzierungen zaehlen mit
setup()
local jetzt = HW.month()
st.fz = { { id = 1, name = "Traktor", rest = 48000, zins100 = 600, rate = 1500, uid = "" } }
T.ok(faellig("hw_bank_due_fzrate_1", jetzt + 1) ~= nil, "Rate der Finanzierung steht in den Faelligkeiten")
T.eq(faellig("hw_bank_due_fzrate_1", jetzt + 1).betrag, -1500, "mit dem Betrag der Rate")
T.ok(faellig("hw_bank_due_fzrate_1", jetzt + 3) ~= nil, "drei Monate voraus")
Bank.setzeKonto(1, 4000)
T.ok(zeile(B.zeilenLiquiditaet(1), "hw_bank_row_ampel_rot") ~= nil, "4.000 reichen nicht fuer drei Raten: Ampel zeigt es")
T.eq(B.naechsteRaten(1), 1500, "naechste Raten fuer die Kaufkraft")
st.fz[1].pause = 1
T.eq(B.ratenPlan(1, st, 2)[1].fz, 240, "Tilgungspause: nur der Zins")
T.eq(B.ratenPlan(1, st, 2)[2].fz, 1500, "danach wieder die Rate")
st.fz[1].pause = 0
st.fz[1].rest = 1000
T.eq(B.ratenPlan(1, st, 3)[1].fz, 1005, "Schlussrate: nur noch Rest und Zins")
T.eq(B.ratenPlan(1, st, 3)[2].fz, 0, "danach nichts mehr")

-- ------------------------------------------------------------------ Kontostand und Dispo-Kaufkraft
setup()
local altGet = g_currentMission.getMoney
g_currentMission.getMoney = function() return 999999 end
f1.money = 4321
T.eq(B.kontostand(1), 4321, "Kontostand ist das echte Konto des Hofs")
g_currentMission.getMoney = altGet
Bank.setzeKonto(1, 0)
T.eq(B.dispoKaufkraft(1), 0, "ohne Dispo keine Kaufkraft")
st.dispo.bewilligt, st.dispo.rahmen = true, 30000
T.eq(B.dispoKaufkraft(1), 28000, "Rahmen minus Reserve")
Bank.kredit(1, 60000, 60, 0)
T.eq(B.dispoKaufkraft(1), 27000, "und minus die naechste Rate")
T.eq(HW.dispo.extra(1), 27000, "der Kern bekommt die Kaufkraft von der Bank")
st.mahn.stufe = 1
B.verzug.zahlen(1, st, nil)
st.sperre = true
T.eq(B.dispoKaufkraft(1), 0, "bei Sperre keine Kaufkraft")
st.sperre, st.mahn.stufe = false, 0
HW.settings.set("B3", "dispoEinkauf", 0)
T.eq(B.dispoKaufkraft(1), 0, "abschaltbar")
HW.settings.set("B3", "dispoEinkauf", 1)
local paket = B.encodeState(1)
setup({ server = false, dedicated = false })
B.applyState(1, paket)
T.eq(B.dispoKaufkraft(1), 27000, "der Spieler-PC bekommt dieselbe Zahl (Feld kauf)")

-- ------------------------------------------------------------------ Einstellungen und Buchungsarten
setup()
T.eq(B.cfg("B7", "verwertung"), 1, "Verwertung ist in 1.0 an")
for _, art in ipairs({ "bank_fz_auszahlung", "bank_hk_gebuehr" }) do
    T.ok(HW.money.book(1, -1, art) == -1, "Buchungsart vorhanden: " .. art)
end

-- ------------------------------------------------------------------ alter Spielstand: Kredite und Kundenalter
setup()
local jetztAlt = HW.month()
mgr.incomeTracker.history[1] = {}
for m = jetztAlt - 12, jetztAlt - 1 do mgr.incomeTracker.history[1][m + B.BC_INDEX_OFFSET] = 8000 end
Bank.kredit(1, 60000, 60, 0).restDuration = 40
B.farms[1] = nil
local frisch = B.hof(1)
B.altkredite(1)
local bon = B.akte.von(1, frisch)
local n = 0
for _, kr in pairs(frisch.kredite) do n = n + 1; T.eq(kr.raten, 20, "gezahlte Raten zaehlen mit") end
T.eq(n, 1, "der alte Kredit ist uebernommen")
T.ok(bon.alter >= 12, "die Bank kennt den Hof schon laenger (" .. tostring(bon.alter) .. " Monate)")
Stub.nextMonth(1)
T.eq(#frisch.bon.vertraege, 0, "und er zaehlt nicht als neuer Vertrag")

-- ------------------------------------------------------------------ neuer Hof und geloeschter Hof
setup()
B.farms[2] = nil
T.ok(B.encodeState(2) ~= nil and B.farms[2] ~= nil, "ein Hof ohne Zustand bekommt sofort einen (neuer Hof sieht seine Seiten)")
HW.onFarmDeleted(2)
T.eq(B.farms[2], nil, "geloeschter Hof: Bank-Zustand weg")

-- ------------------------------------------------------------------ ruhige Bankpost
setup()
st.fz = { { id = 1, name = "Traktor", rest = 48000, zins100 = 0, rate = 1000, uid = "", monate = 48, start = HW.month(), gezahlt = 0, verpasst = 0, offen = 0, rueck = 0, rueckZins = 0, plan = 0, pause = 0, preis = 60000, betrag = 48000, anzahlung = 12000 } }
st.post = {}
Bank.setzeKonto(1, 100000)
Stub.nextMonth(1)
local routine = 0
for _, p in ipairs(st.post or {}) do
    local key = type(p.text) == "table" and p.text.key or p.text
    if string.find(key, "hw_bank_post_monat", 1, true) == 1 then routine = routine + 1 end
end
T.eq(routine, 0, "alles bezahlt: kein Monatsbrief")
T.ok(st.einzug ~= nil and st.einzug.raten == 1 and st.einzug.summe == 1000, "die Raten stehen als Zeile bereit")
T.ok(zeile(B.zeilenKonto(1), "hw_bank_row_einzug") ~= nil, "Zeile auf Konto und Dispo")
do
    local r = zeile(B.zeilenKonto(1), "hw_bank_row_einzug")
    T.eq(r.w.key, "hw_bank_w_einzug_1", "eine Rate: Einzahl")
    T.eq(B.post.zelleAktuell({ key = "hw_bank_post_monat", "1", { geld = 5 } }).key, "hw_bank_post_monat_1", "alter Monatsbrief: Einzahl")
    local vorher = st.post
    st.post = { { monat = HW.month(), nr = 1, text = { key = "hw_bank_post_dispo", { geld = 5000 } } },
        { monat = HW.month(), nr = 2, text = { key = "hw_bank_post_gibt_es_nicht" } } }
    local z = B.post.zeilen(1)
    T.eq(#z, 1, "Briefe ohne Werte oder Text fehlen")
    T.eq(z[1].text, "hw_bank_post_leer", "dann steht: keine Post")
    st.post = vorher
end
st.post = {}
B.post.brief(1, st, { key = "hw_bank_vz_2", { geld = 100 } })
for _ = 1, 60 do B.post.brief(1, st, { key = "hw_bank_post_akte", "hw_bank_akte_serie" }) end
T.eq(#st.post, 40, "hoechstens 40 Briefe")
T.eq(st.post[1].text.key, "hw_bank_vz_2", "die Mahnung wird nicht von Routine verdraengt")
T.eq(B.post.betreff(st.post[1].text), "hw_bank_post_k_mahnung", "Betreff der Mahnung")
B.post.brief(1, st, { key = "hw_bank_antwort_dispo_ja" })
T.eq(st.post[#st.post].text.key, "hw_bank_post_akte", "die Dispo-Zusage kommt nur einmal (Brief mit den Zahlen)")

-- ------------------------------------------------------------------ Knoepfe sagen, warum sie nicht gehen
setup()
local konto = nil
for _, s in ipairs(HW.menu.sectionsFor and HW.menu.sectionsFor(1) or {}) do
    if s.key == "bank:konto" then konto = s end
end
if konto ~= nil then T.ok(konto.actions[2].aus ~= nil, "halbieren ohne Dispo ist gesperrt") end
st.dispo.antragMonat = HW.month()
Bank.setzeKonto(1, 100000)
HW.net.runAction("bank", "dispo_antrag", {}, 1, false, nil)
T.eq(st.antwort, "hw_bank_antwort_dispo_sperrfrist", "zweiter Antrag im selben Monat")
st.dispo.antragMonat, st.dispo.sperrBis = -1, HW.month() + 3
HW.net.runAction("bank", "dispo_antrag", {}, 1, false, nil)
T.eq(st.antwort, "hw_bank_antwort_dispo_gesperrt", "nach Rueckgabe: eigener Satz")

-- ------------------------------------------------------------------ keine Zahlen der Regeln auf den Seiten
setup()
Bank.kunde(1, 12000, 2)
for _, z in ipairs(B.akte.zeilen(1)) do
    for _, feld in ipairs({ "a", "w" }) do T.ok(type(z[feld]) ~= "number", "Einstufung zeigt keine Zahl: " .. z.text) end
end

-- ------------------------------------------------------------------ Verkaufswert beim kleinen Geschaeft, Deckel
setup()
local p = B.akte.p()
local function umsatzFuer(ue) return ue * 12 / 0.5 end      -- Jahresumsatz zu einem Monatsueberschuss bei 50 % Kosten
T.eq(Q.deckelMax(umsatzFuer(2 * p.sockel), 0.5, p), nil, "genug Einnahmen: kein Deckel")
T.eq(Q.deckelMax(0, 0.5, p), p.sockelKreditMax, "ohne Einnahmen: nur der Sockel")
T.ok(Q.deckelMax(0, 0.5, p) < Q.deckelMax(umsatzFuer(1.5 * p.sockel), 0.5, p), "der Deckel waechst mit den Einnahmen")

-- ------------------------------------------------------------------ Hofkredit (Q.pruefeHof)
local function hof(o)
    local a = { zweck = 1, betrag = 300000, monate = 180, stufe = 2, n = 55, sperre = false, mahnStufe = 0, basisZins = 3.5,
        anzahl = 0, hkRest = 0, H = 0, vertraege = {}, R = 0, dispo = 0, umsatz = 480000, q = 0.5, sicherFrei = 400000,
        z1 = 99, z2 = 0, betraege = { 25000, 50000, 100000, 250000, 400000, 500000, 750000, 1000000 }, jahre = { 3, 5, 10, 15, 20 } }
    for k, v in pairs(o or {}) do a[k] = v end
    return Q.pruefeHof(a, p)
end
local function hat(r, grund)
    for _, g in ipairs(r.gruende or {}) do if g == grund then return true end end
    return false
end
local r = hof()
T.eq(r.art, "zusage", "solide: 300.000 fuer Land ueber 15 Jahre")
T.eq(r.zins, 5.5, "Zins aus Basis, Einstufung und Zweck")
T.ok(r.rate > 2400 and r.rate < 2500, "Rate " .. tostring(r.rate))
T.ok(math.abs(r.A - 0.163) < 0.01, "Auslastung " .. tostring(r.A))
r = hof({ betrag = 1000000, monate = 240 })
T.ok(r.art ~= "zusage", "eine Million ohne Sicherheiten nicht glatt")
r = hof({ zweck = 2, betrag = 500000, monate = 120 })
T.eq(r.art, "zusage", "Maschinen ueber 10 Jahre"); T.eq(r.gedeckt ~= nil, true, "gedeckter Teil wird gemerkt")
T.ok(hof({ betrag = 5000 }).gruende[1] == "min", "Kleinstbetrag")
T.ok(hof({ betrag = 2000000 }).gruende[1] == "max", "zu gross fuer einen Vertrag")
T.ok(hof({ anzahl = 5 }).gruende[1] == "viele", "schon fuenf Hofkredite")
T.ok(hof({ stufe = 0, n = 10 }).gruende[1] == "kritisch", "kritisch: kein neuer Hofkredit")
T.ok(hof({ sperre = true }).gruende[1] == "sperre", "offene Zahlungen")
r = hof({ betrag = 1000000, monate = 240, umsatz = 100000, hkRest = 100000 })
T.ok(r.art ~= "zusage" and (r.art == "gegen" or hat(r, "umsatz") or hat(r, "gross") or hat(r, "sicherheit")), "weit ueber dem Jahresumsatz: nein oder Gegenangebot")
r = hof({ betrag = 100000, monate = 36, zweck = 1, umsatz = 36000, sicherFrei = 0 })
for _, g in ipairs(r.gruende or {}) do T.ok(Q.HK_GRUND[g] ~= nil, "jeder Grund hat einen Textschluessel: " .. g) end
for _, key in pairs(Q.HK_GRUND) do
    T.ok(g_i18n.texts["FS25_Hofwirtschaft"][key] ~= nil, "Text vorhanden: " .. key)
end

-- ------------------------------------------------------------------ Kreditrahmen fuer das Amt (HW.facts)
setup()
local st = B.hof(1)
Bank.kunde(1, 17777, 3)
B.akte.auffrischen(1)
local rahmen = HW.facts.get("hofkreditRahmen", 1)
T.ok(type(rahmen) == "number" and rahmen > 100000 and rahmen % 1000 == 0, "Rahmen ist ein Betrag, keine Monatsrate: " .. tostring(rahmen))
T.ok(rahmen > 20 * st.bon.hkLuft, "Betrag passt zur tragbaren Rate " .. tostring(st.bon.hkLuft))
st.mahn.stufe = 2
T.eq(HW.facts.get("hofkreditRahmen", 1), 0, "Kreditsperre: kein Rahmen")
st.mahn.stufe = 0
HW.settings.setOn("B9", false)
T.eq(HW.facts.get("hofkreditRahmen", 1), nil, "ohne B9 zaehlt BankCredits Rahmen")
HW.settings.setOn("B9", true)

-- ------------------------------------------------------------------ MP-05: zweiter Klick wirkt nicht doppelt
setup()
do
local st = HWBank.hof(1)
Bank.setzeKonto(1, 100000)
st.dispo.bewilligt, st.dispo.rahmen = true, 40000
st.festgeld = { { id = 1, betrag = 25000, rest = 6, laufzeit = 6, zins100 = 200 }, { id = 2, betrag = 25000, rest = 3, laufzeit = 3, zins100 = 150 } }
local gesehen = {}
for _, abschnitt in ipairs(HW.menu.collect(1)) do
    for _, a in ipairs(abschnitt.actions) do gesehen[a.name] = a.args end
end
T.eq(gesehen.dispo_halbieren and gesehen.dispo_halbieren.stand, 40000, "der Knopf kennt den gesehenen Rahmen")
T.eq(gesehen.festgeld_aufloesen and gesehen.festgeld_aufloesen.id, 2, "und das gemeinte Festgeld")
local conn = Stub.newConnection(1, false)
for _ = 1, 2 do HW.net.runAction("bank", "dispo_halbieren", { stand = gesehen.dispo_halbieren.stand }, 1, false, conn) end
T.eq(st.dispo.rahmen, 20000, "zwei Klicks halbieren nur einmal")
T.eq(st.antwort, "hw_bank_antwort_stand", "der zweite bekommt den Hinweis")
for _ = 1, 2 do HW.net.runAction("bank", "festgeld_aufloesen", { id = gesehen.festgeld_aufloesen.id }, 1, false, conn) end
T.eq(#st.festgeld, 1, "zwei Klicks loesen nur ein Festgeld auf")
end
