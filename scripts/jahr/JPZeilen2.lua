-- FS25_Hofwirtschaft - Jahresprogramm: die Wege der neuen Vorhaben und der zweiten Kapitel.
-- Laedt nach JPZeilen.lua und baut auf dessen Zeilen auf: "Fuhre zu einer Person" plus eine vorhandene Zeile fuer den
-- Rest der Zeit. Die Person hat ihren Platz ueber JP.ort (JPOrte.lua); gibt es das nicht (andere Karte), geht die
-- Fuhre wie bisher an eine Abladestelle im Dorf. Nur ASCII. UNGETESTET im Spiel.

local JP = HW.jahr or {}
HW.jahr = JP
JP.ZEILEN = JP.ZEILEN or {}

local function bau() return HW.brett.bau end

local function zeile(kid, notnagel, teile)
    JP.ZEILEN[kid] = { seite = string.sub(kid, 1, 3) == "JF_" and "feld" or "tiere", notnagel = notnagel, teile = teile }
end

-- eine vorhandene Zeile unter neuem Namen (eigener Titel und Satz)
local function wie(basis, hb, c)
    local z = JP.ZEILEN[basis]
    if z == nil then return nil end
    return z.teile(hb, c)
end
local function gleich(kid, basis, notnagel)
    zeile(kid, notnagel == true, function(hb, c) return wie(basis, hb, c) end)
end

-- Wert-Anteil der verschenkten Ware je Weg (zwei Wege zusammen bleiben so unter dem Deckel)
local ANTEIL = 0.5

local function satz(name, sonst) return (JP.SATZ or {})[name] or sonst end

-- Abladestelle: wer = Person (JP.LEUTE) oder "muehle"
local function stelle(hb, c, wer, fuerStamm)
    local s = nil
    if wer == "muehle" then
        -- die Muehle hat keine Person, nur den Ort
        if type(JP.ortStation) == "function" then s = JP.ortStation("muehle") end
    elseif type(JP.ort) == "function" then
        s = JP.ort(wer)
    end
    return s or bau().platz(hb, c, fuerStamm)
end

local function preis(hb, ware)
    local p = 0
    for _, s in ipairs(hb.stationen or {}) do p = math.max(p, s.preise[ware] or 0) end
    if p <= 0 then p = (ware == "STRAW" and 0.08) or (ware == "DRYGRASS_WINDROW" and 0.12) or 0.3 end
    return p
end

local function hoechstWert(c) return satz("ortWertMax", 2000) * (c.g or 1) * ANTEIL * (c.teil or 1) end

-- die Muehle ist nicht der Ort der Person (Museum): der Teil bleibt, wo er ist (JP.zurPerson)
local function fest(t, wer)
    if wer == "muehle" then t.ortFest = true end
    return t
end

-- Teil und Minuten, oder nil
local function stamm(hb, c, wer)
    if #hb.fahrzeuge == 0 then return nil end
    local n = math.floor(hoechstWert(c) / satz("stammWert", 500))
    local s = n >= 1 and stelle(hb, c, wer, true) or nil
    if s == nil then return nil end
    return fest(bau().ortTeil(s, "stamm", nil, n), wer), n * satz("ortMin", 10) / (c.g or 1)
end

local function ballen(hb, c, wer)
    if not bau().hat(hb, "presse") or #hb.fahrzeuge == 0 then return nil end
    local ha = JP.heuStrohHa(hb)
    if ha <= 0 then return nil end
    local wert = math.max(preis(hb, "DRYGRASS_WINDROW"), preis(hb, "STRAW")) * satz("ballenLiter", 4000)
    local n = math.min(math.floor(hoechstWert(c) / wert), math.floor(ha * 12))
    local s = n >= 1 and stelle(hb, c, wer, false) or nil
    if s == nil then return nil end
    return fest(bau().ortTeil(s, "ballen", { "DRYGRASS_WINDROW", "STRAW" }, n), wer),
        n * satz("ortMin", 10) / satz("ortBallen", 6) / (c.g or 1)
end

-- eine Fuhre aus dem eigenen Lager: die billigste Ware der Liste mit genug Vorrat
local function ladung(hb, c, wer, liste)
    if #hb.fahrzeuge == 0 then return nil end
    local waren = bau().vorraetig(hb, liste, 500)
    local ware, wert = nil, nil
    for _, w in ipairs(waren or {}) do
        local p = preis(hb, w)
        if (hb.bestand[w] or 0) >= 500 and (wert == nil or p < wert) and bau().ladbar(hb, w) then ware, wert = w, p end
    end
    if ware == nil then return nil end
    local fuhre = satz("ortFuhre", 3000)
    local l = math.min(c.min * (c.g or 1) * fuhre / satz("ortMin", 10), hoechstWert(c) / wert, hb.bestand[ware])
    l = math.floor(l / 100) * 100
    if l < 300 then return nil end
    local s = stelle(hb, c, wer, false)
    if s == nil then return nil end
    return fest(bau().ortTeil(s, "ladung", { ware }, l), wer), math.ceil(l / fuhre) * satz("ortMin", 10) / (c.g or 1)
end

-- Fuhre plus eine vorhandene Zeile fuer die restliche Zeit
local function mitFuhre(kid, fuhre, basis)
    zeile(kid, false, function(hb, c)
        local t, m = fuhre(hb, c)
        if t == nil then return nil end
        local kurz = {}
        for name, wert in pairs(c) do kurz[name] = wert end
        kurz.min = math.max(1, c.min - m)
        local teile = wie(basis, hb, kurz)
        if teile == nil then return nil end
        teile[#teile + 1] = t
        return teile
    end)
end

local function stammZu(wer) return function(hb, c) return stamm(hb, c, wer) end end
local function ballenZu(wer) return function(hb, c) return ballen(hb, c, wer) end end
local function ladungZu(wer, liste) return function(hb, c) return ladung(hb, c, wer, liste) end end

local PROVIANT = { "MILK", "GOATMILK", "BUFFALOMILK", "EGG", "CHEESE", "GOATCHEESE", "BUTTER", "BREAD", "CAKE",
    "HONEY", "POTATO", "CARROT", "APPLE", "STRAWBERRY" }

-- ------------------------------------------------------------------ Das Spielschiff
mitFuhre("JF_ss_mast", stammZu("zwillinge"), "JF_wald")
mitFuhre("JF_ss_polster", ballenZu("zwillinge"), "JF_presse")
mitFuhre("JT_ss_segel", ladungZu("zwillinge", { "WOOL", "FABRIC" }), "JT_trog")

-- ------------------------------------------------------------------ Der Schwimmbagger
mitFuhre("JF_sb_dampf", stammZu("lueders"), "JF_wald")
mitFuhre("JF_sb_deich", ballenZu("lueders"), "JF_presse")
mitFuhre("JT_sb_proviant", ladungZu("lueders", PROVIANT), "JT_trog")

-- ------------------------------------------------------------------ Die alte Muehle
-- erstes Stueck: kleine Handgriffe nach Wahl (c.min = 15)
gleich("JF_mu_balken", "JF_lj_faellen")
gleich("JF_mu_werk", "JF_lj_rep")
gleich("JF_mu_wiese", "JF_lj_mahd")
gleich("JF_mu_baum", "JF_lj_pflanz")
gleich("JT_mu_maeuse", "JT_lj_trog")
gleich("JT_mu_brot", "JT_lj_ware")
gleich("JT_mu_back", "JT_lj_herstellen")
mitFuhre("JF_mu_gebaelk", stammZu("muehle"), "JF_wald")
mitFuhre("JF_mu_korn", ladungZu("muehle", { "WHEAT", "BARLEY", "OAT", "MAIZE" }), "JF_acker")
mitFuhre("JT_mu_saecke", ladungZu("muehle", { "FABRIC", "WOOL" }), "JT_trog")

-- ------------------------------------------------------------------ Das Dorffest
mitFuhre("JF_df_baenke", stammZu("feuerwehr"), "JF_wald")
mitFuhre("JF_df_strohburg", ballenZu("feuerwehr"), "JF_presse")

-- ------------------------------------------------------------------ zweite Kapitel
mitFuhre("JF_s2_werkholz", stammZu("werkstatt"), "JF_wald")
mitFuhre("JT_s2_polster", ladungZu("werkstatt", { "FABRIC", "WOOL" }), "JT_trog")
mitFuhre("JT_h2_einstreu", ballenZu("zuchtwartin"), "JT_trog")
mitFuhre("JF_n2_hang", stammZu("foerster"), "JF_wald")
