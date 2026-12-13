-- FarmTab: the Farm tab in Emberkeep's main window, added through
-- EmberkeepAPI. Sections down the left:
--   This session  tiles (Total, Vendor, AH per hour), the session graph, the breakdown
--   Loot          everything looted this session, newest first
--   Sessions      saved sessions on every alt, newest first
--   Zone Board    a placeholder until that slice
local _, ns = ...
local FarmTab = {}
ns.FarmTab = FarmTab

local ICON = "Interface\\Icons\\INV_Misc_Coin_02"
local WINDOW_PAD = 10
local Money, Session, MonitorView = ns.Money, ns.Session, ns.MonitorView

local DIM, RED = "|cff8f98a5", "|cffff6b5e"
local KIND = {
  coin = "|cff58c98aVendor|r",
  vendor = "|cff58c98aVendor|r",
  ah = "|cff7aa9ffAH|r",
  destroyed = RED .. "Destroyed|r",
}

local function hex(c)
  return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
end

local function clock(at)
  return at and date("%H:%M", at) or ""
end

local function day(at)
  return at and date("%b %d", at) or ""
end

local function perHour(copper)
  return copper and (Money.Format(copper) .. "/hr") or (DIM .. "-|r")
end

-- This session ---------------------------------------------------------------

local view, win, tiles, graphFrame, notes = nil, nil, {}, nil, {}
local bars = {}

local function tile(i)
  local t = tiles[i]
  if t then
    return t
  end
  t = CreateFrame("Frame", nil, view, "BackdropTemplate")
  if t.SetBackdrop then
    t:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8X8",
      edgeFile = "Interface\\Buttons\\WHITE8X8",
      edgeSize = 1,
    })
    t:SetBackdropColor(0.07, 0.09, 0.14, 1)
    t:SetBackdropBorderColor(0.15, 0.2, 0.29, 1)
  end
  t.stripe = t:CreateTexture(nil, "ARTWORK")
  t.stripe:SetPoint("TOPLEFT", 1, -1)
  t.stripe:SetPoint("TOPRIGHT", -1, -1)
  t.stripe:SetHeight(3)
  t.label = t:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  t.label:SetPoint("TOPLEFT", 8, -8)
  t.value = t:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  t.value:SetPoint("TOPLEFT", t.label, "BOTTOMLEFT", 0, -4)
  t.sub = t:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  t.sub:SetPoint("TOPLEFT", t.value, "BOTTOMLEFT", 0, -3)
  tiles[i] = t
  return t
end

local function note(i)
  local n = notes[i]
  if not n then
    n = view:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    n:SetJustifyH("LEFT")
    notes[i] = n
  end
  return n
end

local function drawGraph(points)
  for _, b in ipairs(bars) do
    b.vendor:Hide()
    b.ah:Hide()
  end
  local gw, gh = graphFrame:GetWidth() or 0, graphFrame:GetHeight() or 0
  local n = #points
  if n == 0 or gw <= 0 or gh <= 2 then
    graphFrame.empty:Show()
    return
  end
  graphFrame.empty:Hide()
  local C = ns.Monitor.COLORS
  local slots = math.max(1, math.min(n, math.floor(gw / 4)))
  local top = 0
  for _, p in ipairs(points) do
    top = math.max(top, p.vendor + p.ah)
  end
  if top <= 0 then
    return
  end
  local slotW = gw / slots
  for i = 1, slots do
    local p = points[math.max(1, math.floor(i / slots * n + 0.5))]
    local b = bars[i]
    if not b then
      b = { vendor = graphFrame:CreateTexture(nil, "ARTWORK"), ah = graphFrame:CreateTexture(nil, "ARTWORK") }
      b.vendor:SetColorTexture(C.vendor[1], C.vendor[2], C.vendor[3], 0.85)
      b.ah:SetColorTexture(C.ah[1], C.ah[2], C.ah[3], 0.6)
      bars[i] = b
    end
    local vh, ah = p.vendor / top * (gh - 1), p.ah / top * (gh - 1)
    local x, bw = (i - 1) * slotW, math.max(1, slotW - 1)
    if vh >= 0.5 then
      b.vendor:ClearAllPoints()
      b.vendor:SetPoint("BOTTOMLEFT", graphFrame, "BOTTOMLEFT", x, 0)
      b.vendor:SetSize(bw, vh)
      b.vendor:Show()
    end
    if ah >= 0.5 then
      b.ah:ClearAllPoints()
      b.ah:SetPoint("BOTTOMLEFT", graphFrame, "BOTTOMLEFT", x, vh)
      b.ah:SetSize(bw, ah)
      b.ah:Show()
    end
  end
end

local function build(window)
  win = window
  view = CreateFrame("Frame", nil, win.frame)
  view.title = view:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  view.title:SetPoint("TOPLEFT", 2, -2)
  view.right = view:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  view.right:SetPoint("TOPRIGHT", -2, -4)
  graphFrame = CreateFrame("Frame", nil, view)
  local floor = graphFrame:CreateTexture(nil, "BACKGROUND")
  floor:SetColorTexture(0.035, 0.05, 0.08, 1)
  floor:SetAllPoints(graphFrame)
  graphFrame.caption = view:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  graphFrame.empty = graphFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  graphFrame.empty:SetPoint("CENTER")
  graphFrame.empty:SetText("The graph starts after a minute of farming.")
  if win.ForwardDrag then
    win:ForwardDrag(view)
  end
end

function FarmTab.Refresh()
  if not (view and view:IsShown()) then
    return
  end
  local s = ns.App.Current()
  local now = time()
  local v = MonitorView.Build(s, now, "")
  local C = ns.Monitor.COLORS
  if s then
    local who = (s.char or "?") .. (s.level and (", " .. s.level) or "")
    view.title:SetText((s.zone or "?") .. DIM .. "  ·  " .. who .. "|r")
  else
    view.title:SetText("No farm session yet: click the monitor, or /ekfarm start")
  end
  view.right:SetText(
    hex(v.statusTone == "good" and C.good or C.warn)
      .. v.status
      .. "|r"
      .. DIM
      .. "  ·  "
      .. v.clock
      .. " active|r"
  )
  local width = math.max(300, view:GetWidth() or 600)
  local gap = 10
  local tileW = (width - gap * 2) / 3
  local data = {
    { "Total per hour", v.rate .. (v.rate ~= "-" and "/hr" or ""), v.total .. " this session", C.gold },
    { "Vendor per hour", v.vendor .. (v.vendor ~= "-" and "/hr" or ""), "coin off bodies + greys", C.vendor },
    { "AH per hour", v.ah .. (v.ah ~= "-" and "/hr" or ""), "vendor price until TSM", C.ah },
  }
  for i, d in ipairs(data) do
    local t = tile(i)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", view, "TOPLEFT", (i - 1) * (tileW + gap), -24)
    t:SetSize(tileW, 62)
    t.stripe:SetColorTexture(d[4][1], d[4][2], d[4][3], 1)
    t.label:SetText(d[1])
    t.value:SetText(d[2])
    t.value:SetTextColor(d[4][1], d[4][2], d[4][3])
    t.sub:SetText(d[3])
    t:Show()
  end
  graphFrame.caption:ClearAllPoints()
  graphFrame.caption:SetPoint("TOPLEFT", view, "TOPLEFT", 2, -96)
  graphFrame.caption:SetText(
    "Gold per hour over the session: "
      .. hex(C.vendor)
      .. "Vendor|r below, "
      .. hex(C.ah)
      .. "AH|r on top"
      .. (v.trend ~= "" and ("   " .. v.trend) or "")
  )
  graphFrame:ClearAllPoints()
  graphFrame:SetPoint("TOPLEFT", view, "TOPLEFT", 0, -112)
  graphFrame:SetPoint("TOPRIGHT", view, "TOPRIGHT", 0, -112)
  graphFrame:SetHeight(140)
  drawGraph(v.bars)
  local lines = {}
  if s then
    local vendor, ah = Session.Split(s)
    lines[#lines + 1] = hex(C.vendor)
      .. "Vendor "
      .. Money.Format(vendor)
      .. "|r"
      .. DIM
      .. "   coin off bodies "
      .. Money.Format(s.coin)
      .. ", greys "
      .. Money.Format(s.greys or 0)
      .. "|r"
    lines[#lines + 1] = hex(C.ah)
      .. "AH "
      .. Money.Format(ah)
      .. "|r"
      .. DIM
      .. "   at vendor price until TSM prices come in|r"
    local best = Session.BestDrop(s)
    if best then
      lines[#lines + 1] = DIM
        .. "Best drop|r   "
        .. ns.Game.QualityHex(best.quality)
        .. (best.name or "?")
        .. "|r  "
        .. Money.Format(best.value)
    end
    if (s.destroyed or 0) > 0 then
      lines[#lines + 1] = DIM
        .. "Destroyed to make room|r   "
        .. RED
        .. "-"
        .. Money.Format(s.destroyed)
        .. "|r"
    end
  end
  for i = 1, math.max(#lines, #notes) do
    local n = note(i)
    if lines[i] then
      n:ClearAllPoints()
      n:SetPoint("TOPLEFT", view, "TOPLEFT", 2, -(262 + (i - 1) * 18))
      n:SetWidth(width - 4)
      n:SetText(lines[i])
      n:Show()
    else
      n:Hide()
    end
  end
end

local SessionView = {}

function SessionView.Show(window, left, top, bottom)
  if not view then
    build(window)
  end
  view:ClearAllPoints()
  view:SetPoint("TOPLEFT", win.frame, "TOPLEFT", left, -top)
  view:SetPoint("BOTTOMRIGHT", win.frame, "BOTTOMRIGHT", -WINDOW_PAD, bottom)
  view:Show()
  FarmTab.Refresh()
end

function SessionView.Hide()
  if view then
    view:Hide()
  end
end

function SessionView.Footer()
  return "Monitor: /ekfarm  ·  right-click it to pause, stop and save, or reset"
end

-- Registration -----------------------------------------------------------------

local LOOT = {
  key = "farm_loot",
  title = "Loot",
  area = "farm",
  footer = "Everything looted this session, newest first. Destroyed items come back off.",
  columns = {
    { "Time", 50 },
    { "Item", 200, grow = 2 },
    { "Qty", 40 },
    { "Value", 90 },
    { "Counts as", 80 },
  },
  build = function()
    local grid = {}
    for _, r in ipairs(ns.FarmRows.Loot(ns.App.Current(), clock)) do
      local name = r.id and (ns.Game.QualityHex(r.quality) .. r.name .. "|r") or "|cffffd25aCoin|r"
      local value = r.value < 0 and (RED .. "-" .. Money.Format(-r.value) .. "|r") or Money.Format(r.value)
      grid[#grid + 1] = {
        cells = { DIM .. r.time .. "|r", name, r.count and tostring(r.count) or "", value, KIND[r.kind] },
      }
    end
    if #grid == 0 then
      grid[1] = { cells = { "", DIM .. "Nothing looted this session yet|r" } }
    end
    return grid, #grid .. " lines"
  end,
}

local SESSIONS = {
  key = "farm_sessions",
  title = "Sessions",
  area = "farm",
  footer = "Saved with Stop and save, on every alt. Rates count active time only.",
  columns = {
    { "Date", 60 },
    { "Alt", 100, grow = 1 },
    { "Zone", 150, grow = 2 },
    { "Lvl", 34 },
    { "Time", 64 },
    { "Total/hr", 90 },
    { "Vendor/hr", 90 },
    { "AH/hr", 90 },
  },
  build = function()
    local grid = {}
    local rows = ns.FarmRows.Sessions(ns.App.DB() and ns.App.DB().sessions, day)
    for _, r in ipairs(rows) do
      grid[#grid + 1] = {
        cells = {
          DIM .. r.date .. "|r",
          r.char,
          r.zone,
          tostring(r.level or "?"),
          MonitorView.Clock(r.active),
          "|cffffd25a" .. perHour(r.rate) .. "|r",
          "|cff58c98a" .. perHour(r.vendorRate) .. "|r",
          "|cff7aa9ff" .. perHour(r.ahRate) .. "|r",
        },
      }
    end
    if #grid == 0 then
      grid[1] = { cells = { "", DIM .. "No saved sessions yet: Stop and save one from the monitor|r" } }
    end
    return grid, #rows .. " saved"
  end,
}

local ZONES = {
  key = "farm_zones",
  title = "Zone Board",
  area = "farm",
  footer = "Coming in a later slice.",
  columns = { { "", 600, grow = 1 } },
  build = function()
    return {
      { cells = { DIM .. "The Zone Board will rank your best gold per hour by zone and level range,|r" } },
      { cells = { DIM .. "built from the sessions you save.|r" } },
    },
      ""
  end,
}

-- Called once Emberkeep has loaded (it's a dependency, so it always has).
function FarmTab.Register()
  local api = EmberkeepAPI
  if not api then
    return false
  end
  api.AddArea({ key = "farm", title = "Farm", icon = ICON })
  api.AddView("FarmSessionView", SessionView)
  api.AddFocus({
    key = "farm_session",
    title = "This session",
    area = "farm",
    view = "FarmSessionView",
    columns = {},
    build = function()
      return {}, ""
    end,
  })
  api.AddFocus(LOOT)
  api.AddFocus(SESSIONS)
  api.AddFocus(ZONES)
  return true
end

local FOCUS_KEYS = { farm_session = true, farm_loot = true, farm_sessions = true, farm_zones = true }

-- Redraws the Farm tab if it's open (after loot, a pause, a stop...).
function FarmTab.Changed()
  local api = EmberkeepAPI
  if not (api and api.IsShowing) then
    return
  end
  for key in pairs(FOCUS_KEYS) do
    if api.IsShowing(key) then
      return api.Render()
    end
  end
end

-- Opens the Emberkeep window on the Farm tab.
function FarmTab.Open()
  if EmberkeepAPI and EmberkeepAPI.ShowFocus then
    EmberkeepAPI.ShowFocus("farm_session")
  end
end
