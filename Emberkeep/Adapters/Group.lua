-- Group: reads the player and their party for the class buff buttons: who
-- they are, their buffs and whether a buff can reach them. Also which spells
-- the player knows. The only file that asks the game about other units.
local _, ns = ...
local Group = {}
ns.Group = Group

local secret = issecretvalue or function()
  return false
end

local function plain(v)
  if v == nil or secret(v) then
    return nil
  end
  return v
end

-- A spell the player knows, by name: { name, icon }, or nil. Looking a spell
-- up by name only finds spells in the player's spellbook.
function Group.KnownSpell(name)
  if C_Spell and C_Spell.GetSpellInfo then
    local info = C_Spell.GetSpellInfo(name)
    if type(info) == "table" and plain(info.name) then
      return { name = plain(info.name), icon = plain(info.iconID), id = plain(info.spellID) }
    end
    return nil
  end
  if GetSpellInfo then
    local n, _, icon, _, _, _, id = GetSpellInfo(name)
    if plain(n) then
      return { name = plain(n), icon = plain(icon), id = plain(id) }
    end
  end
  return nil
end

-- A unit's buff names, or nil when the game won't say (in combat).
local function auraNames(unit)
  local ok, names = pcall(function()
    local list = {}
    for i = 1, 40 do
      local name
      if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
        local aura = C_UnitAuras.GetBuffDataByIndex(unit, i)
        name = aura and plain(aura.name)
      elseif UnitBuff then
        name = plain((UnitBuff(unit, i)))
      end
      if not name then
        return list
      end
      list[#list + 1] = name
    end
    return list
  end)
  return ok and names or nil
end

local function inRange(unit, spell)
  if unit == "player" then
    return true
  end
  if not plain(UnitIsVisible and UnitIsVisible(unit)) then
    return false
  end
  local check = (C_Spell and C_Spell.IsSpellInRange) or IsSpellInRange
  if spell and check then
    local r = plain(check(spell, unit))
    if r ~= nil then
      return r == true or r == 1
    end
  end
  if UnitInRange then
    local r, checked = UnitInRange(unit)
    if plain(checked) then
      return plain(r) and true or false
    end
  end
  return nil -- can't tell, so counts as in range
end

-- Who to whisper. On Forever UnitName's second value is the surname, in the
-- realm's place, and a whisper to "Tus" alone finds nobody: it needs
-- "Tus-Praytell", the way the game's own Whisper menu names them.
local function whisperName(first, second)
  if type(second) == "string" and second ~= "" then
    return first .. "-" .. second
  end
  return first
end

local function unitEntry(unit, spell)
  local first, second = UnitName(unit)
  local name = plain(first)
  if not name then
    return nil
  end
  local auras = auraNames(unit)
  if not auras then
    return nil, true
  end
  local _, class = UnitClass(unit)
  local power = UnitPowerType and plain((UnitPowerType(unit)))
  local usesMana = nil -- unknown counts as having mana
  if power ~= nil then
    usesMana = power == 0
  end
  return {
    unit = unit,
    name = name,
    whisper = whisperName(name, plain(second)),
    class = plain(class),
    auras = auras,
    dead = plain(UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit)) and true or false,
    offline = unit ~= "player" and UnitIsConnected and not plain(UnitIsConnected(unit)) or false,
    inRange = inRange(unit, spell),
    usesMana = usesMana,
  }
end

-- The player then each party member, for ClassBuffs. spell (optional) is a
-- buff spell to test range with. nil when the game hides auras (in combat).
-- In a raid these are the player's own subgroup.
function Group.Units(spell)
  local list = {}
  for i, unit in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
    if i == 1 or (UnitExists and plain(UnitExists(unit))) then
      local entry, hidden = unitEntry(unit, spell)
      if hidden then
        return nil
      end
      list[#list + 1] = entry
    end
  end
  return list
end
