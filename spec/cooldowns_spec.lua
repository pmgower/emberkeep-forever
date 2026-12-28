local ns = {}
for _, name in ipairs({ "Recipes", "Cooldowns" }) do
  assert(loadfile("Emberkeep/Core/" .. name .. ".lua"))("Emberkeep", ns)
end
local Cooldowns = ns.Cooldowns

local HOUR, NOW = 3600, 1000000
local ARCANITE, EARTH_TO_WATER, IRON_TO_GOLD, MOONCLOTH = 17187, 17561, 11479, 18560

local function skill(n)
  return { name = "", skill = n, max = 300 }
end

local function alchemist()
  return {
    name = "Auf",
    professions = { skills = { Alchemy = skill(292) } },
    recipes = {
      Alchemy = {
        list = {
          [ARCANITE] = {
            name = "Transmute: Arcanite",
            reagents = { { item = 1, count = 1 }, { item = 2, count = 1 } },
          },
          [EARTH_TO_WATER] = { name = "Transmute: Earth to Water", reagents = { { item = 3, count = 1 } } },
          [IRON_TO_GOLD] = { name = "Transmute: Iron to Gold", reagents = { { item = 4, count = 1 } } },
          [900] = { name = "Elixir of Giants" },
        },
      },
    },
  }
end

local function tailor()
  return {
    name = "Eiskalt",
    professions = { skills = { Tailoring = skill(300) } },
    recipes = { Tailoring = { list = { [MOONCLOTH] = { name = "Mooncloth" } } } },
  }
end

-- What the game says for some of a character's recipes: { [id] = seconds left }.
local function read(c, left, now, made, isDay)
  local readings = Cooldowns.Watched(c)
  for _, r in ipairs(readings) do
    r.left, r.isDay = left[r.id], isDay
  end
  return Cooldowns.Observe(c, readings, now or NOW, made)
end

describe("Cooldowns.Observe", function()
  it("saves one timer for the transmutes, with the time it's ready and what was made", function()
    local c, made = alchemist(), { transmute = ARCANITE }
    assert.is_true(read(c, { [ARCANITE] = 47 * HOUR, [EARTH_TO_WATER] = 47 * HOUR }, NOW, made))
    assert.are.same({
      readyAt = NOW + 47 * HOUR,
      total = 47 * HOUR,
      profession = "Alchemy",
      name = "Transmute",
      made = ARCANITE,
    }, c.cooldowns.transmute)
    assert.is_nil(next(made), "used once")
  end)

  it("ignores a second or so of drift, and keeps what was made when the end really moves", function()
    local c = alchemist()
    read(c, { [ARCANITE] = 47 * HOUR }, NOW, { transmute = ARCANITE })
    assert.is_false(read(c, { [ARCANITE] = 46 * HOUR + 2 }, NOW + HOUR))
    assert.are.equal(NOW + 47 * HOUR, c.cooldowns.transmute.readyAt)
    assert.is_true(read(c, { [ARCANITE] = 40 * HOUR }, NOW + HOUR))
    assert.are.equal(NOW + 41 * HOUR, c.cooldowns.transmute.readyAt)
    assert.are.equal(ARCANITE, c.cooldowns.transmute.made)
  end)

  it("never ends a countdown on a reading with none, as just after login", function()
    local c = tailor()
    read(c, { [MOONCLOTH] = 95 * HOUR })
    assert.is_false(read(c, {}, NOW + 60))
    assert.is_false(read(c, { [MOONCLOTH] = 0 }, NOW + 60))
    assert.is_false(Cooldowns.Observe(c, nil, NOW + 60))
    assert.are.equal(NOW + 95 * HOUR, c.cooldowns["recipe:" .. MOONCLOTH].readyAt)
  end)

  it("forgets what was made once a new countdown starts without us seeing the cast", function()
    local c = alchemist()
    read(c, { [ARCANITE] = 47 * HOUR }, NOW, { transmute = ARCANITE })
    local later = NOW + 60 * HOUR
    read(c, { [ARCANITE] = 20 * HOUR }, later)
    assert.is_nil(c.cooldowns.transmute.made)
    assert.are.equal(23 * HOUR, c.cooldowns.transmute.total, "the shortest of theirs that fits")
  end)

  it("keeps a recipe the client data didn't have, unless it's short", function()
    local c = alchemist()
    c.recipes.Alchemy.list[901] = { name = "New Flask" }
    read(c, { [900] = 20 * 60, [901] = 20 * HOUR }, NOW)
    assert.is_true(c.cooldowns["recipe:900"].short)
    assert.is_nil(c.cooldowns["recipe:901"].short)
    local names = {}
    for _, t in ipairs(Cooldowns.Timers(c, NOW)) do
      names[#names + 1] = t.name
    end
    assert.are.same({ "New Flask", "Transmute" }, names)
    read(c, { [901] = 30 * 60 }, NOW + 19 * HOUR + 1800)
    assert.is_nil(c.cooldowns["recipe:901"].short, "a long one near its end isn't short")
  end)

  it("puts a time left that wrapped with the game's clock right", function()
    assert.are.equal(100, Cooldowns.Unwrap(100))
    assert.is_true(math.abs(Cooldowns.Unwrap(4294967.296 + 100) - 100) < 0.01)
    assert.is_true(math.abs(Cooldowns.Unwrap(100 - 4294967.296) - 100) < 0.01)
  end)

  it("saves an item's cooldown only for its profession", function()
    local shaker = Cooldowns.ITEMS[1]
    local c = { professions = { skills = { Leatherworking = skill(275) } } }
    assert.is_true(Cooldowns.ObserveItem(c, shaker, 70 * HOUR, 71 * HOUR, NOW))
    assert.is_false(Cooldowns.ObserveItem(c, shaker, nil, nil, NOW + 5))
    assert.are.equal(NOW + 70 * HOUR, c.cooldowns["item:15846"].readyAt)
    assert.is_false(Cooldowns.ObserveItem(tailor(), shaker, 70 * HOUR, 71 * HOUR, NOW))
  end)
end)

describe("Cooldowns.Timers", function()
  local function have(items)
    local list = {}
    for id, count in pairs(items) do
      list[#list + 1] = { link = "|Hitem:" .. id .. "::|h[x]|h", count = count }
    end
    return { items = list }
  end

  it("shows a known recipe as ready before it was ever seen on cooldown, transmutes as one", function()
    local timers = Cooldowns.Timers(alchemist(), NOW)
    assert.are.equal(1, #timers, "one row, without the 1 hour Iron to Gold")
    assert.are.equal("Transmute", timers[1].name)
    assert.are.equal("ready", timers[1].state)
    assert.is_nil(timers[1].since)
    assert.is_true(timers[1].shared)
    assert.are.equal(2, #timers[1].recipes)
  end)

  it("counts down, then says how long it has been ready", function()
    local c = tailor()
    read(c, { [MOONCLOTH] = 95 * HOUR })
    local t = Cooldowns.Timers(c, NOW + 19 * HOUR)[1]
    assert.are.equal("counting", t.state)
    assert.are.equal(76 * HOUR, t.left)
    assert.is_true(math.abs(t.fill - 0.2) < 0.001)
    t = Cooldowns.Timers(c, NOW + 105 * HOUR)[1]
    assert.are.equal("ready", t.state)
    assert.are.equal(10 * HOUR, t.since)
    assert.are.equal(1, t.fill)
  end)

  it("says what can be made: the last one made, else what they have most for", function()
    local c = alchemist()
    c.bags, c.bank = have({ [1] = 14, [3] = 4 }), have({ [2] = 2 })
    local t = Cooldowns.Timers(c, NOW)[1]
    assert.are.same({ 4, 4 }, { t.fromBags, t.withBank })
    read(c, { [ARCANITE] = 47 * HOUR }, NOW, { transmute = ARCANITE })
    t = Cooldowns.Timers(c, NOW)[1]
    assert.are.same({ 0, 2 }, { t.fromBags, t.withBank })
    assert.are.equal("Arcanite", t.madeName)
  end)

  it("lists the Salt Shaker for a leatherworker who has one, with the salt they carry", function()
    local c = {
      professions = { skills = { Leatherworking = skill(275) } },
      bags = have({ [15846] = 1, [8150] = 12 }),
    }
    local t = Cooldowns.Timers(c, NOW)[1]
    assert.are.equal("Salt Shaker", t.name)
    assert.are.equal(12, t.fromBags)
    c.professions.skills = { Skinning = skill(300) }
    assert.are.equal(0, #Cooldowns.Timers(c, NOW), "useless without Leatherworking")
  end)

  it("drops the cooldowns of a profession they gave up", function()
    local c = tailor()
    read(c, { [MOONCLOTH] = 95 * HOUR })
    c.professions.skills = { Mining = skill(1) }
    assert.are.equal(0, #Cooldowns.Timers(c, NOW))
  end)
end)

describe("Cooldowns.List", function()
  it("groups every alt's: ready, counting down soonest first, and not read yet", function()
    local store = {
      a = alchemist(),
      b = tailor(),
      c = tailor(),
      d = { professions = { skills = { Alchemy = skill(285), Tailoring = skill(40) } } },
      e = { level = 8 },
    }
    read(store.b, { [MOONCLOTH] = 90 * HOUR })
    read(store.c, { [MOONCLOTH] = 3 * HOUR })
    local list = Cooldowns.List(store, { "a", "b", "c", "d", "e" }, NOW)
    assert.are.equal("a", list.ready[1].character)
    assert.are.same({ "c", "b" }, { list.counting[1].character, list.counting[2].character })
    assert.are.equal(1, #list.unread)
    assert.are.equal("Alchemy", list.unread[1].profession)
    assert.are.equal(1, Cooldowns.ReadyCount(store, NOW))
  end)

  it("marks a skill green when any of its cooldowns is ready, else counting", function()
    local c = tailor()
    assert.are.equal("ready", (Cooldowns.Marker(c, "Tailoring", NOW)))
    read(c, { [MOONCLOTH] = 95 * HOUR })
    assert.are.equal("counting", (Cooldowns.Marker(c, "Tailoring", NOW)))
    assert.is_nil((Cooldowns.Marker(c, "Alchemy", NOW)))
  end)
end)

describe("Cooldowns.Recipe", function()
  it("gives a transmute the shared timer, and Iron to Gold its own short one", function()
    local c = alchemist()
    read(c, { [ARCANITE] = 47 * HOUR, [EARTH_TO_WATER] = 47 * HOUR })
    local water = Cooldowns.Recipe(c, EARTH_TO_WATER, NOW + HOUR)
    assert.are.equal("counting", water.state)
    assert.are.equal(46 * HOUR, water.left)
    assert.is_true(water.shared)
    local gold = Cooldowns.Recipe(c, IRON_TO_GOLD, NOW)
    assert.are.equal("ready", gold.state)
    assert.is_false(gold.shared)
    assert.are.equal("1 hour cooldown", Cooldowns.Length(gold.seconds))
    assert.is_nil(Cooldowns.Recipe(c, 900, NOW))
  end)
end)

describe("Cooldown texts", function()
  local function utc(format, at)
    return os.date("!" .. format, at)
  end
  local noon = 1798459200 -- Mon Dec 28 2026, 12:00 UTC

  it("says when in the player's words", function()
    assert.are.equal("Today 9:45 PM", Cooldowns.When(noon + 9.75 * HOUR, noon, utc))
    assert.are.equal("Yesterday 5:30 PM", Cooldowns.When(noon - 18.5 * HOUR, noon, utc))
    assert.are.equal("Wed 2:30 AM", Cooldowns.When(noon + 38.5 * HOUR, noon, utc))
    assert.are.equal("Dec 3 12:00 PM", Cooldowns.When(noon - 25 * 24 * HOUR, noon, utc))
  end)

  it("names who is ready at login, and only counts the rest of a long list", function()
    local function row(who, what)
      return { character = who, name = what }
    end
    local function nameOf(key)
      return key
    end
    assert.is_nil(Cooldowns.LoginText({}, nameOf))
    assert.are.equal(
      "2 cooldowns ready: Pheubar Transmute, Dieb Salt Shaker.",
      Cooldowns.LoginText({ row("Pheubar", "Transmute"), row("Dieb", "Salt Shaker") }, nameOf)
    )
    local many = {}
    for i = 1, 7 do
      many[i] = row("Alt" .. i, "Mooncloth")
    end
    assert.truthy(Cooldowns.LoginText(many, nameOf):find("Alt5 Mooncloth and 2 more.", 1, true))
  end)

  it("knows which came ready since it last looked, and when the next one will", function()
    local store = { b = tailor(), a = alchemist() }
    read(store.b, { [MOONCLOTH] = 3 * HOUR })
    assert.are.equal(NOW + 3 * HOUR, Cooldowns.NextReady(store, NOW))
    assert.are.equal(0, #Cooldowns.CameReady(store, { "a", "b" }, NOW, NOW + HOUR))
    local came = Cooldowns.CameReady(store, { "a", "b" }, NOW, NOW + 3 * HOUR)
    assert.are.equal(1, #came)
    local function nameOf()
      return "Eiskalt"
    end
    assert.are.equal("Eiskalt can make Mooncloth again.", Cooldowns.ReadyText(came[1], nameOf))
    assert.is_nil(Cooldowns.NextReady(store, NOW + 3 * HOUR))
  end)
end)
