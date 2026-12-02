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

-- What the login popup says, or nil when the character you're on has no
-- points to spend (then there's nothing to do here, so no popup).
-- Returns { left = this character's points, others = { { key, name, left } }
-- for every other alt with points to spend (with classFile), most first,
-- then by name }.
-- deps: Roster (for Characters and DisplayName); opts.hideSurnames.
function Legacy.Reminder(db, currentKey, deps, opts)
  local me = db.characters[currentKey]
  local left = Legacy.Left(db, me)
  if not (left and left > 0) then
    return nil
  end
  local others = {}
  for _, c in ipairs(deps.Roster.Characters(db.characters)) do
    local n = Legacy.Left(db, c)
    if c.key ~= currentKey and n and n > 0 then
      local name = deps.Roster.DisplayName(c, opts and opts.hideSurnames)
      others[#others + 1] = { key = c.key, name = name, classFile = c.classFile, left = n }
    end
  end
  table.sort(others, function(a, b)
    if a.left ~= b.left then
      return a.left > b.left
    end
    return a.name < b.name
  end)
  return { left = left, others = others }
end

-- "3 Legacy points" / "1 Legacy point".
function Legacy.Points(n)
  return n .. (n == 1 and " Legacy point" or " Legacy points")
end

return Legacy
