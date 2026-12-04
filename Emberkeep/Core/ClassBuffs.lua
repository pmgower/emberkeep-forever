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

-- Asking a party member for a buff: what to call it, its icon (the player
-- may not know the spell, so it can't be looked up), and how long before the
-- same person can be asked for the same buff again.
ClassBuffs.ASK = {
  motw = { name = "Mark of the Wild", icon = "Interface\\Icons\\Spell_Nature_Regeneration" },
  intellect = { name = "Arcane Intellect", icon = "Interface\\Icons\\Spell_Holy_MagicalSentry" },
  fortitude = { name = "Power Word: Fortitude", icon = "Interface\\Icons\\Spell_Holy_WordFortitude" },
  blessing = { name = "a Blessing", icon = "Interface\\Icons\\Spell_Holy_FistOfJustice" },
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

-- The buffs the character can cast that someone lacks, as buttons:
-- { key, spell, unit, name, missing, total }. unit is who to cast on: the
-- first who lacks it, you before the others. units[1] is the player.
-- units: { unit, name, whisper, class, auras (names), dead, offline, inRange, usesMana }.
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

-- The buffs the player lacks that a party member could give, as
-- { key, from (their name), to (who to whisper), class }: one for each buff, from the first
-- party member of that class. Not ones the player's own class gives, nor
-- from someone dead or offline, nor one asked for in the last ASK_COOLDOWN
-- seconds. me: the player's unit entry; party: the others. asked maps
-- "name:key" to when the player last asked.
function ClassBuffs.ToAsk(myClass, me, party, asked, now)
  local list = {}
  for _, buff in ipairs(ClassBuffs.LIST) do
    if buff.ask and buff.class ~= myClass and wants(buff, me) and not ClassBuffs.Has(buff, me.auras) then
      for _, u in ipairs(party) do
        if u.class == buff.class and not u.dead and not u.offline then
          local at = asked and asked[u.name .. ":" .. buff.key]
          if not at or now - at >= ClassBuffs.ASK_COOLDOWN then
            list[#list + 1] = { key = buff.key, from = u.name, to = u.whisper or u.name, class = u.class }
          end
          break
        end
      end
    end
  end
  return list
end

-- The whisper: short and polite, one per click.
function ClassBuffs.AskText(key)
  return string.format("Hi! Could I get %s when you have a moment? Thank you!", ClassBuffs.ASK[key].name)
end

-- What a button does: cast the buff on that unit, as a "spell" action.
function ClassBuffs.CastAction(spell, unit)
  return { type = "spell", spell = spell, unit = unit }
end

return ClassBuffs
