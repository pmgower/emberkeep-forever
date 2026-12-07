-- BuffBar: a movable row of buff buttons, one for each buff the character is
-- missing. Click one to eat, use or cast what gives it back. Right-click a
-- button to unlock it and drag it somewhere else. Empty when nothing is missing.
--
-- The buttons are secure action buttons, so a click can use an item or cast
-- a spell. The game won't let addons change those during combat, so the row
-- hides when combat starts and comes back, updated, when it ends.
--
-- What goes on the row comes from sources (BuffBar.AddSource). Each returns a
-- list of buttons: { key, icon, badge, action, empty, onClick, menu, menuHint, tooltip = { title, lines } },
-- where menu(root) adds a button's own entries to its Shift-right-click menu (every
-- button's menu also opens Emberkeep's options) and menuHint says what they are.
-- where action is what a click runs securely ({ type = "item", item } or
-- { type = "spell", spell, unit } or { type = "macro", macrotext }) and onClick a plain function
-- run after it (for what needs no secure button, like a whisper).
-- or nil when it can't tell right now, which keeps its buttons as they are.
local _, ns = ...
local BuffBar = {}
ns.BuffBar = BuffBar

local SIZE, GAP = 36, 4
local REFRESH_DELAY = 0.3
local SCALE_STEP, MIN_SCALE, MAX_SCALE = 0.1, 0.5, 2
local FALLBACK_ICON = 134400 -- the question mark

local bar
local buttons = {} -- the pool, reused in order
local sources = {}
local last = {} -- each source's last answer, kept when it can't tell
local queued = false

local function settings()
  return ns.db and ns.db.settings
end

local function inCombat()
  return ns.Game.InCombat()
end

-- Adds a source of buttons. Sources are drawn in the order they're added.
function BuffBar.AddSource(fn)
  sources[#sources + 1] = fn
end

local function place()
  bar:ClearAllPoints()
  local p = settings() and settings().buffBar
  if type(p) == "table" and p[1] then
    bar:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  else
    -- Above the action bars, out of the way, until the player moves it.
    bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 200)
  end
end

-- Right-click unlocks the row (see Mover): then a drag moves it and a left
-- click does nothing, so moving it never casts.
local mover

local function unlocked()
  return mover and mover:Unlocked() or false
end

local function showTooltip(button)
  local b = button.reminder
  if not b then
    return
  end
  GameTooltip:SetOwner(button, "ANCHOR_BOTTOM")
  GameTooltip:AddLine(b.tooltip and b.tooltip.title or "Emberkeep")
  for _, line in ipairs(b.tooltip and b.tooltip.lines or {}) do
    GameTooltip:AddLine(line, 1, 1, 1, true)
  end
  GameTooltip:AddLine("Shift-right-click: " .. (b.menuHint or "Emberkeep options") .. ".", 0.6, 0.6, 0.6)
  if mover then
    GameTooltip:AddLine(mover:Hint())
    if mover:Unlocked() then
      GameTooltip:AddLine("Ctrl + mouse wheel to resize.", 0.3, 0.9, 0.3)
    end
  end
  GameTooltip:Show()
end

local function newButton(i)
  local b =
    CreateFrame("Button", "EmberkeepBuffButton" .. i, bar, "SecureActionButtonTemplate,BackdropTemplate")
  b:SetSize(SIZE, SIZE)
  -- On release only, like Enhance QoL's buttons on Forever. Registering
  -- down as well ran each click twice (two casts, and food eaten and then
  -- interrupted). Left click runs the action; right click has none, and
  -- PostClick uses it to lock or unlock the row.
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetAttribute("useOnKeyDown", false)
  if b.SetBackdrop then
    b:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  end
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 1, -1)
  b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
  b.cooldown:SetAllPoints(b.icon)
  b.badge = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  b.badge:SetPoint("BOTTOMRIGHT", -2, 2)
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  if mover then
    mover:Handle(b, { rightClick = false })
  end
  -- Ctrl + mouse wheel resizes the row while it's unlocked.
  b:EnableMouseWheel(true)
  b:SetScript("OnMouseWheel", function(_, delta)
    if mover then
      mover:Wheel(delta)
    end
  end)
  b:SetScript("PostClick", function(self, mouse)
    if mouse == "RightButton" and self.reminder and IsShiftKeyDown and IsShiftKeyDown() then
      BuffBar.Menu(self, self.reminder)
      return
    end
    if mouse == "RightButton" then
      if mover then
        mover:Toggle()
      end
      showTooltip(self)
      return
    end
    local r = self.reminder
    if r and r.onClick and not unlocked() then
      r.onClick()
    end
    -- The buff lands a moment later; redraw so the next click goes to the
    -- next one who lacks it.
    BuffBar.Queue()
  end)
  b:SetScript("OnEnter", showTooltip)
  b:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  return b
end

local function create()
  bar = CreateFrame("Frame", "EmberkeepBuffBar", UIParent)
  bar:SetSize(SIZE, SIZE)
  bar:SetFrameStrata("MEDIUM")
  bar:SetScale(settings() and settings().buffBarScale or 1)
  -- Without Mover (a TOC missing its line) the row still works, it just
  -- can't be moved.
  mover = ns.Mover
    and ns.Mover.New(bar, {
      save = function(p, rp, x, y)
        settings().buffBar = { p, rp, x, y }
      end,
      resize = function(step)
        BuffBar.SetScale((settings().buffBarScale or 1) + step * SCALE_STEP)
      end,
      changed = function()
        BuffBar.Refresh()
      end,
    })
  place()
  bar:Hide()
end

-- The secure action a click runs: { type, item } or { type, spell, unit }.
local function setAction(b, action)
  action = action or {}
  b:SetAttribute("type1", action.type)
  b:SetAttribute("item1", action.item)
  b:SetAttribute("spell1", action.spell)
  b:SetAttribute("unit1", action.unit)
  b:SetAttribute("macrotext1", action.macrotext)
end

local function paint(b, reminder)
  local edge = mover and mover:EdgeColor() or ns.Window.Current().edge
  if b.SetBackdropBorderColor then
    b:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
  end
  b.reminder = reminder
  b.icon:SetTexture(reminder.icon or FALLBACK_ICON)
  b.icon:SetDesaturated(reminder.empty and true or false)
  b.badge:SetText(reminder.badge or "")
  setAction(b, not unlocked() and reminder.action or nil)
  local start, duration = 0, 0
  if reminder.cooldown then
    start, duration = reminder.cooldown()
  end
  if duration > 0 then
    b.cooldown:SetCooldown(start, duration)
  else
    b.cooldown:SetCooldown(0, 0)
  end
end

-- A button's Shift-right-click menu: its own entries, then Emberkeep's options.
function BuffBar.Menu(owner, reminder)
  if not (MenuUtil and MenuUtil.CreateContextMenu) then
    if ns.OptionsPage then
      ns.OptionsPage.Open()
    end
    return
  end
  GameTooltip:Hide()
  MenuUtil.CreateContextMenu(owner, function(_, root)
    if reminder.menu then
      reminder.menu(root)
    end
    root:CreateButton("Emberkeep options", function()
      ns.OptionsPage.Open()
    end)
  end)
end

-- Everything the sources want shown, in order.
local function collect()
  local list = {}
  for i, source in ipairs(sources) do
    local ok, answer = pcall(source)
    if not ok then
      ns.App.NoteError(ns.Feedback.ShortError("buff buttons: " .. tostring(answer)))
      answer = nil
    end
    if answer then
      last[i] = answer
    end
    for _, b in ipairs(last[i] or {}) do
      list[#list + 1] = b
    end
  end
  return list
end

-- Redraws the row from the sources. Only out of combat.
function BuffBar.Refresh()
  queued = false
  if not (bar and settings()) or inCombat() then
    return
  end
  local list = settings().buffButtons and collect() or {}
  for i, reminder in ipairs(list) do
    local b = buttons[i] or newButton(i)
    buttons[i] = b
    b:ClearAllPoints()
    b:SetPoint("LEFT", bar, "LEFT", (i - 1) * (SIZE + GAP), 0)
    paint(b, reminder)
    b:Show()
  end
  for i = #list + 1, #buttons do
    buttons[i].reminder = nil
    setAction(buttons[i], nil)
    buttons[i]:Hide()
  end
  if #list == 0 then
    bar:Hide()
    return
  end
  bar:SetWidth(#list * SIZE + (#list - 1) * GAP)
  bar:Show()
end

-- Several changes close together make one redraw.
function BuffBar.Queue()
  local s = settings()
  if queued or not (s and s.buffButtons) then
    return
  end
  queued = true
  if C_Timer and C_Timer.After then
    C_Timer.After(REFRESH_DELAY, BuffBar.Refresh)
  else
    BuffBar.Refresh()
  end
end

-- Unlocked, a drag moves the row and clicks do nothing. Not in combat.
function BuffBar.SetUnlocked(on)
  if mover then
    mover:SetUnlocked(on)
  end
end

function BuffBar.Unlocked()
  return unlocked()
end

-- The row's size, from MIN_SCALE to MAX_SCALE. Not in combat.
function BuffBar.SetScale(scale)
  if not (bar and settings()) or inCombat() then
    return
  end
  scale = math.max(MIN_SCALE, math.min(MAX_SCALE, math.floor(scale * 10 + 0.5) / 10))
  settings().buffBarScale = scale
  bar:SetScale(scale)
end

-- /emberkeep reset: back to its default spot.
function BuffBar.Reset()
  if bar and settings() and not inCombat() then
    settings().buffBar = nil
    settings().buffBarScale = nil
    bar:SetScale(1)
    place()
  end
end

local EVENTS = {
  "PLAYER_ENTERING_WORLD",
  "PLAYER_LEVEL_UP",
  "BAG_UPDATE_DELAYED",
  "BAG_UPDATE_COOLDOWN",
  "GET_ITEM_INFO_RECEIVED",
  "PLAYER_DEAD",
  "PLAYER_ALIVE",
  "PLAYER_UNGHOST",
  "PLAYER_REGEN_DISABLED",
  "PLAYER_REGEN_ENABLED",
  "GROUP_ROSTER_UPDATE",
  "SPELLS_CHANGED",
  "UNIT_CONNECTION",
  "UNIT_AURA",
  "UNIT_INVENTORY_CHANGED", -- a weapon swapped, or its buff put on or run out
}

-- Party members walk in and out of range without an event, so in a group
-- the row is redrawn every few seconds as well. So is it while a source asks
-- for it with BuffBar.WantTick (XP food missing: its tooltip may still be
-- loading; a weapon buff counting down to its last 2 minutes).
local GROUP_TICK = 5
local tickers = {}

function BuffBar.WantTick(source, on)
  tickers[source] = on and true or nil
end

function BuffBar.Ticking()
  return next(tickers) ~= nil
end

local function handle(event, unit)
  local u = tostring(unit)
  if event == "UNIT_AURA" and not (u == "player" or u:find("^party%d$") or u:find("^raid%d+$")) then
    return -- target, nameplates
  end
  if event == "UNIT_INVENTORY_CHANGED" and unit ~= "player" then
    return
  end
  if event == "PLAYER_REGEN_DISABLED" then
    -- The last moment before combat locks the buttons. Locked again, so
    -- they cast after combat.
    if mover then
      mover:SetUnlocked(false)
    end
    if bar then
      bar:Hide()
    end
    return
  end
  BuffBar.Queue()
end

function BuffBar.Init()
  if bar then
    return
  end
  create()
  local events = CreateFrame("Frame")
  for _, e in ipairs(EVENTS) do
    events:RegisterEvent(e)
  end
  events:SetScript("OnEvent", function(_, event, unit)
    local ok, err = pcall(handle, event, unit)
    if not ok then
      ns.App.NoteError(ns.Feedback.ShortError(event .. ": " .. tostring(err)))
    end
  end)
  if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(GROUP_TICK, function()
      if (IsInGroup and IsInGroup()) or BuffBar.Ticking() then
        BuffBar.Queue()
      end
    end)
  end
  BuffBar.Queue()
end

-- Turns the row on or off (the option and /emberkeep buffs).
function BuffBar.Apply()
  BuffBar.Refresh()
end

-- For the specs: the buttons now on the row.
function BuffBar.Shown()
  local list = {}
  for _, b in ipairs(buttons) do
    if b.reminder and b:IsShown() then
      list[#list + 1] = b.reminder
    end
  end
  return list
end
