local WeaponBuffs = dofile("Emberkeep/Core/WeaponBuffs.lua")

local SWORD, MACE, STAFF, DAGGER, BOW = 7, 4, 10, 15, 2

local ITEMS = {
  { id = 2862, name = "Rough Sharpening Stone", count = 5, minLevel = 1 },
  { id = 2871, name = "Heavy Sharpening Stone", count = 2, minLevel = 15 },
  { id = 3239, name = "Rough Weightstone", count = 3, minLevel = 1 },
  { id = 20744, name = "Minor Wizard Oil", count = 1, minLevel = 5 },
  { id = 20745, name = "Minor Mana Oil", count = 1, minLevel = 20 },
  { id = 6947, name = "Instant Poison", count = 10, minLevel = 20 },
  { id = 2892, name = "Deadly Poison", count = 10, minLevel = 30 },
  { id = 117, name = "Tough Jerky", count = 4, minLevel = 1 },
}

local function reading(over)
  local r = {
    class = "WARRIOR",
    level = 30,
    weapons = { main = { subclass = SWORD } },
    enchants = { main = { has = false } },
    items = ITEMS,
    imbues = {},
    picks = {},
  }
  for k, v in pairs(over or {}) do
    r[k] = v
  end
  return r
end

local function ids(list)
  local out = {}
  for _, c in ipairs(list) do
    out[#out + 1] = c.item or c.spell
  end
  return out
end

describe("WeaponBuffs.Kind", function()
  it("reads the kind from the item's name", function()
    assert.are.equal("sharpen", WeaponBuffs.Kind("Elemental Sharpening Stone"))
    assert.are.equal("weight", WeaponBuffs.Kind("Dense Weightstone"))
    assert.are.equal("wizardOil", WeaponBuffs.Kind("Blessed Wizard Oil"))
    assert.are.equal("manaOil", WeaponBuffs.Kind("Brilliant Mana Oil"))
    assert.are.equal("instant", WeaponBuffs.Kind("Instant Poison VI"))
    assert.are.equal("mindNumbing", WeaponBuffs.Kind("Mind-numbing Poison II"))
    assert.is_nil(WeaponBuffs.Kind("Tough Jerky"))
    assert.is_nil(WeaponBuffs.Kind(nil))
  end)
end)

describe("WeaponBuffs.Candidates", function()
  it("gives a warrior's sword sharpening stones first, best level first, then oils", function()
    assert.are.same({ 2871, 2862, 20745, 20744 }, ids(WeaponBuffs.Candidates(reading(), "main")))
  end)

  it("gives a mace weightstones, not sharpening stones", function()
    local r = reading({ weapons = { main = { subclass = MACE } } })
    assert.are.same({ 3239, 20745, 20744 }, ids(WeaponBuffs.Candidates(r, "main")))
  end)

  it("leaves out items above the character's level", function()
    local r = reading({ level = 10 })
    assert.are.same({ 2862, 20744 }, ids(WeaponBuffs.Candidates(r, "main")))
  end)

  it("gives a mage's staff wizard oil first", function()
    local r = reading({ class = "MAGE", weapons = { main = { subclass = STAFF } } })
    assert.are.same({ 20744, 20745, 3239 }, ids(WeaponBuffs.Candidates(r, "main")))
  end)

  it("gives a priest mana oil first", function()
    local r = reading({ class = "PRIEST", weapons = { main = { subclass = STAFF } } })
    assert.are.same({ 20745, 20744, 3239 }, ids(WeaponBuffs.Candidates(r, "main")))
  end)

  it("gives a rogue Instant on the main hand and Deadly on the off hand", function()
    local r = reading({
      class = "ROGUE",
      weapons = { main = { subclass = SWORD }, off = { subclass = DAGGER } },
    })
    assert.are.same(6947, WeaponBuffs.Candidates(r, "main")[1].item)
    assert.are.same(2892, WeaponBuffs.Candidates(r, "off")[1].item)
  end)

  it("never offers poison to anyone but a rogue", function()
    for _, c in ipairs(WeaponBuffs.Candidates(reading(), "main")) do
      assert.is_not.equal(6947, c.item)
    end
  end)

  it("puts a shaman's imbues first, Windfury on the main hand and Flametongue on the off hand", function()
    local r = reading({
      class = "SHAMAN",
      weapons = { main = { subclass = MACE }, off = { subclass = MACE } },
      imbues = { "Rockbiter Weapon", "Flametongue Weapon", "Windfury Weapon" },
    })
    local main = ids(WeaponBuffs.Candidates(r, "main"))
    assert.are.same(
      { "Windfury Weapon", "Flametongue Weapon", "Rockbiter Weapon" },
      { main[1], main[2], main[3] }
    )
    assert.are.equal("Flametongue Weapon", WeaponBuffs.Candidates(r, "off")[1].spell)
  end)

  it("has nothing for a ranged weapon or an empty hand", function()
    assert.are.same({}, WeaponBuffs.Candidates(reading({ weapons = { main = { subclass = BOW } } }), "main"))
    assert.are.same({}, WeaponBuffs.Candidates(reading(), "off"))
  end)
end)

describe("WeaponBuffs.Reminders", function()
  it("asks for the best stone when the main hand has no buff", function()
    local list = WeaponBuffs.Reminders(reading())
    assert.are.equal(1, #list)
    local b = list[1]
    assert.are.same(
      { "weapon-main", "main", 16, "Main hand", 2871, 2 },
      { b.key, b.hand, b.slot, b.label, b.item, b.count }
    )
  end)

  it("says nothing while a buff has 2 minutes or more left, and asks once it has less", function()
    assert.are.same(
      {},
      WeaponBuffs.Reminders(reading({ enchants = { main = { has = true, msLeft = 120000 } } }))
    )
    local list = WeaponBuffs.Reminders(reading({ enchants = { main = { has = true, msLeft = 119000 } } }))
    assert.are.equal(119000, list[1].msLeft)
  end)

  it("asks for each hand of a dual wielder on its own", function()
    local r = reading({
      weapons = { main = { subclass = SWORD }, off = { subclass = MACE } },
      enchants = { main = { has = false }, off = { has = false } },
    })
    local list = WeaponBuffs.Reminders(r)
    assert.are.same({ "weapon-main", "weapon-off" }, { list[1].key, list[2].key })
    assert.are.same({ 2871, 3239 }, { list[1].item, list[2].item })
    assert.are.equal(17, list[2].slot)
  end)

  it("names a two-hander's hand Two-hand", function()
    local r = reading({ weapons = { main = { subclass = 8, twoHand = true } } })
    assert.are.equal("Two-hand", WeaponBuffs.Reminders(r)[1].label)
  end)

  it("uses each hand's own pick while it's to hand", function()
    local r = reading({
      weapons = { main = { subclass = SWORD }, off = { subclass = SWORD } },
      enchants = { main = { has = false }, off = { has = false } },
      picks = { main = 20744, off = 2862 },
    })
    local list = WeaponBuffs.Reminders(r)
    assert.are.same({ 20744, true }, { list[1].item, list[1].picked })
    assert.are.same({ 2862, true }, { list[2].item, list[2].picked })
  end)

  it("falls back to the next best when the pick has run out", function()
    local list = WeaponBuffs.Reminders(reading({ picks = { main = 99999 } }))
    assert.are.same({ 2871, true }, { list[1].item, list[1].pickOut })
    assert.is_nil(list[1].picked)
  end)

  it("takes a spell name as a pick", function()
    local r = reading({
      class = "SHAMAN",
      imbues = { "Rockbiter Weapon", "Windfury Weapon" },
      picks = { main = "Rockbiter Weapon" },
    })
    assert.are.equal("Rockbiter Weapon", WeaponBuffs.Reminders(r)[1].spell)
  end)

  it("shows nothing when there's nothing to put on the weapon", function()
    assert.are.same({}, WeaponBuffs.Reminders(reading({ items = {} })))
  end)

  it("shows nothing while dead, and nil when the enchants can't be read", function()
    assert.are.same({}, WeaponBuffs.Reminders(reading({ dead = true })))
    local r = reading()
    r.enchants = nil
    assert.is_nil(WeaponBuffs.Reminders(r))
  end)
end)

describe("WeaponBuffs.Action", function()
  it("uses an item, then the hand's slot", function()
    assert.are.same(
      { type = "macro", macrotext = "/use item:2871\n/use 17" },
      WeaponBuffs.Action({ hand = "off", slot = 17, item = 2871 })
    )
  end)

  it("casts a main-hand imbue, and casts then picks slot 17 for the off hand", function()
    assert.are.same(
      { type = "spell", spell = "Windfury Weapon" },
      WeaponBuffs.Action({ hand = "main", slot = 16, spell = "Windfury Weapon" })
    )
    assert.are.same(
      { type = "macro", macrotext = "/cast Flametongue Weapon\n/use 17" },
      WeaponBuffs.Action({ hand = "off", slot = 17, spell = "Flametongue Weapon" })
    )
  end)
end)

describe("WeaponBuffs.TimeLeft", function()
  it("says minutes, or under a minute", function()
    assert.are.equal("1 min", WeaponBuffs.TimeLeft(119000))
    assert.are.equal("under a minute", WeaponBuffs.TimeLeft(30000))
  end)
end)
