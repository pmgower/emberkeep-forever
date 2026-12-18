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
      note = "Jesus alt",
      seenAt = 500,
      lastOnline = 300,
    }
    d.guild.members["Shamwow"] =
      { name = "Shamwow", class = "Shaman", level = 21, note = "duo", seenAt = 400, lastOnline = 400 }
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
    assert.are.same({ "Holypally" }, names(Partners.Choices(known, { text = "jesus", showOffline = true })))
    local own = Partners.OwnKeys({ ["Shamwow Storm-Forever"] = { name = "Shamwow" } })
    assert.are.same({ shamwow = true }, own)
    assert.are.same(
      { pheubar = true, ["pheubar caretaker"] = true },
      Partners.OwnKeys({ ["Pheubar Caretaker-Forever"] = { name = "Pheubar", surname = "Caretaker" } })
    )
    local d = sample()
    d.guild.members["Pheubar Caretaker"] =
      { name = "Pheubar Caretaker", level = 29, seenAt = 500, lastOnline = 500 }
    local mine =
      Partners.OwnKeys({ ["Pheubar Caretaker-Forever"] = { name = "Pheubar", surname = "Caretaker" } })
    assert.are.same({ "Shamwow" }, names(Partners.Choices(Partners.Known(d), { level = 29, exclude = mine })))
    assert.are.same(
      { "Holypally", "Bestie" },
      names(Partners.Choices(known, { showOffline = true, level = 24, exclude = own }))
    )
  end)

  it("sorts by a column, missing values last, and reverses on the second click", function()
    local known = Partners.Known(sample())
    local function names(sort)
      local out = {}
      for _, e in ipairs(Partners.Choices(known, { showOffline = true, sort = sort })) do
        out[#out + 1] = e.name
      end
      return out
    end
    assert.are.equal("Jesus alt", known.holypally.note)
    assert.are.same({ "Holypally", "Shamwow", "Bestie" }, names({ key = "level" }))
    assert.are.same({ "Shamwow", "Holypally", "Bestie" }, names({ key = "level", reverse = true }))
    assert.are.same({ "Holypally", "Bestie", "Shamwow" }, names({ key = "class" }))
    assert.are.same({ "Shamwow", "Holypally", "Bestie" }, names({ key = "note" }))
    assert.are.same({ "Holypally", "Shamwow", "Bestie" }, names({ key = "note", reverse = true }))
    assert.are.same({ "Shamwow", "Holypally", "Bestie" }, names({ key = "lastOnline" }))
    assert.are.same({ "Bestie", "Holypally", "Shamwow" }, names({ key = "name" }))
    local sort = Partners.NextSort(nil, "level")
    assert.are.same({ key = "level", reverse = false }, sort)
    sort = Partners.NextSort(sort, "level")
    assert.is_true(sort.reverse)
    assert.is_nil(Partners.NextSort(sort, "level"))
    assert.are.same({ key = "note", reverse = false }, Partners.NextSort(sort, "note"))
  end)
end)

describe("Partners.Taken", function()
  it("lists every alt's picks for that group, except the slot being filled", function()
    local store = db().partners
    Partners.Set(store, "Me", "trio", 1, "Holypally-Fett")
    Partners.Set(store, "Me", "trio", 2, "Shamwow")
    Partners.Set(store, "Me", "duo", 1, "Bestie")
    assert.are.same({ shamwow = true }, Partners.Taken(store, "Me", "trio", 1))
    assert.are.same({ holypally = true }, Partners.Taken(store, "Me", "trio", 2))
    assert.are.same({}, Partners.Taken(store, "Me", "duo", 1))
    assert.are.same({ mine = true, shamwow = true }, Partners.Taken(store, "Me", "trio", 1, { mine = true }))
    assert.are.same({ holypally = true, shamwow = true }, Partners.Taken(store, "Nobody", "trio", 1))
    assert.are.same({ bestie = true }, Partners.Taken(store, "Other", "duo", 1))
  end)
end)

describe("Partners.Spread", function()
  it("says a group is together within the gap", function()
    local r = Partners.Spread({ { name = "You", level = 23, you = true }, { name = "Holy", level = 24 } }, 1)
    assert.are.equal("together", r.state)
    assert.are.equal("Within 1 level", r.text)
    assert.are.equal("Same level", Partners.Spread({ { level = 5, you = true }, { level = 5 } }, 1).text)
  end)

  it("names who's behind or ahead once they're further apart", function()
    local you, holy, sham = { name = "You", you = true }, { name = "Holypally" }, { name = "Shamwow" }
    you.level, holy.level, sham.level = 23, 24, 21
    assert.are.equal("Holypally is 3 levels ahead of Shamwow", Partners.Spread({ you, holy, sham }, 1).text)
    you.level = 20
    assert.are.equal(
      "You're 4 levels behind Holypally: catch up",
      Partners.Spread({ you, holy, sham }, 1).text
    )
    you.level = 26
    local r = Partners.Spread({ you, holy, sham }, 2)
    assert.are.equal("apart", r.state)
    assert.are.equal("You're 5 levels ahead of Shamwow: let them catch up", r.text)
  end)

  it("can't tell with fewer than two known levels", function()
    assert.are.equal("unknown", Partners.Spread({ { level = 20, you = true }, { name = "X" } }, 1).state)
  end)
end)

describe("Partners settings", function()
  it("defaults the gap to 1 and has no goal until one is set", function()
    assert.are.equal(1, Partners.Gap({}))
    assert.is_nil(Partners.Goal({}))
    assert.are.equal(25, Partners.Goal({ goal = "25" }))
    assert.are.equal(0, Partners.Gap({ gap = 0 }))
    assert.are.equal(2, Partners.ToGo(23, 25))
    assert.are.equal(0, Partners.ToGo(26, 25))
    assert.is_nil(Partners.ToGo(23, nil))
  end)
end)
