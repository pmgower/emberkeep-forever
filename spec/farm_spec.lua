-- Emberkeep_Farm's pure core: money text, loot messages, the session clock
-- and what the monitor says.
local ns = {}
for _, f in ipairs({ "Money", "LootMessage", "Session", "Store", "MonitorView", "FarmRows" }) do
  assert(loadfile("Emberkeep_Farm/Core/" .. f .. ".lua"))("Emberkeep_Farm", ns)
end
local Money, LootMessage, Session, Store, MonitorView, FarmRows =
  ns.Money, ns.LootMessage, ns.Session, ns.Store, ns.MonitorView, ns.FarmRows

-- The enUS client strings.
local EN = {
  YOU_LOOT_MONEY = "You loot %s",
  LOOT_MONEY_SPLIT = "Your share of the loot is %s.",
  YOU_LOOT_MONEY_GUILD = "You loot %s (%s deposited to guild bank)",
  LOOT_MONEY_SPLIT_GUILD = "Your share of the loot is %s. (%s deposited to guild bank)",
  LOOT_ITEM_SELF = "You receive loot: %s.",
  LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d.",
  GOLD_AMOUNT = "%d Gold",
  SILVER_AMOUNT = "%d Silver",
  COPPER_AMOUNT = "%d Copper",
}
local WOOL = "|cffffffff|Hitem:2592::::::::28:::::::::|h[Wool Cloth]|h|r"

describe("Money", function()
  it("formats copper the short way", function()
    assert.are.equal("25g 70s", Money.Format(257000))
    assert.are.equal("25g", Money.Format(250000))
    assert.are.equal("1g 05s", Money.Format(10512))
    assert.are.equal("18s 40c", Money.Format(1840))
    assert.are.equal("18s", Money.Format(1800))
    assert.are.equal("7c", Money.Format(7))
    assert.are.equal("0c", Money.Format(nil))
  end)

  it("reads coin text in the client's own words", function()
    local units = { gold = EN.GOLD_AMOUNT, silver = EN.SILVER_AMOUNT, copper = EN.COPPER_AMOUNT }
    assert.are.equal(1840, Money.Parse("18 Silver, 40 Copper", units))
    assert.are.equal(11840, Money.Parse("1 Gold, 18 Silver, 40 Copper", units))
    assert.are.equal(3, Money.Parse("3 Copper", units))
    assert.is_nil(Money.Parse("nothing here", units))
  end)

  it("rounds a rough early figure", function()
    assert.are.equal("~12g", Money.Rough(118000))
    assert.are.equal("~45s", Money.Rough(4480))
  end)
end)

describe("LootMessage", function()
  local p = LootMessage.New(EN)

  it("reads coin you looted, alone or as a group share", function()
    assert.are.equal(1840, p:Coin("You loot 18 Silver, 40 Copper"))
    assert.are.equal(512, p:Coin("Your share of the loot is 5 Silver, 12 Copper."))
  end)

  it("counts only your part when some goes to the guild bank", function()
    assert.are.equal(95, p:Coin("You loot 95 Copper (5 Copper deposited to guild bank)"))
    assert.are.equal(
      190,
      p:Coin("Your share of the loot is 1 Silver, 90 Copper. (1 Gold deposited to guild bank)")
    )
  end)

  it("reads items you looted, with their count", function()
    local link, n = p:Item("You receive loot: " .. WOOL .. "x3.")
    assert.are.equal(WOOL, link)
    assert.are.equal(3, n)
    link, n = p:Item("You receive loot: " .. WOOL .. ".")
    assert.are.equal(WOOL, link)
    assert.are.equal(1, n)
    assert.are.equal(2592, LootMessage.ItemId(link))
  end)

  it("ignores other players' loot, pushed items and crafting", function()
    assert.is_nil(p:Item("Jesus receives loot: " .. WOOL .. "."))
    assert.is_nil(p:Item("You receive item: " .. WOOL .. "."))
    assert.is_nil(p:Item("You create: " .. WOOL .. "."))
    assert.is_nil(p:Coin("Jesus loots 18 Silver"))
  end)

  it("handles numbered format strings from other languages", function()
    assert.are.equal("^Beute: (.+)x(%d+)%.$", LootMessage.Pattern("Beute: %1$sx%2$d."))
  end)
end)

describe("Session", function()
  local s
  before_each(function()
    s = Session.New({ zone = "Hillsbrad Foothills", level = 28, class = "HUNTER", char = "Huntress" })
  end)

  it("counts only active time: running and not paused", function()
    assert.are.equal(0, Session.Active(s, 100))
    Session.Start(s, 100)
    assert.are.equal(60, Session.Active(s, 160))
    Session.SetPaused(s, "resting", true, 160)
    assert.are.equal(60, Session.Active(s, 500), "paused in a city")
    Session.SetPaused(s, "afk", true, 500)
    Session.SetPaused(s, "resting", false, 520)
    assert.are.equal(60, Session.Active(s, 600), "still AFK after leaving the city")
    assert.are.equal("afk", Session.PauseReason(s))
    Session.SetPaused(s, "afk", false, 600)
    assert.are.equal(90, Session.Active(s, 630))
    Session.Stop(s, 630)
    assert.are.equal(90, Session.Active(s, 9999))
  end)

  it("works out gold per hour, and splits sure gold from items to sell", function()
    Session.Start(s, 0)
    Session.AddCoin(s, 1840, 10)
    Session.AddItem(s, 2592, 3, 33, { name = "Wool Cloth", quality = 1 }, 20) -- white: AH
    Session.AddItem(s, 1, 1, 160, { name = "Torn Leather Pants", quality = 0 }, 30) -- grey: sure
    assert.are.equal(1840 + 99 + 160, Session.Total(s))
    local sure, ah = Session.Split(s)
    assert.are.equal(2000, sure)
    assert.are.equal(99, ah)
    assert.are.equal(2099 * 2, Session.Rate(s, 1800))
    local sureRate, ahRate = Session.SplitRate(s, 1800)
    assert.are.equal(4000, sureRate)
    assert.are.equal(198, ahRate)
    assert.is_nil(Session.Rate(s, 30), "nothing to say in the first minute")
  end)

  it("ignores loot when no session is running, but keeps loot taken while paused", function()
    assert.is_false(Session.AddCoin(s, 100, 0))
    Session.Start(s, 0)
    Session.SetPaused(s, "manual", true, 10)
    assert.is_true(Session.AddCoin(s, 100, 20))
    assert.are.equal(100, s.coin)
  end)

  it("keeps a short feed, newest first, and the best drop", function()
    Session.Start(s, 0)
    Session.AddItem(s, 10, 1, 500, { name = "Cheap" }, 1)
    Session.AddItem(s, 11, 1, 9000, { name = "Green", quality = 2 }, 2)
    Session.AddCoin(s, 40, 3)
    assert.is_nil(s.feed[1].id)
    assert.are.equal("Green", s.feed[2].name)
    assert.are.equal("Green", Session.BestDrop(s).name)
    for i = 1, 60 do
      Session.AddCoin(s, 1, 3 + i)
    end
    assert.are.equal(Session.MAX_FEED, #s.feed)
  end)

  it("samples once per active minute and draws the session's rate", function()
    Session.Start(s, 0)
    assert.is_false(Session.Sample(s, 30))
    Session.AddCoin(s, 600, 40)
    assert.is_true(Session.Sample(s, 60))
    assert.is_false(Session.Sample(s, 90))
    assert.is_true(Session.Sample(s, 120))
    local c = Session.Curve(s)
    assert.are.equal(2, #c)
    assert.are.equal(36000, c[1].rate)
    assert.are.equal(18000, c[2].rate)
  end)

  it("thins old samples instead of growing forever", function()
    Session.Start(s, 0)
    for m = 1, Session.MAX_SAMPLES + 1 do
      Session.Sample(s, m * 60)
    end
    assert.is_true(#s.samples <= Session.MAX_SAMPLES)
    assert.are.equal(60, s.samples[1].active)
  end)

  it("compares the last 15 minutes with the whole session", function()
    Session.Start(s, 0)
    for m = 1, 30 do
      Session.AddCoin(s, m <= 15 and 100 or 300, m * 60 - 1)
      Session.Sample(s, m * 60)
    end
    -- 1500 then 4500 copper: the session averages 12000/h, the last 15m 18000/h.
    assert.are.equal(0.5, Session.Trend(s, 1800))
    assert.is_nil(Session.Trend(Session.New(), 0))
  end)

  it("after a crash or reload, counts only up to when the addon last checked in", function()
    Session.Start(s, 100)
    -- The game closed at 200 without a logout; you log back in at 5000.
    Session.Recover(s, 200, 5000)
    assert.are.equal(100, Session.Active(s, 5000))
    assert.are.equal(160, Session.Active(s, 5060), "counting again")
  end)

  it("stops counting while logged out and picks up on login", function()
    Session.Start(s, 0)
    Session.SetPaused(s, "offline", true, 600)
    Session.Recover(s, 600, 90000)
    assert.are.equal(600, Session.Active(s, 90000))
    assert.is_true(Session.IsCounting(s))
  end)

  it("takes destroyed loot back off, but only what this session looted", function()
    Session.Start(s, 0)
    Session.AddItem(s, 2592, 3, 33, { name = "Wool Cloth", quality = 1 }, 1)
    Session.AddItem(s, 1, 2, 160, { name = "Torn Leather Pants", quality = 0 }, 2)
    assert.are.equal(1, Session.RemoveItem(s, 1, 1, 3))
    assert.are.equal(99 + 160, s.items)
    assert.are.equal(160, select(1, Session.Split(s)), "the destroyed grey leaves sure gold")
    assert.are.equal(3, Session.RemoveItem(s, 2592, 5, 4), "can't destroy more than was looted")
    assert.are.equal(0, Session.RemoveItem(s, 2592, 1, 5))
    assert.are.equal(0, Session.RemoveItem(s, 999, 1, 6), "an item this session never looted")
    assert.are.equal(160, s.items)
    assert.are.equal(99 + 160, s.destroyed)
    assert.is_true(s.feed[1].destroyed)
    assert.are.equal(-99, s.feed[1].value)
    assert.are.equal("Torn Leather Pants", Session.BestDrop(s).name, "wool is all gone")
    Session.Stop(s, 600)
    assert.are.same({ [2592] = 0, [1] = 1 }, Session.Record(s, 600).loot)
  end)

  it("saves totals only when it ends", function()
    Session.Start(s, 0)
    Session.AddCoin(s, 50, 1)
    Session.AddItem(s, 2592, 2, 33, { quality = 1 }, 2)
    Session.Stop(s, 600)
    local r = Session.Record(s, 600)
    assert.are.same({
      endedAt = 600,
      active = 600,
      coin = 50,
      items = 66,
      greys = 0,
      destroyed = 0,
      loot = { [2592] = 2 },
      zone = "Hillsbrad Foothills",
      level = 28,
      class = "HUNTER",
      char = "Huntress",
    }, r)
  end)
end)

describe("Store", function()
  it("fills in a new or partial saved table", function()
    local db = Store.Init(nil)
    assert.are.same({}, db.current)
    assert.are.same({}, db.sessions)
    assert.is_true(db.monitor.shown)
    local kept = Store.Init({ sessions = { { coin = 1 } }, monitor = { shown = false } })
    assert.are.equal(1, #kept.sessions)
    assert.is_false(kept.monitor.shown)
  end)
end)

describe("MonitorView", function()
  it("says how long, the short way", function()
    assert.are.equal("1h 09m", MonitorView.Clock(4152))
    assert.are.equal("6m", MonitorView.Clock(400))
    assert.are.equal("45s", MonitorView.Clock(45))
  end)

  it("invites you to start when there's no session", function()
    local v = MonitorView.Build(nil, 0)
    assert.are.equal("-", v.rate)
    assert.are.equal("click to start", v.trend)
    assert.are.equal("No session", v.status)
  end)

  it("shows a rough grey estimate in the first five minutes", function()
    local s = Session.New()
    Session.Start(s, 0)
    Session.AddCoin(s, 10000, 10)
    local v = MonitorView.Build(s, 180)
    assert.are.equal("~20g", v.rate)
    assert.are.equal("dim", v.rateTone)
    assert.are.equal("estimating, 3m in", v.trend)
    assert.are.equal("~20g", v.vendor)
    assert.are.equal("~0s", v.ah)
  end)

  it("shows the rate in gold once it settles, and why it's paused", function()
    local s = Session.New()
    Session.Start(s, 0)
    Session.AddCoin(s, 50000, 10)
    Session.AddItem(s, 2592, 4, 2500, { quality = 1 }, 20)
    Session.SetPaused(s, "resting", true, 3600)
    local v = MonitorView.Build(s, 3700, "Tarren Mill")
    assert.are.equal("6g", v.rate)
    assert.are.equal("gold", v.rateTone)
    assert.are.equal("5g", v.vendor)
    assert.are.equal("1g", v.ah)
    assert.are.equal("6g", v.total)
    assert.are.equal("1h 00m", v.clock)
    assert.are.equal("Paused · Tarren Mill", v.status)
    assert.are.equal("warn", v.statusTone)
  end)

  it("says whether the last 15 minutes are up or down", function()
    local s = Session.New()
    Session.Start(s, 0)
    for m = 1, 30 do
      Session.AddCoin(s, m <= 15 and 300 or 100, m * 60 - 1)
      Session.Sample(s, m * 60)
    end
    local v = MonitorView.Build(s, 1800)
    assert.are.equal("-50% last 15 min", v.trend)
    assert.are.equal("bad", v.trendTone)
    assert.are.equal(30, #v.bars)
  end)
end)

describe("FarmRows", function()
  local function clock(at)
    return "t" .. at
  end

  it("lists the loot newest first and says what each line counts as", function()
    local s = Session.New()
    Session.Start(s, 0)
    Session.AddCoin(s, 120, 10)
    Session.AddItem(s, 3300, 1, 33, { name = "Rabbit's Foot", quality = 0 }, 20)
    Session.AddItem(s, 2592, 3, 2500, { name = "Wool Cloth", quality = 1 }, 30)
    Session.RemoveItem(s, 2592, 1, 40)
    local rows = FarmRows.Loot(s, clock)
    assert.are.same({ "destroyed", "ah", "vendor", "coin" }, {
      rows[1].kind,
      rows[2].kind,
      rows[3].kind,
      rows[4].kind,
    })
    assert.are.equal("t40", rows[1].time)
    assert.are.equal("Wool Cloth", rows[2].name)
    assert.are.equal(3, rows[2].count)
    assert.are.equal("Coin", rows[4].name)
    assert.is_nil(rows[4].count)
  end)

  it("has no loot rows without a session", function()
    assert.are.same({}, FarmRows.Loot(nil, clock))
  end)

  it("lists saved sessions newest first with vendor and AH rates", function()
    local sessions = {
      {
        endedAt = 100,
        active = 1800,
        coin = 3000,
        greys = 1000,
        items = 5000,
        char = "Pheubar",
        zone = "Duskwood",
      },
      { endedAt = 200, active = 30, coin = 10, items = 0 },
    }
    local rows = FarmRows.Sessions(sessions, clock)
    assert.are.equal("t200", rows[1].date)
    assert.is_nil(rows[1].rate)
    assert.are.equal("?", rows[1].char)
    assert.are.equal("Duskwood", rows[2].zone)
    assert.are.equal(16000, rows[2].rate)
    assert.are.equal(8000, rows[2].vendorRate)
    assert.are.equal(8000, rows[2].ahRate)
  end)
end)
