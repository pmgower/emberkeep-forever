-- Smoke test: the whole addon loads in TOC order against a stand-in WoW API,
-- saves the character on login, and the window and commands run without errors.
local wow = dofile("spec/support/wow.lua")

-- What the recipes page's details panel shows, as one string.
local function recipeDetails(ns)
  local words = {}
  for _, line in ipairs(ns.RecipesView.parts.lines) do
    if line._shown then
      words[#words + 1] = (line.left._text or "") .. " " .. (line.right._text or "")
    end
  end
  return table.concat(words, "\n")
end

describe("the addon in a stand-in client", function()
  local state, ns

  before_each(function()
    state = {
      version = "0.1.0",
      name = "Brakka",
      realm = "Nightfall",
      level = 34,
      money = 421800,
      zone = "Orgrimmar",
      subzone = "Valley of Strength",
      now = 1000,
      xpMax = 10000,
      rested = 2500,
      resting = true,
    }
    _G.EmberkeepDB = nil
    wow.install(state)
    ns = wow.loadToc("Emberkeep/Emberkeep.toc", "Emberkeep")
    wow.fire("ADDON_LOADED", "Emberkeep")
    wow.fire("PLAYER_LOGIN")
  end)

  it("saves the logged-in character", function()
    local c = EmberkeepDB.characters["Brakka-Nightfall"]
    assert.are.equal(34, c.level)
    assert.are.equal("Orgrimmar", c.zone)
    assert.are.equal("Valley of Strength", c.subzone)
    assert.are.equal("v0.1.0", ns.versionText)
  end)

  it(
    "saves the character's rested XP and XP into the level, and keeps it when logout reads XP to level as 0",
    function()
      local r = EmberkeepDB.characters["Brakka-Nightfall"].rest
      assert.are.same({ rested = 2500, xp = 0, xpMax = 10000, resting = true, at = 1000 }, r)
      state.xpMax, state.rested = 0, nil
      wow.fire("PLAYER_LOGOUT")
      assert.are.equal(2500, EmberkeepDB.characters["Brakka-Nightfall"].rest.rested)
    end
  )

  it("says who to play next on login, skipping the character you're on", function()
    -- You're on Brakka, who is full; Quill is next at 60%.
    EmberkeepDB.characters["Brakka-Nightfall"].rest.rested = 15000
    local partly = { rested = 6000, xpMax = 10000, resting = true, at = 1000 }
    EmberkeepDB.characters["Quill-Nightfall"] =
      { name = "Quill", realm = "Nightfall", level = 18, rest = partly }
    state.rested = 15000
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
    local last = DEFAULT_CHAT_FRAME.lines[#DEFAULT_CHAT_FRAME.lines]
    assert.truthy(last and last:find("play next Quill (60% rested)", 1, true), tostring(last))
    local count = #DEFAULT_CHAT_FRAME.lines
    wow.fire("PLAYER_ENTERING_WORLD", false, true) -- a /reload doesn't repeat it
    wow.fire("PLAYER_ENTERING_WORLD", false, false) -- nor does zoning
    assert.are.equal(count, #DEFAULT_CHAT_FRAME.lines)
  end)

  it("opens on the Rested tab with each alt's rested percent", function()
    SlashCmdList.EMBERKEEP("")
    local seen = {}
    for _, f in ipairs(wow.frames) do
      if f._text then
        seen[tostring(f._text)] = true
      end
    end
    assert.is_true(seen["25.0%"], "Brakka's 25% rested should be drawn")
    -- Hovering each row builds its tooltip without an error, full or not.
    EmberkeepDB.characters["Brakka-Nightfall"].rest.rested = 15000
    local hovered = 0
    for _, f in ipairs(wow.frames) do
      if f.key and f._scripts.OnEnter then
        f._scripts.OnEnter(f)
        hovered = hovered + 1
      end
    end
    assert.is_true(hovered > 0)
  end)

  it("names who to play next in the minimap tooltip, not the character you're on", function()
    EmberkeepDB.characters["Brakka-Nightfall"].rest.rested = 15000
    local partly = { rested = 6000, xpMax = 10000, resting = true, at = 1000 }
    EmberkeepDB.characters["Quill-Nightfall"] =
      { name = "Quill", realm = "Nightfall", level = 18, rest = partly }
    local lines = ns.MinimapButton.TooltipLines(EmberkeepDB, 1000)
    assert.truthy(lines[2]:find("Play next: Quill", 1, true), lines[2])
    assert.truthy(lines[3]:find("1 alt full, 1 still resting", 1, true), lines[3])
  end)

  it("doesn't save a rested reading on level-up, when XP to level can be stale", function()
    state.xpMax, state.rested = 12000, 9999
    wow.fire("PLAYER_LEVEL_UP", 35)
    assert.are.equal(10000, EmberkeepDB.characters["Brakka-Nightfall"].rest.xpMax)
  end)

  it("reads the character's own Well Rested rank from whichever Generic tree has it", function()
    _G.Enum = { TraitConfigType = { Generic = 3 } }
    _G.C_Traits = {
      GetConfigsByType = function()
        return { 11, 22 } -- Skyriding first, Legacy second
      end,
      GetNodeInfo = function(config, node)
        if config == 22 then
          return { ID = node, activeRank = 3, currentRank = 5 } -- 2 points not applied
        end
        return { ID = 0, currentRank = 0 }
      end,
    }
    local partly = { rested = 6000, xpMax = 10000, resting = true, at = 1000 }
    EmberkeepDB.characters["Quill-Nightfall"] =
      { name = "Quill", realm = "Nightfall", level = 18, rest = partly, wellRested = 1 }
    EmberkeepDB.characters["Morvain-Nightfall"] =
      { name = "Morvain", realm = "Nightfall", level = 12, rest = partly }
    wow.fire("TRAIT_CONFIG_UPDATED")
    _G.C_Traits, _G.Enum = nil, nil
    assert.are.equal(3, EmberkeepDB.characters["Brakka-Nightfall"].wellRested)
    assert.are.equal(1, EmberkeepDB.characters["Quill-Nightfall"].wellRested, "another alt keeps its own")
    assert.is_nil(EmberkeepDB.wellRested)
    EmberkeepDB.settings.focus = "rested"
    SlashCmdList.EMBERKEEP("")
    local drawn = {}
    for _, f in ipairs(wow.frames) do
      drawn[tostring(f._text)] = true
    end
    assert.is_true(drawn["3 / 5"])
    assert.is_true(drawn["1 / 5"])
    assert.is_true(drawn["|cff8f98a5Not read yet|r"])
    local function shownPips()
      local n = 0
      for _, f in ipairs(wow.frames) do
        if rawget(f, "pip") and f._shown then
          n = n + 1
        end
      end
      return n
    end
    assert.are.equal(10, shownPips(), "five each for the two alts with a rank")
    for _, f in ipairs(wow.frames) do
      if rawget(f, "label") and f.label._text == "Overview" then
        f._scripts.OnClick(f)
      end
    end
    assert.are.equal(0, shownPips())
  end)

  it("reads the rank a moment after entering the world, and not while leaving it", function()
    local rank, later = 0, {}
    _G.C_Traits = {
      GetConfigsByType = function()
        return { 22 }
      end,
      GetNodeInfo = function(_, node)
        return { ID = node, currentRank = rank }
      end,
    }
    _G.C_Timer = {
      After = function(delay, fn)
        later[#later + 1] = { delay = delay, fn = fn }
      end,
    }
    local c = EmberkeepDB.characters["Brakka-Nightfall"]
    c.wellRested = 4
    local function runRankTimers()
      local due = later
      later = {}
      for _, t in ipairs(due) do
        if t.delay == 3 then
          pcall(t.fn)
        end
      end
    end
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
    assert.are.equal(4, c.wellRested, "a 0 from trees that aren't loaded is never saved")
    rank = 2
    runRankTimers()
    assert.are.equal(2, c.wellRested)
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    wow.fire("PLAYER_LEAVING_WORLD")
    rank = 0
    runRankTimers()
    assert.are.equal(2, c.wellRested)
    _G.C_Traits, _G.C_Timer = nil, nil
  end)

  it("saves the character when the game reports no realm name, as WoW Forever does", function()
    state.realm = ""
    EmberkeepDB.characters = {}
    wow.fire("PLAYER_LOGIN")
    local c = EmberkeepDB.characters["Brakka-Forever"]
    assert.is_not_nil(c, "the character should be saved under the fallback realm")
    assert.are.equal(34, c.level)
    assert.is_not_nil(c.rest)
  end)

  it("saves the surname, keys by full name, and moves an entry saved without it", function()
    local old = EmberkeepDB.characters["Brakka-Nightfall"]
    state.surname = "Stonefist"
    wow.fire("PLAYER_LOGIN")
    assert.is_nil(EmberkeepDB.characters["Brakka-Nightfall"])
    local c = EmberkeepDB.characters["Brakka Stonefist-Nightfall"]
    assert.are.equal(old, c, "the earlier entry should move, not be duplicated")
    assert.are.equal("Stonefist", c.surname)
  end)

  it("shows full names, or first names only when that option is on", function()
    state.surname = "Stonefist"
    wow.fire("PLAYER_LOGIN")
    local function drawn(text)
      for _, f in ipairs(wow.frames) do
        if f._text and tostring(f._text):find(text, 1, true) then
          return true
        end
      end
      return false
    end
    SlashCmdList.EMBERKEEP("")
    assert.is_true(drawn("Brakka Stonefist"))
    local firstNames = ns.OptionsPage.controls.hideSurnames
    firstNames:SetChecked(true)
    firstNames._scripts.OnClick(firstNames)
    for _, f in ipairs(wow.frames) do
      if f._text and tostring(f._text):find("Brakka Stonefist", 1, true) then
        f._text = nil -- clear what the first draw left behind
      end
    end
    ns.MainWindow.Render()
    assert.is_false(drawn("Brakka Stonefist"))
    assert.is_true(drawn("Brakka"))
  end)

  it("tells a sleeping bag from an inn by its Resting aura, and follows getting in and out", function()
    state.resting = true
    wow.fire("PLAYER_ENTERING_WORLD", false, true)
    local c = EmberkeepDB.characters["Brakka-Nightfall"]
    assert.are.equal("inn", ns.Rest.Where(c.rest))
    state.buffs = { 16609, 1331671 }
    wow.fire("UNIT_AURA", "player")
    assert.is_true(c.rest.bag)
    local at = c.rest.at
    wow.fire("UNIT_AURA", "player")
    assert.are.equal(at, c.rest.at, "an aura change that isn't the bag saves nothing")
    SlashCmdList.EMBERKEEP("")
    local shown = false
    for _, f in ipairs(wow.frames) do
      if f._text and tostring(f._text):find("Sleeping bag", 1, true) then
        shown = true
      end
    end
    assert.is_true(shown)
    state.buffs = { 16609 }
    wow.fire("UNIT_AURA", "player")
    assert.is_true(c.rest.bag, "logging out sits you up; the bag still counts for a moment")
    wow.fire("PLAYER_LEAVING_WORLD")
    wow.fire("PLAYER_LOGOUT")
    assert.are.equal("bag", ns.Rest.Where(c.rest), "logged out in the bag, saved as the bag")
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    state.now = state.now + ns.Game.BAG_GRACE + 1
    wow.fire("UNIT_AURA", "player")
    assert.is_nil(c.rest.bag, "out of the bag for longer than that: an inn again")
    state.buffs, state.resting = nil, nil
  end)

  it("shows the sleeping bag's XP buff on the Rested tab, but not the Legacy perk", function()
    local perk = { id = 9, name = "Well Rested", duration = 0 }
    local bag = { id = 4242, name = "Well-Rested", count = 3, duration = 7200, expires = 7300 }
    state.uptime, state.buffs, state.resting = 100, { perk, bag }, true
    wow.fire("PLAYER_ENTERING_WORLD", false, true)
    local c = EmberkeepDB.characters["Brakka-Nightfall"]
    assert.are.equal(3, c.bagBuff.stacks)
    assert.are.equal(7200, c.bagBuff.left)
    SlashCmdList.EMBERKEEP("")
    local shown = false
    for _, f in ipairs(wow.frames) do
      if f._shown and f._text == "+3%  2h 0m" then
        shown = true
      end
    end
    assert.is_true(shown)
    SlashCmdList.EMBERKEEP("debug")
    local said = table.concat(DEFAULT_CHAT_FRAME.lines, "\n")
    assert.truthy(said:find("3 stack(s), 7200s left, spell 4242", 1, true), said)
    state.buffs = { perk }
    wow.fire("UNIT_AURA", "player")
    assert.is_nil(c.bagBuff, "the perk never runs out, so it isn't the bag's buff")
    state.buffs, state.uptime, state.resting = nil, nil, nil
  end)

  it("leaves auras alone in combat, where the game hides them, and reads them after", function()
    EmberkeepDB.settings.buffButtons = false -- counts only the Rested tab's reads
    local bag = { id = 429959, name = "Well-Rested", count = 3, duration = 7200, expires = 7300 }
    state.uptime, state.buffs, state.resting = 100, { bag }, true
    wow.fire("PLAYER_ENTERING_WORLD", false, true)
    local c = EmberkeepDB.characters["Brakka-Nightfall"]
    assert.are.equal(3, c.bagBuff.stacks)
    local fighting, asked = true, 0
    _G.InCombatLockdown = function()
      return fighting
    end
    _G.C_UnitAuras = {
      GetBuffDataByIndex = function()
        asked = asked + 1
        error("Auras cannot be accessed when secret while tainted by 'Emberkeep'")
      end,
    }
    local errors = #ns.App.errors
    bag.count = 2
    wow.fire("UNIT_AURA", "player")
    assert.are.equal(0, asked, "not asked in combat")
    assert.are.equal(errors, #ns.App.errors, "no error reported")
    assert.are.equal(3, c.bagBuff.stacks)
    fighting = false
    wow.fire("PLAYER_REGEN_ENABLED")
    assert.are.equal(1, asked, "asked once combat ended")
    assert.are.equal(errors, #ns.App.errors, "a hidden aura still isn't an error")
    assert.are.equal(3, c.bagBuff.stacks, "and doesn't clear what was saved")
    _G.C_UnitAuras = nil
    wow.fire("UNIT_AURA", "player")
    assert.are.equal(2, c.bagBuff.stacks, "read again once the game says")
    _G.InCombatLockdown, state.buffs, state.uptime, state.resting = nil, nil, nil, nil
  end)

  it("reads buffs only while resting, and when resting starts or stops", function()
    local bag = { id = 429959, name = "Well-Rested", count = 1, duration = 7200, expires = 7300 }
    state.uptime, state.buffs, state.resting = 100, { bag }, false
    wow.fire("PLAYER_ENTERING_WORLD", false, true)
    local c = EmberkeepDB.characters["Brakka-Nightfall"]
    assert.are.equal(1, c.bagBuff.stacks, "read on entering the world")
    bag.count = 2
    wow.fire("UNIT_AURA", "player")
    assert.are.equal(1, c.bagBuff.stacks, "out questing: buffs aren't read")
    state.resting = true
    wow.fire("PLAYER_UPDATE_RESTING")
    assert.are.equal(2, c.bagBuff.stacks, "read when resting starts")
    bag.count = 3
    wow.fire("UNIT_AURA", "player")
    assert.are.equal(3, c.bagBuff.stacks, "and as it changes while resting")
    state.buffs, state.uptime, state.resting = nil, nil, nil
  end)

  it("finds the bag buff by its spell ID, and counts stacks from its value", function()
    local auras = {
      { name = "Some Other Buff", spellId = 1, duration = 600, expirationTime = 700 },
      {
        name = "Whatever",
        spellId = 429959,
        applications = 1,
        points = { 2 },
        duration = 7200,
        expirationTime = 7100,
      },
    }
    _G.C_UnitAuras = {
      GetBuffDataByIndex = function(_, i)
        return auras[i]
      end,
    }
    state.uptime = 100
    local buff = ns.Game.BagXpBuff()
    _G.C_UnitAuras, state.uptime = nil, nil
    assert.are.equal(2, buff.stacks, "count said 1, the value says 2%")
    assert.are.equal(7000, buff.left)
    assert.are.equal(429959, buff.spellId)
  end)

  it("asks for the guild roster on entering the world, and saves each member when it arrives", function()
    state.guild = {
      name = "Where's My Pet?",
      members = {
        {
          name = "Jesusalt-Doombringer",
          level = 22,
          class = "Hunter",
          classFile = "HUNTER",
          note = "Jesus alt",
        },
        { name = "Jeffwar", level = 0, class = "Warrior", note = "jeff's alt", officerNote = "Paul alt" },
        { name = "Stranger", level = 40, class = "Mage", online = true },
      },
    }
    state.guild.members[1].offline = { 0, 0, 2, 3 }
    wow.fire("PLAYER_ENTERING_WORLD", true)
    assert.are.equal(1, wow.rosterAsks)
    wow.fire("GUILD_ROSTER_UPDATE")
    local members = EmberkeepDB.guild.members
    local jesus = members["Jesusalt-Doombringer"]
    assert.are.equal("Jesus", jesus.owner)
    assert.are.equal(22, jesus.level)
    assert.are.equal("Where's My Pet?", jesus.guild)
    assert.are.equal(1000 - 2 * 86400 - 3 * 3600, jesus.lastOnline)
    assert.are.equal("Jeff", members.Jeffwar.owner)
    assert.is_nil(members.Jeffwar.level, "a level of 0 isn't saved")
    assert.is_nil(members.Stranger.owner)
    assert.are.equal(1000, members.Stranger.lastOnline)
  end)

  it("reads officer notes only when allowed, and never asks for a roster outside a guild", function()
    wow.fire("PLAYER_ENTERING_WORLD", true)
    assert.are.equal(0, wow.rosterAsks)
    state.guild =
      { name = "G", members = { { name = "Quiet", level = 5, note = "", officerNote = "Paul alt" } } }
    wow.fire("GUILD_ROSTER_UPDATE")
    assert.is_nil(EmberkeepDB.guild.members.Quiet.owner)
    state.officer = true
    wow.fire("GUILD_ROSTER_UPDATE")
    assert.are.equal("Paul", EmberkeepDB.guild.members.Quiet.owner)
  end)

  it("saves friends' levels and lets each alt choose partners on the Party tab", function()
    state.friends = {
      { name = "Shamwow", level = 22, className = "Shaman", connected = true },
      { name = "Bestie", level = 0, className = "Shaman", connected = false },
    }
    state.guild = {
      name = "G",
      members = { { name = "Holypally-Fett", level = 24, class = "Paladin", note = "Jesus alt" } },
    }
    wow.fire("PLAYER_ENTERING_WORLD", true)
    assert.are.equal(1, wow.friendAsks)
    wow.fire("FRIENDLIST_UPDATE")
    wow.fire("GUILD_ROSTER_UPDATE")
    assert.are.equal(22, EmberkeepDB.partners.contacts.shamwow.level)
    SlashCmdList.EMBERKEEP("party")
    assert.is_true(ns.PartyView.IsShown())
    assert.are.equal("Brakka-Nightfall", ns.PartyView.Shown())
    ns.PartyView.Choose("duo", 1)
    assert.are.same({ group = "duo", index = 1 }, ns.PartyView.Choosing())
    ns.PartyView.Confirm("Holypally")
    ns.PartyView.Choose("trio", 2)
    ns.PartyView.Confirm("Shamwow")
    assert.is_nil(ns.PartyView.Choosing())
    assert.are.same(
      { duo = { "Holypally" }, trio = { nil, "Shamwow" } },
      ns.Partners.For(EmberkeepDB.partners, "Brakka-Nightfall")
    )
    ns.PartyView.Choose("trio", 1)
    ns.PartyView.Cancel()
    assert.is_nil(EmberkeepDB.partners.alts["Brakka-Nightfall"].trio[1])
    SlashCmdList.EMBERKEEP("")
    assert.is_false(ns.PartyView.IsShown())
  end)

  describe("junk and consumable macros", function()
    local saved = {}

    before_each(function()
      saved.info, saved.itemInfo, saved.instant =
        C_Container.GetContainerItemInfo, C_Item.GetItemInfo, C_Item.GetItemInfoInstant
      saved.timer, saved.shift = _G.C_Timer, _G.IsShiftKeyDown
      _G.C_Timer = {
        After = function(_, fn)
          fn()
        end,
      }
      -- Bag items carry a quality and a price: { id, name, count, quality, price, minLevel, tip }.
      _G.C_Container.GetContainerItemInfo = function(bag, slot)
        local it = bag == 0 and state.bag and state.bag[slot]
        return it
          and { itemID = it.id, hyperlink = "item:" .. it.id, stackCount = it.count, quality = it.quality }
      end
      local function byId(id)
        for slot = 1, state.bag.size do
          local it = state.bag[slot]
          if it and it.id == tonumber(tostring(id):match("%d+")) then
            return it
          end
        end
      end
      _G.C_Item.GetItemInfo = function(id)
        local it = byId(id)
        if it then
          return it.name, nil, it.quality, nil, it.minLevel or 1, nil, nil, nil, nil, nil, it.price or 0
        end
      end
      _G.C_Item.GetItemInfoInstant = function(id)
        local it = byId(id)
        return it and it.id, nil, nil, "", 134400, it and it.tip and 0 or 15
      end
      _G.C_TooltipInfo = {
        GetItemByID = function(id)
          local it = byId(id)
          local lines = { { leftText = it.name } }
          for _, l in ipairs(it.tip or {}) do
            lines[#lines + 1] = { leftText = l }
          end
          return { lines = lines }
        end,
      }
    end)

    after_each(function()
      _G.C_Container.GetContainerItemInfo, _G.C_Item.GetItemInfo = saved.info, saved.itemInfo
      _G.C_Item.GetItemInfoInstant = saved.instant
      _G.C_Timer, _G.IsShiftKeyDown, _G.C_TooltipInfo = saved.timer, saved.shift, nil
      _G.C_Container.UseContainerItem = nil
      _G.CreateMacro, _G.EditMacro, _G.GetMacroIndexByName, _G.GetMacroBody = nil, nil, nil, nil
      _G.GetNumMacros, _G.UnitPowerMax, _G.InCombatLockdown = nil, nil, nil
    end)

    local function vendorBag()
      state.bag = {
        size = 4,
        [1] = { id = 1, name = "Broken Fang", count = 2, quality = 0, price = 50 },
        [2] = { id = 2, name = "Linen Cloth", count = 1, quality = 1, price = 13 },
        [3] = { id = 3, name = "Torn Hide", count = 1, quality = 0, price = 50 },
      }
    end

    it("sells grey items when a vendor opens, and says what for", function()
      vendorBag()
      local sold = {}
      _G.C_Container.UseContainerItem = function(_, slot)
        sold[#sold + 1] = slot
      end
      wow.fire("MERCHANT_SHOW")
      assert.are.same({ 1, 3 }, sold)
      local last = DEFAULT_CHAT_FRAME.lines[#DEFAULT_CHAT_FRAME.lines]
      assert.truthy(last:find("Sold 2 junk items for 1s 50c.", 1, true))
    end)

    it("keeps them while Shift is held, or with the option off", function()
      vendorBag()
      local sold = 0
      _G.C_Container.UseContainerItem = function()
        sold = sold + 1
      end
      _G.IsShiftKeyDown = function()
        return true
      end
      wow.fire("MERCHANT_SHOW")
      _G.IsShiftKeyDown = saved.shift
      EmberkeepDB.settings.autoSellJunk = false
      wow.fire("MERCHANT_SHOW")
      EmberkeepDB.settings.autoSellJunk = true
      assert.are.equal(0, sold)
    end)

    local function macroClient()
      local macros = {}
      _G.GetMacroIndexByName = function(name)
        for i, m in ipairs(macros) do
          if m.name == name then
            return i
          end
        end
        return 0
      end
      _G.CreateMacro = function(name, icon, body)
        macros[#macros + 1] = { name = name, icon = icon, body = body }
      end
      _G.EditMacro = function(i, name, _, body)
        macros[i].name, macros[i].body = name, body
      end
      _G.GetMacroBody = function(i)
        return macros[i].body
      end
      _G.GetNumMacros = function()
        return #macros, 0
      end
      _G.UnitPowerMax = function()
        return 100
      end
      return macros
    end

    it("keeps food, drink and bandage macros from what's in the bags", function()
      local macros = macroClient()
      state.bag = {
        size = 4,
        [1] = { id = 10, name = "Tough Jerky", count = 5, tip = { "Use: Restores 61 health over 18 sec." } },
        [2] = { id = 11, name = "Ice Cold Milk", count = 5, tip = { "Use: Restores 436 mana over 18 sec." } },
        [3] = { id = 12, name = "Linen Bandage", count = 3, tip = { "Use: Heals 66 damage over 6 sec." } },
      }
      wow.fire("BAG_UPDATE_DELAYED")
      assert.are.equal(3, #macros)
      assert.are.equal("EK Drink", macros[1].name)
      assert.are.equal("#showtooltip\n/use [nocombat] item:11\n/use [nocombat] item:10", macros[1].body)
      assert.are.equal("#showtooltip\n/use [nocombat] item:10", macros[2].body)
      assert.are.equal("#showtooltip\n/use [nochanneling] item:12", macros[3].body)
      local last = DEFAULT_CHAT_FRAME.lines[#DEFAULT_CHAT_FRAME.lines]
      assert.truthy(last:find("Made macros EK Drink, EK Health, EK Bandage.", 1, true))
    end)

    it("reads food again whose Use text hadn't loaded yet", function()
      local macros = macroClient()
      _G.C_Timer = { After = function() end } -- retries are driven by hand here
      local shank = { id = 13, name = "Wild Hog Shank", count = 17, tip = { "Requires Level 25" } }
      state.bag = { size = 4, [1] = shank }
      ns.Macros.Update()
      assert.are.equal("#showtooltip", macros[2].body, "nothing to eat yet")
      shank.tip =
        { "Use: Restores 1,054 health over 27 sec.  Must remain seated while eating.", "Requires Level 25" }
      ns.Macros.Update()
      assert.are.equal("#showtooltip\n/use [nocombat] item:13", macros[2].body)
    end)

    it("reads food again until its well fed sentence loads, so XP food is saved for XP", function()
      macroClient()
      local wolf = {
        id = 2680,
        name = "Spiced Wolf Meat",
        count = 3,
        tip = { "Use: Restores 72 health over 18 sec.  Must remain seated while eating." },
      }
      state.bag = { size = 4, [1] = wolf }
      local first = ns.Items.Consumables()
      assert.is_falsy(first[1] and first[1].wellFed, "half loaded: not well fed yet")
      wolf.tip = {
        "Use: Restores 72 health over 18 sec.  Must remain seated while eating. If you spend"
          .. " at least 10 sec eating, you will become well fed and gain 1 Agility for 15 min."
          .. " Additionally, experience gained from kills is increased by 5%. (1 |4Sec:Sec; Cooldown)",
      }
      local later = ns.Items.Consumables()
      assert.is_true(later[1] and later[1].wellFed, "found once the sentence loads, not kept as plain food")
    end)

    it("reads the drawn tooltip when the tooltip data has no Use text, as on Forever", function()
      local macros = macroClient()
      state.bag = {
        size = 4,
        [1] = { id = 14, name = "Longjaw Mud Snapper", count = 8, tip = { "" } },
      }
      local drawn = {
        "Longjaw Mud Snapper",
        "Use: Restores 664 health over 24 sec.  Must remain seated while eating. You will become "
          .. "well fed. Additionally, experience gained from kills is increased by 5%.",
      }
      local create = _G.CreateFrame
      _G.CreateFrame = function(kind, ...)
        local f = create(kind, ...)
        if kind == "GameTooltip" then
          rawset(f, "NumLines", function()
            return #drawn
          end)
          for i, text in ipairs(drawn) do
            _G["EmberkeepScanTooltipTextLeft" .. i] = {
              GetText = function()
                return text
              end,
            }
          end
        end
        return f
      end
      ns.Macros.Update()
      local foods = ns.Items.WellFedFoods()
      _G.CreateFrame = create
      for i in ipairs(drawn) do
        _G["EmberkeepScanTooltipTextLeft" .. i] = nil
      end
      assert.are.equal("#showtooltip\n/use [nocombat] item:14", macros[2].body)
      assert.are.equal(14, foods[1] and foods[1].id, "and it counts as XP food")
    end)

    it("waits for combat to end before changing them", function()
      local macros = macroClient()
      state.bag = {
        size = 4,
        [1] = { id = 10, name = "Tough Jerky", count = 5, tip = { "Use: Restores 61 health over 18 sec." } },
      }
      _G.InCombatLockdown = function()
        return true
      end
      wow.fire("BAG_UPDATE_DELAYED")
      assert.are.equal(0, #macros)
      _G.InCombatLockdown = function()
        return false
      end
      wow.fire("PLAYER_REGEN_ENABLED")
      assert.are.equal(3, #macros)
    end)
  end)

  describe("the XP bar", function()
    local gameBar

    before_each(function()
      gameBar = CreateFrame("Frame")
      _G.MainStatusTrackingBarContainer = gameBar
      _G.UnitXP = function()
        return 4000
      end
      _G.C_QuestLog = {
        GetNumQuestLogEntries = function()
          return 2
        end,
        GetInfo = function(i)
          return { questID = 100 + i }
        end,
        IsComplete = function(id)
          return id == 101
        end,
      }
      _G.GetQuestLogRewardXP = function(id)
        return id == 101 and 1000 or 500
      end
    end)

    after_each(function()
      _G.MainStatusTrackingBarContainer, _G.UnitXP, _G.C_QuestLog, _G.GetQuestLogRewardXP = nil, nil, nil, nil
    end)

    it("draws XP, rested and quest XP in place of the game's bar", function()
      ns.XpBarUI.Refresh()
      local bar = ns.XpBarUI.Frame()
      assert.is_true(bar:IsShown())
      assert.are.equal("Level 34", bar.left:GetText())
      assert.are.equal("4,000 / 10,000 · 40.0%", bar.middle:GetText())
      assert.are.equal("Rested 25%", bar.right:GetText())
      assert.is_false(gameBar:IsShown(), "the game's bar is hidden")
      local r = ns.Experience.Reading()
      assert.are.same({ 1000, 1, 500, 1 }, { r.done, r.doneCount, r.open, r.openCount })
    end)

    it("shows its tooltip from the bar's left edge, below it when there's no room above", function()
      ns.XpBarUI.Refresh()
      local bar = ns.XpBarUI.Frame()
      bar._scripts.OnEnter(bar)
      assert.are.same({ "BOTTOMLEFT", bar, "TOPLEFT", 0, 4 }, GameTooltip._point)
      -- The bar 100 below the screen's top; a 150-tall tooltip doesn't fit above.
      rawset(bar, "GetTop", function()
        return 900
      end)
      rawset(GameTooltip, "GetHeight", function()
        return 150
      end)
      rawset(UIParent, "GetTop", function()
        return 1000
      end)
      bar._scripts.OnEnter(bar)
      rawset(GameTooltip, "GetHeight", nil)
      rawset(UIParent, "GetTop", nil)
      assert.are.same({ "TOPLEFT", bar, "BOTTOMLEFT", 0, -4 }, GameTooltip._point)
    end)

    it("repaints in the game's classic colors when that option is ticked", function()
      ns.XpBarUI.Refresh()
      assert.is_false(EmberkeepDB.settings.xpBarClassic, "off by default")
      ns.XpBarPage.Set("xpBarClassic", true)
      assert.is_true(ns.XpBarUI.Frame():IsShown())
      ns.XpBarPage.Set("xpBarClassic", false)
      assert.is_true(ns.XpBarUI.Frame():IsShown())
    end)

    it("gives the game's bar back with /emberkeep xpbar, and hides at max level", function()
      ns.XpBarUI.Refresh()
      SlashCmdList.EMBERKEEP("xpbar")
      assert.is_false(EmberkeepDB.settings.xpBar)
      assert.is_false(ns.XpBarUI.Frame():IsShown())
      assert.is_true(gameBar:IsShown(), "the game's bar is back")
      SlashCmdList.EMBERKEEP("xpbar")
      assert.is_true(ns.XpBarUI.Frame():IsShown())
      state.level = 60
      ns.XpBarUI.Refresh()
      assert.is_false(ns.XpBarUI.Frame():IsShown())
      assert.is_true(gameBar:IsShown(), "at max level the game's bar is left alone")
    end)

    it("moves only while unlocked with a right-click, like the buff buttons", function()
      local bar = ns.XpBarUI.Frame()
      local moved = 0
      bar.StartMoving = function()
        moved = moved + 1
      end
      bar._scripts.OnDragStart(bar)
      assert.are.equal(0, moved, "locked: a drag doesn't move it")
      ns.XpBarUI.Mover():Toggle()
      bar._scripts.OnDragStart(bar)
      bar._point = { "BOTTOM", UIParent, "BOTTOM", 10, 140 }
      bar._scripts.OnDragStop(bar)
      assert.are.equal(1, moved)
      assert.are.same({ "BOTTOM", "BOTTOM", 10, 140 }, EmberkeepDB.settings.xpBarPos)
    end)

    it("keeps resizing when the bar shrinks out from under the cursor", function()
      local bar = ns.XpBarUI.Frame()
      local ctrl = _G.IsControlKeyDown
      local held = true
      _G.IsControlKeyDown = function()
        return held
      end
      ns.XpBarUI.Mover():Toggle()
      bar._scripts.OnMouseWheel(bar, -1)
      local catcher = ns.Mover.Resizing()
      assert.is_truthy(catcher, "the screen takes the wheel while Ctrl is held")
      assert.is_true(catcher:IsShown())
      catcher._scripts.OnMouseWheel(catcher, -1)
      assert.are.equal("80%", ns.XpBar.ScaleLabel(EmberkeepDB.settings.xpBarScale))
      held = false
      wow.fire("MODIFIER_STATE_CHANGED", "LCTRL", 0)
      _G.IsControlKeyDown = ctrl
      assert.is_nil(ns.Mover.Resizing(), "letting go of Ctrl hands the wheel back to the camera")
      assert.is_false(catcher:IsShown())
    end)

    it("resizes with Ctrl-scroll or the options, and keeps its place on screen", function()
      local bar = ns.XpBarUI.Frame()
      EmberkeepDB.settings.xpBarPos = { "BOTTOM", "BOTTOM", 100, 200 }
      bar._scripts.OnMouseWheel(bar, 1)
      assert.are.equal(1, EmberkeepDB.settings.xpBarScale, "no Ctrl, no resize")
      local ctrl = _G.IsControlKeyDown
      _G.IsControlKeyDown = function()
        return true
      end
      bar._scripts.OnMouseWheel(bar, 1)
      assert.are.equal(1, EmberkeepDB.settings.xpBarScale, "locked, no resize")
      ns.XpBarUI.Mover():Toggle()
      bar._scripts.OnMouseWheel(bar, 1)
      _G.IsControlKeyDown = ctrl
      assert.are.equal("110%", ns.XpBar.ScaleLabel(EmberkeepDB.settings.xpBarScale))
      assert.are.equal(EmberkeepDB.settings.xpBarScale, bar:GetScale())
      -- Its center stays where it was on screen (600, 400 at 100%).
      local pos = EmberkeepDB.settings.xpBarPos
      assert.are.same({ "BOTTOMLEFT", "BOTTOMLEFT" }, { pos[1], pos[2] })
      local cx = pos[3] + (bar:GetWidth() or 0) / 2
      local cy = pos[4] + (bar:GetHeight() or 0) / 2
      assert.is_true(math.abs(cx * 1.1 - 600) < 0.001 and math.abs(cy * 1.1 - 400) < 0.001)
      ns.XpBarPage.controls.xpBarScale.back._scripts.OnClick()
      ns.XpBarUI.Mover():Toggle()
      assert.are.equal("100%", ns.XpBar.ScaleLabel(EmberkeepDB.settings.xpBarScale))
      SlashCmdList.EMBERKEEP("reset")
      assert.are.equal(1, EmberkeepDB.settings.xpBarScale)
    end)
  end)

  describe("the buff buttons", function()
    local function keys()
      local out = {}
      for _, b in ipairs(ns.BuffBar.Shown()) do
        out[#out + 1] = b.key
      end
      return out
    end

    after_each(function()
      _G.InCombatLockdown, state.buffs, state.uptime = nil, nil, nil
      _G.C_Item.GetItemCount = nil
    end)

    it("offers food and the sleeping bag when their XP buffs are missing", function()
      _G.C_Item.GetItemCount = function(id)
        return id == 211527 and 1 or 0
      end
      state.buffs = {}
      ns.BuffBar.Refresh()
      assert.are.same({ "food", "bag" }, keys())
      local bag = ns.BuffBar.Shown()[2]
      assert.are.same({ type = "item", item = "item:211527" }, bag.action)
      assert.are.equal("0/3", bag.badge)
      assert.is_true(ns.BuffBar.Shown()[1].empty, "no well-fed food in the bags")
    end)

    it("puts the stone you pick on each weapon of a dual wielder, by slot", function()
      local names = {
        [500] = { "Sword", 2, 7, "INVTYPE_WEAPON", 1 },
        [501] = { "Mace", 2, 4, "INVTYPE_WEAPON", 1 },
        [2862] = { "Rough Sharpening Stone", 0, 8, "", 1 },
        [2871] = { "Heavy Sharpening Stone", 0, 8, "", 15 },
        [3239] = { "Rough Weightstone", 0, 8, "", 1 },
      }
      state.worn = { [16] = { id = 500, name = "Sword" }, [17] = { id = 501, name = "Mace" } }
      state.bag = {
        size = 16,
        [1] = { id = 2862, name = "Rough Sharpening Stone", count = 5 },
        [2] = { id = 2871, name = "Heavy Sharpening Stone", count = 2 },
        [3] = { id = 3239, name = "Rough Weightstone", count = 3 },
      }
      local enchants = { false, nil, nil, nil, false, nil }
      local real = {
        info = _G.C_Item.GetItemInfoInstant,
        get = _G.C_Item.GetItemInfo,
        shift = _G.IsShiftKeyDown,
      }
      _G.C_Item.GetItemInfoInstant = function(id)
        local n = names[id]
        return id, nil, nil, n and n[4] or "", 134400, n and n[2], n and n[3]
      end
      _G.C_Item.GetItemInfo = function(id)
        local n = names[id]
        return n and n[1], nil, 1, 15, n and n[5]
      end
      _G.GetWeaponEnchantInfo = function()
        return unpack(enchants, 1, 6)
      end
      state.buffs = {}
      local function weapon(hand)
        for _, b in ipairs(ns.BuffBar.Shown()) do
          if b.key == "weapon-" .. hand then
            return b
          end
        end
      end
      ns.BuffBar.Refresh()
      assert.are.same(
        { type = "macro", macrotext = "/use item:2871\n/use 16" },
        weapon("main").action,
        "the best sharpening stone on the sword"
      )
      assert.are.same(
        { type = "macro", macrotext = "/use item:3239\n/use 17" },
        weapon("off").action,
        "a weightstone on the mace"
      )
      local b
      for _, f in ipairs(wow.frames) do
        local r = rawget(f, "reminder")
        if type(r) == "table" and r.key == "weapon-main" then
          b = f
        end
      end
      assert.are.equal("/use item:2871\n/use 16", b:GetAttribute("macrotext1"))
      _G.IsShiftKeyDown = function()
        return true
      end
      b._scripts.PostClick(b, "RightButton", false)
      _G.IsShiftKeyDown = real.shift
      assert.are.same({ "Main hand: your weapon buff" }, wow.menu.titles)
      wow.menu.buttons["Rough Sharpening Stone (5)"]()
      ns.BuffBar.Refresh()
      assert.are.same("/use item:2862\n/use 16", weapon("main").action.macrotext, "your pick")
      assert.are.same({ main = 2862 }, EmberkeepDB.characters[ns.Game.CurrentKey()].weaponBuffs)
      local pick = ns.OptionsPage.controls.weapon_main
      ns.OptionsPage.Refresh()
      assert.are.equal("Rough Sharpening Stone", pick.value, "the options show the pick")
      enchants = { true, 600000, 0, 1, true, 90000 }
      ns.BuffBar.Refresh()
      assert.is_nil(weapon("main"), "10 minutes left is plenty")
      assert.truthy(weapon("off").tooltip.lines[1]:find("runs out in 1 min", 1, true))
      assert.is_true(ns.BuffBar.Ticking(), "watches the buff count down")
      EmberkeepDB.settings.weaponButtons = false
      ns.BuffBar.Refresh()
      assert.is_nil(weapon("off"), "turned off in the options")
      EmberkeepDB.settings.weaponButtons = true
      EmberkeepDB.characters[ns.Game.CurrentKey()].weaponBuffs = nil
      _G.GetWeaponEnchantInfo, state.worn, state.bag = nil, nil, nil
      _G.C_Item.GetItemInfoInstant, _G.C_Item.GetItemInfo = real.info, real.get
    end)

    it("offers XP food once its tooltip's XP line loads, even after an early read without it", function()
      local wolf = 2680
      local use = "Use: Restores 72 health over 18 sec.  Must remain seated while eating."
      state.bag = { size = 16, [1] = { id = wolf, name = "Spiced Wolf Meat", count = 4 } }
      local real = { info = _G.C_Item.GetItemInfoInstant, get = _G.C_Item.GetItemInfo }
      _G.C_Item.GetItemInfoInstant = function(id)
        return id, nil, nil, "", 133974, 0 -- a consumable
      end
      _G.C_Item.GetItemInfo = function(id)
        return "Spiced Wolf Meat", nil, 1, 15, 5 -- required level 5
      end
      _G.C_TooltipInfo = {
        GetItemByID = function()
          return { lines = { { leftText = "Spiced Wolf Meat" }, { leftText = use } } }
        end,
      }
      state.buffs = {}
      ns.BuffBar.Refresh()
      assert.is_true(ns.BuffBar.Shown()[1].empty, "the XP line hasn't loaded yet")
      use = use
        .. " If you spend at least 10 sec eating, you will become well fed and gain 1 Agility"
        .. " for 15 min. Additionally, experience gained from kills is increased by 5%."
      ns.BuffBar.Refresh()
      local food = ns.BuffBar.Shown()[1]
      assert.is_nil(food.empty, "found on the next look, not kept as a no")
      assert.are.same({ type = "item", item = "item:2680" }, food.action)
      assert.is_true(ns.BuffBar.Ticking(), "keeps looking while food is missing")
      _G.C_TooltipInfo, state.bag = nil, nil
      _G.C_Item.GetItemInfoInstant, _G.C_Item.GetItemInfo = real.info, real.get
    end)

    it(
      "eats the XP food you pick from the Shift-right-click menu or the options, and opens them there",
      function()
        state.bag = {
          size = 16,
          [1] = { id = 2680, name = "Spiced Wolf Meat", count = 4 },
          [2] = { id = 787, name = "Slitherskin Mackerel", count = 9 },
        }
        local names = { [2680] = { "Spiced Wolf Meat", 5 }, [787] = { "Slitherskin Mackerel", 15 } }
        local real =
          { info = _G.C_Item.GetItemInfoInstant, get = _G.C_Item.GetItemInfo, shift = _G.IsShiftKeyDown }
        _G.C_Item.GetItemInfoInstant = function(id)
          return id, nil, nil, "", 133974, 0
        end
        _G.C_Item.GetItemInfo = function(id)
          local n = names[id]
          return n and n[1], nil, 1, 15, n and n[2]
        end
        _G.C_TooltipInfo = {
          GetItemByID = function(id)
            return {
              lines = {
                { leftText = names[id][1] },
                { leftText = "Use: ... Additionally, experience gained from kills is increased by 5%." },
              },
            }
          end,
        }
        state.buffs = {}
        ns.BuffBar.Refresh()
        assert.are.same(
          { type = "item", item = "item:787" },
          ns.BuffBar.Shown()[1].action,
          "Emberkeep's choice"
        )
        local b
        for _, f in ipairs(wow.frames) do
          local r = rawget(f, "reminder")
          if type(r) == "table" and r.key == "food" then
            b = f
          end
        end
        _G.IsShiftKeyDown = function()
          return true
        end
        b._scripts.PostClick(b, "RightButton", false)
        _G.IsShiftKeyDown = real.shift
        assert.is_false(ns.BuffBar.Unlocked(), "Shift-right-click opens the menu, it doesn't unlock")
        assert.are.same({ "Your XP food" }, wow.menu.titles)
        assert.truthy(wow.menu.buttons["Emberkeep options"], "the options are a click away")
        wow.menu.buttons["Spiced Wolf Meat (4)"]()
        ns.BuffBar.Refresh()
        local food = ns.BuffBar.Shown()[1]
        assert.are.same({ type = "item", item = "item:2680" }, food.action, "your pick")
        assert.are.equal(2680, EmberkeepDB.characters[ns.Game.CurrentKey()].xpFood, "kept for this character")
        state.bag[1] = nil
        ns.BuffBar.Refresh()
        food = ns.BuffBar.Shown()[1]
        assert.are.same(
          { type = "item", item = "item:787" },
          food.action,
          "the next one when your pick runs out"
        )
        assert.truthy(food.tooltip.lines[2]:find("has run out", 1, true))
        local pick = ns.OptionsPage.controls.xpFood
        ns.OptionsPage.Refresh()
        assert.are.equal("Spiced Wolf Meat (none left)", pick.value, "the options show the pick")
        pick.button._scripts.OnClick(pick.button)
        assert.truthy(wow.menu.buttons["Emberkeep chooses"], "a dropdown of the choices")
        assert.truthy(wow.menu.buttons["* Spiced Wolf Meat (0)"], "your pick, marked")
        wow.menu.buttons["Slitherskin Mackerel (9)"]()
        assert.are.equal("Slitherskin Mackerel", pick.value)
        assert.are.equal(787, EmberkeepDB.characters[ns.Game.CurrentKey()].xpFood)
        pick.button._scripts.OnClick(pick.button)
        wow.menu.buttons["Emberkeep chooses"]()
        assert.is_nil(EmberkeepDB.characters[ns.Game.CurrentKey()].xpFood)
        EmberkeepDB.characters[ns.Game.CurrentKey()].xpFood = nil
        _G.C_TooltipInfo, state.bag = nil, nil
        _G.C_Item.GetItemInfoInstant, _G.C_Item.GetItemInfo = real.info, real.get
      end
    )

    it("drops a button once its buff is on, and has none at max level", function()
      _G.C_Item.GetItemCount = function(id)
        return id == 211527 and 1 or 0
      end
      state.uptime = 100
      state.buffs = {
        { id = 19705, name = "Well Fed", duration = 900, expires = 1000 },
        { id = 429959, name = "Well-Rested", count = 3, duration = 7200, expires = 7300 },
      }
      ns.BuffBar.Refresh()
      assert.are.same({}, keys())
      state.buffs, state.level = {}, 60
      ns.BuffBar.Refresh()
      assert.are.same({}, keys())
      state.level = 34
    end)

    it("offers a warrior Battle Shout once they know it, and not while it's on", function()
      state.buffs = { { id = 19705, name = "Well Fed", duration = 900, expires = 1000 } }
      ns.BuffBar.Refresh()
      assert.are.same({}, keys(), "a spell the warrior doesn't know isn't offered")
      _G.C_Spell = {
        GetSpellInfo = function(name)
          if name == "Battle Shout" then
            return { name = name, iconID = 132333, spellID = 6673 }
          end
        end,
      }
      wow.fire("SPELLS_CHANGED")
      ns.BuffBar.Refresh()
      assert.are.same({ "battleShout" }, keys())
      assert.are.same(
        { type = "spell", spell = "Battle Shout", unit = "player" },
        ns.BuffBar.Shown()[1].action
      )
      table.insert(state.buffs, { id = 6673, name = "Battle Shout", duration = 120, expires = 200 })
      wow.fire("UNIT_AURA", "player")
      ns.BuffBar.Refresh()
      assert.are.same({}, keys())
      EmberkeepDB.settings.classBuffButtons = false
      state.buffs = { state.buffs[1] }
      ns.BuffBar.Refresh()
      assert.are.same({}, keys(), "turned off in the options")
      _G.C_Spell = nil
    end)

    it("offers to ask a party mage for Arcane Intellect, and whispers their full name once", function()
      state.buffs = { { id = 19705, name = "Well Fed", duration = 900, expires = 1000 } }
      local real = { UnitName = _G.UnitName, UnitClass = _G.UnitClass }
      local whispers = {}
      _G.UnitExists = function(u)
        return u == "party1"
      end
      _G.UnitName = function(u)
        if u == "party1" then
          return "Frosty", "Rime" -- Forever: the surname comes where a realm would
        end
        return real.UnitName(u)
      end
      _G.UnitClass = function(u)
        if u == "party1" then
          return "Mage", "MAGE"
        end
        return "Hunter", "HUNTER"
      end
      _G.SendChatMessage = function(text, kind, _, to)
        whispers[#whispers + 1] = { text, kind, to }
      end
      local near = false
      _G.UnitIsVisible = function()
        return true
      end
      _G.UnitInRange = function()
        return near, true
      end
      ns.BuffBar.Refresh()
      assert.are.same({}, keys(), "not while the mage is out of range")
      near = true
      ns.BuffBar.Refresh()
      assert.are.same({ "ask-intellect" }, keys())
      local b
      for _, f in ipairs(wow.frames) do
        local r = rawget(f, "reminder")
        if type(r) == "table" and r.key == "ask-intellect" then
          b = f
        end
      end
      b._scripts.PostClick(b, "LeftButton", false)
      assert.are.same(
        { { ns.ClassBuffs.AskText("intellect"), "WHISPER", "Frosty-Rime" } },
        whispers,
        "a whisper to the first name alone finds nobody on Forever"
      )
      ns.BuffBar.Refresh()
      assert.are.same({}, keys(), "not asked again straight away")
      ns.AskBuffButtons.Forget()
      _G.UnitIsVisible, _G.UnitInRange = nil, nil
      _G.UnitExists, _G.SendChatMessage = nil, nil
      _G.UnitName, _G.UnitClass = real.UnitName, real.UnitClass
    end)

    it("asks a party paladin for the blessing that fits a rogue, naming it", function()
      state.buffs = { { id = 19705, name = "Well Fed", duration = 900, expires = 1000 } }
      local real = { UnitName = _G.UnitName, UnitClass = _G.UnitClass }
      local whispers = {}
      _G.UnitExists = function(u)
        return u == "party1"
      end
      _G.UnitName = function(u)
        if u == "party1" then
          return "Tus", "Praytell"
        end
        return real.UnitName(u)
      end
      _G.UnitClass = function(u)
        if u == "party1" then
          return "Paladin", "PALADIN"
        end
        return "Rogue", "ROGUE"
      end
      _G.SendChatMessage = function(text, kind, _, to)
        whispers[#whispers + 1] = { text, kind, to }
      end
      _G.UnitIsVisible = function()
        return true
      end
      ns.BuffBar.Refresh()
      local b
      for _, f in ipairs(wow.frames) do
        local r = rawget(f, "reminder")
        if type(r) == "table" and r.key == "ask-blessing-Tus" then
          b = f
        end
      end
      assert.truthy(b, "an ask for Tus's blessing")
      assert.truthy(tostring(rawget(b, "reminder").icon):find("FistOfJustice"), "with Might's icon")
      b._scripts.PostClick(b, "LeftButton", false)
      assert.are.same({ { ns.ClassBuffs.AskText("blessing", "Might"), "WHISPER", "Tus-Praytell" } }, whispers)
      ns.AskBuffButtons.Forget()
      ns.BuffBar.Refresh()
      local shift = _G.IsShiftKeyDown
      _G.IsShiftKeyDown = function()
        return true
      end
      b._scripts.PostClick(b, "RightButton", false)
      _G.IsShiftKeyDown = shift
      assert.are.same("Your blessing priority", wow.menu.titles[1])
      assert.are.same("1. Blessing of Might", wow.menu.titles[2], "a rogue's class order to start")
      local order = ns.OptionsPage.controls.blessingOrder
      ns.OptionsPage.Refresh()
      order.rows[2].up._scripts.OnClick(order.rows[2].up)
      assert.are.equal("Kings", order.value[1], "moved up on the options page")
      assert.are.equal(
        "Kings",
        EmberkeepDB.characters[ns.Game.CurrentKey()].blessingOrder[1],
        "kept for this character"
      )
      ns.BuffBar.Refresh()
      assert.are.equal(
        "Ask for Blessing of Kings",
        rawget(b, "reminder").tooltip.title,
        "asks for the new top one"
      )
      wow.menu.buttons["Change the order"]()
      assert.are.equal(7, wow.settings.opened, "opens the options")
      order.reset._scripts.OnClick(order.reset)
      assert.is_nil(EmberkeepDB.characters[ns.Game.CurrentKey()].blessingOrder, "back to the class's order")
      -- In a raid, Tus is raid2 and the player is raid1.
      _G.IsInRaid = function()
        return true
      end
      _G.GetNumGroupMembers = function()
        return 2
      end
      _G.UnitIsUnit = function(a, b2)
        return a == "raid1" and b2 == "player"
      end
      _G.UnitExists = function(u)
        return u == "raid2"
      end
      local realName = _G.UnitName
      _G.UnitName = function(u)
        if u == "raid2" then
          return "Tus", "Praytell"
        end
        return realName(u)
      end
      local realClass = _G.UnitClass
      _G.UnitClass = function(u)
        if u == "raid2" then
          return "Paladin", "PALADIN"
        end
        return realClass(u)
      end
      ns.BuffBar.Refresh()
      local found = false
      for _, shown in ipairs(ns.BuffBar.Shown()) do
        found = found or shown.key == "ask-blessing-Tus"
      end
      assert.is_true(found, "a raid paladin is asked too")
      _G.IsInRaid, _G.GetNumGroupMembers, _G.UnitIsUnit, _G.UnitIsVisible = nil, nil, nil, nil
      _G.UnitExists, _G.SendChatMessage = nil, nil
      _G.UnitName, _G.UnitClass = real.UnitName, real.UnitClass
    end)

    it("unlocks on right-click so a drag moves the row, and locks again in combat", function()
      state.buffs = {}
      ns.BuffBar.Refresh()
      local b
      for _, f in ipairs(wow.frames) do
        if rawget(f, "reminder") then
          b = f
        end
      end
      assert.is_false(ns.BuffBar.Unlocked())
      b._scripts.PostClick(b, "RightButton", false)
      assert.is_true(ns.BuffBar.Unlocked(), "right-click unlocks")
      b._scripts.PostClick(b, "RightButton", false)
      assert.is_false(ns.BuffBar.Unlocked(), "and locks again")
      b._scripts.PostClick(b, "RightButton", false)
      wow.fire("PLAYER_REGEN_DISABLED")
      assert.is_false(ns.BuffBar.Unlocked(), "combat locks it")
      wow.fire("PLAYER_REGEN_ENABLED")
      ns.BuffBar.SetScale(1.37)
      assert.are.equal(1.4, EmberkeepDB.settings.buffBarScale)
      ns.BuffBar.SetScale(9)
      assert.are.equal(2, EmberkeepDB.settings.buffBarScale, "no bigger than double")
      ns.BuffBar.Reset()
      assert.is_nil(EmberkeepDB.settings.buffBarScale)
    end)

    it("leaves the buttons alone in combat, and turns off with /emberkeep buffs", function()
      state.buffs = {}
      ns.BuffBar.Refresh()
      assert.are.same({ "food" }, keys())
      _G.InCombatLockdown = function()
        return true
      end
      wow.fire("PLAYER_REGEN_DISABLED")
      _G.C_Item.GetItemCount = function()
        return 1
      end
      ns.BuffBar.Refresh()
      assert.are.same({ "food" }, keys(), "not redrawn in combat")
      _G.InCombatLockdown = nil
      SlashCmdList.EMBERKEEP("buffs")
      assert.is_false(EmberkeepDB.settings.buffButtons)
      assert.are.same({}, keys())
      SlashCmdList.EMBERKEEP("buffs")
      assert.are.same({ "food", "bag" }, keys())
    end)
  end)

  it("puts the account's gold total on its own row with no character name", function()
    EmberkeepDB.characters["Quill-Nightfall"] =
      { name = "Quill", realm = "Nightfall", level = 18, money = 10000 }
    EmberkeepDB.settings.focus = "overview"
    SlashCmdList.EMBERKEEP("")
    local total = false
    for _, f in ipairs(wow.frames) do
      if f._text and tostring(f._text):find("All characters", 1, true) then
        total = true
      end
      if f._text and tostring(f._text):find("alts", 1, true) then
        assert.is_nil(tostring(f._text):find("g", 1, true) and tostring(f._text):find("|cffffd100", 1, true))
      end
    end
    assert.is_true(total)
  end)

  it("keeps saved data when logout reads come back empty", function()
    state.level, state.money, state.zone = 0, 0, ""
    wow.fire("PLAYER_LOGOUT")
    local c = EmberkeepDB.characters["Brakka-Nightfall"]
    assert.are.equal(34, c.level)
    assert.are.equal(421800, c.money)
  end)

  it("opens and closes the window with /emberkeep, and refreshes it while open", function()
    assert.is_false(ns.MainWindow.IsShown())
    EmberkeepDB.settings.focus = "overview" -- the gold column is on Overview
    SlashCmdList.EMBERKEEP("")
    assert.is_true(ns.MainWindow.IsShown())
    state.money = 12345678
    wow.fire("PLAYER_MONEY")
    local seen = false
    for _, f in ipairs(wow.frames) do
      if f._text and tostring(f._text):find("1,234g", 1, true) then
        seen = true
      end
    end
    assert.is_true(seen, "the new gold total should be drawn in the open window")
    SlashCmdList.EMBERKEEP("")
    assert.is_false(ns.MainWindow.IsShown())
  end)

  it("saves the new level from PLAYER_LEVEL_UP even if the game still reports the old one", function()
    wow.fire("PLAYER_LEVEL_UP", 35)
    assert.are.equal(35, EmberkeepDB.characters["Brakka-Nightfall"].level)
  end)

  it("keeps the level gained this session when logout reports the login level", function()
    -- Seen in game on a ding to 21: PLAYER_LEVEL_UP while the game still says
    -- 20, later reads say 21, then the logout read says 20 again.
    state.level = 34
    wow.fire("PLAYER_LEVEL_UP", 35)
    state.level = 35
    wow.fire("PLAYER_XP_UPDATE", "player")
    state.level = 34
    wow.fire("PLAYER_LOGOUT")
    assert.are.equal(35, EmberkeepDB.characters["Brakka-Nightfall"].level)
  end)

  it("does not save a value the client hides from addons", function()
    state.zone = "Hidden"
    state.secret = "Hidden"
    wow.fire("ZONE_CHANGED_NEW_AREA")
    assert.are.equal("Orgrimmar", EmberkeepDB.characters["Brakka-Nightfall"].zone)
  end)

  it("shows the minimap button and hides it when the option is off", function()
    local button = wow.icons.Emberkeep
    assert.is_true(button.shown)
    EmberkeepDB.settings.minimapButton = false
    ns.MinimapButton.Apply(EmberkeepDB)
    assert.is_false(button.shown)
    assert.is_true(button.db.hide)
  end)

  it("opens the window from a minimap left-click", function()
    wow.icons.Emberkeep.obj.OnClick(nil, "LeftButton")
    assert.is_true(ns.MainWindow.IsShown())
  end)

  it("builds the options page and applies a changed color scheme and scale", function()
    assert.are.equal("Emberkeep", wow.settings.name)
    assert.is_not_nil(wow.settings.pages.Emberkeep, "its own page, not shared Settings controls")
    local controls = ns.OptionsPage.controls
    local boxes = {
      "minimapButton",
      "loginHint",
      "hideSurnames",
      "locked",
      "errorPrompt",
      "mailWarning",
      "cooldownAlerts",
      "legacyPopup",
    }
    for _, key in ipairs(boxes) do
      assert.is_true(controls[key]:GetChecked() == (EmberkeepDB.settings[key] == true), key)
    end
    SlashCmdList.EMBERKEEP("")
    controls.theme.button._scripts.OnClick(controls.theme.button)
    assert.truthy(wow.menu.buttons["* Pheubar Dusk"], "a dropdown, the current scheme marked")
    wow.menu.buttons["Deepwater"]()
    assert.are.equal("deepwater", ns.Window.Current().key)
    assert.are.equal("Deepwater", controls.theme.value)
    controls.scale.button._scripts.OnClick(controls.scale.button)
    wow.menu.buttons["150%"]()
    assert.are.equal(1.5, EmberkeepDB.settings.scale)
    assert.are.equal("150%", controls.scale.value)
    local scaled
    for _, f in ipairs(wow.frames) do
      if f._scale == 1.5 then
        scaled = f
      end
    end
    assert.is_not_nil(scaled, "the window should take the new scale")
    -- Centre 600,400 at scale 1 is 400,266.7 at scale 1.5: same spot on screen.
    assert.are.equal("CENTER", scaled._point[1])
    assert.are.equal(400, scaled._point[4])
    wow.fire("PLAYER_MONEY")
    SlashCmdList.EMBERKEEP("options")
    assert.are.equal(7, wow.settings.opened)
  end)

  -- The Characters page: one row per saved character, with Remove.
  local function charactersPage()
    local page = wow.settings.pages.Characters
    assert.is_not_nil(page, "the Characters page should be registered")
    page._scripts.OnShow(page)
    local rows = {}
    for _, f in ipairs(wow.frames) do
      if f._text == "Remove" then
        rows[#rows + 1] = f
      end
    end
    return rows
  end

  it("lists saved characters on a Characters page, each with Remove", function()
    EmberkeepDB.characters["Quill-Nightfall"] =
      { name = "Quill", realm = "Nightfall", level = 18, lastSeen = 1000 }
    local buttons = charactersPage()
    assert.are.equal(2, #buttons) -- Brakka (34) first, then Quill (18)
    assert.is_true(buttons[1]._disabled, "you can't remove the character you're on")
    assert.is_false(buttons[2]._disabled)
    buttons[2]._scripts.OnClick(buttons[2])
    assert.is_nil(EmberkeepDB.characters["Quill-Nightfall"])
    local last = DEFAULT_CHAT_FRAME.lines[#DEFAULT_CHAT_FRAME.lines]
    assert.truthy(last:find("removed Quill", 1, true), last)
  end)

  it("removes a character from the window's right-click menu", function()
    EmberkeepDB.characters["Quill-Nightfall"] =
      { name = "Quill", realm = "Nightfall", level = 18, lastSeen = 1000 }
    EmberkeepDB.settings.focus = "overview"
    SlashCmdList.EMBERKEEP("")
    local quillRow, brakkaRow
    for _, f in ipairs(wow.frames) do
      if f.key == "Quill-Nightfall" and f._scripts.OnClick then
        quillRow = f
      elseif f.key == "Brakka-Nightfall" and f._scripts.OnClick then
        brakkaRow = f
      end
    end
    brakkaRow._scripts.OnClick(brakkaRow, "RightButton")
    assert.is_nil(wow.menu.buttons.Remove, "no Remove for the character you're on")
    quillRow._scripts.OnClick(quillRow, "LeftButton")
    assert.are.equal(brakkaRow, wow.menu.owner, "left-click opens no menu")
    quillRow._scripts.OnClick(quillRow, "RightButton")
    assert.are.same({ "Quill" }, wow.menu.titles)
    wow.menu.buttons.Remove()
    assert.is_nil(EmberkeepDB.characters["Quill-Nightfall"])
  end)

  it("lists saved characters on the Characters options page the first time it shows", function()
    local page = wow.settings.pages.Characters
    assert.is_false(page:IsShown(), "starts hidden, so the Settings window's first showing fires OnShow")
    page._scripts.OnShow(page)
    local names = {}
    for _, f in ipairs(wow.frames) do
      local name = rawget(f, "name")
      if type(name) == "table" and name._shown ~= false and name._text then
        names[#names + 1] = name._text
      end
    end
    assert.truthy(#names > 0, "a row for each saved character")
  end)

  it("gives the buff bar its own options page", function()
    assert.is_not_nil(wow.settings.pages["Buff bar"])
    assert.truthy(ns.OptionsPage.controls.foodButton, "with the buff options on it")
    assert.truthy(ns.OptionsPage.controls.xpFood, "and the XP food to eat")
  end)

  it("won't remove the logged-in character", function()
    assert.is_false(ns.CharactersPage.Remove("Brakka-Nightfall"))
    assert.is_not_nil(EmberkeepDB.characters["Brakka-Nightfall"])
  end)

  it("asks for /played once a session without printing it, and keeps the answer", function()
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
    wow.fire("PLAYER_ENTERING_WORLD", false, false) -- zoning doesn't ask again
    assert.are.equal(1, wow.playedRequests)
    assert.is_false(_G.ChatFrame1:IsEventRegistered("TIME_PLAYED_MSG"), "chat shouldn't print our answer")
    wow.fire("TIME_PLAYED_MSG", 7200, 600)
    assert.is_true(_G.ChatFrame1:IsEventRegistered("TIME_PLAYED_MSG"), "chat should hear /played again")
    local c = EmberkeepDB.characters["Brakka-Nightfall"]
    assert.are.same({ total = 7200, at = 1000 }, c.played)
    state.now = 1600
    wow.fire("PLAYER_LOGOUT")
    assert.are.same({ total = 7800, at = 1600 }, c.played)
  end)

  it("shows time played on the Overview tab", function()
    EmberkeepDB.characters["Brakka-Nightfall"].played = { total = 90000, at = 400 }
    EmberkeepDB.settings.focus = "overview"
    SlashCmdList.EMBERKEEP("")
    local drawn = 0
    for _, f in ipairs(wow.frames) do
      if f._text == "1d 1h" then
        drawn = drawn + 1 -- 90000s plus the 600s since, on the character you're on
      end
    end
    assert.are.equal(2, drawn, "Brakka's row and the All characters total")
  end)

  it("saves the recipes when a profession window opens, and shows them on the recipes page", function()
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
    state.trade = {
      name = "Alchemy",
      line = 171,
      categories = { [5] = "Potions" },
      recipes = {
        { id = 1, name = "Minor Healing Potion", learned = true, categoryID = 5 },
        { id = 2, name = "Swiftness Potion", learned = false, categoryID = 5 },
        { id = 3, name = "Rough Arrow", learned = true, profession = "Engineering" }, -- a stray
      },
    }
    wow.fire("TRADE_SKILL_SHOW")
    local c = EmberkeepDB.characters["Brakka-Nightfall"]
    assert.are.same(
      { 1 },
      (function()
        local ids = {}
        for id in pairs(c.recipes.Alchemy.list) do
          ids[#ids + 1] = id
        end
        return ids
      end)()
    )
    assert.are.equal("Potions", c.recipes.Alchemy.list[1].category)
    -- Learning one adds it; closing the window and an empty list keep them.
    state.trade.recipes[2].learned = true
    wow.fire("NEW_RECIPE_LEARNED", 2)
    assert.are.equal("Swiftness Potion", c.recipes.Alchemy.list[2].name)
    wow.fire("TRADE_SKILL_CLOSE")
    state.trade = nil
    wow.fire("TRADE_SKILL_LIST_UPDATE")
    assert.is_not_nil(c.recipes.Alchemy.list[1])
    ns.MainWindow.ShowRecipes("Brakka-Nightfall", "Alchemy")
    local drawn = {}
    for _, f in ipairs(wow.frames) do
      if f._shown and type(f._text) == "string" then
        drawn[#drawn + 1] = f._text
      end
    end
    assert.truthy(table.concat(drawn, "\n"):find("Minor Healing Potion", 1, true))
    ns.MainWindow.ShowRecipes("Brakka-Nightfall", "Tailoring")
    local message = ns.RecipesView.parts.view.message
    assert.is_true(message._shown)
    assert.truthy(message._text:find("Recipes not read yet", 1, true), "one never read says so")
    -- The Professions tab marks a skill whose recipes are saved with a book.
    c.professions = {
      at = 1000,
      skills = {
        Alchemy = { name = "Alchemy", skill = 50, max = 75 },
        Cooking = { name = "Cooking", skill = 10, max = 75 },
      },
    }
    ns.MainWindow.ShowFocus("professions")
    local alchemy, cooking
    for _, f in ipairs(wow.frames) do
      local text = rawget(f, "_text")
      if type(text) == "string" and f._shown then
        alchemy = alchemy or (text:find("^50/75") and text)
        cooking = cooking or (text:find("^10/75") and text)
      end
    end
    assert.truthy(alchemy and alchemy:find("INV_Misc_Book_09", 1, true), tostring(alchemy))
    assert.are.equal("10/75", cooking)
    -- A gathering skill has no recipes, so clicking it does nothing special.
    c.professions.skills.Herbalism = { name = "Herbalism", skill = 30, max = 75 }
    c.recipes.Herbalism = { at = 1000, list = { [7] = { name = "Find Herbs" } } } -- saved by mistake
    SlashCmdList.EMBERKEEP("")
    SlashCmdList.EMBERKEEP("")
    local rows = 0
    for _, f in ipairs(wow.frames) do
      local profs = rawget(f, "profs")
      if type(profs) == "table" and f._shown then
        rows = rows + 1
        for _, key in pairs(profs) do
          assert.are_not.equal("Herbalism", key)
        end
      end
    end
    assert.truthy(rows > 0, "the rows know which cells open recipes")
    for _, f in ipairs(wow.frames) do
      local text = rawget(f, "_text")
      if type(text) == "string" and text:find("^30/75") then
        assert.are.equal("30/75", text, "no book on a gathering skill")
      end
    end
  end)

  it("shows how many of a recipe an alt can make, and the reagents on hover", function()
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
    state.trade = {
      name = "Alchemy",
      line = 171,
      categories = { [5] = "Potions" },
      recipes = {
        { id = 1, name = "Minor Healing Potion", learned = true, categoryID = 5, reagents = { { 2447, 1 } } },
      },
    }
    wow.fire("TRADE_SKILL_SHOW")
    local c = EmberkeepDB.characters["Brakka-Nightfall"]
    assert.are.same({ { item = 2447, count = 1 } }, c.recipes.Alchemy.list[1].reagents)
    c.bags = { items = { { link = "|Hitem:2447::|h[Peacebloom]|h", count = 4 } } }
    c.bank = { items = { { link = "|Hitem:2447::|h[Peacebloom]|h", count = 3 } } }
    ns.MainWindow.ShowRecipes("Brakka-Nightfall", "Alchemy")
    local row
    for _, f in ipairs(wow.frames) do
      if rawget(f, "recipe") and rawget(f, "count") and f._shown then
        row = f
      end
    end
    assert.are.equal("|cff40c0404|r|cff8f98a5 +3 bank|r", row.count._text)
    local lines = recipeDetails(ns)
    assert.truthy(lines:find("7/1", 1, true), lines)
    assert.truthy(lines:find("Can make 4 from the bags, 7 with the bank", 1, true), lines)
  end)

  it("saves what a transmute locks, from the cast and the game's time left", function()
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
    state.trade = {
      name = "Alchemy",
      line = 171,
      recipes = {
        { id = 17187, name = "Transmute: Arcanite", learned = true },
        { id = 17561, name = "Transmute: Earth to Water", learned = true },
      },
    }
    wow.fire("TRADE_SKILL_SHOW")
    local c = EmberkeepDB.characters["Brakka-Nightfall"]
    assert.is_nil(c.cooldowns, "nothing running yet")
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 133) -- not a recipe
    state.cooldowns = { [17187] = 169200, [17561] = 169200 }
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", 17187)
    assert.are.equal(1000 + 169200, c.cooldowns.transmute.readyAt)
    assert.are.equal(17187, c.cooldowns.transmute.made)
    -- With the window closed the game may say nothing; what's saved stays.
    state.cooldowns, state.trade = nil, nil
    wow.fire("PLAYER_ENTERING_WORLD", false, true)
    assert.are.equal(1000 + 169200, c.cooldowns.transmute.readyAt)
  end)

  describe("the profession cooldown chat lines", function()
    local later
    before_each(function()
      later = {}
      _G.C_Timer = {
        After = function(delay, fn)
          later[#later + 1] = { delay = delay, fn = fn }
        end,
      }
      EmberkeepDB.characters["Eiskalt-Nightfall"] = {
        name = "Eiskalt",
        level = 60,
        professions = { at = 1, skills = { Tailoring = { name = "Tailoring", skill = 300, max = 300 } } },
        recipes = { Tailoring = { at = 1, list = { [18560] = { name = "Mooncloth" } } } },
      }
    end)
    after_each(function()
      _G.C_Timer = nil
    end)

    local function run(delay)
      local due = later
      later = {}
      for _, t in ipairs(due) do
        if t.delay == delay then
          t.fn()
        else
          later[#later + 1] = t
        end
      end
    end
    local function said(text)
      local n = 0
      for _, line in ipairs(DEFAULT_CHAT_FRAME.lines) do
        n = n + (line:find(text, 1, true) and 1 or 0)
      end
      return n
    end

    it("names who is ready at login, unless turned off", function()
      EmberkeepDB.settings.cooldownAlerts = false
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      run(5)
      assert.are.equal(0, said("cooldown"))
      EmberkeepDB.settings.cooldownAlerts = true
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      run(5)
      assert.are.equal(1, said("1 cooldown ready: Eiskalt Mooncloth."))
    end)

    it("says once when an alt's comes ready while you play", function()
      EmberkeepDB.characters["Eiskalt-Nightfall"].cooldowns =
        { ["recipe:18560"] = { readyAt = state.now + 600, total = 342000, profession = "Tailoring" } }
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      wow.fire("PLAYER_ENTERING_WORLD", false, false) -- zoning starts the wait again
      state.now = state.now + 601
      run(601)
      assert.are.equal(1, said("Eiskalt can make Mooncloth again."))
      ns.App.CooldownsReady()
      assert.are.equal(1, said("Eiskalt can make Mooncloth again."))
    end)
  end)

  it("on the Professions tab, lights and opens only the skill under the mouse", function()
    local chars = EmberkeepDB.characters
    local skills = function(alch)
      return {
        at = 1000,
        skills = { Alchemy = alch, Herbalism = { name = "Herbalism", skill = 30, max = 75 } },
      }
    end
    chars["Brakka-Nightfall"].professions = skills({ name = "Alchemy", skill = 50, max = 75 })
    chars["Quill-Nightfall"] = {
      name = "Quill",
      realm = "Nightfall",
      level = 18,
      professions = skills({ name = "Alchemy", skill = 9, max = 75 }),
    }
    EmberkeepDB.settings.focus = "professions"
    SlashCmdList.EMBERKEEP("")
    -- The row buttons, and where the Alchemy and Herbalism columns are.
    local rows = {}
    for _, f in ipairs(wow.frames) do
      local profs = rawget(f, "profs")
      if type(profs) == "table" and f._shown and next(profs) then
        rows[#rows + 1] = f
      end
    end
    assert.are.equal(2, #rows)
    local alchemyCol, herbCol
    for col, key in pairs(rows[1].profs) do
      if key == "Alchemy" then
        alchemyCol = col
      end
    end
    assert.is_nil(next(rows[1].profs, next(rows[1].profs)), "only Alchemy opens recipes, not Herbalism")
    local columns = ns.Professions.Columns({ chars["Brakka-Nightfall"] })
    for i, c in ipairs(columns) do
      if c.key == "Herbalism" then
        herbCol = i + 2 -- after Character and Lvl
      end
    end
    local cursorX = 0
    _G.GetCursorPosition = function()
      return cursorX, 0
    end
    local function over(col)
      local e = rows[1].edges[col]
      cursorX = e[1] + 2
    end
    local mine, other = rows[1], rows[2]

    -- Over Alchemy: that cell lights up, the row light goes out, the tooltip
    -- says only what a click does, and no other row lights up.
    over(alchemyCol)
    mine._scripts.OnEnter(mine)
    mine._scripts.OnUpdate(mine)
    other._scripts.OnUpdate(other)
    assert.is_true(mine.cellLight._shown)
    assert.is_false(other.cellLight._shown == true, "the same column on another row stays dark")
    assert.are.equal(0, rawget(mine.rowLight, "_alpha"))
    local lines = table.concat(GameTooltip._lines, "\n")
    assert.truthy(lines:find("Click to see the recipes", 1, true), lines)
    assert.falsy(lines:find("open their character", 1, true), lines)
    mine._scripts.OnClick(mine, "LeftButton")
    assert.is_true(ns.MainWindow.IsShowing("recipes"))
    local key, shown = ns.RecipesView.Shown()
    assert.are.equal("Brakka-Nightfall", key)
    assert.are.equal("Alchemy", shown)

    -- Over Herbalism: no cell light, and a click opens the character instead.
    ns.MainWindow.GoBack()
    assert.is_true(ns.MainWindow.IsShowing("professions"))
    over(herbCol)
    mine._scripts.OnLeave(mine) -- the row hid under the mouse, and came back
    mine._scripts.OnEnter(mine)
    mine._scripts.OnUpdate(mine)
    assert.is_false(mine.cellLight._shown)
    lines = table.concat(GameTooltip._lines, "\n")
    assert.truthy(lines:find("Click to open their character", 1, true), lines)
    assert.falsy(lines:find("see the recipes", 1, true), lines)
    mine._scripts.OnClick(mine, "LeftButton")
    assert.is_false(ns.MainWindow.IsShowing("recipes"))
    assert.are.equal(mine.key, ns.CharacterView.Key())

    -- Leaving the row puts its light out.
    over(alchemyCol)
    mine._scripts.OnUpdate(mine)
    mine._scripts.OnLeave(mine)
    assert.is_false(mine.cellLight._shown)
  end)

  it("won't forget the character you're logged in on", function()
    SlashCmdList.EMBERKEEP("forget Brakka")
    assert.is_not_nil(EmberkeepDB.characters["Brakka-Nightfall"])
  end)

  it("answers version, remove (by its old name, forget) and reset", function()
    EmberkeepDB.characters["Quill-Nightfall"] = { name = "Quill", realm = "Nightfall", level = 18 }
    SlashCmdList.EMBERKEEP("")
    SlashCmdList.EMBERKEEP("version")
    SlashCmdList.EMBERKEEP("forget quill")
    SlashCmdList.EMBERKEEP("reset")
    SlashCmdList.EMBERKEEP("nonsense")
    local lines = DEFAULT_CHAT_FRAME.lines
    assert.truthy(lines[1]:find("Emberkeep:|r version 0.1.0", 1, true), lines[1])
    assert.truthy(lines[2]:find("removed 1", 1, true))
    assert.is_nil(EmberkeepDB.characters["Quill-Nightfall"])
  end)

  describe("the Character tab", function()
    after_each(function()
      _G.C_Timer, _G.C_Bank = nil, nil
      if _G.Enum then
        _G.Enum.PlayerInteractionType, _G.Enum.BankType = nil, nil
      end
    end)

    local function drawn(text)
      for _, f in ipairs(wow.frames) do
        if f._shown and f._text and tostring(f._text):find(text, 1, true) then
          return true
        end
      end
      return false
    end
    local function row(key)
      for _, f in ipairs(wow.frames) do
        if rawget(f, "key") == key and f._scripts.OnClick then
          return f
        end
      end
    end
    local function click(key)
      local r = row(key)
      r._scripts.OnClick(r, "LeftButton")
    end

    before_each(function()
      state.worn = { [1] = { id = 10, name = "Old Cap", level = 12, quality = 1 } }
      wow.fire("PLAYER_EQUIPMENT_CHANGED", 1, false)
      EmberkeepDB.characters["Quill-Nightfall"] =
        { name = "Quill", realm = "Nightfall", level = 18, lastSeen = 1000 }
      EmberkeepDB.settings.focus = "overview"
      SlashCmdList.EMBERKEEP("")
    end)

    it("saves worn gear, and keeps it when a reading comes back empty", function()
      local gear = EmberkeepDB.characters["Brakka-Nightfall"].gear
      assert.truthy(gear.slots[1]:find("[Old Cap]", 1, true))
      state.worn = {}
      wow.fire("PLAYER_EQUIPMENT_CHANGED", 1, true)
      wow.fire("PLAYER_LOGOUT")
      assert.are.equal(gear, EmberkeepDB.characters["Brakka-Nightfall"].gear)
    end)

    it("keeps the link when the game hasn't loaded it yet", function()
      local saved = EmberkeepDB.characters["Brakka-Nightfall"].gear.slots[1]
      state.unloaded = true
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      assert.are.equal(saved, EmberkeepDB.characters["Brakka-Nightfall"].gear.slots[1])
    end)

    -- The doll's slot holding an item, by part of its link.
    local function slot(name)
      for _, f in ipairs(wow.frames) do
        if rawget(f, "link") and rawget(f, "flag") and tostring(f.link):find(name, 1, true) then
          return f
        end
      end
    end

    it("opens the Character tab on a clicked row, with its gear on the doll", function()
      click("Brakka-Nightfall")
      assert.are.equal("character", EmberkeepDB.settings.focus)
      assert.are.equal("Brakka-Nightfall", ns.CharacterView.Key())
      assert.is_true(ns.CharacterView.IsShown())
      assert.truthy(slot("Old Cap"), "the cap is on the doll")
      assert.is_true(slot("Old Cap").flag._shown, "marked as outleveled")
      assert.is_true(drawn("16 empty slots, 1 outleveled"))
      SlashCmdList.EMBERKEEP("")
      assert.is_nil(ns.CharacterView.Key())
      assert.is_false(ns.CharacterView.IsShown())
    end)

    it("steps through the alts in row order, and says when no gear is saved", function()
      click("Brakka-Nightfall")
      ns.CharacterView.Step(1)
      assert.are.equal("Quill-Nightfall", ns.CharacterView.Key())
      assert.is_true(drawn("No gear saved yet"))
      ns.CharacterView.Step(1)
      assert.are.equal("Brakka-Nightfall", ns.CharacterView.Key())
    end)

    it("lists the alts down the left, and shows the one clicked", function()
      EmberkeepDB.legacyPool = 16
      EmberkeepDB.characters["Quill-Nightfall"].legacySpent = 13
      click("Brakka-Nightfall")
      local quill
      for _, f in ipairs(wow.frames) do
        if rawget(f, "entry") and f._shown and f.key == "Quill-Nightfall" then
          quill = f
        end
      end
      assert.truthy(quill, "Quill is in the list")
      assert.are.equal("3", quill.badge._text, "Legacy points to spend")
      assert.is_false(quill.icon._shown, "no mail, no mail icon")
      quill._scripts.OnEnter(quill)
      local tip = table.concat(GameTooltip._lines or {}, " | ")
      assert.truthy(tip:find("3 Legacy points to spend", 1, true), tip)
      quill._scripts.OnClick(quill, "LeftButton")
      assert.are.equal("Quill-Nightfall", ns.CharacterView.Key())
    end)

    it("pins the alt you're on at the top as a Playing now card, open by default", function()
      ns.MainWindow.ShowFocus("character")
      assert.are.equal("Brakka-Nightfall", ns.CharacterView.Key())
      assert.are.equal("Brakka-Nightfall", ns.MainWindow.AltKeys()[1])
      local brakka, quill = row("Brakka-Nightfall"), row("Quill-Nightfall")
      assert.are.equal("Playing now", brakka.tag._text)
      assert.truthy(tostring(brakka.sub._text):match("^%d+ "), "level, race and class under the name")
      assert.are.equal("", quill.tag._text, "the others are plain rows")
      assert.are.equal("18", quill.note._text)
      assert.is_true(drawn("Levelling"))
    end)

    it("links an item on shift-click, and does nothing on a plain click", function()
      click("Brakka-Nightfall")
      for _, f in ipairs(wow.frames) do
        if rawget(f, "link") then
          f._scripts.OnEnter(f)
          f._scripts.OnClick(f)
          state.shift = true
          f._scripts.OnClick(f)
        end
      end
      assert.are.equal(1, #wow.linked)
    end)

    it(
      "shows the real model of the character you're on, and a dressed one or the crest for others",
      function()
        local function kind(k)
          for _, f in ipairs(wow.frames) do
            if f._kind == k then
              return f
            end
          end
        end
        local function crest()
          for _, f in ipairs(wow.frames) do
            if rawget(f, "race") and rawget(f, "icon") then
              return f
            end
          end
        end
        click("Brakka-Nightfall")
        assert.is_true(kind("PlayerModel")._shown, "the real model")
        assert.is_false(crest()._shown)
        assert.are.equal(2, EmberkeepDB.characters["Brakka-Nightfall"].raceId, "race id saved at login")
        assert.are.equal(2, EmberkeepDB.characters["Brakka-Nightfall"].sex)

        ns.CharacterView.Step(1) -- Quill, never seen since race and sex were saved
        assert.is_true(crest()._shown)
        assert.is_true(drawn("Log in on Quill once"), "what one login adds")
        assert.is_true(drawn("their face and zone map, gear, bags and professions"))
        assert.is_true(drawn("Gold"), "what is known instead")

        local quill = EmberkeepDB.characters["Quill-Nightfall"]
        quill.raceId, quill.sex = 4, 3
        ns.MainWindow.Render()
        assert.is_true(kind("DressUpModel")._shown, "a model of their race and sex")
        assert.is_false(kind("PlayerModel")._shown)
        assert.is_false(crest()._shown)

        EmberkeepDB.settings.characterModels = false
        ns.MainWindow.Render()
        assert.is_true(crest()._shown, "the crest when models are off")
        assert.is_false(drawn("to show their model"))

        EmberkeepDB.settings.characterModels = true
        quill.raceId = 5 -- a new look to build
        local model = kind("DressUpModel")
        rawset(model, "SetCustomRace", false) -- as on Forever
        ns.MainWindow.Render()
        assert.is_true(crest()._shown, "the crest where race can't change")
        assert.is_true(drawn("to see their model"))
        assert.is_true(drawn("Last seen"), "their card")
        assert.is_true(drawn("Level " .. quill.level), "their level on the card")
        rawset(model, "SetCustomRace", nil)

        quill.raceId = 6 -- a new look to build
        rawset(model, "SetCustomRace", function()
          error("not on this client")
        end)
        ns.MainWindow.Render()
        assert.is_true(crest()._shown, "the crest when the client refuses")
        assert.is_true(drawn("show their model here"), "says why")
      end
    )

    it("widens the alt list with the window so longer names fit", function()
      ns.MainWindow.ShowFocus("character")
      local side, frame
      for _, f in ipairs(wow.frames) do
        if rawget(f, "edge") and rawget(f, "list") and rawget(f, "scroll") then
          side = f
        end
        if f._scripts.OnDragStart and f._scripts.OnSizeChanged then
          frame = f
        end
      end
      frame:SetSize(1000, 600)
      ns.MainWindow.Render()
      assert.are.equal(200, side._w)
      frame:SetSize(680, 510)
      ns.MainWindow.Render()
      assert.are.equal(136, side._w)
      ns.MainWindow.ShowFocus("overview")
      assert.are.equal(132, side._w, "the Roster's list keeps its width")
    end)

    it("names a profession's rank and next rank when its icon is hovered", function()
      EmberkeepDB.characters["Quill-Nightfall"].professions =
        { skills = { Mining = { name = "Mining", skill = 150, max = 150 } }, at = 1 }
      EmberkeepDB.characters["Quill-Nightfall"].zone = "Elwynn Forest"
      click("Quill-Nightfall")
      local hit
      for _, f in ipairs(wow.frames) do
        if rawget(f, "prof") and f._shown then
          hit = f
        end
      end
      assert.truthy(hit, "a hover spot on the strip, under the card too")
      hit._scripts.OnEnter(hit)
      local tip = table.concat(GameTooltip._lines or {}, " | ")
      assert.truthy(tip:find("Journeyman", 1, true), tip)
      assert.truthy(tip:find("Skill 150 of 150", 1, true), tip)
      assert.truthy(tip:find("train Expert to go up to 225", 1, true), tip)
      assert.is_true(drawn("Elwynn Forest"), "the zone top right")
    end)

    it("goes back to the character you're on when the alt it shows is removed", function()
      click("Quill-Nightfall")
      ns.CharactersPage.Remove("Quill-Nightfall")
      assert.are.equal("Brakka-Nightfall", ns.CharacterView.Key())
    end)

    it("redraws when an item loads, but not when a load fails", function()
      click("Brakka-Nightfall")
      state.worn[1].level = 33
      wow.fire("GET_ITEM_INFO_RECEIVED", 10, false)
      assert.are_not.equal(33, slot("Old Cap").level._text)
      wow.fire("GET_ITEM_INFO_RECEIVED", 10, true)
      assert.are.equal(33, slot("Old Cap").level._text)
    end)

    it("opens from a button on the game's Character window, and closes from it", function()
      SlashCmdList.EMBERKEEP("") -- close it
      local before = #wow.frames
      local charFrame = _G.CreateFrame("Frame")
      charFrame.NineSlice = {
        GetFrameLevel = function()
          return 500
        end,
      }
      _G.CharacterFrame = charFrame
      wow.fire("ADDON_LOADED", "Blizzard_SomethingElse")
      wow.fire("ADDON_LOADED", "Blizzard_Another")
      local made = {}
      for i = before + 2, #wow.frames do
        if wow.frames[i]._kind == "Button" then
          made[#made + 1] = wow.frames[i]
        end
      end
      _G.CharacterFrame = nil
      assert.are.equal(1, #made, "one button, however many addons load")
      assert.is_true(made[1]._level > 500, "above the window's border")
      made[1]._scripts.OnEnter(made[1])
      made[1]._scripts.OnClick(made[1])
      assert.is_true(ns.MainWindow.IsShown())
      assert.are.equal("Brakka-Nightfall", ns.CharacterView.Key())
      made[1]._scripts.OnClick(made[1])
      assert.is_false(ns.MainWindow.IsShown())
    end)

    it("shows bags on their own tab, and keeps the tab while stepping between alts", function()
      state.bag = { size = 16, [1] = { id = 50, name = "Linen", count = 187 } }
      state.quiver = { size = 8, [1] = { id = 60, name = "Arrow", count = 200 } }
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      wow.fire("BAG_UPDATE_DELAYED")
      click("Brakka-Nightfall")
      for _, f in ipairs(wow.frames) do
        if rawget(f, "label") and f.label._text == "Bags" then
          f._scripts.OnClick(f)
        end
      end
      assert.is_true(drawn("15 of 16 slots free"))
      local function shownLinks()
        local n = 0
        for _, f in ipairs(wow.frames) do
          if f._shown and rawget(f, "link") and rawget(f, "count") then
            n = n + 1
          end
        end
        return n
      end
      assert.is_true(drawn("187"))
      assert.are.equal(2, shownLinks(), "the quiver's arrows are listed, its slots aren't counted")
      ns.CharacterView.Step(1)
      assert.is_true(drawn("No bags saved yet"))
      assert.are.equal(0, shownLinks())
      ns.CharacterView.Step(1)
      state.bag[2] = { id = 51, name = "Wool", count = 4 }
      wow.fire("BAG_UPDATE_DELAYED")
      assert.is_true(drawn("14 of 16 slots free"), "the open panel follows the bags")
    end)

    it("saves the bank only while it's open, and shows it on its own tab", function()
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      state.bank = { size = 28, [1] = { id = 70, name = "Wool", count = 19 } }
      wow.fire("BAG_UPDATE_DELAYED")
      local c = EmberkeepDB.characters["Brakka-Nightfall"]
      assert.is_nil(c.bank, "the bank can't be read from out here")
      wow.fire("BANKFRAME_OPENED")
      assert.are.equal(28, c.bank.total)
      assert.truthy(c.bank.items[1].link:find("[Wool]", 1, true))
      state.bank[2] = { id = 71, name = "Silk", count = 3 }
      wow.fire("BAG_UPDATE_DELAYED")
      assert.are.equal(2, #c.bank.items)
      wow.fire("BANKFRAME_CLOSED")
      state.bank = { size = 28 }
      wow.fire("BAG_UPDATE_DELAYED")
      assert.are.equal(2, #c.bank.items, "closed: kept as it was")
      click("Brakka-Nightfall")
      for _, f in ipairs(wow.frames) do
        if rawget(f, "label") and f.label._text == "Bank" then
          f._scripts.OnClick(f)
        end
      end
      assert.is_true(drawn("26 of 28 slots free"))
      assert.is_true(drawn("19"))
      ns.CharacterView.Step(1)
      assert.is_true(drawn("No bank saved yet"))
      assert.is_true(drawn("Open the bank once on them to save it."))
    end)

    it("reads the bank a moment after it opens, again for moves inside it, and keeps a full one", function()
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      local later = {}
      _G.C_Timer = {
        After = function(_, fn)
          later[#later + 1] = fn
        end,
      }
      local function run()
        local due = later
        later = {}
        for _, fn in ipairs(due) do
          fn()
        end
      end
      local c = EmberkeepDB.characters["Brakka-Nightfall"]
      state.bank = { size = 28, [1] = { id = 70, name = "Wool", count = 19 } }
      wow.fire("BANKFRAME_OPENED")
      assert.is_nil(c.bank, "not before the bank has loaded")
      run()
      assert.are.equal(1, #c.bank.items)
      state.bank[2] = { id = 71, name = "Silk", count = 3 }
      wow.fire("PLAYERBANKSLOTS_CHANGED", 2)
      run()
      assert.are.equal(2, #c.bank.items)
      -- A bought tab that still has no slots: part of the bank isn't loaded.
      _G.Enum.BankType = { Character = 0 }
      _G.C_Bank = {
        FetchPurchasedBankTabIDs = function()
          return { 6, 7 }
        end,
      }
      state.bank = { size = 28 }
      wow.fire("PLAYERBANKSLOTS_CHANGED", 1)
      run()
      assert.are.equal(2, #c.bank.items, "an incomplete read doesn't replace it")
      _G.C_Bank, _G.Enum.BankType = nil, nil
      wow.fire("BANKFRAME_CLOSED")
      run()
      _G.C_Timer = nil
    end)

    it("reads the bank from the banker interaction too, but not other ones", function()
      _G.Enum.PlayerInteractionType = { Banker = 8, Merchant = 5 }
      wow.install(state)
      ns = wow.loadToc("Emberkeep/Emberkeep.toc", "Emberkeep")
      wow.fire("ADDON_LOADED", "Emberkeep")
      wow.fire("PLAYER_LOGIN")
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      state.bank = { size = 28, [1] = { id = 70, name = "Wool", count = 19 } }
      wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 5)
      local c = EmberkeepDB.characters["Brakka-Nightfall"]
      assert.is_nil(c.bank)
      wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 8)
      assert.are.equal(28, c.bank.total)
      wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 5) -- a merchant closing
      state.bank[2] = { id = 71, name = "Silk", count = 3 }
      wow.fire("BAG_UPDATE_DELAYED")
      assert.are.equal(2, #c.bank.items, "still open")
      wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 8)
      state.bank = { size = 28 }
      wow.fire("BAG_UPDATE_DELAYED")
      assert.are.equal(2, #c.bank.items, "closed by the banker's hide")
      state.bank[1] = { id = 70, name = "Wool", count = 19 }
      state.bank[2] = { id = 71, name = "Silk", count = 3 }
      wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 8)
      wow.fire("PLAYER_LEAVING_WORLD")
      state.bank = { size = 28 }
      wow.fire("PLAYER_ENTERING_WORLD", false, false)
      wow.fire("BAG_UPDATE_DELAYED")
      assert.are.equal(2, #c.bank.items, "leaving the world closes it")
    end)

    it("doesn't read bags while zoning or logging out", function()
      state.bag = { size = 16, [1] = { id = 50, name = "Linen", count = 18 } }
      wow.fire("BAG_UPDATE_DELAYED")
      assert.is_nil(EmberkeepDB.characters["Brakka-Nightfall"].bags, "not before entering the world")
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      local saved = EmberkeepDB.characters["Brakka-Nightfall"].bags
      wow.fire("PLAYER_LEAVING_WORLD")
      state.bag = { size = 16 }
      wow.fire("BAG_UPDATE_DELAYED")
      assert.are.equal(saved, EmberkeepDB.characters["Brakka-Nightfall"].bags)
      wow.fire("PLAYER_ENTERING_WORLD", false, false)
      assert.are.equal(16, EmberkeepDB.characters["Brakka-Nightfall"].bags.free)
    end)

    it("reads bags once for changes close together, and again for a missing link", function()
      EmberkeepDB.settings.buffButtons = false -- counts only the alt panel's reads
      EmberkeepDB.settings.consumableMacros = false
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      local later = {}
      _G.C_Timer = {
        After = function(_, fn)
          later[#later + 1] = fn
        end,
      }
      state.unloaded = true
      state.bag = { size = 16, [1] = { id = 50, name = "Linen", count = 18 } }
      wow.fire("BAG_UPDATE_DELAYED")
      wow.fire("BAG_UPDATE_DELAYED")
      assert.are.equal(1, #later)
      later[1]()
      local c = EmberkeepDB.characters["Brakka-Nightfall"]
      assert.are.equal("item:50", c.bags.items[1].link)
      state.unloaded = false
      later[2]()
      _G.C_Timer = nil
      assert.truthy(c.bags.items[1].link:find("[Linen]", 1, true))
      assert.are.equal(2, #later)
    end)

    it("reads again until every link has loaded", function()
      local later = {}
      _G.C_Timer = {
        After = function(_, fn)
          later[#later + 1] = fn
        end,
      }
      state.worn = { [1] = { id = 11, name = "New Cap", level = 30, quality = 2 } }
      state.unloaded = true
      wow.fire("PLAYER_EQUIPMENT_CHANGED", 1, false)
      local c = EmberkeepDB.characters["Brakka-Nightfall"]
      assert.are.equal("item:11", c.gear.slots[1])
      state.unloaded = false
      later[1]()
      _G.C_Timer = nil
      assert.truthy(c.gear.slots[1]:find("[New Cap]", 1, true))
      assert.are.equal(1, #later, "nothing left to read again")
    end)
  end)

  describe("mail", function()
    local function drawn(text)
      for _, f in ipairs(wow.frames) do
        if f._shown and f._text and tostring(f._text):find(text, 1, true) then
          return true
        end
      end
      return false
    end

    before_each(function()
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      EmberkeepDB.characters["Quill-Nightfall"] = { name = "Quill", realm = "Nightfall", level = 18 }
      local cloth = { { id = 2589, name = "Linen Cloth", count = 20 } }
      state.inbox = {
        { sender = "Auction House", subject = "Expired", days = 2, returned = true, items = cloth },
        { sender = "Gamon", subject = "Loan", days = 9, money = 50000 },
        { sender = "Magtoor", subject = "Hey", days = 12 },
      }
      state.inboxTotal = nil
    end)

    it("saves mail with items or gold only while the mailbox is open", function()
      local c = EmberkeepDB.characters["Brakka-Nightfall"]
      wow.fire("MAIL_INBOX_UPDATE")
      assert.is_nil(c.mail, "not without the mailbox open")
      wow.fire("MAIL_SHOW")
      wow.fire("MAIL_INBOX_UPDATE")
      assert.are.equal(2, #c.mail.inbox)
      assert.is_false(c.mail.inbox[1].returns, "returned once already: deleted next time")
      state.inbox[1].returned, state.inbox[1].canReply = false, false
      wow.fire("MAIL_INBOX_UPDATE")
      assert.is_false(c.mail.inbox[1].returns, "from a mailbox that takes no reply: deleted")
      state.inbox[1].returned, state.inbox[1].canReply = false, true
      wow.fire("MAIL_INBOX_UPDATE")
      assert.is_true(c.mail.inbox[1].returns, "from a player: goes back")
      wow.fire("MAIL_CLOSED")
      state.inbox = {}
      wow.fire("MAIL_INBOX_UPDATE")
      assert.are.equal(2, #c.mail.inbox)
    end)

    it("adds mail you send to an alt, once it has gone", function()
      state.outgoing = { { id = 2589, name = "Linen Cloth", count = 5 } }
      wow.hooks.SendMail("quill")
      local quill = EmberkeepDB.characters["Quill-Nightfall"]
      assert.is_nil(quill.mail, "not until it has gone")
      wow.fire("MAIL_SEND_SUCCESS")
      assert.are.equal(1, #quill.mail.sent)
      assert.are.equal("Brakka", quill.mail.sent[1].from)
      wow.hooks.SendMail("Quill")
      wow.fire("MAIL_FAILED")
      wow.fire("MAIL_SEND_SUCCESS")
      assert.are.equal(1, #quill.mail.sent, "a failed send adds nothing")
      wow.hooks.SendMail("Somebody Else")
      wow.fire("MAIL_SEND_SUCCESS")
      assert.are.equal(1, #quill.mail.sent)
    end)

    it("shows the Mail tab and a Mail column on Overview, soonest first", function()
      wow.fire("MAIL_SHOW")
      wow.fire("MAIL_INBOX_UPDATE")
      EmberkeepDB.settings.focus = "overview"
      SlashCmdList.EMBERKEEP("")
      assert.is_true(drawn("|cffff60602d|r"), "Brakka's mail expires in 2 days")
      for _, f in ipairs(wow.frames) do
        if rawget(f, "key") == "Brakka-Nightfall" and f._scripts.OnClick then
          f._scripts.OnClick(f, "LeftButton")
        end
      end
      for _, f in ipairs(wow.frames) do
        if rawget(f, "label") and f.label._text == "Mail" then
          f._scripts.OnClick(f)
        end
      end
      assert.are.equal("mail", EmberkeepDB.settings.panelTab)
      assert.is_true(drawn("2 mails to collect, 1 expiring within 3 days"))
      for _, f in ipairs(wow.frames) do
        if rawget(f, "entry") and f._shown and f.key == "Brakka-Nightfall" then
          assert.is_true(f.icon._shown, "a mail icon beside Brakka")
          f._scripts.OnEnter(f)
        end
      end
      local listTip = table.concat(GameTooltip._lines or {}, " | ")
      assert.truthy(listTip:find("Soonest: 2 days left, then it's deleted", 1, true), listTip)
      assert.is_true(drawn("Auction House"))
      assert.is_true(drawn("2 days left, deleted"))
      for _, f in ipairs(wow.frames) do
        if rawget(f, "mail") and f._shown and f.mail.sender == "Auction House" then
          f._scripts.OnEnter(f)
        end
      end
      local tip = table.concat(GameTooltip._lines or {}, " | ")
      assert.truthy(tip:find("From Auction House", 1, true), tip)
      assert.truthy(tip:find("Linen Cloth", 1, true), tip)
      assert.truthy(tip:find("x20", 1, true), tip)
      assert.truthy(tip:find("then it's deleted", 1, true), tip)
      ns.CharacterView.Step(1)
      assert.is_true(drawn("No mail saved yet"))
    end)

    it("reads the inbox again while the game is still loading it", function()
      local later = {}
      _G.C_Timer = {
        After = function(_, fn)
          later[#later + 1] = fn
        end,
      }
      local full = state.inbox
      state.inbox, state.inboxTotal = {}, 3
      wow.fire("MAIL_SHOW")
      wow.fire("MAIL_INBOX_UPDATE")
      wow.fire("MAIL_INBOX_UPDATE")
      assert.are.equal(1, #later, "one read for updates close together")
      later[1]()
      local c = EmberkeepDB.characters["Brakka-Nightfall"]
      assert.is_nil(c.mail, "not an empty read while the game says there's mail")
      state.inbox, state.inboxTotal = full, nil
      later[2]()
      _G.C_Timer = nil
      assert.are.equal(2, #c.mail.inbox)
    end)

    it("adds mail you send back to the alt who sent it, once it has gone", function()
      local ore = { { id = 2770, name = "Ore", count = 8 } }
      state.inbox[2] = { sender = "Quill", subject = "Ore", days = 6, items = ore }
      wow.fire("MAIL_SHOW")
      wow.hooks.ReturnInboxItem(2)
      local quill = EmberkeepDB.characters["Quill-Nightfall"]
      wow.fire("MAIL_SEND_SUCCESS")
      assert.is_nil(quill.mail, "a send back is confirmed by MAIL_SUCCESS")
      wow.fire("MAIL_SUCCESS")
      assert.are.equal(1, #quill.mail.sent)
      local back = ns.Mail.View(quill, ns.Game.Now()).rows[1]
      assert.are.equal("Sent back by you", back.subject)
      assert.is_false(back.returns, "sent back once: deleted when it runs out")
      wow.fire("MAIL_SUCCESS")
      assert.are.equal(1, #quill.mail.sent, "taking an item later adds nothing")
      wow.hooks.ReturnInboxItem(2)
      wow.fire("MAIL_CLOSED")
      wow.fire("MAIL_SUCCESS")
      assert.are.equal(1, #quill.mail.sent, "forgotten when the mailbox closes")
      wow.hooks.ReturnInboxItem(3) -- from someone else
      wow.fire("MAIL_SUCCESS")
      assert.are.equal(1, #quill.mail.sent)
    end)

    it("ignores the realm when names are unique across the region", function()
      EmberkeepDB.characters["Zed-Elsewhere"] = { name = "Zed", realm = "Elsewhere", level = 5 }
      state.outgoing = { { id = 2589, name = "Linen Cloth", count = 5 } }
      wow.hooks.SendMail("Zed")
      wow.fire("MAIL_SEND_SUCCESS")
      assert.is_nil(EmberkeepDB.characters["Zed-Elsewhere"].mail, "a bare name is on your realm")
      _G.RegionalUniqueNamesEnabled = function()
        return true
      end
      wow.hooks.SendMail("Zed")
      wow.fire("MAIL_SEND_SUCCESS")
      _G.RegionalUniqueNamesEnabled = nil
      assert.are.equal(1, #EmberkeepDB.characters["Zed-Elsewhere"].mail.sent)
    end)

    it("knows the mailbox is open from the interaction events too", function()
      _G.Enum.PlayerInteractionType = { Banker = 8, MailInfo = 17 }
      wow.install(state)
      ns = wow.loadToc("Emberkeep/Emberkeep.toc", "Emberkeep")
      wow.fire("ADDON_LOADED", "Emberkeep")
      wow.fire("PLAYER_LOGIN")
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      _G.Enum.PlayerInteractionType = nil
      local c = EmberkeepDB.characters["Brakka-Nightfall"]
      wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 8)
      wow.fire("MAIL_INBOX_UPDATE")
      assert.is_nil(c.mail, "the banker is not the mailbox")
      wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 17)
      wow.fire("MAIL_INBOX_UPDATE")
      assert.are.equal(2, #c.mail.inbox)
      wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 17)
      state.inbox = {}
      wow.fire("MAIL_INBOX_UPDATE")
      assert.are.equal(2, #c.mail.inbox)
    end)

    it("finds an alt by a bare name when the game reports surnames as realms", function()
      -- On Forever, /emberkeep debug showed realm=Doombringer for Pheumageddon Doombringer.
      state.surname, state.realm = "Doombringer", "Doombringer"
      wow.fire("PLAYER_ENTERING_WORLD", false, false)
      EmberkeepDB.characters["Pheubar Caretaker-Caretaker"] =
        { name = "Pheubar", surname = "Caretaker", realm = "Caretaker", level = 22 }
      state.outgoing = { { id = 2589, name = "Linen Cloth", count = 5 } }
      wow.hooks.SendMail("Pheubar")
      wow.fire("MAIL_SEND_SUCCESS")
      local pheubar = EmberkeepDB.characters["Pheubar Caretaker-Caretaker"]
      assert.are.equal(1, #pheubar.mail.sent)
      wow.hooks.SendMail("Pheubar-Caretaker")
      wow.fire("MAIL_SEND_SUCCESS")
      assert.are.equal(2, #pheubar.mail.sent)
      state.surname, state.realm = nil, "Nightfall"
    end)

    it("shows mail you sent to an alt on another realm only for that realm", function()
      EmberkeepDB.characters["Quill-Elsewhere"] = { name = "Quill", realm = "Elsewhere", level = 9 }
      state.outgoing = { { id = 2589, name = "Linen Cloth", count = 5 } }
      wow.hooks.SendMail("Quill")
      wow.fire("MAIL_SEND_SUCCESS")
      assert.are.equal(1, #EmberkeepDB.characters["Quill-Nightfall"].mail.sent)
      assert.is_nil(EmberkeepDB.characters["Quill-Elsewhere"].mail)
      wow.hooks.SendMail("Quill-Elsewhere")
      wow.fire("MAIL_SEND_SUCCESS")
      assert.are.equal(1, #EmberkeepDB.characters["Quill-Elsewhere"].mail.sent)
    end)

    it("shows at most 30 mails on the Mail tab, with how many more", function()
      state.inbox = {}
      for i = 1, 36 do
        state.inbox[i] = { sender = "Gamon", subject = "Loan " .. i, days = i, money = 100 }
      end
      wow.fire("MAIL_SHOW")
      wow.fire("MAIL_INBOX_UPDATE")
      EmberkeepDB.settings.panelTab, EmberkeepDB.settings.focus = "mail", "overview"
      SlashCmdList.EMBERKEEP("")
      for _, f in ipairs(wow.frames) do
        if rawget(f, "key") == "Brakka-Nightfall" and f._scripts.OnClick then
          f._scripts.OnClick(f, "LeftButton")
        end
      end
      assert.is_true(drawn("+6 more, expiring later"))
      local rows = 0
      for _, f in ipairs(wow.frames) do
        if rawget(f, "mail") and f._shown then
          rows = rows + 1
        end
      end
      assert.are.equal(30, rows)
    end)

    it("warns at login about mail that's about to expire, unless that's turned off", function()
      wow.fire("MAIL_SHOW")
      wow.fire("MAIL_INBOX_UPDATE")
      local before = #DEFAULT_CHAT_FRAME.lines
      ns.App.MailWarnings()
      local line = DEFAULT_CHAT_FRAME.lines[before + 1]
      local expected = "Brakka has mail with items or gold that expires in 2d 0h"
      assert.truthy(line and line:find(expected, 1, true), line)
      assert.truthy(line:find("deleted", 1, true))
      assert.are.equal(before + 1, #DEFAULT_CHAT_FRAME.lines, "Gamon's mail is 9 days out")
      EmberkeepDB.settings.mailWarning = false
      ns.App.MailWarnings()
      assert.are.equal(before + 1, #DEFAULT_CHAT_FRAME.lines)
    end)
  end)

  describe("the Professions tab", function()
    local function drawn(text)
      for _, f in ipairs(wow.frames) do
        if f._shown and f._text == text then
          return true
        end
      end
      return false
    end
    local function rowOrder()
      local seen = {}
      for _, f in ipairs(wow.frames) do
        if rawget(f, "key") and f._shown and f._scripts.OnEnter then
          seen[#seen + 1] = { key = f.key, y = f._point[5] }
        end
      end
      table.sort(seen, function(a, b)
        return a.y > b.y
      end)
      return seen
    end

    local later
    -- Runs the timers due after this many seconds (3: settled, 1: a skill change).
    local function run(delay)
      local due = later
      later = {}
      for _, t in ipairs(due) do
        if t.delay == delay then
          t.fn()
        end
      end
    end

    after_each(function()
      _G.C_Timer = nil
    end)

    before_each(function()
      later = {}
      _G.C_Timer = {
        After = function(delay, fn)
          later[#later + 1] = { delay = delay, fn = fn }
        end,
      }
      state.professions = {
        { line = 186, name = "Mining", skill = 120, max = 150 },
        { line = 164, name = "Blacksmithing", skill = 88, max = 150 },
        { line = 185, name = "Cooking", skill = 41, max = 75 },
      }
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      wow.fire("SKILL_LINES_CHANGED") -- too early: waits for the settled read
      run(1)
      assert.is_nil(EmberkeepDB.characters["Brakka-Nightfall"].professions)
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      run(3)
      EmberkeepDB.characters["Quill-Nightfall"] = { name = "Quill", realm = "Nightfall", level = 40 }
      EmberkeepDB.settings.focus = "professions"
      SlashCmdList.EMBERKEEP("")
    end)

    it("saves the skills and shows a column per profession, even one nobody has", function()
      assert.are.equal(120, EmberkeepDB.characters["Brakka-Nightfall"].professions.skills.Mining.skill)
      for _, text in ipairs({ "Mining", "Alch", "Smith", "Aid", "120/150", "88/150", "41/75" }) do
        assert.is_true(drawn(text), text)
      end
      assert.is_true(drawn("|cff8f98a5-|r"))
      assert.is_true(drawn("|cff8f98a5Not read yet|r"))
    end)

    it("sorts by a clicked title, and keeps Up and Down in that order", function()
      assert.are.equal("Quill-Nightfall", rowOrder()[1].key)
      for _, f in ipairs(wow.frames) do
        if rawget(f, "sort") == "Mining" then
          f._scripts.OnClick(f)
        end
      end
      assert.are.equal("Brakka-Nightfall", rowOrder()[1].key)
      assert.are.same({ "Brakka-Nightfall", "Quill-Nightfall" }, ns.MainWindow.Keys())
    end)

    it("shows title buttons on this tab only, and lists professions in the tooltip", function()
      local function shownTitles()
        local n = 0
        for _, f in ipairs(wow.frames) do
          if rawget(f, "sort") and f._shown then
            n = n + 1
          end
        end
        return n
      end
      assert.are.equal(12, shownTitles())
      for _, f in ipairs(wow.frames) do
        if rawget(f, "sort") == "First Aid" then
          assert.are.equal("First Aid", f.full)
          assert.is_true(f._point[5] <= 0, "nothing above the table, or it scrolls")
          f._scripts.OnEnter(f)
          f._scripts.OnLeave(f)
        end
      end
      local lines = {}
      _G.GameTooltip.AddDoubleLine = function(_, left, right)
        lines[left] = right
      end
      for _, f in ipairs(wow.frames) do
        if rawget(f, "key") == "Brakka-Nightfall" and f._shown and f._scripts.OnEnter then
          f._scripts.OnEnter(f)
        end
      end
      assert.are.equal("120/150", lines.Mining)
      assert.is_nil(lines.Rested)
      for _, f in ipairs(wow.frames) do
        if rawget(f, "label") and f.label._text == "Roster" then
          f._scripts.OnClick(f)
        end
      end
      assert.are.equal("rested", EmberkeepDB.settings.focus)
      assert.are.equal(0, shownTitles())
    end)

    it("keeps the saved skills when a read comes back empty, or while leaving the world", function()
      local c = EmberkeepDB.characters["Brakka-Nightfall"]
      local saved = c.professions
      local function change(list)
        state.professions = list
        wow.fire("SKILL_LINES_CHANGED")
        wow.fire("SKILL_LINES_CHANGED")
        run(1)
      end
      change({})
      change({ { nothing = true }, { line = 185, name = "Cooking", skill = 1, max = 75 } })
      change({ { line = 186, name = "Mining", skill = 0, max = 0 } })
      state.secret = "Hidden"
      change({ { line = 186, name = "Hidden", skill = 5, max = 75 } })
      assert.are.equal(saved, c.professions)
      state.secret = nil
      change({ { line = 186, name = "Mining", skill = 121, max = 150 } })
      assert.are.equal(121, c.professions.skills.Mining.skill)
      state.professions = { { line = 185, name = "Cooking", skill = 1, max = 75 } }
      wow.fire("SKILL_LINES_CHANGED")
      wow.fire("PLAYER_LEAVING_WORLD")
      run(1)
      assert.are.equal(121, c.professions.skills.Mining.skill)
    end)
  end)

  describe("bug reports", function()
    it("opens a report with a prefilled GitHub link and no character names", function()
      SlashCmdList.EMBERKEEP("feedback")
      local fw = ns.FeedbackWindow
      assert.is_true(fw.IsShown())
      assert.truthy(fw.url:find("issues/new?template=bug_report.yml&feedback=", 1, true))
      assert.truthy(fw.report:find("Addon: 0.1.0", 1, true))
      assert.truthy(
        fw.report:find("Character: level 34 Orc WARRIOR, Horde, realm Nightfall, max level 60", 1, true)
      )
      assert.truthy(fw.report:find("Rested: 2500 of 10000 XP, resting", 1, true))
      assert.is_nil(fw.report:find("Brakka", 1, true))
    end)

    it("opens from the options page button and a minimap ctrl-click", function()
      local button = ns.OptionsPage.reportButton
      assert.is_not_nil(button)
      button._scripts.OnClick(button)
      assert.is_true(ns.FeedbackWindow.IsShown())
      state.ctrl = true
      ns.FeedbackWindow.url = nil
      wow.icons.Emberkeep.obj.OnClick(nil, "LeftButton")
      assert.is_not_nil(ns.FeedbackWindow.url)
      assert.is_false(ns.MainWindow.IsShown(), "ctrl-click reports a bug instead of opening the window")
    end)

    it("notes an event error, offers a report once and still passes it to the game's handler", function()
      ns.Game.Sighting = function()
        error("Interface/AddOns/Emberkeep/Adapters/Game.lua:40: boom")
      end
      wow.fire("PLAYER_MONEY")
      wow.fire("PLAYER_MONEY")
      assert.are.equal(2, #ns.App.errors)
      assert.truthy(ns.App.errors[1]:find("PLAYER_MONEY: ", 1, true))
      assert.are.equal(2, #wow.caught, "each error should reach the game's handler once")
      assert.is_true(ns.FeedbackWindow.IsPromptShown())
      assert.truthy(ns.FeedbackWindow.promptMessage:find("boom", 1, true))
    end)

    it("notes our errors that reach the game's handler, but not other addons'", function()
      geterrorhandler()("Interface/AddOns/OtherAddon/x.lua:1: not ours")
      assert.are.equal(0, #ns.App.errors)
      state.stack = "Interface/AddOns/Emberkeep/UI/MainWindow.lua:200: in function"
      geterrorhandler()("attempt to index a nil value")
      assert.are.equal(1, #ns.App.errors)
      assert.are.equal(2, #wow.caught, "both still reach the game's handler")
    end)

    it("doesn't take another addon's error for ours because our handler is on the stack", function()
      state.stack = "Interface/AddOns/WeakAuras/x.lua:1: in function"
      geterrorhandler()("Interface/AddOns/WeakAuras/x.lua:1: oops")
      assert.are.equal(0, #ns.App.errors)
    end)

    it("still opens a report when the thing being reported is broken", function()
      ns.Game.Sighting = function()
        error("boom")
      end
      ns.App.OpenFeedback()
      assert.is_true(ns.FeedbackWindow.IsShown())
      assert.truthy(ns.FeedbackWindow.report:find("Alts saved:", 1, true))
    end)

    it("listens to BugGrabber when BugSack owns the error handler", function()
      local listeners = {}
      _G.BugGrabber = {
        RegisterCallback = function(owner, name, fn)
          listeners[#listeners + 1] = { owner = owner, name = name, fn = fn }
        end,
      }
      wow.install(state)
      local handler = geterrorhandler()
      _G.seterrorhandler = function() end -- BugGrabber blocks it
      ns = wow.loadToc("Emberkeep/Emberkeep.toc", "Emberkeep")
      wow.fire("ADDON_LOADED", "Emberkeep")
      assert.are.equal(handler, geterrorhandler())
      assert.are.equal("BugGrabber_BugGrabbed", listeners[1].name)
      listeners[1].fn("BugGrabber_BugGrabbed", { message = "Interface/AddOns/Emberkeep/UI/X.lua:3: boom" })
      listeners[1].fn("BugGrabber_BugGrabbed", { message = "Interface/AddOns/Other/x.lua:1: nope" })
      assert.are.equal(1, #ns.App.errors)
      _G.BugGrabber = nil
    end)

    it("says it in chat instead when the offer is turned off", function()
      EmberkeepDB.settings.errorPrompt = false
      state.stack = "Interface/AddOns/Emberkeep/App.lua:1"
      geterrorhandler()("boom")
      assert.is_false(ns.FeedbackWindow.IsPromptShown())
      local last = DEFAULT_CHAT_FRAME.lines[#DEFAULT_CHAT_FRAME.lines]
      assert.truthy(last:find("/emberkeep feedback", 1, true))
    end)
  end)

  describe("the Search tab", function()
    local function drawn(text)
      for _, f in ipairs(wow.frames) do
        if f._shown and f._text and tostring(f._text):find(text, 1, true) then
          return true
        end
      end
      return false
    end

    local function row(key)
      for _, f in ipairs(wow.frames) do
        if f._shown and rawget(f, "link") and rawget(f, "key") == key then
          return f
        end
      end
    end

    before_each(function()
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      local linen = "|cffffffff|Hitem:2589::|h[Linen Cloth]|h|r"
      local brakka = EmberkeepDB.characters["Brakka-Nightfall"]
      brakka.bags = { items = { { link = linen, count = 15 } }, free = 1, total = 2 }
      EmberkeepDB.characters["Quill-Nightfall"] = {
        name = "Quill",
        realm = "Nightfall",
        level = 18,
        bank = { items = { { link = linen, count = 7 } }, free = 0, total = 1 },
      }
    end)

    it("finds an item on every alt, in the window and not in chat", function()
      local lines = #DEFAULT_CHAT_FRAME.lines
      SlashCmdList.EMBERKEEP("search linen")
      assert.are.equal("search", EmberkeepDB.settings.focus)
      assert.is_true(drawn("Linen Cloth"))
      assert.is_true(drawn("15 bags"))
      assert.is_true(drawn("7 bank"))
      assert.is_true(drawn("2 alts"))
      assert.are.equal(lines, #DEFAULT_CHAT_FRAME.lines, "nothing printed")
      local quill = row("Quill-Nightfall")
      quill._scripts.OnEnter(quill)
      assert.truthy(table.concat(GameTooltip._lines or {}, " "):find("on their character", 1, true))
      quill._scripts.OnClick(quill, "LeftButton")
      assert.are.equal("Quill-Nightfall", ns.CharacterView.Key())
      assert.are.equal("bank", EmberkeepDB.settings.panelTab, "opens where the item is")
    end)

    it("searches as you type, and shows how to search while the box is empty", function()
      SlashCmdList.EMBERKEEP("search linen")
      local box
      for _, f in ipairs(wow.frames) do
        if f._kind == "EditBox" and f._text == "linen" then
          box = f
        end
      end
      box._text = "linen &"
      box._scripts.OnTextChanged(box, true)
      assert.is_true(drawn("Not a whole search yet"))
      box._text = "nothing like it"
      box._scripts.OnTextChanged(box, true)
      assert.is_true(drawn("No alt has anything that matches"))
      box._text = ""
      box._scripts.OnTextChanged(box, true)
      assert.is_true(drawn("Type in the box to find an item"))
      assert.is_true(drawn("Where: bags, bank, mailbox, equipped"))
    end)

    it("lists the recipes your alts know, and a click opens that alt's recipes", function()
      EmberkeepDB.characters["Quill-Nightfall"].recipes = {
        Alchemy = { at = 1, list = { [7] = { name = "Minor Healing Potion", item = 118 } } },
      }
      SlashCmdList.EMBERKEEP("search healing")
      assert.is_true(drawn("Recipes your alts know"))
      assert.is_true(drawn("Minor Healing Potion"))
      assert.is_true(drawn("1 alt can make it"))
      assert.is_true(drawn("1 recipe"))
      assert.is_false(drawn("No alt has anything that matches"))
      local quill
      for _, f in ipairs(wow.frames) do
        if f._shown and rawget(f, "recipeProfession") == "Alchemy" then
          quill = f
        end
      end
      assert.are.equal("Quill-Nightfall", quill.key)
      quill._scripts.OnEnter(quill)
      assert.truthy(table.concat(GameTooltip._lines or {}, " "):find("see the recipes", 1, true))
      quill._scripts.OnClick(quill, "LeftButton")
      assert.are.same({ "Quill-Nightfall", "Alchemy" }, { ns.RecipesView.Shown() })
      ns.MainWindow.GoBack()
      assert.is_true(ns.MainWindow.IsShowing("search"))
      assert.is_true(drawn("Recipes your alts know"), "the search is still there")
    end)
  end)

  describe("the Made by tooltip line", function()
    local function hover(id)
      GameTooltip:ClearLines()
      for _, fn in ipairs(wow.tooltipCalls[Enum.TooltipDataType.Item] or {}) do
        fn(GameTooltip, { id = id })
      end
      return table.concat(GameTooltip._lines or {}, "\n")
    end

    it("names the alts that can make an item, once their recipes are saved", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      assert.falsy(hover(118):find("Made by", 1, true))
      state.trade = {
        name = "Alchemy",
        line = 171,
        recipes = { { id = 7, name = "Minor Healing Potion", learned = true, item = 118 } },
      }
      wow.fire("TRADE_SKILL_SHOW")
      state.trade = nil
      local line = hover(118)
      assert.truthy(line:find("Made by", 1, true) and line:find("Brakka", 1, true), line)
      assert.falsy(hover(2589):find("Made by", 1, true), "nobody makes this one")
      EmberkeepDB.settings.madeByTooltip = false
      assert.falsy(hover(118):find("Made by", 1, true), "the option turns it off")
    end)
  end)

  describe("Legacy points", function()
    -- The Legacy trees as Forever has them: a Generic config holding Well
    -- Rested, the first tree with no currency, the others sharing one.
    before_each(function()
      _G.Enum = { TraitConfigType = { Generic = 3 } }
      _G.C_Traits = {
        GetConfigsByType = function()
          return { 7 }
        end,
        GetNodeInfo = function(_, node)
          return { ID = node, activeRank = 2 }
        end,
        GetConfigInfo = function()
          return { treeIDs = { 1118, 1119 } }
        end,
        GetTreeCurrencyInfo = function(_, tree)
          if tree == 1118 then
            return {}
          end
          return { { quantity = 3, spent = 13 } }
        end,
      }
      EmberkeepDB.characters["Quill-Nightfall"] =
        { name = "Quill", realm = "Nightfall", level = 18, classFile = "ROGUE", legacySpent = 11 }
      wow.fire("TRAIT_CONFIG_UPDATED")
    end)

    after_each(function()
      _G.C_Traits, _G.Enum = nil, nil
    end)

    local function drawn(text)
      for _, f in ipairs(wow.frames) do
        if f._shown and f._text == text then
          return true
        end
      end
      return false
    end

    it("reads the points and shows what each alt has left on Overview", function()
      local c = EmberkeepDB.characters["Brakka-Nightfall"]
      assert.are.equal(13, c.legacySpent)
      assert.are.equal(16, EmberkeepDB.legacyPool)
      assert.are.equal(2, c.wellRested)
      EmberkeepDB.settings.focus = "overview"
      SlashCmdList.EMBERKEEP("")
      assert.is_true(drawn("|cffffd1003|r"), "Brakka has 3 left")
      assert.is_true(drawn("|cffffd1005|r"), "Quill has 5 left")
      for _, f in ipairs(wow.frames) do
        if rawget(f, "key") == "Brakka-Nightfall" and f._scripts.OnEnter then
          f._scripts.OnEnter(f)
        end
      end
      local tip = table.concat(GameTooltip._lines or {}, " ")
      assert.truthy(tip:find("3 to spend|r (13 of 16 spent)", 1, true), tip)
    end)

    it("pops up at login with the other alts that have points", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      assert.is_true(ns.LegacyPopup.IsShown())
      local text = ns.LegacyPopup.shownText
      assert.truthy(text:find("Brakka has |cffffd1003 Legacy points|r to spend.", 1, true), text)
      assert.truthy(text:find("Quill", 1, true), text)
      ns.LegacyPopup.okButton._scripts.OnClick(ns.LegacyPopup.okButton)
      assert.is_false(ns.LegacyPopup.IsShown())
    end)

    it("opens an alt's Character tab from their row, and the Legacy focus from its button", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      local quill
      for _, f in ipairs(wow.frames) do
        if rawget(f, "points") and f._shown and f.key == "Quill-Nightfall" then
          quill = f
        end
      end
      assert.truthy(quill, "a row for Quill")
      assert.are.equal("|cffffd1005 to spend|r", quill.points._text)
      quill._scripts.OnClick(quill)
      assert.is_false(ns.LegacyPopup.IsShown())
      assert.are.equal("Quill-Nightfall", ns.CharacterView.Key())
      SlashCmdList.EMBERKEEP("legacy")
      ns.LegacyPopup.openButton._scripts.OnClick(ns.LegacyPopup.openButton)
      assert.is_false(ns.LegacyPopup.IsShown())
      assert.are.equal("legacy", EmberkeepDB.settings.focus)
      assert.is_true(ns.MainWindow.IsShown())
    end)

    it("stays away once told not to show again, until the options turn it back on", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      local box = ns.LegacyPopup.dontShow
      box:SetChecked(true)
      box._scripts.OnClick(box)
      assert.is_false(EmberkeepDB.settings.legacyPopup)
      assert.is_false(ns.OptionsPage.controls.legacyPopup:GetChecked())
      ns.LegacyPopup.okButton._scripts.OnClick(ns.LegacyPopup.okButton)
      ns.App.LegacyReminder()
      assert.is_false(ns.LegacyPopup.IsShown())
      SlashCmdList.EMBERKEEP("legacy") -- on demand, it still shows
      assert.is_true(ns.LegacyPopup.IsShown())
      ns.LegacyPopup.okButton._scripts.OnClick(ns.LegacyPopup.okButton)
      local option = ns.OptionsPage.controls.legacyPopup
      option:SetChecked(true)
      option._scripts.OnClick(option)
      assert.is_true(EmberkeepDB.settings.legacyPopup)
      ns.App.LegacyReminder()
      assert.is_true(ns.LegacyPopup.IsShown())
    end)

    it("doesn't pop up when the character you're on has spent them all", function()
      _G.C_Traits.GetTreeCurrencyInfo = function()
        return { { quantity = 0, spent = 16 } }
      end
      wow.fire("TRAIT_CONFIG_UPDATED")
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      assert.is_false(ns.LegacyPopup.IsShown())
      local before = #DEFAULT_CHAT_FRAME.lines
      SlashCmdList.EMBERKEEP("legacy")
      assert.truthy(DEFAULT_CHAT_FRAME.lines[before + 1]:find("no Legacy points", 1, true))
    end)
  end)

  describe("the Legacy view", function()
    local perks -- { [node] = rank } on the character you're on

    before_each(function()
      perks = { [110301] = 5, [110296] = 2 } -- Well Rested, Thrill of Adventure
      _G.Enum = { TraitConfigType = { Generic = 3 } }
      _G.C_Traits = {
        GetConfigsByType = function()
          return { 7 }
        end,
        GetConfigIDByTreeID = function()
          return 7
        end,
        GetNodeInfo = function(_, node)
          return { ID = node, activeRank = perks[node] or 0 }
        end,
        GetConfigInfo = function()
          return { treeIDs = { 1187 } }
        end,
        GetTreeCurrencyInfo = function()
          return { { quantity = 5, spent = 7 } }
        end,
      }
      _G.C_MajorFactions = {
        GetCurrentRenownLevel = function(id)
          return id == 2802 and 12 or 0
        end,
      }
      EmberkeepDB.characters["Quill-Nightfall"] =
        { name = "Quill", realm = "Nightfall", level = 18, classFile = "ROGUE", legacySpent = 11 }
      wow.fire("TRAIT_CONFIG_UPDATED")
      SlashCmdList.EMBERKEEP("")
      ns.MainWindow.ShowFocus("legacy")
    end)

    after_each(function()
      _G.C_Traits, _G.Enum, _G.C_MajorFactions = nil, nil, nil
    end)

    local function row(field, value)
      for _, b in pairs(ns.LegacyView.parts.list.rows) do
        if b._shown and rawget(b, field) == value then
          return b
        end
      end
    end

    local function perk(node)
      for _, b in pairs(ns.LegacyView.parts.detail.perks) do
        if b._shown and b.node == node then
          return b
        end
      end
    end

    it("saves the perks and the points earned", function()
      assert.are.same(perks, EmberkeepDB.characters["Brakka-Nightfall"].legacyPerks)
      assert.are.equal(12, EmberkeepDB.legacyEarned)
    end)

    it("keeps the saved perks when a tree can't be read", function()
      _G.C_Traits.GetNodeInfo = function(_, node)
        return { ID = node == 110301 and node or 0, activeRank = 0 }
      end
      wow.fire("TRAIT_CONFIG_UPDATED")
      assert.are.same(perks, EmberkeepDB.characters["Brakka-Nightfall"].legacyPerks)
    end)

    it("lists every alt's points, and says which perks aren't read", function()
      local me, quill = row("key", "Brakka-Nightfall"), row("key", "Quill-Nightfall")
      assert.are.equal("5", me.cells[3]._text)
      assert.are.equal("7", me.cells[6]._text, "all in Adventure")
      assert.are.equal("1", quill.cells[3]._text)
      assert.are.equal("?", quill.cells[6]._text)
      local more = ns.LegacyView.parts.track.title._text
      assert.truthy(more:find("3 more points", 1, true), more)
    end)

    it("opens an alt's perks on a click, switches alts from the list on the left and goes back", function()
      local me = row("key", "Brakka-Nightfall")
      me._scripts.OnClick(me, "LeftButton")
      assert.are.same({ "alt", "Brakka-Nightfall" }, { ns.LegacyView.Mode() })
      local talented = perk(110298)
      assert.are.equal("0 / 5", talented.rank._text)
      talented._scripts.OnEnter(talented)
      assert.are.equal("Brakka can take this now", ns.LegacyView.parts.strip.status._text)
      local head = ns.LegacyView.parts.head
      local quill
      for _, entry in ipairs(ns.LegacyView.Side()) do
        quill = entry.key == "Quill-Nightfall" and entry or quill
      end
      assert.are.equal("1", quill.badge)
      assert.is_false(quill.selected)
      quill.onClick({ key = quill.key }, "LeftButton")
      assert.are.same({ "alt", "Quill-Nightfall" }, { ns.LegacyView.Mode() })
      assert.is_true(ns.LegacyView.parts.detail.unread._shown)
      assert.is_false(ns.LegacyView.parts.strip._shown)
      head.back._scripts.OnClick(head.back)
      assert.are.equal("alts", (ns.LegacyView.Mode()))
      assert.are.same({}, ns.LegacyView.Side())
    end)

    it("shows who has which perk, with the ones nobody has on request", function()
      local head = ns.LegacyView.parts.head
      head.byPerk._scripts.OnClick(head.byPerk)
      assert.are.equal("5 / 5", row("node", 110301).cells[2]._text)
      assert.is_nil(row("node", 110318), "nobody has Reinforce")
      head.all:SetChecked(true)
      head.all._scripts.OnClick(head.all)
      assert.truthy(row("node", 110318))
    end)

    it("goes back to the list when the alt shown is removed", function()
      local quill = row("key", "Quill-Nightfall")
      quill._scripts.OnClick(quill, "LeftButton")
      EmberkeepDB.characters["Quill-Nightfall"] = nil
      ns.MainWindow.Render()
      assert.are.equal("alts", (ns.LegacyView.Mode()))
    end)

    it("hides when another list is opened", function()
      ns.MainWindow.ShowFocus("overview")
      assert.is_nil(row("key", "Nobody"))
      ns.MainWindow.ShowFocus("legacy")
      assert.truthy(row("key", "Brakka-Nightfall"))
    end)
  end)

  describe("the window's areas", function()
    local function find(text)
      for _, f in ipairs(wow.frames) do
        if rawget(f, "label") and f.label._text == text and f._scripts.OnClick then
          return f
        end
      end
    end
    local function drawn(text)
      for _, f in ipairs(wow.frames) do
        if f._shown and f._text and tostring(f._text):find(text, 1, true) then
          return true
        end
      end
      return false
    end

    before_each(function()
      EmberkeepDB.legacyPool = 16
      EmberkeepDB.characters["Quill-Nightfall"] =
        { name = "Quill", realm = "Nightfall", level = 18, classFile = "ROGUE", legacySpent = 11 }
      SlashCmdList.EMBERKEEP("")
    end)

    it("keeps the grabbed spot under the cursor while the window is dragged", function()
      local frame
      for _, f in ipairs(wow.frames) do
        if f._scripts.OnDragStart and f._scripts.OnSizeChanged and f._shown then
          frame = f
        end
      end
      assert.truthy(frame, "the main window")
      rawset(frame, "GetLeft", function()
        return 100
      end)
      rawset(frame, "GetTop", function()
        return 500
      end)
      rawset(frame, "GetEffectiveScale", function()
        return 0.5
      end)
      local cursor = { 300, 900 }
      local saved = _G.GetCursorPosition
      _G.GetCursorPosition = function()
        return cursor[1], cursor[2]
      end
      local before = #wow.frames
      frame._scripts.OnDragStart(frame)
      local dragger = wow.frames[before + 1]
      assert.truthy(dragger and dragger._scripts.OnUpdate, "a drag follows the cursor")
      cursor = { 320, 880 }
      dragger._scripts.OnUpdate(dragger, 0.01)
      _G.GetCursorPosition = saved
      assert.are.same({ "TOPLEFT", UIParent, "BOTTOMLEFT", 140, 460 }, frame._point)
      frame._scripts.OnDragStop(frame)
      assert.are.equal("TOPLEFT", EmberkeepDB.settings.window.point[1])
      assert.is_nil(dragger._scripts.OnUpdate, "the drag stops following")
    end)

    it("grows the window by just the cursor's movement when its grip is dragged", function()
      local frame, grip
      for _, f in ipairs(wow.frames) do
        if f._scripts.OnDragStart and f._scripts.OnSizeChanged and f._shown then
          frame = f
        end
        local at = rawget(f, "_point")
        if f._scripts.OnMouseDown and at and at[1] == "BOTTOMRIGHT" and at[2] == -3 and at[3] == 3 then
          grip = f
        end
      end
      assert.truthy(grip, "the size grip")
      rawset(frame, "GetLeft", function()
        return 100
      end)
      rawset(frame, "GetTop", function()
        return 500
      end)
      rawset(frame, "GetEffectiveScale", function()
        return 0.5
      end)
      frame:SetSize(700, 520)
      local cursor = { 300, 900 }
      local saved = _G.GetCursorPosition
      _G.GetCursorPosition = function()
        return cursor[1], cursor[2]
      end
      grip._scripts.OnMouseDown(grip, "LeftButton")
      local dragger
      for _, f in ipairs(wow.frames) do
        if f._scripts.OnUpdate and f ~= frame then
          dragger = f
        end
      end
      cursor = { 340, 860 }
      dragger._scripts.OnUpdate(dragger, 0.01)
      _G.GetCursorPosition = saved
      assert.are.equal(780, frame._w, "40 px of cursor at scale 0.5 is 80 wider")
      assert.are.equal(600, frame._h)
      assert.are.same({ "TOPLEFT", UIParent, "BOTTOMLEFT", 100, 500 }, frame._point, "the top-left stays put")
      grip._scripts.OnMouseUp(grip)
      assert.is_nil(dragger._scripts.OnUpdate, "the size stops following")
      assert.are.same({ 780, 600 }, EmberkeepDB.settings.window.size)
    end)

    it("lists the Roster's focuses down the left, with Legacy marked while an alt has points", function()
      local legacy = find("Legacy")
      assert.truthy(legacy, "a Legacy row in the section list")
      assert.are.equal("!", legacy.badge._text)
      legacy._scripts.OnClick(legacy, "LeftButton")
      assert.are.equal("legacy", EmberkeepDB.settings.focus)
      assert.is_true(drawn("1 alt with points to spend"))
      assert.are.equal("alts", (ns.LegacyView.Mode()))
    end)

    it("hides the section list on an area without sections, and goes back to the last focus", function()
      find("Overview")._scripts.OnClick(find("Overview"), "LeftButton")
      find("Search")._scripts.OnClick(find("Search"))
      assert.are.equal("search", EmberkeepDB.settings.focus)
      assert.is_false(find("Overview")._shown, "no Roster sections on Search")
      find("Roster")._scripts.OnClick(find("Roster"))
      assert.are.equal("overview", EmberkeepDB.settings.focus)
    end)

    describe("the Professions tab's Cooldowns section", function()
      local function shown(field, value)
        for _, b in pairs(ns.CooldownsView.parts.rows) do
          if b._shown and b.timer and b.timer[field] == value then
            return b
          end
        end
      end

      before_each(function()
        local chars = EmberkeepDB.characters
        chars["Eiskalt-Nightfall"] = {
          name = "Eiskalt",
          level = 60,
          professions = { at = 1, skills = { Tailoring = { name = "Tailoring", skill = 300, max = 300 } } },
          recipes = { Tailoring = { at = 1, list = { [18560] = { name = "Mooncloth" } } } },
          cooldowns = {
            ["recipe:18560"] = { readyAt = 1000 + 8100, total = 342000, profession = "Tailoring" },
          },
        }
        chars["Auf-Nightfall"] = {
          name = "Auf",
          level = 60,
          professions = { at = 1, skills = { Alchemy = { name = "Alchemy", skill = 292, max = 300 } } },
          recipes = { Alchemy = { at = 1, list = { [17187] = { name = "Transmute: Arcanite" } } } },
        }
        chars["Jango-Nightfall"] = {
          name = "Jango",
          level = 58,
          professions = { at = 1, skills = { Alchemy = { name = "Alchemy", skill = 285, max = 300 } } },
        }
      end)

      it("counts the ready ones in the section list, and groups every alt's", function()
        find("Professions")._scripts.OnClick(find("Professions"))
        assert.truthy(find("Skills"), "the skills table is the first section")
        assert.are.equal("1", find("Cooldowns").badge._text)
        find("Cooldowns")._scripts.OnClick(find("Cooldowns"), "LeftButton")
        assert.are.equal("cooldowns", EmberkeepDB.settings.focus)
        assert.is_true(drawn("1 ready"))
        local auf = shown("character", "Auf-Nightfall")
        assert.are.equal("Alchemy, one shared timer", auf.sub._text)
        assert.truthy(auf.status._text:find("Ready", 1, true))
        local eiskalt = shown("character", "Eiskalt-Nightfall")
        assert.truthy(eiskalt.status._text:find("2h 15m", 1, true), eiskalt.status._text)
        local jango = shown("character", "Jango-Nightfall")
        assert.truthy(jango.status._text:find("Log in and open Alchemy once", 1, true))
        for _, b in ipairs({ auf, eiskalt, jango }) do
          b._scripts.OnEnter(b)
          assert.truthy(#GameTooltip._lines > 2)
        end
        eiskalt._scripts.OnClick(eiskalt, "LeftButton")
        assert.are.same({ "Eiskalt-Nightfall", "Tailoring" }, { ns.RecipesView.Shown() })
      end)

      it("puts a clock after the skill, green when ready and purple while counting", function()
        ns.MainWindow.ShowFocus("professions")
        local green, purple = "140:203:155|t", "170:150:218|t"
        local seen = {}
        for _, f in ipairs(wow.frames) do
          local words = rawget(f, "_text")
          if f._shown and type(words) == "string" then
            seen[words:match("^(%d+/%d+)") or ""] = words
          end
        end
        assert.truthy(seen["292/300"]:find(green, 1, true), seen["292/300"])
        assert.truthy(seen["300/300"]:find(purple, 1, true), seen["300/300"])
        assert.are.equal("285/300", seen["285/300"], "none for recipes never read")
        -- And on the alt card, with the time on hover.
        ns.MainWindow.ShowCharacter("Eiskalt-Nightfall")
        local hit
        for _, f in ipairs(wow.frames) do
          local prof = rawget(f, "prof")
          if type(prof) == "table" and prof.title == "Tailoring" and f._scripts.OnEnter then
            hit = f
          end
        end
        hit._scripts.OnEnter(hit)
        local lines = table.concat(GameTooltip._lines, "\n")
        assert.truthy(lines:find("Mooncloth |cffaa96da2h 15m", 1, true), lines)
      end)

      it("shows a shared timer on the recipes' category, and an own one on its recipe", function()
        local auf = EmberkeepDB.characters["Auf-Nightfall"]
        auf.recipes.Alchemy.list = {
          [17187] = { name = "Transmute: Arcanite", category = "Transmutes", order = 1 },
          [11479] = { name = "Transmute: Iron to Gold", category = "Transmutes", order = 1 },
        }
        auf.cooldowns = { transmute = { readyAt = 1000 + 111600, total = 169200, profession = "Alchemy" } }
        ns.MainWindow.ShowRecipes("Auf-Nightfall", "Alchemy")
        local head, rows = nil, {}
        for _, f in ipairs(wow.frames) do
          if f._shown and rawget(f, "category") == "Transmutes" then
            head = f
          elseif f._shown and rawget(f, "count") and type(rawget(f, "recipe")) == "table" then
            rows[f.recipe.id] = f
          end
        end
        assert.truthy(head.count._text:find("1d 7h|r|cff8f98a5, shared", 1, true), head.count._text)
        assert.are.equal("", rows[17187].count._text)
        assert.truthy(rows[11479].count._text:find("Ready", 1, true))
        rows[17187]._scripts.OnClick(rows[17187])
        local lines = recipeDetails(ns)
        assert.truthy(lines:find("47 hour cooldown", 1, true), lines)
        assert.truthy(lines:find("Ready in 1d 7h (", 1, true), lines)
        assert.truthy(lines:find("Shared with the other transmutes", 1, true), lines)
      end)

      it("goes back to the section a recipe was opened from, and lists who else knows it", function()
        local chars = EmberkeepDB.characters
        local flask = { name = "Flask of Petrification", category = "Flasks", order = 1 }
        chars["Auf-Nightfall"].recipes.Alchemy.list = { [17634] = flask }
        chars["Jango-Nightfall"].recipes = { Alchemy = { at = 1, list = { [17634] = flask } } }
        ns.MainWindow.ShowFocus("cooldowns")
        ns.MainWindow.ShowRecipes("Auf-Nightfall", "Alchemy")
        local parts = ns.RecipesView.parts
        assert.are.equal("< Cooldowns", parts.head.back.label._text)

        -- The left list switches alts, and keeps the way back and the recipe.
        local entries, jango = ns.RecipesView.Side(), nil
        for _, entry in ipairs(entries) do
          assert.are_not.equal("Eiskalt-Nightfall", entry.key, "a tailor isn't an alchemist")
          jango = entry.key == "Jango-Nightfall" and entry or jango
        end
        assert.truthy(entries[1].head:find("Alts with", 1, true))
        jango.onClick({ key = jango.key }, "LeftButton")
        assert.are.same({ "Jango-Nightfall", "Alchemy" }, { ns.RecipesView.Shown() })

        -- So does an alt under "Also known by".
        local auf
        for _, line in ipairs(parts.lines) do
          auf = line._shown and line.line.alt == "Auf-Nightfall" and line or auf
        end
        auf._scripts.OnClick(auf)
        assert.are.same({ "Auf-Nightfall", "Alchemy" }, { ns.RecipesView.Shown() })
        parts.head.back._scripts.OnClick(parts.head.back)
        assert.is_true(ns.MainWindow.IsShowing("cooldowns"))

        -- Picked from the sections, there's nothing to go back to.
        ns.MainWindow.ShowFocus("recipes")
        assert.is_false(parts.head.back._shown)
      end)

      it("folds a category, searches, and forgets a removed alt", function()
        local chars = EmberkeepDB.characters
        chars["Auf-Nightfall"].recipes.Alchemy.list = {
          [1] = { name = "Flask of Petrification", category = "Flasks", order = 1 },
          [2] = { name = "Swiftness Potion", category = "Potions", order = 2 },
        }
        ns.MainWindow.ShowRecipes("Auf-Nightfall", "Alchemy")
        local parts = ns.RecipesView.parts
        local function listed()
          local names = {}
          for _, row in ipairs(parts.rows) do
            if row._shown then
              names[#names + 1] = row.category or row.recipe.name
            end
          end
          return names
        end
        assert.are.same({ "Flasks", "Flask of Petrification", "Potions", "Swiftness Potion" }, listed())
        parts.rows[1]._scripts.OnClick(parts.rows[1])
        assert.are.same({ "Flasks", "Potions", "Swiftness Potion" }, listed())
        parts.head.search:SetText("petrif")
        parts.head.search._scripts.OnTextChanged(parts.head.search, true)
        assert.are.same({ "Flasks", "Flask of Petrification" }, listed(), "a search opens it")
        chars["Auf-Nightfall"] = nil
        ns.MainWindow.Render()
        assert.are_not.equal("Auf-Nightfall", (ns.RecipesView.Shown()))
      end)

      it("says how to fill it while no alt has one, and hides on other sections", function()
        for _, name in ipairs({ "Eiskalt", "Auf", "Jango" }) do
          EmberkeepDB.characters[name .. "-Nightfall"] = nil
        end
        ns.MainWindow.ShowFocus("cooldowns")
        assert.is_true(ns.CooldownsView.parts.empty._shown)
        assert.are.equal("", find("Cooldowns").badge._text)
        find("Skills")._scripts.OnClick(find("Skills"), "LeftButton")
        assert.is_false(ns.CooldownsView.parts.view._shown)
      end)
    end)

    it("opens the options page from the button beside the tabs", function()
      for _, f in ipairs(wow.frames) do
        if rawget(f, "tip") == "Options" then
          f._scripts.OnEnter(f)
          f._scripts.OnClick(f)
        end
      end
      assert.truthy(wow.settings.opened, "the options page opened")
    end)
  end)
end)
