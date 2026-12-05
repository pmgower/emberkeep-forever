-- XpBuffButtons: the buff row's XP buttons. Reads the buffs and bags, asks
-- XpBuffs what's missing and turns each answer into a button.
local _, ns = ...
local XpBuffButtons = {}
ns.XpBuffButtons = XpBuffButtons

local FOOD_ICON = 133974 -- a drumstick, for food you don't have
local FOOD_HELP = "+5% XP from kills while Well Fed."

local function foodButton(r)
  if r.empty then
    return {
      key = "food",
      icon = FOOD_ICON,
      empty = true,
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
  return {
    key = "food",
    icon = ns.Items.Icon(r.item),
    badge = ns.XpBuffs.Badge(r),
    action = ns.XpBuffs.Action(r.item),
    tooltip = {
      title = "XP food",
      lines = { "You're not Well Fed. Click to eat " .. name .. ".", FOOD_HELP },
    },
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
