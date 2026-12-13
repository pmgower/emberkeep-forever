-- FarmRows: the rows of the Farm tab's tables, as plain text and kinds.
-- Pure Lua; the tab colours them.
local _, ns = ...
ns = ns or {}
local FarmRows = {}
ns.FarmRows = FarmRows

-- The Loot section: every feed entry of a session, newest first.
-- Each row: { time, name, quality, count, value, kind } where kind is
-- "coin", "vendor" (a grey), "ah" or "destroyed", and value is copper (negative
-- when destroyed). clock(at) formats a time of day.
function FarmRows.Loot(s, clock)
  local rows = {}
  for _, f in ipairs(s and s.feed or {}) do
    local kind
    if f.destroyed then
      kind = "destroyed"
    elseif not f.id then
      kind = "coin"
    elseif f.quality == ns.Session.POOR then
      kind = "vendor"
    else
      kind = "ah"
    end
    rows[#rows + 1] = {
      time = clock(f.at),
      id = f.id,
      name = f.id and (f.name or ("item " .. f.id)) or "Coin",
      quality = f.quality,
      count = f.id and f.count or nil,
      value = f.value,
      kind = kind,
    }
  end
  return rows
end

-- The Sessions section: saved sessions, newest first, with their rates.
-- day(at) formats a date. Each row: { date, char, zone, level, active,
-- rate, vendorRate, ahRate } (rates in copper per hour, nil under a minute).
function FarmRows.Sessions(sessions, day)
  local rows = {}
  for i = #(sessions or {}), 1, -1 do
    local r = sessions[i]
    local active = tonumber(r.active) or 0
    local vendor = (r.coin or 0) + (r.greys or 0)
    local total = (r.coin or 0) + (r.items or 0)
    local per = function(copper)
      return active >= 60 and copper / active * 3600 or nil
    end
    rows[#rows + 1] = {
      date = day(r.endedAt),
      char = r.char or "?",
      zone = r.zone or "?",
      level = r.level,
      active = active,
      total = total,
      rate = per(total),
      vendorRate = per(vendor),
      ahRate = per(total - vendor),
    }
  end
  return rows
end

return FarmRows
