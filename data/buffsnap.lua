local _, ns = ...
ns.zoneBuff = {
    map = "IcecrownCitadel",
    id = 73825,
    ids = { 73762, 73824, 73825, 73826, 73827, 73828, 73816, 73818, 73819, 73820, 73821, 73822 },
}
ns.buffSnap = {
    { id = 25780, class = "PALADIN" },
    { id = 31801, class = "PALADIN" }, { id = 53736, class = "PALADIN" }, { id = 20375, class = "PALADIN" },
    { id = 20166, class = "PALADIN" }, { id = 20165, class = "PALADIN" }, { id = 21084, class = "PALADIN" },
    { id = 20164, class = "PALADIN" },
    { id = 2457, class = "WARRIOR" }, { id = 71, class = "WARRIOR" }, { id = 2458, class = "WARRIOR" },
    { id = 48266, class = "DEATHKNIGHT" }, { id = 48263, class = "DEATHKNIGHT" }, { id = 48265, class = "DEATHKNIGHT" },
    { id = 768, class = "DRUID" }, { id = 9634, class = "DRUID" }, { id = 24858, class = "DRUID" },
    { id = 33891, class = "DRUID" },
    { id = 15473, class = "PRIEST" },
    { id = 61847, class = "HUNTER" }, { id = 34074, class = "HUNTER" },
    { id = ns.zoneBuff.id, ids = ns.zoneBuff.ids, map = ns.zoneBuff.map },
    { id = 48168, class = "PRIEST" }, { id = 15286, class = "PRIEST" },
    { id = 43046, class = "MAGE" }, { id = 43024, class = "MAGE" }, { id = 43008, class = "MAGE" },
    { id = 47893, class = "WARLOCK" }, { id = 47889, class = "WARLOCK" },
    { id = 57960, class = "SHAMAN" }, { id = 49281, class = "SHAMAN" },
    { id = 57399, ids = { 57399 } },
}
ns.ownBuffs = {
    all = { { 57399 } },
    PRIEST = { { 48168 }, { 15473, tree = 3 }, { 15286, tree = 3 } },
    MAGE = { { 43046, 43024, 43008 } },
    WARLOCK = { { 47893, 47889 } },
    SHAMAN = { { 57960, 49281 } },
    PALADIN = { { 31801, 53736, 20375, 20166, 20165, 21084, 20164 }, { 25780, tree = 2 } },
    HUNTER = { { 61847, 34074 } },
    DRUID = { { 24858, tree = 1 } },
}
ns.tankSigns = {
    [71] = { class = "WARRIOR" },
    [48263] = { class = "DEATHKNIGHT" },
    [9634] = { class = "DRUID" },
    [5487] = { class = "DRUID" },
}
ns.tankSpec = {
    trees = { WARRIOR = 3, PALADIN = 2, DRUID = 2 },
    forms = { DRUID = { [5487] = true, [9634] = true, [768] = false } },
    classes = { WARRIOR = true, PALADIN = true, DRUID = true, DEATHKNIGHT = true },
    manaMax = { PALADIN = 10000 },
    defense = 400,
}
ns.tankAuras = {
    [ns.ENC.lanathel] = { [70445] = true },
}
