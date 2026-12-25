-- Consumables: reads what a food, drink, potion or bandage does from its
-- tooltip, picks the best one in the bags, and writes the macros that use
-- them. Pure Lua. Tooltips are read in English.
local _, ns = ...
ns = ns or {}
local Consumables = {}
ns.Consumables = Consumables

-- The macros Emberkeep keeps, by key: the name shown in the macro window.
Consumables.MACROS = {
  { key = "drink", name = "EK Drink" },
  { key = "health", name = "EK Health" },
  { key = "bandage", name = "EK Bandage" },
}

local function number(text)
  return tonumber((tostring(text or ""):gsub(",", "")))
end

-- The largest amount in a "restores 455 to 585 health" phrase.
local function amount(use, what)
  local low, high = use:match("(%d[%d,]*) to (%d[%d,]*) " .. what)
  if high then
    return number(high) or number(low)
  end
  return number(use:match("(%d[%d,]*) " .. what))
end

function Consumables.IsHealthstone(name)
  return tostring(name or ""):lower():find("healthstone", 1, true) ~= nil
end

-- What an item does, from its tooltip lines (the first is its name):
-- { kind, value, skill }, or nil for anything else. Kinds: food, drink,
-- both (food and drink at once), potion, manapotion, healthstone, bandage.
function Consumables.Classify(lines)
  local name, use, skill = tostring(lines and lines[1] or ""):lower(), nil, nil
  local wellFed = false
  -- A mage's food and water: the tooltip says "Conjured Item", and the
  -- name starts with "Conjured" (in case that line hasn't loaded yet).
  local conjured = name:find("^conjured ") ~= nil
  for _, line in ipairs(lines or {}) do
    local l = tostring(line):lower()
    conjured = conjured or l == "conjured item"
    if not use and l:find("^use:") then
      use = l
    end
    skill = skill or number(l:match("requires first aid %((%d+)%)"))
    wellFed = wellFed or l:find("well fed", 1, true) ~= nil
  end
  if not use then
    return nil
  end
  if use:find("heals") and use:find("damage") then
    return { kind = "bandage", value = number(use:match("heals (%d[%d,]*)")) or 0, skill = skill or 0 }
  end
  if Consumables.IsHealthstone(name) then
    -- The game says healthstones restore "life". Only they are read that way:
    -- a Demonic Rune gives mana "at the cost of" life.
    local heals = amount(use, "life") or amount(use, "health")
    return heals and { kind = "healthstone", value = heals } or nil
  end
  local health, mana = amount(use, "health"), amount(use, "mana")
  if not (health or mana) then
    return nil
  end
  local overTime = use:find("seated", 1, true) or use:find("over %d+ sec")
  if overTime then
    if health and mana then
      local both = { kind = "both", value = health + mana, health = health, mana = mana, wellFed = wellFed }
      both.conjured = conjured or nil
      return both
    end
    return {
      kind = health and "food" or "drink",
      value = health or mana,
      wellFed = wellFed,
      conjured = conjured or nil,
    }
  end
  if mana and not health then
    return { kind = "manapotion", value = mana }
  end
  return { kind = "potion", value = health }
end

local function usable(item, level, firstAid)
  if (item.minLevel or 0) > (level or 0) then
    return false
  end
  return not (item.kind == "bandage" and firstAid and (item.skill or 0) > firstAid)
end

-- The best item of the given kinds: a mage's conjured food and water first
-- (it's free, and vanishes when its mage logs out), then plain food before
-- well-fed food (that's for the buff button), then the biggest heal, then the smaller stack to free
-- a slot, then the lower item ID so the pick doesn't flicker.
-- items: { id, count, minLevel, kind, value, skill, wellFed, conjured }. firstAid is the
-- First Aid skill, or nil when unknown.
function Consumables.Pick(items, kinds, level, firstAid)
  local best
  local function better(a, b)
    if (a.conjured or false) ~= (b.conjured or false) then
      return a.conjured == true
    end
    if (a.wellFed or false) ~= (b.wellFed or false) then
      return not a.wellFed
    end
    if (a.value or 0) ~= (b.value or 0) then
      return (a.value or 0) > (b.value or 0)
    end
    if (a.count or 0) ~= (b.count or 0) then
      return (a.count or 0) < (b.count or 0)
    end
    return a.id < b.id
  end
  for _, item in ipairs(items or {}) do
    if kinds[item.kind] and (item.count or 0) > 0 and usable(item, level, firstAid) then
      if not best or better(item, best) then
        best = item
      end
    end
  end
  return best
end

local FOOD = { food = true, both = true }
local DRINK = { drink = true, both = true }

-- Whether the healthstone goes in the macro, from the seconds left on its
-- cooldown and the potion's (nil without a potion). It gives way only to a
-- potion that is ready sooner. A second or two is the global cooldown.
function Consumables.StoneReady(stoneLeft, potionLeft)
  return stoneLeft <= 2 or potionLeft == nil or stoneLeft <= potionLeft
end

-- What each macro uses right now. usesMana: the class has mana. stoneReady:
-- see StoneReady (a stone on cooldown would stall the macro). conjurable: the
-- stone a warlock without one could conjure mid-fight ({ id }), or nil.
-- laterStone is a stone that can't be used yet but may be before the fight ends.
function Consumables.Choose(items, level, firstAid, usesMana, stoneReady, conjurable)
  local stone = Consumables.Pick(items, { healthstone = true }, level, firstAid)
  return {
    food = Consumables.Pick(items, FOOD, level, firstAid),
    drink = usesMana and Consumables.Pick(items, DRINK, level, firstAid) or nil,
    manapotion = usesMana and Consumables.Pick(items, { manapotion = true }, level, firstAid) or nil,
    potion = Consumables.Pick(items, { potion = true }, level, firstAid),
    healthstone = stoneReady and stone or nil,
    laterStone = not (stone and stoneReady) and (stone or conjurable) or nil,
    bandage = Consumables.Pick(items, { bandage = true }, level, firstAid),
  }
end

local function use(cond, item)
  return string.format("/use %sitem:%d", cond, item.id)
end

-- The macro texts, by macro key. Each starts with #showtooltip so the button
-- shows what it will use; with nothing to use, that's all it has.
function Consumables.Bodies(chosen)
  local drink = { "#showtooltip" }
  if chosen.manapotion then
    drink[#drink + 1] = use("[combat] ", chosen.manapotion)
  end
  if chosen.drink then
    drink[#drink + 1] = use("[nocombat] ", chosen.drink)
  end
  if chosen.food and not (chosen.drink and chosen.drink.id == chosen.food.id) then
    drink[#drink + 1] = use("[nocombat] ", chosen.food)
  end

  local health = { "#showtooltip" }
  local stone, potion, later = chosen.healthstone, chosen.potion, chosen.laterStone
  if stone and potion then
    -- The healthstone first, then the potion on the next press; back to the
    -- stone after combat.
    health[#health + 1] =
      string.format("/castsequence [combat] reset=combat item:%d, item:%d", stone.id, potion.id)
  elseif potion and later then
    -- A sequence waits on an item that isn't there, so the potion goes first.
    -- Macros can't change in combat: the stone is listed now, for when it's
    -- conjured or off cooldown. With no stone after all, 120 seconds without
    -- a press goes back to the potion, which is ready again by then.
    health[#health + 1] =
      string.format("/castsequence [combat] reset=combat/120 item:%d, item:%d", potion.id, later.id)
  elseif stone or potion or later then
    health[#health + 1] = use("[combat] ", stone or potion or later)
  end
  if chosen.food then
    health[#health + 1] = use("[nocombat] ", chosen.food)
  end

  local bandage = { "#showtooltip" }
  if chosen.bandage then
    bandage[#bandage + 1] = use("[nochanneling] ", chosen.bandage)
  end

  return {
    drink = table.concat(drink, "\n"),
    health = table.concat(health, "\n"),
    bandage = table.concat(bandage, "\n"),
  }
end

return Consumables
