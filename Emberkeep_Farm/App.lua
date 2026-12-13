-- App: wires game events to the farm session and the monitor. Read-only:
-- it never sells, loots, sends chat or acts for you.
local addonName, ns = ...
local App = {}
ns.App = App

local Session, Money, MonitorView, Game = ns.Session, ns.Money, ns.MonitorView, ns.Game
local db, name, parser
local pending = {} -- items looted before the client had their info: { id, count, at, tries }
local PENDING_TRIES = 10
local held -- the looted item on the cursor, and how many were in the bags: { id, before }
local DESTROY_SETTLE = 0.3 -- seconds for the bags to update after a destroy

local function current()
  return db and name and db.current[name] or nil
end

local function say(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff9fd0ffEmberkeep Farm|r: " .. msg)
end

-- The session on screen, and the saved variables, for the Farm tab.
function App.Current()
  return current()
end

function App.DB()
  return db
end

function App.Refresh()
  ns.Monitor.Render(MonitorView.Build(current(), Game.Now(), Game.Place()))
  ns.FarmTab.Changed()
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
  items[#items + 1] = { text = "Open the Farm tab", fn = ns.FarmTab.Open }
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
  local vendor, ah = Session.Split(s)
  tip:AddDoubleLine("Vendor", Money.Format(vendor), 0.54, 0.61, 0.70, 1, 0.82, 0.35)
  tip:AddDoubleLine("   coin off bodies", Money.Format(s.coin), 0.54, 0.61, 0.70, 1, 1, 1)
  tip:AddDoubleLine("   greys (vendor)", Money.Format(s.greys or 0), 0.54, 0.61, 0.70, 1, 1, 1)
  tip:AddDoubleLine("AH (vendor price for now)", Money.Format(ah), 0.54, 0.61, 0.70, 1, 0.82, 0.35)
  if (s.destroyed or 0) > 0 then
    tip:AddDoubleLine(
      "Destroyed (taken off)",
      "-" .. Money.Format(s.destroyed),
      0.54,
      0.61,
      0.70,
      1,
      0.42,
      0.37
    )
  end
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
      if f.destroyed then
        tip:AddDoubleLine("Destroyed " .. label, "-" .. Money.Format(-f.value), 1, 1, 1, 1, 0.42, 0.37)
      else
        tip:AddDoubleLine(label, Money.Format(f.value), 1, 1, 1, 1, 0.82, 0.35)
      end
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

-- Destroying: the game only says "the cursor item is gone", so remember what
-- was picked up and how many were in the bags, and count what's missing after.
local function destroyed()
  local h = held
  held = nil
  local s = current()
  if not (h and s) then
    return
  end
  local function settle()
    local after = Game.ItemCount(h.id)
    if after and h.before and h.before > after then
      if Session.RemoveItem(s, h.id, h.before - after, Game.Now()) > 0 then
        App.Refresh()
      end
    end
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(DESTROY_SETTLE, settle)
  else
    settle()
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
  Game.OnDestroy(destroyed)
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
    ns.FarmTab.Register()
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

handlers.CURSOR_CHANGED = function()
  local s = current()
  local id = Game.CursorItem()
  if id and s and s.loot[id] then
    held = { id = id, before = Game.ItemCount(id) }
  elseif not id then
    -- Put down or placed: keep `held` a moment, since a destroy clears the
    -- cursor before our hook runs; a new pick-up replaces it anyway.
    return
  else
    held = nil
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
