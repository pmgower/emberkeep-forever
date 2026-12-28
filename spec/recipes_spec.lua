local Professions = dofile("Emberkeep/Core/Professions.lua")
local Recipes = dofile("Emberkeep/Core/Recipes.lua")

local function recipe(id, name, category, order, difficulty)
  local r = { id = id, name = name, icon = 100 + id, category = category, order = order }
  r.difficulty = difficulty
  return r
end

local function reading(list)
  return { line = 171, name = "Alchemy", recipes = list }
end

local function alchemist()
  local c = { name = "Aldric" }
  Recipes.Observe(
    c,
    reading({
      recipe(1, "Minor Healing Potion", "Potions", 2, 3),
      recipe(2, "Elixir of Lion's Strength", "Elixirs", 1, 2),
      recipe(3, "Lesser Healing Potion", "Potions", 2, 1),
    }),
    500,
    Professions
  )
  return c
end

local function names(view)
  local out = {}
  for _, cat in ipairs(view.categories) do
    out[#out + 1] = cat.name .. ":"
    for _, r in ipairs(cat.recipes) do
      out[#out + 1] = r.name
    end
  end
  return out
end

describe("Recipes.Observe", function()
  it("saves the learned recipes under the profession's column key, with the time", function()
    local c = alchemist()
    assert.are.equal(500, c.recipes.Alchemy.at)
    assert.are.same(
      { name = "Elixir of Lion's Strength", icon = 102, category = "Elixirs", order = 1, difficulty = 2 },
      c.recipes.Alchemy.list[2]
    )
  end)

  it("keys a profession by skill line, whatever the window calls it", function()
    local c = {}
    Recipes.Observe(c, { line = 197, name = "Costura", recipes = { recipe(9, "Linen Bag") } }, 1, Professions)
    assert.truthy(c.recipes.Tailoring)
  end)

  it("never lets an empty reading wipe what was saved", function()
    local c = alchemist()
    assert.is_false(Recipes.Observe(c, reading({}), 600, Professions))
    assert.is_false(Recipes.Observe(c, nil, 600, Professions))
    assert.are.equal(500, c.recipes.Alchemy.at)
  end)

  it("says whether anything changed", function()
    local c = alchemist()
    local same = {
      recipe(1, "Minor Healing Potion", "Potions", 2, 3),
      recipe(2, "Elixir of Lion's Strength", "Elixirs", 1, 2),
      recipe(3, "Lesser Healing Potion", "Potions", 2, 1),
    }
    assert.is_false(Recipes.Observe(c, reading(same), 600, Professions))
    same[3].difficulty = 2 -- turned green after a skill-up
    assert.is_true(Recipes.Observe(c, reading(same), 700, Professions))
    table.remove(same)
    assert.is_true(Recipes.Observe(c, reading(same), 800, Professions))
  end)
end)

describe("Recipes.Learn", function()
  it("adds a new recipe to a profession that was read", function()
    local c = alchemist()
    assert.is_true(
      Recipes.Learn(c, reading({ recipe(4, "Swiftness Potion", "Potions", 2, 0) }), 900, Professions)
    )
    assert.are.equal("Swiftness Potion", c.recipes.Alchemy.list[4].name)
  end)

  it("ignores one for a profession never read, which would look like its whole list", function()
    local c = {}
    assert.is_false(Recipes.Learn(c, reading({ recipe(4, "Swiftness Potion") }), 900, Professions))
    assert.is_nil(c.recipes)
  end)
end)

describe("Recipes.View", function()
  it("lists categories in the game's order and recipes by name", function()
    local view = Recipes.View(alchemist(), "Alchemy")
    assert.are.equal("list", view.state)
    assert.are.equal(3, view.total)
    assert.are.same({
      "Elixirs:",
      "Elixir of Lion's Strength",
      "Potions:",
      "Lesser Healing Potion",
      "Minor Healing Potion",
    }, names(view))
  end)

  it("narrows to names with the search in them, in any case", function()
    local view = Recipes.View(alchemist(), "Alchemy", "HEALING")
    assert.are.same({ "Potions:", "Lesser Healing Potion", "Minor Healing Potion" }, names(view))
    assert.are.equal(2, view.shown)
    assert.are.equal(3, view.total)
  end)

  it("puts recipes without a category last, under Other", function()
    local c = {}
    Recipes.Observe(c, reading({ recipe(1, "Odd Brew"), recipe(2, "Elixir", "Elixirs", 5) }), 1, Professions)
    assert.are.same({ "Elixirs:", "Elixir", "Other:", "Odd Brew" }, names(Recipes.View(c, "Alchemy")))
  end)

  it("tells a profession never opened from one without recipes", function()
    assert.are.equal("unread", Recipes.View({}, "Alchemy").state)
    assert.are.equal("none", Recipes.View({}, "Herbalism").state)
  end)
end)

describe("who can make an item", function()
  local function with(list)
    local c = {}
    Recipes.Observe(c, reading(list), 1, Professions)
    return c
  end
  local function made(id, name, item)
    local r = recipe(id, name, "Potions", 1, 1)
    r.item = item
    return r
  end

  local characters = {
    ["Bramble-x"] = with({ made(1, "Minor Healing Potion", 118), made(2, "Elixir of Minor Defense", 5997) }),
    ["Aldric-x"] = with({ made(1, "Minor Healing Potion", 118) }),
    ["Cora-x"] = { name = "Cora" }, -- never opened a profession
  }

  it("indexes each made item by who can make it, by key", function()
    local makers = Recipes.Makers(characters)
    assert.are.same({
      { key = "Aldric-x", profession = "Alchemy" },
      { key = "Bramble-x", profession = "Alchemy" },
    }, makers[118])
    assert.are.same({ { key = "Bramble-x", profession = "Alchemy" } }, makers[5997])
    assert.is_nil(makers[999])
  end)

  it("skips recipes saved before the made item was", function()
    local c = with({ made(1, "Minor Healing Potion", nil) })
    assert.is_nil(next(Recipes.Makers({ ["Old-x"] = c })))
  end)

  it("saves the made item again when a recipe saved without one is read", function()
    local c = with({ made(1, "Minor Healing Potion", nil) })
    assert.is_true(Recipes.Observe(c, reading({ made(1, "Minor Healing Potion", 118) }), 2, Professions))
    assert.are.equal(118, c.recipes.Alchemy.list[1].item)
  end)

  it("lists each recipe once with everyone who knows it, by name", function()
    local all = Recipes.All(characters, function()
      return true
    end)
    assert.are.equal(2, #all)
    assert.are.equal("Elixir of Minor Defense", all[1].name)
    assert.are.equal("Minor Healing Potion", all[2].name)
    assert.are.equal("Alchemy", all[2].profession)
    assert.are.equal(118, all[2].item)
    assert.are.same({ "Aldric-x", "Bramble-x" }, { all[2].makers[1].key, all[2].makers[2].key })
  end)

  it("keeps only the recipes asked for, by lower-case name and profession", function()
    local seen
    local all = Recipes.All(characters, function(r)
      seen = r
      return r.name:find("healing", 1, true) ~= nil
    end)
    assert.are.equal(1, #all)
    assert.are.equal("alchemy", seen.profession)
  end)
end)

describe("Recipes and what a character carries", function()
  local function item(id, count)
    return { link = "|Hitem:" .. id .. "::::|h[Item]|h", count = count }
  end
  local function arcanite()
    local r = recipe(17187, "Transmute: Arcanite", "Transmutes", 1)
    r.reagents = { { item = 12359, count = 1 }, { item = 12363, count = 2 } }
    return r
  end

  it("saves a recipe's reagents, and says so when only they changed", function()
    local c = {}
    Recipes.Observe(c, reading({ recipe(17187, "Transmute: Arcanite", "Transmutes", 1) }), 1, Professions)
    assert.is_true(Recipes.Observe(c, reading({ arcanite() }), 2, Professions))
    assert.are.same({ item = 12363, count = 2 }, c.recipes.Alchemy.list[17187].reagents[2])
    assert.is_false(Recipes.Observe(c, reading({ arcanite() }), 3, Professions))
  end)

  it("counts what can be made from the bags, and with the bank, by the scarcest reagent", function()
    local c = {
      bags = { items = { item(12359, 5), item(12359, 4), item(12363, 3) } },
      bank = { items = { item(12363, 4) } },
    }
    local fromBags, withBank = Recipes.Craftable(arcanite(), Recipes.Have(c))
    assert.are.equal(1, fromBags)
    assert.are.equal(3, withBank)
    assert.is_nil((Recipes.Craftable({}, Recipes.Have(c))), "unknown until its reagents are saved")
    Recipes.Observe(c, reading({ arcanite() }), 1, Professions)
    local shown = Recipes.View(c, "Alchemy").categories[1].recipes[1]
    assert.are.equal(1, shown.fromBags)
    assert.are.equal(3, shown.withBank)
  end)

  it("reads a character whose bags were never saved as having nothing", function()
    local fromBags, withBank = Recipes.Craftable(arcanite(), Recipes.Have({}))
    assert.are.same({ 0, 0 }, { fromBags, withBank })
  end)
end)

describe("Recipes across characters", function()
  it("lists a character's professions that have recipes", function()
    local c = {
      professions = {
        skills = {
          Alchemy = { name = "Alchemy", skill = 50, max = 75 },
          Herbalism = { name = "Herbalism", skill = 60, max = 75 },
        },
      },
    }
    assert.are.same(
      { { key = "Alchemy", skill = c.professions.skills.Alchemy } },
      Recipes.ProfessionsOf(c, Professions)
    )
    assert.are.same({}, Recipes.ProfessionsOf({}, Professions), "professions never read")
  end)

  it("names who else knows a recipe, in the order given", function()
    local store = { a = alchemist(), b = {}, c = alchemist(), d = alchemist() }
    store.c.recipes.Alchemy.list[1] = nil
    assert.are.same({ "d", "a" }, Recipes.AlsoKnownBy(store, { "d", "c", "b", "a" }, 1, "Alchemy"))
    assert.are.same({ "d" }, Recipes.AlsoKnownBy(store, { "d", "c", "b", "a" }, 1, "Alchemy", "a"))
  end)
end)
