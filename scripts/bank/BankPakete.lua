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
    insolvenzMonate = 36,
    insolvenzFreibetrag = 5000,
    insolvenzAnteil = 50,
}

B.PAKETE = {
    {
        id = "klein",
        betrag = 150000,
        zins = 2,
        pause = 12,
        laufzeit = 120,
        frist = 12,
        geschenk = 20000,
        gebuehrHalb = 30000,
        frei = true,
        waehle = 1,
        liste = { { id = "maschinenNetto", wert = 150000, allein = 150000 } },
        etappen = {
            alle = {
                {
                    id = "stichtag",
                    nach = 12,
                    k = { { id = "einnahmen", wert = 90000, allein = 45000 } },
                    nachfrist = { monate = 6, ab = 80 },
                    geschafft = { { art = "schuldErlass", betrag = 20000 } },
                    verfehlt = {
                        {
                            art = "strafe",
                            betrag = 60000,
                            anteilBestesEinnahmenJahr = 50,
                            hoechstens = 90000,
                            raten = 12,
                        },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                    },
                    unter50 = {
                        {
                            art = "strafe",
                            betrag = 60000,
                            anteilBestesEinnahmenJahr = 50,
                            hoechstens = 90000,
                            raten = 12,
                        },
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
        zins = 2,
        pause = 12,
        laufzeit = 120,
        frist = 24,
        geschenk = 45000,
        gebuehrHalb = 70000,
        frei = true,
        schwerpunkte = { "acker", "milch", "tiere", "fabrik" },
        waehle = 1,
        liste = {
            { id = "hektarEigen", wert = 5, allein = 3 },
            { id = "tiere", wert = 70, allein = 70, tier = { "COW" } },
            { id = "tiere", wert = 80, allein = 80, tier = { "PIG", "SHEEP" } },
            { id = "fabrikenBesitz", wert = 1, allein = 1 },
        },
        etappen = {
            acker = {
                {
                    id = "stichtag",
                    nach = 24,
                    k = { { id = "einnahmen", wert = 120000, allein = 65000 } },
                    nachfrist = { monate = 6, ab = 80 },
                    geschafft = { { art = "schuldErlass", betrag = 45000 } },
                    verfehlt = {
                        {
                            art = "strafe",
                            betrag = 140000,
                            anteilBestesEinnahmenJahr = 50,
                            hoechstens = 200000,
                            raten = 12,
                        },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                    },
                    unter50 = {
                        {
                            art = "strafe",
                            betrag = 140000,
                            anteilBestesEinnahmenJahr = 50,
                            hoechstens = 200000,
                            raten = 12,
                        },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                        { art = "rueckzahlplan", anteilRestschuld = 25, monate = 12 },
                    },
                },
            },
            milch = {
                {
                    id = "stichtag",
                    nach = 24,
                    k = { { id = "einnahmen", wert = 220000, allein = 180000 } },
                    nachfrist = { monate = 6, ab = 80 },
                    geschafft = { { art = "schuldErlass", betrag = 45000 } },
                    verfehlt = {
                        {
                            art = "strafe",
                            betrag = 140000,
                            anteilBestesEinnahmenJahr = 50,
                            hoechstens = 200000,
                            raten = 12,
                        },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                    },
                    unter50 = {
                        {
                            art = "strafe",
                            betrag = 140000,
                            anteilBestesEinnahmenJahr = 50,
                            hoechstens = 200000,
                            raten = 12,
                        },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                        { art = "rueckzahlplan", anteilRestschuld = 25, monate = 12 },
                    },
                },
            },
            tiere = {
                {
                    id = "stichtag",
                    nach = 24,
                    k = { { id = "einnahmen", wert = 250000, allein = 190000 } },
                    nachfrist = { monate = 6, ab = 80 },
                    geschafft = { { art = "schuldErlass", betrag = 45000 } },
                    verfehlt = {
                        {
                            art = "strafe",
                            betrag = 140000,
                            anteilBestesEinnahmenJahr = 50,
                            hoechstens = 200000,
                            raten = 12,
                        },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                    },
                    unter50 = {
                        {
                            art = "strafe",
                            betrag = 140000,
                            anteilBestesEinnahmenJahr = 50,
                            hoechstens = 200000,
                            raten = 12,
                        },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                        { art = "rueckzahlplan", anteilRestschuld = 25, monate = 12 },
                    },
                },
            },
            fabrik = {
                {
                    id = "stichtag",
                    nach = 24,
                    k = { { id = "einnahmen", wert = 200000, allein = 170000, quelle = "produkte" } },
                    nachfrist = { monate = 6, ab = 80 },
                    geschafft = { { art = "schuldErlass", betrag = 45000 } },
                    verfehlt = {
                        {
                            art = "strafe",
                            betrag = 140000,
                            anteilBestesEinnahmenJahr = 50,
                            hoechstens = 200000,
                            raten = 12,
                        },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                    },
                    unter50 = {
                        {
                            art = "strafe",
                            betrag = 140000,
                            anteilBestesEinnahmenJahr = 50,
                            hoechstens = 200000,
                            raten = 12,
                        },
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
        zins = 2,
        pause = 12,
        laufzeit = 180,
        frist = 36,
        geschenk = 80000,
        gebuehrHalb = 125000,
        frei = false,
        schwerpunkte = { "acker", "milch", "tiere", "fabrik" },
        waehle = 1,
        liste = {
            { id = "hektarEigen", wert = 8, allein = 6 },
            { id = "tiere", wert = 150, allein = 150, tier = { "COW" } },
            { id = "tiere", wert = 200, allein = 200, tier = { "PIG", "SHEEP" } },
            { id = "fabrikenBesitz", wert = 2, allein = 2 },
        },
        etappen = {
            acker = {
                {
                    id = "jahrespruefung",
                    nach = 24,
                    k = { { id = "einnahmen", wert = 140000, allein = 55000 } },
                    verfehlt = { { art = "zins", plus = 2 } },
                },
                {
                    id = "stichtag",
                    nach = 36,
                    k = { { id = "einnahmen", wert = 170000, allein = 70000 } },
                    nachfrist = { monate = 6, ab = 80 },
                    geschafft = { { art = "schuldErlass", betrag = 80000 } },
                    verfehlt = {
                        {
                            art = "strafe",
                            betrag = 250000,
                            anteilBestesEinnahmenJahr = 75,
                            hoechstens = 400000,
                            raten = 24,
                        },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                    },
                    unter50 = {
                        {
                            art = "strafe",
                            betrag = 250000,
                            anteilBestesEinnahmenJahr = 75,
                            hoechstens = 400000,
                            raten = 24,
                        },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                        { art = "rueckzahlplan", anteilRestschuld = 100, monate = 24 },
                    },
                },
            },
            milch = {
                {
                    id = "jahrespruefung",
                    nach = 24,
                    k = { { id = "einnahmen", wert = 380000, allein = 360000 } },
                    verfehlt = { { art = "zins", plus = 2 } },
                },
                {
                    id = "stichtag",
                    nach = 36,
                    k = { { id = "einnahmen", wert = 460000, allein = 400000 } },
                    nachfrist = { monate = 6, ab = 80 },
                    geschafft = { { art = "schuldErlass", betrag = 80000 } },
                    verfehlt = {
                        {
                            art = "strafe",
                            betrag = 250000,
                            anteilBestesEinnahmenJahr = 75,
                            hoechstens = 400000,
                            raten = 24,
                        },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                    },
                    unter50 = {
                        {
                            art = "strafe",
                            betrag = 250000,
                            anteilBestesEinnahmenJahr = 75,
                            hoechstens = 400000,
                            raten = 24,
                        },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                        { art = "rueckzahlplan", anteilRestschuld = 100, monate = 24 },
                    },
                },
            },
            tiere = {
                {
                    id = "jahrespruefung",
                    nach = 24,
                    k = { { id = "einnahmen", wert = 320000, allein = 280000 } },
                    verfehlt = { { art = "zins", plus = 2 } },
                },
                {
                    id = "stichtag",
                    nach = 36,
                    k = { { id = "einnahmen", wert = 420000, allein = 370000 } },
                    nachfrist = { monate = 6, ab = 80 },
                    geschafft = { { art = "schuldErlass", betrag = 80000 } },
                    verfehlt = {
                        {
                            art = "strafe",
                            betrag = 250000,
                            anteilBestesEinnahmenJahr = 75,
                            hoechstens = 400000,
                            raten = 24,
                        },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                    },
                    unter50 = {
                        {
                            art = "strafe",
                            betrag = 250000,
                            anteilBestesEinnahmenJahr = 75,
                            hoechstens = 400000,
                            raten = 24,
                        },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                        { art = "rueckzahlplan", anteilRestschuld = 100, monate = 24 },
                    },
                },
            },
            fabrik = {
                {
                    id = "jahrespruefung",
                    nach = 24,
                    k = { { id = "einnahmen", wert = 340000, allein = 300000, quelle = "produkte" } },
                    verfehlt = { { art = "zins", plus = 2 } },
                },
                {
                    id = "stichtag",
                    nach = 36,
                    k = { { id = "einnahmen", wert = 460000, allein = 400000, quelle = "produkte" } },
                    nachfrist = { monate = 6, ab = 80 },
                    geschafft = { { art = "schuldErlass", betrag = 80000 } },
                    verfehlt = {
                        {
                            art = "strafe",
                            betrag = 250000,
                            anteilBestesEinnahmenJahr = 75,
                            hoechstens = 400000,
                            raten = 24,
                        },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                    },
                    unter50 = {
                        {
                            art = "strafe",
                            betrag = 250000,
                            anteilBestesEinnahmenJahr = 75,
                            hoechstens = 400000,
                            raten = 24,
                        },
                        { art = "zins", plus = 2 },
                        { art = "eintragBankakte" },
                        { art = "rueckzahlplan", anteilRestschuld = 100, monate = 24 },
                    },
                },
            },
        },
    },
}
