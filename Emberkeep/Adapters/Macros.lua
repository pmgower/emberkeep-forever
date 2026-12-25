-- Macros: keeps three account macros (EK Drink, EK Health, EK Bandage) using
-- the best food, drink, potion and bandage in the bags. Macros can only be
-- changed out of combat, so changes during a fight wait for it to end.
local _, ns = ...
local Macros = {}
ns.Macros = Macros

local secret = issecretvalue or function()
  return false
end

local function plain(v)
  if v == nil or secret(v) then
    return nil
  end
  return v
end

local ICON = "INV_Misc_QuestionMark" -- #showtooltip swaps in the item's icon
local DELAY, RETRY = 0.5, 2

local queued = false

local function firstAid()
  local reading = ns.Game.Professions()
  if not reading then
    return nil
  end
  for _, p in ipairs(reading.list) do
    if p.name == "First Aid" then
      return p.skill
    end
  end
  if reading.unread then
    return nil -- not loaded yet: don't rule out any bandage
  end
  return 0
end

-- Seconds left on the cooldown of the first item of a kind, or nil without one.
local function cooldownLeft(items, kind)
  for _, it in ipairs(items) do
    if it.kind == kind then
      local start, duration = ns.Items.Cooldown(it.id)
      return math.max(0, start + duration - GetTime())
    end
  end
  return nil
end

local function stoneReady(items)
  return ns.Consumables.StoneReady(cooldownLeft(items, "healthstone") or 0, cooldownLeft(items, "potion"))
end

-- The healthstone a warlock could conjure in the next fight: the last one
-- they carried, remembered because it can't be read once it's used.
local function conjurable(items)
  local me = ns.db.characters[ns.Game.CurrentKey() or ""]
  if not me or ns.Game.Sighting().classFile ~= "WARLOCK" then
    return nil
  end
  local level = plain(UnitLevel("player")) or 1
  local stone = ns.Consumables.Pick(items, { healthstone = true }, level)
  me.healthstone = stone and stone.id or me.healthstone
  if not me.healthstone then
    return nil
  end
  if not ns.Items.Name(me.healthstone) and C_Item.RequestLoadItemDataByID then
    C_Item.RequestLoadItemDataByID(me.healthstone) -- the macro needs the game to know the item
  end
  return { id = me.healthstone }
end

local function usesMana()
  return (plain(UnitPowerMax and UnitPowerMax("player", 0)) or 0) > 0
end

local function account()
  local count = plain(GetNumMacros and (GetNumMacros())) or 0
  return count < (MAX_ACCOUNT_MACROS or 120)
end

local made = {}

local function keep(name, body)
  local index = plain(GetMacroIndexByName(name)) or 0
  if index == 0 then
    if not account() then
      return false
    end
    CreateMacro(name, ICON, body, nil)
    made[#made + 1] = name
    return true
  end
  if plain(GetMacroBody(index)) ~= body then
    EditMacro(index, name, nil, body)
  end
  return true
end

function Macros.Update()
  queued = false
  local s = ns.db and ns.db.settings
  if not (s and s.consumableMacros and CreateMacro and EditMacro and GetMacroIndexByName) then
    return
  end
  if ns.Game.InCombat() then
    return -- PLAYER_REGEN_ENABLED brings us back
  end
  local items, missing = ns.Items.Consumables()
  local level = plain(UnitLevel("player")) or 1
  local chosen =
    ns.Consumables.Choose(items, level, firstAid(), usesMana(), stoneReady(items), conjurable(items))
  local bodies = ns.Consumables.Bodies(chosen)
  made = {}
  for _, m in ipairs(ns.Consumables.MACROS) do
    keep(m.name, bodies[m.key])
  end
  if #made > 0 and DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage(
      "|cff9fd0ffEmberkeep:|r Made macros "
        .. table.concat(made, ", ")
        .. ". Drag them onto your bars from /macro (General macros)."
    )
  end
  if missing then
    Macros.Queue(RETRY)
  end
end

-- For /emberkeep debug: why EK Health holds what it does.
function Macros.Report()
  local s = ns.db and ns.db.settings
  local out = { "macros on: " .. tostring(s and s.consumableMacros) }
  for _, line in ipairs(ns.Items.HealReport()) do
    out[#out + 1] = line
  end
  local index = GetMacroIndexByName and plain(GetMacroIndexByName("EK Health")) or 0
  local body = index > 0 and plain(GetMacroBody(index)) or "no macro"
  out[#out + 1] = "EK Health: " .. body:gsub("\n", " | ")
  return out
end

-- Several bag changes close together make one update.
function Macros.Queue(delay)
  local s = ns.db and ns.db.settings
  if queued or not (s and s.consumableMacros and C_Timer and C_Timer.After) then
    return
  end
  queued = true
  C_Timer.After(delay or DELAY, Macros.Update)
end

local frame = CreateFrame("Frame")
for _, event in ipairs({
  "PLAYER_ENTERING_WORLD",
  "PLAYER_REGEN_ENABLED",
  "PLAYER_LEVEL_UP",
  "BAG_UPDATE_DELAYED",
  "BAG_UPDATE_COOLDOWN",
  "SKILL_LINES_CHANGED",
}) do
  frame:RegisterEvent(event)
end
frame:SetScript("OnEvent", function()
  Macros.Queue()
end)

-- A healthstone coming off cooldown fires nothing, so look again now and then.
if C_Timer and C_Timer.NewTicker then
  C_Timer.NewTicker(15, function()
    if not ns.Game.InCombat() then
      Macros.Queue()
    end
  end)
end
