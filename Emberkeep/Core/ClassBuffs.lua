-- ClassBuffs: the buffs classes give, who in the group is missing one the
-- character can cast, and which buffs the character could ask a party
-- member for. Pure Lua: the adapters read spells, units and auras.
--
-- Buffs are matched by name (English client), so every rank counts and a
-- group version (Arcane Brilliance) counts for the single one.
local _, ns = ...
ns = ns or {}
local ClassBuffs = {}
ns.ClassBuffs = ClassBuffs

-- scope "group": cast on anyone in the party who lacks it, yourself included.
-- scope "self": only yourself (armors, shields, shouts that cover the party).
-- spells: the first one the character knows is the one cast.
-- auras: any of these means the buff is on.
-- ask: a party member of this class can be asked for it.
ClassBuffs.LIST = {
  {
    key = "motw",
    class = "DRUID",
    scope = "group",
    ask = true,
    spells = { "Mark of the Wild" },
    auras = { "Mark of the Wild", "Gift of the Wild" },
  },
  { key = "thorns", class = "DRUID", scope = "self", spells = { "Thorns" }, auras = { "Thorns" } },
  {
    key = "intellect",
    class = "MAGE",
    scope = "group",
    ask = true,
    manaOnly = true,
    spells = { "Arcane Intellect" },
    auras = { "Arcane Intellect", "Arcane Brilliance" },
  },
  {
    key = "mageArmor",
    class = "MAGE",
    scope = "self",
    spells = { "Mage Armor", "Ice Armor", "Frost Armor" },
    auras = { "Mage Armor", "Ice Armor", "Frost Armor", "Molten Armor" },
  },
  {
    key = "fortitude",
    class = "PRIEST",
    scope = "group",
    ask = true,
    spells = { "Power Word: Fortitude" },
    auras = { "Power Word: Fortitude", "Prayer of Fortitude" },
  },
  -- Not asked for: Divine Spirit is a talent, and nothing in the game says
  -- whether another priest took it, so a priest without it would be asked.
  {
    key = "spirit",
    class = "PRIEST",
    scope = "group",
    manaOnly = true,
    spells = { "Divine Spirit" },
    auras = { "Divine Spirit", "Prayer of Spirit" },
  },
  {
    key = "innerFire",
    class = "PRIEST",
    scope = "self",
    spells = { "Inner Fire" },
    auras = { "Inner Fire" },
  },
  -- Blessings work differently: each paladin can give each person one, and
  -- the one that fits depends on their class (ClassBuffs.Blessings).
  { key = "blessing", class = "PALADIN", blessing = true },
  {
    key = "battleShout",
    class = "WARRIOR",
    scope = "self",
    spells = { "Battle Shout" },
    auras = { "Battle Shout" },
  },
  {
    key = "demonArmor",
    class = "WARLOCK",
    scope = "self",
    spells = { "Demon Armor", "Demon Skin" },
    auras = { "Demon Armor", "Demon Skin" },
  },
  {
    key = "lightningShield",
    class = "SHAMAN",
    scope = "self",
    spells = { "Lightning Shield" },
    auras = { "Lightning Shield" },
  },
  {
    key = "trueshot",
    class = "HUNTER",
    scope = "self",
    spells = { "Trueshot Aura" },
    auras = { "Trueshot Aura" },
  },
}

-- Asking a party member for a buff: what to call it, its icon (the player
-- may not know the spell, so it can't be looked up), and how long before the
-- same person can be asked for the same buff again.
-- Blessings, best first, by the class getting one. A person can hold one of
-- each kind, one from each paladin, so the next paladin gives the next kind.
-- Might for those who fight with weapons and no mana; Wisdom first for all
-- who use mana, hunters included.
local MELEE = { "Might", "Kings", "Salvation", "Light", "Sanctuary" }
local CASTER = { "Wisdom", "Kings", "Salvation", "Light", "Sanctuary" }
local HYBRID = { "Wisdom", "Kings", "Might", "Salvation", "Light", "Sanctuary" }
ClassBuffs.BLESSING_ORDER = {
  WARRIOR = { "Might", "Kings", "Light", "Sanctuary" },
  ROGUE = MELEE,
  HUNTER = { "Wisdom", "Might", "Kings", "Salvation", "Light", "Sanctuary" },
  PRIEST = CASTER,
  MAGE = CASTER,
  WARLOCK = CASTER,
  DRUID = HYBRID,
  SHAMAN = HYBRID,
  PALADIN = HYBRID,
}
local DEFAULT_ORDER = HYBRID

ClassBuffs.BLESSING_ICON = {
  Might = "Interface\\Icons\\Spell_Holy_FistOfJustice",
  Wisdom = "Interface\\Icons\\Spell_Holy_SealOfWisdom",
  Kings = "Interface\\Icons\\Spell_Magic_MageArmor",
  Salvation = "Interface\\Icons\\Spell_Holy_SealOfSalvation",
  Light = "Interface\\Icons\\Spell_Holy_PrayerOfHealing02",
  Sanctuary = "Interface\\Icons\\Spell_Nature_LightningShield",
}

-- The kind of blessing an aura is ("Might" for Greater Blessing of Might
-- too), or nil.
function ClassBuffs.BlessingKind(auraName)
  return type(auraName) == "string" and auraName:match("^Greater Blessing of (%a+)$")
    or type(auraName) == "string" and auraName:match("^Blessing of (%a+)$")
    or nil
end

-- A unit's blessings: { kind, from }. from is the paladin's name, or nil
-- when the game didn't say. Read from u.blessings, else from its aura names.
local function blessingsOn(u)
  if u.blessings then
    return u.blessings
  end
  local list = {}
  for _, name in ipairs(u.auras or {}) do
    local kind = ClassBuffs.BlessingKind(name)
    if kind then
      list[#list + 1] = { kind = kind }
    end
  end
  return list
end

-- Whether a unit has a blessing from that paladin.
local function blessedBy(u, paladin)
  for _, b in ipairs(blessingsOn(u)) do
    if b.from == paladin then
      return true
    end
  end
  return false
end

-- The best blessing for a class that the unit doesn't hold yet, or nil.
-- known(kind) (optional) limits it to blessings the paladin has learned.
-- The blessings in the order a character wants them: their own first
-- choice (first, a kind or nil), then their class's order.
function ClassBuffs.BlessingOrder(class, first)
  local order = ClassBuffs.BLESSING_ORDER[class] or DEFAULT_ORDER
  if not first then
    return order
  end
  local list = { first }
  for _, kind in ipairs(order) do
    if kind ~= first then
      list[#list + 1] = kind
    end
  end
  return list
end

-- Every kind of blessing, for the pick menus.
ClassBuffs.BLESSING_KINDS = { "Kings", "Might", "Wisdom", "Salvation", "Light", "Sanctuary" }

-- first (optional) is the unit's own first choice, as for BlessingOrder.
function ClassBuffs.BestBlessing(class, u, known, first)
  local have = {}
  for _, b in ipairs(blessingsOn(u)) do
    have[b.kind] = true
  end
  for _, kind in ipairs(ClassBuffs.BlessingOrder(class, first)) do
    if not have[kind] and (not known or known(kind)) then
      return kind
    end
  end
  return nil
end

ClassBuffs.ASK = {
  motw = { name = "Mark of the Wild", icon = "Interface\\Icons\\Spell_Nature_Regeneration" },
  intellect = { name = "Arcane Intellect", icon = "Interface\\Icons\\Spell_Holy_MagicalSentry" },
  fortitude = { name = "Power Word: Fortitude", icon = "Interface\\Icons\\Spell_Holy_WordFortitude" },
}
ClassBuffs.ASK_COOLDOWN = 300

-- Whether a list of aura names holds any of a buff's auras.
function ClassBuffs.Has(buff, auraNames)
  local set = {}
  for _, name in ipairs(auraNames or {}) do
    set[name] = true
  end
  for _, name in ipairs(buff.auras) do
    if set[name] then
      return true
    end
  end
  return false
end

-- The first of a buff's spells the character knows (known(name) says), or nil.
function ClassBuffs.KnownSpell(buff, known)
  for _, name in ipairs(buff.spells) do
    if known(name) then
      return name
    end
  end
  return nil
end

-- Who can get a buff: alive, online and in range. Mana buffs skip units
-- without mana (power type 0), so warriors and rogues aren't nagged about
-- Arcane Intellect.
local function wants(buff, u)
  if u.dead or u.offline or u.inRange == false then
    return false
  end
  return not (buff.manaOnly and u.usesMana == false)
end

-- A paladin's blessing button: the first in the group with no blessing from
-- this paladin, and the best blessing for them that they don't hold yet.
local function blessingToCast(buff, known, units)
  local me = units[1] and units[1].name
  local function knows(kind)
    return known("Blessing of " .. kind)
  end
  local missing, total, first, kind = 0, 0, nil, nil
  for _, u in ipairs(units) do
    if wants(buff, u) then
      total = total + 1
      local best = not blessedBy(u, me) and ClassBuffs.BestBlessing(u.class, u, knows)
      if best then
        missing = missing + 1
        if not first then
          first, kind = u, best
        end
      end
    end
  end
  if not first then
    return nil
  end
  return {
    key = buff.key,
    spell = "Blessing of " .. kind,
    unit = first.unit,
    name = first.name,
    missing = missing,
    total = total,
    blessing = true,
  }
end

-- The buffs the character can cast that someone lacks, as buttons:
-- { key, spell, unit, name, missing, total }. unit is who to cast on: the
-- first who lacks it, you before the others. units[1] is the player.
-- units: { unit, name, whisper, class, auras (names), dead, offline, inRange, usesMana }.
function ClassBuffs.ToCast(class, known, units)
  local list = {}
  for _, buff in ipairs(ClassBuffs.LIST) do
    local spell = buff.class == class and not buff.blessing and ClassBuffs.KnownSpell(buff, known)
    if buff.blessing and buff.class == class then
      list[#list + 1] = blessingToCast(buff, known, units)
    elseif spell then
      local targets = buff.scope == "self" and { units[1] } or units
      local missing, total, first = 0, 0, nil
      for _, u in ipairs(targets) do
        if u and wants(buff, u) then
          total = total + 1
          if not ClassBuffs.Has(buff, u.auras) then
            missing = missing + 1
            first = first or u
          end
        end
      end
      if first then
        list[#list + 1] = {
          key = buff.key,
          spell = spell,
          unit = first.unit,
          name = first.name,
          missing = missing,
          total = total,
        }
      end
    end
  end
  return list
end

-- Who can be asked for a buff: alive, online, and close enough to cast it
-- on you (the same range check as buffing them). A whisper reaches anyone,
-- but asking someone across the zone only gets a "come here first".
local function canGive(u)
  return not u.dead and not u.offline and u.inRange ~= false
end

local function recentlyAsked(asked, name, key, now)
  local at = asked and asked[name .. ":" .. key]
  return at and now - at < ClassBuffs.ASK_COOLDOWN
end

-- Blessings to ask for: one from each paladin in the party who hasn't
-- blessed you, each the next best kind you don't hold. Paladins can ask
-- other paladins too, since each gives a different kind.
-- prefs (optional): { first = the kind you want most, from = { [paladin
-- name] = the kind you want from them } }. A paladin you picked a kind for
-- is asked for it, unless you already hold it; the others share out the
-- rest in your order.
local function blessingAsks(myClass, me, party, asked, now, prefs)
  prefs = prefs or {}
  local picks = prefs.from or {}
  local holding = { blessings = {} }
  local held = {}
  for _, b in ipairs(blessingsOn(me)) do
    holding.blessings[#holding.blessings + 1] = b
    held[b.kind] = true
  end
  local paladins = {}
  for _, u in ipairs(party) do
    if u.class == "PALADIN" and canGive(u) and not blessedBy(me, u.name) then
      paladins[#paladins + 1] = u
    end
  end
  -- Saved for each paladin as it's chosen, so the next one is asked for
  -- another kind. Picks first, so the others don't take a picked kind.
  local kinds = {}
  for _, u in ipairs(paladins) do
    local pick = picks[u.name]
    if pick and not held[pick] then
      kinds[u.name] = pick
      held[pick] = true
      holding.blessings[#holding.blessings + 1] = { kind = pick, from = u.name }
    end
  end
  for _, u in ipairs(paladins) do
    if not kinds[u.name] then
      local kind = ClassBuffs.BestBlessing(myClass, holding, nil, prefs.first)
      if kind then
        kinds[u.name] = kind
        holding.blessings[#holding.blessings + 1] = { kind = kind, from = u.name }
      end
    end
  end
  local list = {}
  for _, u in ipairs(paladins) do
    local kind = kinds[u.name]
    if kind and not recentlyAsked(asked, u.name, "blessing", now) then
      list[#list + 1] = {
        key = "blessing",
        blessing = kind,
        from = u.name,
        to = u.whisper or u.name,
        class = u.class,
        picked = picks[u.name] == kind or nil,
      }
    end
  end
  return list
end

-- The buffs the player lacks that a party member could give, as
-- { key, from (their name), to (who to whisper), class, blessing }: one for
-- each buff, from the first party member of that class (blessings: one from
-- each paladin, naming the kind). Not ones the player's own class gives, nor
-- from someone dead, offline or out of range, nor one asked for in the last ASK_COOLDOWN
-- seconds. me: the player's unit entry; party: the others. asked maps
-- "name:key" to when the player last asked. prefs: the blessing picks, as
-- for blessingAsks.
function ClassBuffs.ToAsk(myClass, me, party, asked, now, prefs)
  local list = {}
  for _, buff in ipairs(ClassBuffs.LIST) do
    if buff.blessing then
      if wants(buff, me) then
        for _, a in ipairs(blessingAsks(myClass, me, party, asked, now, prefs)) do
          list[#list + 1] = a
        end
      end
    elseif buff.ask and buff.class ~= myClass and wants(buff, me) and not ClassBuffs.Has(buff, me.auras) then
      for _, u in ipairs(party) do
        if u.class == buff.class and canGive(u) then
          if not recentlyAsked(asked, u.name, buff.key, now) then
            list[#list + 1] = { key = buff.key, from = u.name, to = u.whisper or u.name, class = u.class }
          end
          break
        end
      end
    end
  end
  return list
end

-- What an ask is for, by name and icon: { name, icon }. blessing names the
-- kind for a paladin ask.
function ClassBuffs.AskFor(key, blessing)
  if key == "blessing" then
    local kind = blessing or "Might"
    return { name = "Blessing of " .. kind, icon = ClassBuffs.BLESSING_ICON[kind] }
  end
  return ClassBuffs.ASK[key]
end

-- The whisper: short and polite, one per click.
function ClassBuffs.AskText(key, blessing)
  return string.format(
    "Hi! Could I get %s when you have a moment? Thank you!",
    ClassBuffs.AskFor(key, blessing).name
  )
end

-- What a button does: cast the buff on that unit, as a "spell" action.
function ClassBuffs.CastAction(spell, unit)
  return { type = "spell", spell = spell, unit = unit }
end

return ClassBuffs
