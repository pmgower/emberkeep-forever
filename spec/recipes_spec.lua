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
