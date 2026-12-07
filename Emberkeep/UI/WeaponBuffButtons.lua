-- WeaponBuffButtons: the buff row's weapon buttons, one for each hand with no
-- temporary buff (or under 2 minutes left) when the character has something
-- to put on it: a stone, oil or poison from the bags, or a shaman imbue.
-- Each hand keeps the character's own pick, like XP food.
local _, ns = ...
local WeaponBuffButtons = {}
ns.WeaponBuffButtons = WeaponBuffButtons

local function character()
  local key = ns.Game.CurrentKey()
  return key and ns.db.characters[key]
end

-- The character's pick for a hand ("main" or "off"): an item ID, a spell
-- name, or nil to let Emberkeep choose.
function WeaponBuffButtons.Preferred(hand)
  local c = character()
  return c and c.weaponBuffs and c.weaponBuffs[hand]
end

function WeaponBuffButtons.SetPreferred(hand, pick)
  local c = character()
  if not c then
    return
  end
  c.weaponBuffs = c.weaponBuffs or {}
  c.weaponBuffs[hand] = pick
  ns.BuffBar.Queue()
  if ns.OptionsPage and ns.OptionsPage.Refresh then
    ns.OptionsPage.Refresh()
  end
end

local function knownImbues()
  local list = {}
  local _, class = UnitClass("player")
  if class ~= "SHAMAN" then
    return list
  end
  for _, name in ipairs(ns.WeaponBuffs.IMBUES.main) do
    if ns.Group.KnownSpell(name) then
      list[#list + 1] = name
    end
  end
  return list
end

-- Everything WeaponBuffs needs, read from the game.
local function reading()
  local _, class = UnitClass("player")
  local c = character()
  return {
    class = class,
    level = ns.Game.Sighting().level,
    dead = ns.Game.IsDead(),
    weapons = ns.Items.Weapons(),
    enchants = ns.Items.WeaponEnchants(),
    items = ns.Items.WeaponBuffItems(),
    imbues = knownImbues(),
    picks = c and c.weaponBuffs or {},
  }
end

local function choiceName(c)
  return c.spell or ns.Items.Name(c.item) or ("item " .. tostring(c.item))
end

-- What a hand can take, for the menu and the options page, as
-- { value, name, count }, plus the pick when it's not to hand.
function WeaponBuffButtons.Choices(hand)
  local list, mine, seen = {}, WeaponBuffButtons.Preferred(hand), false
  for _, c in ipairs(ns.WeaponBuffs.Candidates(reading(), hand)) do
    list[#list + 1] = { value = c.item or c.spell, name = choiceName(c), count = c.count }
    seen = seen or c.item == mine or c.spell == mine
  end
  if mine and not seen then
    local name = type(mine) == "number" and (ns.Items.Name(mine) or ("item " .. mine)) or mine
    list[#list + 1] = { value = mine, name = name, count = 0, out = true }
  end
  return list
end

local function choiceLabel(c)
  if c.out then
    return c.name .. " (none to hand)"
  end
  return c.count and (c.name .. " (" .. c.count .. ")") or c.name
end
WeaponBuffButtons.ChoiceLabel = choiceLabel

-- The pick for the options page: "Emberkeep chooses", or the item or spell.
function WeaponBuffButtons.PickLabel(hand)
  local mine = WeaponBuffButtons.Preferred(hand)
  if mine == nil then
    return "Emberkeep chooses"
  end
  for _, c in ipairs(WeaponBuffButtons.Choices(hand)) do
    if c.value == mine then
      return c.out and c.name .. " (none to hand)" or c.name
    end
  end
  return tostring(mine)
end

local HAND_NAME = { main = "main hand", off = "off hand" }

local function menuFor(hand, label)
  return function(root)
    local mine = WeaponBuffButtons.Preferred(hand)
    root:CreateTitle(label .. ": your weapon buff")
    for _, c in ipairs(WeaponBuffButtons.Choices(hand)) do
      root:CreateButton((c.value == mine and "* " or "") .. choiceLabel(c), function()
        WeaponBuffButtons.SetPreferred(hand, c.value)
      end)
    end
    root:CreateButton((mine == nil and "* " or "") .. "Let Emberkeep choose", function()
      WeaponBuffButtons.SetPreferred(hand, nil)
    end)
  end
end

local function icon(b)
  if b.spell then
    local spell = ns.Group.KnownSpell(b.spell)
    return spell and spell.icon
  end
  return ns.Items.Icon(b.item)
end

local function button(b)
  local name = b.spell or ns.Items.Name(b.item) or "it"
  local where = b.twoHand and "two-hander" or HAND_NAME[b.hand]
  local lines = {}
  if b.msLeft then
    lines[1] = string.format(
      "The buff on your %s runs out in %s. Click to put %s on it.",
      where,
      ns.WeaponBuffs.TimeLeft(b.msLeft),
      name
    )
  else
    lines[1] = string.format("Your %s has no buff. Click to put %s on it.", where, name)
  end
  if b.picked then
    lines[#lines + 1] = "Your pick for this hand."
  elseif b.pickOut then
    local mine = WeaponBuffButtons.Preferred(b.hand)
    local mineName = type(mine) == "number" and (ns.Items.Name(mine) or "Your pick") or tostring(mine)
    lines[#lines + 1] = mineName .. " isn't to hand, so this is the next best."
  end
  return {
    key = b.key,
    icon = icon(b),
    badge = ns.WeaponBuffs.Badge(b),
    action = ns.WeaponBuffs.Action(b),
    menu = menuFor(b.hand, b.label),
    menuHint = "choose what goes on this hand, or options",
    tooltip = { title = b.label, lines = lines },
  }
end

-- The source for BuffBar: nil when the enchants can't be read right now.
function WeaponBuffButtons.List()
  if not ns.db.settings.weaponButtons then
    ns.BuffBar.WantTick("weapon", false)
    return {}
  end
  local r = reading()
  local reminders = ns.WeaponBuffs.Reminders(r)
  if not reminders then
    return nil
  end
  -- A buff counting down crosses 2 minutes with no event, so look again
  -- every few seconds while one is on.
  local running = false
  for _, e in pairs(r.enchants) do
    running = running or e.has
  end
  ns.BuffBar.WantTick("weapon", running)
  local list = {}
  for _, b in ipairs(reminders) do
    list[#list + 1] = button(b)
  end
  return list
end

ns.BuffBar.AddSource(WeaponBuffButtons.List)
