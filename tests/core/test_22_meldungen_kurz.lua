-- Runde 2, A2/A3/B2: Bildschirmmeldungen sind EINE Zeile (hoechstens 110 Zeichen), die Kurzfassung <key>_kurz steht am
-- Bildschirm, der lange Text bleibt in der Liste; Sammelmeldung mit einer Zeile und "+ n weitere"
local MAX = 110
local function lies(pfad)
    local f = assert(io.open(MOD_ROOT .. pfad, "r"), pfad)
    local s = f:read("*a")
    f:close()
    return s
end
local TEILE = { "amt", "amtf", "bank", "bankv", "btr", "core", "pg", "rl" }
local function texte(sprache)
    local t = {}
    for _, teil in ipairs(TEILE) do
        for name, text in string.gmatch(lies("l10n/parts/" .. teil .. "_" .. sprache .. ".xml"), '<text name="([^"]+)" text="([^"]*)"') do
            t[name] = (string.gsub(string.gsub(string.gsub(text, "&quot;", '"'), "&#10;", "\n"), "&amp;", "&"))
        end
    end
    return t
end

-- ------------------------------------------------------------------ welche Schluessel kommen auf den Bildschirm?
local RUFE = { "HW%.notifyTo", "HW%.notify", "HW%.sammel", "V%.melde", "sendNotice", "melden", "melde", "nein" }
local screen, leise = {}, {}
local function sammle(src)
    src = string.gsub(src, "%-%-[^\n]*", "")
    for _, ruf in ipairs(RUFE) do
        for start in string.gmatch(src, "()%f[%w_]" .. ruf .. "%(") do
            local von = string.find(src, "(", start, true)
            local block = string.match(src, "^%b()", von) or ""
            local ziel = screen
            if string.find(block, '"fenster"', 1, true) or string.find(block, '"konsole"', 1, true) then ziel = {} end
            if string.find(block, '"still"', 1, true) or string.find(block, '"info"', 1, true) then ziel = leise end
            -- Brief-Zellen { key = ... } in V.melde gehen in die Bankpost, nicht auf den Bildschirm
            if string.find(block, "(farmId, st,", 1, true) then
                block = string.gsub(block, "%b{}", function(t) if string.find(t, "key%s*=") then return "" end end)
            end
            for key in string.gmatch(block, '"(hw_[%w_]+)"') do ziel[key] = true end
        end
    end
end
local ORDNER = { rl = "richtlinien", pg = "programme", btr = "betrieb" }
-- Module laden ihre Dateien mit HW.include("<modul>", "<Datei>")
for datei in string.gmatch(lies("modDesc.xml"), '<sourceFile filename="([^"]+)"') do
    local src = lies(datei)
    sammle(src)
    for modul, name in string.gmatch((string.gsub(src, "%-%-[^\n]*", "")), 'HW%.include%("([%w_]+)", "([%w_]+%.lua)"%)') do
        sammle(lies("scripts/" .. (ORDNER[modul] or modul) .. "/" .. name))
    end
end

local de, en = texte("de"), texte("en")
-- Schluessel, die erst zur Laufzeit zusammengesetzt oder ueber eine Variable gereicht werden
local FAMILIEN = { "^hw_bankv_s_", "^hw_bank_antwort_fg_", "^hw_pg_msg_", "^hw_rl_n_", "^hw_btr_wetter_hagel", "^hw_btr_wetter_sturm",
    "^hw_btr_schaden_" }
for key in pairs(de) do
    for _, muster in ipairs(FAMILIEN) do
        if string.find(key, muster) and not leise[key] and not string.find(key, "_kurz$") then screen[key] = true end
    end
end
for _, k in ipairs({ "hw_bank_antwort_stand", "hw_bank_antwort_aus", "hw_bank_antwort_fehler", "hw_bank_antwort_dispo_keiner",
    "hw_bank_antwort_dispo_minus", "hw_bank_antwort_dispo_weg", "hw_bank_antwort_dispo_halb",
    "hw_bank_post_note_auf", "hw_bank_post_note_ab", "hw_core_einfuehrung" }) do screen[k] = true end
-- Argumente und Zellen, die nur innerhalb eines anderen Textes vorkommen
for _, k in ipairs({ "hw_core_sammelzeile", "hw_core_konsole", "hw_bank_bon_eins", "hw_amt_intro_a1", "hw_amt_intro_s7" }) do screen[k] = nil end

-- ------------------------------------------------------------------ Laenge im schlimmsten Fall
-- Stellen mit Namen (40 Zeichen); alle anderen %s sind Betraege bis 9.999.999
local NAMEN = {
    hw_bankv_s_pfand = { 1 }, hw_bankv_s_pfand_weg = { 1 }, hw_bankv_s_pfand_wartet = { 1 }, hw_bankv_s_behalten = { 1 },
    hw_bankv_s_verwertung = { 1 }, hw_bankv_s_fertig = { 1 }, hw_bankv_s_plan_fertig = { 1 }, hw_bankv_fz_vertrag = { 1 }, hw_bankv_fz_vertrag_pause = { 1 },
    hw_bankv_fz_abbau = { 1 }, hw_bank_vz_rueckgabe_fehlt = { 1 }, hw_bank_vz_rueckgabe_belegt = { 1 }, hw_bank_fin_fertig = { 1 },
    hw_btr_schaden_masch = { 1 }, hw_btr_schaden_masch_klein = { 1 }, hw_btr_schaden_masch_ohne = { 1 },
    hw_btr_vertrag_verlaengert_frist = { 1 },
    hw_amt_zusage = { 1 }, hw_amt_nachfrist_warnung = { 1, 2 }, hw_amt_abgelehnt = { 1, 2 }, hw_amt_zusage_verfallen = { 1 },
    hw_amt_zusage_warnung = { 1 },
    hw_amtf_antrag = { 1 }, hw_amtf_zusage = { 1 }, hw_amtf_abgelehnt = { 1, 2 }, hw_amtf_gezahlt = { 1 }, hw_amtf_nicht_gezahlt = { 1 },
    hw_amtf_abgelaufen = { 1 }, hw_amtf_anderes = { 1, 2 }, hw_amtf_zurueck = { 1 },
    hw_pg_msg_geschenkt = { 1 }, hw_pg_msg_gekauft = { 1 }, hw_pg_msg_angenommen = { 1 }, hw_pg_msg_abholung = { 1 },
    hw_pg_msg_auflage_einfuehrung = { 1 }, hw_pg_msg_auflage_gebuehr = { 1 }, hw_pg_msg_kultur_maschine = { 1 },
    hw_pg_msg_p8_moeglich = { 1 }, hw_pg_msg_p8_moeglich_bis = { 1 }, hw_pg_msg_p8_bewilligt = { 1 }, hw_pg_msg_p8_rueckzahlung = { 1 },
    hw_rl_n_geschont = { 1 }, hw_rl_n_bussgeld = { 1 }, hw_rl_n_verwarnung = { 1 }, hw_rl_n_r4_vor = { 2 }, hw_rl_n_r6_vor = { 2 },
    hw_rl_n_r6_verwarnt = { 2 },
    hw_core_einfuehrung = { 2 },
}
local NAME = string.rep("N", 40)
local function zeichen(s) local _, n = string.gsub(s, "[^\128-\191]", "") return n end
local function fuelle(text, key)
    local namen = {}
    for _, i in ipairs(NAMEN[(string.gsub(key, "_kurz$", ""))] or {}) do namen[i] = true end
    local i = 0
    return (string.gsub(string.gsub(text, "%%%%", "\1"), "%%[%-%d%.]*([sdf])", function(art)
        i = i + 1
        if art ~= "s" then return "99" end
        return namen[i] and NAME or "\226\130\172 9.999.999"
    end))
end
local anzahl = 0
for key in pairs(screen) do
    if de[key] ~= nil then
        anzahl = anzahl + 1
        for sprache, t in pairs({ de = de, en = en }) do
            local k = t[key .. "_kurz"] ~= nil and key .. "_kurz" or key
            local n = zeichen(fuelle(t[k] or "", k))
            T.ok(n <= MAX, string.format("Bildschirm %s %s: %d Zeichen", sprache, k, n))
        end
    end
end
T.ok(anzahl > 80, "die Suche findet die Meldungen (" .. anzahl .. ")")
-- Kurzfassungen: gleiche Art und Reihenfolge der Platzhalter (hintere duerfen fehlen), de und en vollstaendig
local function arten(s)
    local l = {}
    for a in string.gmatch((string.gsub(s, "%%%%", "")), "%%[%-%d%.]*([sdf])") do l[#l + 1] = a end
    return table.concat(l)
end
for sprache, t in pairs({ de = de, en = en }) do
    for key, text in pairs(t) do
        local lang = string.match(key, "^(.*)_kurz$")
        if lang ~= nil and t[lang] ~= nil and lang ~= "hw_core_fin_zusammen" then      -- kein Meldungstext
            local a, b = arten(t[lang]), arten(text)
            T.eq(b, string.sub(a, 1, #b), "Platzhalter " .. sprache .. " " .. key)
        end
    end
end
for key in pairs(de) do
    if string.find(key, "_kurz$") then T.ok(en[key] ~= nil, "englische Kurzfassung " .. key) end
end

-- ------------------------------------------------------------------ Client: Bildschirm kurz, Liste lang
reloadMod({ server = false, dedicated = false })
Stub.start()
local t = g_i18n.texts["FS25_Hofwirtschaft"]
t.hw_x_lang, t.hw_x_lang_kurz = "Sehr lange Fassung: %s mit %s Begründung.", "Kurz: %s"
HW.net.receiveNotice(1, "hinweis", "hw_x_lang", HW.codec.encode({ "Traktor", { geld = 5 } }))
T.eq(Stub.shown[#Stub.shown].text, "Kurz: Traktor", "Bildschirm: Kurzfassung")
T.eq(HW.net.notices[#HW.net.notices].text, "Sehr lange Fassung: Traktor mit 5 EUR Begründung.", "Liste: langer Text")
HW.net.receiveNotice(1, "wichtig", "hw_x_lang", HW.codec.encode({ "Traktor", { geld = -5200 } }))
T.eq(Stub.shown[#Stub.shown].text, "Kurz: Traktor", "wichtig: Kurzfassung")
T.eq(HW.net.notices[#HW.net.notices].text, "Sehr lange Fassung: Traktor mit - 5200 EUR Begründung.", "Minus steht vorn")
T.eq(HW.money.text(-5200), "- 5200 EUR", "eine Geldformatierung: Minus vorn")
T.eq(HW.menu.cell({ geld = -5200 }), "- 5200 EUR", "auch Menue und Listen"); T.eq(HW.money.text(5200), "5200 EUR", "ohne Vorzeichen"); T.eq(HW.money.text(-0.2), "0 EUR", "kein Minus vor null")

-- Sammelmeldung: eine Zeile, die wichtigste Kurzzeile, der Rest als Zahl
local zeilen = { { key = "hw_x_lang", args = { "Traktor", "x" }, rot = true } }
local text, rot = HW.net.formatSammel({ -1365, 2, zeilen, 2, 1 })
T.eq(text, "Achtung, Monatswechsel: Hofwirtschaft hat 1365 EUR abgebucht. Kurz: Traktor. + 3 weitere", "Sammelmeldung")
T.ok(rot, "rot")
t.hw_x_voll_kurz = "%s wird abgeholt, weil die Raten seit Monaten nicht bezahlt wurden und nichts geschah"
t.hw_x_voll = t.hw_x_voll_kurz
for _, z in ipairs({ "hw_x_voll", "hw_x_lang" }) do
    local voll = HW.net.formatSammel({ -9999999, 99, { { key = z, args = { NAME, "x" }, rot = true } }, 98, 99 })
    T.ok(zeichen(voll) <= MAX, "Sammelmeldung mit langen Namen und Betraegen: " .. zeichen(voll) .. " Zeichen: " .. voll)
    T.ok(string.find(voll, "9999999 EUR", 1, true) ~= nil and string.find(voll, "weitere", 1, true) ~= nil, "Betrag und Rest bleiben")
end
