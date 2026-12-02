-- ClassBuffs: the buffs classes give, and who in the group is missing one
-- the character can cast. Pure Lua: the adapters read spells, units and auras.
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
  {
    key = "spirit",
    class = "PRIEST",
    scope = "group",
    ask = true,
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
  {
    key = "blessing",
    class = "PALADIN",
    scope = "self",
    ask = true,
    spells = { "Blessing of Kings", "Blessing of Might", "Blessing of Wisdom" },
    auras = {
      "Blessing of Kings",
      "Blessing of Might",
      "Blessing of Wisdom",
      "Blessing of Light",
      "Blessing of Salvation",
      "Blessing of Sanctuary",
      "Greater Blessing of Kings",
      "Greater Blessing of Might",
      "Greater Blessing of Wisdom",
      "Greater Blessing of Light",
      "Greater Blessing of Salvation",
      "Greater Blessing of Sanctuary",
    },
  },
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

-- The buffs the character can cast that someone lacks, as buttons:
-- { key, spell, unit, name, missing, total }. unit is who to cast on: the
-- first who lacks it, you before the others. units[1] is the player.
-- units: { unit, name, class, auras (names), dead, offline, inRange, usesMana }.
function ClassBuffs.ToCast(class, known, units)
  local list = {}
  for _, buff in ipairs(ClassBuffs.LIST) do
    local spell = buff.class == class and ClassBuffs.KnownSpell(buff, known)
    if spell then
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

-- The macro that casts a buff on a unit.
function ClassBuffs.CastMacro(spell, unit)
  return string.format("/cast [@%s,nomod:shift] %s", unit, spell)
end

return ClassBuffs
