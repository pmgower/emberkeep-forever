-- Session: one farm session, as a plain table that lives in SavedVariables.
-- Pure Lua: every function takes the time (`now`, seconds) from its caller.
--
-- The clock counts only "active" time: the session is running and nothing
-- pauses it. Pause reasons (resting in a city or inn, AFK, logged out) are a
-- set, so going AFK in a city and then leaving the city still waits for the
-- AFK to end. Gold per hour is everything looted divided by active time.
--
-- A sample of the total is kept each active minute, so the monitor can draw
-- the session and tell whether the last 15 minutes beat the session average.
--
-- Value is split two ways, because only one of them is money in the bank:
--   vendor  coin off bodies plus grey (poor) items, which any vendor buys
--   ah      every other item: worth what the auction house pays, if it sells
local _, ns = ...
ns = ns or {}
local Session = {}
ns.Session = Session

Session.SAMPLE_EVERY = 60 -- active seconds between graph samples
Session.WARM_UP = 300 -- active seconds before the rate is worth trusting
Session.RECENT = 900 -- the "last 15 minutes" window
Session.MAX_SAMPLES = 240 -- 4 hours at one a minute; older ones thin out
Session.MAX_FEED = 50 -- recent loot lines kept
Session.POOR = 0 -- the game's quality number for grey items

function Session.New(meta)
  meta = meta or {}
  return {
    running = false,
    active = 0, -- active seconds banked before `since`
    since = nil, -- when the clock last started counting; nil while not counting
    paused = {}, -- reason -> true
    coin = 0,
    items = 0, -- copper value of looted items
    greys = 0, -- the part of `items` that is grey (poor quality) vendor trash
    destroyed = 0, -- copper value of looted items you destroyed since (already taken off `items`)
    loot = {}, -- itemId -> { name, quality, count, value }
    feed = {}, -- newest first: { at, id, name, quality, count, value } (id nil = coin)
    samples = {}, -- { active, total }
    zone = meta.zone,
    level = meta.level,
    class = meta.class,
    char = meta.char,
  }
end

local function counting(s)
  return s.running and next(s.paused) == nil
end

-- Banks the time since `since`, so a state change can't lose or double it.
local function settle(s, now)
  if s.since then
    s.active = s.active + math.max(0, now - s.since)
    s.since = nil
  end
end

local function update(s, now)
  settle(s, now)
  if counting(s) then
    s.since = now
  end
end

-- After a /reload, a crash or a disconnect, the clock may still say it was
-- counting. Count it only up to `lastSeen` (when the addon last checked in),
-- never the time the game was closed.
function Session.Recover(s, lastSeen, now)
  if s.since then
    local upTo = math.min(now, tonumber(lastSeen) or s.since)
    s.active = s.active + math.max(0, upTo - s.since)
    s.since = nil
  end
  s.paused.offline = nil
  update(s, now)
end

function Session.IsCounting(s)
  return counting(s)
end

function Session.Start(s, now)
  s.running = true
  update(s, now)
end

function Session.Stop(s, now)
  s.running = false
  update(s, now)
end

-- reason: "resting", "afk", "offline", "manual". on: true pauses, false lifts it.
function Session.SetPaused(s, reason, on, now)
  s.paused[reason] = on and true or nil
  update(s, now)
end

-- The reason to show, most useful first, or nil when nothing pauses it.
function Session.PauseReason(s)
  for _, r in ipairs({ "manual", "afk", "resting", "offline" }) do
    if s.paused[r] then
      return r
    end
  end
  return nil
end

function Session.Active(s, now)
  return s.active + (s.since and math.max(0, now - s.since) or 0)
end

function Session.Total(s)
  return s.coin + s.items
end

-- Copper per hour over the whole session, or nil before a minute has passed.
function Session.Rate(s, now)
  local active = Session.Active(s, now)
  if active < 60 then
    return nil
  end
  return Session.Total(s) / active * 3600
end

-- Copper looted, split: vendor (coin + greys), ah (everything else).
function Session.Split(s)
  local greys = s.greys or 0
  return s.coin + greys, s.items - greys
end

-- The same split per hour, or nil before a minute has passed.
function Session.SplitRate(s, now)
  local active = Session.Active(s, now)
  if active < 60 then
    return nil
  end
  local vendor, ah = Session.Split(s)
  return vendor / active * 3600, ah / active * 3600
end

function Session.IsWarming(s, now)
  return Session.Active(s, now) < Session.WARM_UP
end

local function push(s, entry)
  table.insert(s.feed, 1, entry)
  for i = #s.feed, Session.MAX_FEED + 1, -1 do
    s.feed[i] = nil
  end
end

-- Loot only counts while the session is running, paused or not: a pause
-- stops the clock, but what you loot in it is still yours.
function Session.AddCoin(s, copper, now)
  if not s.running or type(copper) ~= "number" or copper <= 0 then
    return false
  end
  s.coin = s.coin + copper
  push(s, { at = now, count = 1, value = copper })
  return true
end

-- value: copper for ONE of the item (0 if it can't be sold).
function Session.AddItem(s, id, count, value, info, now)
  if not s.running or type(id) ~= "number" then
    return false
  end
  count = math.max(1, math.floor(tonumber(count) or 1))
  value = math.max(0, tonumber(value) or 0)
  info = info or {}
  local row = s.loot[id]
  if not row then
    row = { name = info.name, quality = info.quality, count = 0, value = value }
    s.loot[id] = row
  end
  row.count = row.count + count
  row.value = value
  s.items = s.items + count * value
  if info.quality == Session.POOR then
    s.greys = (s.greys or 0) + count * value
  end
  push(
    s,
    { at = now, id = id, name = info.name, quality = info.quality, count = count, value = count * value }
  )
  return true
end

-- You destroyed `count` of an item (to make room, say). Only what this
-- session looted comes off, at the value it was counted at: an older stack of
-- the same item was never counted, so destroying it changes nothing.
-- Returns how many came off.
function Session.RemoveItem(s, id, count, now)
  local row = s.loot[id]
  count = math.floor(tonumber(count) or 0)
  if not row or count <= 0 then
    return 0
  end
  local n = math.min(count, row.count - (row.destroyed or 0))
  if n <= 0 then
    return 0
  end
  row.destroyed = (row.destroyed or 0) + n
  local value = n * row.value
  s.items = s.items - value
  s.destroyed = (s.destroyed or 0) + value
  if row.quality == Session.POOR then
    s.greys = (s.greys or 0) - value
  end
  push(
    s,
    { at = now, id = id, name = row.name, quality = row.quality, count = n, value = -value, destroyed = true }
  )
  return n
end

-- Called often (each second is fine): takes a sample each active minute.
function Session.Sample(s, now)
  local active = Session.Active(s, now)
  local last = s.samples[#s.samples]
  if active < Session.SAMPLE_EVERY then
    return false
  end
  if last and active - last.active < Session.SAMPLE_EVERY then
    return false
  end
  local vendor = Session.Split(s)
  s.samples[#s.samples + 1] = { active = active, total = Session.Total(s), vendor = vendor }
  if #s.samples > Session.MAX_SAMPLES then
    -- Thin out: keep every other sample, so the graph still spans the session.
    local kept = {}
    for i = 1, #s.samples, 2 do
      kept[#kept + 1] = s.samples[i]
    end
    s.samples = kept
  end
  return true
end

-- The session's rate at each sample, for the graph: { active, rate, vendor }
-- (vendor: the vendor part of the rate).
function Session.Curve(s)
  local out = {}
  for _, p in ipairs(s.samples) do
    if p.active > 0 then
      out[#out + 1] = {
        active = p.active,
        rate = p.total / p.active * 3600,
        vendor = (p.vendor or 0) / p.active * 3600,
      }
    end
  end
  return out
end

-- How the last 15 active minutes compare with the whole session: a fraction
-- (0.14 = 14% better, -0.2 = 20% worse), or nil until there's a full window
-- before them to compare against.
function Session.Trend(s, now)
  local active = Session.Active(s, now)
  if active < Session.RECENT * 2 then
    return nil
  end
  local rate = Session.Rate(s, now)
  if not rate or rate <= 0 then
    return nil
  end
  -- The newest sample at or before the window's start.
  local from
  for i = #s.samples, 1, -1 do
    if s.samples[i].active <= active - Session.RECENT then
      from = s.samples[i]
      break
    end
  end
  if not from then
    return nil
  end
  local span = active - from.active
  local recent = (Session.Total(s) - from.total) / span * 3600
  return recent / rate - 1
end

-- The most valuable single item looted and kept, or nil: { id, name, quality, value }.
function Session.BestDrop(s)
  local best
  for id, row in pairs(s.loot) do
    local kept = row.count - (row.destroyed or 0)
    if kept > 0 and row.value > 0 and (not best or row.value > best.value) then
      best = { id = id, name = row.name, quality = row.quality, value = row.value }
    end
  end
  return best
end

-- What's saved when a session ends: totals only, no feed or samples.
function Session.Record(s, now)
  local items = {}
  for id, row in pairs(s.loot) do
    items[id] = row.count - (row.destroyed or 0)
  end
  return {
    endedAt = now,
    active = Session.Active(s, now),
    coin = s.coin,
    items = s.items,
    greys = s.greys or 0,
    destroyed = s.destroyed or 0,
    loot = items,
    zone = s.zone,
    level = s.level,
    class = s.class,
    char = s.char,
  }
end

return Session
