-- Amt: reine Rechenlogik (kein Spiel, keine Fremd-Mod)
reloadMod{ rt = false, bc = false }
local R = HW.amt.rules

T.ok(HW.modules.amt ~= nil, "Modul amt ist angemeldet")
T.eq(#HW.modules.amt.bausteine, 5, "fuenf Bausteine: A1 A3 S7 S9 S10")

-- Zeit: Kalendermonat und Steuerjahr (April bis Maerz). Monat 39 = Maerz im Jahr 3.
T.eq(R.moyOf(3), 3, "Monat 3 = Maerz"); T.eq(R.moyOf(12), 12, "Monat 12 = Dezember"); T.eq(R.moyOf(13), 1, "Monat 13 = Januar")
T.eq(R.taxYear(39), 2, "Maerz Jahr 3 gehoert zum Steuerjahr 2")
T.eq(R.taxYear(40), 3, "April Jahr 3 beginnt Steuerjahr 3")
T.eq(R.taxYear(48), 3, "Dezember Jahr 3: Steuerjahr 3")
T.eq(R.taxYear(49), 3, "Januar Jahr 4: noch Steuerjahr 3")
T.eq(R.taxYear(51), 3, "Maerz Jahr 4: noch Steuerjahr 3")
T.eq(R.taxYear(52), 4, "April Jahr 4: Steuerjahr 4")
T.eq(R.statementTaxYear(52), 3, "Bescheid vom April Jahr 4 gilt fuer Steuerjahr 3")
T.eq(R.nextMonthWith(39, 9), 45, "naechster September nach Maerz Jahr 3")
T.eq(R.moyOf(45), 9, "45 ist ein September")
T.eq(R.nextMonthWith(45, 9), 57, "naechster September nach einem September ist erst im Folgejahr")

-- Gebaeudezuschuss Regel 2 (statt der Antragsfenster): 35 % bis 100.000, 20 % darueber, Deckel 50.000
T.eq(R.fensterOffen, nil, "keine Antragsfenster mehr")
T.eq(R.zuschussNeu(50000), 17500, "Mindestpreis"); T.eq(R.zuschussNeu(100000), 35000, "erste Stufe")
T.eq(R.zuschussNeu(120000), 39000, "35.000 + 20 % von 20.000"); T.eq(R.zuschussNeu(400000), 50000, "Deckel")
T.eq(R.zuschussNeu(400000, 60000), 60000, "Deckel mit Preisniveau")
T.eq(R.rueckforderung(39000, 24, 0), 39000, "sofort: alles"); T.eq(R.rueckforderung(39000, 24, 6), 29250, "nach 6 Monaten")
T.eq(R.rueckforderung(39000, 24, 24), 0, "nach 24 Monaten nichts"); T.eq(R.rueckforderung(39000, 24, 30), 0, "nie negativ")

-- A3: Nachweise
local cfg = { anteilProzent = 50, mindestHa = 5 }
local ok = R.nachweise({ verwarnungen = 0, mahnstufe = 0, konto = 60000, rahmen = 0, bausumme = 100000, flaecheHa = 6 }, cfg)
T.eq(#ok, 3, "drei Nachweise"); T.eq(#R.offene(ok), 0, "alles erfuellt")
local bad = R.nachweise({ verwarnungen = 2, mahnstufe = 1, konto = 10000, rahmen = 5000, bausumme = 100000, flaecheHa = 4.9 }, cfg)
T.eq(table.concat(R.offene(bad), ","), "verwarnung,eigenanteil,flaeche", "alle drei offen")
T.eq(bad[2].soll, 50000, "Eigenanteil = 50 % der Bausumme"); T.eq(bad[2].ist, 15000, "Konto + Rahmen")
T.eq(R.nachweise({ konto = -5000, rahmen = 20000, bausumme = 10000, flaecheHa = 5 }, cfg)[2].ist, 20000, "negatives Konto zaehlt nicht negativ")
T.ok(R.nachweise({ konto = 0, rahmen = 0, bausumme = 0, flaecheHa = 5.0 }, cfg)[3].ok, "genau Mindestflaeche genuegt")

-- A3: Entscheidung
local grant = { assessmentMonth = 44 }
T.eq(R.entscheide({}, grant, ok, 43, { nachfristMonate = 1 }).typ, "warten", "vor dem Pruefmonat: warten")
T.eq(R.entscheide({}, grant, ok, 44, { nachfristMonate = 1 }).typ, "zusage", "alle erfuellt: Zusage")
local d = R.entscheide({}, grant, bad, 44, { nachfristMonate = 1 })
T.eq(d.typ, "nachfrist", "fehlt etwas: erst Nachfrist"); T.eq(d.bis, 45, "Nachfrist bis Folgemonat"); T.eq(#d.offen, 3, "drei offen")
T.eq(R.entscheide({ nachfristBis = 45 }, grant, bad, 44, { nachfristMonate = 1 }).typ, "warten", "in der Nachfrist: warten")
T.eq(R.entscheide({ nachfristBis = 45 }, grant, bad, 45, { nachfristMonate = 1 }).typ, "ablehnung", "nach der Nachfrist: Ablehnung")
T.eq(R.entscheide({ nachfristBis = 45 }, grant, ok, 45, { nachfristMonate = 1 }).typ, "zusage", "nachgereicht: Zusage")
T.eq(R.entscheide({}, grant, bad, 44, { nachfristMonate = 0 }).typ, "ablehnung", "ohne Nachfrist sofort Ablehnung")
T.eq(R.zusageBetrag(200000, 0.3), 60000, "Zusagebetrag")

-- Verfall der Zusage nach 6 Monaten
T.eq(R.verfallMonat(40, 6), 46, "Verfallmonat")
T.eq(R.verfallStatus(46, 44), "ok", "vor der Warnung"); T.eq(R.verfallStatus(46, 45), "warnung", "ein Monat vorher: Warnung")
T.eq(R.verfallStatus(46, 46), "verfallen", "im Verfallmonat: weg")

-- S7: Vorauszahlungen
T.eq(R.vzRate(40000, 20, 10000), 8000, "20 % von 40.000 je Quartal")
T.eq(R.vzRate(9999, 20, 10000), 0, "unter dem Freibetrag befreit"); T.eq(R.vzRate(10000, 20, 10000), 2000, "genau am Freibetrag: nicht befreit")
T.eq(R.vzRate(0, 20, 0), 0, "keine Steuer, keine Vorauszahlung"); T.eq(R.vzRate(nil, 20, 0), 0, "ohne Grundlage keine")
T.eq(R.vzRate(40000, 20, 20000), 8000, "Freibetrag mit Preisniveau 2,0 (20.000): 40.000 darueber")
T.eq(R.vzRate(15000, 20, 20000), 0, "Freibetrag steigt mit dem Preisniveau")
local ab = R.vzAbrechnung(10000, 8000)
T.eq(ab.zahlen, 2000, "Rest zahlen"); T.eq(ab.erstattung, 0, "keine Erstattung"); T.eq(ab.rest, 2000, "Rest")
ab = R.vzAbrechnung(5000, 8000)
T.eq(ab.zahlen, 0, "Ueberzahlung: nichts mehr zu zahlen"); T.eq(ab.erstattung, 3000, "Erstattung"); T.eq(ab.rest, -3000, "Rest negativ")
ab = R.vzAbrechnung(0, 8000)
T.eq(ab.erstattung, 8000, "Verlustjahr: alles zurueck")
T.eq(R.vzAbrechnung(7000, 0).zahlen, 7000, "ohne Vorauszahlung: voller Bescheid")
for moy = 1, 12 do
    T.eq(R.vzTermin(moy), (moy == 5 or moy == 8 or moy == 11 or moy == 2), "Vorauszahlungstermin Monat " .. moy)
end
T.eq(R.naechsterVzTermin(39), 41, "naechster Termin nach Maerz: Mai"); T.eq(R.naechsterVzTermin(41), 44, "nach Mai: August")
T.eq(R.naechsterVzTermin(47), 50, "nach November: Februar")

-- S9: Berater
local neu, nachlass = R.beraterSteuer(10000, 5)
T.eq(neu, 9500, "5 % weniger"); T.eq(nachlass, 500, "Nachlass")
neu, nachlass = R.beraterSteuer(0, 5)
T.eq(neu, 0, "keine Steuer, kein Nachlass"); T.eq(nachlass, 0, "Nachlass 0")
T.eq(R.beraterSteuer(9999, 5), 9499, "abgerundet")
local p = R.prognose(3000, 3, 500)
T.eq(p.hochgerechnet, 12000, "Hochrechnung 3 Monate -> 12"); T.eq(p.rest, 11500, "Rest nach Vorauszahlung")
T.eq(R.prognose(100, 20, 0).monate, 12, "Monate gedeckelt")
T.eq(R.monateSeitApril(4), 1, "April = 1"); T.eq(R.monateSeitApril(1), 10, "Januar = 10"); T.eq(R.monateSeitApril(3), 12, "Maerz = 12")

-- S10: Abschluss
local items = {
    [40] = { { statistic = "harvestIncome", amount = 100000 }, { statistic = "other", amount = 100 } },
    [41] = { { statistic = "purchaseSeeds", amount = -20000 }, { statistic = "vehicleRunningCost", amount = -5000 },
        { statistic = "other", amount = -50 } },
    [42] = { { statistic = "policyFine", amount = -200 }, { statistic = "schemePayout", amount = 3000 },
        { statistic = "taxCost", amount = -4000 }, { statistic = "bankLoanInterest", amount = -1500 } },
    [30] = { { statistic = "harvestIncome", amount = 999999 } },      -- ausserhalb des Jahres
    [43] = {},
}
local z = R.abschluss(items, 37, 48)
T.eq(z.umsatz, 100100, "Umsatz"); T.eq(z.kosten, 26550, "Kosten inkl. Zinsen und other-Ausgabe")
T.eq(z.zinsen, 1500, "Zinsen"); T.eq(z.bussgeld, 200, "Bussgeld"); T.eq(z.praemien, 3000, "Praemien")
T.eq(z.steuern, 4000, "Steuern gezahlt"); T.eq(z.ergebnis, 76350, "Ergebnis vor Steuern"); T.eq(z.gewinn, 72350, "Gewinn")
T.eq(z.monate, 3, "drei Monate mit Daten")
T.eq(R.abschluss(nil, 1, 12).umsatz, 0, "ohne Daten alles 0")
local k, e = R.hwSummen({ a = -300, b = 50, amt_vorauszahlung = -1000, amt_erstattung = 400 }, { amt_vorauszahlung = true, amt_erstattung = true })
T.eq(k, 300, "HW-Kosten ohne Steuerverschiebung"); T.eq(e, 50, "HW-Einnahmen ohne Steuerverschiebung")
