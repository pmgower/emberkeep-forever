-- XpBuffs: which XP buffs the character is missing, and what to click to get
-- each one back. Pure Lua: the adapters read the buffs and bags, the buff
-- buttons draw what this returns.
--
-- Two buffs so far, both for levelling:
--   XP food: any Well Fed buff. On Forever all cooked food gives +5% XP from
--     kills while Well Fed (Well Fed XP Boost, spell 1243969).
--   Sleeping bag: the Cozy Sleeping Bag's "Well-Rested", +1% XP a stack, up
--     to 3 stacks, for 2 hours. Lying in the bag adds the stacks.
local _, ns = ...
ns = ns or {}
local XpBuffs = {}
ns.XpBuffs = XpBuffs

XpBuffs.BAG_ITEM = 211527 -- Cozy Sleeping Bag
XpBuffs.BAG_XP_AURA = 429959 -- its "Well-Rested" (/emberkeep debug, 2026-11-27)
XpBuffs.BAG_MAX_STACKS = 3
XpBuffs.FOOD_XP_AURA = 1243969 -- Well Fed XP Boost

-- The buttons, in the order they're drawn.
XpBuffs.KEYS = { "food", "bag" }

local function squash(name)
  return tostring(name or ""):lower():gsub("[^%a]", "")
end

-- The bag's XP buff, by spell ID or by name. A "Well Rested" without a timer
-- is the Legacy perk of the same name, which never runs out.
function XpBuffs.IsBagXpBuff(name, duration, spellId)
  if spellId == XpBuffs.BAG_XP_AURA then
    return true
  end
  return squash(name) == "wellrested" and (tonumber(duration) or 0) > 0
end

-- How many stacks: the aura's count (3 at 3 stacks on Forever, 2026-11-27),
-- or its first value when that says more, in case a client keeps the +1 to 3%
-- there instead.
function XpBuffs.BagStacks(count, points)
  local stacks = tonumber(count) or 0
  local value = tonumber(points)
  if value and value >= 1 and value <= 3 then
    stacks = math.max(stacks, math.floor(value + 0.5))
  end
  return math.max(1, stacks)
end

-- Any Well Fed buff counts: the stat one and the XP one come from the same food.
function XpBuffs.IsWellFed(name, spellId)
  return spellId == XpBuffs.FOOD_XP_AURA or squash(name):sub(1, 7) == "wellfed"
end

-- Whether an item's tooltip says eating it gives bonus experience. Not all
-- Well Fed food does on Forever: Longjaw Mud Snapper says so, Pine Nut
-- Butter only gives Stamina and Spirit. lines is the tooltip, line by line.
function XpBuffs.MentionsWellFed(lines)
  for _, line in pairs(lines or {}) do
    local text = " " .. tostring(line):lower() .. " "
    if text:find("experience", 1, true) or text:find("%Axp%A") then
      return true
    end
  end
  return false
end

-- Whether a tooltip has finished loading its "Use:" text. Item names load
-- before the spell text, so a tooltip without it can't say no to XP yet.
function XpBuffs.UseTextLoaded(lines)
  for _, line in pairs(lines or {}) do
    local text = tostring(line):lower()
    if text:sub(1, 4) == "use:" and text:find("%a", 5) then
      return true
    end
  end
  return false
end

local function edible(f, level)
  return (tonumber(f.minLevel) or 0) <= (tonumber(level) or 0) and (tonumber(f.count) or 0) > 0
end

-- The food to eat: the one the player picked (preferred, an item ID) while
-- they carry it, else the highest-level well-fed food the character can
-- eat, then the bigger stack, then the lower item ID so the pick doesn't
-- flicker. foods is a list of { id, count, minLevel }.
function XpBuffs.PickFood(foods, level, preferred)
  for _, f in ipairs(foods or {}) do
    if preferred and f.id == preferred and edible(f, level) then
      return f
    end
  end
  local best
  for _, f in ipairs(foods or {}) do
    local need = tonumber(f.minLevel) or 0
    if edible(f, level) then
      local bestNeed = best and (tonumber(best.minLevel) or 0)
      if
        not best
        or need > bestNeed
        or (need == bestNeed and f.count > best.count)
        or (need == bestNeed and f.count == best.count and f.id < best.id)
      then
        best = f
      end
    end
  end
  return best
end

-- The buffs a list of auras ({ name, spellId, count, duration, points }) holds.
function XpBuffs.Find(auras)
  local found = {}
  for _, a in ipairs(auras or {}) do
    if XpBuffs.IsWellFed(a.name, a.spellId) then
      found.food = a
    elseif XpBuffs.IsBagXpBuff(a.name, a.duration, a.spellId) then
      found.bag = a
    end
  end
  return found
end

-- What to remind the character of, as a list of buttons:
--   { key = "food", item = id, count = n } eat this,
--   { key = "food", empty = true } not Well Fed, and no well-fed food carried,
--   { key = "bag", item = BAG_ITEM, stacks = s } lie down in the bag.
-- A food button also says whether it's the player's pick (picked), or that
-- their pick has run out (pickOut).
-- r: { level, maxLevel, dead, auras, foods, preferred, bagCount, inBag, show = { food, bag } }.
-- Nothing at max level or while dead. nil when the auras couldn't be read
-- (the game hides them in combat), so the caller keeps what it shows.
function XpBuffs.Reminders(r)
  if r.auras == nil then
    return nil
  end
  local list = {}
  if r.dead or (tonumber(r.level) or 0) >= (tonumber(r.maxLevel) or 60) then
    return list
  end
  local show = r.show or {}
  local found = XpBuffs.Find(r.auras)
  if show.food ~= false and not found.food then
    local food = XpBuffs.PickFood(r.foods, r.level, r.preferred)
    -- nil rather than false, so a list without a pick reads as before.
    local picked = (r.preferred ~= nil and food ~= nil and food.id == r.preferred) or nil
    local pickOut = (r.preferred ~= nil and not picked) or nil
    if food then
      list[#list + 1] =
        { key = "food", item = food.id, count = food.count, picked = picked, pickOut = pickOut }
    else
      list[#list + 1] = { key = "food", empty = true, pickOut = pickOut }
    end
  end
  -- Only for a character carrying the bag, and not while lying in it: the
  -- stacks are on their way.
  if show.bag ~= false and (tonumber(r.bagCount) or 0) > 0 and not r.inBag then
    local stacks = found.bag and XpBuffs.BagStacks(found.bag.count, found.bag.points) or 0
    if stacks < XpBuffs.BAG_MAX_STACKS then
      list[#list + 1] = { key = "bag", item = XpBuffs.BAG_ITEM, stacks = stacks }
    end
  end
  return list
end

-- What a button does: use the item. Secure buttons run it as an "item"
-- action, the way Enhance QoL's buttons do on Forever.
function XpBuffs.Action(item)
  return { type = "item", item = "item:" .. tostring(item) }
end

-- The small text on a button: how many foods, or the bag's stacks.
function XpBuffs.Badge(reminder)
  if reminder.key == "bag" then
    return reminder.stacks .. "/" .. XpBuffs.BAG_MAX_STACKS
  end
  return reminder.count and tostring(reminder.count) or ""
end

return XpBuffs
