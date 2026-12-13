-- Smoke test: Emberkeep_Farm loads in TOC order against the stand-in WoW API,
-- starts a session, reads loot from chat, pauses in a city and saves.
local wow = dofile("spec/support/wow.lua")

describe("Emberkeep_Farm in a stand-in client", function()
  local state, ns, now, resting, afk

  before_each(function()
    state = {
      version = "0.1.0",
      name = "Huntress",
      realm = "",
      level = 28,
      zone = "Hillsbrad Foothills",
      now = 1000,
    }
    now, resting, afk = 1000, false, false
    _G.EmberkeepFarmDB = nil
    wow.install(state)
    _G.time = function()
      return now
    end
    _G.IsResting = function()
      return resting
    end
    _G.UnitIsAFK = function()
      return afk
    end
    _G.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
    _G.YOU_LOOT_MONEY = "You loot %s"
    _G.LOOT_MONEY_SPLIT = "Your share of the loot is %s."
    _G.LOOT_ITEM_SELF = "You receive loot: %s."
    _G.LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
    _G.GOLD_AMOUNT, _G.SILVER_AMOUNT, _G.COPPER_AMOUNT = "%d Gold", "%d Silver", "%d Copper"
    _G.C_Item.GetItemInfo = function(id)
      if id == 2592 then
        return "Wool Cloth", nil, 1, 0, 0, "", "", 20, "", 0, 33
      end
    end
    ns = wow.loadToc("Emberkeep_Farm/Emberkeep_Farm.toc", "Emberkeep_Farm")
    wow.fire("ADDON_LOADED", "Emberkeep_Farm")
    wow.fire("PLAYER_LOGIN")
  end)

  it("starts, counts loot from chat, pauses while resting and saves on stop", function()
    SlashCmdList.EMBERKEEPFARM("start")
    local s = EmberkeepFarmDB.current.Huntress
    assert.is_true(s.running)
    wow.fire("CHAT_MSG_MONEY", "You loot 18 Silver, 40 Copper")
    wow.fire("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:2592::::|h[Wool Cloth]|h|rx3.")
    wow.fire("CHAT_MSG_LOOT", "Jesus receives loot: |cffffffff|Hitem:2592::::|h[Wool Cloth]|h|r.")
    assert.are.equal(1840, s.coin)
    assert.are.equal(99, s.items)
    now = 1600
    resting = true
    wow.fire("PLAYER_UPDATE_RESTING")
    now = 2000
    assert.are.equal(600, ns.Session.Active(s, now))
    SlashCmdList.EMBERKEEPFARM("stop")
    assert.are.equal(1, #EmberkeepFarmDB.sessions)
    assert.are.equal(1939, EmberkeepFarmDB.sessions[1].coin + EmberkeepFarmDB.sessions[1].items)
  end)

  it("waits for item info the client hasn't loaded yet", function()
    SlashCmdList.EMBERKEEPFARM("start")
    wow.fire("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:4306::::|h[Silk Cloth]|h|r.")
    local s = EmberkeepFarmDB.current.Huntress
    assert.are.equal(0, s.items)
    _G.C_Item.GetItemInfo = function()
      return "Silk Cloth", nil, 1, 0, 0, "", "", 20, "", 0, 150
    end
    wow.fire("GET_ITEM_INFO_RECEIVED", 4306)
    assert.are.equal(150, s.items)
  end)

  it("runs every command without errors", function()
    for _, word in ipairs({ "", "", "start", "pause", "pause", "unlock", "lock", "stop", "reset", "help" }) do
      SlashCmdList.EMBERKEEPFARM(word)
    end
    assert.is_nil(EmberkeepFarmDB.current.Huntress)
  end)
end)
