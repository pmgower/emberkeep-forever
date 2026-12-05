-- ClassBuffButtons: the buff row's class buff buttons, for buffs the
-- character can cast that they or a party member lack. One button a buff;
-- each click buffs the next one who lacks it.
local _, ns = ...
local ClassBuffButtons = {}
ns.ClassBuffButtons = ClassBuffButtons

local function known(name)
  return ns.Group.KnownSpell(name) ~= nil
end

local function button(b)
  local spell = ns.Group.KnownSpell(b.spell)
  local lines
  if b.blessing then
    local who = b.unit == "player" and "You have" or b.name .. " has"
    local on = b.unit == "player" and "yourself" or "them"
    lines = { string.format("%s no blessing from you. Click to cast %s on %s.", who, b.spell, on) }
  elseif b.unit == "player" then
    lines = { "You don't have " .. b.spell .. ". Click to cast it on yourself." }
  else
    lines = { b.name .. " doesn't have " .. b.spell .. ". Click to cast it on them." }
  end
  if b.total > 1 then
    lines[#lines + 1] = string.format("%d of %d in your group are missing it.", b.missing, b.total)
  end
  return {
    key = b.key,
    icon = spell and spell.icon,
    badge = b.total > 1 and tostring(b.missing) or "",
    action = ns.ClassBuffs.CastAction(b.spell, b.unit),
    tooltip = { title = b.spell, lines = lines },
  }
end

-- The source for BuffBar: nil when the buffs can't be read right now.
function ClassBuffButtons.List()
  if not ns.db.settings.classBuffButtons then
    return {}
  end
  local units = ns.Group.Units()
  if not units then
    return nil
  end
  local _, class = UnitClass("player")
  local list = {}
  for _, b in ipairs(ns.ClassBuffs.ToCast(class, known, units)) do
    list[#list + 1] = button(b)
  end
  return list
end

ns.BuffBar.AddSource(ClassBuffButtons.List)
