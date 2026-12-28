-- A permissive stand-in for the WoW API, enough to load every TOC file in
-- order and drive the event and slash-command paths. Any frame method returns
-- a harmless default, so the smoke test catches nil errors and load-order
-- mistakes in our code, not layout.
local W = {}

local function fakeObject(kind)
  local o = { _kind = kind, _scripts = {}, _events = {}, _shown = true, _w = 100, _h = 100 }
  return setmetatable(o, {
    __index = function(_, k)
      return function(self, ...)
        if k == "SetScript" then
          local name, fn = ...
          self._scripts[name] = fn
        elseif k == "RegisterEvent" or k == "RegisterUnitEvent" then
          self._events[...] = true
        elseif k == "UnregisterEvent" then
          self._events[...] = nil
        elseif k == "IsEventRegistered" then
          return self._events[...] == true
        elseif k == "Show" then
          self._shown = true
        elseif k == "Hide" then
          self._shown = false
        elseif k == "SetShown" then
          self._shown = (...) and true or false
        elseif k == "Disable" then
          self._disabled = true
        elseif k == "Enable" then
          self._disabled = false
        elseif k == "IsShown" then
          return self._shown
        elseif k == "GetWidth" then
          return self._w
        elseif k == "GetHeight" then
          return self._h
        elseif k == "SetWidth" then
          self._w = ...
        elseif k == "SetHeight" then
          self._h = ...
        elseif k == "SetSize" then
          self._w, self._h = ...
        elseif k == "SetText" then
          self._text = ...
        elseif k == "SetChecked" then
          self._checked = ...
        elseif k == "GetChecked" then
          return self._checked
        elseif k == "SetOwner" then
          self._lines = {}
        elseif k == "AddLine" then
          self._lines = self._lines or {}
          table.insert(self._lines, (...))
        elseif k == "AddDoubleLine" then
          local left, right = ...
          self._lines = self._lines or {}
          table.insert(self._lines, tostring(left) .. " " .. tostring(right))
        elseif k == "ClearLines" then
          self._lines = {}
        elseif k == "GetText" then
          return self._text
        elseif k == "GetStringWidth" then
          return 40
        elseif k == "GetPoint" then
          if self._point then
            return unpack(self._point)
          end
          return "CENTER", nil, "CENTER", 0, 0
        elseif k == "SetPoint" then
          self._point = { ... }
        elseif k == "SetAlpha" then
          self._alpha = ...
        elseif k == "SetScale" then
          self._scale = ...
        elseif k == "SetFrameLevel" then
          self._level = ...
        elseif k == "GetScale" or k == "GetEffectiveScale" then
          return rawget(self, "_scale") or 1
        elseif k == "SetAttribute" then
          local name, value = ...
          rawset(self, "_attrs", rawget(self, "_attrs") or {})
          self._attrs[name] = value
        elseif k == "GetAttribute" then
          return (rawget(self, "_attrs") or {})[...]
        elseif k == "GetCenter" then
          return 600, 400
        elseif k:match("^Create") then
          local child = fakeObject(k)
          table.insert(W.frames, child)
          return child
        elseif k:match("^Get") then
          return 0
        end
        return nil
      end
    end,
  })
end

function W.install(state)
  W.frames = {}
  _G.CreateFrame = function(kind)
    local f = fakeObject(kind)
    table.insert(W.frames, f)
    return f
  end
  _G.UIParent = fakeObject("UIParent")
  _G.GameTooltip = fakeObject("GameTooltip")
  _G.UISpecialFrames = {}
  _G.tinsert = table.insert
  _G.SlashCmdList = {}
  _G.RAID_CLASS_COLORS = { WARRIOR = { colorStr = "ffc79c6e" } }
  _G.DEFAULT_CHAT_FRAME = {
    lines = {},
    AddMessage = function(self, text)
      table.insert(self.lines, text)
    end,
  }
  _G.C_AddOns = {
    GetAddOnMetadata = function(_, field)
      return field == "Version" and state.version or nil
    end,
  }
  -- Just enough of the Settings API to build the options page and change values.
  -- Like the real one, it refuses a variable name used twice or a default of
  -- the wrong type, and SetValue writes the table and runs the callback.
  W.settings = { controls = {}, callbacks = {}, buttons = {}, variables = {}, pages = {} }
  local kinds = { boolean = "boolean", number = "number", string = "string" }
  local function setting(key, tbl)
    return {
      SetValueChangedCallback = function(_, fn)
        W.settings.callbacks[key] = fn
      end,
      SetValue = function(_, value)
        tbl[key] = value
        if W.settings.callbacks[key] then
          W.settings.callbacks[key]()
        end
      end,
      tbl = tbl,
    }
  end
  _G.Settings = {
    RegisterVerticalLayoutCategory = function(name)
      W.settings.name = name
      return {
        GetID = function()
          return 7
        end,
      }, {
        AddInitializer = function(_, init)
          table.insert(W.settings.buttons, init)
        end,
      }
    end,
    RegisterAddOnSetting = function(_, variable, key, tbl, kind, _, default)
      assert(not W.settings.variables[variable], "setting registered twice: " .. variable)
      W.settings.variables[variable] = true
      assert(type(default) == kinds[kind], "default for " .. key .. " isn't a " .. tostring(kind))
      return setting(key, tbl)
    end,
    CreateCheckbox = function(_, s)
      table.insert(W.settings.controls, s)
    end,
    CreateDropdown = function(_, s, options)
      s.options = options
      table.insert(W.settings.controls, s)
    end,
    CreateControlTextContainer = function()
      local data = {}
      return {
        Add = function(_, value, label)
          table.insert(data, { value = value, label = label })
        end,
        GetData = function()
          return data
        end,
      }
    end,
    CreateSlider = function(_, s)
      table.insert(W.settings.controls, s)
    end,
    CreateSliderOptions = function()
      return { SetLabelFormatter = function() end }
    end,
    RegisterCanvasLayoutCategory = function(frame, name)
      W.settings.name = name
      W.settings.pages[name] = frame
      return {
        GetID = function()
          return 7
        end,
      }
    end,
    RegisterAddOnCategory = function() end,
    RegisterCanvasLayoutSubcategory = function(_, frame, name)
      W.settings.pages[name] = frame
    end,
    OpenToCategory = function(id)
      W.settings.opened = id
    end,
  }
  -- Context menus: records the last one opened, with its titles and buttons.
  W.menu = nil
  _G.MenuUtil = {
    CreateContextMenu = function(owner, generator)
      local menu = { owner = owner, titles = {}, buttons = {} }
      generator(owner, {
        CreateTitle = function(_, text)
          table.insert(menu.titles, text)
        end,
        CreateButton = function(_, text, fn)
          menu.buttons[text] = fn
        end,
      })
      W.menu = menu
    end,
  }
  _G.CreateSettingsButtonInitializer = function(name, label, onClick)
    return { name = name, label = label, onClick = onClick }
  end
  -- Values named in state.secret read as hidden from addons.
  _G.issecretvalue = function(v)
    return state.secret ~= nil and v == state.secret
  end
  _G.UnitName = function()
    return state.name, state.surname -- Forever: the second value is the surname
  end
  _G.GetRealmName = function()
    return state.realm
  end
  _G.UnitClass = function()
    return "Warrior", "WARRIOR"
  end
  _G.UnitRace = function()
    return "Orc", "Orc", 2 -- localized name, the race token, then the race id
  end
  _G.UnitSex = function()
    return 2
  end
  _G.UnitFactionGroup = function()
    return "Horde"
  end
  _G.UnitLevel = function()
    return state.level
  end
  _G.GetMoney = function()
    return state.money
  end
  _G.GetRealZoneText = function()
    return state.zone
  end
  _G.GetSubZoneText = function()
    return state.subzone
  end
  _G.time = function()
    return state.now
  end
  _G.date = os.date
  _G.GetMaxPlayerLevel = function()
    return 60
  end
  -- The guild: state.guild is { name, members = { { name, level, class,
  -- classFile, note, officerNote, online, offline = { y, m, d, h } } } }.
  -- state.officer lets you read officer notes. W.rosterAsks counts roster asks.
  W.rosterAsks = 0
  _G.IsInGuild = function()
    return state.guild ~= nil
  end
  _G.GetGuildInfo = function()
    return state.guild and state.guild.name
  end
  _G.C_GuildInfo = {
    GuildRoster = function()
      W.rosterAsks = W.rosterAsks + 1
    end,
    CanViewOfficerNote = function()
      return state.officer == true
    end,
  }
  _G.GetNumGuildMembers = function()
    local n = state.guild and #state.guild.members or 0
    return n, n
  end
  _G.GetGuildRosterInfo = function(i)
    local m = state.guild.members[i]
    return m.name, "Member", 1, m.level, m.class, "Durotar", m.note, m.officerNote, m.online, 0, m.classFile
  end
  W.friendAsks = 0
  -- Friends: state.friends is a list of { name, level, className, connected }.
  _G.C_FriendList = {
    ShowFriends = function()
      W.friendAsks = W.friendAsks + 1
    end,
    GetNumFriends = function()
      return #(state.friends or {})
    end,
    GetFriendInfoByIndex = function(i)
      return state.friends[i]
    end,
  }
  _G.LOCALIZED_CLASS_NAMES_MALE = { SHAMAN = "Shaman", PALADIN = "Paladin" }
  _G.GetGuildRosterLastOnline = function(i)
    local off = state.guild.members[i].offline
    if off then
      return off[1], off[2], off[3], off[4]
    end
  end
  _G.UnitXPMax = function()
    return state.xpMax or 0
  end
  _G.UnitXP = function()
    return state.xp or 0
  end
  _G.GetXPExhaustion = function()
    return state.rested
  end
  -- state.buffs: the player's buffs, in order: a spell ID, or { id, name,
  -- count, duration, expires } for one with stacks and a timer.
  _G.UnitBuff = function(_, i)
    local b = (state.buffs or {})[i]
    if type(b) == "table" then
      return b.name, nil, b.count or 0, nil, b.duration or 0, b.expires or 0, "player", false, false, b.id
    elseif b then
      return "Buff " .. b, nil, 0, nil, 0, 0, "player", false, false, b
    end
  end
  _G.GetTime = function()
    return state.uptime or 0
  end
  _G.IsResting = function()
    return state.resting
  end
  -- Worn items: state.worn is { [slot id] = { id, name, level, quality } }.
  -- state.unloaded leaves links out, as just after login.
  local function item(id)
    for _, it in pairs(state.worn or {}) do
      if it.id == id then
        return it
      end
    end
  end
  local function idOf(link)
    return tonumber(tostring(link):match("item:(%d+)"))
  end
  _G.GetInventoryItemID = function(_, slot)
    return state.worn and state.worn[slot] and state.worn[slot].id
  end
  _G.GetInventoryItemLink = function(_, slot)
    local it = state.worn and state.worn[slot]
    if it and not state.unloaded then
      return "|cffffffff|Hitem:" .. it.id .. "::|h[" .. it.name .. "]|h|r"
    end
  end
  _G.C_Item = {
    GetItemInfoInstant = function(link)
      return idOf(link), nil, nil, "INVTYPE_HEAD", 134400
    end,
    GetItemInfo = function(link)
      local it = item(idOf(link))
      if it then
        return it.name, link, it.quality
      end
    end,
    GetDetailedItemLevelInfo = function(link)
      local it = item(idOf(link))
      return it and it.level
    end,
    RequestLoadItemDataByID = function() end,
  }
  -- The backpack and a quiver (family 1): state.bag and state.quiver are
  -- { size, [slot] = { id, name, count } }. state.unloaded leaves names out.
  -- The bank: state.bank is { size, [slot] = { id, name, count } }, in bank tab 6.
  _G.Enum = _G.Enum or {}
  _G.Enum.TooltipDataType = { Item = 0, Spell = 1 }
  local function bagAt(bag)
    if bag == 0 then
      return state.bag
    elseif bag == 6 then
      return state.bank
    end
    return bag == 1 and state.quiver or nil
  end
  _G.Enum.BagIndex = { CharacterBankTab_1 = 6 }
  _G.C_Container = {
    GetContainerNumSlots = function(bag)
      return bagAt(bag) and bagAt(bag).size or 0
    end,
    GetContainerNumFreeSlots = function(bag)
      local used = 0
      for slot in pairs(bagAt(bag) or {}) do
        used = used + (type(slot) == "number" and 1 or 0)
      end
      return bagAt(bag) and bagAt(bag).size - used or 0, bag == 1 and 1 or 0
    end,
    GetContainerItemInfo = function(bag, slot)
      local it = bagAt(bag) and bagAt(bag)[slot]
      local name = it and not state.unloaded and it.name or ""
      local link = it and ("|Hitem:" .. it.id .. "::|h[" .. name .. "]|h")
      return it and { itemID = it.id, hyperlink = link, stackCount = it.count }
    end,
  }
  -- Professions: state.professions is a list of { line, name, skill, max }.
  _G.GetProfessions = function()
    local list = state.professions or {}
    return list[1] and 1, list[2] and 2, nil, list[3] and 3, list[4] and 4, list[5] and 5
  end
  _G.GetProfessionInfo = function(index)
    local p = state.professions[index]
    if p.nothing then
      return nil
    end
    return p.name, 0, p.skill, p.max, 0, 0, p.line
  end
  -- The mailbox: state.inbox is a list of { sender, subject, money, days,
  -- returned, canReply, items = { { id, name, count } } }; state.inboxTotal is
  -- how many there are when that is more than the game shows. state.outgoing
  -- is what's attached to the mail being sent.
  _G.GetInboxNumItems = function()
    local shown = #(state.inbox or {})
    return shown, state.inboxTotal or shown
  end
  _G.GetInboxHeaderInfo = function(i)
    local m = state.inbox[i]
    local count = #(m.items or {})
    local canReply = m.canReply ~= false
    return nil, nil, m.sender, m.subject, m.money or 0, 0, m.days, count, false, m.returned, false, canReply
  end
  _G.GetInboxItem = function(i, slot)
    local it = (state.inbox[i].items or {})[slot]
    if it then
      return it.name, it.id, 0, it.count, 1
    end
  end
  _G.GetInboxItemLink = function(i, slot)
    local it = (state.inbox[i].items or {})[slot]
    return it and ("|Hitem:" .. it.id .. "::|h[" .. it.name .. "]|h")
  end
  _G.GetSendMailItem = function(slot)
    local it = (state.outgoing or {})[slot]
    if it then
      return it.name, it.id, 0, it.count, 1
    end
  end
  _G.GetSendMailItemLink = function(slot)
    local it = (state.outgoing or {})[slot]
    return it and ("|Hitem:" .. it.id .. "::|h[" .. it.name .. "]|h")
  end
  _G.GetSendMailMoney = function()
    return state.outgoingMoney or 0
  end
  W.hooks = {}
  _G.hooksecurefunc = function(name, fn)
    W.hooks[name] = fn
  end
  W.linked = {}
  _G.IsModifiedClick = function()
    return state.shift == true
  end
  _G.HandleModifiedItemClick = function(link)
    table.insert(W.linked, link)
  end
  _G.IsShiftKeyDown = function()
    return false
  end
  _G.IsMouseButtonDown = function()
    return false
  end
  _G.GetCursorPosition = function()
    return 0, 0
  end
  _G.IsControlKeyDown = function()
    return state.ctrl == true
  end
  -- An open profession window: state.trade = { name, line, recipes = { { id,
  -- name, learned, categoryID, profession } }, categories = { [id] = name } },
  -- or nil when none is open. A recipe's profession defaults to the window's.
  _G.C_TradeSkillUI = {
    IsTradeSkillReady = function()
      return state.trade ~= nil
    end,
    IsTradeSkillLinked = function()
      return false
    end,
    IsTradeSkillGuild = function()
      return false
    end,
    GetBaseProfessionInfo = function()
      return state.trade and { professionName = state.trade.name, professionID = state.trade.line } or {}
    end,
    GetAllRecipeIDs = function()
      local ids = {}
      for _, r in ipairs(state.trade and state.trade.recipes or {}) do
        ids[#ids + 1] = r.id
      end
      return ids
    end,
    GetRecipeInfo = function(id)
      for _, r in ipairs(state.trade and state.trade.recipes or {}) do
        if r.id == id then
          return { name = r.name, learned = r.learned, categoryID = r.categoryID, relativeDifficulty = 1 }
        end
      end
    end,
    GetProfessionInfoByRecipeID = function(id)
      for _, r in ipairs(state.trade and state.trade.recipes or {}) do
        if r.id == id then
          return { professionName = r.profession or state.trade.name, professionID = state.trade.line }
        end
      end
    end,
    GetCategoryInfo = function(id)
      local name = state.trade and state.trade.categories and state.trade.categories[id]
      return name and { name = name, uiOrder = id } or nil
    end,
    -- state.cooldowns = { [recipe id] = seconds left }
    GetRecipeCooldown = function(id)
      return state.cooldowns and state.cooldowns[id], false, 0, 0
    end,
    GetRecipeSchematic = function(id)
      for _, r in ipairs(state.trade and state.trade.recipes or {}) do
        if r.id == id then
          local slots = {}
          for i, g in ipairs(r.reagents or {}) do
            slots[i] = { reagents = { { itemID = g[1] } }, quantityRequired = g[2] }
          end
          return { outputItemID = r.item, reagentSlotSchematics = slots }
        end
      end
    end,
  }
  -- Item tooltip hooks: W.tooltipCalls holds each post-call, by data type.
  W.tooltipCalls = {}
  _G.TooltipDataProcessor = {
    AddTooltipPostCall = function(kind, fn)
      W.tooltipCalls[kind] = W.tooltipCalls[kind] or {}
      table.insert(W.tooltipCalls[kind], fn)
    end,
  }
  _G.ItemRefTooltip = fakeObject("ItemRefTooltip")
  _G.GetBuildInfo = function()
    return "1.60.1", "60000", "Nov 1 2026", 16001
  end
  -- /played: counts requests; a test answers with W.fire("TIME_PLAYED_MSG", ...).
  -- ChatFrame1 listens for the answer, like the real chat window.
  W.playedRequests = 0
  _G.RequestTimePlayed = function()
    W.playedRequests = W.playedRequests + 1
  end
  _G.NUM_CHAT_WINDOWS = 1
  _G.ChatFrame1 = fakeObject("ChatFrame")
  _G.ChatFrame1:RegisterEvent("TIME_PLAYED_MSG")
  _G.GetLocale = function()
    return "enUS"
  end
  -- Like the real one, the first line is whoever called it (level 1), so
  -- state.stack is everything below that.
  _G.debugstack = function(start)
    local lines = { "Interface/AddOns/Emberkeep/App.lua:90: in function <handler>" }
    for line in (state.stack or ""):gmatch("[^\n]+") do
      lines[#lines + 1] = line
    end
    return table.concat(lines, "\n", math.min(start or 1, #lines + 1))
  end
  -- The game's error handler: records what reaches it, like BugSack would.
  W.caught = {}
  local handler = function(msg)
    table.insert(W.caught, msg)
  end
  _G.geterrorhandler = function()
    return handler
  end
  _G.seterrorhandler = function(fn)
    handler = fn
  end
end

-- Bundled libraries are pinned upstream code, so the smoke test swaps them
-- for a LibStub that records what our code registers.
function W.fakeLibs()
  W.icons = {}
  local ldb = {
    NewDataObject = function(_, name, obj)
      W.icons[name] = { obj = obj, shown = nil }
      return obj
    end,
  }
  local dbicon = {
    Register = function(_, name, _, db)
      W.icons[name].db = db
    end,
    Show = function(_, name)
      W.icons[name].shown = true
    end,
    Hide = function(_, name)
      W.icons[name].shown = false
    end,
  }
  _G.LibStub = function(major)
    return ({ ["LibDataBroker-1.1"] = ldb, ["LibDBIcon-1.0"] = dbicon })[major]
  end
end

-- Loads every file the TOC lists, in order, with one shared namespace.
function W.loadToc(toc, addonName)
  W.fakeLibs()
  local ns = {}
  local dir = toc:match("^(.*)/[^/]+$")
  for line in io.lines(toc) do
    line = line:gsub("%s+$", "")
    if line ~= "" and not line:match("^#") and not line:match("^Libs\\") then
      local chunk = assert(loadfile(dir .. "/" .. line:gsub("\\", "/")))
      chunk(addonName, ns)
    end
  end
  return ns
end

-- Sends an event to every frame registered for it.
function W.fire(event, ...)
  for _, f in ipairs(W.frames) do
    if f._events[event] and f._scripts.OnEvent then
      f._scripts.OnEvent(f, event, ...)
    end
  end
end

return W
