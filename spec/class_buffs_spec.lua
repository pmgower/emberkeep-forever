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

describe("ClassBuffs.CastAction", function()
  it("casts the spell on the unit", function()
    assert.are.same(
      { type = "spell", spell = "Arcane Intellect", unit = "party2" },
      ClassBuffs.CastAction("Arcane Intellect", "party2")
    )
  end)
end)

describe("ClassBuffs.ToAsk", function()
  local me = unit("player", "Me", "HUNTER", {})
  local party = {
    unit("party1", "Frosty", "MAGE", {}, { whisper = "Frosty-Rime" }),
    unit("party2", "Holy", "PRIEST", {}),
    unit("party3", "Tree", "DRUID", {}, { offline = true }),
  }

  it("asks whoever in the party can give a buff you lack, whispering their full name", function()
    local list = ClassBuffs.ToAsk("HUNTER", me, party, {}, 1000)
    assert.are.same({
      { key = "intellect", from = "Frosty", to = "Frosty-Rime", class = "MAGE" },
      { key = "fortitude", from = "Holy", to = "Holy", class = "PRIEST" },
    }, list)
  end)

  it("doesn't ask for a buff you have, or one your own class gives", function()
    local buffed = unit("player", "Me", "PRIEST", { "Arcane Brilliance" })
    assert.are.same({}, ClassBuffs.ToAsk("PRIEST", buffed, party, {}, 1000))
  end)

  it("doesn't ask for Divine Spirit, a talent the priest may not have", function()
    local list = ClassBuffs.ToAsk("HUNTER", me, { party[2] }, {}, 1000)
    assert.are.same({ { key = "fortitude", from = "Holy", to = "Holy", class = "PRIEST" } }, list)
  end)

  it("doesn't ask for mana buffs when you have no mana", function()
    local warrior = unit("player", "Me", "WARRIOR", {}, { usesMana = false })
    local list = ClassBuffs.ToAsk("WARRIOR", warrior, party, {}, 1000)
    assert.are.same({ { key = "fortitude", from = "Holy", to = "Holy", class = "PRIEST" } }, list)
  end)

  it("waits five minutes before asking the same person for the same buff", function()
    local asked = { ["Frosty:intellect"] = 900 }
    local list = ClassBuffs.ToAsk("HUNTER", me, { party[1] }, asked, 1000)
    assert.are.same({}, list)
    list = ClassBuffs.ToAsk("HUNTER", me, { party[1] }, asked, 1200)
    assert.are.equal("intellect", list[1].key)
  end)

  it("asks politely, naming the buff", function()
    assert.are.equal(
      "Hi! Could I get Arcane Intellect when you have a moment? Thank you!",
      ClassBuffs.AskText("intellect")
    )
  end)
end)

describe("ClassBuffs blessings", function()
  local function blessed(...)
    local list = {}
    for _, pair in ipairs({ ... }) do
      list[#list + 1] = { kind = pair[1], from = pair[2] }
    end
    return list
  end

  it("knows each kind of blessing, Greater ones too", function()
    assert.are.equal("Might", ClassBuffs.BlessingKind("Blessing of Might"))
    assert.are.equal("Kings", ClassBuffs.BlessingKind("Greater Blessing of Kings"))
    assert.is_nil(ClassBuffs.BlessingKind("Mark of the Wild"))
  end)

  describe("on the paladin's bar", function()
    local paladin = knows("Blessing of Might", "Blessing of Wisdom", "Blessing of Kings")

    it("blesses the party, not just himself, with what fits each class", function()
      local units = {
        unit("player", "Pally", "PALADIN", {}, { blessings = blessed({ "Wisdom", "Pally" }) }),
        unit("party1", "Paul", "ROGUE", {}, { usesMana = false, blessings = {} }),
        unit("party2", "Holy", "PRIEST", {}, { blessings = {} }),
      }
      local list = ClassBuffs.ToCast("PALADIN", paladin, units)
      assert.are.equal(1, #list)
      assert.are.same("Blessing of Might", list[1].spell, "a rogue gets Might")
      assert.are.equal("party1", list[1].unit)
      assert.are.equal(2, list[1].missing)
      assert.are.equal(3, list[1].total)
    end)

    it("gives a priest Wisdom, and casts what he knows when he hasn't the best one yet", function()
      local priest = unit("party1", "Holy", "PRIEST", {}, { blessings = {} })
      local me = unit("player", "Pally", "PALADIN", {}, { blessings = blessed({ "Might", "Pally" }) })
      assert.are.equal("Blessing of Wisdom", ClassBuffs.ToCast("PALADIN", paladin, { me, priest })[1].spell)
      local noWisdom = knows("Blessing of Might", "Blessing of Kings")
      assert.are.equal("Blessing of Kings", ClassBuffs.ToCast("PALADIN", noWisdom, { me, priest })[1].spell)
      local mightOnly = knows("Blessing of Might")
      assert.are.same(
        {},
        ClassBuffs.ToCast("PALADIN", mightOnly, { me, priest }),
        "Might does a priest no good"
      )
    end)

    it("skips a kind someone else gave, even a paladin outside the party", function()
      local units = {
        unit("player", "Pally", "PALADIN", {}, { blessings = blessed({ "Wisdom", "Pally" }) }),
        unit("party1", "Paul", "ROGUE", {}, { blessings = blessed({ "Might", "Stranger" }) }),
      }
      assert.are.equal("Blessing of Kings", ClassBuffs.ToCast("PALADIN", paladin, units)[1].spell)
    end)

    it("leaves alone anyone he has already blessed", function()
      local units = {
        unit("player", "Pally", "PALADIN", {}, { blessings = blessed({ "Wisdom", "Pally" }) }),
        unit("party1", "Paul", "ROGUE", {}, { blessings = blessed({ "Kings", "Pally" }) }),
      }
      assert.are.same({}, ClassBuffs.ToCast("PALADIN", paladin, units))
    end)
  end)

  describe("asking", function()
    local tus = unit("party1", "Tus", "PALADIN", {}, { whisper = "Tus-Praytell" })
    local sir = unit("party2", "Sir", "PALADIN", {})

    it("asks the paladin for the blessing that fits you, by name", function()
      local me = unit("player", "Paul", "ROGUE", {}, { usesMana = false, blessings = {} })
      local list = ClassBuffs.ToAsk("ROGUE", me, { tus }, {}, 1000)
      assert.are.same(
        { { key = "blessing", blessing = "Might", from = "Tus", to = "Tus-Praytell", class = "PALADIN" } },
        list
      )
      assert.are.equal(
        "Hi! Could I get Blessing of Might when you have a moment? Thank you!",
        ClassBuffs.AskText("blessing", "Might")
      )
      assert.truthy(ClassBuffs.AskFor("blessing", "Might").icon:find("FistOfJustice"))
    end)

    it("asks each paladin for a different blessing", function()
      local me = unit("player", "Paul", "ROGUE", {}, { blessings = {} })
      local list = ClassBuffs.ToAsk("ROGUE", me, { tus, sir }, {}, 1000)
      assert.are.equal("Might", list[1].blessing)
      assert.are.equal("Kings", list[2].blessing)
      assert.are.equal("Sir", list[2].from)
    end)

    it("asks for the next kind when a paladin outside the party gave you one", function()
      local me = unit("player", "Paul", "ROGUE", {}, { blessings = blessed({ "Might", "Stranger" }) })
      local list = ClassBuffs.ToAsk("ROGUE", me, { tus }, {}, 1000)
      assert.are.equal("Kings", list[1].blessing)
    end)

    it("doesn't ask a paladin who already blessed you", function()
      local me = unit("player", "Paul", "ROGUE", {}, { blessings = blessed({ "Might", "Tus" }) })
      assert.are.same({}, ClassBuffs.ToAsk("ROGUE", me, { tus }, {}, 1000))
    end)

    it("lets a paladin ask another paladin, for a kind they don't hold", function()
      local me = unit("player", "Pally", "PALADIN", {}, { blessings = blessed({ "Wisdom", "Pally" }) })
      local list = ClassBuffs.ToAsk("PALADIN", me, { tus }, {}, 1000)
      assert.are.equal("Kings", list[1].blessing)
    end)

    it("asks a paladin for the blessing you picked from them, and the others for the rest", function()
      local me = unit("player", "Paul", "ROGUE", {}, { blessings = {} })
      local list = ClassBuffs.ToAsk("ROGUE", me, { tus, sir }, {}, 1000, { from = { Sir = "Might" } })
      assert.are.same({ "Tus", "Kings" }, { list[1].from, list[1].blessing })
      assert.is_nil(list[1].picked)
      assert.are.same({ "Sir", "Might", true }, { list[2].from, list[2].blessing, list[2].picked })
    end)

    it("skips a pick you already hold from someone else", function()
      local me = unit("player", "Paul", "ROGUE", {}, { blessings = blessed({ "Kings", "Stranger" }) })
      local list = ClassBuffs.ToAsk("ROGUE", me, { tus }, {}, 1000, { from = { Tus = "Kings" } })
      assert.are.equal("Might", list[1].blessing)
    end)

    it("waits to ask until the one who can give it is in range", function()
      local far = unit("party1", "Tus", "PALADIN", {}, { inRange = false })
      local me = unit("player", "Paul", "ROGUE", {}, { blessings = {} })
      local list = ClassBuffs.ToAsk("ROGUE", me, { far, sir }, {}, 1000)
      assert.are.equal(1, #list)
      assert.are.same({ "Sir", "Might" }, { list[1].from, list[1].blessing })
      local mage = unit("party1", "Merlin", "MAGE", {}, { inRange = false })
      local hunter = unit("player", "Paul", "HUNTER", {}, { usesMana = true })
      assert.are.same({}, ClassBuffs.ToAsk("HUNTER", hunter, { mage }, {}, 1000))
    end)

    it("puts your first choice ahead of your class's order", function()
      local me = unit("player", "Paul", "ROGUE", {}, { blessings = {} })
      local list = ClassBuffs.ToAsk("ROGUE", me, { tus, sir }, {}, 1000, { first = "Salvation" })
      assert.are.same({ "Salvation", "Might" }, { list[1].blessing, list[2].blessing })
      assert.are.same(
        { "Salvation", "Might", "Kings", "Light", "Sanctuary" },
        ClassBuffs.BlessingOrder("ROGUE", "Salvation")
      )
    end)
  end)
end)
