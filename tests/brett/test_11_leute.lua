-- Bekannte Gesichter am Dorfbrett: wer ein Vorhaben mit dem Hof zu Ende gebracht hat, haengt selbst Zettel auf
local BR, JP
local function fall(name, fn)
    local ok, err = pcall(fn)
    T.ok(ok, name .. ": " .. tostring(err))
end

local function setup(o)
    o = o or {}
    local m = g_currentMission
    if m ~= nil then m.hofMenu, m.hofPost, m.hofBuchLiefert, m.hofZettelGeschafft, m.hofNachbarn = nil, nil, nil, nil, nil end
    reloadMod{ dedicated = true, mit = o.ohneJahr and "" or "jahr" }
    BR, JP = HW.brett, HW.jahr
    BR.WERTE.besonders = false
    Stub.start()
    Stub.newConnection(1)
    Stub.update(10000)
    BR.hof(1).zettel = {}
end

local function fertig(farmId, ...)
    local st = JP.hof(farmId)
    st.fertig = {}
    for i, e in ipairs({ ... }) do st.fertig[i] = { id = e, kapitel = 1, nr = i, monat = 1 } end
end

local function texte() return g_i18n.texts["FS25_Hofwirtschaft"] end
local function zettel(kid, wer, monat) return { id = kid .. "-" .. (monat or 5), kid = kid, wer = wer, monat = monat or 5 } end
local posts
local function horch()
    posts = {}
    HW.heute.post = function(_, e) posts[#posts + 1] = e end
end

fall("jede Person hat Namen und mindestens vier Saetze fuer vorhandene Zettel", function()
    setup()
    for _, person in ipairs(BR.REIHE_LEUTE) do
        local l = BR.LEUTE[person]
        T.ok(#l.kids >= 4, person .. " hat vier Saetze")
        if person ~= "nachbar" then T.ok(texte()["hw_brett_p_wer_" .. person] ~= nil, "Name " .. person) end
        for _, kid in ipairs(l.kids) do
            local basis = kid:gsub("[bc]$", "")
            T.ok(BR.byKid[basis] ~= nil, "Katalogzeile " .. kid)
            local s = texte()["hw_brett_p_" .. person .. "_" .. kid]
            T.ok(s ~= nil and #s > 0 and #s <= 160, "Satz " .. person .. " " .. tostring(kid))
        end
    end
end)

fall("unbekannt: alles bleibt wie bisher", function()
    setup()
    horch()
    local z = zettel("F03", "werkstatt")
    T.ok(not BR.gesichtAn(1, z, {}), "niemand")
    T.eq(z.person, nil, "gleich")
    T.eq(BR.absender(z), "hw_brett_wer_werkstatt")
    T.eq(BR.satzSchluessel(z), "hw_brett_F03_s")
    T.eq(#posts, 0, "gleich")
end)

fall("ohne Jahresprogramm kein Fehler", function()
    setup({ ohneJahr = true })
    T.eq(HW.jahr, nil, "gleich")
    T.ok(not BR.gesichtAn(1, zettel("F03", "werkstatt"), {}))
end)

fall("Henning haengt in seiner Rolle immer selbst, Bescheid nur einmal, nur beim eigenen Hof", function()
    setup()
    fertig(1, "scheune")
    horch()
    local z = zettel("F03", "werkstatt")
    T.ok(BR.gesichtAn(1, z, {}), "Henning")
    T.eq(z.person, "werkstatt")
    T.eq(BR.absender(z), "hw_brett_p_wer_werkstatt")
    T.eq(BR.satzSchluessel(z), "hw_brett_p_werkstatt_F03")
    T.eq(#posts, 1, "gleich")
    T.eq(posts[1].text, "hw_brett_p_msg_neu")
    T.ok(BR.gesichtAn(1, zettel("F04", "werkstatt", 6), {}))
    T.eq(#posts, 1, "nur beim ersten Mal")
    T.ok(not BR.gesichtAn(2, zettel("F03", "werkstatt"), {}), "anderer Hof")
end)

fall("als Gast nur ab und zu und hoechstens einmal je Monat", function()
    setup()
    fertig(1, "scheune")
    horch()
    local mit, ohne = 0, 0
    for monat = 1, 60 do
        if BR.werHaengt(1, zettel("F01", "schreiner", monat), {}) == "werkstatt" then mit = mit + 1 else ohne = ohne + 1 end
        T.eq(BR.werHaengt(1, zettel("F01", "schreiner", monat), { werkstatt = true }), nil, "gleich")
    end
    T.ok(mit > 10 and ohne > 10, "gemischt " .. mit .. "/" .. ohne)
end)

fall("der Nachbar kommt mit seinem Namen", function()
    setup()
    g_currentMission.hofNachbarn = function() return { { title = "Bauer Alt" } } end
    fertig(1, "nachbar")
    horch()
    local z
    for monat = 1, 20 do
        z = zettel("F10", "nachbar", monat)
        if BR.gesichtAn(1, z, {}) then break end
    end
    T.eq(z.person, "nachbar")
    T.eq(z.name, "Bauer Alt")
    T.eq(BR.absender(z), "Bauer Alt")
    T.eq(BR.satzSchluessel(z), "hw_brett_p_nachbar_F10")
end)

fall("Aushang: Person wird gespeichert, geht zum Spieler und Lohn bleibt gleich", function()
    setup()
    Stub.baeume = {}
    Stub.feld(1, "WHEAT", "Katie", { ha = 2 })
    Stub.station("Markt A", { WHEAT = 0.5, BOARDS = 1, WOOL = 1 })
    Stub.silo(1, { BOARDS = 20000, WOOL = 9000, WHEAT = 20000 })
    for _, w in ipairs({ "BOARDS", "WOOL", "WHEAT" }) do BR.hof(1).erzeugt[w] = HW.month() end
    -- jede Zettelart gehoert in diesem Lauf Henning
    BR.LEUTE.werkstatt.eigen = nil
    local alle = {}
    for _, k in ipairs(BR.KATALOG) do alle[#alle + 1] = k.kid end
    BR.LEUTE.werkstatt.kids = alle
    local echt = BR.werHaengt
    BR.werHaengt = function(farmId, z, schon) if not schon.werkstatt then return "werkstatt", "x" end end
    local function haengen()
        local st = BR.hof(1)
        st.zettel, st.gehaengt, st.anwesend = {}, nil, HW.month()
        st.verlauf, st.klasse, st.oft = {}, {}, {}
        T.ok(BR.haengen(1), "gehaengt")
        return st.zettel
    end
    local mit = haengen()
    T.ok(#mit > 0, "Zettel da")
    local personen, wert = 0, {}
    for _, z in ipairs(mit) do
        if z.person == "werkstatt" then personen = personen + 1 end
        wert[z.id] = z.wert
    end
    T.eq(personen, 1, "gleich")
    local sicht = HW.codec.decode(BR.encode(1))
    T.eq(sicht.zettel[1].person, mit[1].person, "gleich")
    BR.werHaengt = function() return nil end
    for _, z in ipairs(haengen()) do T.eq(z.wert, wert[z.id], "gleicher Lohn") end
    BR.werHaengt = echt
end)
