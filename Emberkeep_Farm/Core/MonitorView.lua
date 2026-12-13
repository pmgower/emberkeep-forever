-- MonitorView: what the monitor window says, worked out from a session.
-- Pure Lua, so every wording rule is tested without the game.
local _, ns = ...
ns = ns or {}
local MonitorView = {}
ns.MonitorView = MonitorView

local REASONS = {
  manual = "Paused",
  afk = "Paused · AFK",
  resting = "Paused",
  offline = "Paused",
}

-- "1h 09m", "6m", "45s"
function MonitorView.Clock(seconds)
  seconds = math.max(0, math.floor(seconds or 0))
  local h, m = math.floor(seconds / 3600), math.floor(seconds / 60) % 60
  if h > 0 then
    return string.format("%dh %02dm", h, m)
  end
  if m > 0 then
    return m .. "m"
  end
  return seconds .. "s"
end

-- s: a session or nil. place: where you are now, town or inn first.
-- Returns:
--   rate, rateTone       the total per hour ("25g 70s"), for "Total 25g 70s/hr"
--   vendor, ah           per hour: coin + greys, and items to sell on the AH
--   trend, trendTone     "+14% last 15 min", "estimating, 6m in", ...
--   total, clock         the session's total and active time
--   status, statusTone   "Live", "Paused · Tarren Mill", "Stopped"
--   bars                 the graph: { vendor, ah } per hour at each sample
-- Tones: "gold", "dim", "good", "bad", "warn".
function MonitorView.Build(s, now, place)
  local Session, Money = ns.Session, ns.Money
  local v = { bars = {}, vendor = "-", ah = "-" }
  if not s or (not s.running and Session.Active(s, now) == 0 and Session.Total(s) == 0) then
    v.rate, v.rateTone = "-", "dim"
    v.trend, v.trendTone = "click to start", "dim"
    v.total, v.clock = Money.Format(0), MonitorView.Clock(0)
    v.status, v.statusTone = "No session", "dim"
    return v
  end
  local rate = Session.Rate(s, now)
  local vendor, ah = Session.SplitRate(s, now)
  local active = Session.Active(s, now)
  if not rate then
    v.rate, v.rateTone = "~", "dim"
    v.trend, v.trendTone = "estimating", "dim"
  elseif Session.IsWarming(s, now) then
    v.rate, v.rateTone = Money.Rough(rate), "dim"
    v.vendor, v.ah = Money.Rough(vendor), Money.Rough(ah)
    v.trend, v.trendTone = "estimating, " .. MonitorView.Clock(active) .. " in", "dim"
  else
    v.rate, v.rateTone = Money.Format(rate), "gold"
    v.vendor, v.ah = Money.Format(vendor), Money.Format(ah)
    local t = Session.Trend(s, now)
    if t and math.abs(t) >= 0.05 then
      local pct = math.floor(math.abs(t) * 100 + 0.5)
      v.trend = (t > 0 and "+" or "-") .. pct .. "% last 15 min"
      v.trendTone = t > 0 and "good" or "bad"
    elseif t then
      v.trend, v.trendTone = "steady", "dim"
    else
      v.trend, v.trendTone = "", "dim"
    end
  end
  v.total, v.clock = Money.Format(Session.Total(s)), MonitorView.Clock(active)
  local reason = Session.PauseReason(s)
  if not s.running then
    v.status, v.statusTone = "Stopped", "warn"
  elseif reason then
    v.status = REASONS[reason]
    if reason == "resting" and place and place ~= "" then
      v.status = "Paused · " .. place
    end
    v.statusTone = "warn"
  else
    v.status, v.statusTone = "Live", "good"
  end
  for _, p in ipairs(Session.Curve(s)) do
    v.bars[#v.bars + 1] = { vendor = p.vendor, ah = math.max(0, p.rate - p.vendor) }
  end
  return v
end

return MonitorView
