-- Bank 1.2.0, Nachbesserung N1: Zutrauen mit Schulden-Deckeln, freiwillige Tilgung auf die Bindung, scharfe
-- Zweckbindung, Deckel-Stufe fuer beide Wege, Stufen verdienen, Wunsch-Rat, Texte mit Betrag.
loadFileFn(MOD_ROOT .. "tests/bank/kauf_attrappe.lua")
local B, F, Q, K, A, mgr, f1, st, conn
local PREISE = { 15000, 30000, 50000, 75000, 100000, 150000, 200000, 250000, 300000, 400000, 500000, 750000, 1000000 }
local function xml(p) return "data/vehicles/test/n" .. p .. ".xml" end

local function setup(umsatzMonat, stufe, konto)
    reloadMod({})
    -- BankCredits Vorfaelligkeitsgebuehr kommt aus den Bank-Einstellungen (wie im Spiel)
    local LS = Stub.BC.LoanService
    local alt = LS.earlyRepayment
    function LS:earlyRepayment(loan, amount)
        Stub.bcPenalty = g_currentMission.bankSettings.earlyRepaymentPenalty
        return alt(self, loan, amount)
    end
    g_currentMission.bankSettings = { earlyRepaymentPenalty = 3.0 }
    for _, p in ipairs(PREISE) do g_storeManager.items[xml(p)] = { xmlFilename = xml(p), price = p, name = "M" .. p, species = "vehicle" } end
    Stub.start()
    B, F, Q, mgr, f1 = HWBank, HWBank.finanz, HWBankBonitaet, Bank.mgr(), Bank.farm(1)
    K, A = B.hk, B.akte
    HW.settings.setOn("B4", false)
    Bank.ohneEinfuehrung()
    st = B.hof(1)
    Bank.kunde(1, umsatzMonat, stufe)
    Bank.ohneGebuehr()
    F.liste(1)
    f1.money = konto or 500000
    conn = Stub.newConnection(1, false)
end
local function aktion(name, args) return AktionMitKauf(1, name, args or {}, conn) end
local function rechne() return (A.rechne(1, st, mgr, HW.month(), false)) end
local function brief(key)
    for _, p in ipairs(st.post or {}) do if type(p.text) == "table" and p.text.key == key then return p end end
    return nil
end
local function offene()
    local liste = {}
    for _, loan in pairs(B.kredite(1, mgr.repository)) do
        if not loan.paidOff then liste[#liste + 1] = loan end
    end
    return liste
end
local function nimm(zweck, betrag, jahre)
    if not aktion("hk_antrag", { zweck = zweck, betrag = betrag, jahre = jahre }) then return false end
    if st.hkAngebot == nil or st.hkAngebot.betrag ~= betrag then return false end
    return aktion("hk_annehmen")
end
local function buche(betrag, statistik) f1:changeBalance(betrag, { statistic = statistik }) end
-- n Monate mit Einnahmen, das Konto steht am Monatswechsel auf "konto"
local function monate(n, einnahme, konto)
    for _ = 1, n do
        if einnahme > 0 then Bank.einnahme(1, einnahme) end
        if konto ~= nil then f1.money = konto end
        Stub.nextMonth(1)
    end
end
local function frage(preis, pct, lz)
    return (F.entscheide(1, st, { xml = xml(preis), preis = preis, wert = preis * 0.85, gebraucht = false }, pct, lz))
end
local function laengste(stufe)
    local m = F.LAUFZEITEN[1]
    for _, x in ipairs(F.LAUFZEITEN) do if x <= Q.laufzeitMax(stufe, false, A.p()) then m = x end end
    return m
end
local function vertrag(rest, rate)
    st.fz = st.fz or {}
    st.fz[#st.fz + 1] = { id = #st.fz + 1, name = "alt", rest = rest, rate = rate, zins100 = 500, uid = "", monate = 60,
        start = HW.month(), gezahlt = 0, verpasst = 0, offen = 0, rueck = 0, rueckZins = 0, plan = 0, pause = 0,
        preis = rest, betrag = rest, anzahlung = 0 }
end

-- ------------------------------------------------------------------ rechnen-1: was genannt wird, wird auch zugesagt
local faelle, genannt, gedeckelt, eins = 0, 0, 0, 0
for stufe = 1, 3 do
    for _, umsatz in ipairs({ 100000, 200000, 300000, 500000 }) do
        local ohne = nil
        for _, rest in ipairs({ 0, 40000, 120000 }) do
            setup(math.floor(umsatz / 12), stufe)
            if rest > 0 then vertrag(rest, math.floor(rest / 50)) end
            local b = rechne()
            local z = b.zutrauen
            local wo = string.format("Stufe %d, Umsatz %d, Restschuld %d: ", stufe, umsatz, rest)
            faelle = faelle + 1
            if rest == 0 then ohne = z end
            if z > 0 then
                genannt = genannt + 1
                local r = frage(z, math.max(30, A.p().anzMin[b.stufe + 1]), laengste(b.stufe))
                T.ok(r.art == "zusage" and not r.ausweg, wo .. "Zutrauen " .. z .. " wird zugesagt (" .. r.art .. " " .. table.concat(r.gruende, ",") .. ")")
                if rest > 0 and z < ohne then gedeckelt = gedeckelt + 1 end
            elseif z == A.ZUTRAUEN.eins then
                eins = eins + 1
                T.ok(rest > 0, wo .. "'erst das laufende' nur mit laufender Maschine")
            end
        end
    end
end
T.ok(faelle == 36 and genannt >= 18, "genug Faelle mit Preis: " .. genannt)
T.ok(gedeckelt > 0, "laufende Raten senken das Zutrauen: " .. gedeckelt)
-- Fruehphase: die eine Maschine laeuft schon - die Zeile fehlt nicht, sie sagt, was zuerst kommt
setup(800, 2)
vertrag(20000, 500)
local b = rechne()
T.eq(b.zutrauen, A.ZUTRAUEN.eins, "erst das laufende Geraet")
local zeilen = B.zeilenEinstufung(1)
T.ok(Bank.zeile(zeilen, "hw_bank_row_zutrauen_eins") ~= nil, "Zeile dazu")
T.ok(Bank.zeile(zeilen, "hw_bank_row_zutrauen") == nil, "und kein Preis")
T.ok(string.find(g_i18n:getText("hw_bank_row_zutrauen_eins", HW.modName), "laufendes Ger", 1, true) ~= nil, "Text vorhanden")
-- ohne Preis kommt kein Brief zur Sprosse; der zuletzt genannte Stand bleibt
b.zutrauenAlt, b.sprossen = 100000, {}
local gerufen = 0
B.post.sprosse = function() gerufen = gerufen + 1 end
A.rechne(1, st, mgr, HW.month(), true)
T.eq(gerufen, 0, "kein Brief"); T.eq(st.bon.zutrauenAlt, 100000, "Stand bleibt")

-- ------------------------------------------------------------------ rechnen-2: selbst zurueckgezahlt zaehlt
setup(37500, 3, 100000)
T.ok(nimm(1, 200000, 10), "Darlehen")
local loan = offene()[1]
local kr = st.kredite[loan.id]
buche(-100000, "constructionCost")
T.ok(aktion("hk_sonder", { id = loan.id, betrag = 100000 }), "den Rest selbst zurueck")
T.eq(K.offen(kr.bind), 0, "nichts mehr offen")
local rest = loan.restAmount
monate(8, 37500)
T.eq(kr.bind.zurueck, 100000, "nicht ein zweites Mal geholt")
T.ok(brief("hw_bankv_hk_bind_zurueck") == nil and brief("hw_bankv_hk_bind_anders") == nil, "kein Brief")
T.ok(rest - loan.restAmount < 20000, "nur die Raten")
T.eq(#st.bon.eintraege, 0, "kein Eintrag")

-- ------------------------------------------------------------------ Zweckbindung scharf: Maschinen bar gekauft
setup(37500, 3, 200000)
T.ok(nimm(1, 600000, 20), "600.000 fuer Bauen und Land")
loan = offene()[1]; kr = st.kredite[loan.id]
monate(5, 37500, 0)
T.ok(frage(30000, 30, 48).gruende[1] ~= "zweckfremd", "in der Frist noch frei")
monate(1, 37500, 0)
T.ok(kr.bind.fremd, "Frist vorbei, Geld offen")
local fremd = math.floor(loan.restAmount + 0.5)
T.eq(K.zweckfremd(1, st), fremd, "alles offen, was noch Darlehen ist")
T.ok(fremd > 570000, "fast die ganze Summe: " .. fremd)
local l = A.lage(1, st, mgr, HW.month())
T.eq(l.maschSchulden, fremd, "zaehlt wie Maschinen auf Raten")
local r = frage(30000, 50, 48)
T.ok(r.art == "nein" and r.gruende[1] == "zweckfremd" and r.zweckfremd == fremd, "keine Maschine auf Raten")
local zelle = F.antwortText(r)
T.ok(zelle.key == "hw_bankv_hk_g_zweckfremd" and zelle[1].geld == fremd, "eigener Grund mit Betrag")
T.ok(not aktion("fz_antrag", { xml = xml(30000), anzahlung = 50, monate = 48 }), "auch der Antrag nicht")
T.eq(Bank.grund(conn), "hw_bankv_hk_g_zweckfremd", "mit diesem Grund")
T.eq(#(st.fz or {}), 0, "kein Vertrag")
local x = K.entscheide(1, st, 3, 25000, 36)
T.ok(x.art == "nein" and x.gruende[1] == "zweckfremd", "kein neues Darlehen, kein Aufstocken")
local stand, info = B.wunsch.lage(1, st, { xml = xml(30000), preis = 30000, wert = 25500, gebraucht = false })
T.ok(stand ~= "geht" and info.grund == "zweckfremd", "Wunsch: nicht machbar")
b = rechne()
T.eq(b.zutrauen, A.ZUTRAUEN.zweckfremd, "kein Preis"); T.eq(b.hkStatus, "zu", "kein Spielraum")
T.ok(Bank.zeile(B.zeilenEinstufung(1), "hw_bank_row_zutrauen_zweckfremd") ~= nil, "Zeile dazu")
T.eq(B.post.punkt(1, st), "zweck", "was weiterbringt: verbauen oder zurueckzahlen")
-- jeden Monat wird geholt, was da ist; die naechsten Raten bleiben stehen
local rate = loan.monthlyPayment
local vorher = loan.restAmount
monate(1, 0, 100000)
T.ok(vorher - loan.restAmount > 90000, "geholt: " .. (vorher - loan.restAmount))
T.ok(f1.money >= math.floor(rate) and f1.money < rate + 2000, "die naechste Rate bleibt: " .. f1.money)
T.ok(brief("hw_bankv_hk_bind_zurueck") ~= nil, "Brief dazu")
vorher = loan.restAmount
monate(1, 0, 50000)
T.ok(vorher - loan.restAmount > 40000, "auch im Monat darauf")
T.eq(HW.codec.decode(HW.codec.encode(kr.bind)).fremd, true, "wird mit gespeichert")
-- nachtraeglich verbaut: sofort erledigt, am Monatswechsel vermerkt
f1.money = 1000000
buche(-K.offen(kr.bind), "constructionCost")
T.eq(K.zweckfremd(1, st), 0, "sofort frei")
T.ok(frage(30000, 50, 48).gruende[1] ~= "zweckfremd", "Maschine wieder moeglich")
monate(1, 37500)
T.ok(not kr.bind.fremd and brief("hw_bankv_hk_bind_erledigt") ~= nil, "erledigt")
T.ok(st.bon.eintraege[1].t ~= nil, "der Eintrag beginnt zu verblassen")
-- ein kleiner Rest (innerhalb der Toleranz) bleibt stehen
T.eq(kr.bind.verkaufBis ~= nil, true, "Verkaeufe zaehlen noch eine Weile")
-- gleich wieder verkauft: zaehlt dagegen, der Eintrag ist wieder offen
buche(300000, "soldBuildings")
f1.money = 0
monate(1, 0, 0)
T.ok(kr.bind.fremd and K.zweckfremd(1, st) > 0, "wieder offen")
T.ok(#st.bon.eintraege == 1 and st.bon.eintraege[1].t == nil, "derselbe Eintrag, wieder offen")
-- ganz zurueckgezahlt: alles erledigt
f1.money = 1000000
T.ok(aktion("hk_abloesen", { id = loan.id }), "abgeloest")
T.eq(K.zweckfremd(1, st), 0, "nichts mehr offen")
monate(14, 37500)
T.eq(#st.bon.eintraege, 0, "verblasst")

-- ------------------------------------------------------------------ rechnen-3, rechnen-4: Deckel-Stufe
local function minus()
    for m = HW.month() - 8, HW.month() - 1 do st.bon.konto[m] = 1 end
end
setup(20000, 3)
T.eq(K.entscheide(1, st, 1, 300000, 180).art, "zusage", "gut ohne Minus: 300.000 Darlehen")
minus()
b = rechne()
T.ok(b.schwach and b.stufe == 3, "gut mit Dauerminus: schwach, Stufe noch gut")
T.eq(A.deckelStufe(b), 2, "fuer die Deckel eine tiefer")
T.ok(K.entscheide(1, st, 1, 300000, 180).art ~= "zusage", "das gilt auch beim Darlehen")
local platz = {}
for _, punkte in ipairs({ 1, 2 }) do
    setup(20000, 2)
    if punkte == 2 then st.bon.beendet = { { betrag = 80000, raten = 24 } } st.bon.serie = 20 end
    minus()
    b = rechne()
    platz[punkte] = A.deckelStufe(b)
end
T.eq(platz[1], 1, "solide mit Minus"); T.eq(platz[2], 1, "der Hof mit mehr Punkten wird nicht milder behandelt")

-- ------------------------------------------------------------------ Stufen verdienen
setup(20000, 3)
local p = A.p()
T.eq(p.minSolide, 60000, "solide ab 60.000"); T.eq(p.minGut, 150000, "gut ab 150.000")
T.eq(Q.noteRoh(90, 30, 1, p, { umsatz = 500000, kostenLang = true }), 1, "zwei Jahre Kosten ueber Einnahmen: vorsichtig")
-- ueber den echten Monatslauf: 24 Monate, dann langsam herunter
setup(30000, 2)
st.bon.stufe = 3
local bei = {}
for m = 1, 48 do
    Bank.einnahme(1, 30000)
    buche(-36000, "purchaseSeeds")
    f1.money = 3000000
    Stub.nextMonth(1)
    bei[m] = { stufe = st.bon.stufe, lang = st.bon.kostenLang }
end
local erster = nil
for m = 1, 48 do if erster == nil and bei[m].lang >= 24 then erster = m end end
T.ok(erster ~= nil and erster >= 22 and erster <= 27, "Zaehler erreicht 24 Monate nach zwei Jahren: " .. tostring(erster))
T.ok(bei[(erster or 24)].stufe >= 2, "nicht sofort herunter")
T.eq(bei[48].stufe, 1, "danach vorsichtig")
T.eq(HW.codec.decode(HW.codec.encode(st.bon)).kostenLang, st.bon.kostenLang, "Zaehler wird gespeichert")
-- ein Hof ohne jede Einnahme: die Alterspunkte wachsen nicht weiter
setup(0, 1)
local alter0 = st.bon.alter
monate(36, 0)
T.ok(st.bon.alter >= alter0 + 36, "Kunde bleibt er")
T.ok(st.bon.alter - st.bon.ruht <= 13, "Punkte nur bis zum ersten Jahr: " .. (st.bon.alter - st.bon.ruht))
local _, voll = Q.punkte({ alter = 39 }, p)
local _, still = Q.punkte({ alter = 39, alterPunkte = 12 }, p)
T.ok(still.alter < voll.alter and still.alter == 12 * p.alterPlus, "Alterspunkte aus den zaehlenden Monaten")
local ruht = st.bon.ruht
monate(3, 5000)
T.ok(st.bon.ruht <= ruht + 1, "mit Einnahmen zaehlt es weiter")

-- ------------------------------------------------------------------ Gegenangebote nie zufaellig verschwiegen
T.eq(p.gegenBasis, 100, "die Bank nennt ihr Gegenangebot immer")

-- ------------------------------------------------------------------ Grund 'schulden' mit Betrag
setup(20000, 3)
vertrag(150000, 500)
r = frage(200000, 30, 60)
T.ok(r.art == "nein" and r.gruende[1] == "schulden", "zu viel auf Raten: " .. r.art .. " " .. table.concat(r.gruende, ","))
local freiSoll = math.floor((Q.maschinenDeckel(240000, 3, p, st.bon.n) - 150000) / 1000) * 1000      -- waechst nach dem Aufstieg hinein
T.ok(freiSoll > 10000 and freiSoll <= 42000, "Platz unter dem Deckel: " .. freiSoll)
T.eq(r.frei, freiSoll, "noch frei: Deckel - 150.000")
local function teil(z) if z.key == "hw_bank_bon_zwei" then return z[1] end return z end
zelle = teil(F.antwortText(r))
T.ok(zelle.key == "hw_bank_bon_g_schulden" and zelle[1].geld == freiSoll, "Text mit Betrag")
local satz = HW.net.formatNotice(zelle.key, { zelle[1] })
T.ok(string.find(satz, "So viel auf Raten", 1, true) ~= nil and string.find(satz, "%s", 1, true) == nil, satz)
local passt = frage(freiSoll, 20, 60)
for _, g in ipairs(passt.gruende) do T.ok(g ~= "schulden", "was genannt wird, passt unter den Deckel") end
st.fz = {}
vertrag(200000, 500)
r = frage(100000, 30, 60)
T.eq(teil(F.antwortText(r)).key, "hw_bank_bon_g_schulden_null", "nichts mehr frei: eigener Satz")
-- beim Darlehen ebenso
x = K.entscheide(1, st, 1, 300000, 180)
T.ok(x.art ~= "zusage", "Darlehen zu gross")
x.art, x.gruende, x.frei = "nein", { "schulden" }, 136000
for _, key in ipairs({ "hw_bankv_hk_g_schulden", "hw_bankv_hk_g_schulden_null", "hw_bank_bon_g_schulden_null" }) do
    T.ok(g_i18n.texts["FS25_Hofwirtschaft"][key] ~= nil, "Text " .. key)
end
st.fz = {}
vertrag(300000, 5000)
T.ok(aktion("hk_antrag", { zweck = 1, betrag = 100000, jahre = 10 }) == false, "Darlehen abgelehnt")
local k_, args = Bank.letzte(conn)
local text = HW.net.formatNotice(k_, args)
T.ok(string.find(text, "Mehr Schulden", 1, true) ~= nil and string.find(text, "zurzeit", 1, true) ~= nil
    and string.find(text, "%s", 1, true) == nil, text)

-- ------------------------------------------------------------------ Wunsch: der passende Rat
setup(20000, 2)
local function rat(grund)
    st.wunsch = { xml = xml(150000), name = "M", preis = 150000, stand = "weit", grund = grund }
    return Bank.zeile(B.wunsch.zeilen(1), "hw_bank_wunsch_hilft").a
end
T.eq(rat("schulden"), "hw_bank_wunsch_mittel_gross", "Schulden-Deckel: mehr einnehmen oder anzahlen")
T.eq(rat("kritisch"), "hw_bank_wunsch_mittel_zeit", "kritisch: Zeit")
T.eq(rat("gruenderjahr"), "hw_bank_wunsch_mittel_gruenderjahr", "Gruenderjahr")
T.eq(rat("zweckfremd"), "hw_bank_mittel_zweck", "Bau-Darlehen")
B.gruender.nurEins = function() return true end
local s2, i2 = B.wunsch.lage(1, st, { xml = xml(30000), preis = 30000, wert = 25500, gebraucht = false })
T.ok(s2 == "anfang" and i2.grund == "gruenderjahr", "nur Darlehen oder Maschine")
T.eq(rechne().zutrauen, A.ZUTRAUEN.gruenderjahr, "und kein Preis in der Einstufung")

-- ------------------------------------------------------------------ Statuszeile ohne Vertrag, Anrede
setup(20000, 2)
st.mahn.stufe = 4
f1.money = -80000
zeilen = B.zeilenLiquiditaet(1)
T.ok(Bank.zeile(zeilen, "hw_bank_row_stufe_4") ~= nil, "Kontokuendigung: kurze Zeile")
T.ok(Bank.zeile(zeilen, "hw_bank_row_gekuendigt") == nil, "kein 'Vertrag, Restbetrag 0'")
T.ok(string.find(g_i18n:getText("hw_bank_row_stufe_4", HW.modName), "Vertrag", 1, true) == nil, "Text ohne Vertrag")
vertrag(30000, 900)
st.fz[#st.fz].plan = 1          -- gekuendigter Vertrag (Ratenplan)
zeilen = B.zeilenLiquiditaet(1)
T.ok(Bank.zeile(zeilen, "hw_bank_row_gekuendigt") ~= nil, "mit Vertrag wie bisher")
local neu = g_i18n:getText("hw_bankv_hk_neu_text", HW.modName)
T.ok(string.find(neu, "finanziert ihr", 1, true) ~= nil and string.find(neu, " du ", 1, true) == nil, "Anrede 'ihr'")

-- ------------------------------------------------------------------ Feinschliff vom 25.12. (Rueckmeldung nach der Bewertung)
-- weniger Zutrauen direkt nach dem eigenen Vertrag: kein Brief "nur noch bis"; ohne eigenen Vertrag kommt er
setup(20000, 3)
local rufe = {}
B.post.sprosse = function(_, _, von, zu) rufe[#rufe + 1] = { von = von, zu = zu } end
local echt = A.zutrauen
local wert = 150000
A.zutrauen = function() return wert end
A.rechne(1, st, mgr, HW.month(), true)
st.bon.zutrauenAlt, st.bon.sprossen, rufe = 150000, {}, {}
A.vertrag(1, st)
wert = 75000
A.rechne(1, st, mgr, HW.month(), true)
T.eq(#rufe, 0, "nach eigenem Kauf kein Brief"); T.eq(st.bon.zutrauenAlt, 75000, "aber gemerkt")
wert = 100000
A.rechne(1, st, mgr, HW.month(), true)
T.eq(#rufe, 1, "mehr Spielraum meldet sie trotzdem")
st.bon.vertraege, wert = {}, 50000
A.rechne(1, st, mgr, HW.month(), true)
T.eq(#rufe, 2, "ohne eigenen Kauf: Brief wie bisher")
A.zutrauen = echt

-- ein Jahr mit Mahnung ist kein gutes Jahr, nach zwoelf Monaten ist das vergessen
local function jahresbrief(her)
    st.einnahmen = {}
    for m = HW.month() - 24, HW.month() - 1 do st.einnahmen[m] = 20000 end
    st.post, st.bon.jahr, st.bon.mahnMonat = {}, nil, her ~= nil and HW.month() - her or nil
    B.post.jahr(1, st, mgr, HW.month())
    return st.post[1].text.key
end
T.eq(jahresbrief(nil), "hw_bank_post_jahr_gut", "ohne Mahnung: gutes Jahr")
T.eq(jahresbrief(5), "hw_bank_post_jahr_schlecht", "mit Mahnung im Jahr: kein gutes Jahr")
T.eq(jahresbrief(12), "hw_bank_post_jahr_gut", "nach zwoelf Monaten vergessen")

-- Mahnung am Monatswechsel: Zeile in der Monatsmeldung UND eigener Hinweis
local hinweise = 0
local notifyTo = HW.notifyTo
HW.notifyTo = function(c, f, art, key, ...) if art == "hinweis" and key == "hw_bankv_s_mahnung" then hinweise = hinweise + 1 end return notifyTo(c, f, art, key, ...) end
local lauf = B.verzug.imMonatslauf
for _, im in ipairs({ true, false }) do
    hinweise = 0
    B.verzug.imMonatslauf = function() return im end
    B.verzug.meldeLaut(1, st, { key = "hw_bank_vz_0" }, "hw_bankv_s_mahnung")
    T.eq(hinweise, 1, "genau ein Hinweis, im Monatslauf: " .. tostring(im))
end
B.verzug.imMonatslauf, HW.notifyTo = lauf, notifyTo

-- ohne benennbaren schwachen Punkt keine Rueckstufung und keine Vorwarnung; mit einem schon
setup(20000, 3)
local punkteEcht, rohEcht, warn = Q.punkte, Q.noteRoh, 0
B.post.vorwarnung = function() warn = warn + 1 end
local minus = 0
Q.punkte = function(...)
    local _, f = punkteEcht(...)
    for k, v in pairs(f) do if type(v) == "number" then f[k] = math.max(0, v) end end
    f.umsatz = minus
    return 60, f
end
Q.noteRoh = function() return 2, nil end
st.bon.stufe, st.bon.zaehler, st.bon.abZaehler, st.bon.abMonat, st.bon.warnMonat, st.bon.eintraege = 3, 0, 0, nil, nil, {}
for i = 1, 8 do Stub.nextMonth(1); A.rechne(1, st, mgr, HW.month(), true) end
T.eq(st.bon.stufe, 3, "nur weniger Bonus: bleibt gut"); T.eq(warn, 0, "und keine Warnung ohne Grund")
minus = -5
for i = 1, 8 do Stub.nextMonth(1); A.rechne(1, st, mgr, HW.month(), true) end
T.eq(st.bon.stufe, 2, "sinkende Einnahmen: langsam eine Stufe runter"); T.ok(warn >= 1, "mit Vorwarnung")
Q.punkte, Q.noteRoh = punkteEcht, rohEcht

-- Bau-Darlehen nicht verbaut: kein Geld an andere Hoefe
setup(20000, 3)
local D = B.darlehen
T.eq(D.ueberweisSperre(1, st, 1000), nil, "ohne Darlehen frei")
st.kredite = { [77] = { bind = { soll = 300000, ab = HW.month(), gebaut = 0, verkauft = 0, zurueck = 0 } } }
T.ok(K.offen(st.kredite[77].bind) > 0, "Bindung offen")
T.eq(D.ueberweisSperre(1, st, 1000), "hw_bankv_ueberweisen_bau", "gebunden: gesperrt")
st.kredite[77].bind.gebaut = 300000
T.eq(D.ueberweisSperre(1, st, 1000), nil, "verbaut: wieder frei")
st.kredite[77].bind.gebaut, st.kredite[77].bind.ende = 0, true
T.eq(D.ueberweisSperre(1, st, 1000), nil, "Bindung beendet: frei")
