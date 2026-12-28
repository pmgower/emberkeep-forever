local ns = {}
for _, name in ipairs({ "Legacy", "LegacyTrees", "LegacyPerks" }) do
  assert(loadfile("Emberkeep/Core/" .. name .. ".lua"))("Emberkeep", ns)
end
local Perks, Trees = ns.LegacyPerks, ns.LegacyTrees

local WELL_RESTED, THRILL, TALENTED, FLIER = 110301, 110296, 110298, 110300
local GOURMAND, WORKING = 110313, 110290

local function alt(spent, perks)
  return { name = "Rook", legacySpent = spent, legacyPerks = perks }
end

describe("LegacyTrees", function()
  it("holds 21 perks in three trees of 23 ranks, each perk once", function()
    local seen, count = {}, 0
    for _, tree in ipairs(Trees.TREES) do
      local ranks = 0
      for _, p in ipairs(tree.perks) do
        assert.is_nil(seen[p.node], p.name)
        seen[p.node], count = p, count + 1
        ranks = ranks + #p.values
      end
      assert.are.equal(23, ranks, tree.name)
      for _, p in ipairs(tree.perks) do
        assert.is_true(not p.needs or seen[p.needs] ~= nil, p.name)
      end
    end
    assert.are.equal(21, count)
  end)
end)

describe("LegacyPerks.Observe", function()
  it("keeps only the perks they have, and says when something changed", function()
    local c = alt(7)
    assert.is_true(Perks.Observe(c, { [WELL_RESTED] = 5, [THRILL] = 2, [TALENTED] = 0 }))
    assert.are.same({ [WELL_RESTED] = 5, [THRILL] = 2 }, c.legacyPerks)
    assert.is_false(Perks.Observe(c, { [WELL_RESTED] = 5, [THRILL] = 2 }))
    assert.is_true(Perks.Observe(c, { [WELL_RESTED] = 5, [THRILL] = 3 }))
  end)

  it("ignores no reading, and an empty one for a character with points spent", function()
    local c = alt(5, { [WELL_RESTED] = 5 })
    assert.is_false(Perks.Observe(c, nil))
    assert.is_false(Perks.Observe(c, { [WELL_RESTED] = 0 }))
    assert.are.same({ [WELL_RESTED] = 5 }, c.legacyPerks)
    assert.is_false(Perks.Observe({}, {}), "points not read either")
  end)

  it("believes no perks when no points are spent, as after a reset at the trainer", function()
    local c = alt(0, { [WELL_RESTED] = 5 })
    assert.is_true(Perks.Observe(c, { [WELL_RESTED] = 0 }))
    assert.are.same({}, c.legacyPerks)
    assert.is_true(Perks.Read(c))
  end)
end)

describe("LegacyPerks.Row", function()
  local db = { legacyPool = 12 }

  it("splits the points by tree, then those left, then those not earned", function()
    local row = Perks.Row(db, alt(8, { [WELL_RESTED] = 5, [GOURMAND] = 3 }))
    assert.are.equal(4, row.left)
    assert.are.same({ 0, 5, 3 }, row.trees)
    local pips = table.concat(row.pips, " ")
    assert.are.equal("2 2 2 2 2 3 3 3 left left left left unearned unearned unearned unearned", pips)
  end)

  it("shows points as just spent while their perks aren't read", function()
    local row = Perks.Row(db, alt(2))
    assert.is_nil(row.trees)
    assert.are.equal("spent", row.pips[2])
    assert.are.equal("left", row.pips[3])
  end)

  it("has nothing for an alt never read", function()
    local row = Perks.Row(db, {})
    assert.is_nil(row.left)
    assert.are.same({}, row.pips)
  end)
end)

describe("LegacyPerks.State", function()
  local db = { legacyPool = 12 }
  local rook = alt(7, { [WELL_RESTED] = 5, [THRILL] = 2 })

  it("knows what can be taken now", function()
    assert.are.equal("full", Perks.State(db, rook, WELL_RESTED).state)
    assert.are.equal("can", Perks.State(db, rook, THRILL).state)
    assert.are.equal("can", Perks.State(db, rook, TALENTED).state)
  end)

  it("says what a locked perk needs: points in the tree, then the perk before it", function()
    local flier = Perks.State(db, rook, FLIER)
    assert.are.equal("locked", flier.state)
    assert.are.equal("10 points in Adventure", flier.missing)
    local c = alt(6, { [WELL_RESTED] = 1, [THRILL] = 5 })
    assert.are.equal("full Well Rested", Perks.State(db, c, TALENTED).missing)
  end)

  it("offers nothing without points left", function()
    local c = alt(12, { [WELL_RESTED] = 5, [TALENTED] = 5, [THRILL] = 2 })
    assert.are.equal("some", Perks.State(db, c, THRILL).state)
    assert.are.equal("none", Perks.State(db, c, WORKING).state)
  end)

  it("explains a perk for an alt", function()
    local status, text = Perks.Explain(Perks.State(db, rook, THRILL), "Rook")
    assert.are.equal("Rook can take the next rank now", status)
    assert.truthy(text:find("Now: killing blows restore 2%% health"), text)
    assert.truthy(text:find("Next: killing blows restore 3%% health"), text)
    status, text = Perks.Explain(Perks.State(db, rook, FLIER), "Rook")
    assert.are.equal("Needs 10 points in Adventure", status)
    assert.are.equal("Flight paths cost half and fly 20% faster.", text)
  end)
end)

describe("LegacyPerks.Trees", function()
  it("groups each tree's perks by column, open or not", function()
    local adventure = Perks.Trees({ legacyPool = 12 }, alt(5, { [WELL_RESTED] = 5 }))[2]
    assert.are.equal(5, adventure.spent)
    assert.are.equal("Opened at 5 points", adventure.columns[2].label)
    assert.are.equal("Opens at 10 points", adventure.columns[3].label)
    assert.are.equal(4, #adventure.columns[2].perks)
  end)
end)

describe("LegacyPerks.Grid", function()
  local alts = { alt(5, { [WELL_RESTED] = 5 }), alt(3), alt(3, { [GOURMAND] = 3 }) }

  it("has a row per perk someone has, and counts the alts not read", function()
    local grid = Perks.Grid(alts)
    assert.are.equal(1, grid.unread)
    assert.are.equal(2, #grid.characters)
    assert.are.equal(2, #grid.rows)
    assert.are.same({ 5, 0 }, grid.rows[1].ranks)
    assert.are.same({ 0, 3 }, grid.rows[2].ranks)
  end)

  it("has every perk when asked", function()
    assert.are.equal(21, #Perks.Grid(alts, true).rows)
  end)
end)

describe("the account's Legacy points", function()
  it("counts points earned past what one alt can spend, and never fewer", function()
    local db = { legacyPool = 16 }
    assert.is_true(Perks.ObserveEarned(db, 19))
    assert.is_false(Perks.ObserveEarned(db, 3))
    assert.is_false(Perks.ObserveEarned(db, nil))
    assert.are.equal(19, Perks.Earned(db))
    local points, rest = Perks.Headline(db)
    assert.are.equal("19 points", points)
    assert.are.equal("earned by your account. Each alt can spend 16.", rest)
  end)

  it("falls back on the pool until the points earned are read", function()
    assert.are.equal(12, Perks.Earned({ legacyPool = 12 }))
    assert.is_nil(Perks.Earned({}))
    assert.is_nil((Perks.Headline({})))
  end)

  it("tracks the next reward", function()
    local r = Perks.Rewards({ legacyPool = 12 })
    assert.are.equal(3, r.togo)
    assert.are.equal(15, r.next.at)
    r = Perks.Rewards({ legacyEarned = 60 })
    assert.is_nil(r.next)
    assert.are.equal(1, r.share)
    assert.is_nil(Perks.Rewards({}))
  end)
end)
