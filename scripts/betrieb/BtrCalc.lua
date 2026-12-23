-- FS25_Hofwirtschaft - Betrieb (btr): REINE Rechenlogik. Kein Zugriff aufs Spiel, kein HW.*, kein Zufall
-- (Zufallswerte kommen als Zahl oder als Funktion rng() in [0,1) von aussen). Alles ASCII, Lua 5.1 und Luau.
-- Alle Euro-Werte sind Ganzzahlen. Die Startwerte stehen als Einstellungen in HWBetrieb.lua und sind NICHT
-- am Spiel geeicht (siehe ABGABE-btr.md, Abschnitt Eichung).

BtrCalc = {}
local C = BtrCalc

-- ------------------------------------------------------------------ Hilfen

function C.rund(x)
    if x >= 0 then return math.floor(x + 0.5) end
    return -math.floor(-x + 0.5)
end

local function clamp(v, lo, hi)
    if lo ~= nil and v < lo then v = lo end
    if hi ~= nil and v > hi then v = hi end
    return v
end
C.clamp = clamp

-- ------------------------------------------------------------------ V2 Helferlohn

-- Gesamtfaktor auf den Grundlohn des Spiels: Einstellung (Start 2,0) mal Preisniveau (V4)
function C.lohnFaktor(einstellung, index)
    return einstellung * (index or 1)
end

-- betrag: der vom Spiel gebuchte Lohn (negativ = Kosten). Liefert Betrag mit Faktor und den Aufschlag.
function C.lohnMitFaktor(betrag, faktor)
    local neu = betrag * faktor
    return neu, neu - betrag
end

-- Nebenkosten (Sozialabgaben usw.) als Prozent des Monatslohns, ganze Euro, positiv
function C.nebenkosten(lohnSumme, prozent)
    if lohnSumme == nil or lohnSumme <= 0 then return 0 end
    return C.rund(lohnSumme * (prozent or 0) / 100)
end

-- geschaetzte Stunden aus dem Grundlohn (ohne Faktor) und dem Grundlohn je Stunde
function C.stunden(grundlohnSumme, grundlohnStunde)
    if grundlohnStunde == nil or grundlohnStunde <= 0 or grundlohnSumme == nil or grundlohnSumme <= 0 then return 0 end
    return grundlohnSumme / grundlohnStunde
end

function C.lohnAmpel(summe, hinweisGrenze)
    if hinweisGrenze == nil or hinweisGrenze <= 0 then return "gruen" end
    if summe >= hinweisGrenze then return "rot" end
    if summe >= hinweisGrenze * 0.7 then return "gelb" end
    return "gruen"
end

-- ------------------------------------------------------------------ V1 Versicherung: Pakete und Praemie

C.PAKETE = { "keine", "basis", "voll" }
C.DECKUNG = {
    keine = {},
    basis = { maschine = true },
    voll = { maschine = true, hagel = true, tier = true, sturm = true },
}

function C.istPaket(name)
    return C.DECKUNG[name] ~= nil
end

function C.gedeckt(paket, typ)
    local d = C.DECKUNG[paket]
    return d ~= nil and d[typ] == true
end

-- Schadenfreiheitsrabatt: je schadenfreiem Jahr eine Klasse hoeher (bis sfMax); ein regulierter Schaden
-- kostet zwei Klassen. Ohne Versicherung im Vorjahr bleibt die Klasse stehen.
function C.sfNeu(klasse, hattePaket, hatteSchaden, sfMax)
    klasse = klasse or 0
    if not hattePaket then return klasse end
    if hatteSchaden then return math.max(0, klasse - 2) end
    return math.min(sfMax or 5, klasse + 1)
end

-- Gesamtrabatt 0..0.6 aus Schadenfreiheit und bestandener HU
function C.rabatt(sfKlasse, huBonus, s)
    local sf = math.min(sfKlasse or 0, s.sfMax) * s.sfProKlasse / 100
    local hu = huBonus and (s.huRabatt / 100) or 0
    return clamp(sf + hu, 0, 0.6)
end

-- p = { flottenwert, hektar, tiere, sfKlasse, huBonus, index }
-- s = { maschPromille, minBasis, hagelHa, tierProTier, sfProKlasse, sfMax, huRabatt }
-- Liefert gesamt, maschinenTeil, sachTeil (alle Ganzzahlen, gesamt = masch + sach)
function C.jahrespraemie(paket, p, s)
    if paket == nil or paket == "keine" or not C.istPaket(paket) then return 0, 0, 0 end
    local index = p.index or 1
    local mfaktor = 1 - C.rabatt(p.sfKlasse, p.huBonus, s)
    local masch = math.max(s.minBasis, (p.flottenwert or 0) * s.maschPromille / 1000)
    local sach = 0
    if C.gedeckt(paket, "hagel") then sach = sach + (p.hektar or 0) * s.hagelHa end
    if C.gedeckt(paket, "tier") then sach = sach + (p.tiere or 0) * s.tierProTier end
    local m = C.rund(masch * index * mfaktor)
    local sa = C.rund(sach * index * mfaktor)
    return m + sa, m, sa
end

-- Jahresbetrag in n gleiche Raten (Ganzzahlen, Rest in den ersten Raten). Liefert Liste.
function C.raten(jahrBetrag, n)
    local liste = {}
    if n == nil or n <= 0 then return liste end
    local basis = math.floor(jahrBetrag / n)
    local rest = jahrBetrag - basis * n
    for i = 1, n do
        liste[i] = basis + ((i <= rest) and 1 or 0)
    end
    return liste
end

-- Beginn mitten im Jahr: nur die Restmonate (inkl. laufender Monat) werden berechnet
function C.anteilig(jahrBetrag, restMonate)
    restMonate = clamp(restMonate or 12, 0, 12)
    return C.rund(jahrBetrag * restMonate / 12)
end

-- Restmonate bis Jahresende, wenn die Versicherung im Kalendermonat moy (1..12) beginnt: Dezember = 1
function C.restMonate(moy)
    return 13 - clamp(moy, 1, 12)
end

-- ------------------------------------------------------------------ V5 Skonto (Stufe 1)

-- Jahresvorauszahlung: netto, ersparnis
function C.skonto(betrag, prozent)
    local netto = C.rund(betrag * (1 - (prozent or 0) / 100))
    return netto, betrag - netto
end

-- ------------------------------------------------------------------ V1 Schadensereignisse

-- Erstattung = Schaden minus Selbstbehalt (nie negativ), nur wenn das Paket die Art deckt
function C.erstattung(paket, typ, schaden, selbstbehalt)
    if not C.gedeckt(paket, typ) then return 0 end
    return math.max(0, C.rund(schaden - (selbstbehalt or 0)))
end

function C.selbstbehalt(paket, s, index)
    local sb = (paket == "voll") and s.selbstbehaltVoll or s.selbstbehaltBasis
    return HW.preis(sb, index or 1)
end

-- Hagel: Geldschaden je ha bestellter Flaeche, Deckel; beides mit Preisniveau
function C.hagelSchaden(ha, jeHa, deckel, index)
    if ha == nil or ha <= 0 then return 0 end
    index = index or 1
    return math.min(C.rund(ha * jeHa * index), HW.preis(deckel, index))
end

-- Tier: Tierarztrechnung je Tier, Deckel
function C.tierSchaden(anzahl, jeTier, deckel, index)
    if anzahl == nil or anzahl <= 0 then return 0 end
    index = index or 1
    return math.min(C.rund(anzahl * jeTier * index), HW.preis(deckel, index))
end

-- Kalendermonate (1..12) mit stehender Frucht: April bis September
function C.hagelMonat(moy)
    return moy >= 4 and moy <= 9
end

-- z = { intro, monat, sperreEnde, letzter, abstand, mahnstufe }
-- Liefert true oder false, Grund. Takt: hoechstens 1 Ereignis je `abstand` Monate; keines in der
-- Einfuehrungsphase und bis `sperreEnde`; keines bei Mahnstufe >= 2.
function C.ereignisErlaubt(z)
    if z.intro then return false, "einfuehrung" end
    if z.sperreEnde ~= nil and z.monat < z.sperreEnde then return false, "sperre" end
    if z.letzter ~= nil and z.monat - z.letzter < (z.abstand or 3) then return false, "takt" end
    if (z.mahnstufe or 0) >= 2 then return false, "mahnstufe" end
    return true
end

C.GEWICHT = { maschine = 50, hagel = 25, tier = 25 }
C.ARTEN = { "maschine", "hagel", "tier" }

-- Wuerfelt ein Ereignis. verfuegbar = { maschine=bool, hagel=bool, tier=bool }, chancePct 0..100,
-- rng() in [0,1). Liefert die Art oder nil (kein Ereignis in diesem Monat). Zwei Zuege aus rng.
function C.ereignisWahl(verfuegbar, chancePct, rng)
    local summe = 0
    for _, a in ipairs(C.ARTEN) do
        if verfuegbar[a] then summe = summe + C.GEWICHT[a] end
    end
    if summe <= 0 then return nil end
    if rng() * 100 >= (chancePct or 0) then return nil end
    local x = rng() * summe
    for _, a in ipairs(C.ARTEN) do
        if verfuegbar[a] then
            if x < C.GEWICHT[a] then return a end
            x = x - C.GEWICHT[a]
        end
    end
    return C.ARTEN[1]
end

-- Schadenssprung am Fahrzeug: aktuell 0..1, Sprung zwischen minPct und maxPct (Prozentpunkte).
-- Liefert neuen Wert (hoechstens 1) und den tatsaechlichen Sprung.
function C.schadenssprung(aktuell, minPct, maxPct, zufall)
    aktuell = aktuell or 0
    local sprung = (minPct + (maxPct - minPct) * zufall) / 100
    local neu = math.min(1, aktuell + sprung)
    return neu, neu - aktuell
end

-- HU-frei nach regulierter Auszahlung: Monat, bis zu dem das Fahrzeug von der HU-Pflicht befreit ist
function C.huFreiBis(monat, monate)
    return monat + (monate or 2)
end

-- ------------------------------------------------------------------ V3 Feldpacht

-- wie FieldLeasing: price * (prozentProJahr/100) / 12 (FieldLeasingManager:getPriceMultiplier)
function C.pachtMonat(farmlandPreis, prozentProJahr)
    return farmlandPreis * ((prozentProJahr / 100) / 12)
end

-- Pachtland zaehlt bei der Bank nicht als Sicherheit: Abzug vom Sicherheitenwert. wert nie unter 0.
function C.sicherheitenOhnePacht(wert, summePachtPreise, liquiditaetFarmland)
    local abzug = (summePachtPreise or 0) * (liquiditaetFarmland or 0)
    return math.max(0, wert - abzug), abzug
end

-- Jahresvorauszahlung der Pacht: monatsSumme (unabgerundet) mal 12, abzueglich Skonto
function C.pachtJahrVorab(monatsSumme, skontoPct)
    local brutto = C.rund(monatsSumme * 12)
    local netto, ersparnis = C.skonto(brutto, skontoPct)
    return netto, ersparnis, brutto
end

-- Filter fuer die monatliche Pacht von FieldLeasing in einem vorausbezahlten Jahr:
-- gedeckt = monatlicher Betrag, der schon bezahlt ist; schonFrei = in diesem Monat schon erlassen;
-- betrag = die Belastung (positiv). Liefert den noch zu zahlenden Betrag und den erlassenen Teil.
function C.pachtErlass(gedeckt, schonFrei, betrag)
    local rest = math.max(0, (gedeckt or 0) - (schonFrei or 0))
    local erlass = math.min(rest, betrag)
    return betrag - erlass, erlass
end

-- ------------------------------------------------------------------ V4 Inflation

-- Jahresrate in Prozent: Grundwert plus/minus Schwankung, im Band min..max, auf 0,1 gerundet.
-- zufall in [0,1)
function C.inflationsrate(basis, schwankung, zufall, minP, maxP)
    local r = basis + (zufall * 2 - 1) * (schwankung or 0)
    r = clamp(r, minP or 0, maxP or 4)
    return math.floor(r * 10 + 0.5) / 10
end

-- neues Preisniveau, auf vier Stellen
function C.neuerIndex(index, ratePct)
    return math.floor(index * (1 + ratePct / 100) * 10000 + 0.5) / 10000
end

-- Prozentzahl fuer Texte: "2,0" (Komma, eine Stelle)
function C.prozentText(p)
    local s = string.format("%.1f", p)
    return (string.gsub(s, "%.", ","))
end

-- Leitzins-Anzeige (BankCredit-Satz in Prozent, zwei Stellen) als Text: "3,75"
function C.zinsText(p)
    local s = string.format("%.2f", p)
    return (string.gsub(s, "%.", ","))
end

-- Geldbetrag fuer Texte: ganze Euro mit Punkt als Tausendertrenner, z. B. 12340 -> "12.340"
function C.eur(n)
    n = C.rund(n or 0)
    local neg = n < 0
    local s = tostring(math.abs(n))
    local out = s
    while true do
        local neu, k = string.gsub(out, "^(%d+)(%d%d%d)", "%1.%2")
        out = neu
        if k == 0 then break end
    end
    return (neg and "-" or "") .. out
end

-- Zahl mit einer Nachkommastelle und Komma: 12.5 -> "12,5"
function C.dezimal(x)
    return (string.gsub(string.format("%.1f", x or 0), "%.", ","))
end
