-- MonitorView: what the monitor window says, worked out from a session.
-- Pure Lua, so every wording rule is tested without the game.
local _, ns = ...
ns = ns or {}
local MonitorView = {}
ns.MonitorView = MonitorView

local REASONS = {
  manual = "Paused",
  afk = "Paused: AFK",
  resting = "Paused: resting",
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

-- s: a session or nil. zone: where you are now, town or inn first (for the status line).
-- Returns { rate, rateTone, trend, trendTone, split, total, clock, status, statusTone, points }.
-- split: "sure 7g 40s · AH 18g 30s", both per hour (coin + greys vs items to sell).
-- Tones: "gold", "dim", "good", "bad", "warn".
function MonitorView.Build(s, now, zone)
  local Session, Money = ns.Session, ns.Money
  local v = { points = {} }
  if not s or (not s.running and Session.Active(s, now) == 0 and Session.Total(s) == 0) then
    v.rate, v.rateTone = "No session", "dim"
    v.trend, v.trendTone = "right-click to start", "dim"
    v.split = ""
    v.total, v.clock = Money.Format(0), MonitorView.Clock(0)
    v.status, v.statusTone = "Stopped", "dim"
    return v
  end
  local rate = Session.Rate(s, now)
  local active = Session.Active(s, now)
  if not rate then
    v.rate, v.rateTone = "~", "dim"
    v.trend, v.trendTone = "estimating", "dim"
  elseif Session.IsWarming(s, now) then
    v.rate, v.rateTone = Money.Rough(rate), "dim"
    v.trend, v.trendTone = "estimating, " .. MonitorView.Clock(active) .. " in", "dim"
  else
    v.rate, v.rateTone = Money.Format(rate), "gold"
    local t = Session.Trend(s, now)
    if t and math.abs(t) >= 0.05 then
      local pct = math.floor(math.abs(t) * 100 + 0.5)
      v.trend = (t > 0 and "up " or "down ") .. pct .. "% in the last 15m"
      v.trendTone = t > 0 and "good" or "bad"
    elseif t then
      v.trend, v.trendTone = "steady", "dim"
    else
      v.trend, v.trendTone = "", "dim"
    end
  end
  local sure, ah = Session.SplitRate(s, now)
  if not sure then
    v.split = ""
  elseif Session.IsWarming(s, now) then
    v.split = "sure " .. Money.Rough(sure) .. " · AH " .. Money.Rough(ah)
  else
    v.split = "sure " .. Money.Format(sure) .. " · AH " .. Money.Format(ah)
  end
  v.total, v.clock = Money.Format(Session.Total(s)), MonitorView.Clock(active)
  local reason = Session.PauseReason(s)
  if not s.running then
    v.status, v.statusTone = "Stopped", "warn"
  elseif reason then
    v.status = REASONS[reason]
    if reason == "resting" and zone and zone ~= "" then
      v.status = "Paused: in " .. zone
    end
    v.statusTone = "warn"
  else
    v.status, v.statusTone = "Counting", "good"
  end
  for _, p in ipairs(Session.Curve(s)) do
    v.points[#v.points + 1] = p.rate
  end
  return v
end

return MonitorView
