local Partners = dofile("Emberkeep/Core/Partners.lua")

local function db()
  return { guild = { members = {}, owners = {} }, partners = { alts = {}, contacts = {} } }
end

describe("Partners.Set and For", function()
  it("keeps a duo partner and two trio partners per alt", function()
    local d = db()
    assert.is_true(Partners.Set(d.partners, "Me-F", "duo", 1, "Holypally"))
    assert.is_true(Partners.Set(d.partners, "Me-F", "trio", 2, "Shamwow"))
    assert.is_true(Partners.Set(d.partners, "Me-F", "trio", 1, "Holypally"))
    assert.are.same(
      { duo = { "Holypally" }, trio = { "Holypally", "Shamwow" } },
      Partners.For(d.partners, "Me-F")
    )
    assert.are.same({ duo = {}, trio = {} }, Partners.For(d.partners, "Other-F"))
  end)

  it("refuses slots that don't exist", function()
    local d = db()
    assert.is_false(Partners.Set(d.partners, "Me-F", "duo", 2, "X"))
    assert.is_false(Partners.Set(d.partners, "Me-F", "quad", 1, "X"))
    assert.is_nil(d.partners.alts["Me-F"])
  end)

  it("clears a slot, and the alt's entry once it has none left", function()
    local d = db()
    Partners.Set(d.partners, "Me-F", "duo", 1, "Holypally")
    Partners.Set(d.partners, "Me-F", "duo", 1, nil)
    assert.is_nil(d.partners.alts["Me-F"])
  end)
end)

describe("Partners.ObserveContacts", function()
  it("saves friends and party members, keeping a level over an offline friend's 0", function()
    local d = db()
    Partners.ObserveContacts(
      d.partners,
      { { name = "Shamwow", level = 22, class = "Shaman", online = true } },
      "friend",
      100
    )
    Partners.ObserveContacts(d.partners, { { name = "Shamwow", level = 0, online = false } }, "friend", 200)
    local c = d.partners.contacts.shamwow
    assert.are.equal(22, c.level)
    assert.are.equal(100, c.levelAt)
    assert.are.equal(100, c.lastOnline)
    assert.is_false(c.online)
    assert.is_true(c.friend)
    Partners.ObserveContacts(
      d.partners,
      { { name = "Shamwow-Fett", level = 23, online = true } },
      "party",
      300
    )
    assert.are.equal(23, c.level)
    assert.is_true(c.party)
  end)
end)

describe("Partners.Known and Choices", function()
  local function sample()
    local d = db()
    d.guild.members["Holypally-Fett"] = {
      name = "Holypally",
      class = "Paladin",
      classFile = "PALADIN",
      level = 24,
      owner = "Jesus",
      seenAt = 500,
      lastOnline = 300,
    }
    d.guild.members["Shamwow"] =
      { name = "Shamwow", class = "Shaman", level = 21, seenAt = 400, lastOnline = 400 }
    Partners.ObserveContacts(d.partners, { { name = "Shamwow", level = 22, online = true } }, "friend", 450)
    Partners.ObserveContacts(
      d.partners,
      { { name = "Bestie", level = 0, class = "Rogue", online = false } },
      "friend",
      450
    )
    return d
  end

  it("merges the guild and friends by first name, newest level winning", function()
    local known = Partners.Known(sample())
    local sham = known.shamwow
    assert.are.equal(22, sham.level)
    assert.is_true(sham.guild)
    assert.is_true(sham.friend)
    assert.is_true(sham.online)
    local holy = Partners.Info(known, "holypally")
    assert.are.equal("Holypally", holy.name)
    assert.are.equal("Jesus", holy.owner)
    assert.is_false(holy.online)
    assert.is_nil(known.bestie.level)
    assert.are.same({ name = "Nobody" }, Partners.Info(known, "Nobody"))
  end)

  it("filters by text, source and online, nearest level first", function()
    local known = Partners.Known(sample())
    local function names(list)
      local out = {}
      for _, e in ipairs(list) do
        out[#out + 1] = e.name
      end
      return out
    end
    assert.are.same(
      { "Holypally", "Shamwow", "Bestie" },
      names(Partners.Choices(known, { showOffline = true, level = 24 }))
    )
    assert.are.same({ "Shamwow" }, names(Partners.Choices(known, {})))
    assert.are.same(
      { "Shamwow", "Bestie" },
      names(Partners.Choices(known, { source = "friend", showOffline = true, level = 22 }))
    )
    assert.are.same({ "Holypally" }, names(Partners.Choices(known, { text = "HOLY", showOffline = true })))
  end)
end)
