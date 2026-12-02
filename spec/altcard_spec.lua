local AltCard = dofile("Emberkeep/Core/AltCard.lua")
local Rest = dofile("Emberkeep/Core/Rest.lua")
local Format = dofile("Emberkeep/Core/Format.lua")
local Professions = dofile("Emberkeep/Core/Professions.lua")

local LEVEL = 10000
local deps = { Rest = Rest, Format = Format, Professions = Professions, maxLevel = 60 }

local function alt(fields)
  local c = {
    level = 18,
    lastSeen = 1000,
    zone = "Tirisfal Glades",
    subzone = "Gallows' End Tavern",
    rest = { rested = 5000, xp = 6200, xpMax = LEVEL, resting = true, at = 1000 },
  }
  for k, v in pairs(fields or {}) do
    c[k] = v
  end
  return c
end

describe("AltCard.Build", function()
  it("shows how far into the level and how rested a levelling alt is", function()
    local card = AltCard.Build(alt(), 1000, deps)
    assert.are.equal(0.62, card.levelFraction)
    assert.are.equal(19, card.nextLevel)
    assert.are.equal("50.0%", card.restedText)
    assert.are.equal(50 / 150, card.restedFraction)
    assert.is_false(card.maxed)
    assert.are.equal("just now", card.seen)
    assert.are.equal("Gallows' End Tavern", card.where)
  end)

  it("drops the level and rested bars at max level", function()
    local card = AltCard.Build(alt({ level = 60 }), 1000, deps)
    assert.is_true(card.maxed)
    assert.is_nil(card.levelFraction)
    assert.is_nil(card.restedText)
  end)

  it("leaves the level bar out for an alt saved before XP was", function()
    local c = alt()
    c.rest.xp = nil
    local card = AltCard.Build(c, 1000, deps)
    assert.is_nil(card.levelFraction)
    assert.are.equal("50.0%", card.restedText)
  end)

  it("lists main professions before the others, at most four", function()
    local c = alt({
      professions = {
        skills = {
          Fishing = { name = "Fishing", skill = 40, max = 75 },
          Skinning = { name = "Skinning", skill = 150, max = 150 },
          Cooking = { name = "Cooking", skill = 10, max = 75 },
          ["First Aid"] = { name = "First Aid", skill = 5, max = 75 },
          Leatherworking = { name = "Leatherworking", skill = 142, max = 150 },
        },
      },
    })
    local card = AltCard.Build(c, 1000, deps)
    local titles = {}
    for i, p in ipairs(card.professions) do
      titles[i] = p.title
    end
    assert.are.same({ "Leatherworking", "Skinning", "Cooking", "Fishing" }, titles)
    assert.are.equal(1, card.professions[2].fraction)
  end)

  it("uses the zone when there's no subzone", function()
    assert.are.equal("Tirisfal Glades", AltCard.Build(alt({ subzone = "" }), 1000, deps).where)
  end)
end)
