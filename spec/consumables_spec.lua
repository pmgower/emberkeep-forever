local Consumables = dofile("Emberkeep/Core/Consumables.lua")

describe("Consumables.Classify", function()
  local function kind(lines)
    local c = Consumables.Classify(lines)
    return c and c.kind, c and c.value
  end

  it("knows food and drink by what they restore over time", function()
    assert.are.same(
      { "food", 243 },
      { kind({ "Tough Jerky", "Use: Restores 243 health over 21 sec.  Must remain seated while eating." }) }
    )
    assert.are.same({ "drink", 1344 }, {
      kind({
        "Morning Glory Dew",
        "Use: Restores 1,344 mana over 27 sec. Drink up.",
      }),
    })
    assert.are.same(
      { "both", 3000 },
      { kind({ "Conjured Bread", "Use: Restores 1000 health and 2000 mana over 30 sec." }) }
    )
  end)

  it("marks well-fed food", function()
    local c = Consumables.Classify({
      "Roast Raptor",
      "Use: Restores 1392 health over 27 sec.",
      "If you spend at least 10 seconds eating you will become well fed.",
    })
    assert.is_true(c.wellFed)
  end)

  it("marks a mage's conjured food and water", function()
    local water = Consumables.Classify({
      "Conjured Fresh Water",
      "Conjured Item",
      "Use: Restores 436 mana over 18 sec.  Must remain seated while drinking.",
    })
    assert.are.same({ "drink", 436, true }, { water.kind, water.value, water.conjured })
    -- Before the "Conjured Item" line loads, the name still tells.
    local bread = Consumables.Classify({ "Conjured Rye", "Use: Restores 552 health over 24 sec." })
    assert.is_true(bread.conjured)
    local bought = Consumables.Classify({
      "Ice Cold Milk",
      "Use: Restores 436 mana over 18 sec.  Must remain seated while drinking.",
    })
    assert.is_nil(bought.conjured)
  end)

  it("knows potions and mana potions", function()
    assert.are.same({ "potion", 585 }, { kind({ "Healing Potion", "Use: Restores 455 to 585 health." }) })
    assert.are.same({ "manapotion", 900 }, { kind({ "Mana Potion", "Use: Restores 700 to 900 mana." }) })
  end)

  it("knows healthstones, which restore life rather than health", function()
    local use = "Use: Instantly restores 750 life. (2 Min Cooldown)"
    assert.are.same({ "healthstone", 750 }, { kind({ "Healthstone", "Unique", "Requires Level 24", use }) })
    assert.are.same(
      { "healthstone", 1440 },
      { kind({ "Major Healthstone", "Use: Instantly restores 1,440 life." }) }
    )
    assert.are.same(
      { "healthstone", 500 },
      { kind({ "Greater Healthstone", "Use: Instantly restores 500 health." }) }
    )
  end)

  it("doesn't take the life a rune costs for healing", function()
    assert.are.same(
      { "manapotion", 1500 },
      { kind({ "Demonic Rune", "Use: Restores 900 to 1500 mana at the cost of 600 to 1000 life." }) }
    )
  end)

  it("knows bandages and the First Aid they need", function()
    local c =
      Consumables.Classify({ "Wool Bandage", "Requires First Aid (50)", "Use: Heals 161 damage over 8 sec." })
    assert.are.same({ kind = "bandage", value = 161, skill = 50 }, c)
  end)

  it("ignores anything else", function()
    assert.is_nil(Consumables.Classify({ "Linen Cloth" }))
    assert.is_nil(Consumables.Classify({ "Hearthstone", "Use: Returns you to Goldshire." }))
  end)
end)

local function item(id, kind, value, over)
  local it = { id = id, kind = kind, value = value, count = 5, minLevel = 1 }
  for k, v in pairs(over or {}) do
    it[k] = v
  end
  return it
end

describe("Consumables.Pick", function()
  local FOOD = { food = true, both = true }

  it("takes the biggest heal the character can use", function()
    local items = { item(1, "food", 61), item(2, "food", 243), item(3, "food", 552, { minLevel = 35 }) }
    assert.are.equal(2, Consumables.Pick(items, FOOD, 20).id)
  end)

  it("leaves well-fed food for the buff button", function()
    local items = { item(1, "food", 243), item(2, "food", 874, { wellFed = true }) }
    assert.are.equal(1, Consumables.Pick(items, FOOD, 40).id)
    assert.are.equal(2, Consumables.Pick({ items[2] }, FOOD, 40).id)
  end)

  it("eats and drinks conjured food and water before bought, even if smaller", function()
    local DRINK = { drink = true, both = true }
    local items = {
      item(1, "drink", 1344),
      item(2, "drink", 835, { conjured = true }),
      item(3, "drink", 436, { conjured = true }),
    }
    assert.are.equal(2, Consumables.Pick(items, DRINK, 40).id)
    local food = {
      item(4, "food", 874, { wellFed = true }),
      item(5, "food", 552),
      item(6, "food", 243, { conjured = true }),
    }
    assert.are.equal(6, Consumables.Pick(food, FOOD, 40).id)
  end)

  it("uses up the smaller stack first", function()
    local items = { item(1, "food", 243, { count = 20 }), item(2, "food", 243, { count = 2 }) }
    assert.are.equal(2, Consumables.Pick(items, FOOD, 20).id)
  end)

  it("skips bandages above the First Aid skill, unless the skill isn't known", function()
    local items = { item(1, "bandage", 66, { skill = 1 }), item(2, "bandage", 301, { skill = 100 }) }
    assert.are.equal(1, Consumables.Pick(items, { bandage = true }, 30, 80).id)
    assert.are.equal(2, Consumables.Pick(items, { bandage = true }, 30, nil).id)
  end)
end)

describe("Consumables.Bodies", function()
  local items = {
    item(10, "food", 243),
    item(11, "drink", 436),
    item(12, "manapotion", 900),
    item(13, "potion", 585),
    item(14, "healthstone", 500),
    item(15, "bandage", 161, { skill = 50 }),
  }

  it("drinks and eats out of combat, and drinks a mana potion in it", function()
    local b = Consumables.Bodies(Consumables.Choose(items, 30, 100, true, true))
    assert.are.equal(
      "#showtooltip\n/use [combat] item:12\n/use [nocombat] item:11\n/use [nocombat] item:10",
      b.drink
    )
  end)

  it("puts conjured water and bread in the macros ahead of bought", function()
    local mixed = {
      item(30, "food", 552),
      item(31, "food", 243, { conjured = true }),
      item(32, "drink", 1344),
      item(33, "drink", 835, { conjured = true }),
    }
    local b = Consumables.Bodies(Consumables.Choose(mixed, 40, 100, true, true))
    assert.are.equal("#showtooltip\n/use [nocombat] item:33\n/use [nocombat] item:31", b.drink)
    assert.are.equal("#showtooltip\n/use [nocombat] item:31", b.health)
  end)

  it("only eats for a class without mana", function()
    local b = Consumables.Bodies(Consumables.Choose(items, 30, 100, false, true))
    assert.are.equal("#showtooltip\n/use [nocombat] item:10", b.drink)
  end)

  it("uses one item that's food and drink at once", function()
    local both = { item(20, "both", 3000) }
    local b = Consumables.Bodies(Consumables.Choose(both, 30, 100, true, true))
    assert.are.equal("#showtooltip\n/use [nocombat] item:20", b.drink)
  end)

  it("heals with the healthstone first, then a potion, and eats out of combat", function()
    local b = Consumables.Bodies(Consumables.Choose(items, 30, 100, true, true))
    assert.are.equal(
      "#showtooltip\n/castsequence [combat] reset=combat item:14, item:13\n/use [nocombat] item:10",
      b.health
    )
  end)

  it("lets a potion go first only when it's ready before the healthstone", function()
    assert.is_true(Consumables.StoneReady(0, 0))
    assert.is_true(Consumables.StoneReady(1.5, 0)) -- the global cooldown
    assert.is_false(Consumables.StoneReady(90, 0))
    assert.is_true(Consumables.StoneReady(90, 90)) -- both waiting: the free one
    assert.is_true(Consumables.StoneReady(90, nil))
  end)

  it("knows a healthstone by name", function()
    assert.is_true(Consumables.IsHealthstone("Minor Healthstone"))
    assert.is_false(Consumables.IsHealthstone("Hearthstone"))
    assert.is_false(Consumables.IsHealthstone(nil))
  end)

  it("puts a healthstone on cooldown after the potion", function()
    local b = Consumables.Bodies(Consumables.Choose(items, 30, 100, true, false))
    assert.are.equal(
      "#showtooltip\n/castsequence [combat] reset=combat/120 item:13, item:14\n/use [nocombat] item:10",
      b.health
    )
  end)

  it("lists the stone a warlock could conjure mid-fight after the potion", function()
    local potion = item(13, "potion", 585)
    local b = Consumables.Bodies(Consumables.Choose({ potion }, 30, 100, true, true, { id = 14 }))
    assert.are.equal("#showtooltip\n/castsequence [combat] reset=combat/120 item:13, item:14", b.health)
    b = Consumables.Bodies(Consumables.Choose({}, 30, 100, true, true, { id = 14 }))
    assert.are.equal("#showtooltip\n/use [combat] item:14", b.health)
    b = Consumables.Bodies(Consumables.Choose({ potion }, 30, 100, true, true, nil))
    assert.are.equal("#showtooltip\n/use [combat] item:13", b.health)
  end)

  it("puts a carried stone first whatever could be conjured", function()
    local b = Consumables.Bodies(Consumables.Choose(items, 30, 100, true, true, { id = 14 }))
    assert.is_truthy(b.health:find("reset=combat item:14, item:13", 1, true))
  end)

  it("bandages without cutting off a bandage already going", function()
    local b = Consumables.Bodies(Consumables.Choose(items, 30, 100, true, true))
    assert.are.equal("#showtooltip\n/use [nochanneling] item:15", b.bandage)
  end)

  it("is only #showtooltip with nothing to use", function()
    local b = Consumables.Bodies(Consumables.Choose({}, 30, 100, true, true))
    assert.are.same({ drink = "#showtooltip", health = "#showtooltip", bandage = "#showtooltip" }, b)
  end)
end)
