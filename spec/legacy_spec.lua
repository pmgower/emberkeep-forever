local Legacy = dofile("Emberkeep/Core/Legacy.lua")

describe("Legacy", function()
  it("saves the account's pool and the character's spent points", function()
    local db, c = {}, {}
    assert.is_true(Legacy.Observe(db, c, 13, 3))
    assert.are.equal(16, Legacy.Pool(db))
    assert.are.equal(3, c.legacySpent)
    assert.are.equal(13, Legacy.Left(db, c))
  end)

  it("counts a point earned on one alt for every alt", function()
    local db, a, b = {}, {}, {}
    Legacy.Observe(db, a, 13, 3)
    Legacy.Observe(db, b, 0, 16)
    assert.are.equal(0, Legacy.Left(db, b))
    Legacy.Observe(db, a, 15, 3) -- two points earned on a
    assert.are.equal(2, Legacy.Left(db, b))
  end)

  it("ignores a reading taken before the game had the data", function()
    local db, c = {}, {}
    Legacy.Observe(db, c, 10, 6)
    assert.is_false(Legacy.Observe(db, c, 0, 0))
    assert.are.equal(6, c.legacySpent)
    assert.are.equal(16, Legacy.Pool(db))
  end)

  it("ignores readings that aren't counts", function()
    local db, c = {}, {}
    assert.is_false(Legacy.Observe(db, c, nil, 3))
    assert.is_false(Legacy.Observe(db, c, -1, 3))
    assert.is_false(Legacy.Observe(db, c, 1.5, 3))
    assert.is_nil(Legacy.Pool(db))
  end)

  it("reports no change for the same reading", function()
    local db, c = {}, {}
    Legacy.Observe(db, c, 4, 12)
    assert.is_false(Legacy.Observe(db, c, 4, 12))
  end)

  it("knows nothing about an alt never read", function()
    local db = {}
    Legacy.Observe(db, {}, 4, 12)
    assert.is_nil(Legacy.Left(db, {}))
    assert.is_nil(Legacy.Left({}, { legacySpent = 3 }))
  end)
end)
