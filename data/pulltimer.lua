local _, ns = ...
ns.pullTimer = {
    early = 2,
    window = 180,
    dup = 1.5,
    min = 1,
    max = 180,
    icon = 100,
    addon = { ["DBMv4-PT"] = "pt", ["DBMv4-Pizza"] = "pizza" },
    pizza = { ["Атака"] = true, ["Pull in"] = true, ["Pull en"] = true, ["Pull dans"] = true },
    chat = {
        "Атака через (%d+) сек",
        "Пулл через (%d+)",
        "пулл через (%d+)",
        "Пул через (%d+)",
        "пул через (%d+)",
        "Pull in (%d+)",
        "pull in (%d+)",
        "Pull en (%d+)",
        "pull en (%d+)",
    },
    minutes = { "мин", "min" },
    breaks = { ["Перерыв!"] = true, ["Перерыв"] = true, ["Break time!"] = true, ["Break"] = true },
    clockMax = 3600,
}
ns.autoPull = {
    { id = "saurfang", sec = 100, say = "Все павшие воины Орды, все дохлые псы Альянса" },
    { id = "saurfang", sec = 100, say = "For every Horde soldier that you killed" },
    { id = "saurfang", sec = 100, say = "Por cada soldado de la Horda que matasteis" },
    { id = "saurfang", sec = 99, say = "Кор'крон, выдвигайтесь!" },
    { id = "saurfang", sec = 99, say = "Kor'kron, move out!" },
    { id = "lk", sec = 53, say = "Неужели прибыли наконец хваленые силы Света?" },
    { id = "lk", sec = 53, say = "So the Light's vaunted justice has finally arrived?" },
    { id = "lk", sec = 53, say = "por fin ha llegado la elogiada justicia de la Luz?" },
}
ns.pullWho = {
    period = 0.25,
    delay = 0.3,
    window = 10,
    gap = 0.25,
    ties = 4,
    aim = 1,
    toast = 4,
}
ns.pullSniff = {
    hit = 4,
    kill = 10,
    share = 0.25,
    icon = 53,
}
ns.awardIcons = {
    jopo = 53,
    top5 = 1719,
    buffed = 57933,
    rod = 324,
    first = 5384,
    alive = 642,
    puddles = 49938,
}
