-- FS25_Hofwirtschaft - Jahresprogramm: die Vorhaben (nur Daten). Die Wege stehen in JPZeilen.lua,
-- die Texte in l10n/parts/jahr_*.xml. id und Etappen-id nie aendern (Spielstand).
-- Reihenfolge: scheune und herdbuch stehen vorn, sie sind das erste Angebot eines Hofs. Nur ASCII.

local JP = HW.jahr or {}
HW.jahr = JP

local function bau() return HW.brett.bau end

local function tiere(hb)
    local n = 0
    for _, s in ipairs(hb.staelle or {}) do n = n + (s.tiere or 0) end
    return n
end

-- drei Faecher fuer die Maschinenwahl; feld = nil: fuers Feld gibt es keine
local function faecher(feld, tier, beide)
    return { feld = feld, tiere = tier, beide = beide }
end
local function alleFaecher()
    return faecher({ "tractor", "soil" }, { "grass", "yard" }, { "transport", "tractor" })
end

-- Lehrjahr: was im ersten, zweiten und dritten Teil zur Wahl steht
local TEIL1 = { "JF_lj_saat", "JF_lj_mahd", "JF_lj_faellen", "JF_lj_rep",
    "JT_lj_trog", "JT_lj_jung", "JT_lj_ware", "JF_lj_duengen" }
local TEIL2 = { "JF_lj_walze", "JF_lj_grubber", "JF_lj_pressen", "JF_lj_pflanz",
    "JF_lj_wickeln", "JF_lj_lack", "JT_lj_herstellen", "JT_lj_fuhre" }
-- im dritten Teil darf es auch etwas sein, das vorher schon dran war: was geschafft ist, faellt ueber merk.getan weg
local TEIL3 = { "JF_lj_pflug", "JF_lj_kalk", "JF_lj_striegel", "JF_lj_mulch", "JF_lj_lack", "JT_lj_gesund",
    "JT_lj_vorrat", "JT_lj_zukauf", "JT_lj_trog", "JT_lj_jung", "JT_lj_ware", "JF_lj_faellen", "JF_lj_pflanz",
    "JF_lj_rep", "JT_lj_herstellen", "JT_lj_fuhre", "JF_lj_steine" }

JP.VORHABEN = {
    { id = "scheune", kapitel = 1, art = "geschenk", schwer = "beide", tags = { "werkstatt" },
      monate = { 3, 4, 9, 10 }, abJahr = 1, wer = "werkstatt", faecher = alleFaecher(), zustand = "gebraucht",
      gespann = true,
      etappen = {
          { id = "bergen", rechnung = 0.07, regel = "eine", warten = 1, min = 50, griff = "plane",
            feld = { "JF_holzofen", "JF_acker", "JF_pflanz" }, tiere = { "JT_aufnahme", "JT_ballen", "JT_trog", "JT_weide" } },
          { id = "motor", rechnung = 0.28, regel = "eine", warten = 1, min = 50, freude = "rabatt", griff = "haube",
            gem = { art = "suche", orte = { "museum", "bahnhof" }, wer = "gemeinde" },
            feld = { "JF_mahdpresse", "JF_acker", "JF_pflanz" }, tiere = { "JT_sitz", "JT_trog", "JT_weide" } },
          { id = "getriebe", rechnung = 0.28, regel = "eine", warten = 1, min = 50, griff = "oelwanne",
            moment = "anlasser",
            feld = { "JF_bretter", "JF_acker", "JF_pflanz" }, tiere = { "JT_ballen", "JT_trog", "JT_weide", "JT_praktikum" } },
          { id = "reifen", rechnung = 0.20, regel = "eine", warten = 1, min = 50, freude = "waschen", griff = "rad",
            feld = { "JF_rep", "JF_acker", "JF_pflanz" }, tiere = { "JT_zukauf", "JT_trog", "JT_weide" } },
          { id = "lack", rechnung = 0.17, regel = "eine", warten = 1, min = 50, griff = "band", lack = true,
            feld = { "JF_wald", "JF_acker", "JF_pflanz" }, tiere = { "JT_korb", "JT_trog", "JT_weide" } },
      } },

    { id = "herdbuch", kapitel = 1, art = "geschenk", schwer = "tiere", tags = { "zucht" },
      monate = { 2, 3 }, abJahr = 1,
      nurWenn = function(hb) return tiere(hb) >= 30 end,
      wer = "zuchtwartin", faecher = faecher(nil, { "grass", "yard" }, { "transport", "grass" }),
      zustand = "gebraucht", gespann = true,
      etappen = {
          { id = "aufnahme", rechnung = 0.10, regel = "eine", warten = 1, min = 50,
            feld = { "JF_rep", "JF_acker", "JF_pflanz" }, tiere = { "JT_aufnahme", "JT_trogmonat", "JT_weide" } },
          { id = "nachzucht", rechnung = 0.25, regel = "eine", warten = 1, min = 50,
            ab = { 12, 1, 2, 3, 4, 5, 6, 7, 8 },
            feld = { "JF_mahdpresse", "JF_acker", "JF_pflanz" }, tiere = { "JT_zukauf", "JT_jung", "JT_trog", "JT_weide" } },
          { id = "leistung", rechnung = 0.25, regel = "eine", warten = 1, min = 50, freude = "rabatt",
            ab = { 3, 4, 5, 6, 7, 8, 9, 10 },
            gem = { art = "suche", orte = { "depot", "spinnerei" }, wer = "brandt" },
            feld = { "JF_presse", "JF_acker", "JF_pflanz" }, tiere = { "JT_leistung", "JT_trog", "JT_weide" } },
          -- Stallpruefung: Dr. Sommer ansprechen (gPruefung); ohne Gespraech zaehlen die zwei Monatswechsel
          { id = "gesundheit", rechnung = 0.20, regel = "eine", warten = 1, min = 50, pruefung = "stall",
            feld = { "JF_mahdpresse", "JF_acker", "JF_pflanz", "JF_vorrat" },
            tiere = { "JT_gesund", "JT_trogmonat", "JT_weide" } },
          { id = "koerung", rechnung = 0.20, regel = "eine", warten = 1, min = 50,
            feld = { "JF_presse", "JF_acker", "JF_pflanz" }, tiere = { "JT_veredeln", "JT_trog", "JT_weide" } },
      } },

    { id = "sturm", kapitel = 1, art = "geschenk", schwer = "feld", tags = { "wald" },
      monate = { 11, 12, 1 }, abJahr = 1,
      -- eigener Wald oder eine Saege
      nurWenn = function(hb)
          for _, b in ipairs(hb.betriebe or {}) do
              for _, line in ipairs(b.linien) do
                  for _, o in ipairs(line.outputs) do
                      if o == "BOARDS" or o == "PLANKS" or o == "WOODBEAM" then return true end
                  end
              end
          end
          return hb.land == true and bau().baeume(hb) >= 15
      end,
      wer = "foerster", faecher = faecher({ "forest", "tractor" }, { "yard" }, { "transport", "forest" }),
      zustand = "gebraucht", gespann = true,
      etappen = {
          { id = "wege", rechnung = 0.10, regel = "eine", warten = 1, min = 50,
            feld = { "JF_sturmweg", "JF_acker", "JF_pflanz" }, tiere = { "JT_aufnahme", "JT_ballen", "JT_trog", "JT_weide" } },
          { id = "aufarbeiten", rechnung = 0.25, regel = "eine", warten = 1, min = 50, freude = "waschen",
            feld = { "JF_wald", "JF_acker", "JF_pflanz" }, tiere = { "JT_aufnahme", "JT_werkstatt", "JT_trog", "JT_weide" } },
          { id = "dach", rechnung = 0.25, regel = "eine", warten = 1, min = 50,
            feld = { "JF_bretter", "JF_acker", "JF_pflanz" }, tiere = { "JT_wintervorrat", "JT_trog", "JT_weide" } },
          { id = "wald", rechnung = 0.25, regel = "eine", warten = 2, min = 50,
            ab = { 3, 4, 5, 6, 9, 10, 11 },
            feld = { "JF_setzlinge", "JF_acker" }, tiere = { "JT_aufnahme", "JT_trog", "JT_weide" } },
          { id = "angewachsen", rechnung = 0.15, regel = "eine", warten = 1, min = 50,
            feld = { "JF_stehen", "JF_acker", "JF_pflanz" }, tiere = { "JT_aufnahme", "JT_ballen", "JT_trog", "JT_weide" } },
      } },

    { id = "regal", kapitel = 1, art = "geschenk", schwer = "tiere", tags = { "laden" },
      abJahr = 1,
      -- zwei eigene Betriebe, die zusammen vier Waren herstellen koennen
      nurWenn = function(hb)
          if #(hb.betriebe or {}) < 2 then return false end
          local kann, n, da = HW.brett.erreichbar(hb), 0, {}
          for _, b in ipairs(hb.betriebe) do
              for _, line in ipairs(b.linien) do
                  for _, o in ipairs(line.outputs) do
                      if kann[o] and not da[o] then da[o], n = true, n + 1 end
                  end
              end
          end
          return n >= 4
      end,
      wer = "brandt", faecher = faecher(nil, { "yard" }, { "transport", "tractor" }),
      zustand = "gebraucht", gespann = true,
      etappen = {
          { id = "probe", rechnung = 0.10, regel = "eine", warten = 1, min = 50,
            feld = { "JF_probe", "JF_acker", "JF_pflanz" }, tiere = { "JT_probe", "JT_trog", "JT_weide" } },
          { id = "eins", rechnung = 0.25, regel = "eine", warten = 2, min = 50,
            feld = { "JF_regal", "JF_acker", "JF_pflanz" }, tiere = { "JT_regal", "JT_trog", "JT_weide" } },
          { id = "zwei", rechnung = 0.25, regel = "eine", warten = 2, min = 50,
            feld = { "JF_regal", "JF_acker", "JF_pflanz" }, tiere = { "JT_regal", "JT_trog", "JT_weide" } },
          { id = "drei", rechnung = 0.25, regel = "eine", warten = 2, min = 50,
            feld = { "JF_regal", "JF_acker", "JF_pflanz" }, tiere = { "JT_regal", "JT_trog", "JT_weide" } },
          { id = "listung", rechnung = 0.15, regel = "eine", warten = 1, min = 50,
            feld = { "JF_regalkorb", "JF_acker", "JF_pflanz" }, tiere = { "JT_regalkorb", "JT_trog", "JT_weide" } },
      } },

    { id = "hochwasser", kapitel = 1, art = "geschenk", schwer = "beide", tags = { "rettung" },
      monate = { 3, 4 }, abJahr = 1, wer = "feuerwehr", faecher = alleFaecher(), zustand = "gebraucht",
      gespann = true,
      etappen = {
          { id = "nacht", rechnung = 0.10, regel = "eine", warten = 0, min = 50,
            feld = { "JF_damm", "JF_holzofen", "JF_acker", "JF_pflanz" }, tiere = { "JT_futterfuhre", "JT_aufnahme", "JT_ballen", "JT_trog", "JT_weide" } },
          { id = "unterkommen", rechnung = 0.10, regel = "eine", warten = 0, min = 50,
            feld = { "JF_saat", "JF_acker", "JF_pflanz" }, tiere = { "JT_zukauf", "JT_trog", "JT_weide" } },
          { id = "raeumen", rechnung = 0.40, regel = "eine", warten = 2, min = 50, freude = "rabatt",
            feld = { "JF_ernte", "JF_acker", "JF_pflanz" }, tiere = { "JT_gesund", "JT_trog", "JT_weide" } },
          { id = "aufbau", rechnung = 0.40, regel = "eine", warten = 2, min = 50,
            feld = { "JF_bretter", "JF_acker", "JF_pflanz" }, tiere = { "JT_jung", "JT_trog", "JT_weide" } },
      } },

    { id = "lehrjahr", kapitel = 1, art = "geschenk", schwer = "beide", tags = { "schule" },
      monate = { 8, 9 }, abJahr = 1, wer = "lehrerin", faecher = alleFaecher(), zustand = "gebraucht", gespann = true,
      etappen = {
          { id = "erstes", rechnung = 0.30, regel = "anzahl", n = 4, aus = TEIL1, warten = 2, min = 15 },
          { id = "zweites", rechnung = 0.30, regel = "anzahl", n = 4, aus = TEIL2, warten = 2, min = 15,
            freude = "waschen" },
          { id = "drittes", rechnung = 0.25, regel = "anzahl", n = 4, aus = TEIL3, warten = 2, min = 15 },
          { id = "pruefung", rechnung = 0.15, regel = "eine", warten = 1, min = 30,
            feld = { "JF_rep", "JF_acker", "JF_pflanz" }, tiere = { "JT_leistung", "JT_trog", "JT_weide" } },
      } },

    { id = "nachbar", kapitel = 1, art = "kauf", schwer = "beide", tags = { "nachbar" },
      monate = { 2, 3 }, abJahr = 1, wer = "nachbar",
      faecher = faecher({ "tractor", "soil", "harvest" }, { "grass", "yard" }, { "transport", "tractor" }),
      zustand = "gebraucht", gespann = true, nachlass = 0.15,
      etappen = {
          { id = "fruehjahr", rechnung = 0, regel = "eine", ab = { 3, 4, 5 }, bis = 5, warten = 0, min = 50,
            feld = { "JF_saat", "JF_acker", "JF_pflanz" }, tiere = { "JT_aufnahme", "JT_ballen", "JT_trog", "JT_weide" } },
          { id = "sommer", rechnung = 0, regel = "eine", ab = { 6, 7, 8 }, bis = 8, warten = 0, min = 50,
            freude = "waschen",
            feld = { "JF_damm", "JF_acker", "JF_pflanz" }, tiere = { "JT_futterfuhre", "JT_trog", "JT_weide" } },
          { id = "herbst", rechnung = 0, regel = "eine", ab = { 9, 10, 11 }, bis = 11, warten = 0, min = 50,
            feld = { "JF_ernte", "JF_acker", "JF_pflanz" }, tiere = { "JT_jung", "JT_trog", "JT_weide" } },
          { id = "winter", rechnung = 0, regel = "eine", ab = { 12, 1, 2 }, bis = 2, warten = 0, min = 50,
            feld = { "JF_wald", "JF_acker", "JF_pflanz" }, tiere = { "JT_aufnahme", "JT_werkstatt", "JT_trog", "JT_weide" } },
      } },

    -- die Einweihung: kommt nicht im Angebot, sondern wenn der alte Speicher fertig ist
    { id = "fest", kapitel = 1, art = "fest", schwer = "beide", tags = { "dorf" },
      abJahr = 1, wer = "gemeinde", faecher = alleFaecher(), zustand = "neu", gespann = true,
      etappen = {
          { id = "einweihung", rechnung = 0, regel = "beide", warten = 0, min = 60,
            feld = { "JF_festwagen", "JF_acker", "JF_pflanz" }, tiere = { "JT_buffet", "JT_trog", "JT_weide" } },
      } },
}

-- ------------------------------------------------------------------ Ausbau: eigene Saetze, Post, Glueck, Frage
-- Alle Schluessel haengen am Vorhaben p = hw_jp_<id><kapitel>:
--   etappe.text    = { feld = p_e<nr>_wf, tiere = p_e<nr>_wt }  (je <schluessel>_t und _s)
--   etappe.post    = { p_p<nr>a, p_p<nr>b }                     (ein Brief in der Wartezeit danach)
--   etappe.glueck  = "rechnung" | "wort"                        (Satz p_g<nr>)
--   etappe.frage   = { id, art = "text" | "wahl", q, knopf, dank, vorgabe | wahl }
--       Wahl: Beschriftung p_qa_<wahl>, Antwortsatz p_qd_<wahl>; ohne Antwort gilt der erste Eintrag
--   d.jahrestag    = true                                       (Satz p_j1, %s = Taufname oder Maschinenname)
local AUSBAU = {
    scheune1 = { glueck = { [2] = "rechnung", [4] = "wort" }, frage = { etappe = 4, id = "widmung", art = "text" } },
    herdbuch1 = { glueck = { [2] = "rechnung", [4] = "wort" }, frage = { etappe = 3, id = "herde", art = "text" } },
    sturm1 = { glueck = { [2] = "rechnung", [4] = "wort" }, frage = { etappe = 4, id = "stein", art = "text" } },
    regal1 = { glueck = { [2] = "rechnung", [3] = "wort" }, frage = { etappe = 1, id = "etikett", art = "text" } },
    hochwasser1 = { glueck = { [1] = "rechnung", [3] = "wort" }, frage = { etappe = 3, id = "flut", art = "text" } },
    lehrjahr1 = { glueck = { [1] = "rechnung", [3] = "wort" },
        frage = { etappe = 3, id = "jonas", art = "wahl", wahl = { "henning", "foerster" } } },
    nachbar1 = { glueck = { [2] = "wort", [3] = "wort" }, frage = { etappe = 3, id = "abschied", art = "text" } },
    fest1 = { glueck = { [1] = "wort" },
        frage = { etappe = 1, id = "rede", art = "wahl", wahl = { "hinrichs", "hof" } } },
}

for _, d in ipairs(JP.VORHABEN) do
    local plan = AUSBAU[d.id .. (d.kapitel or 1)]
    if plan ~= nil then
        local p = "hw_jp_" .. d.id .. (d.kapitel or 1)
        d.jahrestag = true
        for i, et in ipairs(d.etappen) do
            -- "anzahl" hat je Taetigkeit schon eigene Titel, dort ersetzt nichts
            if et.regel ~= "anzahl" then
                et.text = { feld = p .. "_e" .. i .. "_wf", tiere = p .. "_e" .. i .. "_wt" }
            end
            -- Brief nur, wo danach wirklich gewartet wird
            local naechste = d.etappen[i + 1]
            if (et.warten or 0) > 0 or (naechste ~= nil and naechste.ab ~= nil) then
                et.post = { p .. "_p" .. i .. "a", p .. "_p" .. i .. "b" }
            end
            et.glueck = plan.glueck[i]
        end
        local f = plan.frage
        local frage = { id = f.id, art = f.art, wahl = f.wahl, q = p .. "_q", knopf = p .. "_qk" }
        if f.art == "text" then
            frage.vorgabe, frage.dank = p .. "_qv", p .. "_qd"
        end
        d.etappen[f.etappe].frage = frage
    end
end
