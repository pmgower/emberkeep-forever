local XpBuffs = dofile("Emberkeep/Core/XpBuffs.lua")

local WELL_FED = { name = "Well Fed", spellId = 19705, duration = 900 }
local BAG = { name = "Well-Rested", spellId = 429959, count = 3, duration = 7200 }

local function reading(over)
  local r = {
    level = 20,
    maxLevel = 60,
    auras = {},
    foods = { { id = 724, count = 4, minLevel = 5 } },
    bagCount = 1,
    inBag = false,
  }
  for k, v in pairs(over or {}) do
    r[k] = v
  end
  return r
end

local function keys(list)
  local out = {}
  for _, b in ipairs(list) do
    out[#out + 1] = b.key
  end
  return out
end

describe("XpBuffs.Reminders", function()
  it("asks for food and the bag when neither buff is on", function()
    local list = XpBuffs.Reminders(reading())
    assert.are.same({ "food", "bag" }, keys(list))
    assert.are.same({ key = "food", item = 724, count = 4 }, list[1])
    assert.are.same({ key = "bag", item = 211527, stacks = 0 }, list[2])
  end)

  it("drops each one once its buff is on", function()
    local list = XpBuffs.Reminders(reading({ auras = { WELL_FED, BAG } }))
    assert.are.same({}, list)
  end)

  it("counts the XP Boost alone as fed", function()
    local boost = { name = "Well Fed XP Boost", spellId = 1243969, duration = 900 }
    assert.are.same({ "bag" }, keys(XpBuffs.Reminders(reading({ auras = { boost } }))))
  end)

  it("keeps asking for the bag below 3 stacks", function()
    local two = { name = "Well-Rested", spellId = 429959, count = 2, duration = 7200 }
    local list = XpBuffs.Reminders(reading({ auras = { WELL_FED, two } }))
    assert.are.same({ { key = "bag", item = 211527, stacks = 2 } }, list)
  end)

  it("leaves the bag alone while lying in it, or when it isn't carried", function()
    assert.are.same({ "food" }, keys(XpBuffs.Reminders(reading({ inBag = true }))))
    assert.are.same({ "food" }, keys(XpBuffs.Reminders(reading({ bagCount = 0 }))))
  end)

  it("still says food is missing when there's none to eat", function()
    local list = XpBuffs.Reminders(reading({ foods = {} }))
    assert.are.same({ key = "food", empty = true }, list[1])
  end)

  it("asks for nothing at max level or while dead", function()
    assert.are.same({}, XpBuffs.Reminders(reading({ level = 60 })))
    assert.are.same({}, XpBuffs.Reminders(reading({ dead = true })))
  end)

  it("returns nil when the buffs couldn't be read, so what's shown stays", function()
    local r = reading()
    r.auras = nil
    assert.is_nil(XpBuffs.Reminders(r))
  end)

  it("leaves out a reminder the player turned off", function()
    assert.are.same({ "bag" }, keys(XpBuffs.Reminders(reading({ show = { food = false } }))))
    assert.are.same({ "food" }, keys(XpBuffs.Reminders(reading({ show = { bag = false } }))))
  end)

  it("doesn't take the Legacy Well Rested perk, which has no timer, for the bag buff", function()
    local perk = { name = "Well Rested", spellId = 1225478, duration = 0 }
    local list = XpBuffs.Reminders(reading({ auras = { WELL_FED, perk } }))
    assert.are.same({ { key = "bag", item = 211527, stacks = 0 } }, list)
  end)
end)

describe("XpBuffs.PickFood", function()
  it("picks the highest-level food the character can eat", function()
    local foods = {
      { id = 1, count = 9, minLevel = 5 },
      { id = 2, count = 1, minLevel = 15 },
      { id = 3, count = 5, minLevel = 35 },
    }
    assert.are.equal(2, XpBuffs.PickFood(foods, 20).id)
  end)

  it("then the bigger stack, then the lower item ID", function()
    local foods = {
      { id = 9, count = 2, minLevel = 5 },
      { id = 8, count = 4, minLevel = 5 },
      { id = 7, count = 4, minLevel = 5 },
    }
    assert.are.equal(7, XpBuffs.PickFood(foods, 20).id)
  end)

  it("has nothing when no food fits", function()
    assert.is_nil(XpBuffs.PickFood({ { id = 1, count = 1, minLevel = 40 } }, 20))
    assert.is_nil(XpBuffs.PickFood({}, 20))
  end)
end)

describe("XpBuffs.MentionsWellFed", function()
  it("finds food whose tooltip mentions experience or XP, in any case", function()
    assert.is_true(XpBuffs.MentionsWellFed({ "Longjaw Mud Snapper", "Use: ... gain 5% Experience ..." }))
    assert.is_true(XpBuffs.MentionsWellFed({ "Snack", "Use: ... and +5% XP from kills." }))
    assert.is_false(XpBuffs.MentionsWellFed(nil))
  end)

  it("skips Well Fed food that gives only stats", function()
    local lines = {
      "Pine Nut Butter",
      "Use: Restores 72 health over 18 sec. Must remain seated while eating. If you spend at least 10 "
        .. "seconds eating you will become well fed and gain 2 Stamina and Spirit for 15 min.",
    }
    assert.is_false(XpBuffs.MentionsWellFed(lines))
    assert.is_false(XpBuffs.MentionsWellFed({ "Tough Hunk of Bread", "Use: Restores 61.2 health." }))
  end)
end)

describe("XpBuffs.UseTextLoaded", function()
  it("knows a tooltip whose Use: text has loaded", function()
    local wolf = {
      "Spiced Wolf Meat",
      "Use: Restores 72 health over 18 sec. Must remain seated while eating. If you spend at least 10 sec"
        .. " eating, you will become well fed and gain 1 Agility for 15 min. Additionally, experience gained"
        .. " from kills is increased by 5%. (1 Sec Cooldown)",
    }
    assert.is_true(XpBuffs.UseTextLoaded(wolf))
    assert.is_true(XpBuffs.MentionsWellFed(wolf))
  end)

  it("says not yet while only the name and item lines are there", function()
    assert.is_false(XpBuffs.UseTextLoaded({ "Spiced Wolf Meat", "Requires Level 10", "Sell Price:" }))
    assert.is_false(XpBuffs.UseTextLoaded({ "Spiced Wolf Meat", "Use: " }))
    assert.is_false(XpBuffs.UseTextLoaded(nil))
  end)
end)

describe("XpBuffs.BagStacks", function()
  it("reads the count, or the value when that says more", function()
    assert.are.equal(3, XpBuffs.BagStacks(3, nil))
    assert.are.equal(2, XpBuffs.BagStacks(1, 2))
    assert.are.equal(1, XpBuffs.BagStacks(0, nil))
  end)
end)

describe("XpBuffs.Action and Badge", function()
  it("uses the item", function()
    assert.are.same({ type = "item", item = "item:211527" }, XpBuffs.Action(211527))
  end)

  it("shows the food count or the bag's stacks", function()
    assert.are.equal("4", XpBuffs.Badge({ key = "food", item = 724, count = 4 }))
    assert.are.equal("", XpBuffs.Badge({ key = "food", empty = true }))
    assert.are.equal("1/3", XpBuffs.Badge({ key = "bag", stacks = 1 }))
  end)
end)
