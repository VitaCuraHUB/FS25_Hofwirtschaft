-- FS25_Hofwirtschaft - Jahresprogramm: mehr Abwechslung bei den Aufgaben. Laedt nach allen Zeilen.
--   * weitere Aufgaben je Etappe (aus den vorhandenen Zeilen); die Listen aus den Vorhaben bleiben vorn stehen
--   * Reihenfolge je Vorhaben und Etappe gewuerfelt, die Aufgabe zur Geschichte (erste der Liste) doppelt so oft
--   * was nicht zur Jahreszeit passt, kommt zuletzt
-- Eigene Titel und Saetze (et.text) gelten nur fuer die Aufgaben aus den Vorhaben (et.eigen). Nur ASCII.

local JP = HW.jahr

-- Kalendermonate, in denen die Arbeit draussen geht (ohne Eintrag: immer)
local WACHSEN = { 4, 5, 6, 7, 8, 9, 10, 11 }
local SAEEN = { 3, 4, 5, 9, 10 }
local SCHNITT = { 5, 6, 7, 8, 9, 10 }
JP.JAHRESZEIT = {
    JF_saat = SAEEN, JF_mahdpresse = SCHNITT, JF_presse = SCHNITT, JF_damm = WACHSEN, JT_ballen = WACHSEN,
    JF_ss_polster = WACHSEN, JF_sb_deich = WACHSEN, JF_df_strohburg = WACHSEN, JT_h2_einstreu = WACHSEN,
}

function JP.zurZeit(kid)
    local monate = JP.JAHRESZEIT[kid]
    if monate == nil then return true end
    local jetzt = HW.monthOfYear(HW.month())
    for _, m in ipairs(monate) do
        if m == jetzt then return true end
    end
    return false
end

-- zuerst die eigentlichen Wege, dann die "spaeteren" (Ballen, Werkstatt, Warten), dann der Notnagel, zuletzt was
-- nicht zur Jahreszeit passt
function JP.reihenfolge(liste, seite, farmId, v)
    local gruppen = { {}, {}, {}, {} }
    -- eine Zahlenfolge je Vorhaben, Etappe und Seite: gleiche Eingabe, gleiche Reihenfolge
    local x = JP.streu("jp_weg", farmId, v.id, v.kapitel, v.nr, v.etappe, seite) % 2147483646 + 1
    local function zug()
        x = (x * 48271) % 2147483647
        return x
    end
    for _ = 1, 4 do zug() end
    for i, kid in ipairs(liste or {}) do
        local zeile = JP.ZEILEN[kid]
        local g = 1
        if not JP.zurZeit(kid) then g = 4
        elseif zeile ~= nil and zeile.notnagel then g = 3
        elseif zeile ~= nil and zeile.spaeter then g = 2 end
        local gr = gruppen[g]
        gr[#gr + 1] = { kid = kid, los = zug() }
        -- die Aufgabe zur Geschichte hat ein zweites Los
        if i == 1 then gr[#gr + 1] = { kid = kid, los = zug() } end
    end
    local out, da = {}, {}
    for _, gr in ipairs(gruppen) do
        table.sort(gr, function(a, b)
            if a.los ~= b.los then return a.los < b.los end
            return a.kid < b.kid
        end)
        for _, e in ipairs(gr) do
            if not da[e.kid] then out[#out + 1], da[e.kid] = e.kid, true end
        end
    end
    return out
end

-- ------------------------------------------------------------------ weitere Aufgaben

-- je Vorhaben: Vorrat an passenden Aufgaben und wie lang die Liste einer Etappe werden soll
local VORRAT = {
    scheune1 = { 6, { "JF_rep", "JF_presse", "JF_wald", "JF_mahdpresse", "JF_ernte", "JF_holzofen", "JF_saat" },
        { "JT_korb", "JT_leistung", "JT_gesund", "JT_aufnahme", "JT_ballen", "JT_jung", "JT_zukauf" } },
    herdbuch1 = { 6, { "JF_mahdpresse", "JF_presse", "JF_rep", "JF_ernte", "JF_saat", "JF_wald" },
        { "JT_leistung", "JT_gesund", "JT_korb", "JT_jung", "JT_ballen", "JT_aufnahme", "JT_zukauf" } },
    sturm1 = { 5, { "JF_wald", "JF_holzofen", "JF_rep", "JF_setzlinge" },
        { "JT_ballen", "JT_werkstatt", "JT_gesund", "JT_aufnahme", "JT_korb" } },
    regal1 = { 5, { "JF_ernte", "JF_regal", "JF_probe", "JF_mahdpresse", "JF_saat" },
        { "JT_korb", "JT_probe", "JT_leistung", "JT_veredeln" } },
    hochwasser1 = { 5, { "JF_rep", "JF_wald", "JF_holzofen", "JF_ernte", "JF_damm" },
        { "JT_aufnahme", "JT_gesund", "JT_jung", "JT_ballen", "JT_korb" } },
    lehrjahr1 = { 5, { "JF_rep", "JF_mahdpresse", "JF_ernte", "JF_wald", "JF_saat" },
        { "JT_korb", "JT_gesund", "JT_aufnahme", "JT_buffet" } },
    nachbar1 = { 5, { "JF_ernte", "JF_wald", "JF_rep", "JF_saat", "JF_mahdpresse", "JF_holzofen" },
        { "JT_korb", "JT_futterfuhre", "JT_aufnahme", "JT_jung", "JT_gesund", "JT_zukauf" } },
    fest1 = { 5, { "JF_rep", "JF_wald", "JF_holzofen", "JF_ernte" }, { "JT_korb", "JT_aufnahme", "JT_gesund" } },
    spielschiff1 = { 5, { "JF_wald", "JF_presse", "JF_rep", "JF_bretter", "JF_holzofen" },
        { "JT_korb", "JT_sitz", "JT_buffet", "JT_leistung", "JT_jung" } },
    bagger1 = { 5, { "JF_ernte", "JF_wald", "JF_rep", "JF_mahdpresse", "JF_holzofen" },
        { "JT_korb", "JT_gesund", "JT_leistung", "JT_jung", "JT_aufnahme" } },
    muehle1 = { 5, { "JF_ernte", "JF_rep", "JF_wald", "JF_bretter", "JF_saat" },
        { "JT_korb", "JT_gesund", "JT_jung", "JT_leistung", "JT_aufnahme" } },
    dorffest1 = { 5, { "JF_holzofen", "JF_rep", "JF_ernte", "JF_wald", "JF_mahdpresse" },
        { "JT_korb", "JT_buffet", "JT_leistung", "JT_jung", "JT_aufnahme" } },
    scheune2 = { 5, { "JF_rep", "JF_presse", "JF_wald", "JF_ernte", "JF_holzofen" },
        { "JT_korb", "JT_leistung", "JT_gesund", "JT_jung", "JT_aufnahme" } },
    herdbuch2 = { 5, { "JF_mahdpresse", "JF_rep", "JF_saat", "JF_wald", "JF_presse" },
        { "JT_gesund", "JT_jung", "JT_leistung", "JT_aufnahme", "JT_korb" } },
    sturm2 = { 5, { "JF_wald", "JF_holzofen", "JF_rep", "JF_setzlinge" },
        { "JT_ballen", "JT_werkstatt", "JT_aufnahme", "JT_korb", "JT_gesund" } },
}

-- nr verschiebt den Anfang, damit nicht jede Etappe dieselben dazubekommt
local function auffuellen(liste, vorrat, ziel, nr)
    local eigen, da = {}, {}
    for _, kid in ipairs(liste) do eigen[kid], da[kid] = true, true end
    for i = 1, #vorrat do
        if #liste >= ziel then break end
        local kid = vorrat[(nr + i - 2) % #vorrat + 1]
        if not da[kid] and JP.ZEILEN[kid] ~= nil then liste[#liste + 1], da[kid] = kid, true end
    end
    return eigen
end

function JP.abwechslung()
    for _, d in ipairs(JP.VORHABEN) do
        local plan = VORRAT[d.id .. (d.kapitel or 1)]
        for nr, et in ipairs(plan ~= nil and d.etappen or {}) do
            if et.regel ~= "anzahl" and et.eigen == nil and et.feld ~= nil and et.tiere ~= nil then
                et.eigen = { feld = auffuellen(et.feld, plan[2], plan[1], nr),
                    tiere = auffuellen(et.tiere, plan[3], plan[1], nr) }
            end
        end
    end
end

JP.abwechslung()
