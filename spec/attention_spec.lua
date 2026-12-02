local Attention = dofile("Emberkeep/Core/Attention.lua")
local Legacy = dofile("Emberkeep/Core/Legacy.lua")
local Mail = dofile("Emberkeep/Core/Mail.lua")
local Format = dofile("Emberkeep/Core/Format.lua")

local DAY = 86400

describe("Attention.Reasons", function()
  local db = { legacyPool = 16 }

  it("says nothing for an alt with nothing waiting", function()
    local c = { legacySpent = 16 }
    assert.are.same({}, Attention.Reasons(db, c, 1000, Legacy, Mail, Format))
    assert.are.same({}, Attention.Reasons(db, {}, 1000, Legacy, Mail, Format), "never read")
  end)

  it("flags Legacy points to spend", function()
    local c = { legacySpent = 13 }
    assert.are.same({ "3 Legacy points to spend" }, Attention.Reasons(db, c, 1000, Legacy, Mail, Format))
  end)

  it("flags mail within 3 days of expiring first, and not mail further off", function()
    local soon = { items = { { link = "item:1" } }, money = 0, expires = 1000 + 2.5 * DAY }
    local c = { legacySpent = 15, mail = { inbox = { soon }, sent = {}, at = 1000 } }
    assert.are.same(
      { "Mail: 2 days left", "1 Legacy point to spend" },
      Attention.Reasons(db, c, 1000, Legacy, Mail, Format)
    )
    soon.expires = 1000 + 10 * DAY
    assert.are.same({ "1 Legacy point to spend" }, Attention.Reasons(db, c, 1000, Legacy, Mail, Format))
  end)
end)
