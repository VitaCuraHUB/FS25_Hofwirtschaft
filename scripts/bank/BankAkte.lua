-- FS25_Hofwirtschaft - Bank: Akte und Einstufung je Hof (ab 0.3.99). Nur Server.
-- Verbindet die reine Rechenlogik (BankBonitaet.lua) mit dem Spiel: Zustand st.bon, Monatslauf, Lage eines Hofs
-- fuer die Kreditpruefung, Saetze der Akte, Uebernahme alter Staende.
-- Regelwerk: HOFWIRTSCHAFT-BONITAET-REGELWERK.md, Fassung 2. Kein Text nennt eine Zahl der Bank.
--
-- st.bon = {
--   v, saat            Version; feste Zufalls-Kennung des Hofs (einmal gewuerfelt)
--   alter, aktiv       Kundenalter in aktiven Monaten; Merker "in diesem Monat war jemand vom Hof verbunden"
--   serie              aktive Monate in Folge, in denen alle Raten liefen
--   n, stufe, zaehler  Punkte, Note 0..4, Monatswechsel in Folge mit besserer Note in Aussicht
--   abZaehler, abMonat Monatswechsel in Folge mit schlechterer Note in Aussicht; Monat des letzten Abstiegs
--   warnung, warnMonat Grund der laufenden Vorwarnung; Monat des letzten Vorwarnbriefs
--   mahnMonat          Monat der letzten Mahnung (ab Stufe 2): so ein Jahr nennt die Bank nicht "gut"
--   vorfall            Kuendigung/Rueckgabe/Startpaket: die Note faellt sofort
--   tal                { stufe, umsatz } nach einem Abstieg wegen zu wenig Einnahmen: erst wieder hoch, wenn sie steigen
--   glatt              monat -> geglaetteter Jahresumsatz (36 Monate, fuer das beste Jahr)
--   kosten, kostenSeit monat -> laufende Betriebskosten; erster Monat, ab dem sie bekannt sind (0 = noch nicht)
--   ware, zuschuss     monat -> zugekaufte Handelsware / Bau-Zuschuesse (zaehlen nicht zum Umsatz)
--   sach, auftrag      monat -> Lohn als Fahrzeug (ohne Buchung) / Einnahmen aus Auftraegen
--   kostenLang         Monate, seit denen die Kosten ueber den Einnahmen liegen (0 = nicht; beginnt bei 12)
--   ruht               aktive Monate, die keine Alterspunkte bringen (ein Jahr lang keine Einnahme)
--   schwach            dauernd im Minus oder mehr ausgegeben als eingenommen: fuer die Deckel eine Stufe tiefer
--   zutrauen, zutrauenAlt, sprossen   so weit geht die Bank bei einem Neugeraet mit; zuletzt gemeldet; monat je Sprosse
--   nReihe             monat -> Punkte (fuer die Tendenz)
--   tendenz            "steigt" | "haelt" | "faellt"
--   beendet            Liste { betrag, raten (gezahlt), monat, monate (vereinbart, neu ab 1.10.0) } sauber beendeter Finanzierungen
--   gutschrift         Punkte aus dem alten Punktwert (Uebernahme)
--   eintraege          Liste { art = "k" | "r" | "p" | "z" (Zweckbindung), gewicht, frist, t (nil = offen), gefangen }
--   vertraege, ausweg  Listen der Monate neuer Vertraege / kleiner Geschaefte
--   tier               monat -> Tierkaeufe (werden von den Einnahmen abgezogen)
--   konto              monat -> 0 | 1 (im Minus) | 2 (im Minus jenseits des Dispos), nur aktive Monate
--   tief               kleinster Kontostand des laufenden Monats (Stichprobe je Minute)
--   fg, hk             monat -> Festgeldsumme / Hofkredit-Restschuld am Monatswechsel
--   saetze             Textschluessel der Akte
--   hkLuft, hkStatus   so viel zusaetzliche Hofkredit-Rate traegt der Hof; "frei" | "eng" | "zu"
-- }
-- Spieltests: Pruefbefehle 137 bis 175, 495 bis 622, 649 bis 659 und 701 bis 710 (Dedicated Server und Bild); mit echtem zweiten PC noch offen.

local B = HWBank
local R = HWBankRegeln
local Q = HWBankBonitaet

local A = {}
B.akte = A

-- Euro-Werte wachsen mit dem Preisniveau
local EURO = { tilgJe = true, umsatzBasis = true, umsatzMin = true, ruecklageBasis = true, sockel = true, sockelKreditMax = true,
    fzMin = true, fzMax = true, gebuehrMin = true, auswegKreditMax = true, hkMin = true, hkMax = true, hkGebuehrMin = true,
    gruenderKreditMax = true, grHofBoden = true, minSolide = true, minGut = true, minTop = true, hkVorsichtigAb = true }

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

-- ------------------------------------------------------------------ Einstellungen (nur Server)

-- Alle Startzahlen aus BankBonitaet.lua werden Einstellungen "bon_<name>" im Baustein B6. Sie bleiben auf dem Server.
function A.settings(list)
    local keys = {}
    for key in pairs(Q.P) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local v = Q.P[key]
        if type(v) == "number" then
            list[#list + 1] = { "B6", "bon_" .. key, v, -1000000, 1000000000, "server" }
        elseif key ~= "laufWinter" then     -- Menge von Kalendermonaten, keine Einstellung
            for i, x in ipairs(v) do list[#list + 1] = { "B6", "bon_" .. key .. i, x, -1000000, 1000000000, "server" } end
        end
    end
    -- Verkaufswert direkt nach dem Kauf in Prozent des Preises, falls das Spiel ihn nicht nennt
    list[#list + 1] = { "B6", "bon_wertAnnahme", 85, 0, 100, "server" }
    return list
end

-- Zahlen der Bank, wie sie gerade gelten
function A.p()
    local p = {}
    local index = HW.index()
    for key, v in pairs(Q.P) do
        if type(v) == "number" then
            local w = B.cfg("B6", "bon_" .. key)
            if w == nil then w = v end
            if EURO[key] then w = HW.preis(w, index) end
            p[key] = w
        elseif key == "laufWinter" then     -- keine Liste 1..n: unveraendert uebernehmen
            p[key] = v
        else
            local t = {}
            for i, x in ipairs(v) do
                local w = B.cfg("B6", "bon_" .. key .. i)
                t[i] = w ~= nil and w or x
            end
            p[key] = t
        end
    end
    return p
end

-- ------------------------------------------------------------------ Zustand

function A.neu()
    return { v = 1, saat = 0, alter = 0, aktiv = false, serie = 0, n = 50, zaehler = 0, abZaehler = 0, nReihe = {}, tendenz = "haelt",
        beendet = {}, gutschrift = 0, eintraege = {}, vertraege = {}, ausweg = {}, tier = {}, konto = {}, fg = {}, hk = {},
        saetze = {}, hkLuft = 0, hkStatus = "zu", glatt = {}, kosten = {}, kostenSeit = 0, ware = {}, zuschuss = {},
        sach = {}, auftrag = {}, sprossen = {}, kostenLang = 0, ruht = 0, gespielt = {} }
end

-- Kennung fuer den festen Zufall eines Hofs: aus der Laufzeit des Spiels und der Tageszeit im Spiel (einmal, beim
-- Anlegen der Akte). Bewusst nicht math.random: das wuerde die Zufallsfolge anderer Module verschieben.
local function wuerfeln()
    local z = 0
    pcall(function() z = z + math.floor((tonumber(g_time) or 0) * 7) end)
    pcall(function() z = z + math.floor(tonumber(g_currentMission.environment.dayTime) or 0) end)
    pcall(function() z = z + HW.month() * 104729 end)
    return z % 1000000000 + 4711
end

-- Sperre fuer neues Geschaeft: die laufende Lage, kein Eintrag. Rueckstand offen oder Mahnstufe ab 2.
function A.sperre(st)
    return B.verzug.rueckSumme(st) > 0 or B.verzug.stufe(st) >= 2
        or (B.darlehen ~= nil and B.darlehen.insolvent(st))
end

-- Frueher gezaehlte Monate aus BankCredit uebernehmen (einmalig), damit ein bestehender Hof nicht als Neukunde gilt.
-- Nur abgeschlossene Monate; Monate vor dem aeltesten Eintrag bleiben unbekannt. Der Monatslauf (BankMonat.lua)
-- tut dasselbe, kommt aber erst nach dem ersten Monatswechsel - die Akte entsteht schon beim Start (Befund B-02).
function A.historie(farmId, st)
    if st.gesaet then return 0 end
    local mgr = B.manager()
    local hist = nil
    pcall(function() hist = mgr.incomeTracker.history[farmId] end)
    if type(hist) ~= "table" then return 0 end
    local aeltester = nil
    for idx in pairs(hist) do
        if type(idx) == "number" and (aeltester == nil or idx < aeltester) then aeltester = idx end
    end
    if aeltester == nil then return 0 end
    st.gesaet = true
    local monat = HW.month()
    local n = 0
    for m = math.max(aeltester - B.BC_INDEX_OFFSET, monat - 12), monat - 1 do
        if st.einnahmen[m] == nil then
            st.einnahmen[m] = round(hist[m + B.BC_INDEX_OFFSET] or 0)
            n = n + 1
        end
    end
    return n
end

-- abgeschlossene Monate, zu denen die Bank Einnahmen kennt (hoechstens 12)
local function bekannteMonate(st, monat)
    local n = 0
    for m = monat - 12, monat - 1 do
        if (st.einnahmen or {})[m] ~= nil then n = n + 1 end
    end
    return n
end

-- Akte, die schon mit Kundenalter 0 angelegt wurde, obwohl der Hof Einnahmen-Monate hat (Stand bis 0.4.93)
function A.alterNachholen(farmId, st)
    local b = st.bon
    if st.gruend ~= nil then return false end       -- neu gegruendeter Hof: Monate ohne Spieler zaehlen nicht
    if type(b) ~= "table" or (b.alter or 0) > 0 or #(b.beendet or {}) > 0 then return false end
    A.historie(farmId, st)
    local n = bekannteMonate(st, HW.month())
    if n == 0 then return false end
    b.alter = n
    HW.log(B.ID, string.format("Hof %d: Kundenalter aus den bekannten Monaten nachgetragen: %d", farmId, n))
    return true
end

-- Zustand der Akte; beim ersten Zugriff wird ein alter Stand uebernommen (einmalig).
function A.von(farmId, st)
    if type(st.bon) == "table" then return st.bon end
    local b = A.neu()
    b.saat = wuerfeln()
    local monat = HW.month()
    A.historie(farmId, st)
    b.alter = bekannteMonate(st, monat)
    if (st.score or R.SCORE_START) > R.SCORE_START then b.gutschrift = math.min(8, (st.score - R.SCORE_START) / 4) end
    for _, f in ipairs(st.fz or {}) do
        if f.pfand == 2 and #b.eintraege == 0 then
            local p = A.p()
            b.eintraege[1] = { art = "k", gewicht = p.gewichtKuendigung, frist = p.fristKuendigung, t = 0, gefangen = false }
        end
    end
    -- alte Zaehler: ausgefallene Raten waren nach altem Recht nicht geschuldet; eine fruehere Versteigerung ist ein Restschuldplan
    if st.bonKaputt then
        -- die Akte war gespeichert, aber nicht lesbar: das ist KEIN alter Stand - Rueckstaende und Mahnstufe bleiben (Durchsicht K9)
        HW.log(B.ID, string.format("WARNUNG Hof %d: gespeicherte Akte nicht lesbar - neu angelegt, Rueckstaende und Mahnstufe bleiben", farmId))
        st.bonKaputt = nil
    else
        for _, f in ipairs(st.fz or {}) do
            f.rueck, f.offen = 0, 0
            if f.pfand == 2 then f.plan = 1 elseif f.pfand == 1 then f.pfand = 0 end
        end
        if (st.mahn.stufe or 0) > 3 then st.mahn.stufe = 3 end
    end
    st.sperre = false
    local festgeld = B.festgeldSumme(st)
    for m = monat - 5, monat do b.fg[m] = festgeld end
    st.bon = b
    HW.log(B.ID, string.format("Hof %d: Akte angelegt (Uebernahme): Kundenalter %d, Gutschrift %.1f, Eintraege %d, alter Punktwert %s",
        farmId, b.alter, b.gutschrift, #b.eintraege, tostring(st.score)))
    return b
end

-- Betriebseinnahmen je Monat: BankCredits Zaehlung ohne Bau-Zuschuesse und ohne Tierverkaeufe (die zaehlen netto
-- ueber das Jahr, A.lage). Sitzt der Haken auf BankCredits Zaehlung nicht (B.tierHaken), bleibt als Rueckfall der
-- Abzug der Tierkaeufe im Kaufmonat.
function A.einnahmen(st)
    local b = st.bon or {}
    local reihe = {}
    local netto = B.tierHaken or b.tierZaehlt
    for m, v in pairs(st.einnahmen or {}) do
        local ab = netto and ((b.tierVk or {})[m] or 0) or ((b.tier or {})[m] or 0)
        reihe[m] = math.max(0, v - ab - ((b.zuschuss or {})[m] or 0))
    end
    return reihe
end

local function summeVon(t, von, bis)
    local s = 0
    for m = von, bis do s = s + ((t or {})[m] or 0) end
    return s
end

-- Reihe fuer die Einstufung: Geld vom Hof plus Lohn als Fahrzeug
function A.reihe(st)
    local reihe = A.einnahmen(st)
    for m, v in pairs((st.bon or {}).sach or {}) do reihe[m] = (reihe[m] or 0) + v end
    return reihe
end

-- Umsatz der Monate von..bis: Reihe plus Tierhandel netto (Verkaeufe minus Kaeufe, mindestens 0) minus zugekaufte
-- Handelsware, nie unter 0
function A.netto(b, reihe, von, bis)
    local tier = math.max(0, summeVon(b.tierVk, von, bis) - summeVon(b.tier, von, bis))
    return math.max(0, summeVon(reihe, von, bis) + tier - summeVon(b.ware, von, bis))
end

-- erster Monat, zu dem es eine Zeile gibt (auch ohne Einnahmen)
local function ersterMonat(st)
    local erste = nil
    for _, t in ipairs({ st.einnahmen or {}, (st.bon or {}).sach or {} }) do
        for m in pairs(t) do
            if erste == nil or m < erste then erste = m end
        end
    end
    return erste
end

-- geglaetteter Jahresumsatz am Monatswechsel: Mittel der letzten zwei Jahre; im zweiten Jahr das kleinere aus den
-- letzten zwoelf Monaten und dem Jahresmittel. nil, solange kein volles Jahr bekannt ist.
function A.glatt(st, reihe, monat)
    local b, erste = st.bon, ersterMonat(st)
    if erste == nil then return nil end
    local n = math.min(24, monat - erste)
    if n >= 24 then return A.netto(b, reihe, monat - 24, monat - 1) / 2 end
    if n >= 12 then return math.min(A.netto(b, reihe, monat - 12, monat - 1), A.netto(b, reihe, monat - n, monat - 1) * 12 / n) end
    return nil
end

-- kalkulatorische Monatsrate eines Hofkredits: Annuitaet ueber die Norm-Laufzeit (auf Server und Spieler-PC gleich)
A.HK_NORM = 120
function A.hkRate(betrag, zins)
    return R.annuitaet(math.max(0, betrag or 0), math.max(0, zins or 0), A.HK_NORM)
end

-- S: Tierverkauf mitzaehlen (Haken an BankCredits Einkommenszaehlung, BankHaken.lua)
function A.tierverkauf(farmId, betrag)
    local st = B.farms[farmId]
    if st == nil or type(betrag) ~= "number" or betrag <= 0 then return end
    local b = A.von(farmId, st)
    local monat = HW.month()
    b.tierVk = b.tierVk or {}
    b.tierVk[monat] = (b.tierVk[monat] or 0) + betrag
    b.tierZaehlt = true
end

local function merke(farmId, feld, betrag)
    local st = B.farms[farmId]
    if st == nil or type(betrag) ~= "number" or betrag <= 0 then return false end
    local b = A.von(farmId, st)
    local monat = HW.month()
    b[feld] = b[feld] or {}
    b[feld][monat] = (b[feld][monat] or 0) + betrag
    return true
end

-- S: Bau-Zuschuss (steht in BankCredits Zaehlung, ist aber kein Umsatz)
function A.zuschuss(farmId, betrag) return merke(farmId, "zuschuss", betrag) end
-- S: Einnahme aus einem Auftrag
function A.auftrag(farmId, betrag) return merke(farmId, "auftrag", betrag) end
-- S: Lohn als Fahrzeug: zaehlt wie eine Auftragseinnahme, ohne Buchung
function A.sachEinnahme(farmId, betrag)
    if not merke(farmId, "sach", betrag) then return false end
    return A.auftrag(farmId, betrag)
end
-- S: zugekaufte Handelsware
function A.ware(farmId, betrag) return merke(farmId, "ware", betrag) end
-- S: laufende Betriebskosten
function A.kosten(farmId, betrag)
    if not merke(farmId, "kosten", betrag) then return false end
    local b = B.farms[farmId].bon
    if (b.kostenSeit or 0) <= 0 then b.kostenSeit = HW.month() end
    return true
end

-- Woher das Geld kommt: { auftrag = Anteil 0..1, auftragMonate = Monate mit Auftraegen (der letzten 12),
-- entwicklung = "mehr" | "gleich" | "weniger" | nil (noch kein Vorjahr) }
function A.herkunft(farmId, st)
    local b = A.von(farmId, st)
    local monat = HW.month()
    local reihe = A.reihe(st)
    local jetzt = A.netto(b, reihe, monat - 12, monat - 1)
    local auftrag, monate = 0, 0
    for m = monat - 12, monat - 1 do
        local v = (b.auftrag or {})[m] or 0
        auftrag = auftrag + v
        if v > 0 then monate = monate + 1 end
    end
    local entwicklung = nil
    local erste = ersterMonat(st)
    local n = erste ~= nil and math.min(12, monat - 12 - erste) or 0
    if n >= 6 then
        local alt = A.netto(b, reihe, monat - 24, monat - 13) * 12 / n
        if alt > 0 then
            local r = jetzt / alt
            entwicklung = r > 1.1 and "mehr" or (r < 0.9 and "weniger" or "gleich")
        end
    end
    local anteil = jetzt > 0 and math.min(1, auftrag / jetzt) or 0
    return { auftrag = anteil, auftragMonate = monate, entwicklung = entwicklung }
end

local function kuerzen(reihe, ab)
    for m in pairs(reihe) do
        if m < ab then reihe[m] = nil end
    end
end

local function liste(l, ab)
    local out = {}
    for _, m in ipairs(l or {}) do
        if m >= ab then out[#out + 1] = m end
    end
    return out
end

-- ------------------------------------------------------------------ Lage eines Hofs (Zahlen fuer die Pruefung)

-- Liefert l = { H, hkRest, vertraege, R, fgRoh, dispo, umsatz, umsatzAlt, einnahmeMonate, q }
function A.lage(farmId, st, mgr, monat)
    local b = A.von(farmId, st)
    local p = A.p()
    -- Der Hofkredit zaehlt mit einer kalkulatorischen Rate aus der RESTSCHULD (Norm-Laufzeit 120 Monate), nicht mit
    -- der tatsaechlichen Rate: Die haengt bei BankCredit an Kreditart und Laufzeit (endfaellig: nur Zinsen), und eine
    -- Sondertilgung senkt sie nicht (Durchsicht S1). So zaehlt die Schuld, und Abbauen oeffnet stufenlos.
    local H, hkRest, hkNeuRest, hkAnzahl = 0, 0, 0, 0
    local basis = B.basisZins(mgr)
    local vertraege = {}
    local ids, loans = {}, B.kredite(farmId, mgr ~= nil and mgr.repository or nil)
    for _, loan in pairs(loans) do
        if not loan.paidOff then ids[#ids + 1] = loan end
    end
    table.sort(ids, function(x, y) return (x.id or 0) < (y.id or 0) end)
    for _, loan in ipairs(ids) do
        local rest = loan.restAmount or 0
        hkRest = hkRest + rest
        hkAnzahl = hkAnzahl + 1
        H = H + A.hkRate(rest, tonumber(loan.interestRate) or basis)
        -- bei uns aufgenommene Hofkredite: der nicht durch Sicherheiten gedeckte Teil zaehlt wie bei Fahrzeugen
        local kr = (st.kredite or {})[loan.id]
        if type(kr) == "table" and kr.hk == 1 then
            hkNeuRest = hkNeuRest + rest
            local anfang = tonumber(loan.amount) or 0
            if anfang > 0 and (tonumber(kr.ungedeckt) or 0) > 0 then
                vertraege[#vertraege + 1] = { rest = kr.ungedeckt * math.min(1, rest / anfang), wert = 0, rate = 0, hk = true }
            end
        end
    end
    for _, f in ipairs(st.fz or {}) do
        local vehicle = (f.uid ~= nil and f.uid ~= "") and HW.vehicles.find(farmId, f.uid) or nil
        if f.gr == 1 then
            -- Startpaket: die Bank hat es selbst geschnuert - es zaehlt nur mit seiner (vollen) Rate, nicht als
            -- ungedeckte Schuld und nicht im Deckel
            vertraege[#vertraege + 1] = { rest = f.rest or 0, wert = (f.rest or 0) * 100 / p.sicherheitAnteil, rate = f.rate or 0, paket = true }
        else
            vertraege[#vertraege + 1] = { rest = f.rest or 0, wert = HW.vehicles.valueOf(vehicle), rate = f.rate or 0 }
        end
    end
    local maschinen = 0
    for _, f in ipairs(st.fz or {}) do
        if f.gr ~= 1 and f.gr ~= 2 and (f.rest or 0) > 0 then maschinen = maschinen + 1 end
    end
    local heute, summe = B.festgeldSumme(st), 0
    for m = monat - 5, monat do summe = summe + (b.fg[m] or 0) end
    -- Einnahmen ohne Tierverkaeufe; Tierhandel zaehlt nur netto ueber das Jahr (Verkaeufe minus Kaeufe, mindestens 0):
    -- Kaufen und gleich wieder verkaufen bringt so keinen Umsatz, auch nicht ueber die Monatsgrenze (Durchsicht S2).
    local reihe = A.reihe(st)
    local jahr1 = A.netto(b, reihe, monat - 12, monat - 1)
    local umsatz = math.max(jahr1, 0.5 * A.netto(b, reihe, monat - 24, monat - 1))
    local umsatzAlt = A.netto(b, reihe, monat - 24, monat - 13)
    -- Vorjahr auf ein volles Jahr gerechnet; unter sechs bekannten Monaten noch keines
    local erste, vorjahr = ersterMonat(st), nil
    local nAlt = erste ~= nil and math.min(12, monat - 12 - erste) or 0
    if nAlt >= 6 then vorjahr = umsatzAlt * 12 / nAlt end
    local hoch = A.glatt(st, reihe, monat) or 0
    for m, v in pairs(b.glatt or {}) do
        if m >= monat - 35 and m <= monat and v > hoch then hoch = v end
    end
    -- laufende Kosten der bekannten Monate
    local kostenMonate = 0
    if (b.kostenSeit or 0) > 0 then kostenMonate = math.max(0, math.min(12, monat - b.kostenSeit)) end
    local kosten, kostenEin = 0, 0
    if kostenMonate > 0 then
        kosten = summeVon(b.kosten, monat - kostenMonate, monat - 1)
        kostenEin = A.netto(b, reihe, monat - kostenMonate, monat - 1)
    end
    -- Quote aus den Kosten: Kosten gegen die Einnahmen DERSELBEN Monate, erst ab kostenAbMonaten bekannten Monaten
    local kqKosten, kqEin = nil, nil
    if kostenMonate >= p.kostenAbMonaten then kqKosten, kqEin = kosten, math.max(1, kostenEin) end
    -- DARLEHEN 1.2.0: alle Schulden des Hofs (Hofkredite, Finanzierungen, Startpaket, Restschuldplaene)
    -- nicht verbautes Bau-Darlehen nach Ablauf der Frist zaehlt wie eine Maschine auf Raten
    local zweckfremd = B.hk ~= nil and B.hk.zweckfremd(farmId, st) or 0
    local schulden, maschSchulden = hkRest, zweckfremd
    for _, f in ipairs(st.fz or {}) do
        schulden = schulden + (f.rest or 0)
        if (f.gr or 0) == 0 then maschSchulden = maschSchulden + (f.rest or 0) end
    end
    return {
        H = H, hkRest = hkRest, hkNeuRest = hkNeuRest, hkAnzahl = hkAnzahl, vertraege = vertraege, maschinen = maschinen, schulden = schulden, maschSchulden = maschSchulden,
        zweckfremd = zweckfremd,
        R = Q.ruecklage(heute, summe / 6, p), fgRoh = math.min(heute, summe / 6),
        dispo = (B.an("B3") and st.dispo.bewilligt) and (st.dispo.rahmen or 0) or 0,
        umsatz = umsatz, umsatzAlt = umsatzAlt, vorjahr = vorjahr, hoch = hoch,
        kosten = kosten, kostenEin = kostenEin, kostenMonate = kostenMonate,
        einnahmeMonate = Q.einnahmeMonate(st.einnahmen or {}, monat),
        q = Q.gewinnquote(b.gewinn, b.abUmsatz, p, kqKosten, kqEin),
    }, p
end

-- ------------------------------------------------------------------ Punkte, Note, Akte

local function beendetZahl(b, p)
    local n = 0
    for _, e in ipairs(b.beendet) do
        if Q.tilgRaten(e, p) >= p.tilgMinRaten then n = n + 1 end
    end
    return n
end

-- Saetze der Akte (Textschluessel), ohne Gewicht und Datum
function A.saetze(f, b, n, herkunft)
    local s = {}
    local function satz(key) s[#s + 1] = "hw_bank_akte_" .. key end
    for _, e in ipairs(b.eintraege) do
        if e.art == "k" then satz(e.t == nil and "kuendigung_offen" or "kuendigung")
        elseif e.art == "p" then satz("startpaket")
        elseif e.art == "z" then s[#s + 1] = "hw_bankv_akte_zweckbindung"
        else satz("rueckgabe") end
    end
    if b.abschluss ~= nil then
        satz("unterlagen")
        if type(b.gewinn) == "number" and b.gewinn > 0 then satz("gewinn") elseif type(b.gewinn) == "number" and b.gewinn < 0 then satz("verlust") end
    end
    if f.gespraech < 0 then satz("aufschub") end
    if f.abzug < 0 then satz("abzug") end
    if f.serie >= 8 then satz("serie_lang") elseif f.serie >= 3 then satz("serie") end
    if #b.beendet > 0 and f.beendet > 0 then satz("beendet") end      -- nur echte beendete Finanzierungen, nicht die Gutschrift der Uebernahme (Durchsicht M7)
    if f.gefangen > 0 then satz("gefangen") end
    if f.alter >= 4.5 then satz("alter") end
    if Q.vertrauen(n) >= 0.5 then satz("kennen") end
    if f.umsatz >= 4 then satz("waechst") elseif f.umsatz <= -3 then satz("sinkt") end
    if (f.kosten or 0) < 0 then satz("kosten") end
    if herkunft ~= nil and (herkunft.auftrag or 0) >= 0.25 and (herkunft.auftragMonate or 0) >= 6 then satz("lohnarbeit") end
    if f.stetig >= 1 then satz("stetig") end
    if f.konto <= -3 then satz("konto") end
    if f.vertraege <= -4 then satz("viele") end
    if f.ruecklage >= 2 then satz("ruecklage") end
    if f.hofkredit >= 2 then satz("hk_ab") elseif f.hofkredit <= -2 then satz("hk_auf") end
    if #s == 0 then satz("leer") end
    return s
end

-- die schwaechste Stelle (Schluessel fuer die Vorwarnung): ein greifender Deckel zuerst, sonst der groesste Abzug
function A.schwachstelle(f, deckelGrund, b)
    if deckelGrund ~= nil then return deckelGrund end
    local grund, tief = "sonst", 0
    for _, k in ipairs({ "umsatz", "kosten", "konto", "ertrag", "vertraege", "hofkredit", "unterlagen", "gespraech", "abzug" }) do
        if (f[k] or 0) < tief then grund, tief = k, f[k] end
    end
    if grund == "sonst" and #(b.eintraege or {}) > 0 then grund = "eintraege" end
    return grund
end

local function ruf(name, ...)
    if B.post == nil or type(B.post[name]) ~= "function" then return end
    local ok, err = pcall(B.post[name], ...)
    if not ok then HW.warnOnce("post:" .. name, "Bank: Brief '" .. name .. "' nicht geschrieben: " .. tostring(err)) end
end

-- Zutrauen: hoechste Sprosse der Leiter, fuer die die Bank eine normale Zusage gaebe (Neugeraet, Wert 85 %, Anzahlung
-- 30 % oder die Mindestanzahlung der Stufe, laengste Laufzeit, ohne Kulanz). Geprueft wie im Kauffenster, mit den
-- Schulden-Deckeln. 0 = nur ein kleines Geraet; nil = keine Aussage (neues Geschaeft abgeschaltet); unter 0 = zurzeit
-- nennt die Bank keinen Preis, der Wert sagt warum (A.ZUTRAUEN).
A.ZUTRAUEN = { eins = -1, gruenderjahr = -2, zweckfremd = -3 }
function A.zutrauen(farmId, st, mgr, b, l, p)
    if not B.an("B9") or B.finanz == nil then return nil end
    if A.sperre(st) then return 0 end
    if (l.zweckfremd or 0) > 0 then return A.ZUTRAUEN.zweckfremd end
    if B.gruender ~= nil then
        if B.gruender.nurEins(farmId, st, "fz", p) then return A.ZUTRAUEN.gruenderjahr end
        p = B.gruender.fuerMaschinen(farmId, st, p)
    end
    local q = l.q
    local stufe = b.stufe or 1
    if stufe >= 1 and (l.maschinen or 0) >= 1 and Q.deckelMax(l.umsatz, q, p) ~= nil and not p.mehrereMaschinen then
        -- mit der Halbzeit-Belohnung des Startpakets geht noch ein kleines Geraet
        if l.maschinen == 1 and B.darlehen ~= nil and B.darlehen.zweitesKlein(st) then return 0 end
        return A.ZUTRAUEN.eins
    end
    local pct = math.max(30, p.anzMin[stufe + 1])
    local monate = Q.laufzeitMax(stufe, false, p)
    local wertAnteil = B.cfg("B6", "bon_wertAnnahme") or 85
    local index = HW.index()
    for i = #p.zutrauen, 1, -1 do
        local preis = HW.preis(p.zutrauen[i], index)
        local r = Q.pruefe({
            preis = preis, pct = pct, monate = monate, gebraucht = false, wertNeu = preis * wertAnteil / 100,
            stufe = stufe, n = b.n, sperre = false, mahnStufe = st.mahn ~= nil and st.mahn.stufe or 0,
            auswegZahl = p.auswegJahr, basisZins = B.basisZins(mgr) or 3.5,
            H = l.H, vertraege = l.vertraege, maschinen = l.maschinen, R = l.R, dispo = l.dispo, umsatz = l.umsatz, q = q,
            schulden = l.schulden, maschSchulden = l.maschSchulden, deckelStufe = A.deckelStufe(b),
            z1 = 0, z2 = 1, anzahlungen = {}, laufzeiten = {},
        }, p)
        if r.art == "zusage" and not r.ausweg and not r.kulanz then return preis end
    end
    return 0
end

-- Stufe fuer die Schulden-Deckel: wer dauernd im Minus ist oder mehr ausgibt als einnimmt, gilt dort eine Stufe tiefer
function A.deckelStufe(b)
    local s = b.stufe or 1
    if s > 1 and b.schwach then s = s - 1 end
    return s
end

-- ------------------------------------------------------------------ Laufende Einnahmen (Aufstiegsregel)

-- Kommt genug laufendes Geld fuer den Aufstieg auf die Stufe ziel? Monate vor b.laufAb (seit dann merkt sich die Akte,
-- ob jemand gespielt hat) gelten als gespielt, damit alte Staende weiterrechnen.
function A.laufend(st, b, monat, ziel, p)
    -- Tierverkaeufe gehoeren dazu, abzueglich der Tierkaeufe davor: erst wenn der Einkauf wieder drin ist, zaehlt der Rest
    local reihe, offen = A.reihe(st), 0
    for m = monat - 24, monat - 1 do
        local rest = ((b.tierVk or {})[m] or 0) - ((b.tier or {})[m] or 0) - offen
        offen = math.max(0, -rest)
        if rest > 0 then reihe[m] = (reihe[m] or 0) + rest end
    end
    local gespielt = {}
    for m = monat - 12, monat - 1 do
        gespielt[m] = b.laufAb == nil or m < b.laufAb or (b.gespielt or {})[m] == true
    end
    return Q.laufend(reihe, gespielt, monat, ziel, p, HW.monthOfYear)
end

-- ------------------------------------------------------------------ Bis zur naechsten Stufe

local function standWort(anteil)
    if anteil >= 0.75 then return "hw_bank_weg_fast" end
    if anteil >= 0.4 then return "hw_bank_weg_halb" end
    return "hw_bank_weg_anfang"
end

local WEG_MAX = 4

-- Was fehlt zur naechsten Stufe? Jede Bedingung prueft Q.noteRoh selbst (alles andere auf "erfuellt" gesetzt), damit
-- die Anzeige nie etwas anderes sagt als die Berechnung. l = A.lage, minus = Minusmonate. Liefert Liste { k, w } mit
-- hoechstens WEG_MAX Zeilen oder nil (beste Stufe).
function A.weg(st, b, l, p, minus, kostenUeber, monat)
    local s = (b.stufe or 1) + 1
    if s > 4 then return nil end
    local function reicht(n, alter, zahl, lage) return Q.noteRoh(n, alter, zahl, p, lage) >= s end
    local zeilen = {}
    local function zeile(k, erfuellt, anteil, wort)
        zeilen[#zeilen + 1] = { k = k, ok = erfuellt or nil,
            w = erfuellt and "hw_bank_weg_geschafft" or wort or standWort(anteil or 0) }
    end
    -- Einnahmen (nach einem Abstieg wegen zu wenig Einnahmen muessen sie erst wieder steigen)
    local min = ({ [2] = p.minSolide, [3] = p.minGut, [4] = p.minTop })[s]
    local tal = b.tal ~= nil and math.max(b.tal.umsatz, 12000) * p.talErholung / 100 or nil
    if min ~= nil or tal ~= nil then
        local soll = math.max(min or 0, tal or 0)
        zeile("einnahmen", tal == nil and reicht(100, 100000, 100000, { umsatz = l.umsatz, stufe = b.stufe }), l.umsatz / math.max(1, soll))
    end
    if p.laufAn == 1 and monat ~= nil then
        local ja = A.laufend(st, b, monat, s, p)
        zeile("laufend", ja, 0, "hw_bank_weg_laufend_nein")
        if ja then zeilen[#zeilen].w = "hw_bank_weg_laufend_ja" end
    end
    local alter = p.alter[s + 1] or 0
    if alter > 0 then
        local rest = math.max(0, alter - (b.alter or 0))
        zeile("zeit", reicht(100, b.alter, 100000), nil, { key = rest == 1 and "hw_bank_weg_monat" or "hw_bank_weg_monate", rest })
    end
    if not reicht(100, 100000, 0) or (s == 4 and (p.topBraucht or 0) > 0) then
        zeile("finanzierung", reicht(100, 100000, beendetZahl(b, p)), 0)
    end
    local kontoOk = reicht(100, 100000, 100000, { kontoMinus = minus })
    if not kontoOk or s >= 3 then
        local zuViel = minus - (p.kontoSperre - 1)
        zeile("konto", kontoOk, zuViel <= 2 and 0.75 or (zuViel <= 4 and 0.5 or 0))
    end
    if not reicht(100, 100000, 100000, { kostenUeber = kostenUeber, kostenLang = (b.kostenLang or 0) >= p.kostenLang }) then
        zeile("kosten", false, 0)
    end
    -- der Gesamteindruck (die Punkte): nur, solange er noch nicht reicht
    if not reicht(b.n, 100000, 100000) then
        local von, bis = p.schwellen[s], p.schwellen[s + 1]
        zeile("eindruck", false, (b.n - von) / math.max(1, bis - von))
        local voll = p.serieMax / math.max(0.01, p.seriePlus)
        if A.sperre(st) then
            zeile("raten", false, 0)
        elseif (b.serie or 0) < voll and (l.H > 0 or #(st.fz or {}) > 0) then
            zeile("raten", false, (b.serie or 0) / voll)
        end
    end
    -- zu viele Zeilen: Erfuelltes faellt zuerst weg, von hinten
    for i = #zeilen, 1, -1 do
        if #zeilen > WEG_MAX and zeilen[i].ok then table.remove(zeilen, i) end
    end
    while #zeilen > WEG_MAX do table.remove(zeilen) end
    return zeilen
end

-- Abschnitt auf der Seite "Einstufung der Bank"
function A.zeilenWeg(st)
    local weg = st.bon ~= nil and st.bon.weg or nil
    if type(weg) ~= "table" or #weg == 0 then return {} end
    local zeilen = { { text = "hw_bank_k_weg", kopf = true } }
    for _, z in ipairs(weg) do zeilen[#zeilen + 1] = { text = "hw_bank_weg_" .. z.k, w = z.w, stil = z.ok and "ok" or nil } end
    local alle = true
    for _, z in ipairs(weg) do
        alle = alle and z.ok == true
        if z.k == "laufend" and not z.ok then zeilen[#zeilen + 1] = { text = "hw_bank_weg_laufend_hilfe" } end
    end
    if alle then zeilen[#zeilen + 1] = { text = "hw_bank_weg_bald", stil = "ok" } end
    return zeilen
end

-- Punkte, Note, Tendenz, Akte und Hofkredit-Luft neu rechnen. wechsel = am Monatswechsel (nur dann steigt die Note,
-- und nur dann faellt sie aus wirtschaftlichen Gruenden).
function A.rechne(farmId, st, mgr, monat, wechsel)
    local b = A.von(farmId, st)
    local l, p = A.lage(farmId, st, mgr, monat)
    local ungedeckt, raten = Q.bestand(l.vertraege, p)
    local minus, ueber = 0, 0
    for _, wert in pairs(b.konto) do
        if wert >= 1 then minus = minus + 1 end
        if wert >= 2 then ueber = ueber + 1 end
    end
    local hkAlt = nil
    for m = monat - 12, monat - 3 do
        if hkAlt == nil and b.hk[m] ~= nil then hkAlt = b.hk[m] end
    end
    local akte = {
        alter = b.alter, alterPunkte = math.max(0, b.alter - (b.ruht or 0)), serie = b.serie, beendet = b.beendet, gutschrift = b.gutschrift, eintraege = b.eintraege,
        umsatz = l.umsatz, umsatzAlt = l.vorjahr, vorjahrOffen = l.vorjahr == nil, hoch = l.hoch, q = l.q,
        kosten = l.kosten, kostenEin = l.kostenEin, kostenMonate = l.kostenMonate, kontoMinus = minus, kontoUeber = ueber,
        neueVertraege = #liste(b.vertraege, monat - 11), ruecklageRoh = l.fgRoh, raten = l.H + raten,
        hkRest = l.hkRest, hkRestAlt = hkAlt, einnahmeMonate = l.einnahmeMonate,
        abschluss = b.abschluss, gewinn = b.gewinn, gespraech = b.gespraech, abzug = b.abzug,
        dispoVoll = (b.dv or 0) >= 3, steuerOffen = b.steuerAlt == true,
    }
    local n, f = Q.punkte(akte, p)
    if n ~= n then
        HW.warnOnce("bonnan:" .. tostring(farmId), string.format("Bank: Punkte fuer Hof %d nicht berechenbar - es gilt 50", farmId))
        n = 50
    end
    local roh, deckelGrund = Q.noteRoh(n, b.alter, beendetZahl(b, p), p,
        { umsatz = l.umsatz, stufe = b.stufe, kontoMinus = minus, kostenUeber = Q.kostenUeber(akte),
            kostenLang = (b.kostenLang or 0) >= p.kostenLang })
    if not B.an("B6") then n, roh, deckelGrund = 50, 2, nil end        -- Einstufung abgeschaltet: jeder Hof gilt als "solide"
    b.deckelGrund = deckelGrund
    -- unabhaengig davon, ob der Noten-Deckel gegriffen hat (sonst wuerde nur der bessere Hof bestraft)
    b.schwach = B.an("B6") and (minus >= p.kontoSperre or Q.kostenUeber(akte)) or nil
    -- nach einem Abstieg wegen zu wenig Einnahmen erst wieder hoch, wenn sie auch wieder steigen
    if b.tal ~= nil then
        if wechsel then b.tal.umsatz = math.min(b.tal.umsatz, l.umsatz) end
        if l.umsatz >= math.max(b.tal.umsatz, 12000) * p.talErholung / 100 or (b.stufe or 0) >= b.tal.stufe then
            b.tal = nil
        elseif b.stufe ~= nil then
            roh = math.min(roh, b.stufe)
        end
    end
    local sofort = b.vorfall == true or (st.mahn ~= nil and (st.mahn.stufe or 0) >= 4)
        or (B.darlehen ~= nil and B.darlehen.insolvent(st) == true)
    local alt = b.stufe
    -- ohne einen benennbaren schwachen Punkt keine Rueckstufung: faellt nur der Bonus fuers Wachsen weg, bleibt ein
    -- gleichbleibend guter Hof, wo er ist
    if alt ~= nil and roh < alt and not sofort and A.schwachstelle(f, deckelGrund, b) == "sonst" then roh = alt end
    -- aufsteigen nur mit laufenden Einnahmen; der Zaehler fuer den Aufstieg bleibt dabei stehen
    b.bremse = nil
    local stehen = nil
    if p.laufAn == 1 and B.an("B6") and alt ~= nil and roh > alt and not A.laufend(st, b, monat, alt + 1, p) then
        b.bremse, stehen, roh = "laufend", b.zaehler, alt
    end
    if alt == nil then
        b.stufe, b.zaehler, b.abZaehler = roh, 0, 0
    elseif wechsel or (sofort and roh < alt) then
        local z
        b.stufe, z = Q.noteSchritt(alt, roh, { auf = b.zaehler, ab = b.abZaehler, abMonat = b.abMonat }, monat, p, sofort)
        b.zaehler, b.abZaehler, b.abMonat = stehen or z.auf, z.ab, z.abMonat
        if roh >= alt then
            b.warnung = nil
        elseif not sofort then
            local grund = A.schwachstelle(f, deckelGrund, b)
            if z.ab == 1 then
                -- erster von drei Monaten: die Bank warnt (hoechstens ein Brief je sechs Monate)
                b.warnung = grund
                if b.warnMonat == nil or monat - b.warnMonat >= p.vorwarnAbstand then
                    b.warnMonat = monat
                    ruf("vorwarnung", farmId, st, grund)
                end
            elseif b.stufe < alt then
                if b.tal == nil and (grund == "umsatz" or grund == "einnahmen" or grund == "ertrag")
                    and (l.hoch or 0) > 0 and l.umsatz < 0.85 * l.hoch then
                    b.tal = { stufe = alt, umsatz = l.umsatz }
                end
            end
        end
    end
    if wechsel or (sofort and alt ~= nil and roh < alt) then b.vorfall = nil end
    b.n = n
    if wechsel then
        b.nReihe[monat] = n
        kuerzen(b.nReihe, monat - 6)
        b.tendenz = Q.tendenz(n, b.nReihe[monat - 3])
    end
    b.saetze = A.saetze(f, b, n, A.herkunft(farmId, st))
    b.weg = B.an("B6") and b.stufe ~= nil and A.weg(st, b, l, p, minus, Q.kostenUeber(akte), monat) or nil
    local ue, sockel = Q.ueberschuss(l.umsatz, l.q, p)
    local lage = { H = l.H, F = raten, U = ungedeckt, R = l.R, ue = ue, dispo = l.dispo }
    b.hkLuft = A.sperre(st) and 0 or Q.hofkreditLuft(lage, b.stufe, p)
    -- wenig nachgewiesene Einnahmen: auch ein neuer Hofkredit bleibt klein (Durchsicht S1: der Deckel galt dort nicht)
    local deckel = Q.deckelMax(l.umsatz, l.q, p)
    if deckel ~= nil then
        deckel = math.max(deckel, B.gruender.boden(farmId, st, p) or 0)
        local restFz = 0
        for _, v in ipairs(l.vertraege) do
            if not v.hk and not v.paket then restFz = restFz + (v.rest or 0) end
        end
        b.hkLuft = math.min(b.hkLuft, math.floor(A.hkRate(math.max(0, deckel - restFz - l.hkRest + l.R), B.basisZins(mgr))))
    end
    b.hkStatus = Q.hofkreditStatus(b.hkLuft, ue)
    -- DARLEHEN 1.2.0: ist der Gesamtschulden-Deckel voll, ist auch kein Spielraum da
    if Q.schuldenPlatz(l.umsatz, A.deckelStufe(b), l.schulden, p, B.gruender.boden(farmId, st, p), l.R) < p.hkMin then b.hkStatus = "zu" end
    -- zweckfremdes Geld offen: auch kein neues Darlehen und kein Aufstocken
    if (l.zweckfremd or 0) > 0 then b.hkLuft, b.hkStatus = 0, "zu" end
    b.zutrauen = A.zutrauen(farmId, st, mgr, b, l, p)
    if wechsel and b.zutrauen ~= nil and b.zutrauen >= 0 then      -- ohne Preis (unter 0) gibt es keinen Brief
        local neu = b.zutrauen
        if b.zutrauenAlt == nil or (neu < b.zutrauenAlt and #liste(b.vertraege, monat - 1) > 0) then
            b.zutrauenAlt = neu         -- weniger, weil der Hof gerade selbst etwas finanziert hat: das ist kein Brief wert
        elseif neu ~= b.zutrauenAlt then
            local zuletzt = (b.sprossen or {})[neu]
            if zuletzt == nil or monat - zuletzt >= p.sprosseAbstand then
                b.sprossen = b.sprossen or {}
                b.sprossen[neu] = monat
                ruf("sprosse", farmId, st, b.zutrauenAlt, neu)
                b.zutrauenAlt = neu
            end
        end
    end
    return b, l, p, { A = Q.auslastung(lage, p), ue = ue, sockel = sockel, faktoren = f }
end

-- S: nach einer Aktion der Bank (vor dem Senden des Zustands)
function A.auffrischen(farmId)
    local st = B.farms[farmId]
    local mgr = B.manager()
    if st == nil or mgr == nil then return end
    A.rechne(farmId, st, mgr, HW.month(), false)
end

-- ------------------------------------------------------------------ Ereignisse

-- neuer Vertrag (Finanzierung, kleines Geschaeft, neuer Hofkredit)
function A.vertrag(farmId, st, ausweg)
    local b = A.von(farmId, st)
    local monat = HW.month()
    b.vertraege[#b.vertraege + 1] = monat
    if ausweg then b.ausweg[#b.ausweg + 1] = monat end
end

-- kleine Geschaefte der letzten 12 Spielmonate
function A.auswegZahl(farmId, st)
    return #liste(A.von(farmId, st).ausweg, HW.month() - 11)
end

-- eine Finanzierung ist sauber beendet (abbezahlt, abgeloest, mit Abloesung verkauft)
function A.beendet(farmId, st, f)
    local b = A.von(farmId, st)
    local p = A.p()
    local e = { betrag = f.betrag or 0, raten = f.gezahlt or 0, monat = HW.month(), monate = f.monate }
    b.beendet[#b.beendet + 1] = e
    while #b.beendet > 30 do table.remove(b.beendet, 1) end
    if Q.tilgRaten(e, p) >= p.tilgMinRaten then
        for _, e in ipairs(b.eintraege) do
            if e.t ~= nil and not e.gefangen then
                e.gefangen = true
                HW.log(B.ID, string.format("Hof %d: nach einem Eintrag wieder eine Finanzierung sauber beendet ('hat sich gefangen')", farmId))
                break
            end
        end
    end
end

-- die Bank hat gekuendigt (ein Fahrzeug geholt): EIN Eintrag je Kette, die Serie beginnt neu
function A.kuendigung(farmId, st)
    local b = A.von(farmId, st)
    b.serie, b.vorfall = 0, true
    for _, e in ipairs(b.eintraege) do
        if e.art == "k" and e.t == nil then return end
    end
    local p = A.p()
    b.eintraege[#b.eintraege + 1] = { art = "k", gewicht = p.gewichtKuendigung, frist = p.fristKuendigung, gefangen = false,
        seit = HW.month() }
    HW.log(B.ID, string.format("Hof %d: Eintrag in der Akte: Kuendigung", farmId))
end

-- Startpaket verfehlt (oder Insolvenz): Eintrag, der ueber "monate" aktive Monate verblasst
function A.paketEintrag(farmId, st, monate)
    local b = A.von(farmId, st)
    b.serie, b.vorfall = 0, true
    b.eintraege[#b.eintraege + 1] = { art = "p", gewicht = A.p().gewichtKuendigung, frist = monate, t = 0, gefangen = false }
    HW.log(B.ID, string.format("Hof %d: Eintrag in der Akte: Startpaket", farmId))
end

-- freiwillige Rueckgabe eines Fahrzeugs: leichter Eintrag, erledigt (verblasst ab sofort)
function A.rueckgabe(farmId, st)
    local b = A.von(farmId, st)
    local p = A.p()
    b.eintraege[#b.eintraege + 1] = { art = "r", gewicht = p.gewichtRueckgabe, frist = p.fristRueckgabe, t = 0, gefangen = false }
    b.vorfall = true
end

-- Bankgespraech (Tilgungspause oder Streckung): kostet wenig Ansehen, verblasst. Wer frueh redet (noch nichts offen,
-- keine Mahnung), zahlt nur die Haelfte.
function A.gespraech(farmId, st)
    local b = A.von(farmId, st)
    local offen = B.verzug.rueckSumme(st) > 0 or B.verzug.stufe(st) > 0
    b.gespraech = b.gespraech or {}
    b.gespraech[#b.gespraech + 1] = { t = 0, frueh = not offen or nil }
end

-- Stuetzt sich ein laufender Vertrag auf das Festgeld (ohne die Ruecklage haette die Bank abgelehnt)? Dann bleibt es
-- gebunden: kein vorzeitiges Aufloesen, bei Faelligkeit verlaengert es sich.
function A.gebunden(st)
    for _, f in ipairs(st.fz or {}) do
        if (f.brauchte or 0) == 1 and (f.rest or 0) > 0 and (f.plan or 0) ~= 1 then return true end
    end
    return false
end

-- Festgeld vorzeitig aufgeloest, auf das sich die Bank bei einem jungen Vertrag gestuetzt hat
function A.abzug(farmId, st)
    local monat = HW.month()
    for _, f in ipairs(st.fz or {}) do
        if (f.brauchte or 0) == 1 and monat - (f.start or 0) < 12 then
            A.von(farmId, st).abzug = 0
            HW.log(B.ID, string.format("Hof %d: Ruecklage abgezogen, auf die sich die Bank bei Finanzierung %d gestuetzt hat", farmId, f.id))
            return true
        end
    end
    return false
end

-- S: war im laufenden Monat jemand vom Hof online? (Merker aus dem Minutenlauf oder gerade verbunden)
function A.online(farmId)
    for _, f in ipairs(HW.net.connectedFarms()) do
        if f == farmId then return true end
    end
    -- das Spiel fuehrt die verbundenen Mitglieder je Hof selbst (farm.activeUsers, Recherche 20.12.2026)
    local n = 0
    pcall(function() n = #g_farmManager:getFarmById(farmId).activeUsers end)
    return n > 0
end

function A.aktivMonat(farmId, st)
    local b = A.von(farmId, st)
    local aktiv = b.aktiv == true or A.online(farmId)
    b.aktiv = false
    return aktiv
end

-- S, jede Minute: Merker "Hof war online" und kleinster Kontostand des Monats
function A.minute()
    if not HW.isServer() then return end
    for farmId, st in pairs(B.farms) do
        if st.bon ~= nil then
            if A.online(farmId) then st.bon.aktiv = true end
            local stand = B.kontostand(farmId)
            if st.bon.tief == nil or stand < st.bon.tief then st.bon.tief = stand end
        end
    end
end

-- S: Tierkauf merken (Belastungs-Filter des Kerns; veraendert den Betrag nicht)
function A.tierkauf(farmId, betrag)
    local st = B.farms[farmId]
    if st == nil or type(betrag) ~= "number" then return nil end
    local b = A.von(farmId, st)
    local monat = HW.month()
    b.tier[monat] = (b.tier[monat] or 0) + math.max(0, -betrag)
    return nil
end

-- ------------------------------------------------------------------ Monatslauf (nach allen Buchungen des Monats)

function A.monat(farmId, st, mgr, monat, aktiv)
    local b = A.von(farmId, st)
    local stand = B.kontostand(farmId)
    local l = A.lage(farmId, st, mgr, monat)
    -- fuer Q.laufend: ab wann und in welchen Monaten gespielt wurde
    b.laufAb = b.laufAb or monat
    b.gespielt = b.gespielt or {}
    if aktiv then b.gespielt[monat - 1] = true end
    kuerzen(b.gespielt, monat - 24)
    if aktiv then
        b.alter = b.alter + 1
        if st.gruend ~= nil then
            st.gruend.aktiv = st.gruend.aktiv + 1
            pcall(B.gruender.erinnern, farmId, st)
        end
        -- ein Jahr ohne jede Einnahme: die Alterspunkte wachsen nicht weiter
        if b.alter > 12 and A.netto(b, A.reihe(st), monat - 12, monat - 1) <= 0 then b.ruht = (b.ruht or 0) + 1 end
        -- Kosten ueber den Einnahmen: seit wann? (Die erste Feststellung deckt schon zwoelf Monate ab.)
        if Q.kostenUeber(l) then
            b.kostenLang = (b.kostenLang or 0) == 0 and 12 or math.min(999, b.kostenLang + 1)
        else
            b.kostenLang = 0
        end
        local rueckstand = A.sperre(st)
        if (l.H > 0 or #(st.fz or {}) > 0) and not rueckstand then b.serie = b.serie + 1 end
        -- Eintraege: offen, solange der Verzug besteht; danach verblassen sie mit jedem aktiven Monat
        local bleibt = {}
        for _, e in ipairs(b.eintraege) do
            if e.t == nil then
                if e.art == "z" then
                    -- Zweckbindung: verblasst erst, wenn das Geld verbaut oder zurueckgezahlt ist
                    if (l.zweckfremd or 0) <= 0 then e.t = 0 end
                elseif not rueckstand then
                    e.t = 0
                    -- schnell wieder ausgeglichen: die Kuendigung verblasst frueher
                    local p = A.p()
                    if e.art == "k" and e.seit ~= nil and monat - e.seit <= p.kurzMonate then
                        e.frist = math.min(e.frist, p.fristKuendigungKurz)
                    end
                end
            else
                e.t = e.t + 1
            end
            if e.t == nil or e.t < e.frist then bleibt[#bleibt + 1] = e end
        end
        b.eintraege = bleibt
        local gs = {}
        for _, g in ipairs(b.gespraech or {}) do
            g.t = (g.t or 0) + 1
            if g.t < 12 then gs[#gs + 1] = g end
        end
        b.gespraech = gs
        if b.abzug ~= nil then
            b.abzug = b.abzug + 1
            if b.abzug >= 12 then b.abzug = nil end
        end
        -- Kontofuehrung des abgelaufenen Monats
        local tief = math.min(b.tief or stand, stand)
        local wert = 0
        if tief < 0 then wert = (l.dispo > 0 and -tief <= l.dispo) and 1 or 2 end
        b.konto[monat - 1] = wert
        local monate = {}
        for m in pairs(b.konto) do monate[#monate + 1] = m end
        table.sort(monate)
        for i = 1, #monate - 12 do b.konto[monate[i]] = nil end
    end
    -- Dispo dauernd ausgeschoepft: Kontotief ueber 80 % des Rahmens in Folge
    local tiefst = math.min(b.tief or stand, stand)
    if l.dispo > 0 and tiefst < -0.8 * l.dispo then b.dv = (b.dv or 0) + 1 else b.dv = 0 end
    -- Steuerbescheid: offen ist er erst, wenn er nach seinem Zahlmonat noch nicht bezahlt ist
    local bescheid = B.steuerZeile(farmId)
    if bescheid == nil then
        b.steuerFaellig, b.steuerAlt = nil, nil
    elseif b.steuerFaellig == nil then
        b.steuerFaellig = bescheid.monat
    elseif monat > b.steuerFaellig then
        b.steuerAlt = true
    end
    b.tief = nil
    b.fg[monat] = B.festgeldSumme(st)
    b.hk[monat] = round(l.hkRest)
    kuerzen(b.fg, monat - 6)
    kuerzen(b.hk, monat - 13)
    kuerzen(b.tier, monat - 25)
    if b.tierVk ~= nil then kuerzen(b.tierVk, monat - 25) end
    -- ab jetzt sind die laufenden Kosten jedes Monats bekannt (auch wenn es keine gab)
    if (b.kostenSeit or 0) <= 0 then b.kostenSeit = monat end
    for _, feld in ipairs({ "kosten", "ware", "zuschuss", "sach", "auftrag" }) do kuerzen(b[feld] or {}, monat - 25) end
    local glatt = A.glatt(st, A.reihe(st), monat)
    b.glatt[monat] = glatt ~= nil and round(glatt) or nil
    kuerzen(b.glatt, monat - 35)
    b.vertraege = liste(b.vertraege, monat - 12)
    b.ausweg = liste(b.ausweg, monat - 12)
    local _, _, p, x = A.rechne(farmId, st, mgr, monat, true)
    HW.log(B.ID, string.format("Hof %d: Einstufung %s (Tendenz %s), Punkte %.1f, Kundenalter %d%s, Serie %d, Umsatz %d%s, Auslastung %.0f %%, Hofkredit-Spielraum %s%s",
        farmId, Q.NOTEN[b.stufe + 1], b.tendenz, b.n, b.alter, aktiv and "" or " (Monat ohne Spieler)", b.serie, round(l.umsatz),
        x.sockel and " (Einnahmen tragen den Sockel nicht)" or "", x.A == math.huge and 999 or x.A * 100, b.hkStatus, b.bremse ~= nil and ", bremse=" .. b.bremse or ""))
end

-- ------------------------------------------------------------------ Anzeige

local STIL = { [0] = "rot", [1] = "warn", [3] = "ok", [4] = "ok" }
local TENDENZ_STIL = { steigt = "ok", faellt = "warn" }
local HK_STIL = { frei = "ok", eng = "warn", zu = "rot" }

-- Zeilen "Einstufung der Bank": Ueberschriften, links Bezeichnung, rechts Wert (farbig nach Lage), ein Satz was
-- hilft, die Saetze der Akte. Keine Punkte und keine Grenzen.
function A.zeilen(farmId)
    local zeilen = {}
    local st = B.farms[farmId]
    if st == nil or not B.an("B6") then return zeilen end
    local b = st.bon
    if b == nil or b.stufe == nil then return zeilen end
    local tendenz, hk = b.tendenz or "haelt", b.hkStatus or "zu"
    zeilen[#zeilen + 1] = { text = "hw_bank_k_einstufung", kopf = true }
    zeilen[#zeilen + 1] = { text = "hw_bank_row_note", a = "hw_bank_note_" .. b.stufe, w = "hw_bank_note_" .. b.stufe, stil = STIL[b.stufe] }
    if b.stufe == 3 then
        local p = A.p()
        if beendetZahl(b, p) < p.topBraucht then
            zeilen[#zeilen + 1] = { text = { key = "hw_bank_row_top_fehlt", p.tilgFrueh } }
        end
    end
    zeilen[#zeilen + 1] = { text = "hw_bank_row_tendenz", w = "hw_bank_tendenz_" .. tendenz, stil = TENDENZ_STIL[tendenz] }
    zeilen[#zeilen + 1] = { text = "hw_bank_row_hk", w = "hw_bank_w_hk_" .. hk, stil = HK_STIL[hk] }
    -- was jetzt hilft
    if A.sperre(st) then
        zeilen[#zeilen + 1] = { text = "hw_bank_row_zahlungen", w = "hw_bank_w_offen", stil = "rot" }
        zeilen[#zeilen + 1] = { text = "hw_bank_row_sonder" }
    elseif b.stufe <= 2 then
        zeilen[#zeilen + 1] = { text = "hw_bank_row_hilft" }
    elseif hk == "zu" then
        zeilen[#zeilen + 1] = { text = "hw_bank_row_hk_hilft" }
    end
    zeilen[#zeilen + 1] = { text = "hw_bank_k_akte", kopf = true }
    local schon = {}
    for _, key in ipairs(b.saetze or {}) do
        if not schon[key] then zeilen[#zeilen + 1] = { text = key } end
        schon[key] = true
    end
    -- was der Steuerberater ueber die Bank sagt
    local mgr = B.manager()
    if mgr ~= nil then
        local sb = B.post.auskunft(farmId, st, mgr)
        if #sb > 0 then
            zeilen[#zeilen + 1] = { text = "hw_bank_k_sb", kopf = true }
            for _, z in ipairs(sb) do zeilen[#zeilen + 1] = z end
        end
    end
    return zeilen
end

-- ------------------------------------------------------------------ Speichern und Laden

function A.save(xml, key, st)
    if type(st.bon) == "table" then setXMLString(xml, key .. "#bon", HW.codec.encode(st.bon)) end
end

function A.load(xml, key, st)
    local text = getXMLString(xml, key .. "#bon")
    local b = type(text) == "string" and HW.codec.decode(text) or nil
    if type(b) ~= "table" or type(b.alter) ~= "number" then
        st.bon = nil        -- alter Stand: wird beim ersten Zugriff uebernommen
        st.bonKaputt = type(text) == "string" and text ~= "" or nil
        return
    end
    local neu = A.neu()
    for k, v in pairs(neu) do
        if b[k] == nil or type(b[k]) ~= type(v) then b[k] = v end
    end
    if b.saat == 0 then b.saat = wuerfeln() end
    st.bon = b
end

-- ------------------------------------------------------------------ Testhilfen (nur Admin, Reiter Verwaltung)
-- Setzen fuer den eigenen Hof eine Testlage, damit sich in einer Sitzung auch die hoeheren Stufen ansehen lassen.
-- Jede Benutzung steht im Server-Log. NUR auf einer Spielstand-Kopie verwenden.

-- "einnahmen": 12 Monate gute Einnahmen eintragen (je Aufruf 20.000 im Monat mehr, hoechstens 100.000)
function A.testEinnahmen(farmId, st)
    local b = A.von(farmId, st)
    local monat = HW.month()
    -- die echte Reihe einmal sichern: "zurueck" spielt sie wieder ein (Durchsicht M2)
    if st.testEinnahmen == nil then
        st.testEinnahmen = {}
        for m, v in pairs(st.einnahmen) do st.testEinnahmen[m] = v end
    end
    local je = math.min(100000, ((st.einnahmen[monat - 1] or 0) >= 20000 and (st.einnahmen[monat - 1] + 20000)) or 20000)
    for m = monat - 12, monat - 1 do st.einnahmen[m] = je end
    HW.log(B.ID, string.format("TEST: Hof %d: 12 Monate Einnahmen von je %d eingetragen", farmId, je))
    return string.format("TESTHILFE: 12 Monate mit je %d Einnahmen eingetragen.", je)
end

-- "alter": Kundenalter und puenktliche Serie um 12 aktive Monate vor, dazu eine sauber beendete Finanzierung
function A.testAlter(farmId, st)
    local b = A.von(farmId, st)
    b.alter, b.serie = b.alter + 12, b.serie + 12
    if st.gruend ~= nil then st.gruend.aktiv = st.gruend.aktiv + 12 end      -- damit ist auch das Gruenderjahr vorbei
    b.beendet[#b.beendet + 1] = { betrag = 40000, raten = 24, monat = HW.month() }
    for _, e in ipairs(b.eintraege) do
        if e.t ~= nil then e.t = e.t + 12 end
    end
    HW.log(B.ID, string.format("TEST: Hof %d: Kundenalter +12 (jetzt %d), Serie +12, eine beendete Finanzierung eingetragen", farmId, b.alter))
    return "TESTHILFE: Die Bank kennt dich jetzt ein Jahr laenger, mit einer sauber beendeten Finanzierung."
end

-- "monat": Einstufung so rechnen, als waere ein Monatswechsel gewesen (die Note steigt sonst erst nach zwei Monatswechseln)
-- Fuehrt eine Testhilfe aus und schreibt danach die Briefe, die auch ein Monatswechsel schriebe (neue Akte-Saetze,
-- Wechsel der Einstufung) - sonst sieht der Tester in der Bankpost nichts von dem, was er eingetragen hat.
function A.mitBrief(farmId, st, mgr, fn)
    local b = A.von(farmId, st)
    local vorher = { stufe = b.stufe, saetze = b.saetze }
    local text = fn()
    A.rechne(farmId, st, mgr, HW.month(), false)
    B.post.monat(farmId, st, mgr, HW.month(), vorher, {})
    return text
end

-- Warum bewegt sich die Einstufung nicht? In Worten, ohne Zahlen der Bank.
function A.warumNicht(b, p)
    local pot = 0
    for s2 = 1, 4 do
        if b.n >= p.schwellen[s2 + 1] then pot = s2 end
    end
    if pot > b.stufe then
        if b.alter < p.alter[b.stufe + 2] then
            return " Die Punkte reichen schon fuer eine bessere Einstufung, aber die Bank kennt dich erst kurz: Druecke im Eintrag 'Hof besser aussehen lassen' auch 'Ein Jahr laenger Kunde sein', dann hier noch einmal 'Einstufung pruefen'."
        end
        if pot >= 4 and #b.beendet == 0 then
            return " Fuer die beste Einstufung fehlt noch ein sauber beendeter Kredit: 'Ein Jahr laenger Kunde sein' traegt einen ein."
        end
        if b.deckelGrund ~= nil then
            return " Die Punkte reichen, aber Jahresumsatz, Konto oder laufende Kosten lassen die bessere Einstufung noch nicht zu."
        end
        return " Die bessere Einstufung kommt, sobald sie zwei Monatswechsel in Folge erreicht ist."
    end
    if b.stufe < 4 then
        return " Es fehlen noch Punkte: gute Einnahmen eintragen und laenger Kunde sein."
    end
    return ""
end

function A.testNote(farmId, st, mgr)
    local b = A.von(farmId, st)
    local vorher = { stufe = b.stufe, saetze = b.saetze }
    A.rechne(farmId, st, mgr, HW.month(), true)
    A.rechne(farmId, st, mgr, HW.month(), true)
    -- dieselben Briefe wie am Monatswechsel (Durchsicht M8)
    B.post.monat(farmId, st, mgr, HW.month(), vorher, {})
    HW.log(B.ID, string.format("TEST: Hof %d: Einstufung neu gerechnet: %s (Punkte %.1f)", farmId, Q.NOTEN[b.stufe + 1], b.n))
    return "TESTHILFE: Einstufung neu gerechnet." .. A.warumNicht(b, A.p())
end

-- "jahr": das Jahresgespraech jetzt fuehren, ohne bis Januar zu warten
function A.testJahr(farmId, st, mgr)
    local b = A.von(farmId, st)
    b.jahr = nil
    B.post.jahr(farmId, st, mgr, HW.month())
    HW.log(B.ID, string.format("TEST: Hof %d: Jahresgespraech jetzt gefuehrt", farmId))
    return "TESTHILFE: Das Jahresgespraech ist gefuehrt - siehe das Fenster und die Bankpost."
end

-- "zurueck": Testlage zuruecknehmen (Akte neu aus dem Stand uebernehmen, Rueckstaende und Mahnstufe loeschen)
function A.testZurueck(farmId, st)
    -- echte Einnahmen wieder einspielen, Akte neu uebernehmen, alles aus den Tests loeschen (Durchsicht M2)
    if st.testEinnahmen ~= nil then
        st.einnahmen, st.testEinnahmen = st.testEinnahmen, nil
    end
    st.bon = nil
    for _, f in ipairs(st.fz or {}) do
        f.rueck = 0
        if f.pfand == 1 then f.pfand = 0 end
    end
    st.mahn.stufe = 0
    local b = A.von(farmId, st)
    b.eintraege = {}
    st.dispo.antragMonat, st.dispo.sperrBis, st.dispo.bewilligt, st.dispo.rahmen, st.dispo.neu = -1, 0, false, 0, nil
    HW.log(B.ID, string.format("TEST: Hof %d: Testlage zurueckgenommen (Einnahmen, Akte, Rueckstaende, Mahnstufe, Dispo)", farmId))
    return "TESTHILFE: Testlage zurueckgenommen. Nicht zurueck kommen: ein abgeholtes oder zurueckgegebenes Fahrzeug und eine Restschuld daraus."
end
