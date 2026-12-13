local Guild = dofile("Emberkeep/Core/Guild.lua")

local function store()
  return { members = {}, owners = {} }
end

describe("Guild.OwnerFromNote", function()
  it("reads who a character belongs to from the usual note shapes", function()
    assert.are.equal("Jesus", Guild.OwnerFromNote("Jesus alt"))
    assert.are.equal("Jeff", Guild.OwnerFromNote("  jeff ALT"))
    assert.are.equal("Jeff", Guild.OwnerFromNote("Jeff's alt"))
    assert.are.equal("Paul", Guild.OwnerFromNote("Alt of Paul"))
    assert.are.equal("Paul", Guild.OwnerFromNote("Paul main"))
    assert.are.equal("Paul", Guild.OwnerFromNote("Paul alt - hunter duo"))
  end)

  it("names nobody for notes that don't say whose it is", function()
    assert.is_nil(Guild.OwnerFromNote(nil))
    assert.is_nil(Guild.OwnerFromNote(""))
    assert.is_nil(Guild.OwnerFromNote("Raid leader"))
    assert.is_nil(Guild.OwnerFromNote("Jesus alternate"))
    assert.is_nil(Guild.OwnerFromNote("alt"))
  end)
end)

describe("Guild.Owner", function()
  it("lets a manual override win, by full roster name or first name", function()
    local m = { name = "Pheu-Doombringer", note = "Jesus alt" }
    assert.are.equal("Paul", Guild.Owner({ ["Pheu-Doombringer"] = "Paul" }, m))
    assert.are.equal("Jeff", Guild.Owner({ Pheu = "Jeff" }, m))
    assert.are.equal("Jesus", Guild.Owner({}, m))
  end)

  it("falls back to the officer note", function()
    assert.are.equal("Paul", Guild.Owner(nil, { name = "X", note = "", officerNote = "Paul alt" }))
  end)
end)

describe("Guild.LastOnline", function()
  it("is now for online members, and counts back for offline ones", function()
    assert.are.equal(500, Guild.LastOnline(500, true))
    assert.are.equal(
      1000000 - (365 + 30 + 1) * 86400 - 2 * 3600,
      Guild.LastOnline(1000000, false, 1, 1, 1, 2)
    )
    assert.is_nil(Guild.LastOnline(500, false))
  end)
end)

describe("Guild.Observe", function()
  it("saves each member keyed by roster name, with owner, class, level and when it was seen", function()
    local s = store()
    local n = Guild.Observe(s, "Where's My Pet?", {
      {
        name = "Jesuhunt-Fett",
        level = 18,
        class = "Hunter",
        classFile = "HUNTER",
        note = "Jesus alt",
        online = true,
      },
    }, 100)
    assert.are.equal(1, n)
    assert.are.same({
      name = "Jesuhunt",
      guild = "Where's My Pet?",
      owner = "Jesus",
      class = "Hunter",
      classFile = "HUNTER",
      note = "Jesus alt",
      level = 18,
      lastOnline = 100,
      seenAt = 100,
    }, s.members["Jesuhunt-Fett"])
  end)

  it("keeps the last good values when a read comes back blank", function()
    local s = store()
    Guild.Observe(
      s,
      "G",
      { { name = "A", level = 20, class = "Mage", note = "Jeff alt", online = true } },
      100
    )
    Guild.Observe(s, "", { { name = "A", level = 0, class = "", note = "" } }, 200)
    local a = s.members.A
    assert.are.equal(20, a.level)
    assert.are.equal("Mage", a.class)
    assert.are.equal("Jeff", a.owner)
    assert.are.equal("G", a.guild)
    assert.are.equal(100, a.lastOnline)
    assert.are.equal(200, a.seenAt)
  end)

  it("saves nothing from an empty roster, and keeps members who aren't listed", function()
    local s = store()
    Guild.Observe(s, "G", { { name = "A", level = 20 } }, 100)
    assert.are.equal(0, Guild.Observe(s, "G", {}, 200))
    assert.are.equal(0, Guild.Observe(s, "G", { { name = "" } }, 200))
    assert.are.equal(20, s.members.A.level)
  end)

  it("follows a level-up and an override added later", function()
    local s = store()
    Guild.Observe(s, "G", { { name = "A", level = 20, note = "Jeff alt" } }, 100)
    s.owners.A = "Paul"
    Guild.Observe(s, "G", { { name = "A", level = 21, note = "Jeff alt" } }, 200)
    assert.are.equal(21, s.members.A.level)
    assert.are.equal("Paul", s.members.A.owner)
  end)
end)

describe("Guild.ByOwner", function()
  it("groups owned characters by owner, sorted by class, as copies", function()
    local s = store()
    Guild.Observe(s, "G", {
      { name = "W", class = "Warrior", note = "Jeff alt" },
      { name = "H", class = "Hunter", note = "Jeff alt" },
      { name = "P", class = "Priest", note = "Paul alt" },
      { name = "N", class = "Mage" },
    }, 1)
    local groups = Guild.ByOwner(s)
    assert.are.equal(2, #groups)
    assert.are.equal("Jeff", groups[1].owner)
    assert.are.equal("H", groups[1].characters[1].key)
    assert.are.equal("W", groups[1].characters[2].key)
    assert.are.equal("Paul", groups[2].owner)
    groups[1].characters[1].level = 99
    assert.is_nil(s.members.H.level)
  end)
end)
