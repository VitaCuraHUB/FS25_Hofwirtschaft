-- FS25_Hofwirtschaft - feste ID-Tabelle (Bauplan 2.2). Gehoert dem Kern.
-- RedTape speichert diese Nummern dauerhaft im Spielstand und sendet sie an Clients.
-- REGELN: Eine ID wird nie geaendert und nie wiederverwendet. Neue IDs nur anhaengen und
-- in tests/ids-erwartet.txt nachtragen (build.ps1 bricht bei jeder Abweichung ab).
-- Nummernkreise: Richtlinien 1001-1099, Programme 1101-1199.
-- Format: eine Zeile je ID (build.ps1 liest diese Zeilen mit einem Muster).

HWIds = {}
HWIds.MIN = 1001
HWIds.POLICY_MIN, HWIds.POLICY_MAX = 1001, 1099
HWIds.SCHEME_MIN, HWIds.SCHEME_MAX = 1101, 1199

HWIds.list = {
    { id = 1002, art = "policy", modul = "rl", baustein = "R2", key = "RL_R2_DUENGEOBERGRENZE" },
    { id = 1003, art = "policy", modul = "rl", baustein = "R3", key = "RL_R3_FRUCHTVIELFALT" },
    { id = 1004, art = "policy", modul = "rl", baustein = "R4", key = "RL_R4_WINTERBEDECKUNG" },
    { id = 1006, art = "policy", modul = "rl", baustein = "R6", key = "RL_R6_MASCHINEN_HU" },
    { id = 1099, art = "policy", modul = "probe", baustein = "K0", key = "KERN_PROBE_RICHTLINIE" },
    { id = 1101, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_01" },
    { id = 1102, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_02" },
    { id = 1103, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_03" },
    { id = 1104, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_04" },
    { id = 1105, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_05" },
    { id = 1106, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_06" },
    { id = 1107, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_07" },
    { id = 1108, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_08" },
    { id = 1109, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_09" },
    { id = 1110, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_10" },
    { id = 1111, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_11" },
    { id = 1112, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_12" },
    { id = 1113, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_13" },
    { id = 1114, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_14" },
    { id = 1115, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_15" },
    { id = 1116, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_16" },
    { id = 1117, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_17" },
    { id = 1118, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_18" },
    { id = 1119, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_19" },
    { id = 1120, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_20" },
    { id = 1121, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_21" },
    { id = 1122, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_22" },
    { id = 1123, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_23" },
    { id = 1124, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_24" },
    { id = 1125, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_25" },
    { id = 1126, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_26" },
    { id = 1127, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_27" },
    { id = 1128, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_28" },
    { id = 1129, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_29" },
    { id = 1130, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_30" },
    { id = 1131, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_31" },
    { id = 1132, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_32" },
    { id = 1133, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_33" },
    { id = 1134, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_34" },
    { id = 1135, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_35" },
    { id = 1136, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_36" },
    { id = 1137, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_37" },
    { id = 1138, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_38" },
    { id = 1139, art = "scheme", modul = "pg", baustein = "P1", key = "PG_P1_TEST_39" },
    { id = 1140, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_01" },
    { id = 1141, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_02" },
    { id = 1142, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_03" },
    { id = 1143, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_04" },
    { id = 1144, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_05" },
    { id = 1145, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_06" },
    { id = 1146, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_07" },
    { id = 1147, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_08" },
    { id = 1148, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_09" },
    { id = 1149, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_10" },
    { id = 1150, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_11" },
    { id = 1151, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_12" },
    { id = 1152, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_13" },
    { id = 1153, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_14" },
    { id = 1154, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_15" },
    { id = 1155, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_16" },
    { id = 1156, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_17" },
    { id = 1157, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_18" },
    { id = 1158, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_19" },
    { id = 1159, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_20" },
    { id = 1160, art = "scheme", modul = "pg", baustein = "P3", key = "PG_P3_KULTURPRAEMIE" },
    { id = 1161, art = "scheme", modul = "pg", baustein = "P4", key = "PG_P4_BLUEHSTREIFEN" },
    { id = 1171, art = "scheme", modul = "pg", baustein = "P9", key = "PG_P9_TIERWOHL" },
    { id = 1172, art = "scheme", modul = "pg", baustein = "P11", key = "PG_P11_AGRARDIESEL" },
    { id = 1173, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_21" },
    { id = 1174, art = "scheme", modul = "pg", baustein = "P2", key = "PG_P2_AUFLAGE_22" },
    { id = 1199, art = "scheme", modul = "probe", baustein = "K0", key = "KERN_PROBE_PROGRAMM" },
}

HWIds.byId = {}
HWIds.byKey = {}
for _, e in ipairs(HWIds.list) do
    HWIds.byId[e.id] = e
    HWIds.byKey[e.key] = e
end

-- ID zu einem Schluessel, z. B. HWIds.get("RL_R2_DUENGEOBERGRENZE") -> 1002
function HWIds.get(key)
    local e = HWIds.byKey[key]
    return e and e.id or nil
end

function HWIds.isOurs(id)
    return type(id) == "number" and id >= HWIds.MIN
end

-- alle Eintraege eines Moduls, optional nur eine Art ("policy" | "scheme")
function HWIds.forModule(modul, art)
    local res = {}
    for _, e in ipairs(HWIds.list) do
        if e.modul == modul and (art == nil or e.art == art) then res[#res + 1] = e end
    end
    return res
end
