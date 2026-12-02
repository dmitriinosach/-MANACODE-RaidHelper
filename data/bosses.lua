local _, ns = ...
ns.ENC = {
    marrowgar = 36612,
    deathwhisper = 36855,
    gunship = 36948,
    saurfang = 37813,
    festergut = 36626,
    rotface = 36627,
    putricide = 36678,
    council = 37970,
    lanathel = 37955,
    valithria = 36789,
    sindragosa = 36853,
    lichking = 36597,
    leviathan = 33113,
    ignis = 33118,
    razorscale = 33186,
    xt002 = 33293,
    ironcouncil = 32867,
    kologarn = 32930,
    auriaya = 33515,
    hodir = 32845,
    thorim = 32865,
    freya = 32906,
    mimiron = 33350,
    vezax = 33271,
    yogg = 33288,
    algalon = 32871,
    halion = 39863,
    beasts = 34796,
    jaraxxus = 34780,
    champions = 34441,
    twins = 34497,
    anubarak = 34564,
    dummy = 31144,
}
local E = ns.ENC
ns.encFaces = {
    [E.marrowgar] = "Interface\\Icons\\Achievement_Boss_LordMarrowgar",
    [E.deathwhisper] = "Interface\\Icons\\Achievement_Boss_LadyDeathwhisper",
    [E.saurfang] = "Interface\\Icons\\Achievement_Boss_Saurfang",
    [E.festergut] = "Interface\\Icons\\Achievement_Boss_FestergutRotface",
    [E.rotface] = "Interface\\Icons\\Achievement_Boss_FestergutRotface",
    [E.putricide] = "Interface\\Icons\\Achievement_Boss_ProfPutricide",
    [E.council] = "Interface\\Icons\\Achievement_Boss_PrinceTaldaram",
    [E.lanathel] = "Interface\\Icons\\Achievement_Boss_Lanathel",
    [E.sindragosa] = "Interface\\Icons\\Achievement_Boss_Sindragosa",
    [E.lichking] = "Interface\\Icons\\Achievement_Boss_LichKing",
    [E.leviathan] = "Interface\\Icons\\Achievement_Boss_TheFlameLeviathan_01",
    [E.ignis] = "Interface\\Icons\\Achievement_Boss_Ignis_01",
    [E.razorscale] = "Interface\\Icons\\Achievement_Boss_Razorscale",
    [E.xt002] = "Interface\\Icons\\Achievement_Boss_XT002Deconstructor_01",
    [E.ironcouncil] = "Interface\\Icons\\Achievement_Boss_TheIronCouncil_01",
    [E.kologarn] = "Interface\\Icons\\Achievement_Boss_Kologarn_01",
    [E.auriaya] = "Interface\\Icons\\Achievement_Boss_Auriaya_01",
    [E.hodir] = "Interface\\Icons\\Achievement_Boss_Hodir_01",
    [E.thorim] = "Interface\\Icons\\Achievement_Boss_Thorim",
    [E.freya] = "Interface\\Icons\\Achievement_Boss_Freya_01",
    [E.vezax] = "Interface\\Icons\\Achievement_Boss_GeneralVezax_01",
    [E.yogg] = "Interface\\Icons\\Achievement_Boss_YoggSaron_01",
    [E.algalon] = "Interface\\Icons\\Achievement_Boss_Algalon_01",
    [E.anubarak] = "Interface\\Icons\\Achievement_Boss_Anubarak",
}
ns.npcPortraits = {
    [36609] = "Interface\\Icons\\Achievement_Boss_SvalaSorrowgrave",
}
ns.bosses = {
    [36612] = E.marrowgar,
    [36855] = E.deathwhisper,
    [37813] = E.saurfang,
    [36626] = E.festergut,
    [36627] = E.rotface,
    [36678] = E.putricide,
    [37970] = E.council,
    [37973] = E.council,
    [37972] = E.council,
    [37955] = E.lanathel,
    [36789] = E.valithria,
    [36853] = E.sindragosa,
    [36597] = E.lichking,
    [36939] = E.gunship,
    [36948] = E.gunship,
    [33113] = E.leviathan,
    [33118] = E.ignis,
    [33186] = E.razorscale,
    [33293] = E.xt002,
    [33329] = E.xt002,
    [32867] = E.ironcouncil,
    [32927] = E.ironcouncil,
    [32857] = E.ironcouncil,
    [32930] = E.kologarn,
    [32933] = E.kologarn,
    [32934] = E.kologarn,
    [33515] = E.auriaya,
    [34014] = E.auriaya,
    [34035] = E.auriaya,
    [32845] = E.hodir,
    [32865] = E.thorim,
    [32906] = E.freya,
    [33350] = E.mimiron,
    [33432] = E.mimiron,
    [33651] = E.mimiron,
    [33670] = E.mimiron,
    [33271] = E.vezax,
    [33524] = E.vezax,
    [33288] = E.yogg,
    [33134] = E.yogg,
    [33890] = E.yogg,
    [33136] = E.yogg,
    [32871] = E.algalon,
}
ns.trashBosses = {
    [39751] = true,
    [39747] = true,
    [39746] = true,
}
ns.dummies = {
    [31144] = true, [31146] = true, [32541] = true, [32542] = true, [32543] = true,
    [32545] = true, [32546] = true, [32666] = true, [32667] = true,
}
ns.bossParts = {
    [33329] = true,
    [32933] = true,
    [32934] = true,
    [34014] = true,
    [34035] = true,
    [33432] = true,
    [33524] = true,
    [33134] = true,
    [33890] = true,
    [33136] = true,
}
ns.bossWin = {
    [E.valithria] = { [71196] = true },
    [E.saurfang] = { [72928] = true, [70628] = true },
}
ns.bossRequires = {
    [E.deathwhisper] = { E.marrowgar },
    [E.gunship] = { E.deathwhisper },
    [E.saurfang] = { E.gunship },
    [E.festergut] = { E.saurfang },
    [E.rotface] = { E.saurfang },
    [E.putricide] = { E.festergut, E.rotface },
    [E.council] = { E.saurfang },
    [E.lanathel] = { E.council },
    [E.valithria] = { E.saurfang },
    [E.sindragosa] = { E.valithria },
    [E.lichking] = { E.putricide, E.lanathel, E.sindragosa },
}
ns.bossYield = {
    [E.hodir] = true,
    [E.thorim] = true,
    [E.freya] = true,
    [E.algalon] = true,
}
ns.scriptedKills = {
    [E.lichking] = { [72350] = true },
}
ns.bossLast = {}
ns.bossSurvive = {
    [E.gunship] = true,
}
ns.raidBosses = {
    { map = "IcecrownCitadel", list = { E.marrowgar, E.deathwhisper, E.gunship, E.saurfang, E.festergut, E.rotface,
        E.putricide, E.council, E.lanathel, E.valithria, E.sindragosa, E.lichking } },
    { map = "TheRubySanctum", list = { E.halion } },
    { map = "TheArgentColiseum", list = { E.beasts, E.jaraxxus, E.champions, E.twins, E.anubarak } },
    { map = "Ulduar", list = { E.leviathan, E.ignis, E.razorscale, E.xt002, E.ironcouncil, E.kologarn, E.auriaya,
        E.hodir, E.thorim, E.freya, E.mimiron, E.vezax, E.yogg, E.algalon } },
}
ns.pollAuraBoss = {
    [71940] = E.valithria,
    [70873] = E.valithria,
    [70766] = E.valithria,
    [63050] = E.yogg,
    [63322] = E.vezax,
    [74807] = E.halion,
}
ns.dpsModel = {
    [E.rotface] = "boss",
    [E.sindragosa] = "boss",
    [E.council] = "boss",
}
ns.wasteNukes = { 42833, 42891, 47610, 60053, 48135,
    42926, 42925, 48819, 48818, 49938, 52212, 42938, 42937, 48466, 48467, 47820, 47819, 47823, 47822,
    58434, 58433, 49065, 49067, 61290, 61291 }
ns.wasteSplash = { 20424 }
ns.wasteGcd = {
    [42833] = 0.5, [47610] = 0.5, [48465] = 0.5,
    [42842] = 0.6, [42897] = 0.6, [47809] = 0.6, [47838] = 0.6,
    [49238] = 0.75,
    [58381] = 1.5, [42845] = 1.5,
}
ns.wasteArea = { 49048, 49047, 58434, 58433 }
ns.wasteExec = { 61006, 61005, 53351, 20647, 48806, 48805, 27180, 47825, 47824, 30545 }
ns.wasteChannel = { [58381] = 48156, [53022] = 53023, [49821] = 48045 }
ns.dpsAll = {
    [E.sindragosa] = "sum.dps.all.tombs",
}
ns.pollAuraEvery = {
    [70766] = 0.75,
}
ns.healBoss = {
    [E.valithria] = true,
}
ns.recBossOff = {
    [E.gunship] = true,
    [E.valithria] = true,
}
ns.bossVehicle = {
    [E.gunship] = true,
    [E.lichking] = true,
    [E.leviathan] = true,
}
ns.vehicles = {
    [36838] = E.gunship,
    [36839] = E.gunship,
}
ns.fullRegistry = {
    IcecrownCitadel = true,
    Ulduar = true,
}
ns.fixates = {
    [38222] = "tl.fixate.shade",
}
ns.bossShort = {
    [36612] = "marrowgar",
    [36855] = "deathwhisper",
    [36948] = "muradin",
    [36939] = "overlord",
    [37813] = "saurfang",
    [36626] = "festergut",
    [36627] = "rotface",
    [36678] = "putricide",
    [37970] = "valanar",
    [37973] = "taldaram",
    [37972] = "keleseth",
    [37955] = "lanathel",
    [36789] = "valithria",
    [36853] = "sindragosa",
    [36597] = "lichking",
    [33113] = "leviathan",
    [33118] = "ignis",
    [33186] = "razorscale",
    [33293] = "xt002",
    [33329] = "heart",
    [32867] = "steelbreaker",
    [32927] = "molgeim",
    [32857] = "brundir",
    [32930] = "kologarn",
    [32933] = "leftarm",
    [32934] = "rightarm",
    [33515] = "auriaya",
    [32845] = "hodir",
    [32865] = "thorim",
    [32906] = "freya",
    [33350] = "mimiron",
    [33432] = "mkii",
    [33651] = "vx001",
    [33670] = "aerial",
    [33271] = "vezax",
    [33524] = "animus",
    [33288] = "yogg",
    [33134] = "sara",
    [33890] = "brain",
    [32871] = "algalon",
    [34796] = "gormok",
    [35144] = "acidmaw",
    [34799] = "dreadscale",
    [34797] = "icehowl",
    [34780] = "jaraxxus",
    [34497] = "fjola",
    [34496] = "eydis",
    [34564] = "anubarak",
    [39863] = "halion",
    [40142] = "halion",
    [39751] = "baltharus",
    [39747] = "saviana",
    [39746] = "zarithrian",
}
