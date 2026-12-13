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

  it("takes back loot you destroy, counted from your bags", function()
    local bags, cursor, onDelete = 3, nil, nil
    _G.C_Item.GetItemCount = function()
      return bags
    end
    _G.GetCursorInfo = function()
      if cursor then
        return "item", cursor
      end
    end
    _G.DeleteCursorItem = function() end
    _G.hooksecurefunc = function(name, fn)
      if name == "DeleteCursorItem" then
        onDelete = fn
      end
    end
    _G.C_Timer = nil -- settle at once
    wow.fire("PLAYER_LOGIN")
    SlashCmdList.EMBERKEEPFARM("start")
    wow.fire("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:2592::::|h[Wool Cloth]|h|rx3.")
    cursor = 2592
    wow.fire("CURSOR_CHANGED")
    cursor, bags = nil, 0
    wow.fire("CURSOR_CHANGED")
    onDelete()
    local s = EmberkeepFarmDB.current.Huntress
    assert.are.equal(0, s.items)
    assert.are.equal(99, s.destroyed)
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

describe("Emberkeep_Farm's tab in Emberkeep's window", function()
  local state, farm, now

  before_each(function()
    state = { version = "0.1.0", name = "Huntress", realm = "", level = 28, zone = "Duskwood", now = 1000 }
    now = 1000
    _G.EmberkeepDB, _G.EmberkeepFarmDB = nil, nil
    wow.install(state)
    _G.time = function()
      return now
    end
    _G.date = function(fmt, at)
      return os.date("!" .. fmt, at)
    end
    _G.UnitIsAFK = function()
      return false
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
    wow.loadToc("Emberkeep/Emberkeep.toc", "Emberkeep")
    farm = wow.loadToc("Emberkeep_Farm/Emberkeep_Farm.toc", "Emberkeep_Farm")
    wow.fire("ADDON_LOADED", "Emberkeep")
    wow.fire("ADDON_LOADED", "Emberkeep_Farm")
    wow.fire("PLAYER_LOGIN")
  end)

  it("adds a Farm tab whose sections draw this session, its loot and saved sessions", function()
    SlashCmdList.EMBERKEEPFARM("start")
    wow.fire("CHAT_MSG_MONEY", "You loot 18 Silver, 40 Copper")
    wow.fire("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:2592::::|h[Wool Cloth]|h|rx3.")
    now = 1900
    farm.FarmTab.Open()
    assert.is_true(EmberkeepAPI.IsShowing("farm_session"))
    EmberkeepAPI.ShowFocus("farm_loot")
    assert.is_true(EmberkeepAPI.IsShowing("farm_loot"))
    SlashCmdList.EMBERKEEPFARM("stop")
    EmberkeepAPI.ShowFocus("farm_sessions")
    assert.is_true(EmberkeepAPI.IsShowing("farm_sessions"))
    EmberkeepAPI.ShowFocus("farm_zones")
    farm.FarmTab.Open()
    assert.is_true(EmberkeepAPI.IsShowing("farm_session"))
  end)
end)
