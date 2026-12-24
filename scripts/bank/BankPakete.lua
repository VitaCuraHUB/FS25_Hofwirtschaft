-- FS25_Hofwirtschaft - Bank: die Pakete des Gruenderdarlehens als reine Daten (Mechanik: BankDarlehen.lua).
-- VORLAEUFIG: Ziele, Strafen und Betraege kommen aus einer Recherche nach; nur diese Datei wird dann geaendert.
-- Paket:  id, betrag, sofort (Prozent sofort), zins (Auf- oder Abschlag zum Basiszins), pause, laufzeit (Monate),
--         schwerpunkte (Liste zur Wahl, nil = ohne), etappen[schwerpunkt oder "alle"] = { Etappe, ... }
-- Etappe: nach (aktive Monate), frueh (gilt, sobald erfuellt), k = { bis zu drei Kriterien },
--         ok = { auszahlung = Prozent vom Betrag, zins = Aenderung in Prozentpunkten },
--         nein = { Folgen }, nachfrist = { monate, ab = Prozent jedes Kriteriums }
-- Kriterium: { id, wert, art = Tierart, quelle = Umsatzquelle, ohneFinanzierte = true }
-- Folge:  { art = "strafe", betrag } | { art = "zins", plus } | { art = "sperre" }
--         | { art = "faellig", anteil } | { art = "verwertung", anteil }      (anteil = Prozent der Restschuld)

local B = HWBank

local function etappen(frist, strafe, start, ziel, umsatz)
    return {
        -- zweiter Teil, sobald der Schwerpunkt sichtbar begonnen ist
        { nach = frist + 6, frueh = true, k = { start }, ok = { auszahlung = 40 } },
        { nach = frist, k = { ziel, umsatz }, ok = { zins = -1 }, nein = { { art = "strafe", betrag = strafe }, { art = "sperre" } },
            nachfrist = { monate = 6, ab = 80 } },
    }
end

local function je(frist, strafe, i)
    local function w(a, b) return i == 1 and a or b end
    local function umsatz(a, b, quelle) return { id = "umsatz", quelle = quelle, wert = w(a, b) } end
    return {
        acker = etappen(frist, strafe, { id = "hektar", wert = w(2, 4) }, { id = "hektar", wert = w(5, 10) }, umsatz(120000, 220000)),
        milch = etappen(frist, strafe, { id = "staelle", art = "COW", wert = 1 }, { id = "tiere", art = "COW", wert = w(35, 80) },
            umsatz(110000, 200000)),
        tiere = etappen(frist, strafe, { id = "staelle", art = "KLEIN", wert = 1 }, { id = "tierpunkte", wert = w(80, 200) },
            umsatz(110000, 200000)),
        verarbeitung = etappen(frist, strafe, { id = "fabrikenBesitz", wert = 1 }, { id = "fabriken", wert = w(2, 4) },
            umsatz(30000, 80000, "produkte")),
        lohn = etappen(frist, strafe, { id = "auftraege", wert = w(8, 15) }, { id = "auftraege", wert = w(35, 80) },
            umsatz(100000, 180000)),
    }
end

local SCHWERPUNKTE = { "acker", "milch", "tiere", "verarbeitung", "lohn" }

B.PAKETE = {
    { id = "klein", betrag = 150000, sofort = 100, zins = 2.0, pause = 12, laufzeit = 120,
        etappen = { alle = {
            { nach = 12, k = { { id = "maschinen", wert = 150000 } }, nein = { { art = "strafe", betrag = 25000 } },
                nachfrist = { monate = 6, ab = 80 } },
        } } },
    { id = "mittel", betrag = 300000, sofort = 60, zins = 2.0, pause = 12, laufzeit = 120,
        schwerpunkte = SCHWERPUNKTE, etappen = je(24, 50000, 1) },
    { id = "gross", betrag = 500000, sofort = 60, zins = 2.0, pause = 12, laufzeit = 180,
        schwerpunkte = SCHWERPUNKTE, etappen = je(36, 100000, 2) },
}
