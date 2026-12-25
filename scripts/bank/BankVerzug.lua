-- FS25_Hofwirtschaft - Bank: Raten-Einzug, Rueckstand und die EINE Mahnleiter je Hof (ab 0.4.90). Nur Server.
-- Regelwerk Abschnitt 10 und 11 (HOFWIRTSCHAFT-BONITAET-REGELWERK.md, Fassung 2) und die Entscheidungen zu 1.0.
--   * Eine Rate wird ganz oder gar nicht eingezogen: bis zur Linie (Dispo + geduldeter Ueberzug), sonst aus dem
--     Festgeld, sonst wird sie Rueckstand des Vertrags (in Euro). Auf den Rueckstand laeuft der Verzugszins STATT des
--     Vertragszinses (Vertragszins laeuft auf die ganze Restsumme, dazu nur der Aufschlag auf den Rueckstand).
--     Ausnahme ab der Kuendigung (Stufe 4): dann nimmt die Bank auch Teilbetraege - Festgeld wird aufgeloest, und
--     was bis zur Linie da ist, geht nach den laufenden Raten auf den Rueckstand. Im Verzug gibt es kein neues Festgeld.
--   * Eine Mahnleiter je Hof fuer Konto und Finanzierungen, sie steigt am Monatswechsel:
--     1 Erinnerung, 2 Mahnung (Gebuehr, kein neues Geschaeft), 3 letzte Warnung (Dispo gekuendigt, das Genutzte wird
--     ein Ratenplan), 4 Kuendigung (Fahrzeug wird geholt, Eintrag in der Akte), 5 Pfaendung.
--   * Abwesende Hoefe: hoechstens bis Stufe 3. Gekuendigt und geholt wird erst, nachdem jemand vom Hof nach der
--     letzten Warnung einen Monat da war - oder nach 12 Monaten ohne Besuch (Schutz gegen Parken).
--   * Mahnungen hinterlassen nichts in der Akte. Erst die Kuendigung (Entscheidung Alex 20.12.2026).
--   * Nach der Abholung bleibt der Rest als Restschuldplan mit festen Raten.
--   * Reiner Kontoverzug ueber Monate (Schalter B7 | verwertung): die Bank versteigert auch nicht finanzierte Fahrzeuge,
--     nie das letzte Zugfahrzeug - aber erst ab einer Mindestluecke, und nie eine viel zu grosse Maschine (dann
--     einmalig ein Ratenplan). Dasselbe bei drei offenen Raten aus Ratenplaenen ab Stufe 5.
--     Ist nichts mehr zu holen: Stillstand, keine Strafzinsen mehr.
--   * Freiwillige Rueckgabe, "Rueckstand jetzt zahlen" und das Bankgespraech (Tilgungspause oder Streckung).
--   * Meldungen: Fenster nur fuer die letzte Warnung und Antworten auf Aktionen; am Monatswechsel Zeilen in der einen
--     Sammelmeldung; alles steht in der Bankpost.
-- Felder je Vertrag (st.fz): rueck (Rueckstand in Euro, in rest enthalten), rueckZins (Zinsanteil darin),
--   plan (1 = Restschuldplan), pause (Monate Tilgungspause uebrig), gespraech (1 = Bankgespraech genutzt),
--   brauchte (1 = ohne Ruecklage abgelehnt)
-- Spieltests: Pruefbefehle 137 bis 175, 495 bis 622, 649 bis 659 und 701 bis 710 (Dedicated Server und Bild); mit echtem zweiten PC noch offen.

local B = HWBank
local Q = HWBankBonitaet

local V = {}
B.verzug = V

V.VERWERTUNG_AB = 5000     -- erst ab dieser Luecke beim Konto wird versteigert (Preisniveau)
V.LUECKE_FAKTOR = 4        -- waere die kleinste passende Maschine mehr als so viel mal die Luecke wert: Ratenplan
V.PLAN_RATEN = 3           -- so viele offene Raten aus Ratenplaenen, dann holt die Bank ab Stufe 5
V.ABWESEND_MAX = 12        -- Monate ohne Besuch, nach denen die Leiter auch ohne Anwesenheit weiterlaeuft
V.stat = {}                -- farmId -> Monatsstatistik aus dem Einzug: die Leiter vermerkt darin ihren Mahnbrief

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

-- ------------------------------------------------------------------ Linie, Rueckstand

-- so weit darf das Konto ins Minus: bewilligter Dispo plus geduldeter Ueberzug
function B.linie(st)
    local geduldet = B.euroCfg("B3", "ueberzugMax")
    if B.an("B3") and st.dispo.bewilligt then return (st.dispo.rahmen or 0) + geduldet end
    return geduldet
end

-- Der Rueckstand ist Teil der Restsumme und nie groesser als sie (Durchsicht S2: sonst buchte die Bank mehr ab als geschuldet)
function V.kappen(f)
    if (f.rueck or 0) > (f.rest or 0) then f.rueck = math.max(0, f.rest or 0) end
    if (f.rueck or 0) < 0 then f.rueck = 0 end
    if (f.rueckZins or 0) > (f.rueck or 0) then f.rueckZins = f.rueck or 0 end
    if (f.rueckZins or 0) < 0 then f.rueckZins = 0 end
    -- zinsOffen: Verzugszins, der in der Restschuld aufgegangen ist und noch nicht als Zins gebucht wurde
    f.zinsOffen = math.max(0, math.min(f.zinsOffen or 0, (f.rest or 0) - (f.rueckZins or 0)))
end

function V.rueckSumme(st)
    local s = 0
    for _, f in ipairs((st and st.fz) or {}) do s = s + (f.rueck or 0) end
    return s
end

-- Verzug des Hofs: Rueckstand aus Finanzierungen oder Konto jenseits der Linie
function V.lage(farmId, st)
    local rueck = V.rueckSumme(st)
    local unter = math.max(0, -B.kontostand(farmId) - B.linie(st))
    return rueck > 0 or unter > 0, rueck, unter
end

function V.stufe(st)
    return (st.mahn ~= nil and st.mahn.stufe) or 0
end

-- ------------------------------------------------------------------ Meldungen

function V.imMonatslauf()
    return HW.monthRun ~= nil and (HW.monthRun.running or 0) > 0
end

-- Brief in die Bankpost, eine Zeile in die Sammelmeldung; ausserhalb des Monatswechsels dazu ein ruhiger Hinweis
function V.melde(farmId, st, brief, zeile, ...)
    if brief ~= nil then B.post.brief(farmId, st, brief) end
    if zeile == nil then return end
    HW.sammel(farmId, zeile, ...)
    if not V.imMonatslauf() then HW.notifyTo(nil, farmId, "hinweis", zeile, ...) end
end

-- wie V.melde, aber auch am Monatswechsel als eigener Hinweis: eine Mahnung darf nicht in der Monatsmeldung untergehen
function V.meldeLaut(farmId, st, brief, zeile)
    V.melde(farmId, st, brief, zeile)
    if V.imMonatslauf() then HW.notifyTo(nil, farmId, "hinweis", zeile) end
end

-- ------------------------------------------------------------------ Buchen auf einen Vertrag

-- Tilgung buchen: ein in die Restschuld gewanderter Zins geht zuerst und bleibt Betriebsausgabe. Liefert das Gebuchte.
function V.bucheTilgung(farmId, f, betrag)
    local zins = math.min(f.zinsOffen or 0, betrag)
    if zins > 0 then
        if HW.money.book(farmId, -zins, "bank_fz_zins") == 0 then return 0 end
        f.zinsOffen = f.zinsOffen - zins
    end
    local tilg = betrag - zins
    if tilg > 0 and HW.money.book(farmId, -tilg, "bank_fz_tilgung") == 0 then tilg = 0 end
    return zins + tilg
end

-- Rueckstand bezahlen: erst der Zinsanteil (Betriebsausgabe), dann die Tilgung. Liefert das Gebuchte.
function V.bucheRueck(farmId, f, betrag)
    V.kappen(f)
    betrag = math.min(round(betrag), f.rueck or 0)
    if betrag <= 0 then return 0 end
    local zins = math.min(f.rueckZins or 0, betrag)
    if zins > 0 and HW.money.book(farmId, -zins, "bank_fz_zins") == 0 then return 0 end
    local gebucht = zins
    if betrag > zins then gebucht = zins + V.bucheTilgung(farmId, f, betrag - zins) end
    f.rest, f.rueck, f.rueckZins = f.rest - gebucht, f.rueck - gebucht, (f.rueckZins or 0) - zins
    V.kappen(f)
    return gebucht
end

-- Zahlung auf einen Vertrag (Sondertilgung, Abloesung, Verkauf, Abbau): zuerst der Rueckstand, dann die Restsumme
function V.bezahle(farmId, f, betrag)
    betrag = math.min(round(betrag), f.rest or 0)
    if betrag <= 0 then return 0 end
    V.kappen(f)
    local ziel = math.min(betrag, f.rueck or 0)
    local gebucht = V.bucheRueck(farmId, f, ziel)
    if gebucht < ziel then return gebucht end
    local rest = math.min(betrag - gebucht, (f.rest or 0) - (f.rueck or 0))
    if rest > 0 then
        local getilgt = V.bucheTilgung(farmId, f, rest)
        f.rest = f.rest - getilgt
        gebucht = gebucht + getilgt
    end
    V.kappen(f)
    return gebucht
end

-- Die ganze Restsumme wird ein Restschuldplan mit festen Raten (kein Rueckstand mehr)
function V.zumPlan(f)
    f.zinsOffen = (f.zinsOffen or 0) + (f.rueckZins or 0)
    f.rueck, f.rueckZins, f.plan, f.pause = 0, 0, 1, 0
    f.rate = Q.rate(f.rest, f.zins100 / 100, B.cfg("B7", "planMonate") or 36)
end

-- Eine Summe wird ein Ratenplan: die Bank legt das Geld aufs Konto, der Hof zahlt es in festen Raten zurueck.
-- Liefert den Vertrag oder nil (nicht buchbar).
function V.neuerPlan(farmId, st, summe, nameKey)
    summe = round(summe)
    if summe <= 0 or B.darlehen == nil then return nil end
    if HW.money.book(farmId, summe, "bank_fz_auszahlung") == 0 then return nil end
    local zins = B.basisZins() + (B.cfg("B3", "dispoAufschlag") or 0)
    local monate = B.cfg("B7", "planMonate") or 36
    local f = B.darlehen.neuerVertrag(st, 0, HW.menu.text(nameKey), summe, round(zins * 100), Q.rate(summe, zins / 100, monate), monate, 0, "", "")
    f.plan = 1
    HW.log(B.ID, string.format("Hof %d: %d werden Ratenplan %d, Rate %d", farmId, summe, f.id, f.rate))
    return f
end

-- Dispo-Kuendigung (letzte Warnung): der genutzte Betrag wird nicht sofort faellig, sondern ein Ratenplan.
-- Liefert genutzt, rate (0, 0 = nichts umzuwandeln).
function V.dispoZumPlan(farmId, st)
    local genutzt = math.min(st.dispo.rahmen or 0, math.max(0, round(-B.verfuegbar(farmId))))
    local f = V.neuerPlan(farmId, st, genutzt, "hw_bankv_plan_dispo")
    if f == nil then return 0, 0 end
    return genutzt, f.rate
end

-- laeuft noch ein Ratenplan, den die Bank statt einer Versteigerung eingeraeumt hat?
function V.lueckeOffen(st)
    local id = st.mahn.luecke or 0
    for _, f in ipairs(st.fz or {}) do
        if f.id == id and (f.rest or 0) > 0 then return true end
    end
    return false
end

-- ------------------------------------------------------------------ was die Bank holen darf

local function fahrzeugListe(fn)
    pcall(function()
        for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do fn(vehicle) end
    end)
end

-- eigene Zugfahrzeuge eines Hofs (gemietete und geliehene zaehlen nicht)
function V.zugZahl(farmId)
    local n = 0
    fahrzeugListe(function(v)
        if v.ownerFarmId == farmId and v.isDeleted ~= true and HW.vehicles.istZugfahrzeug(v)
            and (VehiclePropertyState == nil or v.propertyState == nil or v.propertyState == VehiclePropertyState.OWNED) then
            n = n + 1
        end
    end)
    return n
end

-- nie Paletten, Zuege, Gemietetes, Unverkaeufliches - und nie das letzte Zugfahrzeug, auch kein finanziertes
function V.darfHolen(farmId, vehicle)
    if not HW.vehicles.verwertbar(vehicle) then return false, "nicht verwertbar" end
    if HW.vehicles.istZugfahrzeug(vehicle) and V.zugZahl(farmId) <= 1 then return false, "letztes Zugfahrzeug" end
    return true
end

-- nicht finanzierte Fahrzeuge, die die Bank bei Kontoverzug versteigern duerfte; aufsteigend nach Erloes
function V.kandidaten(farmId, st)
    local finanziert = {}
    for _, f in ipairs(st.fz or {}) do
        if (f.uid or "") ~= "" then finanziert[f.uid] = true end
    end
    local anteil = (100 - (B.cfg("B9", "fzPfandVerlust") or 50)) / 100
    local liste = {}
    fahrzeugListe(function(v)
        if v.ownerFarmId ~= farmId then return end
        local uid = HW.vehicles.identify(v)
        if uid == nil or finanziert[uid] or not V.darfHolen(farmId, v) then return end
        local erloes = round(HW.vehicles.valueOf(v) * anteil)
        if erloes > 0 then liste[#liste + 1] = { v = v, uid = tostring(uid), erloes = erloes } end
    end)
    table.sort(liste, function(a, b)
        if a.erloes ~= b.erloes then return a.erloes < b.erloes end
        return a.uid < b.uid
    end)
    return liste
end

-- ------------------------------------------------------------------ Festgeld als Reserve der Bank

-- Loest Festgeld auf (juengste Anlage zuerst), bis "betrag" bis zur Linie aufs Konto passt. Liefert true, wenn es reicht.
-- teil = true (Teilzahlung ab der Kuendigung): aufloesen, auch wenn es zusammen nicht fuer den ganzen Betrag reicht.
function V.ausFestgeld(farmId, st, betrag, teil)
    local genommen = 0
    -- reicht es auch mit dem ganzen Festgeld nicht, bleibt es liegen (die Rate platzt ohnehin, der Zins ginge verloren)
    if not teil and betrag > 0 and B.kontostand(farmId) + B.festgeldSumme(st) - betrag < -B.linie(st) then return false, 0 end
    while #st.festgeld > 0 and B.kontostand(farmId) - betrag < -B.linie(st) do
        local fg = st.festgeld[#st.festgeld]
        if HW.money.book(farmId, fg.betrag, "bank_festgeld") ~= fg.betrag then break end
        table.remove(st.festgeld, #st.festgeld)
        genommen = genommen + fg.betrag
        HW.log(B.ID, string.format("Hof %d: Festgeld %d (%d) aufgeloest - die Bank greift darauf zu, bevor ein Rueckstand entsteht", farmId, fg.id, fg.betrag))
    end
    if genommen > 0 then
        V.melde(farmId, st, { key = "hw_bank_vz_festgeld", { geld = genommen } }, "hw_bankv_s_festgeld", { geld = genommen })
    end
    return B.kontostand(farmId) - betrag >= -B.linie(st), genommen
end

local function passt(farmId, st, betrag)
    if B.kontostand(farmId) - betrag >= -B.linie(st) then return true end
    return (V.ausFestgeld(farmId, st, betrag))
end

-- ------------------------------------------------------------------ Raten-Einzug (Monatswechsel)

local function index(st, f)
    for i, g in ipairs(st.fz) do
        if g == f then return i end
    end
    return nil
end

-- eine Finanzierung oder ein Restschuldplan ist ganz bezahlt
local function fertig(farmId, st, f)
    local i = index(st, f)
    if i == nil then return false end
    local plan = (f.plan or 0) == 1
    HW.sammel(farmId, plan and "hw_bankv_s_plan_fertig" or "hw_bankv_s_fertig", tostring(f.name))
    if plan then
        B.post.brief(farmId, st, { key = "hw_bank_vz_plan_fertig", tostring(f.name) })
    else
        B.post.meilenstein(farmId, st, "ende:" .. tostring(f.id), { key = "hw_bank_post_ende", tostring(f.name) })
    end
    B.finanz.schliessen(farmId, st, i, plan and "Restschuld bezahlt" or "abbezahlt", not plan)
    return true
end

-- Ab der Kuendigung (Stufe 4) nimmt die Bank Teilbetraege: Festgeld aufloesen, und was bis zur Linie da ist, geht auf
-- den Rueckstand (aeltester Vertrag zuerst). Liefert das Gebuchte.
local function teilEinzug(farmId, st, liste, stat)
    local offen = V.rueckSumme(st)
    if V.stufe(st) < 4 or offen <= 0 then return 0 end
    V.ausFestgeld(farmId, st, offen, true)
    local da = math.floor(B.kontostand(farmId) + B.linie(st))
    local summe = 0
    for _, f in ipairs(liste) do
        if summe < da and (f.rueck or 0) > 0 then
            summe = summe + V.bucheRueck(farmId, f, da - summe)
            if f.rest <= 0 and fertig(farmId, st, f) then stat.fertig = stat.fertig + 1 end
        end
    end
    if summe > 0 then
        stat.summe = stat.summe + summe
        HW.log(B.ID, string.format("Hof %d: Teilzahlung %d auf den Rueckstand, offen bleiben %d", farmId, summe, V.rueckSumme(st)))
        V.melde(farmId, st, { key = "hw_bankv_vz_teil", { geld = summe }, { geld = V.rueckSumme(st) } }, "hw_bankv_s_teil", { geld = summe })
    end
    return summe
end

-- Liefert stat = { raten, summe, geplatzt, fertig, teil } fuer den Monatsbrief. Offene Vertraege laufen auch dann weiter,
-- wenn neue Finanzierungen (B9) abgeschaltet sind.
function V.einzug(farmId, st, monat)
    local stat = { raten = 0, summe = 0, geplatzt = 0, fertig = 0 }
    local aufschlag = B.cfg("B7", "verzugAufschlag") or 5
    local still = st.mahn ~= nil and st.mahn.still == true
    local liste = {}
    for _, f in ipairs(st.fz or {}) do liste[#liste + 1] = f end
    table.sort(liste, function(a, b) return (a.id or 0) < (b.id or 0) end)        -- aeltester Vertrag zuerst
    for _, f in ipairs(liste) do
        local zins = f.zins100 / 100
        f.rueck, f.rueckZins = f.rueck or 0, f.rueckZins or 0
        V.kappen(f)
        -- 1 Rueckstand: der Verzugsaufschlag kommt obendrauf (der Vertragszins steckt schon in Schritt 2)
        if f.rueck > 0 then
            if not still then
                local vz = round(f.rueck * aufschlag / 100 / 12)
                f.rest, f.rueck, f.rueckZins = f.rest + vz, f.rueck + vz, f.rueckZins + vz
            end
            if passt(farmId, st, f.rueck) then
                local bezahlt = V.bucheRueck(farmId, f, f.rueck)
                if bezahlt > 0 then
                    stat.summe = stat.summe + bezahlt
                    HW.log(B.ID, string.format("Hof %d: Rueckstand %d der Finanzierung %d eingezogen", farmId, bezahlt, f.id))
                end
            end
        end
        -- 2 laufende Rate: Zins auf die ganze Restsumme, Tilgung nur auf das noch nicht Faellige
        --   (in der Tilgungspause nur der Zins)
        local z = round(f.rest * zins / 100 / 12)
        local offen = f.rest - f.rueck
        local pause = (f.pause or 0) > 0
        local tilgung = 0
        if not pause and offen > 0 then
            tilgung = math.max(0, math.min(offen, f.rate - z))
            if tilgung > 0 and offen - tilgung <= B.finanz.restKlein(f.rate) then tilgung = offen end
        end
        local zahlung = z + tilgung
        if pause and zahlung <= 0 then f.pause = f.pause - 1 end     -- Zins rundet auf 0: die Pause zaehlt trotzdem herunter (Durchsicht K7)
        if zahlung > 0 and passt(farmId, st, zahlung) then
            local zOk = z <= 0 or HW.money.book(farmId, -z, "bank_fz_zins") ~= 0
            local getilgt = 0
            if zOk and tilgung > 0 then getilgt = V.bucheTilgung(farmId, f, tilgung) end
            f.rest = f.rest - getilgt
            if zOk and getilgt == tilgung then
                if pause then f.pause = f.pause - 1 else f.gezahlt = (f.gezahlt or 0) + 1 end
                stat.raten, stat.summe = stat.raten + 1, stat.summe + zahlung
            else
                HW.warnOnce("fzbuchung", string.format("Hof %d: Rate der Finanzierung %d nicht buchbar - Restsumme bleibt", farmId, f.id))
            end
        elseif zahlung > 0 then
            -- geplatzt: der Zins laeuft auf die Restsumme auf, die Rate wird Rueckstand
            f.rest, f.rueck, f.rueckZins = f.rest + z, f.rueck + zahlung, f.rueckZins + z
            V.kappen(f)
            if pause then f.pause = f.pause - 1 end
            f.verpasst = (f.verpasst or 0) + 1
            stat.geplatzt = stat.geplatzt + 1
            local gebuehr = B.euroCfg("B7", "ruecklastGebuehr")
            if gebuehr > 0 and not still then HW.money.book(farmId, -gebuehr, "bank_mahngebuehr") end
            HW.log(B.ID, string.format("Hof %d: Rate der Finanzierung %d geplatzt (Konto %d, faellig %d, Linie %d): Rueckstand %d", farmId, f.id,
                round(B.kontostand(farmId)), zahlung, B.linie(st), f.rueck))
        end
        if f.rest <= 0 and fertig(farmId, st, f) then stat.fertig = stat.fertig + 1 end
    end
    stat.teil = teilEinzug(farmId, st, liste, stat)       -- erst die laufenden Raten, dann der Rest auf den Rueckstand
    -- Konto jenseits der Linie und Festgeld da: aufloesen, bis die Linie erreicht ist
    if B.kontostand(farmId) < -B.linie(st) and #st.festgeld > 0 then V.ausFestgeld(farmId, st, 0) end
    V.stat[farmId] = stat
    return stat
end

-- ------------------------------------------------------------------ Mahnleiter (Monatswechsel)

-- darf die Bank das Fahrzeug dieses Vertrags holen? (nicht auffindbar zaehlt als ja: pfaenden klaert das)
local function holbar(farmId, f)
    local vehicle = HW.vehicles.find(farmId, f.uid)
    return vehicle == nil or V.darfHolen(farmId, vehicle)
end

-- Vertrag mit Rueckstand, dessen Fahrzeug die Bank holen kann. Ein Ratenplan, dessen Fahrzeug dem Hof bleiben muss
-- (letztes Zugfahrzeug), zaehlt nicht: sein Rueckstand laeuft weiter in die Pfaendung.
local function mitFahrzeug(farmId, st)
    local bester = nil
    for _, f in ipairs(st.fz or {}) do
        if (f.rueck or 0) > 0 and (f.uid or "") ~= "" and (f.pfand or 0) == 0 and ((f.plan or 0) ~= 1 or holbar(farmId, f)) then
            if bester == nil or f.rueck > bester.rueck then bester = f end
        end
    end
    return bester
end

-- Rueckstaende ohne holbares Fahrzeug (Ratenplaene, Fahrzeug weg oder letztes Zugfahrzeug): Summe und Zahl der
-- offenen Raten. Startpaket-Vertraege (gr) haben ihr eigenes Pfand (BankPfand.lua).
local function planRueck(farmId, st)
    local summe, raten = 0, 0
    for _, f in ipairs(st.fz or {}) do
        if (f.gr or 0) == 0 and (f.rueck or 0) > 0 and (f.rate or 0) > 0
            and ((f.uid or "") == "" or ((f.plan or 0) == 1 and not holbar(farmId, f))) then
            -- ist der ganze Rest faellig, zaehlt das wie die volle Zahl (ein kleiner Rest erreicht sie sonst nie)
            summe, raten = summe + f.rueck, raten + (f.rueck >= f.rest - 0.5 and V.PLAN_RATEN or f.rueck / f.rate)
        end
    end
    return summe, raten
end

-- Vertrag mit dem groessten Rueckstand (fuer die Briefe)
local function groessterRueck(st)
    local bester = nil
    for _, f in ipairs(st.fz or {}) do
        if (f.rueck or 0) > 0 and (bester == nil or f.rueck > bester.rueck) then bester = f end
    end
    return bester
end

-- Ist jetzt etwas Hartes erlaubt (kuendigen, holen)? aktiv = im abgelaufenen Monat war jemand vom Hof da. Ohne
-- Besuch erst nach ABWESEND_MAX Monaten; mit Schalter B7 | schonungRaten = 0 nie.
function V.hart(st, aktiv)
    if aktiv then return true end
    if (B.cfg("B7", "schonungRaten") or 3) <= 0 then return false end
    return (st.mahn.weg or 0) >= V.ABWESEND_MAX
end

local function verwertungAn()
    return (B.cfg("B7", "verwertung") or 0) >= 1
end

-- Was macht die Bank mit einer Luecke beim Konto: "nichts" (unter der Mindestluecke), "plan" (auch die kleinste
-- passende Maschine waere viel zu gross) oder "holen"
function V.kontoWeg(farmId, st, unter)
    if not verwertungAn() or unter < HW.preis(V.VERWERTUNG_AB) then return "nichts" end
    local passend = nil
    for _, k in ipairs(V.kandidaten(farmId, st)) do
        if not HW.vehicles.inUse(k.v) and k.erloes >= unter then
            passend = k
            break
        end
    end
    if passend ~= nil and passend.erloes > V.LUECKE_FAKTOR * unter and not V.lueckeOffen(st) then return "plan" end
    return "holen"
end

-- gibt es noch etwas, das die Bank holen darf (besetzte Fahrzeuge zaehlen: die Bank wartet auf sie)?
function V.etwasZuHolen(farmId, st)
    for _, f in ipairs(st.fz or {}) do
        if f.pfand == 1 then return true end
        if (f.rueck or 0) > 0 and (f.uid or "") ~= "" and (f.pfand or 0) == 0 then
            local vehicle = HW.vehicles.find(farmId, f.uid)
            if vehicle == nil or V.darfHolen(farmId, vehicle) then return true end
        end
    end
    if B.darlehen ~= nil and B.darlehen.rueckstand(st) > 0 and #B.darlehen.pfandLand(farmId) > 0 then return true end
    local _, rueck, unter = V.lage(farmId, st)
    -- Festgeld und Guthaben nimmt der naechste Einzug als Teilzahlung
    if rueck > 0 and (B.festgeldSumme(st) > 0 or B.kontostand(farmId) >= 1) then return true end
    return (unter > 0 or rueck > 0) and verwertungAn() and #V.kandidaten(farmId, st) > 0
end

-- holt die Bank beim naechsten Mal wirklich etwas? (fuer die Statuszeile)
function V.holtJetzt(farmId, st)
    for _, f in ipairs(st.fz or {}) do
        if f.pfand == 1 then return true end
    end
    if V.stufe(st) < 4 then return false end
    if mitFahrzeug(farmId, st) ~= nil then return true end
    if B.darlehen ~= nil and B.darlehen.rueckstand(st) > 0
        and (#B.darlehen.pfandLand(farmId) > 0 or #V.kandidaten(farmId, st) > 0) then return true end
    if not verwertungAn() or #V.kandidaten(farmId, st) == 0 then return false end
    local _, _, unter = V.lage(farmId, st)
    local _, raten = planRueck(farmId, st)
    return V.kontoWeg(farmId, st, unter) == "holen" or raten >= V.PLAN_RATEN
end

-- Fuer die Statuszeile: { stufe, offen (Rueckstand und Konto ueber der Grenze), restschuld, rate (der Vertraege mit
-- Rueckstand oder Ratenplan), holt }
function V.kurzlage(farmId, st)
    local _, rueck, unter = V.lage(farmId, st)
    local rest, rate = 0, 0
    for _, f in ipairs(st.fz or {}) do
        if (f.plan or 0) == 1 or (f.rueck or 0) > 0 then rest, rate = rest + (f.rest or 0), rate + (f.rate or 0) end
    end
    return { stufe = V.stufe(st), offen = round(rueck + unter), restschuld = round(rest), rate = round(rate), holt = V.holtJetzt(farmId, st) }
end

-- Pfaendung: ein Teil der Betriebseinnahmen des abgelaufenen Monats geht an die Bank, ohne Ruecksicht auf die Linie
local function pfaendung(farmId, st, monat)
    local rueck = 0
    for _, f in ipairs(st.fz or {}) do
        V.kappen(f)
        rueck = rueck + (f.rueck or 0)
    end
    local einnahme = (B.akte.einnahmen(st))[monat - 1] or 0
    -- Tierverkaeufe sind dort herausgerechnet: was der Hof netto mit Tieren verdient hat, gehoert dazu
    local b = st.bon or {}
    if b.tierZaehlt then
        einnahme = einnahme + math.max(0, ((b.tierVk or {})[monat - 1] or 0) - ((b.tier or {})[monat - 1] or 0))
    end
    -- was die Teilzahlung dieses Monats schon geholt hat, zaehlt an (sonst triebe die Pfaendung das Konto danach ueber
    -- die Linie und es entstuende ein neuer Kontoverzug)
    local schon = (V.stat[farmId] or {}).teil or 0
    local uebrig = math.min(rueck, math.max(0, round(einnahme * (B.cfg("B7", "pfandQuote") or 30) / 100) - schon))
    local betrag = 0
    local liste = {}
    for _, f in ipairs(st.fz or {}) do liste[#liste + 1] = f end
    for _, f in ipairs(liste) do
        if uebrig <= 0 then break end
        local teil = V.bucheRueck(farmId, f, uebrig)
        uebrig, betrag = uebrig - teil, betrag + teil
    end
    -- was damit ganz bezahlt ist, wird geschlossen (sonst stuende ein Vertrag mit Restsumme 0 da)
    for _, f in ipairs(liste) do
        if (f.rest or 0) <= 0 then fertig(farmId, st, f) end
    end
    if betrag > 0 then
        HW.log(B.ID, string.format("Hof %d: Pfaendung: %d von %d Einnahmen einbehalten, Rueckstand jetzt %d", farmId, betrag, round(einnahme), V.rueckSumme(st)))
    end
    return betrag
end

-- die Luecke beim Konto wird ein Ratenplan (statt eine viel zu grosse Maschine zu versteigern)
local function lueckeZumPlan(farmId, st, unter)
    local f = V.neuerPlan(farmId, st, unter, "hw_bankv_plan_konto")
    if f == nil then return false end
    st.mahn.luecke = f.id
    st.ueber = 0
    V.melde(farmId, st, { key = "hw_bankv_vz_luecke", { geld = f.betrag }, { geld = f.rate } }, "hw_bankv_s_luecke")
    return true
end

local function verwerteWennNoetig(farmId, st)
    local _, _, unter = V.lage(farmId, st)
    if unter <= 0 then return end
    local weg = V.kontoWeg(farmId, st, unter)
    if weg == "holen" then V.verwerten(farmId, st, unter)
    elseif weg == "plan" then lueckeZumPlan(farmId, st, unter) end
end

-- offene Raten aus Ratenplaenen (ab Stufe 5): dafuer holt die Bank ein nicht finanziertes Fahrzeug
local function verwertePlan(farmId, st)
    if not verwertungAn() then return false end
    local summe, raten = planRueck(farmId, st)
    if raten < V.PLAN_RATEN then return false end
    return V.verwerten(farmId, st, summe, true)
end

local function frei(farmId, st, alt)
    st.mahn.stufe, st.mahn.still, st.mahn.minusMonate = 0, false, 0
    HW.log(B.ID, string.format("Hof %d: kein Verzug mehr - Mahnstufe %d -> 0", farmId, alt))
    B.post.brief(farmId, st, { key = "hw_bank_vz_0" })
end

-- in diesem Lauf geht ein Mahnbrief raus: BankPost schickt dann keinen zweiten "nicht alles eingezogen"
local function gemahnt(farmId)
    local stat = V.stat[farmId]
    if stat ~= nil then stat.gemahnt = true end
end

-- Meldungen und Brief der letzten Warnung; das Genutzte aus dem Dispo wird dabei ein Ratenplan
local function letzteWarnung(farmId, st, rueck)
    local dispo = { key = "hw_bankv_vz_dispo_kein" }
    if st.dispo.bewilligt then
        local genutzt, rate = V.dispoZumPlan(farmId, st)
        st.dispo.bewilligt, st.dispo.rahmen, st.dispo.neu = false, 0, nil
        dispo = genutzt > 0 and { key = "hw_bankv_vz_dispo_plan", { geld = genutzt }, { geld = rate } } or { key = "hw_bankv_vz_dispo_weg" }
        HW.log(B.ID, string.format("Hof %d: Dispo gekuendigt (letzte Warnung), genutzt %d", farmId, genutzt))
    end
    local _, _, unter = V.lage(farmId, st)
    st.ueber = round(unter)
    local brief
    if rueck > 0 then
        brief = { key = mitFahrzeug(farmId, st) ~= nil and "hw_bankv_vz_3_rate" or "hw_bankv_vz_3_plan", { geld = rueck }, dispo }
    else
        local folge = "hw_bankv_vz_folge_sperre"
        if unter <= 0 then folge = "hw_bankv_vz_folge_raten"
        elseif verwertungAn() and unter >= HW.preis(V.VERWERTUNG_AB) then folge = "hw_bankv_vz_folge_verwertung" end
        brief = { key = "hw_bankv_vz_3_konto", dispo, { key = folge } }
    end
    -- die einzige Meldung der Mahnleiter mit Fenster
    gemahnt(farmId)
    HW.notify(farmId, "fenster", brief.key, brief[1], brief[2])
    B.post.brief(farmId, st, brief)
end

local function leiter(farmId, st, monat, aktiv)
    if not B.an("B7") then
        st.mahn.stufe, st.mahn.still = 0, false
        return
    end
    local verzug, rueck, unter = V.lage(farmId, st)
    -- Monate ohne Besuch zaehlen erst ab Beginn des Verzugs (wer lange weg und puenktlich war, hat die volle Frist)
    st.mahn.weg = (not aktiv and verzug) and math.min(999, (st.mahn.weg or 0) + 1) or 0
    local alt = V.stufe(st)
    st.ueber = round(unter)
    st.mahn.minusMonate = unter > 0 and (st.mahn.minusMonate or 0) + 1 or 0
    if not verzug then
        st.mahn.still = false
        if alt > 0 then frei(farmId, st, alt) end
        return
    end
    -- Abwesende Hoefe: Mahnen (bis zur letzten Warnung) ab so vielen Raten Rueckstand bei einem Vertrag oder so vielen
    -- Monaten im Minus; kuendigen und holen erst, wenn wieder jemand da war (oder nach ABWESEND_MAX Monaten)
    local hart = V.hart(st, aktiv)
    if not hart then
        local schon = B.cfg("B7", "schonungRaten") or 3
        local mahnen = schon > 0 and (st.mahn.minusMonate or 0) >= schon
        for _, f in ipairs(schon > 0 and st.fz or {}) do
            if (f.rueck or 0) > 0 and (f.rate or 0) > 0 and f.rueck >= math.min(schon * f.rate, f.rest or 0) then mahnen = true end
        end
        if not mahnen or alt >= 3 then
            HW.log(B.ID, string.format("Hof %d: Verzug (Rueckstand %d, Konto %d ueber der Linie), aber im Monat war niemand vom Hof online - Mahnstufe bleibt %d", farmId, rueck, round(unter), alt))
            return
        end
    end
    local neu
    if rueck > 0 then
        neu = math.min(alt + 1, 4)
        -- wartet die Bank auf ein besetztes Fahrzeug, pfaendet sie inzwischen (Durchsicht M6: sonst liess sich die
        -- Abholung durch Sitzenbleiben auf Dauer aufhalten)
        if alt >= 4 and mitFahrzeug(farmId, st) == nil then neu = 5 end
    elseif verwertungAn() and alt >= 3 then
        -- ohne Luecke ueber der Mindestgrenze wird nicht gekuendigt
        neu = (alt >= 4 or unter >= HW.preis(V.VERWERTUNG_AB)) and 4 or 3
    else
        neu = math.min(alt + 1, 3)
    end
    st.mahn.stufe = neu
    if neu >= 2 and st.bon ~= nil then st.bon.mahnMonat = monat end
    HW.log(B.ID, string.format("Hof %d: Mahnstufe %d -> %d (Rueckstand %d, Konto %d ueber der Linie)", farmId, alt, neu, rueck, round(unter)))
    local vertrag = groessterRueck(st)
    local wovon = vertrag ~= nil and tostring(vertrag.name) or ""
    if neu == 1 then
        gemahnt(farmId)
        V.melde(farmId, st, rueck > 0 and { key = "hw_bankv_vz_1_rate", { geld = rueck }, wovon } or { key = "hw_bankv_vz_1_konto" },
            "hw_bankv_s_erinnerung")
    elseif neu == 2 then
        local gebuehr = alt < 2 and B.euroCfg("B7", "mahnGebuehr") or 0
        if gebuehr > 0 then gebuehr = -HW.money.book(farmId, -gebuehr, "bank_mahngebuehr") end
        local satz = gebuehr > 0 and { key = "hw_bankv_vz_gebuehr", { geld = gebuehr } } or { key = "hw_bankv_vz_gebuehr_keine" }
        -- ohne Fahrzeug (Restschuldplan) passt weder "Laufzeit beim Fahrzeug strecken" noch "Fahrzeug abholen"
        local art = mitFahrzeug(farmId, st) ~= nil and "hw_bankv_vz_2_rate" or "hw_bankv_vz_2_plan"
        gemahnt(farmId)
        V.meldeLaut(farmId, st, rueck > 0 and { key = art, { geld = rueck }, satz } or { key = "hw_bankv_vz_2_konto", satz },
            "hw_bankv_s_mahnung")
    elseif neu == 3 then
        if alt < 3 then letzteWarnung(farmId, st, rueck) end
    elseif neu == 4 then
        -- Kuendigung: Eintrag in der Akte (einer je Kette), dann holt die Bank je aktivem Monat ein Fahrzeug
        B.akte.kuendigung(farmId, st)
        local f = mitFahrzeug(farmId, st)
        if alt < 4 then
            gemahnt(farmId)
            V.meldeLaut(farmId, st, f ~= nil and { key = "hw_bankv_vz_4", tostring(f.name), { geld = f.rueck } }
                or { key = rueck > 0 and "hw_bankv_vz_4_plan" or "hw_bankv_vz_4_konto" }, "hw_bankv_s_pfandkuendigung")
        end
        if f ~= nil then
            f.pfand = 1
            HW.log(B.ID, string.format("Hof %d: Kuendigung der Finanzierung %d (Rueckstand %d) - die Bank holt das Fahrzeug", farmId, f.id, f.rueck))
            B.finanz.pfaenden(farmId, st, f)
        else
            verwerteWennNoetig(farmId, st)
        end
    elseif neu == 5 then
        local betrag = pfaendung(farmId, st, monat)
        if alt < 5 then
            gemahnt(farmId)
            B.post.brief(farmId, st, betrag > 0 and { key = "hw_bankv_vz_5", { geld = betrag } } or { key = "hw_bankv_vz_5_ohne" })
        end
        if betrag > 0 then
            V.melde(farmId, st, nil, "hw_bankv_s_pfand_einnahmen", { geld = betrag })
        elseif alt < 5 then
            V.melde(farmId, st, nil, "hw_bankv_s_pfand_einnahmen_ohne")
        end
        -- hoechstens ein Fahrzeug je Monat: erst fuer den Ratenplan, sonst fuer das Konto
        if not verwertePlan(farmId, st) then verwerteWennNoetig(farmId, st) end
    end
    -- Stillstand: es ist noch etwas offen, aber nichts mehr zu holen -> keine Strafzinsen mehr, die Sperre bleibt
    -- (hat die Bank in diesem Lauf alles Offene gedeckt, gibt es keinen Stillstand-Brief)
    if V.stufe(st) >= 4 and V.lage(farmId, st) and not V.etwasZuHolen(farmId, st) then
        if not st.mahn.still then
            st.mahn.still = true
            HW.log(B.ID, string.format("Hof %d: Stillstand - nichts mehr zu holen, keine Strafzinsen", farmId))
            gemahnt(farmId)
            V.melde(farmId, st, { key = "hw_bankv_vz_still" }, "hw_bankv_s_stillstand")
        end
    else
        st.mahn.still = false
    end
end

-- aktiv = im abgelaufenen Monat war jemand vom Hof online.
function V.leiter(farmId, st, monat, aktiv)
    if B.darlehen ~= nil then B.darlehen.leuteMerken(farmId, st) end
    leiter(farmId, st, monat, aktiv)
    V.stat[farmId] = nil
end

-- Verwertung bei reinem Kontoverzug (Schalter B7 | verwertung): EIN nicht finanziertes, freies Fahrzeug - das mit dem
-- kleinsten Erloes, der die Luecke bis zur Linie deckt, sonst das wertvollste -, zum selben Kurs wie bei der Abholung.
-- Nie das letzte Zugfahrzeug. Kein "verkauft" an die Programme; ihren anteiligen
-- Zuschuss (P8) holen sie sich aber ueber ihre Huelle um HW.vehicles.remove.
function V.verwerten(farmId, st, luecke, fuerPlan)
    local wahl = nil
    for _, k in ipairs(V.kandidaten(farmId, st)) do
        if not HW.vehicles.inUse(k.v) then
            wahl = k
            if k.erloes >= luecke then break end
        end
    end
    if wahl == nil then
        HW.log(B.ID, string.format("Hof %d: Verwertung: kein freies, nicht finanziertes Fahrzeug da", farmId))
        return false
    end
    local _, name = HW.vehicles.identify(wahl.v)
    name = tostring(name)
    HW.vehicles.freimachen(wahl.v)
    if not HW.vehicles.remove(wahl.v) then return false end
    HW.money.book(farmId, wahl.erloes, "bank_fz_erloes")
    HW.log(B.ID, string.format("Hof %d: Verwertung wegen %s: %s versteigert, %d gutgeschrieben (offen war %d)", farmId,
        fuerPlan and "offener Raten aus Ratenplaenen" or "Kontoverzug", name, wahl.erloes, round(luecke)))
    local brief = { key = "hw_bankv_vz_verwertung", name, { geld = wahl.erloes } }
    if fuerPlan then
        -- der Erloes bezahlt zuerst die offenen Raten, der Rest bleibt auf dem Konto
        local topf, bezahlt, liste = wahl.erloes, 0, {}
        for _, f in ipairs(st.fz or {}) do liste[#liste + 1] = f end
        for _, f in ipairs(liste) do
            if topf > 0 and (f.gr or 0) == 0 and (f.rueck or 0) > 0 and ((f.uid or "") == "" or (f.plan or 0) == 1) then
                local teil = V.bucheRueck(farmId, f, topf)
                topf, bezahlt = topf - teil, bezahlt + teil
                if f.rest <= 0 then fertig(farmId, st, f) end
            end
        end
        brief = { key = "hw_bankv_vz_verwertung_plan", name, { geld = wahl.erloes }, { geld = bezahlt } }
    end
    gemahnt(farmId)
    V.melde(farmId, st, brief, "hw_bankv_s_verwertung", name)
    -- im Monatswechsel nicht in derselben Meldung "alles ausgeglichen" hinterherschicken
    if not V.imMonatslauf() then V.pruefeFrei(farmId, st) end
    return true
end

-- nach einer Zahlung: ist kein Verzug mehr da, faellt die Stufe sofort auf 0
function V.pruefeFrei(farmId, st)
    if V.stufe(st) > 0 and not V.lage(farmId, st) then frei(farmId, st, V.stufe(st)) end
end

-- ------------------------------------------------------------------ Aktionen des Spielers
-- connection = wer gedrueckt hat (nil = Server/Test): Antworten gehen nur an ihn.

local function finde(st, id)
    for i, f in ipairs(st.fz or {}) do
        if f.id == tonumber(id) then return f, i end
    end
end

-- "Rueckstand jetzt zahlen": alle Rueckstaende des Hofs (oder eines Vertrags) vom Guthaben
function V.zahlen(farmId, st, id, connection)
    local summe = 0
    for _, f in ipairs(st.fz or {}) do V.kappen(f) end
    for _, f in ipairs(st.fz or {}) do
        if (id == nil or f.id == tonumber(id)) and (f.rueck or 0) > 0 then summe = summe + f.rueck end
    end
    if summe <= 0 then
        HW.notifyTo(connection, farmId, "hinweis", "hw_bank_vz_zahlen_nichts")
        return false
    end
    if B.verfuegbar(farmId) < summe then
        if B.kontostand(farmId) >= summe then
            HW.notifyTo(connection, farmId, "hinweis", "hw_bank_fin_wartet")
            return false
        end
        HW.notifyTo(connection, farmId, "hinweis", "hw_bank_vz_zahlen_geld", { geld = summe })
        return false
    end
    local bezahlt = 0
    for i = #st.fz, 1, -1 do
        local f = st.fz[i]
        if (id == nil or f.id == tonumber(id)) and (f.rueck or 0) > 0 then
            bezahlt = bezahlt + V.bucheRueck(farmId, f, f.rueck)
            if f.rest <= 0 then B.finanz.schliessen(farmId, st, i, "mit dem Rueckstand bezahlt", (f.plan or 0) ~= 1) end
        end
    end
    if bezahlt <= 0 then return false end
    HW.log(B.ID, string.format("Hof %d: Rueckstand %d bezahlt", farmId, bezahlt))
    HW.notifyTo(connection, farmId, "hinweis", "hw_bank_vz_zahlen_ok", { geld = bezahlt })
    V.pruefeFrei(farmId, st)
    return true
end

-- Rest eines Vertrags nach Abzug eines Erloeses: bezahlt (Ueberschuss aufs Konto) oder Restschuldplan mit festen Raten
function V.nachVerwertung(farmId, st, f, erloes, grund, abholung)
    local rest = f.rest - erloes
    -- pfand = 2 heisst "von der Bank versteigert" - nur nach einer Abholung, nicht nach freiwilliger Rueckgabe (Durchsicht K2)
    f.uid, f.pfand, f.pfandGemeldet, f.pause = "", abholung and 2 or 0, nil, 0
    -- der Erloes deckt zuerst offenen Verzugszins: er wird mit dem Ueberschuss gutgeschrieben und sofort als Zins
    -- gebucht (fuers Konto aendert das nichts)
    V.kappen(f)
    local offenerZins = (f.zinsOffen or 0) + (f.rueckZins or 0)
    local gedeckt = math.max(0, math.min(offenerZins, erloes, f.rest))
    local gutschrift = gedeckt + math.max(0, -rest)
    if gutschrift > 0 and HW.money.book(farmId, gutschrift, abholung and "bank_fz_erloes" or "bank_fz_tilgung") ~= 0 and gedeckt > 0 then
        HW.money.book(farmId, -gedeckt, "bank_fz_zins")
        offenerZins = offenerZins - gedeckt
    end
    f.zinsOffen, f.rueckZins = offenerZins, 0
    if rest <= 0 then
        f.rest, f.rueck, f.rueckZins, f.zinsOffen = 0, 0, 0, 0
        local i = index(st, f)
        if i ~= nil then B.finanz.schliessen(farmId, st, i, grund .. ", Schuld gedeckt", false) end
        return 0, -rest
    end
    f.rest = rest
    V.zumPlan(f)
    HW.log(B.ID, string.format("Hof %d: Finanzierung %d: %s - Restschuld %d als Plan mit Rate %d", farmId, f.id, grund, rest, f.rate))
    return rest, 0
end

-- freiwillige Rueckgabe: die Bank nimmt das Fahrzeug zu einem besseren Kurs als bei der Abholung. Auch das letzte
-- Zugfahrzeug darf der Hof selbst abgeben.
function V.rueckgabe(farmId, st, id, connection)
    local f = finde(st, id)
    if f == nil or (f.uid or "") == "" then return false end
    if V.stufe(st) >= 4 then
        HW.notifyTo(connection, farmId, "hinweis", "hw_bank_vz_rueckgabe_spaet")
        return false
    end
    local vehicle = HW.vehicles.find(farmId, f.uid)
    if vehicle == nil then
        HW.notifyTo(connection, farmId, "hinweis", "hw_bank_vz_rueckgabe_fehlt", tostring(f.name))
        return false
    end
    if HW.vehicles.inUse(vehicle) then
        HW.notifyTo(connection, farmId, "hinweis", "hw_bank_vz_rueckgabe_belegt", tostring(f.name))
        return false
    end
    local wert = HW.vehicles.valueOf(vehicle)
    local erloes = round(wert * (B.cfg("B7", "rueckgabeAnteil") or 70) / 100)
    local uid = f.uid
    f.uid = ""
    HW.vehicles.freimachen(vehicle)
    if not HW.vehicles.remove(vehicle) then
        f.uid = uid
        return false
    end
    local name = tostring(f.name)
    local rest, ueber = V.nachVerwertung(farmId, st, f, erloes, "Fahrzeug freiwillig zurueckgegeben")
    B.akte.rueckgabe(farmId, st)
    HW.log(B.ID, string.format("Hof %d: Rueckgabe %s: Wert %d, angerechnet %d, Restschuld %d, Ueberschuss %d", farmId, name, wert, erloes, rest, ueber))
    local key = rest > 0 and "hw_bank_vz_rueckgabe_rest" or "hw_bank_vz_rueckgabe_ok"
    local wertZelle = { geld = rest > 0 and rest or ueber }
    HW.notifyTo(connection, farmId, "fenster", key, name, { geld = erloes }, wertZelle)
    B.post.brief(farmId, st, { key = key, name, { geld = erloes }, wertZelle })
    V.pruefeFrei(farmId, st)
    return true
end

-- Bankgespraech, einmal je Vertrag: "pause" = einige Monate nur Zinsen; "strecken" = laengere Laufzeit, kleinere Rate.
-- Die Gebuehr fuers Strecken leiht die Bank mit (sie kommt zur Restschuld), das Konto aendert sich nicht.
function V.gespraech(farmId, st, id, art, connection)
    local f = finde(st, id)
    if f == nil or (f.plan or 0) == 1 then return false end
    if (f.gespraech or 0) == 1 then
        HW.notifyTo(connection, farmId, "hinweis", "hw_bank_vz_gespraech_schon")
        return false
    end
    if V.stufe(st) >= 3 then
        HW.notifyTo(connection, farmId, "hinweis", "hw_bank_vz_gespraech_spaet")
        return false
    end
    if art == "pause" then
        if (f.rueck or 0) > 0 then
            HW.notifyTo(connection, farmId, "hinweis", "hw_bank_vz_pause_rueck")
            return false
        end
        if (f.pause or 0) > 0 then      -- Gruender: die tilgungsfreie Zeit laeuft noch - nichts verkuerzen
            HW.notifyTo(connection, farmId, "hinweis", "hw_bank_vz_pause_laeuft")
            return false
        end
        f.pause = B.cfg("B7", "pauseMonate") or 3
        HW.notifyTo(connection, farmId, "fenster", "hw_bank_vz_pause_ok", tostring(f.name), f.pause)
        B.post.brief(farmId, st, { key = "hw_bank_vz_pause_ok", tostring(f.name), f.pause })
    elseif art == "strecken" then
        local zins = f.zins100 / 100
        local restMonate = B.finanz.plan(f.rest - (f.rueck or 0), zins, f.rate)
        local gebuehr = math.max(B.akte.p().gebuehrMin, round(f.rest * 0.01))
        local kosten = -HW.money.book(farmId, -gebuehr, "bank_fz_gebuehr")
        if kosten > 0 then
            HW.money.book(farmId, kosten, "bank_fz_auszahlung")
            f.rest = f.rest + kosten
        end
        f.zins100 = f.zins100 + round((B.cfg("B7", "streckZins") or 0.5) * 100)
        f.zinsOffen = (f.zinsOffen or 0) + (f.rueckZins or 0)
        f.rueck, f.rueckZins = 0, 0         -- der Rueckstand geht in der Restschuld auf: damit endet der Verzug dieses Vertrags
        local monate = math.min(600, restMonate) + (B.cfg("B7", "streckMonate") or 24)
        f.rate = Q.rate(f.rest, f.zins100 / 100, monate)
        local args = { tostring(f.name), { geld = f.rate }, monate + (f.pause or 0), { geld = kosten } }
        HW.notifyTo(connection, farmId, "fenster", "hw_bankv_vz_strecken_ok", args[1], args[2], args[3], args[4])
        B.post.brief(farmId, st, { key = "hw_bankv_vz_strecken_ok", args[1], args[2], args[3], args[4] })
    else
        return false
    end
    f.gespraech = 1
    B.akte.gespraech(farmId, st)
    HW.log(B.ID, string.format("Hof %d: Bankgespraech (%s) zur Finanzierung %d: Rate %d, Zins %.2f, Pause %d", farmId, art, f.id, f.rate, f.zins100 / 100, f.pause or 0))
    V.pruefeFrei(farmId, st)
    return true
end

-- ------------------------------------------------------------------ Test-Knoepfe (nur Admin, nur Testversion)

-- "verzug": die naechste Rate der juengsten Finanzierung mit Fahrzeug gilt als geplatzt (ohne Monatswechsel)
function V.testVerzug(farmId, st)
    local f = nil
    for _, g in ipairs(st.fz or {}) do
        if (g.uid or "") ~= "" and (g.plan or 0) ~= 1 then f = g end
    end
    if f == nil then return "kein finanziertes Fahrzeug - erst eines finanzieren" end
    local z = round(f.rest * f.zins100 / 100 / 100 / 12)
    f.rest = f.rest + z
    f.rueck, f.rueckZins = (f.rueck or 0) + f.rate, (f.rueckZins or 0) + z
    V.kappen(f)
    f.verpasst = (f.verpasst or 0) + 1
    HW.log(B.ID, string.format("TEST: Hof %d: Rate der Finanzierung %d als geplatzt gesetzt, Rueckstand %d", farmId, f.id, f.rueck))
    return string.format("Rate von '%s' als geplatzt gesetzt (Rueckstand %d). Jetzt 'mahn' druecken.", tostring(f.name), f.rueck)
end

-- "mahn": die Mahnleiter einen Schritt weiter, als waere ein Monat mit Spieler vergangen (ohne Raten-Einzug)
function V.testMahn(farmId, st)
    local alt = V.stufe(st)
    V.leiter(farmId, st, HW.month(), true)
    local text = string.format("TEST: Hof %d: Mahnleiter %d -> %d (Rueckstand %d)", farmId, alt, V.stufe(st), V.rueckSumme(st))
    HW.log(B.ID, text)
    return text
end
