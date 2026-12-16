-- XpBar: what the XP bar shows, worked out from one reading of the game. Pure
-- Lua. The bar itself is UI/XpBar.lua.
--
-- A reading: { level, maxLevel, xp, xpMax, rested, restCap, done, doneCount,
-- travel, travelCount, open, openCount, bagStacks }. done is XP from quests
-- whose objectives are all finished, travel from quests with no objectives
-- (the game calls those complete as soon as you take them: "go and speak to"
-- quests), open from quests still in progress. restCap is the most rested XP
-- this character can hold (Core/Rest.lua). Any of the quest and rest fields
-- may be nil.
local _, ns = ...
ns = ns or {}
local XpBar = {}
ns.XpBar = XpBar

-- Minimum session length before XP per hour means anything.
XpBar.RATE_MIN_SECONDS = 60

local function clamp(x)
  return math.max(0, math.min(1, x))
end

local function num(v)
  return type(v) == "number" and v or 0
end

-- Whether there's a bar to draw: below max level, with a good XP read. XP to
-- level reads 0 while logging out.
function XpBar.Shows(r)
  return type(r.xpMax) == "number"
    and r.xpMax > 0
    and type(r.xp) == "number"
    and not (r.maxLevel and r.level and r.level >= r.maxLevel)
end

-- Which pile a quest in the log goes in. q = { complete, objectives }:
-- complete is what C_QuestLog.IsComplete says, objectives how many rows
-- C_QuestLog.GetQuestObjectives has (nil when it couldn't say). The game calls
-- a quest with no objectives complete the moment you accept it, so those are
-- "travel": the XP is yours once you reach the quest's NPC. Failed quests
-- aren't complete, so they stay in progress.
function XpBar.QuestKind(q)
  if not q.complete then
    return "open"
  end
  if q.objectives == 0 then
    return "travel"
  end
  return "done"
end

-- The quest fields of a reading from a list of quests, each { xp, complete,
-- objectives }. Quests worth no XP aren't counted.
function XpBar.QuestTotals(quests)
  local out = { done = 0, doneCount = 0, travel = 0, travelCount = 0, open = 0, openCount = 0 }
  for _, q in ipairs(quests) do
    local xp = num(q.xp)
    if xp > 0 then
      local kind = XpBar.QuestKind(q)
      out[kind] = out[kind] + xp
      out[kind .. "Count"] = out[kind .. "Count"] + 1
    end
  end
  return out
end

-- Each layer as a share of the bar, { from, to }, clamped to the bar. Quests
-- ready to turn in sit right after your XP, then quests you travel to turn in,
-- then quests in progress. Rested runs from your XP and sits behind them all.
function XpBar.Segments(r)
  local max = r.xpMax
  local xp = clamp(num(r.xp) / max)
  local done = clamp(xp + num(r.done) / max)
  local travel = clamp(done + num(r.travel) / max)
  local open = clamp(travel + num(r.open) / max)
  local rested = clamp(xp + num(r.rested) / max)
  return {
    xp = xp,
    rested = { xp, rested },
    done = { xp, done },
    travel = { done, travel },
    open = { travel, open },
  }
end

-- Whole numbers with thousands commas: 31600 -> "31,600".
function XpBar.Number(n)
  local s = tostring(math.floor(num(n) + 0.5))
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end

-- Short numbers for the chips: 950 -> "950", 14230 -> "14.2k", 1250000 -> "1.3m".
function XpBar.Short(n)
  n = num(n)
  if n >= 1e6 then
    return string.format("%.1fm", n / 1e6)
  elseif n >= 1e4 then
    return string.format("%.1fk", n / 1e3)
  end
  return XpBar.Number(n)
end

local function percent(part, whole)
  return string.format("%.1f%%", math.floor(part / whole * 1000) / 10)
end

-- Whether rested XP is at its cap (within one point, as the game rounds).
function XpBar.Capped(r)
  return type(r.restCap) == "number" and r.restCap > 0 and num(r.rested) >= r.restCap - 1
end

-- The three texts on the bar: "Level 27", "18,420 / 31,600 · 58.3%",
-- "Rested 30%" (or "Rested 162% · capped"; "" with no rested XP).
function XpBar.Texts(r)
  local right = ""
  if num(r.rested) > 0 then
    right = "Rested " .. math.floor(num(r.rested) / r.xpMax * 100 + 0.5) .. "%"
    if XpBar.Capped(r) then
      right = right .. " · capped"
    end
  end
  return "Level " .. tostring(r.level or "?"),
    XpBar.Number(r.xp) .. " / " .. XpBar.Number(r.xpMax) .. " · " .. percent(num(r.xp), r.xpMax),
    right
end

-- XP still needed to level.
function XpBar.Needed(r)
  return math.max(0, r.xpMax - num(r.xp))
end

-- Whether finished quests would level you: "done" when the ones ready to turn
-- in are enough, "travel" when it also takes the ones you travel to turn in,
-- nil when they aren't enough.
function XpBar.QuestsLevel(r)
  local needed = XpBar.Needed(r)
  if num(r.done) > 0 and num(r.done) >= needed then
    return "done"
  end
  if num(r.travel) > 0 and num(r.done) + num(r.travel) >= needed then
    return "travel"
  end
  return nil
end

-- A session's XP rate. Started at login; every XP reading adds what was
-- gained since the last, across level-ups.
function XpBar.NewSession(r, now)
  return { start = now, gained = 0, level = r.level, xp = num(r.xp), xpMax = r.xpMax }
end

function XpBar.Gain(session, r, now)
  if not XpBar.Shows(r) then
    return session
  end
  local gained = 0
  if r.level == session.level then
    gained = num(r.xp) - session.xp
  elseif r.level and session.level and r.level > session.level then
    -- Levelled: the rest of the old level, plus what's in the new one. More
    -- than one level at once can't be told apart, so this undercounts it.
    gained = (session.xpMax - session.xp) + num(r.xp)
  end
  if gained > 0 then
    session.gained = session.gained + gained
  end
  session.level, session.xp, session.xpMax = r.level, num(r.xp), r.xpMax
  return session
end

-- XP per hour this session, or nil when it's too soon or nothing was gained.
function XpBar.PerHour(session, now)
  local elapsed = now - session.start
  if elapsed < XpBar.RATE_MIN_SECONDS or session.gained <= 0 then
    return nil
  end
  return session.gained / elapsed * 3600
end

-- Seconds to level at this session's rate, or nil without a rate.
function XpBar.SecondsToLevel(r, perHour)
  if not perHour or perHour <= 0 then
    return nil
  end
  return XpBar.Needed(r) / perHour * 3600
end

-- The chips above the bar, in order, each { key, text }. options says which
-- the player wants: bag, rate, timeToLevel. Format is Core/Format.lua.
function XpBar.Chips(r, perHour, options, Format)
  local chips = {}
  if options.bag and num(r.bagStacks) > 0 then
    chips[#chips + 1] = { key = "bag", text = "Sleeping bag +" .. r.bagStacks .. "%" }
  end
  if options.rate and perHour then
    chips[#chips + 1] = { key = "rate", text = XpBar.Short(perHour) .. " XP/hr" }
  end
  if options.timeToLevel then
    local quests = XpBar.QuestsLevel(r)
    if quests == "done" then
      chips[#chips + 1] = { key = "turnin", text = "Turn in to level" }
    elseif quests == "travel" then
      chips[#chips + 1] = { key = "turnin", text = "Travel and turn in to level" }
    else
      local seconds = XpBar.SecondsToLevel(r, perHour)
      if seconds then
        chips[#chips + 1] = { key = "level", text = "Level in " .. Format.Duration(seconds) }
      end
    end
  end
  return chips
end

-- The hover tooltip: a title and { left, right } lines.
function XpBar.Tooltip(r, perHour, Format)
  local _, middle = XpBar.Texts(r)
  local lines = {
    { "Experience", XpBar.Number(r.xp) .. " / " .. XpBar.Number(r.xpMax) },
  }
  if num(r.rested) > 0 then
    local rested = XpBar.Number(r.rested)
    if type(r.restCap) == "number" and r.restCap > 0 then
      local cap = math.floor(r.restCap / r.xpMax * 100 + 0.5)
      lines[#lines + 1] = { "Rested (cap " .. cap .. "%)", rested }
    else
      lines[#lines + 1] = { "Rested", rested }
    end
  end
  if num(r.done) > 0 then
    lines[#lines + 1] = { "Ready to turn in (" .. num(r.doneCount) .. ")", XpBar.Number(r.done) }
  end
  if num(r.travel) > 0 then
    lines[#lines + 1] = { "Travel to turn in (" .. num(r.travelCount) .. ")", XpBar.Number(r.travel) }
  end
  if num(r.open) > 0 then
    lines[#lines + 1] = { "Quests in progress (" .. num(r.openCount) .. ")", XpBar.Number(r.open) }
  end
  lines[#lines + 1] = { "Still needed", XpBar.Number(XpBar.Needed(r)) }
  local footer
  if perHour then
    footer = "This session: " .. XpBar.Short(perHour) .. " XP/hr"
    local seconds = XpBar.SecondsToLevel(r, perHour)
    if seconds then
      footer = footer .. " · level in about " .. Format.Duration(seconds)
    end
  end
  return {
    title = "Level " .. tostring(r.level or "?") .. " · " .. middle:match("([%d%.]+%%)$"),
    lines = lines,
    footer = footer,
  }
end

-- The bar's size, like Edit Mode's scale: 50% to 200% in 10% steps, as the buff buttons.
XpBar.SCALE_MIN, XpBar.SCALE_MAX, XpBar.SCALE_STEP = 0.5, 2.0, 0.1

-- A scale pulled into range and onto a step; anything else is 100%.
function XpBar.Scale(scale)
  scale = tonumber(scale) or 1
  scale = math.floor(scale / XpBar.SCALE_STEP + 0.5) * XpBar.SCALE_STEP
  return math.max(XpBar.SCALE_MIN, math.min(XpBar.SCALE_MAX, scale))
end

-- One step bigger (by 1) or smaller (by -1).
function XpBar.StepScale(current, by)
  return XpBar.Scale(XpBar.Scale(current) + by * XpBar.SCALE_STEP)
end

-- "125%"
function XpBar.ScaleLabel(scale)
  return string.format("%d%%", math.floor(XpBar.Scale(scale) * 100 + 0.5))
end

-- A saved position's offsets are in the bar's own scale; keep the bar's
-- anchor in the same place on screen when the scale changes.
function XpBar.Rescale(pos, from, to)
  if type(pos) ~= "table" or not pos[1] then
    return pos
  end
  local k = XpBar.Scale(from) / XpBar.Scale(to)
  return { pos[1], pos[2], (pos[3] or 0) * k, (pos[4] or 0) * k }
end

-- Bar colors (0-1 RGBA). Emberkeep's own: ice blue XP, indigo rested. Pheubar
-- Dusk: its soft purple accent for XP, with a muted blue rested stretch so the
-- two don't blend. Classic follows the game's bar: blue while rested and purple
-- when not, with the rested stretch a faint blue. Quests stay gold either way.
local PALETTES = {
  dusk = {
    xpTop = { 0.73, 0.66, 0.93, 1 },
    xpBottom = { 0.55, 0.46, 0.77, 1 },
    rested = { 0.42, 0.58, 0.92, 0.32 },
    restedMark = { 0.60, 0.74, 1.00, 1 },
    restedText = { 0.76, 0.84, 1.00 },
  },
  emberkeep = {
    xpTop = { 0.50, 0.78, 1.00, 1 },
    xpBottom = { 0.25, 0.56, 0.88, 1 },
    rested = { 0.48, 0.45, 1.00, 0.32 },
    restedMark = { 0.65, 0.64, 1.00, 1 },
    restedText = { 0.83, 0.82, 1.00 },
  },
  classicRested = {
    xpTop = { 0.10, 0.50, 1.00, 1 },
    xpBottom = { 0.00, 0.39, 0.88, 1 },
    rested = { 0.00, 0.39, 0.88, 0.30 },
    restedMark = { 0.40, 0.65, 1.00, 1 },
    restedText = { 0.60, 0.78, 1.00 },
  },
  classicNormal = {
    xpTop = { 0.68, 0.10, 0.65, 1 },
    xpBottom = { 0.58, 0.00, 0.55, 1 },
    rested = { 0.00, 0.39, 0.88, 0.30 },
    restedMark = { 0.40, 0.65, 1.00, 1 },
    restedText = { 0.60, 0.78, 1.00 },
  },
}

-- The bar's colors: the window scheme's (Dusk's purple, Emberkeep's ice blue for
-- the rest), or the game's classic ones, which turn the XP fill blue while the
-- character has rested XP. Each palette is one table, so callers can tell when
-- it changes.
function XpBar.Palette(classic, r, scheme)
  if not classic then
    return scheme == "dusk" and PALETTES.dusk or PALETTES.emberkeep
  end
  local rested = type(r) == "table" and (tonumber(r.rested) or 0) > 0
  return rested and PALETTES.classicRested or PALETTES.classicNormal
end

return XpBar
