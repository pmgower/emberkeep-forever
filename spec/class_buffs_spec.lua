local ClassBuffs = dofile("Emberkeep/Core/ClassBuffs.lua")

local function knows(...)
  local set = {}
  for _, name in ipairs({ ... }) do
    set[name] = true
  end
  return function(name)
    return set[name] == true
  end
end

local function unit(id, name, class, auras, over)
  local u = { unit = id, name = name, class = class, auras = auras or {}, usesMana = true }
  for k, v in pairs(over or {}) do
    u[k] = v
  end
  return u
end

local function keys(list)
  local out = {}
  for _, b in ipairs(list) do
    out[#out + 1] = b.key
  end
  return out
end

describe("ClassBuffs.ToCast", function()
  it("asks a mage to buff themselves first, then whoever else lacks it", function()
    local units = {
      unit("player", "Me", "MAGE", { "Frost Armor" }),
      unit("party1", "Tank", "WARRIOR", {}, { usesMana = false }),
      unit("party2", "Healer", "PRIEST", {}),
    }
    local list = ClassBuffs.ToCast("MAGE", knows("Arcane Intellect", "Frost Armor"), units)
    assert.are.same({ "intellect" }, keys(list))
    local ai = list[1]
    assert.are.equal("player", ai.unit)
    assert.are.equal(2, ai.missing, "the warrior has no mana, so isn't counted")
    assert.are.equal(2, ai.total)
  end)

  it("counts the group version as the buff", function()
    local units = {
      unit("player", "Me", "DRUID", { "Gift of the Wild", "Thorns" }),
      unit("party1", "Friend", "ROGUE", { "Mark of the Wild" }),
    }
    assert.are.same({}, ClassBuffs.ToCast("DRUID", knows("Mark of the Wild", "Thorns"), units))
  end)

  it("skips anyone dead, offline or out of range", function()
    local units = {
      unit("player", "Me", "PRIEST", { "Power Word: Fortitude", "Inner Fire" }),
      unit("party1", "A", "ROGUE", {}, { dead = true }),
      unit("party2", "B", "ROGUE", {}, { offline = true }),
      unit("party3", "C", "ROGUE", {}, { inRange = false }),
      unit("party4", "D", "ROGUE", {}),
    }
    local list = ClassBuffs.ToCast("PRIEST", knows("Power Word: Fortitude", "Inner Fire"), units)
    assert.are.equal("party4", list[1].unit)
    assert.are.equal(1, list[1].missing)
  end)

  it("offers self buffs only for the player, and only spells the character knows", function()
    local units = {
      unit("player", "Me", "MAGE", {}),
      unit("party1", "Other", "MAGE", {}),
    }
    local list = ClassBuffs.ToCast("MAGE", knows("Frost Armor"), units)
    assert.are.same({ "mageArmor" }, keys(list))
    assert.are.equal("Frost Armor", list[1].spell)
    assert.are.equal("player", list[1].unit)
    assert.are.equal(1, list[1].total)
  end)

  it("casts the best armor the character knows", function()
    local list =
      ClassBuffs.ToCast("MAGE", knows("Frost Armor", "Ice Armor"), { unit("player", "Me", "MAGE") })
    assert.are.equal("Ice Armor", list[1].spell)
  end)

  it("has nothing for a class with no buffs it knows", function()
    assert.are.same({}, ClassBuffs.ToCast("ROGUE", knows(), { unit("player", "Me", "ROGUE") }))
  end)
end)

describe("ClassBuffs.CastMacro", function()
  it("casts on the unit, and not with shift held", function()
    assert.are.equal(
      "/cast [@party2,nomod:shift] Arcane Intellect",
      ClassBuffs.CastMacro("Arcane Intellect", "party2")
    )
  end)
end)
