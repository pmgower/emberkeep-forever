local XpBar = dofile("Emberkeep/Core/XpBar.lua")
local Format = dofile("Emberkeep/Core/Format.lua")

local function reading(over)
  local r = {
    level = 27,
    maxLevel = 60,
    xp = 18420,
    xpMax = 31600,
    rested = 9480,
    restCap = 31600 * 1.62,
    done = 2150,
    doneCount = 3,
    travel = 0,
    travelCount = 0,
    open = 3400,
    openCount = 5,
    bagStacks = 0,
  }
  for k, v in pairs(over or {}) do
    r[k] = v
  end
  return r
end

local ALL = { bag = true, rate = true, timeToLevel = true }

describe("XpBar.Shows", function()
  it("shows below max level with a good read", function()
    assert.is_true(XpBar.Shows(reading()))
  end)

  it("hides at max level", function()
    assert.is_false(XpBar.Shows(reading({ level = 60 })))
  end)

  it("hides when XP to level reads 0, as it does while logging out", function()
    assert.is_false(XpBar.Shows(reading({ xpMax = 0 })))
    assert.is_false(XpBar.Shows(reading({ xp = false })))
  end)
end)

describe("XpBar.Segments", function()
  it("puts quests after XP and rested behind them, as shares of the bar", function()
    local s = XpBar.Segments(reading({ xp = 5000, xpMax = 10000, done = 1000, open = 2000, rested = 3000 }))
    assert.are.equal(0.5, s.xp)
    assert.are.same({ 0.5, 0.6 }, s.done)
    assert.are.same({ 0.6, 0.8 }, s.open)
    assert.are.same({ 0.5, 0.8 }, s.rested)
  end)

  it("puts quests to travel to between those ready and those in progress", function()
    local s = XpBar.Segments(reading({ xp = 5000, xpMax = 10000, done = 1250, travel = 1250, open = 2500 }))
    assert.are.same({ 0.5, 0.625 }, s.done)
    assert.are.same({ 0.625, 0.75 }, s.travel)
    assert.are.same({ 0.75, 1 }, s.open)
  end)

  it("never runs past the end of the bar", function()
    local s = XpBar.Segments(reading({ xp = 9000, xpMax = 10000, done = 5000, open = 5000, rested = 15000 }))
    assert.are.same({ 0.9, 1 }, s.done)
    assert.are.same({ 1, 1 }, s.open)
    assert.are.same({ 0.9, 1 }, s.rested)
  end)

  it("treats missing quest and rested XP as none", function()
    local s = XpBar.Segments(reading({ done = false, travel = false, open = false, rested = false }))
    assert.are.equal(s.xp, s.done[2])
    assert.are.equal(s.xp, s.travel[2])
    assert.are.equal(s.xp, s.open[2])
    assert.are.equal(s.xp, s.rested[2])
  end)
end)

describe("XpBar.Texts", function()
  it("writes level, XP with percent, and rested", function()
    local left, middle, right = XpBar.Texts(reading())
    assert.are.equal("Level 27", left)
    assert.are.equal("18,420 / 31,600 · 58.2%", middle)
    assert.are.equal("Rested 30%", right)
  end)

  it("says when rested XP is at its cap", function()
    local _, _, right = XpBar.Texts(reading({ xp = 6952, rested = 31600 * 1.62 }))
    assert.are.equal("Rested 162% · capped", right)
  end)

  it("leaves rested empty with none", function()
    local _, _, right = XpBar.Texts(reading({ rested = 0 }))
    assert.are.equal("", right)
  end)
end)

describe("XpBar numbers", function()
  it("adds thousands commas", function()
    assert.are.equal("950", XpBar.Number(950))
    assert.are.equal("31,600", XpBar.Number(31600))
    assert.are.equal("1,250,000", XpBar.Number(1250000))
  end)

  it("shortens big numbers for the chips", function()
    assert.are.equal("9,500", XpBar.Short(9500))
    assert.are.equal("14.2k", XpBar.Short(14230))
    assert.are.equal("1.3m", XpBar.Short(1260000))
  end)
end)

describe("XpBar session rate", function()
  it("has no rate in the first minute or before any XP", function()
    local s = XpBar.NewSession(reading(), 1000)
    assert.is_nil(XpBar.PerHour(s, 1030))
    assert.is_nil(XpBar.PerHour(s, 5000))
  end)

  it("counts XP gained per hour", function()
    local s = XpBar.NewSession(reading({ xp = 10000 }), 0)
    XpBar.Gain(s, reading({ xp = 13000 }), 900)
    XpBar.Gain(s, reading({ xp = 15000 }), 1800)
    assert.are.equal(10000, XpBar.PerHour(s, 1800))
  end)

  it("counts across a level-up", function()
    local s = XpBar.NewSession(reading({ level = 27, xp = 30000, xpMax = 31600 }), 0)
    XpBar.Gain(s, reading({ level = 28, xp = 400, xpMax = 33300 }), 3600)
    assert.are.equal(2000, XpBar.PerHour(s, 3600))
  end)

  it("ignores a bad read", function()
    local s = XpBar.NewSession(reading({ xp = 10000 }), 0)
    XpBar.Gain(s, reading({ xp = 0, xpMax = 0 }), 600)
    XpBar.Gain(s, reading({ xp = 11000 }), 3600)
    assert.are.equal(1000, XpBar.PerHour(s, 3600))
  end)
end)

describe("XpBar.Chips", function()
  local function texts(list)
    local out = {}
    for _, c in ipairs(list) do
      out[#out + 1] = c.text
    end
    return out
  end

  it("shows the bag bonus, the rate and time to level", function()
    local r = reading({ bagStacks = 3 })
    local chips = XpBar.Chips(r, 14200, ALL, Format)
    assert.are.same({ "Sleeping bag +3%", "14.2k XP/hr", "Level in 55m" }, texts(chips))
  end)

  it("says 'Turn in to level' when finished quests would do it", function()
    local r = reading({ xp = 30000, done = 2000 })
    assert.are.same({ "14.2k XP/hr", "Turn in to level" }, texts(XpBar.Chips(r, 14200, ALL, Format)))
  end)

  it("says 'Travel and turn in to level' when it takes the quests to travel to as well", function()
    local r = reading({ xp = 30000, done = 1000, travel = 2740 })
    assert.are.same({ "Travel and turn in to level" }, texts(XpBar.Chips(r, nil, ALL, Format)))
  end)

  it("shows the time to level when even every finished quest falls short", function()
    local r = reading({ xp = 20000, done = 1000, travel = 2740 })
    assert.are.same({ "14.2k XP/hr", "Level in 49m" }, texts(XpBar.Chips(r, 14200, ALL, Format)))
  end)

  it("shows only the chips that are turned on, and none without a rate", function()
    local r = reading({ bagStacks = 2 })
    assert.are.same({}, texts(XpBar.Chips(r, nil, { timeToLevel = true, rate = true }, Format)))
    assert.are.same({ "Sleeping bag +2%" }, texts(XpBar.Chips(r, 14200, { bag = true }, Format)))
  end)
end)

-- Quest rows shaped like the adapter's: what C_QuestLog.IsComplete says and
-- how many rows C_QuestLog.GetQuestObjectives has.
describe("XpBar.QuestKind", function()
  it("puts a quest with every objective finished in ready to turn in", function()
    assert.are.equal("done", XpBar.QuestKind({ complete = true, objectives = 2 }))
  end)

  it("puts a 'go and speak to' quest, which the game calls complete on accepting, in travel", function()
    assert.are.equal("travel", XpBar.QuestKind({ complete = true, objectives = 0 }))
  end)

  it("keeps unfinished and failed quests in progress, with or without objectives", function()
    assert.are.equal("open", XpBar.QuestKind({ complete = false, objectives = 3 }))
    assert.are.equal("open", XpBar.QuestKind({ complete = nil, objectives = 0 }))
  end)

  it("calls a complete quest ready when its objectives couldn't be read", function()
    assert.are.equal("done", XpBar.QuestKind({ complete = true, objectives = nil }))
  end)
end)

describe("XpBar.QuestTotals", function()
  it("adds up each pile's XP and count, skipping quests worth no XP", function()
    local totals = XpBar.QuestTotals({
      { xp = 700, complete = true, objectives = 1 },
      { xp = 685, complete = true, objectives = 0 },
      { xp = 685, complete = true, objectives = 0 },
      { xp = 1200, complete = false, objectives = 2 },
      { xp = 0, complete = true, objectives = 0 },
    })
    assert.are.same({
      done = 700,
      doneCount = 1,
      travel = 1370,
      travelCount = 2,
      open = 1200,
      openCount = 1,
    }, totals)
  end)
end)

describe("XpBar.Tooltip", function()
  it("breaks down XP, rested with its cap, quests, and what's still needed", function()
    local tip = XpBar.Tooltip(reading(), 14200, Format)
    assert.are.equal("Level 27 · 58.2%", tip.title)
    assert.are.same({
      { "Experience", "18,420 / 31,600" },
      { "Rested (cap 162%)", "9,480" },
      { "Ready to turn in (3)", "2,150" },
      { "Quests in progress (5)", "3,400" },
      { "Still needed", "13,180" },
    }, tip.lines)
    assert.are.equal("This session: 14.2k XP/hr · level in about 55m", tip.footer)
  end)

  it("lists quests to travel to apart from those ready to turn in", function()
    local tip = XpBar.Tooltip(reading({ travel = 2740, travelCount = 4 }), nil, Format)
    assert.are.same({ "Ready to turn in (3)", "2,150" }, tip.lines[3])
    assert.are.same({ "Travel to turn in (4)", "2,740" }, tip.lines[4])
  end)

  it("has no footer without a rate", function()
    assert.is_nil(XpBar.Tooltip(reading(), nil, Format).footer)
  end)
end)

describe("XpBar scale", function()
  it("keeps the scale between 50% and 200%, on a 10% step", function()
    assert.are.equal(1, XpBar.Scale(nil))
    assert.are.equal(0.5, XpBar.Scale(0.1))
    assert.are.equal(2, XpBar.Scale(9))
    assert.are.equal("130%", XpBar.ScaleLabel(1.26))
  end)

  it("steps up and down, stopping at the ends", function()
    assert.are.equal("110%", XpBar.ScaleLabel(XpBar.StepScale(1, 1)))
    assert.are.equal("90%", XpBar.ScaleLabel(XpBar.StepScale(1, -1)))
    assert.are.equal(2, XpBar.StepScale(2, 1))
  end)

  it("keeps a moved bar in the same place on screen when resized", function()
    assert.are.same({ "BOTTOM", "BOTTOM", 50, 100 }, XpBar.Rescale({ "BOTTOM", "BOTTOM", 100, 200 }, 1, 2))
    assert.is_nil(XpBar.Rescale(nil, 1, 2))
  end)
end)

describe("XpBar.Palette", function()
  local function isBlue(c)
    return c[3] > c[1] and c[3] > 0.8
  end
  local function isPurple(c)
    return c[1] > 0.5 and c[3] > 0.5 and c[2] < 0.2
  end

  it("uses Emberkeep's colors unless Classic colors are on", function()
    assert.are.same(XpBar.Palette(false, reading()), XpBar.Palette(false, reading({ rested = 0 })))
    assert.are_not.same(XpBar.Palette(true, reading()), XpBar.Palette(false, reading()))
  end)

  it("fills with Dusk's purple when that scheme is on, with a rested stretch that isn't purple", function()
    local dusk = XpBar.Palette(false, reading(), "dusk")
    assert.are_not.same(XpBar.Palette(false, reading(), "frost"), dusk)
    assert.are.same(XpBar.Palette(false, reading()), XpBar.Palette(false, reading(), "frost"))
    assert.is_true(dusk.xpTop[1] > 0.6 and dusk.xpTop[3] > 0.85 and dusk.xpTop[2] < dusk.xpTop[1])
    assert.is_true(dusk.rested[3] > dusk.rested[1] + 0.3, "rested reads blue next to the purple fill")
    assert.are.equal(
      XpBar.Palette(false, reading(), "dusk"),
      dusk,
      "one table, so the UI repaints only on change"
    )
  end)

  it("keeps the game's classic colors over any scheme", function()
    assert.are.same(XpBar.Palette(true, reading()), XpBar.Palette(true, reading(), "dusk"))
  end)

  it("fills blue while rested and purple when not, like the game's bar", function()
    assert.is_true(isBlue(XpBar.Palette(true, reading()).xpBottom))
    assert.is_true(isPurple(XpBar.Palette(true, reading({ rested = 0 })).xpBottom))
    local unread = reading()
    unread.rested = nil
    assert.is_true(isPurple(XpBar.Palette(true, unread).xpBottom))
  end)
end)
