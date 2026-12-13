-- App: wires game events to the farm session and the monitor. Read-only:
-- it never sells, loots, sends chat or acts for you.
local addonName, ns = ...
local App = {}
ns.App = App

local Session, Money, MonitorView, Game = ns.Session, ns.Money, ns.MonitorView, ns.Game
local db, name, parser
local pending = {} -- items looted before the client had their info: { id, count, at, tries }
local PENDING_TRIES = 10

local function current()
  return db and name and db.current[name] or nil
end

local function say(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff9fd0ffEmberkeep Farm|r: " .. msg)
end

function App.Refresh()
  ns.Monitor.Render(MonitorView.Build(current(), Game.Now(), Game.Place()))
end

-- Pause reasons that come from the game, read fresh.
local function readPauses(s, now)
  Session.SetPaused(s, "resting", Game.IsResting(), now)
  Session.SetPaused(s, "afk", Game.IsAFK(), now)
end

function App.Start()
  local s = current()
  local now = Game.Now()
  if not s or s.saved or not s.running and Session.Active(s, now) == 0 then
    s = Session.New({ zone = Game.Zone(), level = Game.Level(), class = Game.Class(), char = name })
    db.current[name] = s
  end
  Session.SetPaused(s, "manual", false, now)
  Session.Start(s, now)
  readPauses(s, now)
  App.Refresh()
end

function App.TogglePause()
  local s = current()
  if not (s and s.running) then
    return
  end
  Session.SetPaused(s, "manual", not s.paused.manual, Game.Now())
  App.Refresh()
end

-- Stops the clock and saves the session to EmberkeepFarmDB.sessions.
function App.Stop()
  local s = current()
  if not (s and s.running) then
    return
  end
  local now = Game.Now()
  Session.Stop(s, now)
  db.sessions[#db.sessions + 1] = Session.Record(s, now)
  s.saved = true
  say(
    "session saved: "
      .. Money.Format(Session.Total(s))
      .. " in "
      .. MonitorView.Clock(Session.Active(s, now))
      .. "."
  )
  App.Refresh()
end

-- Throws the session away without saving it.
function App.Reset()
  if db and name then
    db.current[name] = nil
  end
  pending = {}
  App.Refresh()
end

local function menu()
  local s = current()
  local items = {}
  if s and s.running then
    items[#items + 1] = { text = s.paused.manual and "Resume" or "Pause", fn = App.TogglePause }
    items[#items + 1] = { text = "Stop and save", fn = App.Stop }
  else
    items[#items + 1] = { text = "Start a session", fn = App.Start }
  end
  items[#items + 1] = { text = "Reset (discard this session)", fn = App.Reset }
  return items
end

local function click()
  local s = current()
  if not (s and s.running) then
    App.Start()
  end
end

local function tooltip(tip)
  local s = current()
  tip:AddLine("Emberkeep Farm", 0.73, 0.83, 0.96)
  if not s then
    tip:AddLine("Click to start a farm session.", 0.8, 0.8, 0.8)
    tip:AddLine("Right-click for the menu.", 0.54, 0.61, 0.70)
    return
  end
  local now = Game.Now()
  tip:AddDoubleLine("Zone", s.zone or "?", 0.54, 0.61, 0.70, 1, 1, 1)
  tip:AddDoubleLine("Active time", MonitorView.Clock(Session.Active(s, now)), 0.54, 0.61, 0.70, 1, 1, 1)
  local sure, ah = Session.Split(s)
  tip:AddDoubleLine("Sure gold", Money.Format(sure), 0.54, 0.61, 0.70, 1, 0.82, 0.35)
  tip:AddDoubleLine("   coin off bodies", Money.Format(s.coin), 0.54, 0.61, 0.70, 1, 1, 1)
  tip:AddDoubleLine("   greys (vendor)", Money.Format(s.greys or 0), 0.54, 0.61, 0.70, 1, 1, 1)
  tip:AddDoubleLine("AH items (vendor price for now)", Money.Format(ah), 0.54, 0.61, 0.70, 1, 0.82, 0.35)
  local best = Session.BestDrop(s)
  if best then
    tip:AddDoubleLine(
      "Best drop",
      Game.QualityHex(best.quality) .. (best.name or "?") .. "|r " .. Money.Format(best.value),
      0.54,
      0.61,
      0.70,
      1,
      1,
      1
    )
  end
  if #s.feed > 0 then
    tip:AddLine(" ")
    tip:AddLine("Latest loot", 0.73, 0.83, 0.96)
    for i = 1, math.min(6, #s.feed) do
      local f = s.feed[i]
      local label = "|cffffd25aCoin|r"
      if f.id then
        local count = f.count > 1 and (" x" .. f.count) or ""
        label = Game.QualityHex(f.quality) .. (f.name or "?") .. "|r" .. count
      end
      tip:AddDoubleLine(label, Money.Format(f.value), 1, 1, 1, 1, 0.82, 0.35)
    end
  end
  tip:AddLine(" ")
  tip:AddLine("Right-click: pause, stop and save, reset, move and resize.", 0.54, 0.61, 0.70)
end

local function addItem(s, id, count, now)
  local info = Game.ItemInfo(id)
  if not info then
    return false
  end
  Session.AddItem(s, id, count, info.sellPrice, { name = info.name, quality = info.quality }, now)
  return true
end

local function retryPending(onlyId)
  local s = current()
  if not s then
    pending = {}
    return
  end
  for i = #pending, 1, -1 do
    local p = pending[i]
    if not onlyId or p.id == onlyId then
      p.tries = p.tries + 1
      if addItem(s, p.id, p.count, p.at) or p.tries >= PENDING_TRIES then
        table.remove(pending, i)
      end
    end
  end
end

local lastCheckIn = 0
local function tick()
  if not db then
    return
  end
  local now = Game.Now()
  if now - lastCheckIn >= 5 then
    db.seenAt, lastCheckIn = now, now
  end
  local s = current()
  if s then
    Session.Sample(s, now)
  end
  if #pending > 0 then
    retryPending()
  end
  if ns.Monitor.IsShown() then
    App.Refresh()
  end
end

local function onLogin()
  name = Game.Name() or "?"
  parser = ns.LootMessage.New(Game.LootStrings())
  local s = current()
  local now = Game.Now()
  if s then
    Session.Recover(s, db.seenAt, now)
    readPauses(s, now)
  end
  db.seenAt = now
  ns.Monitor.Create(db.monitor, { tooltip = tooltip, menu = menu, click = click })
  App.Refresh()
  if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(1, tick)
  end
end

local handlers = {}

handlers.ADDON_LOADED = function(loaded)
  if loaded == addonName then
    EmberkeepFarmDB = ns.Store.Init(EmberkeepFarmDB)
    db = EmberkeepFarmDB
  end
end

handlers.PLAYER_LOGIN = onLogin

handlers.PLAYER_LOGOUT = function()
  local s = current()
  if s then
    Session.SetPaused(s, "offline", true, Game.Now())
  end
end

handlers.CHAT_MSG_MONEY = function(text)
  local s = current()
  if not (s and parser) then
    return
  end
  if Session.AddCoin(s, parser:Coin(text), Game.Now()) then
    App.Refresh()
  end
end

handlers.CHAT_MSG_LOOT = function(text)
  local s = current()
  if not (s and s.running and parser) then
    return
  end
  local link, count = parser:Item(text)
  local id = ns.LootMessage.ItemId(link)
  if not id then
    return
  end
  local now = Game.Now()
  if addItem(s, id, count, now) then
    App.Refresh()
  else
    pending[#pending + 1] = { id = id, count = count, at = now, tries = 0 }
  end
end

handlers.GET_ITEM_INFO_RECEIVED = function(id)
  if #pending > 0 then
    retryPending(tonumber(id))
  end
end

local function pausesChanged()
  local s = current()
  if s then
    readPauses(s, Game.Now())
    App.Refresh()
  end
end

handlers.PLAYER_UPDATE_RESTING = pausesChanged
handlers.ZONE_CHANGED_NEW_AREA = pausesChanged
handlers.ZONE_CHANGED = pausesChanged -- walking into an inn or a town
handlers.PLAYER_FLAGS_CHANGED = function(unit)
  if unit == "player" then
    pausesChanged()
  end
end

local frame = CreateFrame("Frame")
for event in pairs(handlers) do
  frame:RegisterEvent(event)
end
frame:SetScript("OnEvent", function(_, event, ...)
  handlers[event](...)
end)

App.handlers = handlers
