-- AltCard: what the Character tab shows for an alt whose model can't be
-- drawn: their level, when and where they were last seen, their professions,
-- and how far into the level and how rested they are while still levelling.
-- Pure Lua.
local _, ns = ...
ns = ns or {}
local AltCard = {}
ns.AltCard = AltCard

-- At most this many professions fit on the card.
AltCard.MAX_PROFESSIONS = 4

-- deps: { Rest, Format, Professions, maxLevel }. Returns
-- { level, maxed, seen, where, professions = { { title, name, skill, max,
-- fraction } }, levelFraction, nextLevel, restedText, restedFraction }; the
-- level and rested parts are nil at max level or when never read.
function AltCard.Build(c, now, deps)
  local level = c.level
  local card = {
    level = level,
    maxed = level ~= nil and level >= deps.maxLevel,
    seen = deps.Format.Ago(c.lastSeen, now),
    where = (c.subzone and c.subzone ~= "") and c.subzone or c.zone,
    professions = {},
  }
  local skills = c.professions and c.professions.skills or {}
  for _, p in ipairs(deps.Professions.STANDARD) do
    local s = skills[p.title]
    if s and #card.professions < AltCard.MAX_PROFESSIONS then
      card.professions[#card.professions + 1] = {
        title = p.title,
        name = s.name or p.title,
        skill = s.skill,
        max = s.max,
        fraction = (s.max and s.max > 0) and math.min(1, s.skill / s.max) or nil,
      }
    end
  end
  local rest = c.rest
  if card.maxed or not rest then
    return card
  end
  if type(rest.xp) == "number" and rest.xpMax and rest.xpMax > 0 then
    card.levelFraction = math.min(1, rest.xp / rest.xpMax)
    card.nextLevel = level and level + 1
  end
  local p = deps.Rest.Project(rest, now, c.wellRested)
  card.restedText = deps.Rest.PercentText(p)
  card.restedFraction = p.capPercent > 0 and math.min(1, p.percent / p.capPercent) or 0
  return card
end

return AltCard
