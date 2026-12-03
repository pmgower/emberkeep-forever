local Junk = dofile("Emberkeep/Core/Junk.lua")
local Format = dofile("Emberkeep/Core/Format.lua")

local function grey(over)
  local s = { bag = 0, slot = 1, quality = 0, price = 25, count = 1 }
  for k, v in pairs(over or {}) do
    s[k] = v
  end
  return s
end

describe("Junk.IsJunk", function()
  it("sells grey items worth something", function()
    assert.is_true(Junk.IsJunk(grey()))
  end)

  it("keeps anything better than grey, worthless, locked or for a quest", function()
    assert.is_false(Junk.IsJunk(grey({ quality = 1 })))
    assert.is_false(Junk.IsJunk(grey({ price = 0 })))
    assert.is_false(Junk.IsJunk(grey({ locked = true })))
    assert.is_false(Junk.IsJunk(grey({ quest = true })))
  end)
end)

describe("Junk.Pick", function()
  it("adds up the value of every stack", function()
    local picks, value, left = Junk.Pick({ grey({ price = 10, count = 3 }), grey({ quality = 2 }), grey() })
    assert.are.equal(2, #picks)
    assert.are.equal(55, value)
    assert.are.equal(0, left)
  end)

  it("stops at the limit and counts what's left", function()
    local slots = {}
    for i = 1, 15 do
      slots[i] = grey({ slot = i })
    end
    local picks, _, left = Junk.Pick(slots, Junk.BUYBACK)
    assert.are.equal(12, #picks)
    assert.are.equal(3, left)
  end)
end)

describe("Junk.Summary", function()
  it("says nothing when nothing sold", function()
    assert.is_nil(Junk.Summary(0, 0, 0, Format))
  end)

  it("writes what sold and for how much", function()
    assert.are.equal("Sold 7 junk items for 1g 23s.", Junk.Summary(7, 12300, 0, Format))
    assert.are.equal("Sold 1 junk item for 45c.", Junk.Summary(1, 45, 0, Format))
  end)

  it("says when more waits for the next visit", function()
    assert.are.equal(
      "Sold 12 junk items for 3s. 2 more next time you open a vendor, so all of these can be bought back.",
      Junk.Summary(12, 300, 2, Format)
    )
  end)
end)
