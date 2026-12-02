local Attention = dofile("Emberkeep/Core/Attention.lua")
local Legacy = dofile("Emberkeep/Core/Legacy.lua")
local Mail = dofile("Emberkeep/Core/Mail.lua")
local Format = dofile("Emberkeep/Core/Format.lua")

local DAY = 86400

local function inbox(...)
  local mails = {}
  for i, days in ipairs({ ... }) do
    mails[i] = { sender = "A", items = { { link = "item:1" } }, money = 0, expires = 1000 + days * DAY }
  end
  return { inbox = mails, sent = {}, at = 1000 }
end

local function attention(c)
  return Attention.For({ legacyPool = 16 }, c, 1000, Legacy, Mail, Format)
end

describe("Attention.For", function()
  it("has nothing for an alt with nothing waiting", function()
    local a = attention({ legacySpent = 16 })
    assert.is_nil(a.mail)
    assert.is_nil(a.legacy)
    assert.are.same({}, a.reasons)
    assert.are.same({}, attention({}).reasons, "never read")
  end)

  it("counts Legacy points to spend", function()
    local a = attention({ legacySpent = 13 })
    assert.are.equal(3, a.legacy)
    assert.are.same({ "3 Legacy points to spend" }, a.reasons)
  end)

  it("colors mail by its soonest expiry: green, orange within a week, red within 3 days", function()
    assert.are.equal("has", attention({ mail = inbox(20, 25) }).mail.state)
    assert.are.equal("soon", attention({ mail = inbox(5, 25) }).mail.state)
    local a = attention({ mail = inbox(2.5, 25), legacySpent = 15 })
    assert.are.same({ state = "warn", count = 2 }, a.mail)
    assert.are.same({
      "2 mails to collect, 1 expiring within 3 days",
      "Soonest: 2 days left, then it goes back",
      "1 Legacy point to spend",
    }, a.reasons)
  end)

  it("says when the soonest mail is deleted instead of sent back", function()
    local box = inbox(1)
    box.inbox[1].returns = false
    assert.are.equal("Soonest: 1d 0h left, then it's deleted", attention({ mail = box }).reasons[2])
  end)
end)
