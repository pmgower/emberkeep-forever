-- Legacy: how many Legacy points each alt has left to spend. Pure Lua.
--
-- Points are earned by the account but spent by each character, up to a cap
-- (16 at launch). The game only tells the character you're on: points left
-- and points spent (checked in game by Alts Forever's author, 2026-10-12).
-- So Emberkeep saves the account's pool (left + spent, the most ever seen) and
-- each alt's spent count; an alt's points left are the pool less its spent,
-- which keeps counting up for alts that are logged out when you earn a point.
local _, ns = ...
ns = ns or {}
local Legacy = {}
ns.Legacy = Legacy

local function count(n)
  return type(n) == "number" and n >= 0 and n == math.floor(n)
end

-- Saves a reading of the character you're on: `left` and `spent` as the game
-- gives them. Returns true when anything saved changed. A reading that adds up
-- to less than the saved pool was taken before the game had the data (points
-- are never taken away), so it's ignored rather than let it undo a good one.
function Legacy.Observe(db, c, left, spent)
  if not (count(left) and count(spent)) then
    return false
  end
  local pool = left + spent
  local old = db.legacyPool
  if type(old) == "number" and pool < old then
    return false
  end
  local changed = pool ~= old or c.legacySpent ~= spent
  db.legacyPool = pool
  c.legacySpent = spent
  return changed
end

-- Points the character has left to spend, or nil when never read.
function Legacy.Left(db, c)
  local pool, spent = db.legacyPool, c and c.legacySpent
  if not (type(pool) == "number" and type(spent) == "number") then
    return nil
  end
  return pool > spent and pool - spent or 0
end

-- The points each character can spend in all, or nil before any reading.
function Legacy.Pool(db)
  return type(db.legacyPool) == "number" and db.legacyPool or nil
end

return Legacy
