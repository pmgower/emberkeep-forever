-- WeaponBuffs: which weapon of the character's has no temporary buff (or one
-- about to run out), and what to put on it: a stone, an oil or a poison from
-- the bags, or a shaman's weapon imbue. Pure Lua: the adapters read the
-- weapons, their enchants and the bags; the buff buttons draw what this returns.
--
-- A hand gets a button only when the character can fix it now. Nothing to
-- put on it means no button.
local _, ns = ...
ns = ns or {}
local WeaponBuffs = {}
ns.WeaponBuffs = WeaponBuffs

-- Show the button once a buff has less than this left (Paul: 2 minutes).
WeaponBuffs.LOW_MS = 2 * 60 * 1000

WeaponBuffs.HANDS = {
  { key = "main", slot = 16, label = "Main hand" },
  { key = "off", slot = 17, label = "Off hand" },
}

-- What an item is, from its name. Names, not IDs, so Forever's own items
-- and new ranks fit without a list to keep up. Longest phrases first.
local KINDS = {
  { "sharpening stone", "sharpen" },
  { "weightstone", "weight" },
  { "wizard oil", "wizardOil" },
  { "mana oil", "manaOil" },
  { "instant poison", "instant" },
  { "deadly poison", "deadly" },
  { "crippling poison", "crippling" },
  { "mind-numbing poison", "mindNumbing" },
  { "wound poison", "wound" },
}

local POISON = { instant = true, deadly = true, crippling = true, mindNumbing = true, wound = true }

function WeaponBuffs.Kind(name)
  local text = tostring(name or ""):lower()
  for _, k in ipairs(KINDS) do
    if text:find(k[1], 1, true) then
      return k[2]
    end
  end
  return nil
end

-- Weapon subclasses (item class 2). Stones care about the edge: sharpening
-- stones go on blades, weightstones on blunt weapons. Oils and poisons go on
-- any of these. Ranged weapons and fishing poles are neither.
local BLADE = { [0] = true, [1] = true, [6] = true, [7] = true, [8] = true, [15] = true }
local BLUNT = { [4] = true, [5] = true, [10] = true, [13] = true }

function WeaponBuffs.IsMelee(subclass)
  return BLADE[subclass] or BLUNT[subclass] or false
end

local function fits(kind, subclass)
  if kind == "sharpen" then
    return BLADE[subclass] or false
  elseif kind == "weight" then
    return BLUNT[subclass] or false
  end
  return WeaponBuffs.IsMelee(subclass)
end

-- The shaman imbues, best first for each hand: Windfury on the main hand,
-- Flametongue on the off hand, as dual-wielding shamans pair them.
WeaponBuffs.IMBUES = {
  main = { "Windfury Weapon", "Flametongue Weapon", "Frostbrand Weapon", "Rockbiter Weapon" },
  off = { "Flametongue Weapon", "Windfury Weapon", "Frostbrand Weapon", "Rockbiter Weapon" },
}

-- Which kinds of item each class reaches for first, per hand. Poisons are
-- for rogues only (no one else can apply them). Kinds not listed come last.
local MELEE = { "sharpen", "weight", "manaOil", "wizardOil" }
local HEALER = { "manaOil", "wizardOil", "sharpen", "weight" }
local CASTER = { "wizardOil", "manaOil", "sharpen", "weight" }
WeaponBuffs.ORDER = {
  ROGUE = {
    main = { "instant", "wound", "deadly", "mindNumbing", "crippling", "sharpen", "weight" },
    off = { "deadly", "instant", "crippling", "wound", "mindNumbing", "sharpen", "weight" },
  },
  WARRIOR = { main = MELEE, off = MELEE },
  HUNTER = { main = MELEE, off = MELEE },
  PALADIN = { main = MELEE, off = MELEE },
  SHAMAN = { main = MELEE, off = MELEE },
  PRIEST = { main = HEALER, off = HEALER },
  DRUID = { main = HEALER, off = HEALER },
  MAGE = { main = CASTER, off = CASTER },
  WARLOCK = { main = CASTER, off = CASTER },
}

local function rank(class, hand, kind)
  local order = (WeaponBuffs.ORDER[class] or { main = MELEE, off = MELEE })[hand] or MELEE
  for i, k in ipairs(order) do
    if k == kind then
      return i
    end
  end
  return #order + 1
end

local function usable(item, class, level, subclass)
  local kind = WeaponBuffs.Kind(item.name)
  if not kind or (POISON[kind] and class ~= "ROGUE") then
    return nil
  end
  if (tonumber(item.count) or 0) <= 0 or (tonumber(item.minLevel) or 0) > (tonumber(level) or 0) then
    return nil
  end
  if not fits(kind, subclass) then
    return nil
  end
  return kind
end

-- Everything that can go on one hand now, best first: the shaman's imbues
-- (spell = name), then items from the bags (item = id, count), by the
-- class's order, then the higher level, then the lower item ID so the order
-- doesn't flicker. r: { class, level, weapons, items, imbues } as for Reminders.
function WeaponBuffs.Candidates(r, hand)
  local weapon = r.weapons and r.weapons[hand]
  if not (weapon and WeaponBuffs.IsMelee(weapon.subclass)) then
    return {}
  end
  local list = {}
  local known = {}
  for _, name in ipairs(r.imbues or {}) do
    known[name] = true
  end
  for _, name in ipairs(WeaponBuffs.IMBUES[hand] or {}) do
    if known[name] then
      list[#list + 1] = { spell = name }
    end
  end
  local items = {}
  for _, item in ipairs(r.items or {}) do
    local kind = usable(item, r.class, r.level, weapon.subclass)
    if kind then
      items[#items + 1] = { item = item.id, count = item.count, kind = kind, minLevel = item.minLevel or 0 }
    end
  end
  table.sort(items, function(a, b)
    local ra, rb = rank(r.class, hand, a.kind), rank(r.class, hand, b.kind)
    if ra ~= rb then
      return ra < rb
    elseif a.minLevel ~= b.minLevel then
      return a.minLevel > b.minLevel
    end
    return a.item < b.item
  end)
  for _, it in ipairs(items) do
    list[#list + 1] = it
  end
  return list
end

-- A pick is an item ID (number) or a spell name (string).
local function matches(choice, pick)
  return pick ~= nil and (choice.item == pick or choice.spell == pick)
end

-- Whether a hand needs a buff: none on it, or under LOW_MS left.
function WeaponBuffs.Missing(enchant)
  if not (enchant and enchant.has) then
    return true
  end
  local left = tonumber(enchant.msLeft)
  return left ~= nil and left < WeaponBuffs.LOW_MS
end

-- One button per hand that needs a buff and has something to put on it:
--   { key = "weapon-main", hand = "main", slot = 16, label, twoHand, item = id,
--     count = n } or { ..., spell = name },
-- with picked (it's the player's pick) or pickOut (their pick isn't to
-- hand, so this is the next best), and msLeft when a buff is running out.
-- r: { class, level, dead, weapons = { main = { subclass, twoHand }, off },
--   enchants = { main = { has, msLeft }, off }, items = { { id, name, count,
--   minLevel } }, imbues = { known imbue names }, picks = { main, off } }.
-- nil when the enchants couldn't be read, so the caller keeps what it shows.
function WeaponBuffs.Reminders(r)
  if r.enchants == nil then
    return nil
  end
  local list = {}
  if r.dead then
    return list
  end
  local picks = r.picks or {}
  for _, hand in ipairs(WeaponBuffs.HANDS) do
    local weapon = r.weapons and r.weapons[hand.key]
    local enchant = r.enchants[hand.key]
    local candidates = WeaponBuffs.Candidates(r, hand.key)
    if weapon and candidates[1] and WeaponBuffs.Missing(enchant) then
      local pick = picks[hand.key]
      local choice = candidates[1]
      for _, c in ipairs(candidates) do
        if matches(c, pick) then
          choice = c
          break
        end
      end
      local picked = matches(choice, pick) or nil
      local b = {
        key = "weapon-" .. hand.key,
        hand = hand.key,
        slot = hand.slot,
        label = weapon.twoHand and "Two-hand" or hand.label,
        twoHand = weapon.twoHand or nil,
        item = choice.item,
        count = choice.count,
        spell = choice.spell,
        picked = picked,
        pickOut = (pick ~= nil and not picked) or nil,
        msLeft = enchant and enchant.has and enchant.msLeft or nil,
      }
      list[#list + 1] = b
    end
  end
  return list
end

-- What a click runs. An item goes on the hand's slot: "/use" the item, then
-- "/use 16" (or 17) picks the weapon, the way rogues have always applied
-- poison by macro. A main-hand imbue is a plain cast; an off-hand one
-- casts and then picks slot 17.
function WeaponBuffs.Action(b)
  if b.spell then
    if b.hand == "main" then
      return { type = "spell", spell = b.spell }
    end
    return { type = "macro", macrotext = "/cast " .. b.spell .. "\n/use " .. b.slot }
  end
  return { type = "macro", macrotext = "/use item:" .. tostring(b.item) .. "\n/use " .. b.slot }
end

-- The small text on a button: how many items are left.
function WeaponBuffs.Badge(b)
  return b.count and tostring(b.count) or ""
end

-- Minutes left, for the tooltip: "1 min", or "under a minute".
function WeaponBuffs.TimeLeft(ms)
  local min = math.floor((tonumber(ms) or 0) / 60000)
  if min < 1 then
    return "under a minute"
  end
  return min .. " min"
end

return WeaponBuffs
