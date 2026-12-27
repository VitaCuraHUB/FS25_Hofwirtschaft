-- 1.2.0 "was die Spieler sehen": Einstufung in Worten, Briefe, Jahresgespraech, stumme Ablehnung, zu zweit,
-- seit dem letzten Besuch, gekuerzter Fahrzeugeintrag, Verzugszeile, Anrede.
local B, P, f1, st

local function setup(o)
    reloadMod(o or {})
    Stub.start()
    B, f1 = HWBank, Bank.farm(1)
    P = B.post
    Bank.ohneEinfuehrung()
    st = B.hof(1)
    f1.money = 100000
end

local function mitglied(uid, farmId)
    local conn = Stub.newConnection(farmId or 1, false)
    conn.uid = uid
    return conn
end

-- Meldungen an eine Verbindung: { key, event }
local function meldungen(conn, key)
    local n, letzte = 0, nil
    for _, p in ipairs(conn.sent) do
        if p.className == "HWNoticeEvent" and p.event.textKey == key then n, letzte = n + 1, p.event end
    end
    return n, letzte
end

local function letzterBrief() return st.post[#st.post] end

-- alles lesbar: kein Textschluessel, kein offener Platzhalter
local function lesbar(zeilen, wo)
    local alles = {}
    for _, r in ipairs(zeilen) do
        for _, x in ipairs(HW.menu.rowTexts(r, HW.month())) do
            for _, t in ipairs({ x.c1, x.c2, x.c3 }) do
                if type(t) == "string" then
                    alles[#alles + 1] = t
                    if string.find(t, "hw_[%a_]+") or string.find(t, "%%[sd]") then T.ok(false, wo .. ": unlesbar: " .. t) end
                end
            end
        end
    end
    return table.concat(alles, "\n")
end

local function postText() return lesbar(P.zeilen(1), "Bankpost") end
local function zelleText(zelle) return HW.menu.cell(P.zelleAktuell(zelle)) end

-- ------------------------------------------------------------------ T1 Einstufung der Bank

setup()
Bank.kunde(1, 20000, 3, 24)
st.bon.zutrauen = 150000
local zeilen = B.zeilenEinstufung(1)
local z = Bank.zeile(zeilen, "hw_bank_row_zutrauen")
T.ok(z ~= nil and z.w.key == "hw_bank_w_zutrauen" and z.w[1].geld == 150000, "was die Bank mitgeht, als Betrag")
T.ok(Bank.zeile(zeilen, "hw_bank_row_weiter") ~= nil, "ein Satz, was weiterbringt")
T.ok(Bank.zeile(zeilen, "hw_bank_row_zaehlt") ~= nil, "ein Satz, was zaehlt")
T.eq(Bank.zeile(zeilen, "hw_bank_row_hilft"), nil, "der allgemeine Satz ist ersetzt")
T.ok(string.find(lesbar(zeilen, "Einstufung"), "Neuger", 1, true) ~= nil, "mit Erlaeuterung Neugeraet")
st.bon.zutrauen = 0
T.eq(Bank.zeile(B.zeilenEinstufung(1), "hw_bank_row_zutrauen").w, "hw_bank_w_zutrauen_klein", "bei 0: nur ein kleines Geraet")
st.bon.zutrauen = nil
T.eq(Bank.zeile(B.zeilenEinstufung(1), "hw_bank_row_zutrauen"), nil, "ohne Wert keine Zeile")
T.ok(Bank.zeile(B.zeilenEinstufung(1), "hw_bank_row_weiter") ~= nil, "der Rat steht trotzdem da")
Bank.setzeKonto(1, -5000)
T.eq(P.punkt(1, st), "konto", "im Minus: zuerst das Konto")
T.eq(Bank.zeile(B.zeilenEinstufung(1), "hw_bank_row_weiter").a, "hw_bank_mittel_konto", "die Zeile nennt genau den Punkt")
Bank.setzeKonto(1, 100000)
local rueck = B.verzug.rueckSumme
B.verzug.rueckSumme = function() return 500 end
T.eq(P.punkt(1, st), "rueckstand", "Rueckstand geht vor")
B.verzug.rueckSumme = rueck
for stufe = 0, 4 do
    st.bon.stufe = stufe
    T.ok(Bank.zeile(B.zeilenEinstufung(1), stufe < 4 and "hw_bank_row_weiter" or "hw_bank_row_weiter_oben") ~= nil, "auf jeder Stufe ein Rat: " .. stufe)
    lesbar(B.zeilenEinstufung(1), "Einstufung " .. stufe)
end

-- ------------------------------------------------------------------ T2 Briefe zur Einstufung

setup()
local anna, ben = mitglied("Anna"), mitglied("Ben")
local fremd = mitglied("Fremd", 2)
Bank.kunde(1, 20000, 3, 24)
P.monat(1, st, Bank.mgr(), HW.month(), { stufe = 2, saetze = st.bon.saetze }, {})
local brief = letzterBrief()
T.eq(brief.text.key, "hw_bank_post_note_auf", "aufwaerts: Brief")
T.ok(string.find(zelleText(brief.text), "anzahlen", 1, true) ~= nil, "sagt, was jetzt neu geht: " .. zelleText(brief.text))
T.ok(string.find(zelleText(brief.text), "Als N", 1, true) ~= nil, "und was als Naechstes zaehlt")
T.eq(meldungen(anna, "hw_bank_msg_note_auf"), 1, "Meldung an das erste Mitglied")
T.eq(meldungen(ben, "hw_bank_msg_note_auf"), 1, "und an das zweite")
T.eq(meldungen(fremd, "hw_bank_msg_note_auf"), 0, "nicht an den anderen Hof")
st.bon.warnung = "hw_bank_akte_konto"
P.monat(1, st, Bank.mgr(), HW.month(), { stufe = 4, saetze = st.bon.saetze }, {})
local ab = zelleText(letzterBrief().text)
T.ok(string.find(ab, "Der Grund", 1, true) ~= nil and string.find(ab, "Minus", 1, true) ~= nil, "abwaerts: Grund: " .. ab)
T.ok(string.find(ab, "Das hilft", 1, true) ~= nil and string.find(ab, "ins Plus", 1, true) ~= nil, "und Gegenmittel: " .. ab)
postText()
-- alte Briefe mit zwei Angaben bleiben lesbar
st.post = { { monat = HW.month(), text = { key = "hw_bank_post_note_auf", "hw_bank_note_3", "hw_bank_note_2" } },
    { monat = HW.month(), text = { key = "hw_bank_post_jahr_gut", "hw_bank_note_3", "hw_bank_akte_serie", "hw_bank_post_jahr_nichts" } } }
local alt = postText()
T.ok(string.find(alt, "gut (vorher solide).", 1, true) ~= nil, "alter Stufenbrief: " .. alt)
T.ok(string.find(alt, "Zahlt p", 1, true) ~= nil, "alter Jahresbrief behaelt seine Angaben")

-- Vorwarnung und Sprosse
st.post = {}
P.vorwarnung(1, st, "kosten")
T.eq(letzterBrief().text.key, "hw_bank_post_vorwarnung", "Vorwarnung als Brief")
T.ok(string.find(zelleText(letzterBrief().text), "Kosten senken", 1, true) ~= nil, "mit Gegenmittel: " .. zelleText(letzterBrief().text))
T.eq(meldungen(ben, "hw_bank_msg_vorwarnung"), 1, "kurze Meldung dazu")
T.eq(P.betreff(letzterBrief().text), "hw_bank_post_k_einstufung", "Betreff Einstufung")
P.sprosse(1, st, 100000, 150000)
T.eq(letzterBrief().text.key, "hw_bank_post_sprosse_auf", "Sprosse hoch")
T.ok(string.find(zelleText(letzterBrief().text), "150000", 1, true) ~= nil, "mit Betrag")
P.sprosse(1, st, 150000, 100000)
T.eq(letzterBrief().text.key, "hw_bank_post_sprosse_ab", "Sprosse runter")
P.sprosse(1, st, 30000, 0)
T.eq(letzterBrief().text.key, "hw_bank_post_sprosse_klein", "ganz unten: nur ein kleines Geraet")
postText()

-- im selben Lauf gemahnt: kein zweiter Brief "nicht alles eingezogen"
st.post = {}
P.monat(1, st, Bank.mgr(), HW.month(), { saetze = st.bon.saetze }, { geplatzt = 1, raten = 0, summe = 0, gemahnt = true })
T.eq(#st.post, 0, "gemahnt: kein Doppelbrief")
P.monat(1, st, Bank.mgr(), HW.month(), { saetze = st.bon.saetze }, { geplatzt = 1, raten = 0, summe = 0 })
T.eq(letzterBrief().text.key, "hw_bank_post_monat_geplatzt", "ohne Mahnung bleibt der Brief")

-- ------------------------------------------------------------------ T3 Jahresgespraech

setup()
local herkunftEcht = nil
local function jahr(vorjahr, dies, herkunft)
    Bank.kunde(1, 0, 2, 24)
    st.einnahmen = {}
    local monat = HW.month()
    if vorjahr ~= nil then
        for m = monat - 24, monat - 13 do st.einnahmen[m] = vorjahr end
    end
    for m = monat - 12, monat - 1 do st.einnahmen[m] = dies end
    st.post, st.bon.jahr = {}, nil
    -- seit dem Zusammenfuehren liefert der Kern die Herkunft immer: nil im Test heisst "nichts bekannt"
    herkunftEcht = herkunftEcht or B.akte.herkunft
    B.akte.herkunft = function(...)
        local t = herkunft ~= nil and herkunft(...) or {}
        t.auftrag, t.auftragMonate = t.auftrag, t.auftragMonate or 0
        return t
    end
    P.jahr(1, st, Bank.mgr(), monat)
    local erster = st.post[1].text
    return erster.key, zelleText(erster)
end
local key, text = jahr(10000, 9500)
T.eq(key, "hw_bank_post_jahr_gut", "gehaltene Einnahmen: gutes Jahr")
T.ok(string.find(text, "etwa gleich", 1, true) ~= nil, "Einnahmen in Worten: " .. text)
T.eq(string.find(text, "Lohnarbeit", 1, true), nil, "ohne Herkunft keine Zeile dazu")
key, text = jahr(10000, 8000)
T.eq(key, "hw_bank_post_jahr_schlecht", "weniger eingenommen: kein gutes Jahr")
T.ok(string.find(text, "deutlich weniger", 1, true) ~= nil, "sagt es: " .. text)
key, text = jahr(10000, 13000, function() return { auftrag = 0.5, entwicklung = "mehr" } end)
T.ok(string.find(text, "deutlich mehr", 1, true) ~= nil and string.find(text, "die H", 1, true) ~= nil, "mit Lohnarbeit: " .. text)
key, text = jahr(nil, 6000)
T.eq(key, "hw_bank_post_jahr_gut", "ohne Vorjahr genuegt solider Umsatz")
T.eq(string.find(text, "Vorjahr", 1, true), nil, "ohne Vorjahr kein Vergleich")
T.eq((jahr(nil, 2000)), "hw_bank_post_jahr_schlecht", "ohne Vorjahr und duenn: kein gutes Jahr")
B.verzug.rueckSumme = function() return 500 end
T.eq((jahr(10000, 12000)), "hw_bank_post_jahr_schlecht", "offener Rueckstand: nie ein gutes Jahr")
B.verzug.rueckSumme = rueck
for _, a in ipairs({ { 0, "kaum" }, { 0.25, "ein Viertel" }, { 0.9, "Den gr" } }) do
    local _, t = jahr(10000, 10000, function() return { auftrag = a[1] } end)
    T.ok(string.find(t, a[2], 1, true) ~= nil, "Anteil " .. a[1] .. ": " .. t)
end
B.akte.herkunft = herkunftEcht

-- ------------------------------------------------------------------ T4 stumme Ablehnung

local F = B.finanz
local nein = { art = "nein", gruende = { "einnahmen" }, knapp = false, stumm = true }
local c = F.antwortText(nein)
T.eq(c.key, "hw_bank_bon_mehr", "stumm: ein Satz mehr")
T.ok(string.find(HW.menu.cell(c), "Probieren kostet nichts", 1, true) ~= nil, "der Satz: " .. HW.menu.cell(c))
nein.stumm = false
T.eq(F.antwortText(nein).key, "hw_bank_bon_g_einnahmen", "ohne stummes Angebot wie bisher")
setup()
Bank.kunde(1, 20000, 3, 24)
local pruefeHof = HWBankBonitaet.pruefeHof
HWBankBonitaet.pruefeHof = function(...)
    local r = pruefeHof(...)
    r.art, r.stumm, r.gruende = "nein", true, { "gross" }
    return r
end
st.post = {}
B.hk.antrag(1, { zweck = 1, betrag = 100000, jahre = 10 }, nil)
HWBankBonitaet.pruefeHof = pruefeHof
T.ok(#st.post > 0 and string.find(postText(), "Probieren kostet nichts", 1, true) ~= nil, "auch beim Hofkredit")

-- ------------------------------------------------------------------ T5 zu zweit

setup()
anna, ben, fremd = mitglied("Anna"), mitglied("Ben"), mitglied("Fremd", 2)
st.fz = { { id = 1, name = "Fendt 724", rate = 900, rest = 30000, wer = "Anna", werId = "Anna", zins100 = 500, plan = 0 } }
P.brief(1, st, { key = "hw_bankv_post_zusage", "Fendt 724", { geld = 900 }, 48 })
T.eq(meldungen(ben, "hw_bank_msg_vertrag"), 1, "neuer Vertrag: der andere erfaehrt ihn")
T.eq(meldungen(anna, "hw_bank_msg_vertrag"), 1, "an alle Mitglieder")
T.eq(meldungen(fremd, "hw_bank_msg_vertrag"), 0, "nicht an den anderen Hof")
local _, ev = meldungen(ben, "hw_bank_msg_vertrag")
T.ok(ev ~= nil, "Meldung mit Angaben")
-- alles auf einmal bezahlt: ueber den Haken der Sonderzahlung
f1.money = 100000
HW.net.runAction("bank", "fz_abloesen", { id = 1 }, 1, false, ben)
T.eq(#st.fz, 0, "Vertrag ist bezahlt")
T.eq(meldungen(anna, "hw_bank_msg_abgeloest"), 1, "beide erfahren, wer bezahlt hat")
-- letzte Rate
P.meilenstein(1, st, "ende:7", { key = "hw_bank_post_ende", "Krone EC" })
T.eq(meldungen(anna, "hw_bank_msg_gehoert"), 1, "letzte Rate: gehoert euch")
P.meilenstein(1, st, "ende:7", { key = "hw_bank_post_ende", "Krone EC" })
T.eq(meldungen(anna, "hw_bank_msg_gehoert"), 1, "nur einmal")
st.kredite = { [3] = { wer = "Ben" } }
P.brief(1, st, { key = "hw_bankv_hk_ausgezahlt", { geld = 50000 }, { geld = 600 }, 10, { geld = 100 } })
T.eq(meldungen(anna, "hw_bank_msg_hk_neu"), 1, "neuer Hofkredit: mit Namen")
P.brief(1, st, { key = "hw_bankv_hk_abbezahlt" })
T.eq(meldungen(anna, "hw_bank_msg_hk_fertig"), 1, "Hofkredit fertig")

-- ------------------------------------------------------------------ T6 seit dem letzten Besuch

setup()
P.brief(1, st, { key = "hw_bank_post_vorwarnung", "hw_bank_grund_konto", "hw_bank_mittel_konto" })
P.brief(1, st, { key = "hw_bankv_vz_1_konto" })
P.brief(1, st, { key = "hw_bank_gr_post_start", "hw_bank_gr_paket_klein", { geld = 1 } })
P.brief(1, st, { key = "hw_bank_post_monat", 1, { geld = 1 } })
Stub.save()
local gespeichert = st.postNr
Stub.start()
st = HWBank.hof(1)
B, P = HWBank, HWBank.post
T.eq(st.postNr, gespeichert, "die laufende Nummer bleibt im Spielstand")
T.eq(st.post[#st.post].nr, gespeichert, "jeder Brief traegt seine Nummer")
local cleo = mitglied("Cleo")
Stub.join(cleo)
Stub.update(9000)
local n, hinweis = meldungen(cleo, "hw_bank_msg_neues2")
T.eq(n, 1, "beim Beitritt EIN Hinweis mit zwei Punkten")
T.eq(meldungen(cleo, "hw_bank_msg_neues"), 0, "kein zweiter")
T.eq(st.gesehen.Cleo, st.postNr, "gemerkt je Spieler")
Stub.join(cleo)
Stub.update(9000)
T.eq(meldungen(cleo, "hw_bank_msg_neues2"), 1, "beim naechsten Beitritt nichts Neues")
-- wer beim Brief da ist, hat ihn gesehen; ein spaeter Dazukommender nicht
P.brief(1, st, { key = "hw_bank_post_sprosse_auf", { geld = 100000 } })
T.eq(st.gesehen.Cleo, st.postNr, "live erhalten")
local dora = mitglied("Dora")
T.ok(P.willkommen(dora, 1), "der andere bekommt den Hinweis")
-- Bankpost oeffnen setzt gesehen
st.gesehen.Dora = 0
T.ok(HW.net.runAction("bank", "post_gesehen", {}, 1, false, dora), "Aktion angenommen")
T.eq(st.gesehen.Dora, st.postNr, "gesehen")
T.eq(P.willkommen(dora, 1), false, "danach kein Hinweis")
-- nur die offene Seite meldet "gelesen"
local gesendet = {}
local send = HW.net.sendAction
HW.net.sendAction = function(m, name) gesendet[#gesendet + 1] = name end
local seite = { titel = HW.menu.text("hw_bank_titel_post"), rows = { { c1 = "a", c2 = "", c3 = "" } } }
HW.menu.hoeren("menu", nil)
HW.menu.displayRows(seite)
T.eq(#gesendet, 0, "Menue zu: nichts gemeldet")
HW.menu.hoeren("menu", function() end)
HW.menu.displayRows(seite)
HW.menu.displayRows(seite)
T.eq(#gesendet, 1, "offen: einmal gemeldet")
T.eq(gesendet[1], "post_gesehen", "die Aktion")
HW.menu.displayRows({ titel = "anderes", rows = {} })
T.eq(#gesendet, 1, "andere Seiten melden nichts")
HW.menu.hoeren("menu", nil)
HW.net.sendAction = send

-- ------------------------------------------------------------------ T7 Uebersicht und Fahrzeugeintrag

setup()
Bank.kredit(1, 60000, 60, 0)
st.fz = { { id = 1, name = "Fendt", rate = 500, rest = 30000, wer = "Anna", werId = "Anna", zins100 = 0, preis = 40000, anzahlung = 10000,
    start = HW.month(), verpasst = 2, uid = "" } }
local raten = Bank.zeile(B.zeilenLiquiditaet(1), "hw_bank_row_raten_alle")
T.ok(raten ~= nil and raten.a == 1500 and raten.b == "2", "alle Raten zusammen: " .. tostring(raten and raten.a))
lesbar(B.zeilenLiquiditaet(1), "Uebersicht")
local function eintragKeys()
    local keys = {}
    for _, row in ipairs(B.finanz.zeilen(1)[1].zeilen) do keys[row[1] or row.text] = true end
    return keys
end
f1.players = { { uniqueUserId = "Anna" } }
local k = eintragKeys()
T.ok(not k.hw_bank_fin_z_kauf and not k.hw_bank_fin_z_anzahlung and not k.hw_bank_fin_z_verpasst, "Eintrag gekuerzt")
T.ok(not k.hw_bank_fin_z_wer, "allein und selbst unterschrieben: keine Zeile")
f1.players = { { uniqueUserId = "Anna" }, { uniqueUserId = "Ben" } }
T.ok(eintragKeys().hw_bank_fin_z_wer, "zu zweit: wer unterschrieben hat")
f1.players = { { uniqueUserId = "Ben" } }
T.ok(eintragKeys().hw_bank_fin_z_wer, "jemand anders hat unterschrieben")
f1.players = nil

-- ------------------------------------------------------------------ T8 Verzug

st.mahn.stufe = 4
B.verzug.kurzlage = nil
T.ok(Bank.zeile(B.zeilenLiquiditaet(1), "hw_bank_row_stufe_4") ~= nil, "ohne Kurzlage wie bisher")
local holt = false
B.verzug.kurzlage = function() return { stufe = 4, restschuld = 30000, rate = 500, offen = 1500, holt = holt } end
local l = B.zeilenLiquiditaet(1)
local gk = Bank.zeile(l, "hw_bank_row_gekuendigt")
T.ok(gk ~= nil and gk.a == 30000 and gk.b == 500 and gk.c == 1500, "Kuendigung: Restbetrag, Rate, offen")
T.eq(Bank.zeile(l, "hw_bank_row_holt"), nil, "holt nicht: kein Satz")
lesbar(l, "Verzug")
holt = true
T.ok(Bank.zeile(B.zeilenLiquiditaet(1), "hw_bank_row_holt") ~= nil, "holt wirklich: Satz")
B.verzug.kurzlage = nil

-- ------------------------------------------------------------------ T9 Anrede

local datei = assert(io.open(MOD_ROOT .. "l10n/parts/bank_de.xml", "r"))
local xml = datei:read("*a")
datei:close()
for name, wert in string.gmatch(xml, '<text name="([^"]+)" text="([^"]*)"') do
    local satz = " " .. wert .. " "
    for _, wort in ipairs({ "du", "Du", "dir", "Dir", "dich", "dein", "deine", "deinen", "deinem", "deiner", "Dein", "Deine", "Sondertilgung", "Deckung" }) do
        if string.find(satz, "[^%a\128-\255]" .. wort .. "[^%a\128-\255]") then
            T.ok(false, "Anrede oder Bankwort in " .. name .. ": " .. wort)
        end
    end
    -- Briefe der Bank siezen
    if string.find(name, "^hw_bank_post_") or string.find(name, "^hw_bank_gr_post_") then
        for _, wort in ipairs({ "ihr", "Ihr habt", "euch", "euer", "eure" }) do
            if wort ~= "ihr" and string.find(satz, "[^%a]" .. wort .. "[^%a]") then T.ok(false, "Brief duzt: " .. name .. ": " .. wort) end
        end
    end
end
T.ok(true, "Anrede geprueft")
