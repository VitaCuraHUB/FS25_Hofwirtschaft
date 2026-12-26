-- FS25_Hofwirtschaft - Bank: die Startpakete - Waehlen, Vertrag, Etappen. Ein neu gegruendeter Hof darf in seinen
-- ersten aktiven Monaten (BankGruender.lua: G.wahlRest) einmal eines der Pakete aus BankPakete.lua waehlen; es
-- ersetzt die Sonderrechte des Gruenderjahrs. Nur der Hofleiter, der Server entscheidet.
-- Das Darlehen ist ein Vertrag der Bank wie eine Finanzierung ohne Fahrzeug (st.fz, gr = 1): Raten, Pause,
-- Rueckstand, Mahnleiter und "zaehlt als Schuld" kommen von dort.
--   st.gruend.d = { paket, sp (Schwerpunkt oder "alle"), betrag, fz (Nummer des Vertrags), aktiv (aktive Monate seit
--                   Unterschrift), start (Monat), frist, strafe, geschenk, gebuehrHalb, gebuehrSpaet,
--                   stand = "offen" | "fertig" | "frei" (ausgestiegen) | "insolvent" | "befreit",
--                   vorzeitig ("verfehlt": ganz zurueckzahlen zaehlt wie verfehlt), mutkarte, mut (Zaehler dazu),
--                   beste (hoechste Einnahmen aus 12 Monaten),
--                   et = Etappen, beim Waehlen aus dem Paket kopiert (spaetere Datenaenderungen wirken nicht auf
--                        laufende Vertraege), je mit s = "offen" | "nachfrist" | "ok" | "verfehlt" | "gescheitert" }
-- Ausgezahlt wird immer alles sofort. Die Versprechen sind waehlbar: je Paket "waehle" Stueck aus "liste"
-- (nach Schwerpunkt gefiltert), dazu die festen Pflichtversprechen der Etappe "stichtag".
-- Spieltests: Pruefbefehle 137 bis 175, 495 bis 622, 649 bis 659 und 701 bis 710 (Dedicated Server und Bild); mit echtem zweiten PC noch offen.

local B = HWBank
local Q = HWBankBonitaet
local D = B.darlehen

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

local function darlehenVon(st)
    return st ~= nil and st.gruend ~= nil and st.gruend.d or nil
end

local function vertrag(st, id)
    for i, f in ipairs(st.fz or {}) do
        if f.id == id and (f.gr or 0) == 1 then return f, i end
    end
    return nil
end

local function laeuft(d) return d ~= nil and d.stand == "offen" end
local function offen(e) return e.s == "offen" or e.s == "nachfrist" end
local function euro(x) return x ~= nil and HW.preis(x, HW.index()) or nil end

D.von, D.vertrag, D.laeuft, D.offen, D.euro = darlehenVon, vertrag, laeuft, offen, euro

function D.paket(id)
    for _, p in ipairs(B.PAKETE) do
        if p.id == id then return p end
    end
    return nil
end

function D.freigegeben(def, p) return def.frei == true or (p.grAlle or 0) >= 1 end

-- ------------------------------------------------------------------ Waehlen

-- nil = darf waehlen, sonst der Textschluessel des Grunds
function D.hindernis(farmId, st, p)
    if (p.grAn or 0) < 1 or darlehenVon(st) ~= nil or B.gruender.wahlRest(farmId, st, p) <= 0 then return "hw_bank_gr_nicht" end
    if st.gruend.normal then return "hw_bank_gr_nicht" end
    if B.gruender.hilfe(farmId, st) ~= nil then return "hw_bank_gr_schon_hilfe" end
    if B.akte.sperre(st) or (st.mahn ~= nil and (st.mahn.stufe or 0) > 0) then return "hw_bank_gr_sperre" end
    return nil
end

local function nein(connection, farmId, key)
    HW.notifyTo(connection, farmId, "hinweis", key)
    return false
end

-- "Normal starten": kein Versprechen, das Angebot verschwindet
function D.normal(farmId, connection)
    if not HW.isServer() then return false end
    if not HW.net.isFarmManager(connection, farmId) then return nein(connection, farmId, "hw_bankv_hk_nur_leiter") end
    local st = B.hof(farmId)
    local grund = D.hindernis(farmId, st, B.akte.p())
    if grund ~= nil then return nein(connection, farmId, grund) end
    st.gruend.normal = true
    HW.log(B.ID, string.format("Hof %d: normal gestartet, kein Startpaket", farmId))
    HW.notify(farmId, "hinweis", "hw_bank_gr_normal_ok")
    return true
end

-- ein Vertrag der Bank ohne Fahrzeug. art: 1 Darlehen des Pakets, 2 Strafe, 3 Rueckzahlplan
function D.neuerVertrag(st, art, name, betrag, zins100, rate, monate, pause, wer, werId)
    st.fz = st.fz or {}
    st.fzNr = (st.fzNr or 0) + 1
    local f = { id = st.fzNr, uid = "", name = name, xml = "", preis = 0, anzahlung = 0, betrag = betrag, rest = betrag,
        zins100 = zins100, rate = rate, monate = monate, start = HW.month(), gezahlt = 0, verpasst = 0, offen = 0,
        ausweg = 0, rueck = 0, rueckZins = 0, plan = 0, pause = pause, gespraech = 0, brauchte = 0, gr = art,
        wer = wer, werId = werId }
    st.fz[#st.fz + 1] = f
    return f
end

local function folgenKopie(liste)
    if liste == nil then return nil end
    local out = {}
    for i, x in ipairs(liste) do
        out[i] = { art = x.art, plus = x.plus, anteil = x.anteilRestschuld, monate = x.monate, raten = x.raten, betrag = euro(x.betrag),
            best = x.anteilBestesEinnahmenJahr, hoechstens = euro(x.hoechstens), prozent = x.prozent,
            freibetrag = euro(x.freibetrag) }
    end
    return out
end

-- ein Kriterium aus den Daten als Kopie mit Preisen von heute
function D.kriteriumKopie(k)
    local geld = D.KRITERIEN[k.id] ~= nil and D.KRITERIEN[k.id].geld
    local tier, alter = nil, nil
    if k.tier ~= nil then
        tier = {}
        for t, art in ipairs(k.tier) do tier[t] = art end
    end
    if k.alter ~= nil then
        alter = {}
        for art, monate in pairs(k.alter) do alter[art] = monate end
    end
    return { id = k.id, tier = tier, quelle = k.quelle, alter = alter, ohne = k.ohne, mindestpreis = k.mindestpreis,
        wert = geld and euro(k.wert) or k.wert, allein = geld and euro(k.allein) or k.allein }
end

-- die waehlbaren Versprechen eines Pakets fuer diesen Schwerpunkt: Liste und Nachschlagen nach Name
function D.liste(def, sp)
    local out, nach = {}, {}
    for _, k in ipairs(def.liste or {}) do
        local passt = k.sp == nil
        for _, x in ipairs(k.sp or {}) do passt = passt or x == sp end
        if passt then
            out[#out + 1] = k
            nach[D.kritName(k)] = k
        end
    end
    return out, nach
end

-- die gewaehlten Versprechen (args.v1 .. args.vn): genau "waehle" verschiedene aus der Liste, sonst nil
local function gewaehlt(def, sp, args)
    local liste, nach = D.liste(def, sp)
    local out, schon = {}, {}
    for i = 1, math.min(def.waehle or 0, #liste) do
        local name = args["v" .. i]
        if nach[name] == nil or schon[name] then return nil end
        schon[name] = true
        out[i] = nach[name]
    end
    return out
end

-- die Etappen eines Pakets fuer diesen Schwerpunkt, als eigene Kopie; beim Stichtag kommen die Versprechen dazu.
-- Laufende Vertraege lesen Ziele, Fristen und Folgen nur aus dieser Kopie (d.et, d.frist, im Spielstand),
-- nie live aus B.PAKETE: geaenderte Paketzahlen treffen nur neu gewaehlte Pakete (Test test_41_tempo.lua).
local function kopie(def, sp, wahl)
    local out = {}
    for i, e in ipairs(def.etappen[sp] or {}) do
        local n = { id = e.id, nach = e.nach, s = "offen", k = {},
            geschafft = folgenKopie(e.geschafft), geschafftNachFrist = folgenKopie(e.geschafftNachFrist),
            verfehlt = folgenKopie(e.verfehlt), unter50 = folgenKopie(e.unter50) }
        for _, k in ipairs(e.k) do n.k[#n.k + 1] = D.kriteriumKopie(k) end
        if e.id == "stichtag" then
            for _, k in ipairs(wahl) do n.k[#n.k + 1] = D.kriteriumKopie(k) end
        end
        if e.nachfrist ~= nil then
            n.nachfrist = { monate = e.nachfrist.monate, ab = e.nachfrist.ab, faktor = e.nachfrist.faktor }
        end
        out[i] = n
    end
    return out
end

function D.zinsVon(def) return math.max(0, B.basisZins(B.manager()) + (def.zins or 0)) end

-- args = { paket = Kennung, schwerpunkt = Kennung (nur bei Paketen mit Wahl), v1 .. vn = gewaehlte Versprechen,
--          mut = Mutkarte oder "keine" }
function D.waehlen(farmId, args, connection)
    if not HW.isServer() then return false end
    if not HW.net.isFarmManager(connection, farmId) then return nein(connection, farmId, "hw_bankv_hk_nur_leiter") end
    local p = B.akte.p()
    local st = B.hof(farmId)
    local def, sp = D.paket(args.paket), "alle"
    if def ~= nil and def.schwerpunkte ~= nil then
        sp = nil
        for _, x in ipairs(def.schwerpunkte) do
            if x == args.schwerpunkt then sp = x end
        end
    end
    if def == nil or sp == nil then return nein(connection, farmId, "hw_bankv_hk_fehler") end
    local grund = D.hindernis(farmId, st, p)
    if grund ~= nil then return nein(connection, farmId, grund) end
    if not D.freigegeben(def, p) then return nein(connection, farmId, "hw_bank_gr_spaeter") end
    local wer, werId = HW.net.userOf(connection)
    if werId ~= "" and B.gruenderKonten["d:" .. werId] then return nein(connection, farmId, "hw_bank_gr_schon") end
    -- harte Altschuld aus einem geloeschten Hof (Admin, der vor dem ersten Geschaeft noch nicht zaehlt): kein Paket
    local alt = B.schulden[werId] or 0
    if alt > 0 and (B.vorbelastet[werId] ~= nil or alt > (B.schuldenSanft[werId] or 0)) then
        return nein(connection, farmId, "hw_bankv_gr_altschuld")
    end
    local wahl = gewaehlt(def, sp, args)
    if wahl == nil then return nein(connection, farmId, "hw_bank_gr_wahl_falsch") end
    local mut = nil
    if args.mut ~= nil and args.mut ~= "keine" then
        mut = D.mutNeu(args.mut, def.id, betrag or euro(def.betrag))
        if mut == nil then return nein(connection, farmId, "hw_bank_gr_mut_nicht") end
    end

    local betrag = euro(def.betrag)
    local zins = D.zinsVon(def)
    local rate = Q.rate(betrag, zins, def.laufzeit)
    if HW.money.book(farmId, betrag, "bank_fz_auszahlung") == 0 then return nein(connection, farmId, "hw_bankv_hk_fehler") end
    local f = D.neuerVertrag(st, 1, HW.menu.text("hw_bank_gr_name"), betrag, round(zins * 100), rate, def.laufzeit, def.pause or 0, wer, werId)
    local d = { paket = def.id, sp = sp, betrag = betrag, fz = f.id, aktiv = 0, start = HW.month(), frist = def.frist,
        beste = 0, geschenk = euro(def.geschenk), gebuehrHalb = euro(def.gebuehrHalb),
        gebuehrSpaet = euro(def.gebuehrSpaet), stand = "offen", q = {}, pm = {}, m = {}, leute = {}, et = kopie(def, sp, wahl), vorzeitig = def.vorzeitig,
        mutkarte = mut, mut = { done = 0, missed = 0, lose = 0, winter = 0, sonder = 0, alt = {} } }
    st.gruend.d = d
    if werId ~= "" then B.gruenderKonten["d:" .. werId] = true end
    local namen = {}
    for i, k in ipairs(wahl) do namen[i] = D.kritName(k) end
    HW.log(B.ID, string.format("Hof %d: Startpaket %s / %s: %d, Zins %.2f, versprochen: %s, gewaehlt von '%s'",
        farmId, def.id, sp, betrag, zins, table.concat(namen, ", "), wer))
    pcall(B.akte.vertrag, farmId, st, false)
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_start", { key = "hw_bank_gr_paket_" .. def.id, { geld = betrag } }, { geld = betrag } })
    HW.notify(farmId, "hinweis", "hw_bank_gr_gezahlt", { geld = betrag })
    return true
end

-- ------------------------------------------------------------------ Folgen

function D.neueRate(f)
    f.rate = Q.rate(f.rest, f.zins100 / 100, math.max(1, f.monate - (f.gezahlt or 0)))
end

-- der Strafen-Eintrag des Stichtags (Folgen "verfehlt"), egal ob aus den Daten oder aus der Kopie
function D.strafEintrag(etappen)
    for _, e in ipairs(etappen or {}) do
        if e.id == "stichtag" then
            for _, x in ipairs(e.verfehlt or {}) do
                if x.art == "strafe" then return x end
            end
        end
    end
    return nil
end

-- Hoehe der Strafe: der Mindestbetrag, bei viel Umsatz ein Anteil der besten 12 Monate seit Unterschrift, gedeckelt
function D.strafHoehe(d, x)
    if x == nil then return 0 end
    local mindest = x.betrag or 0
    if x.best == nil then return mindest end
    local anteil = math.floor((d.beste or 0) * x.best / 100)
    return math.max(mindest, math.min(x.hoechstens or anteil, anteil))
end

local function folgen(farmId, st, d, liste)
    for _, x in ipairs(liste or {}) do
        local fn = D.FOLGEN[x.art]
        if fn ~= nil then fn(farmId, st, d, (vertrag(st, d.fz)), x)
        else HW.warnOnce("grfolge:" .. tostring(x.art), "Startpaket: Folge unbekannt: " .. tostring(x.art)) end
    end
end

-- ------------------------------------------------------------------ Monatswechsel

function D.frist(e)
    return e.nach + (e.s == "nachfrist" and e.nachfrist.monate or 0)
end

-- Stand eines Ziels: ist, soll, erreicht, Prozent. heute = beim Besitz der heutige Stand statt des kleinsten.
-- In der Nachfrist muss das Fehlende an Einnahmen doppelt NEU verdient werden (e.q sammelt ab dann).
function D.kritStand(farmId, st, d, e, k, heute)
    if e.s == "nachfrist" and k.rest ~= nil then
        local ist = D.einnahmen({ q = e.q or {} }, k.quelle)
        local ok = ist >= k.rest
        return ist, k.rest, ok, ok and 100 or math.floor(ist * 100 / math.max(1, k.rest))
    end
    local soll = D.soll(d, k)
    local ist, ok, prozent = D.messen(farmId, st, d, k, soll, not heute)
    return ist, soll, ok, prozent
end

-- alle Kriterien einer Etappe: erfuellt, schwaechster Stand in Prozent
function D.etappeStand(farmId, st, d, e, heute)
    local alle, tief = true, 100
    for _, k in ipairs(e.k) do
        local _, _, ok, prozent = D.kritStand(farmId, st, d, e, k, heute)
        alle, tief = alle and ok, math.min(tief, prozent)
    end
    return alle, tief
end

local function erfuellt(farmId, st, d, e)
    local nachfrist = e.s == "nachfrist"
    e.s = "ok"
    if e.id ~= "stichtag" then return end
    -- erst in der Nachfrist geschafft: keine Strafe, aber auch kein Geschenk (ausser das Paket nennt eigene Folgen)
    folgen(farmId, st, d, nachfrist and (e.geschafftNachFrist or {}) or e.geschafft)
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_erfuellt" })
    HW.notify(farmId, "fenster", "hw_bank_gr_erfuellt")
    D.meldeAlle(farmId, true)
end

local function verfehlt(farmId, st, d, e, tief)
    local liste = e.verfehlt
    e.s = "verfehlt"
    if tief < 50 and e.unter50 ~= nil then liste, e.s = e.unter50, "gescheitert" end
    if liste == nil then return end
    folgen(farmId, st, d, liste)
    if e.id ~= "stichtag" then
        B.post.brief(farmId, st, { key = "hw_bank_gr_post_pruefung" })
        HW.notify(farmId, "fenster", "hw_bank_gr_post_pruefung")
        return
    end
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_" .. e.s })
    HW.notify(farmId, "fenster", "hw_bank_gr_verfehlt")
    D.meldeAlle(farmId, false)
end

D.verfehltStichtag = verfehlt

-- Nachfrist: je Einnahmen-Ziel festhalten, was noch neu zu verdienen ist (Fehlendes mal Faktor)
local function nachfristBeginn(farmId, st, d, e)
    for _, k in ipairs(e.k) do
        if k.id == "einnahmen" and e.nachfrist.faktor ~= nil then
            local ist, soll = D.kritStand(farmId, st, d, e, k, true)
            k.rest = math.max(0, soll - ist) * e.nachfrist.faktor
        end
    end
    e.s, e.q = "nachfrist", {}
    local teuer = D.verfehltMonat(st, d, e)
    if teuer > 0 then
        B.post.brief(farmId, st, { key = "hw_bank_gr_post_nachfrist_geld", e.nachfrist.monate, { geld = teuer } })
        HW.notify(farmId, "fenster", "hw_bank_gr_nachfrist_geld", e.nachfrist.monate, { geld = teuer })
    else
        B.post.brief(farmId, st, { key = "hw_bank_gr_post_nachfrist", e.nachfrist.monate })
        HW.notify(farmId, "fenster", "hw_bank_gr_nachfrist", e.nachfrist.monate)
    end
end

-- Halbzeit: alle Versprechen geschafft oder auf Kurs (dieselben Woerter wie auf der Seite)
function D.aufKurs(farmId, st, d, e)
    for _, k in ipairs(e.k) do
        local ist, soll = D.kritStand(farmId, st, d, e, k)
        local wort = D.wort(d, e, k, ist, soll)
        if wort ~= "hw_bank_gr_w_geschafft" and wort ~= "hw_bank_gr_w_kurs" then return false end
    end
    return #e.k > 0
end

-- d.zweit: 1 = ein zweites kleines Geraet auf Raten ist erlaubt, 2 = genutzt
function D.zweitesKlein(st)
    local d = darlehenVon(st)
    return d ~= nil and d.zweit == 1 and d.stand ~= "insolvent"
end

function D.zweitesGenutzt(st)
    local d = darlehenVon(st)
    if d ~= nil and d.zweit == 1 then d.zweit = 2 end
end

local function halbzeitBelohnung(farmId, st, d, e)
    if d.zweit ~= nil or e.s ~= "offen" or not D.aufKurs(farmId, st, d, e) then return end
    if B.akte.sperre(st) or B.verzug.stufe(st) > 0 then return end     -- bei Mahnung oder Rueckstand kein Lob
    d.zweit = 1
    -- dass es jetzt nur um ein kleines Geraet geht, ist kein eigener Brief wert
    local b = st.bon
    if b ~= nil and b.zutrauenAlt ~= nil and (b.zutrauen or 0) < 0 then b.zutrauenAlt = 0 end
    local p = B.akte.p()
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_zweit", p.auswegAnzahlung, { geld = p.auswegKreditMax } })
    HW.notify(farmId, "hinweis", "hw_bank_gr_msg_zweit")
    HW.log(B.ID, string.format("Hof %d: Startpaket zur Halbzeit auf Kurs - einmal ein zweites kleines Geraet erlaubt", farmId))
end

-- jetzt = abrechnen, auch ohne Nachfrist (Hoechstdauer)
local function etappe(farmId, st, d, e, aktiv, jetzt)
    local alle, tief = D.etappeStand(farmId, st, d, e)
    local amStichtag = jetzt or (aktiv and d.aktiv >= D.frist(e))
    -- in der Nachfrist zaehlt es, sobald es reicht
    if alle and (amStichtag or (e.s == "nachfrist" and aktiv)) then
        erfuellt(farmId, st, d, e)
    elseif amStichtag then
        -- ob es "knapp" war, entscheidet beim Besitz der heutige Stand (spaet gekauft ist nicht verfehlt)
        local _, heute = D.etappeStand(farmId, st, d, e, true)
        if not jetzt and e.s == "offen" and e.nachfrist ~= nil and heute >= e.nachfrist.ab then
            nachfristBeginn(farmId, st, d, e)
        else
            verfehlt(farmId, st, d, e, e.s == "offen" and math.max(tief, heute) or tief)
        end
        HW.log(B.ID, string.format("Hof %d: Startpaket, Etappe %s nach %d Monaten: %s (schwaechstes Ziel %d %%)",
            farmId, tostring(e.id), d.aktiv, e.s, tief))
    elseif aktiv and e.id == "stichtag" then
        -- Erinnerung bei halber Zeit sowie 6 und 3 Monate vor dem Ende
        local rest = D.frist(e) - d.aktiv
        local halb = d.aktiv >= math.floor(e.nach / 2) and not e.halb
        local sechs = rest <= 6 and not e.sechs and e.nach > 12
        local drei = rest <= 3 and not e.drei
        if halb or sechs or drei then
            e.halb, e.sechs, e.drei = e.halb or halb, e.sechs or sechs, e.drei or drei
            local brief = { key = "hw_bank_gr_post_erinnerung", rest, tief }
            if drei then brief = { key = "hw_bank_gr_post_drei", rest }
            elseif sechs then brief = { key = "hw_bank_gr_post_sechs", rest } end
            local teuer = D.verfehltMonat(st, d, e)
            if teuer > 0 then       -- eigene Texte mit Betrag: alte Briefe behalten ihren alten Schluessel
                brief.key = brief.key .. "_geld"
                brief[#brief + 1] = { geld = teuer }
                B.post.brief(farmId, st, brief)
                HW.sammel(farmId, "hw_bank_gr_s_erinnerung_geld", rest, { geld = teuer })
            else
                B.post.brief(farmId, st, brief)
                HW.sammel(farmId, "hw_bank_gr_s_erinnerung", rest)
            end
        end
        if halb then halbzeitBelohnung(farmId, st, d, e) end
    end
end

-- S: je Monatswechsel, vor dem Raten-Einzug. aktiv = im abgelaufenen Monat war jemand vom Hof online.
function D.monat(farmId, st, monat, aktiv)
    local d = darlehenVon(st)
    if d ~= nil and d.stand == "insolvent" then return D.insolvenzMonat(farmId, st, d, aktiv) end
    if not laeuft(d) or D.pruefeAbgeloest(farmId, st) then return end
    if aktiv then
        d.aktiv = d.aktiv + 1
        D.buchen(farmId, st, d)
        D.mutBuchen(d, monat)
    end
    d.pm = {}
    -- Uhr anhalten hilft nicht: nach der doppelten Frist in Spielmonaten wird nach Stand abgerechnet
    local jetzt = false
    for _, e in ipairs(d.et) do
        if e.id == "stichtag" then
            local bleibt = e.nach * B.GRUENDER_REGELN.hoechstFaktor - (HW.month() - d.start)
            jetzt = bleibt <= 0
            if bleibt <= 6 and not jetzt and not d.warnung then
                d.warnung = true
                B.post.brief(farmId, st, { key = "hw_bank_gr_post_hoechst", bleibt })
                HW.sammel(farmId, "hw_bank_gr_s_hoechst", bleibt)
            end
        end
    end
    for _, e in ipairs(d.et) do
        if offen(e) and d.stand == "offen" then
            -- die Mutkarte zaehlt am Vertragsende, vor den Folgen (ein Erlass soll noch wirken)
            if e.id == "stichtag" and (jetzt or (aktiv and d.aktiv >= e.nach)) then D.mutAbrechnen(farmId, st, d) end
            etappe(farmId, st, d, e, aktiv, jetzt and e.id == "stichtag")
            -- der Stichtag beendet das Paket
            if e.id == "stichtag" and not offen(e) then
                d.stand = "fertig"
                for _, x in ipairs(d.et) do
                    if offen(x) then x.s = "verfehlt" end
                end
            end
        end
    end
end

-- ------------------------------------------------------------------ Laden

function D.lesen(text)
    local d = HW.codec.decode(text)
    if type(d) ~= "table" or type(d.paket) ~= "string" or type(d.stand) ~= "string" then return nil end
    d.m = type(d.m) == "table" and d.m or {}
    d.leute = type(d.leute) == "table" and d.leute or {}
    d.q = type(d.q) == "table" and d.q or {}
    d.pm = type(d.pm) == "table" and d.pm or {}
    d.aktiv = tonumber(d.aktiv) or 0
    d.start = tonumber(d.start) or HW.month()
    d.beste = tonumber(d.beste) or 0
    if d.stand == "insolvent" and type(d.ins) ~= "table" then return nil end
    local et = {}
    for _, e in ipairs(type(d.et) == "table" and d.et or {}) do
        e.k, e.auszahlung = e.k or {}, e.auszahlung or 0
        et[#et + 1] = e
    end
    d.et = et
    return d
end
