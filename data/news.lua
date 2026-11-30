local _, ns = ...
ns.news = {
    after = "1.16.0",
    rows = {
        { art = "target", text = "news.r.strong" },
        { spell = 48018, text = "news.r.circle" },
        { art = "raid", text = "news.r.split" },
        { spell = 47809, text = "news.r.castring" },
        { tex = "Interface\\Icons\\INV_Misc_Note_01", text = "news.r.tip" },
        { tex = "Interface\\Icons\\Ability_Warrior_Taunt", text = "news.r.threat" },
        { tex = "Interface\\Icons\\Achievement_Boss_LichKing", text = "news.r.foes" },
        { art = "hps", text = "news.r.feed" },
        { spell = 58704, text = "news.r.totems" },
        { tex = "Interface\\Icons\\INV_Misc_Key_03", text = "news.r.alt" },
        { art = "timer", text = "news.r.phase" },
        { tex = "Interface\\Icons\\INV_Misc_Map_01", text = "news.r.tactics", addon = "ManaCode_Tactics" },
        { tex = "Interface\\Icons\\Ability_Warrior_RallyingCry", text = "news.r.tacsync", addon = "ManaCode_Tactics" },
        { tex = "Interface\\Icons\\INV_Inscription_Tradeskill01", text = "news.r.tacpen", addon = "ManaCode_Tactics" },
    },
    steps = {
        { where = "iso", spot = "iso.foes", title = "news.s.foes", text = "news.s.foes.text" },
        { where = "iso", spot = "iso.row.castview", title = "news.s.castview", text = "news.s.castview.text" },
        { where = "iso", spot = "iso.chk.view", title = "news.s.view", text = "news.s.view.text" },
        { where = "iso", spot = "iso.row.foemod", title = "news.s.foemod", text = "news.s.foemod.text" },
        { where = "iso", spot = "iso.ext", title = "news.s.tacpen", text = "news.s.tacpen.text", addon = "ManaCode_Tactics" },
    },
}
