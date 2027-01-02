-- FS25_Hofwirtschaft - Modul 2 Programme: die Karten der Seite "Foerderung" (nur Server).
-- PG.karten(farmId) baut aus den Lieferanten (PG.angebote, PG.leihen, PG.waisen, AMT.bauKarten, PG.p8Karten) und
-- den laufenden Geld-Programmen eine flache Liste. Fehlt ein Lieferant oder wirft er, gilt seine Liste als leer.
-- Aufbau einer Karte: docs/KONZEPT-FOERDERUNG.md, Abschnitt "Datenvertrag". Texte sind Schluessel oder Zellen
-- ({ key = "hw_x", ... }, { geld = n }, { monat = n }); uebersetzt wird am Spieler-PC (HW.menu.cell).
-- Texte: l10n/parts/pgs_de.xml / pgs_en.xml, Vorsatz hw_pgs_. Nur ASCII.

PG = PG or {}
local unpack = unpack or table.unpack

PG.KARTEN_RECHT = "BUY_VEHICLE"      -- alles, was ein Fahrzeug bringt, nimmt oder kauft

-- feste Nummern von RedTapes eigenen Programmen (system/SchemeList.lua): Vorfuehrungen sind Leihen
local RT_LEIHE = { [6] = true, [9] = true }
local RT_TEXT = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [9] = true,
    [10] = true }
local RT_TIERE = { [2] = true, [3] = true }

local function T(key, ...)
    if select("#", ...) == 0 then return key end
    return { key = key, ... }
end

local function zahl(v) return tonumber(v) end

-- eine Nachkommastelle, ganze Zahlen ohne
local function rund1(v) return math.floor((tonumber(v) or 0) * 10 + 0.5) / 10 end

local function komma(v)
    v = rund1(v)
    if v == math.floor(v) then return string.format("%d", v) end
    return (string.format("%.1f", v))
end

-- Zahl als Zelle: ganze Zahlen bleiben Zahlen, sonst eine Nachkommastelle in der Schreibweise des Spieler-PCs
local function zahlZelle(v)
    v = rund1(v)
    if v == math.floor(v) then return v end
    return { key = "hw_pgs_zahl_1", v }
end

local function liste(name, fn, farmId)
    if type(fn) ~= "function" then return {} end
    local ok, res = pcall(fn, farmId)
    if not ok then
        HW.warnOnce("pgs:" .. name, "Foerderkarten: " .. name .. " wirft: " .. tostring(res))
        return {}
    end
    return type(res) == "table" and res or {}
end

local function rtSchemes()
    local t = HW.access.env(HW.access.RT, "RTSchemes")
    return type(t) == "table" and t or {}
end

local function marke(pfad)
    local name = nil
    pcall(function()
        local item = PG.shopEintrag(pfad)
        if item ~= nil then name = g_brandManager.indexToBrand[item.brandIndex].title end
    end)
    return name
end

local function pfadVon(scheme, e)
    local p = scheme.props or {}
    local pfad = (e ~= nil and e.pfad) or p.leihPfad or p.vehicleToSpawn1
    if pfad == nil and p.leihId ~= nil and PGL ~= nil and PGL.byId ~= nil and PGL.byId[p.leihId] ~= nil then
        pfad = PGL.byId[p.leihId].pfad
    end
    return pfad
end

local function knopf(aktion, titel, frage, recht)
    return { aktion = aktion, titel = titel, frage = frage, recht = recht }
end

local function annehmenKnopf(frage, mitMaschine)
    return knopf("annehmen", "hw_pgs_btn_annehmen", frage, mitMaschine and PG.KARTEN_RECHT or nil)
end

-- Sorte aus der Art des Programms; RedTapes eigene (prog = nil) nach der Nummer
local function sorteVon(scheme, prog)
    if prog == nil then return RT_LEIHE[scheme.schemeIndex] and "testen" or "geld" end
    if prog.art == "test" then return "testen" end
    if prog.art == "auflage" then return "aufgabe" end
    return "geld"
end

local function revierVon(scheme, prog)
    local r = scheme.props ~= nil and scheme.props.revier or nil
    if r == "feld" or r == "tiere" then return r end
    if prog == nil then return RT_TIERE[scheme.schemeIndex] and "tiere" or "feld" end
    if prog.art == "tierwohl" or prog.prog == "p1_lader" then return "tiere" end
    if prog.art == "diesel" then return nil end
    return "feld"
end

local function neueRegel(scheme) return scheme.props ~= nil and scheme.props.regel == "2" end

local function rtName(scheme)
    local info = rtSchemes()[scheme.schemeIndex]
    return info ~= nil and info.name or "hw_pgs_titel_unbekannt"
end

-- Ueberschrift: bei Geraeten das Geraet, sonst der Name des Programms
local function titelVon(scheme, prog)
    local p = scheme.props or {}
    if prog == nil then
        if RT_LEIHE[scheme.schemeIndex] and p.titel ~= nil then return p.titel end
        return rtName(scheme)
    end
    if prog.art == "test" or prog.art == "auflage" then return p.titel or ("hw_pg_" .. prog.prog .. "_name") end
    if prog.art == "kultur" then return "hw_pg_p3_kultur_name" end
    return "hw_pg_" .. prog.prog .. "_name"
end

local function absender(sorte, scheme, prog, pfad)
    if sorte == "testen" then return "hw_pgs_von_haendler" end
    if sorte == "aufgabe" then
        local m = marke(pfad)
        if m ~= nil and m ~= "" then return T("hw_pgs_von_hersteller", m) end
        return "hw_pgs_von_ring"
    end
    if prog ~= nil and prog.art == "diesel" then return "hw_pgs_von_zoll" end
    if prog == nil and scheme.schemeIndex == 8 then return "hw_pgs_von_gemeinde" end
    return "hw_pgs_von_amt"
end

-- Shopname eines Geraets mit Marke, nil wenn der Haendler es nicht kennt
local function shopName(pfad)
    local name = nil
    pcall(function()
        local item = PG.shopEintrag(pfad)
        if item == nil or item.name == nil then return end
        local m = marke(pfad) or ""
        name = (m ~= "" and string.find(string.lower(item.name), string.lower(m), 1, true) == nil) and (m .. " " .. item.name) or item.name
    end)
    return name
end

-- alle Geraete eines Angebots oder Programms: { pfad, name }. Zuerst PG.geraete (Logik), sonst RedTapes vehicleToSpawnN.
local function geraeteVon(scheme)
    local out = {}
    local function nimm(pfad, name)
        if type(pfad) ~= "string" or pfad == "" then return end
        if name == nil or name == "" or name == "?" then name = shopName(pfad) end
        out[#out + 1] = { pfad = pfad, name = name or "hw_pgs_geraet" }
    end
    for _, g in ipairs(liste("PG.geraete", PG.geraete, scheme)) do
        if type(g) == "table" then nimm(g.pfad, g.name) end
    end
    if #out == 0 then
        local p = scheme.props or {}
        local i = 1
        while p["vehicleToSpawn" .. i] ~= nil do
            nimm(p["vehicleToSpawn" .. i])
            i = i + 1
        end
    end
    return out
end

-- Name fuer Zeilen und Rueckfragen: gespeicherter Name, sonst die Shopnamen, zuletzt der Name des Programms
local function geraeteName(scheme, bilder, ersatz)
    local p = scheme.props or {}
    local name = p.namen or p.titel
    if name ~= nil and name ~= "" then return name end
    local namen = {}
    for _, g in ipairs(bilder or {}) do
        if g.name ~= "hw_pgs_geraet" then namen[#namen + 1] = g.name end
    end
    if #namen > 0 then return table.concat(namen, " + ") end
    return ersatz or rtName(scheme)
end

local function mitBildern(karte, bilder)
    if #bilder > 0 then
        karte.bilder = bilder
        karte.bild = bilder[1].pfad
    end
end

-- Ziel einer Aufgabe mit Einheit
local function zielText(ziel, einheit)
    if einheit == nil or einheit == "ha" then return T("hw_pgs_tust_ha", zahlZelle(ziel)) end
    if einheit == "h" then return T("hw_pgs_tust_stunden", zahlZelle(ziel)) end
    return T("hw_pgs_tust_menge", zahlZelle(ziel), einheit)
end

local function balkenVon(ist, soll, einheit)
    ist, soll = zahl(ist) or 0, zahl(soll)
    if soll == nil or soll <= 0 then return nil end
    ist = math.min(math.max(ist, 0), soll)
    local key = "hw_pgs_balken_menge"
    local args = { key = key, komma(ist), komma(soll), einheit or "" }
    if einheit == nil or einheit == "ha" then
        args = { key = "hw_pgs_balken_ha", zahlZelle(ist), zahlZelle(soll) }
    elseif einheit == "h" then
        args = { key = "hw_pgs_balken_stunden", zahlZelle(ist), zahlZelle(soll) }
    end
    return { ist = rund1(ist), soll = rund1(soll), text = args }
end

local function kaufpreisAngebot(scheme)
    local lp = zahl(scheme.props.listenpreis)
    if lp == nil then return nil end
    return PGR.kaufpreis(lp, zahl(scheme.props.rabatt) or PGR.RABATT.D)
end

-- ------------------------------------------------------------------ Angebote

local function angebotTexte(karte, scheme, prog)
    local p = scheme.props or {}
    local monate = zahl(p.monate) or 1
    local dauer = PG.monate(monate)
    local name = geraeteName(scheme, karte.bilder, karte.titel)
    if prog ~= nil and (prog.art == "test" or prog.art == "auflage") then
        karte.bekommst = T("hw_pgs_bek_leih", name)
        karte.bis = neueRegel(scheme) and T("hw_pgs_bis_volle", dauer) or T("hw_pgs_bis_annahme", dauer)
        local preis = kaufpreisAngebot(scheme)
        if prog.art == "test" then
            karte.tust = "hw_pgs_tust_nichts"
            karte.ende = preis ~= nil and T("hw_pgs_ende_testen", { geld = preis }) or "hw_pgs_ende_testen_ohne"
            return T("hw_pgs_frage_testen", name, dauer), true
        end
        local ziel = zahl(p.ziel)
        -- neue Regel: das Ziel steht erst bei der Annahme in den Props, es richtet sich nach der Flaeche des Hofs
        if ziel == nil and neueRegel(scheme) and prog.art == "auflage" then ziel = PG.zielHa(karte.farmId) end
        if ziel ~= nil then
            karte.tust = zielText(ziel, p.einheit)
        else
            karte.tust = zielText(zahl(p.stunden) or PGR.p2Stunden(monate, PG.cfg("P2", "stundenJeMonat")), "h")
        end
        if neueRegel(scheme) then
            local praemie = ziel ~= nil and PGR.runden(ziel * (zahl(p.praemieHa) or 0)) or 0
            if praemie <= 0 then praemie = nil end
            karte.ende = praemie ~= nil and T("hw_pgs_ende_aufgabe_geld", { geld = praemie }) or "hw_pgs_ende_aufgabe"
        else
            karte.ende = T("hw_pgs_ende_aufgabe_alt", zahl(p.rabattErfuellt) or PG.cfg("P2", "rabattErfuellt"))
        end
        return T("hw_pgs_frage_aufgabe", name, dauer, karte.tust), true
    end
    if prog ~= nil and prog.art == "kultur" then
        local frucht = p.titelKultur or "?"
        local maschine
        if karte.reiter == "laeuft" then
            maschine = p.mit == "1"
        else
            maschine = p.maschine == "1" and HW.plan.get(karte.farmId, "p3_maschine") == "mit"
        end
        karte.bekommst = maschine and T("hw_pgs_bek_kultur_masch", p.titel or "?") or "hw_pgs_bek_kultur"
        if not maschine and karte.reiter == "angebot" and p.maschine == "1" then karte.bekommst = "hw_pgs_bek_kultur_ohne_wahl" end
        karte.tust = T("hw_pgs_tust_kultur", zahlZelle(PG.cfg("P3", "minHa")), frucht)
        karte.bis = "hw_pgs_bis_kultur"
        karte.ende = maschine and "hw_pgs_ende_kultur_masch" or "hw_pgs_ende_kultur"
        return T("hw_pgs_frage_kultur", frucht), maschine
    end
    if prog ~= nil and prog.art == "bluehstreifen" then
        karte.bekommst = T("hw_pgs_bek_blueh", zahlZelle(PG.cfg("P4", "maxHa")))
        karte.tust, karte.bis, karte.ende = "hw_pgs_tust_blueh", "hw_pgs_bis_blueh", "hw_pgs_ende_blueh"
    elseif prog ~= nil and prog.art == "tierwohl" then
        karte.bekommst, karte.tust = "hw_pgs_bek_tierwohl", "hw_pgs_tust_tierwohl"
        karte.bis, karte.ende = "hw_pgs_bis_dauer", "hw_pgs_ende_dezember"
    elseif prog ~= nil and prog.art == "diesel" then
        karte.bekommst, karte.tust = "hw_pgs_bek_diesel", "hw_pgs_tust_diesel"
        karte.bis, karte.ende = "hw_pgs_bis_dauer", "hw_pgs_ende_dezember"
    else
        local i = scheme.schemeIndex
        if RT_TEXT[i] then
            local s = "hw_pgs_rt" .. i
            karte.bekommst, karte.tust, karte.bis, karte.ende = s .. "_bek", s .. "_tust", s .. "_bis", s .. "_ende"
        else
            local info = rtSchemes()[i]
            karte.bekommst, karte.bis, karte.ende = "hw_pgs_bek_geld", "hw_pgs_bis_dauer", "hw_pgs_ende_programm"
            karte.tust = info ~= nil and info.description or "hw_pgs_tust_siehe"
        end
    end
    return T("hw_pgs_frage_geld", karte.titel), RT_LEIHE[scheme.schemeIndex] == true and prog == nil
end

local function angebotKarte(farmId, a)
    local scheme, prog = a.scheme, a.prog
    if type(scheme) ~= "table" or scheme.id == nil then return nil end
    local sorte = sorteVon(scheme, prog)
    local pfad = pfadVon(scheme)
    local karte = { id = tostring(scheme.id), reiter = "angebot", sorte = sorte, revier = revierVon(scheme, prog),
        von = absender(sorte, scheme, prog, pfad), titel = titelVon(scheme, prog), bild = pfad, status = "neu", knoepfe = {},
        farmId = farmId, kultur = prog ~= nil and prog.art == "kultur" or nil }
    mitBildern(karte, geraeteVon(scheme))
    local frage, mitMaschine = angebotTexte(karte, scheme, prog)
    karte.farmId = nil
    -- Kultur ohne Maschine: keine Bilder von Geraeten, die es nicht gibt
    if prog ~= nil and prog.art == "kultur" and not mitMaschine then karte.bild, karte.bilder = nil, nil end
    if type(a.grundKey) == "table" then
        karte.status, karte.grund = "gesperrt", a.grundKey
    elseif a.grundKey ~= nil then
        karte.status = "gesperrt"
        karte.grund = a.grundWert ~= nil and { key = a.grundKey, a.grundWert } or a.grundKey
    else
        karte.knoepfe[1] = annehmenKnopf(frage, mitMaschine)
    end
    return karte
end

-- ------------------------------------------------------------------ Laufende Programme

-- Braucht "zurueckgeben" oder "beenden" dieses Programms das Kaufrecht? Nur, wenn ein Geraet daran haengt.
function PG.brauchtKaufrecht(scheme, prog)
    local p = scheme.props or {}
    if prog ~= nil then
        return prog.art == "test" or prog.art == "auflage" or (prog.art == "kultur" and p.mit == "1")
    end
    return #(scheme.vehicles or {}) > 0 or p.vehicleToSpawn1 ~= nil or scheme.pendingVehicleUniqueIds ~= nil
end

local function zurueckKnopf(karte, frage)
    return knopf("zurueckgeben", "hw_pgs_btn_zurueck", frage, PG.KARTEN_RECHT)
end

-- eigene Aktion: eine alte Rueckfrage "zurueckgeben" darf nie das ganze Programm beenden
local function beendenKnopf(titel, scheme, prog)
    return knopf("beenden", "hw_pgs_btn_beenden", T("hw_pgs_frage_beenden", titel),
        PG.brauchtKaufrecht(scheme, prog) and PG.KARTEN_RECHT or nil)
end

local function laeuftStatus(ende, geschafft)
    if geschafft then return "geschafft" end
    if ende ~= nil and ende - HW.month() <= 1 then return "endet" end
    return "laeuft"
end

-- Kultur: Hektar-Satz, wie PGR.p3Praemie rechnet
local function kulturSatz(mitMaschine)
    local satz = (PG.cfg("P3", "praemieHa") or 1000) * ((mitMaschine and (PG.cfg("P3", "mitMaschineProzent") or 60) or 100) / 100)
    return PGR.runden(PGR.mal(satz, HW.index()))
end

local function kulturPraemie(ha, mitMaschine)
    local betrag = PGR.p3Praemie(ha, mitMaschine, PG.cfg("P3", "praemieHa"), PG.cfg("P3", "minHa"), PG.cfg("P3", "maxHa"),
        PG.cfg("P3", "mitMaschineProzent"), HW.index())
    return betrag
end

local function preisGut(p)
    local lp = zahl(p.listenpreis)
    if lp == nil then return nil end
    return PGR.kaufpreis(lp, zahl(p.rabattGut) or PGR.NEU.rabattGut)
end

local function kaufKnopf(frage)
    return knopf("kaufen", "hw_pgs_btn_kaufen", frage, PG.KARTEN_RECHT)
end

-- Kultur mit gelieferter Maschine: Praemie und Kaufpreis
local function kulturZeilen(karte, e, scheme, name)
    local p = scheme.props or {}
    local run = e.run
    local fertig = run ~= nil and run.ausgewertet == true
    local ha, minHa = zahl(e.ist) or 0, PG.cfg("P3", "minHa")
    local preis, neu, geschafft = zahl(e.preis), neueRegel(scheme), e.geschafft == true
    local gut = preisGut(p)
    karte.bekommst = T("hw_pgs_bek_kultur_da", name, { geld = kulturSatz(true) })
    if preis == nil then
        karte.ende = "hw_pgs_ende_kultur_masch"
    elseif fertig then
        local gezahlt = zahl(run.praemie) or 0
        if gezahlt > 0 then
            karte.ende = T("hw_pgs_ende_kultur_bezahlt_masch", { geld = gezahlt }, { geld = preis })
        else
            karte.ende = T("hw_pgs_ende_kultur_nichts_masch", { geld = preis })
        end
    elseif geschafft then
        karte.ende = T("hw_pgs_ende_kultur_geschafft_masch", { geld = kulturPraemie(ha, true) }, { geld = preis })
    elseif neu and gut ~= nil then
        karte.ende = T("hw_pgs_ende_kultur_offen_masch", { geld = preis }, { geld = gut })
    else
        karte.ende = T("hw_pgs_ende_kultur_offen_alt", { geld = preis })
    end
    if preis ~= nil then
        local frage
        if preis == 0 then
            frage = T("hw_pgs_frage_geschenk", name)
        elseif neu and not geschafft and not fertig and gut ~= nil then
            frage = T("hw_pgs_frage_kaufen_kultur_offen", name, { geld = preis }, zahlZelle(minHa), { geld = gut })
        elseif neu then
            frage = T("hw_pgs_frage_kaufen_kultur", name, { geld = preis })
        elseif not fertig then
            frage = T("hw_pgs_frage_kaufen_kultur_alt", name, { geld = preis })
        else
            frage = T("hw_pgs_frage_kaufen", name, { geld = preis })
        end
        karte.knoepfe[#karte.knoepfe + 1] = kaufKnopf(frage)
    end
    karte.knoepfe[#karte.knoepfe + 1] = zurueckKnopf(karte, T("hw_pgs_frage_zurueck_kultur", name))
end

-- RedTapes Programme mit Fahrzeug (Winterdienst, alte Kulturfoerderung): es ist keine Probefahrt
local function rtZeilen(karte, scheme, name)
    local i = scheme.schemeIndex
    karte.bekommst = T("hw_pgs_bek_leih", name)
    if RT_TEXT[i] then
        local s = "hw_pgs_rt" .. i
        karte.tust, karte.bis, karte.ende = s .. "_tust", s .. "_bis", s .. "_ende"
    else
        local info = rtSchemes()[i]
        karte.tust = info ~= nil and info.description or "hw_pgs_tust_siehe"
        karte.bis, karte.ende = "hw_pgs_bis_dauer", "hw_pgs_ende_programm"
    end
end

local function leihKarte(e)
    local scheme, prog = e.scheme, e.prog
    if type(scheme) ~= "table" or scheme.id == nil then return nil end
    local p = scheme.props or {}
    local pfad = pfadVon(scheme, e)
    local kultur = prog ~= nil and prog.art == "kultur"
    local sorte = sorteVon(scheme, prog)
    if kultur then sorte = "aufgabe" end
    local ende = zahl(e.ende) or zahl(p.endMonth)
    local bilder = geraeteVon(scheme)
    local name = geraeteName(scheme, bilder, titelVon(scheme, prog))
    local karte = { id = tostring(scheme.id), reiter = "laeuft", sorte = sorte, revier = revierVon(scheme, prog),
        von = absender(sorte, scheme, prog, pfad), titel = titelVon(scheme, prog), bild = pfad,
        status = laeuftStatus(ende, e.geschafft == true), knoepfe = {}, kultur = prog ~= nil and prog.art == "kultur" or nil }
    mitBildern(karte, bilder)
    if kultur and name ~= "" then karte.titel = T("hw_pgs_titel_kultur", name) end
    karte.bekommst = T("hw_pgs_bek_leih", name)
    karte.bis = ende ~= nil and T("hw_pgs_bis_abholung", { monat = ende }) or "hw_pgs_bis_dauer"

    local ziel, ist, einheit = zahl(e.ziel), zahl(e.ist), e.einheit
    if ziel ~= nil and ziel > 0 then
        karte.tust = kultur and T("hw_pgs_tust_kultur", zahlZelle(ziel), p.titelKultur or "?") or zielText(ziel, einheit)
        karte.balken = balkenVon(ist, ziel, einheit)
    else
        karte.tust = "hw_pgs_tust_nichts"
    end

    local laedt = #(scheme.pendingVehicleLoadingData or {}) > 0
    -- Kultur: die Erntemaschine kommt erst zur Ernte
    if kultur and not laedt and #(scheme.vehicles or {}) == 0 and scheme.pendingVehicleUniqueIds == nil then
        karte.status = "wartet"
        karte.bekommst = T("hw_pgs_bek_kultur_wartet", name)
        karte.bis = "hw_pgs_bis_kultur"
        karte.ende = "hw_pgs_ende_kultur_masch"
        karte.knoepfe[1] = beendenKnopf(name, scheme, prog)
        return karte
    end

    if prog == nil and not RT_LEIHE[scheme.schemeIndex] then
        rtZeilen(karte, scheme, name)
        if not laedt then karte.knoepfe[1] = zurueckKnopf(karte, T("hw_pgs_frage_zurueck_rt", name, rtName(scheme))) end
        return karte
    end
    -- noch nichts da: keine Knoepfe; ist alles geladen, sendet PG.schemeHaken neu
    if laedt and #(scheme.vehicles or {}) == 0 then
        karte.ende = "hw_pgs_ende_laedt"
        return karte
    end
    if kultur then
        kulturZeilen(karte, e, scheme, name)
        return karte
    end

    local preis = zahl(e.preis)
    local offen = sorte == "aufgabe" and e.geschafft ~= true
    local praemie, gut = 0, nil
    if sorte == "aufgabe" and neueRegel(scheme) and ziel ~= nil then
        praemie = PGR.runden(ziel * (zahl(p.praemieHa) or 0))
        gut = preisGut(p)
    end
    local mitPraemie = praemie > 0 and gut ~= nil
    if preis == nil then
        karte.ende = "hw_pgs_ende_testen_ohne"
    elseif e.geschafft == true and mitPraemie then
        karte.ende = T("hw_pgs_ende_geschafft_praemie", { geld = praemie }, { geld = preis })
    elseif e.geschafft == true then
        karte.ende = T(preis == 0 and "hw_pgs_ende_geschenk" or "hw_pgs_ende_geschafft", { geld = preis })
    elseif offen and not neueRegel(scheme) and prog ~= nil and prog.art == "auflage" then
        karte.ende = T("hw_pgs_ende_offen_alt", { geld = preis })
    elseif offen and mitPraemie then
        karte.ende = T("hw_pgs_ende_offen_praemie", { geld = preis }, { geld = praemie }, { geld = gut })
    elseif offen and neueRegel(scheme) then
        karte.ende = T("hw_pgs_ende_offen", { geld = preis })
    else
        karte.ende = T("hw_pgs_ende_testen", { geld = preis })
    end

    if preis ~= nil then
        local frage = T("hw_pgs_frage_kaufen", name, { geld = preis })
        if preis == 0 then
            frage = T("hw_pgs_frage_geschenk", name)
        elseif offen and mitPraemie then
            frage = T("hw_pgs_frage_kaufen_offen", name, { geld = preis }, { geld = gut }, { geld = praemie })
        elseif neueRegel(scheme) then
            frage = T("hw_pgs_frage_kaufen_neu", name, { geld = preis })
        end
        karte.knoepfe[#karte.knoepfe + 1] = kaufKnopf(frage)
    end

    local frage = T("hw_pgs_frage_zurueck", name)
    if offen and prog ~= nil and prog.art == "auflage" and not neueRegel(scheme) then
        frage = T("hw_pgs_frage_zurueck_gebuehr", name)
    elseif offen and neueRegel(scheme) then
        frage = T("hw_pgs_frage_zurueck_aufgabe", name)
    end
    karte.knoepfe[#karte.knoepfe + 1] = zurueckKnopf(karte, frage)
    return karte
end

-- Zwischenstand der laufenden Geld-Programme (das zeigte frueher Red Tapes Bericht)
local function zwischenstand(karte, farmId, scheme, prog)
    local p = scheme.props or {}
    local art = prog.art
    if art == "tierwohl" then
        local mit, gut = 0, 0
        local start = tonumber((PG.s.run[scheme.id] or {}).start) or 0
        for _, m in ipairs(PG.hof(farmId).p9.monate) do
            if (m.monat or 0) >= start then         -- Monate einer frueheren, beendeten Teilnahme zaehlen nicht mit
                if m.tiere then mit = mit + 1 end
                if m.gut then gut = gut + 1 end
            end
        end
        if mit > 0 then
            karte.balken = { ist = math.min(gut, mit), soll = mit, text = { key = "hw_pgs_balken_monate", gut, mit } }
        end
    elseif art == "diesel" then
        local run = PG.s.run[scheme.id] or {}
        local jetzt = HW.month()
        -- abgerechnet wird im Dezember: gezaehlt wird seit dem letzten Zahltag
        local von = math.max(run.start or jetzt, jetzt - HW.monthOfYear() % 12)
        local kosten = PGR.dieselSumme(PG.s.diesel[farmId], von, jetzt)
        local erst = PGR.p11Erstattung(kosten, PG.cfg("P11", "prozent"), PG.cfg("P11", "max"), HW.index())
        karte.ende = T("hw_pgs_ende_diesel", { geld = kosten }, { geld = erst })
    elseif art == "kultur" then
        local run = PG.s.run[scheme.id]
        local fertig = run ~= nil and run.ausgewertet == true
        local ha = fertig and run.flaeche or nil
        if ha == nil then pcall(function() ha = PG.kulturFlaeche(farmId, p.fruitType) end) end
        if ha == nil then return end
        local soll = PG.cfg("P3", "minHa")
        karte.balken = balkenVon(ha, soll, "ha")
        local geschafft = ha + 1e-9 >= soll
        if fertig then geschafft = run.erfuellt == true end
        if geschafft then karte.status = "geschafft" end
        local mitMaschine = run ~= nil and run.mit == true and run.gestellt == true
        if fertig then
            local gezahlt = zahl(run.praemie) or 0
            if gezahlt > 0 then
                karte.ende, karte.status = T("hw_pgs_ende_kultur_gezahlt", { geld = gezahlt }), "gezahlt"
            else
                karte.ende = geschafft and "hw_pgs_ende_kultur_deckel" or "hw_pgs_ende_kultur_verfehlt"
                karte.status = "laeuft"
            end
            karte.knoepfe = {}
        elseif geschafft then
            karte.ende = T("hw_pgs_ende_kultur_stand", { geld = kulturPraemie(ha, mitMaschine) })
        end
    end
end

-- laufende Programme ohne Geraet (und alles, was der Leih-Lieferant nicht kennt: nichts soll unsichtbar werden)
local function programmKarte(farmId, scheme, prog)
    local p = scheme.props or {}
    local sorte = sorteVon(scheme, prog)
    local pfad = pfadVon(scheme)
    local ende = zahl(p.endMonth)
    local karte = { id = tostring(scheme.id), reiter = "laeuft", sorte = sorte, revier = revierVon(scheme, prog),
        von = absender(sorte, scheme, prog, pfad), titel = titelVon(scheme, prog),
        bild = sorte ~= "geld" and pfad or nil, status = "laeuft", knoepfe = {}, farmId = farmId, kultur = prog ~= nil and prog.art == "kultur" or nil }
    local art = prog ~= nil and prog.art or nil
    if art ~= "kultur" or p.mit == "1" then mitBildern(karte, geraeteVon(scheme)) end
    if art == "test" or art == "auflage" then
        karte.status = laeuftStatus(ende, false)
        local name = geraeteName(scheme, karte.bilder, karte.titel)
        karte.bekommst = T("hw_pgs_bek_leih", name)
        karte.tust = art == "test" and "hw_pgs_tust_nichts" or "hw_pgs_tust_siehe"
        karte.bis = ende ~= nil and T("hw_pgs_bis_abholung", { monat = ende }) or "hw_pgs_bis_dauer"
        karte.ende = "hw_pgs_ende_testen_ohne"
        karte.knoepfe[1] = zurueckKnopf(karte, T("hw_pgs_frage_zurueck", name))
    else
        angebotTexte(karte, scheme, prog)
        karte.knoepfe[1] = beendenKnopf(karte.titel, scheme, prog)
        if prog ~= nil then zwischenstand(karte, farmId, scheme, prog) end
        if RT_LEIHE[scheme.schemeIndex] and prog == nil then karte.knoepfe[1] = zurueckKnopf(karte, T("hw_pgs_frage_zurueck", karte.titel)) end
    end
    karte.farmId = nil
    return karte
end

local function waisenKarte(w)
    if w.uid == nil then return nil end
    local name = w.name or "?"
    local pfad = w.pfad ~= nil and PG.p8Bild(w.pfad) or nil
    return { bilder = pfad ~= nil and { { pfad = pfad, name = name } } or nil, id = "waise:" .. tostring(w.uid), reiter = "laeuft", sorte = "testen", von = "hw_pgs_von_haendler", titel = name,
        bild = pfad, bekommst = T("hw_pgs_bek_waise", name), tust = "hw_pgs_tust_waise", bis = "hw_pgs_bis_jederzeit",
        ende = "hw_pgs_ende_waise", status = "wartet",
        knoepfe = { knopf("zurueckgeben", "hw_pgs_btn_zurueck", T("hw_pgs_frage_waise", name), PG.KARTEN_RECHT) } }
end

-- ------------------------------------------------------------------ fertige Karten anderer Teile

local REITER = { angebot = true, laeuft = true, zuschuss = true }

local function fertigeKarten(out, list)
    for _, k in ipairs(list) do
        if type(k) == "table" and k.id ~= nil and REITER[k.reiter] then
            k.id = tostring(k.id)
            k.knoepfe = type(k.knoepfe) == "table" and k.knoepfe or {}
            out[#out + 1] = k
        end
    end
end

local RANG = { geschafft = 1, endet = 2, neu = 3, laeuft = 3, wartet = 4, gesperrt = 5 }

local function sicher(name, fn, ...)
    local ok, res = pcall(fn, ...)
    if not ok then
        HW.warnOnce("pgs:karte:" .. name, "Foerderkarte (" .. name .. ") wirft: " .. tostring(res))
        return nil
    end
    return res
end

-- nach Dringlichkeit, sonst in der Reihenfolge des Lieferanten
local function sortiert(list)
    local pos = {}
    for i, k in ipairs(list) do pos[k] = i end
    table.sort(list, function(a, b)
        local ra, rb = RANG[a.status] or 3, RANG[b.status] or 3
        if ra ~= rb then return ra < rb end
        return pos[a] < pos[b]
    end)
    return list
end

-- Bilder reisen als "/mods/<Mod>/<Datei>": der Mod-Ordner heisst auf jedem PC anders (PG.shopEintrag loest das dort auf)
local function ohneServerOrdner(k)
    if k.bild ~= nil then k.bild = PG.p8Bild(k.bild) end
    if k.bilder ~= nil then
        local neu = {}
        for i, b in ipairs(k.bilder) do neu[i] = { pfad = PG.p8Bild(b.pfad), name = b.name } end
        k.bilder = neu
    end
end

-- S: alle Karten eines Hofs, Reiter nacheinander
function PG.karten(farmId)
    if not HW.isServer() or farmId == nil or farmId == 0 then return {} end
    local angebote, laeuft, out = {}, {}, {}
    for _, a in ipairs(liste("PG.angebote", PG.angebote, farmId)) do
        angebote[#angebote + 1] = sicher("angebot", angebotKarte, farmId, a)
    end
    local gesehen = {}
    for _, e in ipairs(liste("PG.leihen", PG.leihen, farmId)) do
        local k = sicher("leihe", leihKarte, e)
        if k ~= nil then
            gesehen[k.id] = true
            laeuft[#laeuft + 1] = k
        end
    end
    local ss = PG.schemeSystem()
    for _, scheme in ipairs(ss ~= nil and ss.activeSchemesByFarm ~= nil and ss.activeSchemesByFarm[farmId] or {}) do
        if scheme.id ~= nil and not gesehen[tostring(scheme.id)] then
            laeuft[#laeuft + 1] = sicher("programm", programmKarte, farmId, scheme,
                PG.progVon(farmId, scheme, PG.progFuerIndex(scheme.schemeIndex)))
        end
    end
    for _, w in ipairs(liste("PG.waisen", PG.waisen, farmId)) do
        laeuft[#laeuft + 1] = sicher("waise", waisenKarte, w)
    end
    for _, k in ipairs(sortiert(angebote)) do out[#out + 1] = k end
    for _, k in ipairs(sortiert(laeuft)) do out[#out + 1] = k end
    fertigeKarten(out, liste("AMT.bauKarten", AMT ~= nil and AMT.bauKarten or nil, farmId))
    fertigeKarten(out, liste("PG.p8Karten", PG.p8Karten, farmId))
    for _, k in ipairs(out) do ohneServerOrdner(k) end
    return out
end

-- S: eine Karte nach ihrer Kennung
function PG.karte(farmId, id)
    for _, k in ipairs(PG.karten(farmId)) do
        if k.id == id then return k end
    end
    return nil
end

-- ------------------------------------------------------------------ Aktionen der Seite (Server)

local AKTION = { annehmen = "annehmen", kaufen = "kaufenPerKnopf", zurueckgeben = "zurueckgeben", beenden = "beendenPerKnopf" }

local function absage(connection, farmId, text)
    if type(text) == "table" and text.key ~= nil then
        local args = {}
        for i, v in ipairs(text) do args[i] = v end
        PG.antwort(connection, farmId, text.key, unpack(args))
    else
        PG.antwort(connection, farmId, text)
    end
    return false
end

-- Liefert true, wenn die Logik die Aktion ausgefuehrt hat. Die Karte muss den Knopf noch zeigen, und wer ein
-- Fahrzeug bekommt, abgibt oder kauft, braucht das Hofrecht dazu.
function PG.seitenAktion(farmId, aktion, id, connection)
    local fnName = AKTION[aktion]
    if fnName == nil or type(id) ~= "string" then return false end
    local karte = PG.karte(farmId, id)
    if karte == nil then return absage(connection, farmId, "hw_pgs_msg_weg") end
    local k = nil
    for _, kn in ipairs(karte.knoepfe or {}) do
        if kn.aktion == aktion then k = kn end
    end
    if k == nil then return absage(connection, farmId, karte.grund or "hw_pgs_msg_weg") end
    local recht = aktion == "kaufen" and PG.KARTEN_RECHT or k.recht
    if recht ~= nil and connection ~= nil and not HW.net.hasPermission(connection, farmId, recht) then
        return absage(connection, farmId, "hw_pg_msg_recht")
    end
    local fn = PG[fnName]
    if type(fn) ~= "function" then return absage(connection, farmId, "hw_pgs_msg_nicht") end
    local ok, grundKey, wert, wert2 = fn(farmId, id, connection)
    if not ok and grundKey ~= nil then
        if wert2 ~= nil then PG.antwort(connection, farmId, grundKey, wert, wert2)
        elseif wert ~= nil then PG.antwort(connection, farmId, grundKey, wert)
        else PG.antwort(connection, farmId, grundKey) end
    end
    return ok == true
end

-- ------------------------------------------------------------------ Zeilen fuer die Liste "Heute" (Server)

PG.HEUTE_LOHNT = 4

-- Muss: Leihgeraete, die mit diesem Monat abgeholt werden. Lohnt: laufende Foerderung mit Fortschritt.
function PG.heuteZeilen(farmId)
    local rows, weg = {}, {}
    for _, a in ipairs(PG.aktive(farmId)) do
        local sch = a.scheme
        local prog = PG.progVon(farmId, sch, a.prog)
        local ende = tonumber(sch.props.endMonth)
        local leih = prog.art == "test" or prog.art == "auflage" or (prog.art == "kultur" and sch.props.mit == "1")
        if leih and ende ~= nil and ende <= HW.month() + 1 and PG.offenAuflage(sch, prog, PG.s.run[sch.id], ende) == nil then
            weg[tostring(sch.id)] = true
            rows[#rows + 1] = { block = "muss", key = "pg:abholung:" .. tostring(sch.id), revier = revierVon(sch, prog),
                text = { key = "hw_pg_heute_abholung", sch.props.titel or "" }, folge = "hw_pg_heute_abholung_folge",
                rechts = "hw_core_heute_monatsende", bis = "hw_core_heute_monatsende", ort = "hw_pgs_ort_laeuft", ziel = "hwFoerderung" }
        end
    end
    local n = 0
    for _, k in ipairs(PG.karten(farmId)) do
        if k.reiter == "laeuft" and k.balken ~= nil and k.status ~= "gezahlt" and not weg[k.id] and n < PG.HEUTE_LOHNT then
            n = n + 1
            rows[#rows + 1] = { block = "lohnt", key = "pg:lauf:" .. k.id, revier = k.revier, text = k.titel, rechts = k.balken.text,
                was = k.tust, ende = k.ende, ort = "hw_pgs_ort_laeuft", ziel = "hwFoerderung" }
        end
    end
    return rows
end
