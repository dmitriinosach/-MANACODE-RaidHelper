local _, ns = ...
ns.news = {
    after = "1.21.1",
    rows = {
        { art = "dps", text = "news.rot.view" },
        { spell = 48160, text = "news.rot.dur" },
        { tex = "Interface\\Icons\\INV_Jewelry_Trinket_04", text = "news.rot.fx" },
        { art = "target", text = "news.rot.tip" },
        { art = "timer", text = "news.rot.zoom" },
        { art = "stats", text = "news.rot.cmp" },
    },
    steps = {
        { where = "shell", spot = "log.rot", title = "news.s.rot", text = "news.s.rot.text" },
    },
}
