-- XpBuffButtons: the buff row's XP buttons. Reads the buffs and bags, asks
-- XpBuffs what's missing and turns each answer into a button.
local _, ns = ...
local XpBuffButtons = {}
ns.XpBuffButtons = XpBuffButtons

local FOOD_ICON = 133974 -- a drumstick, for food you don't have
local FOOD_HELP = "+5% XP from kills while Well Fed."

-- The character's own pick of XP food, an item ID, or nil to let
-- Emberkeep choose. Kept per character: each alt wants its own stat.
local function character()
  local key = ns.Game.CurrentKey()
  return key and ns.db.characters[key]
end

function XpBuffButtons.Preferred()
  local c = character()
  return c and c.xpFood
end

function XpBuffButtons.SetPreferred(id)
  local c = character()
  if c then
    c.xpFood = id
    ns.BuffBar.Queue()
    if ns.OptionsPage and ns.OptionsPage.Refresh then
      ns.OptionsPage.Refresh()
    end
  end
end

-- The next pick along, for the options page: Emberkeep's choice, then each
-- food in turn, wrapping round.
function XpBuffButtons.StepPreferred(by)
  local order = { false }
  for _, c in ipairs(XpBuffButtons.Choices()) do
    order[#order + 1] = c.id
  end
  local mine, at = XpBuffButtons.Preferred() or false, 1
  for i, id in ipairs(order) do
    if id == mine then
      at = i
    end
  end
  XpBuffButtons.SetPreferred(order[(at - 1 + by) % #order + 1] or nil)
end

-- The XP food a character can pick from: those in the bags, plus their
-- pick when it has run out, as { id, name, count }.
function XpBuffButtons.Choices()
  local list, mine, seen = {}, XpBuffButtons.Preferred(), false
  for _, f in ipairs(ns.Items.WellFedFoods()) do
    list[#list + 1] = { id = f.id, name = ns.Items.Name(f.id) or ("item " .. f.id), count = f.count }
    seen = seen or f.id == mine
  end
  if mine and not seen then
    list[#list + 1] = { id = mine, name = ns.Items.Name(mine) or ("item " .. mine), count = 0 }
  end
  return list
end

-- What the pick is, for the options page: "Emberkeep chooses", or the food.
function XpBuffButtons.PickLabel()
  local mine = XpBuffButtons.Preferred()
  if not mine then
    return "Emberkeep chooses"
  end
  for _, c in ipairs(XpBuffButtons.Choices()) do
    if c.id == mine then
      return c.count > 0 and c.name or c.name .. " (none left)"
    end
  end
  return "item " .. mine
end

-- The Shift-right-click menu: the XP foods in the bags to pick from.
local function foodMenu(root)
  local mine = XpBuffButtons.Preferred()
  root:CreateTitle("Your XP food")
  for _, f in ipairs(XpBuffButtons.Choices()) do
    local label = (f.id == mine and "* " or "") .. f.name .. " (" .. f.count .. ")"
    root:CreateButton(label, function()
      XpBuffButtons.SetPreferred(f.id)
    end)
  end
  root:CreateButton((mine == nil and "* " or "") .. "Let Emberkeep choose", function()
    XpBuffButtons.SetPreferred(nil)
  end)
end

local function pickLine(r)
  if r.picked then
    return "Your pick of XP food."
  elseif r.pickOut then
    local name = ns.Items.Name(XpBuffButtons.Preferred()) or "Your pick"
    return name .. " has run out, so this is the next XP food in your bags."
  end
  return nil
end

local function foodButton(r)
  if r.empty then
    return {
      key = "food",
      icon = FOOD_ICON,
      empty = true,
      menu = foodMenu,
      menuHint = "choose your XP food, or options",
      tooltip = {
        title = "XP food",
        lines = {
          "You're not Well Fed, and there's no food in your bags that makes you Well Fed.",
          FOOD_HELP,
        },
      },
    }
  end
  local name = ns.Items.Name(r.item) or "food"
  local lines = { "You're not Well Fed. Click to eat " .. name .. ".", FOOD_HELP }
  local pick = pickLine(r)
  if pick then
    table.insert(lines, 2, pick)
  end
  return {
    key = "food",
    icon = ns.Items.Icon(r.item),
    badge = ns.XpBuffs.Badge(r),
    action = ns.XpBuffs.Action(r.item),
    menu = foodMenu,
    menuHint = "choose your XP food, or options",
    tooltip = { title = "XP food", lines = lines },
  }
end

local function bagButton(r)
  local item = r.item
  return {
    key = "bag",
    icon = ns.Items.Icon(item),
    badge = ns.XpBuffs.Badge(r),
    action = ns.XpBuffs.Action(item),
    cooldown = function()
      return ns.Items.Cooldown(item)
    end,
    tooltip = {
      title = "Sleeping bag",
      lines = {
        string.format("Well-Rested: %d of %d stacks.", r.stacks, ns.XpBuffs.BAG_MAX_STACKS),
        "Click to lie down in your Cozy Sleeping Bag: +1% XP a stack, for 2 hours.",
      },
    },
  }
end

-- The source for BuffBar: nil when the buffs can't be read right now.
function XpBuffButtons.List()
  local s = ns.db.settings
  local reminders = ns.XpBuffs.Reminders({
    level = ns.Game.Sighting().level,
    maxLevel = ns.Game.MaxLevel(),
    dead = ns.Game.IsDead(),
    auras = ns.Game.PlayerBuffs(),
    foods = s.foodButton and ns.Items.WellFedFoods() or {},
    preferred = XpBuffButtons.Preferred(),
    bagCount = ns.Items.Count(ns.XpBuffs.BAG_ITEM),
    inBag = ns.Game.InSleepingBag(),
    show = { food = s.foodButton, bag = s.bagButton },
  })
  if not reminders then
    return nil
  end
  -- While food is missing, look again every few seconds: a food's XP line
  -- loads after the rest of its tooltip, with no event to say so.
  ns.BuffBar.wantsTick = false
  for _, r in ipairs(reminders) do
    if r.key == "food" then
      ns.BuffBar.wantsTick = true
    end
  end
  local list = {}
  for _, r in ipairs(reminders) do
    list[#list + 1] = r.key == "bag" and bagButton(r) or foodButton(r)
  end
  return list
end

ns.BuffBar.AddSource(XpBuffButtons.List)
