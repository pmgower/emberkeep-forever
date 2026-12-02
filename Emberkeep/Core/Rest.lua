-- Rest: rested XP. Turns the last thing the game reported about a character
-- (a rest observation) into where their rested XP is now, and ranks who to
-- play next. Pure Lua.
--
-- Rates (WoW Forever): in an inn or city rested XP builds at 5% of a level per
-- 8 hours (measured about 4.9% on Forever), a quarter of that elsewhere (the
-- Classic rule, not yet measured on Forever), up to 150% of a level. Legacy's
-- Well Rested perk (0 to 5 ranks) adds 4% to the rate and 4% to the cap per
-- rank, so the cap is 150% x (1 + 0.04 per rank): 162.0% at rank 2, as the game
-- reports it (checked 2026-11-24).
local _, ns = ...
ns = ns or {}
local Rest = {}
ns.Rest = Rest

Rest.CAP = 1.5
Rest.PER_SECOND = 0.05 / (8 * 3600) -- share of a level per second, resting
Rest.AWAY = 0.25
Rest.WELL_RESTED_STEP = 0.04
Rest.WELL_RESTED_MAX = 5

-- observation: { rested, xp, xpMax, resting, bag, at }. xp is how far into
-- the level they are. bag is true while lying
-- in a Cozy Sleeping Bag, which rests you like an inn wherever it's unrolled.
-- Saves it on the character unless it's a bad read: XP to level reads 0
-- while logging out, and that must not replace a good observation.
function Rest.Observe(c, obs)
  if type(obs.xpMax) ~= "number" or obs.xpMax <= 0 or type(obs.at) ~= "number" then
    return false
  end
  c.rest = {
    rested = math.max(0, tonumber(obs.rested) or 0),
    xp = (type(obs.xp) == "number" and obs.xp >= 0) and obs.xp or nil,
    xpMax = obs.xpMax,
    resting = obs.resting and true or false,
    bag = (obs.resting and obs.bag) and true or nil,
    at = obs.at,
  }
  return true
end

-- Where a character is resting: "bag" (a sleeping bag), "inn" (an inn or a
-- city: the game doesn't tell them apart) or "outside".
function Rest.Where(rest)
  if not (rest and rest.resting) then
    return "outside"
  end
  return rest.bag and "bag" or "inn"
end

-- Legacy points are earned by the account but spent by each character, so
-- every character has its own Well Rested rank. Saves a good reading; one the
-- game couldn't answer keeps the last. nil on the character means never read.
function Rest.ObserveRank(c, rank)
  if type(rank) ~= "number" or rank < 0 or rank > Rest.WELL_RESTED_MAX then
    return false
  end
  c.wellRested = rank
  return true
end

-- What a rank does, for the tooltip: "Fills 8% faster, holds up to 162%".
function Rest.RankEffect(rank)
  local percent = Rest.WELL_RESTED_STEP * rank * 100
  local cap = Rest.CAP * (1 + Rest.WELL_RESTED_STEP * rank) * 100
  return string.format("Fills %d%% faster, holds up to %d%%", percent + 0.5, cap + 0.5)
end

-- Where a character's rested XP is at `now`: rested XP, cap, percent of a
-- level, whether it's full, when it filled (or will), seconds to full.
-- rank is the character's Well Rested rank; one never read counts as 0.
function Rest.Project(rest, now, rank)
  local bonus = 1 + Rest.WELL_RESTED_STEP * (rank or 0)
  local cap = rest.xpMax * Rest.CAP * bonus
  local rate = rest.xpMax * Rest.PER_SECOND * bonus * (rest.resting and 1 or Rest.AWAY)
  local start = math.min(rest.rested, cap)
  local fullAt = rest.at + (cap - start) / rate
  local elapsed = math.max(0, now - rest.at)
  local rested = math.min(cap, start + elapsed * rate)
  local full = rested >= cap
  return {
    rested = rested,
    cap = cap,
    percent = rested / rest.xpMax * 100,
    capPercent = cap / rest.xpMax * 100,
    full = full,
    fullAt = fullAt,
    secondsToFull = full and 0 or (fullAt - now),
  }
end

-- "12.5%", or "150%" when full. Rounded like other XP bars, except that an alt
-- not yet full never rounds up to its cap: "150.0%" would read as full.
function Rest.PercentText(p)
  if p.full then
    return math.floor(p.percent + 0.5) .. "%"
  end
  local tenths = math.floor(p.percent * 10 + 0.5)
  if tenths >= math.floor(p.capPercent * 10 + 0.5) then
    tenths = tenths - 1
  end
  return string.format("%.1f%%", tenths / 10)
end

-- Characters to show on the Rested focus: below max level, with a rest
-- observation. Full ones first, alphabetically (the game doesn't tell addons
-- the character select order); then the rest by how full, highest first.
function Rest.Ranking(characters, maxLevel, now)
  local rows = {}
  for _, c in ipairs(characters) do
    if c.rest and (c.level or 0) < maxLevel then
      rows[#rows + 1] = { character = c, projection = Rest.Project(c.rest, now, c.wellRested) }
    end
  end
  table.sort(rows, function(a, b)
    local pa, pb = a.projection, b.projection
    if pa.full ~= pb.full then
      return pa.full
    end
    if not pa.full and pa.percent ~= pb.percent then
      return pa.percent > pb.percent
    end
    return tostring(a.character.name) < tostring(b.character.name)
  end)
  return rows
end

-- The Cozy Sleeping Bag's XP buff (up to +3%, for 2 hours).
Rest.BAG_BUFF_MAX = 3

-- reading: { stacks, left (seconds) } or nil when the buff isn't there. Saves
-- it with the time, and clears it once it's gone.
function Rest.ObserveBagBuff(c, reading, now)
  local had = c.bagBuff
  if reading then
    c.bagBuff = { stacks = reading.stacks, left = reading.left, at = now }
  else
    c.bagBuff = nil
  end
  return (had == nil) ~= (reading == nil) or (had and had.stacks ~= reading.stacks) or false
end

-- The buff on a character: { stacks, left } or nil when it has run out.
-- Its timer runs while you play, so a logged-out alt had what was left at
-- their last reading less the time played since, until they logged out.
-- offline is what logging in showed the timer does while logged out: "runs"
-- takes that time off too; "paused" (or not known yet) doesn't.
function Rest.BagBuff(c, now, current, offline)
  local b = c.bagBuff
  if not b then
    return nil
  end
  local stop = current and now or math.max(b.at, c.lastSeen or b.at)
  local left = b.left - math.max(0, stop - b.at)
  if not current and offline == "runs" then
    left = left - math.max(0, now - stop)
  end
  if left <= 0 then
    return nil
  end
  return { stacks = b.stacks, left = left }
end

-- What logging in shows about the timer while logged out. saved is the
-- character's buff and lastSeen from before this login; reading is the buff
-- now. "paused" if it had as long left as at logout, "runs" if the time
-- logged out came off it, nil if it can't tell (a minute either way is
-- allowed for, and a short time away can't tell them apart).
function Rest.OfflineTimer(saved, lastSeen, reading, now)
  if not (saved and lastSeen and reading) then
    return nil
  end
  local away = now - lastSeen
  local atLogout = saved.left - math.max(0, lastSeen - saved.at)
  if away < 300 or atLogout <= away then
    return nil
  end
  if math.abs(reading.left - atLogout) <= 60 then
    return "paused"
  elseif math.abs(reading.left - (atLogout - away)) <= 60 then
    return "runs"
  end
  return nil
end

-- "+3%, 1h 40m left" for the Rested tab and its tooltip.
function Rest.BagBuffText(buff, Format)
  return "+" .. buff.stacks .. "%, " .. Format.Duration(buff.left) .. " left"
end

return Rest
