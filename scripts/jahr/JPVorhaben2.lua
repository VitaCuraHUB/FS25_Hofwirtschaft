-- FS25_Hofwirtschaft - Jahresprogramm: vier weitere Vorhaben und die zweiten Kapitel (nur Daten).
-- Wird nach JPVorhaben.lua geladen und haengt hinten an. id und Etappen-id nie aendern (Spielstand).
-- Texte in l10n/parts/jahr2_*.xml. Nur ASCII.
--
-- Zusaetzlich je Etappe (freiwillig, der Motor liest sie): text, post, frage, glueck; je Vorhaben: jahrestag.

local JP = HW.jahr or {}
HW.jahr = JP
JP.VORHABEN = JP.VORHABEN or {}

local function tiere(hb)
    local n = 0
    for _, s in ipairs(hb.staelle or {}) do n = n + (s.tiere or 0) end
    return n
end

local function faecher(feld, tier, beide)
    return { feld = feld, tiere = tier, beide = beide }
end

local function alleFaecher()
    return faecher({ "tractor", "soil" }, { "grass", "yard" }, { "transport", "tractor" })
end

-- Vorhaben anhaengen und die Textschluessel der Etappen setzen
--   seiten: eigene Saetze je Seite (nicht bei "anzahl")
--   briefe = n: Briefe in der Wartezeit nach der Etappe
local function vorhaben(v)
    v.neu = true
    v.jahrestag = true
    local p = "hw_jp_" .. v.id .. v.kapitel
    for nr, e in ipairs(v.etappen) do
        if e.regel ~= "anzahl" then
            e.text = { feld = p .. "_e" .. nr .. "_wf", tiere = p .. "_e" .. nr .. "_wt" }
        end
        if e.briefe == 1 then
            e.post = { p .. "_p" .. nr }
        elseif e.briefe == 2 then
            e.post = { p .. "_p" .. nr .. "a", p .. "_p" .. nr .. "b" }
        end
        e.briefe = nil
        local f = e.frage
        if f ~= nil then
            -- Frage, Knopf und Antworttexte
            f.q, f.text, f.knopf = p .. "_q", p .. "_q", p .. "_qk"
            if f.art == "text" then
                f.vorgabe, f.dank = p .. "_qv", p .. "_qd"
            else
                f.namen = {}
                for _, w in ipairs(f.wahl) do f.namen[w] = p .. "_qa_" .. w end
            end
        end
    end
    JP.VORHABEN[#JP.VORHABEN + 1] = v
end

-- ------------------------------------------------------------------ Das Spielschiff (Schwerpunkt Tiere)
vorhaben({ id = "spielschiff", kapitel = 1, art = "geschenk", schwer = "tiere", tags = { "schiff" },
    monate = { 5, 6 }, abJahr = 1, wer = "zwillinge", faecher = faecher(nil, { "yard" }, { "transport", "tractor" }),
    zustand = "gebraucht", gespann = true,
    etappen = {
        { id = "rumpf", rechnung = 0.20, regel = "eine", warten = 1, min = 50, briefe = 2,
          feld = { "JF_ss_mast", "JF_bretter", "JF_pflanz", "JF_acker" },
          tiere = { "JT_ss_segel", "JT_korb", "JT_trog", "JT_weide" } },
        { id = "takelage", rechnung = 0.30, regel = "eine", warten = 1, min = 50, briefe = 1, glueck = "rechnung",
          feld = { "JF_ss_polster", "JF_mahdpresse", "JF_pflanz", "JF_acker" },
          tiere = { "JT_probe", "JT_sitz", "JT_trog", "JT_weide" } },
        { id = "anstrich", rechnung = 0.30, regel = "eine", warten = 1, min = 50, briefe = 1, freude = "waschen",
          frage = { id = "schiffsname", art = "text" },
          feld = { "JF_rep", "JF_pflanz", "JF_acker" },
          tiere = { "JT_korb", "JT_jung", "JT_trog", "JT_weide" } },
        { id = "stapellauf", rechnung = 0.20, regel = "eine", warten = 1, min = 50, glueck = "wort",
          feld = { "JF_holzofen", "JF_pflanz", "JF_acker" },
          tiere = { "JT_buffet", "JT_trog", "JT_weide" } },
    } })

-- ------------------------------------------------------------------ Der Schwimmbagger (Schwerpunkt Feld)
vorhaben({ id = "bagger", kapitel = 1, art = "geschenk", schwer = "feld", tags = { "fluss" },
    monate = { 8, 9 }, abJahr = 1, wer = "lueders",
    faecher = faecher({ "tractor", "soil" }, nil, { "transport", "tractor" }),
    zustand = "gebraucht", gespann = true,
    etappen = {
        { id = "kohle", rechnung = 0.15, regel = "eine", warten = 1, min = 50, briefe = 2,
          feld = { "JF_sb_dampf", "JF_wald", "JF_pflanz", "JF_acker" },
          tiere = { "JT_sb_proviant", "JT_korb", "JT_trog", "JT_weide" } },
        { id = "uferwiese", rechnung = 0.20, regel = "eine", warten = 1, min = 50, briefe = 1,
          feld = { "JF_mahdpresse", "JF_presse", "JF_pflanz", "JF_acker" },
          tiere = { "JT_aufnahme", "JT_werkstatt", "JT_trog", "JT_weide" } },
        { id = "boeschung", rechnung = 0.25, regel = "eine", warten = 1, min = 50, briefe = 1, glueck = "rechnung",
          frage = { id = "kahn", art = "wahl", wahl = { "ente", "dickschiff" } },
          feld = { "JF_saat", "JF_setzlinge", "JF_acker" },
          tiere = { "JT_ballen", "JT_wintervorrat", "JT_trog", "JT_weide" } },
        { id = "notlager", rechnung = 0.25, regel = "eine", warten = 1, min = 50, briefe = 1, freude = "waschen",
          feld = { "JF_sb_deich", "JF_damm", "JF_pflanz", "JF_acker" },
          tiere = { "JT_futterfuhre", "JT_gesund", "JT_trog", "JT_weide" } },
        { id = "abnahme", rechnung = 0.15, regel = "eine", warten = 1, min = 50, glueck = "wort",
          feld = { "JF_ernte", "JF_rep", "JF_pflanz", "JF_acker" },
          tiere = { "JT_korb", "JT_leistung", "JT_trog", "JT_weide" } },
    } })

-- ------------------------------------------------------------------ Die alte Muehle
-- anderes Geruest: erst ein Arbeitseinsatz nach Wahl, dann Handwerk, dann der Probelauf mit beiden Seiten,
-- zuletzt wartet alles auf die Ernte
vorhaben({ id = "muehle", kapitel = 1, art = "geschenk", schwer = "beide", tags = { "muehle" },
    monate = { 1, 2, 3 }, abJahr = 1, wer = "gemeinde", faecher = alleFaecher(), zustand = "gebraucht",
    gespann = true,
    etappen = {
        { id = "entruempeln", rechnung = 0.10, regel = "anzahl", n = 3, warten = 1, min = 15, briefe = 2,
          aus = { "JF_mu_balken", "JF_mu_werk", "JF_mu_wiese", "JF_mu_baum", "JT_mu_maeuse", "JT_mu_brot",
              "JT_mu_back" } },
        { id = "rad", rechnung = 0.30, regel = "eine", warten = 1, min = 50, briefe = 1, glueck = "rechnung",
          frage = { id = "lieblingsmehl", art = "wahl", wahl = { "weizen", "roggen" } },
          feld = { "JF_mu_gebaelk", "JF_bretter", "JF_pflanz", "JF_acker" },
          tiere = { "JT_mu_saecke", "JT_leistung", "JT_trog", "JT_weide" } },
        { id = "steine", rechnung = 0.25, regel = "eine", warten = 1, min = 50, briefe = 1, freude = "rabatt",
          feld = { "JF_rep", "JF_wald", "JF_pflanz", "JF_acker" },
          tiere = { "JT_korb", "JT_trog", "JT_weide" } },
        { id = "probelauf", rechnung = 0.20, regel = "beide", warten = 1, min = 50, briefe = 1, freude = "waschen",
          feld = { "JF_mu_korn", "JF_ernte", "JF_pflanz", "JF_acker" },
          tiere = { "JT_probe", "JT_korb", "JT_trog", "JT_weide" } },
        { id = "erstes_mehl", rechnung = 0.15, regel = "eine", warten = 1, min = 50, ab = { 8, 9, 10, 11 },
          glueck = "wort",
          feld = { "JF_ernte", "JF_presse", "JF_pflanz", "JF_acker" },
          tiere = { "JT_buffet", "JT_trog", "JT_weide" } },
    } })

-- ------------------------------------------------------------------ Das Dorffest
-- Countdown aufs Fest im Spaetsommer: drei Vorbereitungen, dann ein Tag, an dem Feld UND Stall gefragt sind
vorhaben({ id = "dorffest", kapitel = 1, art = "geschenk", schwer = "beide", tags = { "dorffest" },
    monate = { 4, 5 }, abJahr = 1, wer = "feuerwehr", faecher = alleFaecher(), zustand = "vorfuehr",
    gespann = true,
    etappen = {
        { id = "baenke", rechnung = 0.20, regel = "eine", warten = 1, min = 50, briefe = 1,
          frage = { id = "band", art = "wahl", wahl = { "blasmusik", "schlager" } },
          feld = { "JF_df_baenke", "JF_wald", "JF_pflanz", "JF_acker" },
          tiere = { "JT_korb", "JT_trog", "JT_weide" } },
        { id = "zelt", rechnung = 0.35, regel = "eine", warten = 1, min = 50, briefe = 2, glueck = "rechnung",
          feld = { "JF_bretter", "JF_holzofen", "JF_pflanz", "JF_acker" },
          tiere = { "JT_sitz", "JT_korb", "JT_trog", "JT_weide" } },
        { id = "tombola", rechnung = 0.30, regel = "eine", warten = 1, min = 50, briefe = 1, freude = "waschen",
          feld = { "JF_probe", "JF_df_strohburg", "JF_pflanz", "JF_acker" },
          tiere = { "JT_veredeln", "JT_korb", "JT_trog", "JT_weide" } },
        { id = "festtag", rechnung = 0.15, regel = "beide", warten = 0, min = 50, ab = { 8, 9 }, glueck = "wort",
          feld = { "JF_festwagen", "JF_pflanz", "JF_acker" },
          tiere = { "JT_buffet", "JT_trog", "JT_weide" } },
    } })

-- ------------------------------------------------------------------ zweite Kapitel (ab dem vierten Programmjahr)

-- Hennings Tochter Mara hat die Werkstatt uebernommen
vorhaben({ id = "scheune", kapitel = 2, vor = "scheune:1", art = "geschenk", schwer = "beide",
    tags = { "werkstatt" }, monate = { 3, 4, 9, 10 }, abJahr = 4, wer = "werkstatt",
    faecher = faecher({ "harvest", "tractor" }, { "yard", "grass" }, { "transport", "tractor" }),
    zustand = "vorfuehr", gespann = true,
    etappen = {
        { id = "werkbank", rechnung = 0.15, regel = "eine", warten = 1, min = 50, briefe = 1,
          frage = { id = "lieblingswerkzeug", art = "wahl", wahl = { "hammer", "handbuch" } },
          feld = { "JF_s2_werkholz", "JF_bretter", "JF_pflanz", "JF_acker" },
          tiere = { "JT_korb", "JT_trog", "JT_weide" } },
        { id = "elektrik", rechnung = 0.25, regel = "eine", warten = 1, min = 50, briefe = 2, glueck = "rechnung",
          feld = { "JF_rep", "JF_mahdpresse", "JF_pflanz", "JF_acker" },
          tiere = { "JT_praktikum", "JT_trog", "JT_weide" } },
        { id = "kabine", rechnung = 0.30, regel = "eine", warten = 1, min = 50, briefe = 1, freude = "waschen",
          feld = { "JF_mahdpresse", "JF_presse", "JF_pflanz", "JF_acker" },
          tiere = { "JT_s2_polster", "JT_sitz", "JT_trog", "JT_weide" } },
        { id = "probefahrt", rechnung = 0.20, regel = "eine", warten = 1, min = 50, briefe = 1,
          feld = { "JF_ernte", "JF_acker", "JF_pflanz" },
          tiere = { "JT_ballen", "JT_trog", "JT_weide" } },
        { id = "uebergabe_mara", rechnung = 0.10, regel = "eine", warten = 1, min = 50, glueck = "wort",
          feld = { "JF_holzofen", "JF_wald", "JF_pflanz", "JF_acker" },
          tiere = { "JT_jung", "JT_trog", "JT_weide" } },
    } })

vorhaben({ id = "herdbuch", kapitel = 2, vor = "herdbuch:1", art = "geschenk", schwer = "tiere",
    tags = { "zucht" }, monate = { 2, 3 }, abJahr = 4,
    nurWenn = function(hb) return tiere(hb) >= 30 end,
    wer = "zuchtwartin", faecher = faecher(nil, { "grass", "yard" }, { "transport", "grass" }),
    zustand = "vorfuehr", gespann = true,
    etappen = {
        { id = "meldung", rechnung = 0.15, regel = "eine", warten = 1, min = 50, briefe = 1,
          frage = { id = "herdenname", art = "text" },
          feld = { "JF_rep", "JF_pflanz", "JF_acker" },
          tiere = { "JT_aufnahme", "JT_trog", "JT_weide" } },
        { id = "nachwuchs", rechnung = 0.25, regel = "eine", warten = 1, min = 50, briefe = 2, glueck = "rechnung",
          ab = { 3, 4, 5, 6, 7, 8 },
          feld = { "JF_mahdpresse", "JF_pflanz", "JF_acker" },
          tiere = { "JT_jung", "JT_trogmonat", "JT_trog", "JT_weide" } },
        { id = "putztag", rechnung = 0.35, regel = "eine", warten = 1, min = 50, briefe = 1, freude = "waschen",
          ab = { 5, 6, 7, 8, 9 },
          feld = { "JF_presse", "JF_pflanz", "JF_acker" },
          tiere = { "JT_h2_einstreu", "JT_gesund", "JT_trog", "JT_weide" } },
        { id = "schau", rechnung = 0.25, regel = "eine", warten = 1, min = 50, ab = { 9, 10, 11 }, glueck = "wort",
          feld = { "JF_holzofen", "JF_pflanz", "JF_acker" },
          tiere = { "JT_leistung", "JT_trog", "JT_weide" } },
    } })

vorhaben({ id = "sturm", kapitel = 2, vor = "sturm:1", art = "geschenk", schwer = "feld",
    tags = { "wald" }, monate = { 10, 11, 12, 1 }, abJahr = 4,
    nurWenn = function(hb)
        local erstes = JP.def ~= nil and JP.def("sturm", 1) or nil
        return erstes == nil or erstes.nurWenn == nil or erstes.nurWenn(hb)
    end,
    wer = "foerster", faecher = faecher({ "forest", "tractor" }, { "yard" }, { "transport", "forest" }),
    zustand = "vorfuehr", gespann = true,
    etappen = {
        { id = "anzeichnen", rechnung = 0.15, regel = "eine", warten = 1, min = 50, briefe = 1,
          feld = { "JF_wald", "JF_pflanz", "JF_acker" },
          tiere = { "JT_aufnahme", "JT_ballen", "JT_trog", "JT_weide" } },
        { id = "hang", rechnung = 0.30, regel = "eine", warten = 1, min = 50, briefe = 2, freude = "waschen",
          glueck = "rechnung",
          feld = { "JF_n2_hang", "JF_wald", "JF_pflanz", "JF_acker" },
          tiere = { "JT_werkstatt", "JT_trog", "JT_weide" } },
        { id = "nachpflanzen", rechnung = 0.30, regel = "eine", warten = 2, min = 50, briefe = 1,
          frage = { id = "lieblingsbaum", art = "wahl", wahl = { "eiche", "buche" } },
          ab = { 3, 4, 5, 6, 9, 10, 11 },
          feld = { "JF_setzlinge", "JF_acker" },
          tiere = { "JT_aufnahme", "JT_trog", "JT_weide" } },
        { id = "lichtung", rechnung = 0.25, regel = "eine", warten = 1, min = 50, glueck = "wort",
          feld = { "JF_stehen", "JF_pflanz", "JF_acker" },
          tiere = { "JT_trogmonat", "JT_trog", "JT_weide" } },
    } })
