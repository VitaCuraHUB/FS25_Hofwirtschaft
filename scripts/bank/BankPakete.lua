-- FS25_Hofwirtschaft - Bank: die Startpakete als reine Daten (Mechanik: BankDarlehen.lua und Nachbarn).
-- ERZEUGT von tools/pakete.py aus tools/pakete.json - hier nichts von Hand aendern.
-- Geld in Euro vor Preisniveau, Monate = aktive Monate. Kriterium: allein = Zahl fuer einen Spieler allein.
-- Paket ohne frei = true ist noch nicht freigegeben (Fenster: "kommt spaeter"; Schalter bon_grAlle fuer Tests).

local B = HWBank

B.GRUENDER_REGELN = {
    fenster = 3,
    messMonate = 3,
    einnahmenMonate = 12,
    standardMaschinen = 52000,
    standardDarlehen = 50000,
    pfandAnrechnung = 50,
    neuanfangGeld = 25000,
    neuanfangAkte = 24,
    hoechstFaktor = 2,
}

B.PAKETE = {
    {
        id = "klein",
        betrag = 150000,
        sofort = 100,
        zins = 2,
        pause = 12,
        laufzeit = 120,
        frist = 12,
        strafe = 40000,
        geschenk = 20000,
        gebuehrHalb = 20000,
        gebuehrSpaet = 40000,
        frei = true,
        etappen = {
            alle = {
                {
                    id = "stichtag",
                    nach = 12,
                    frueh = false,
                    auszahlung = 0,
                    k = {
                        { id = "maschinenNetto", wert = 150000, allein = 150000 },
                        { id = "einnahmen", wert = 60000, allein = 30000 },
                    },
                    nachfrist = { monate = 6, ab = 80 },
                    geschafft = { { art = "schuldErlass", betrag = 20000 } },
                    verfehlt = {
                        { art = "strafe", betrag = 40000, raten = 12 },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                    },
                    unter50 = {
                        { art = "strafe", betrag = 40000, raten = 12 },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                        { art = "rueckzahlplan", anteilRestschuld = 25, monate = 12 },
                    },
                },
            },
        },
    },
    {
        id = "mittel",
        betrag = 300000,
        sofort = 60,
        zins = 2,
        pause = 12,
        laufzeit = 120,
        frist = 24,
        strafe = 90000,
        geschenk = 45000,
        gebuehrHalb = 45000,
        gebuehrSpaet = 90000,
        frei = true,
        schwerpunkte = { "acker", "milch", "tiere", "fabrik" },
        etappen = {
            acker = {
                {
                    id = "startnachweis",
                    nach = 30,
                    frueh = true,
                    auszahlung = 40,
                    k = { { id = "hektarEigen", wert = 2 } },
                },
                {
                    id = "stichtag",
                    nach = 24,
                    frueh = false,
                    auszahlung = 0,
                    k = {
                        { id = "hektarEigen", wert = 4, allein = 3 },
                        { id = "einnahmen", wert = 80000, allein = 40000 },
                    },
                    nachfrist = { monate = 6, ab = 80 },
                    geschafft = { { art = "schuldErlass", betrag = 45000 } },
                    verfehlt = {
                        { art = "strafe", betrag = 90000, raten = 12 },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                    },
                    unter50 = {
                        { art = "strafe", betrag = 90000, raten = 12 },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                        { art = "rueckzahlplan", anteilRestschuld = 25, monate = 12 },
                    },
                },
            },
            milch = {
                {
                    id = "startnachweis",
                    nach = 30,
                    frueh = true,
                    auszahlung = 40,
                    k = { { id = "staelle", wert = 1, tier = { "COW" } } },
                },
                {
                    id = "stichtag",
                    nach = 24,
                    frueh = false,
                    auszahlung = 0,
                    k = {
                        { id = "tiere", wert = 70, allein = 70, tier = { "COW" } },
                        { id = "einnahmen", wert = 180000, allein = 160000 },
                    },
                    nachfrist = { monate = 6, ab = 80 },
                    geschafft = { { art = "schuldErlass", betrag = 45000 } },
                    verfehlt = {
                        { art = "strafe", betrag = 90000, raten = 12 },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                    },
                    unter50 = {
                        { art = "strafe", betrag = 90000, raten = 12 },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                        { art = "rueckzahlplan", anteilRestschuld = 25, monate = 12 },
                    },
                },
            },
            tiere = {
                {
                    id = "startnachweis",
                    nach = 30,
                    frueh = true,
                    auszahlung = 40,
                    k = { { id = "staelle", wert = 1, tier = { "PIG", "SHEEP", "CHICKEN" } } },
                },
                {
                    id = "stichtag",
                    nach = 24,
                    frueh = false,
                    auszahlung = 0,
                    k = {
                        { id = "tiere", wert = 80, allein = 80, tier = { "PIG", "SHEEP" } },
                        { id = "einnahmen", wert = 180000, allein = 165000 },
                    },
                    nachfrist = { monate = 6, ab = 80 },
                    geschafft = { { art = "schuldErlass", betrag = 45000 } },
                    verfehlt = {
                        { art = "strafe", betrag = 90000, raten = 12 },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                    },
                    unter50 = {
                        { art = "strafe", betrag = 90000, raten = 12 },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                        { art = "rueckzahlplan", anteilRestschuld = 25, monate = 12 },
                    },
                },
            },
            fabrik = {
                {
                    id = "startnachweis",
                    nach = 30,
                    frueh = true,
                    auszahlung = 40,
                    k = { { id = "fabrikenBesitz", wert = 1 } },
                },
                {
                    id = "stichtag",
                    nach = 24,
                    frueh = false,
                    auszahlung = 0,
                    k = {
                        { id = "fabrikenBesitz", wert = 1, allein = 1 },
                        { id = "einnahmen", wert = 170000, allein = 150000, quelle = "produkte" },
                    },
                    nachfrist = { monate = 6, ab = 80 },
                    geschafft = { { art = "schuldErlass", betrag = 45000 } },
                    verfehlt = {
                        { art = "strafe", betrag = 90000, raten = 12 },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                    },
                    unter50 = {
                        { art = "strafe", betrag = 90000, raten = 12 },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                        { art = "rueckzahlplan", anteilRestschuld = 25, monate = 12 },
                    },
                },
            },
        },
    },
    {
        id = "gross",
        betrag = 500000,
        sofort = 60,
        zins = 2,
        pause = 12,
        laufzeit = 180,
        frist = 36,
        strafe = 150000,
        geschenk = 80000,
        gebuehrHalb = 75000,
        gebuehrSpaet = 150000,
        frei = false,
        schwerpunkte = { "milch", "tiere", "fabrik" },
        etappen = {
            milch = {
                {
                    id = "startnachweis",
                    nach = 42,
                    frueh = true,
                    auszahlung = 40,
                    k = { { id = "staelle", wert = 1, tier = { "COW" } } },
                },
                {
                    id = "jahrespruefung",
                    nach = 24,
                    frueh = false,
                    auszahlung = 0,
                    k = { { id = "einnahmen", wert = 320000, allein = 300000 } },
                    verfehlt = { { art = "zins", plus = 2 } },
                },
                {
                    id = "stichtag",
                    nach = 36,
                    frueh = false,
                    auszahlung = 0,
                    k = {
                        { id = "tiere", wert = 150, allein = 150, tier = { "COW" } },
                        { id = "einnahmen", wert = 400000, allein = 380000 },
                    },
                    nachfrist = { monate = 6, ab = 80 },
                    geschafft = { { art = "schuldErlass", betrag = 80000 } },
                    verfehlt = {
                        { art = "strafe", betrag = 150000, raten = 12 },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                    },
                    unter50 = {
                        { art = "strafe", betrag = 150000, raten = 12 },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                        { art = "rueckzahlplan", anteilRestschuld = 100, monate = 24 },
                    },
                },
            },
            tiere = {
                {
                    id = "startnachweis",
                    nach = 42,
                    frueh = true,
                    auszahlung = 40,
                    k = { { id = "staelle", wert = 1, tier = { "PIG", "SHEEP", "CHICKEN" } } },
                },
                {
                    id = "jahrespruefung",
                    nach = 24,
                    frueh = false,
                    auszahlung = 0,
                    k = { { id = "einnahmen", wert = 280000, allein = 260000 } },
                    verfehlt = { { art = "zins", plus = 2 } },
                },
                {
                    id = "stichtag",
                    nach = 36,
                    frueh = false,
                    auszahlung = 0,
                    k = {
                        { id = "tiere", wert = 200, allein = 200, tier = { "PIG", "SHEEP" } },
                        { id = "einnahmen", wert = 360000, allein = 330000 },
                    },
                    nachfrist = { monate = 6, ab = 80 },
                    geschafft = { { art = "schuldErlass", betrag = 80000 } },
                    verfehlt = {
                        { art = "strafe", betrag = 150000, raten = 12 },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                    },
                    unter50 = {
                        { art = "strafe", betrag = 150000, raten = 12 },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                        { art = "rueckzahlplan", anteilRestschuld = 100, monate = 24 },
                    },
                },
            },
            fabrik = {
                {
                    id = "startnachweis",
                    nach = 42,
                    frueh = true,
                    auszahlung = 40,
                    k = { { id = "fabrikenBesitz", wert = 1 } },
                },
                {
                    id = "jahrespruefung",
                    nach = 24,
                    frueh = false,
                    auszahlung = 0,
                    k = { { id = "einnahmen", wert = 250000, allein = 220000, quelle = "produkte" } },
                    verfehlt = { { art = "zins", plus = 2 } },
                },
                {
                    id = "stichtag",
                    nach = 36,
                    frueh = false,
                    auszahlung = 0,
                    k = {
                        { id = "fabrikenBesitz", wert = 2, allein = 2 },
                        { id = "einnahmen", wert = 340000, allein = 300000, quelle = "produkte" },
                    },
                    nachfrist = { monate = 6, ab = 80 },
                    geschafft = { { art = "schuldErlass", betrag = 80000 } },
                    verfehlt = {
                        { art = "strafe", betrag = 150000, raten = 12 },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                    },
                    unter50 = {
                        { art = "strafe", betrag = 150000, raten = 12 },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                        { art = "rueckzahlplan", anteilRestschuld = 100, monate = 24 },
                    },
                },
            },
        },
    },
}
