-- Monitor: the small always-on window with gold per hour, a graph of the
-- session, the total and why it's paused. Frost Steel, solid background.
--
-- Left-click starts a session when none is running. Right-click opens the
-- menu (Start, Pause, Stop and save, Reset, Unlock, Hide). While unlocked, a
-- left drag moves it and the corner grip resizes it; the text scales with it.
-- Hover shows the breakdown and the latest loot.
local _, ns = ...
local Monitor = {}
ns.Monitor = Monitor

local BG = { 0.05, 0.07, 0.11, 1 } -- Frost Steel, solid (Paul's rule: no see-through windows)
local EDGE = { 0.50, 0.61, 0.76 }
local DIM_EDGE = { 0.35, 0.43, 0.55 }
local TONES = {
  gold = { 1, 0.82, 0.35 },
  dim = { 0.54, 0.61, 0.70 },
  good = { 0.49, 0.86, 0.44 },
  bad = { 1, 0.42, 0.37 },
  warn = { 1, 0.70, 0.36 },
  ink = { 0.87, 0.91, 0.96 },
}
local DEFAULT_SIZE = { 300, 112 }
local BOUNDS = { 180, 80, 640, 280 }
local MAX_LINES = 120

local frame, store, handlers
local rateText, unitText, trendText, splitText, totalText, statusText, graph, grip
local lines = {}
local lastView

local function color(fs, tone)
  local c = TONES[tone] or TONES.ink
  fs:SetTextColor(c[1], c[2], c[3])
end

local function fontString(size)
  local fs = frame:CreateFontString(nil, "OVERLAY")
  fs:SetFont(STANDARD_TEXT_FONT, size, "")
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  return fs
end

local function savePoint()
  local p, _, rp, x, y = frame:GetPoint(1)
  store.point = { p, rp, x, y }
end

local function saveSize()
  store.size = { frame:GetWidth(), frame:GetHeight() }
end

-- Text sizes follow the window's height, so a bigger monitor is easier to read.
local function layout()
  local w, h = frame:GetWidth() or DEFAULT_SIZE[1], frame:GetHeight() or DEFAULT_SIZE[2]
  local big = math.max(12, math.min(30, math.floor(h * 0.21)))
  local small = math.max(10, math.min(16, math.floor(h * 0.12)))
  rateText:SetFont(STANDARD_TEXT_FONT, big, "")
  unitText:SetFont(STANDARD_TEXT_FONT, small, "")
  trendText:SetFont(STANDARD_TEXT_FONT, small, "")
  splitText:SetFont(STANDARD_TEXT_FONT, small, "")
  totalText:SetFont(STANDARD_TEXT_FONT, small, "")
  statusText:SetFont(STANDARD_TEXT_FONT, small, "")
  graph:ClearAllPoints()
  graph:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -(big + small + 16))
  graph:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -8, small + 10)
  trendText:SetWidth(math.max(40, w * 0.5))
  if lastView then
    Monitor.Render(lastView)
  end
end

local function drawGraph(points)
  for _, l in ipairs(lines) do
    l:Hide()
  end
  local n = #points
  if n < 2 or not graph.CreateLine then
    return
  end
  local gw, gh = graph:GetWidth() or 0, graph:GetHeight() or 0
  if gw <= 0 or gh <= 0 then
    return
  end
  local step = math.max(1, math.ceil((n - 1) / MAX_LINES))
  local top = 0
  for _, r in ipairs(points) do
    top = math.max(top, r)
  end
  top = top > 0 and top * 1.1 or 1
  local function at(i)
    return (i - 1) / (n - 1) * gw, (points[i] / top) * gh
  end
  local k, i = 0, 1
  while i < n do
    local j = math.min(n, i + step)
    k = k + 1
    local l = lines[k]
    if not l then
      l = graph:CreateLine(nil, "ARTWORK")
      l:SetThickness(1.5)
      l:SetColorTexture(TONES.gold[1], TONES.gold[2], TONES.gold[3], 1)
      lines[k] = l
    end
    local x1, y1 = at(i)
    local x2, y2 = at(j)
    l:SetStartPoint("BOTTOMLEFT", graph, x1, y1)
    l:SetEndPoint("BOTTOMLEFT", graph, x2, y2)
    l:Show()
    i = j
  end
end

function Monitor.Render(v)
  lastView = v
  if not frame then
    return
  end
  rateText:SetText(v.rate)
  color(rateText, v.rateTone)
  unitText:SetText(v.rate == "No session" and "" or "an hour")
  trendText:SetText(v.trend or "")
  color(trendText, v.trendTone)
  splitText:SetText(v.split or "")
  totalText:SetText("|cffffd25a" .. v.total .. "|r  " .. v.clock)
  statusText:SetText(v.status)
  color(statusText, v.statusTone)
  local paused = v.statusTone ~= "good"
  local e = paused and DIM_EDGE or EDGE
  if frame.SetBackdropBorderColor then
    frame:SetBackdropBorderColor(e[1], e[2], e[3], 1)
  end
  drawGraph(v.points or {})
end

local function setUnlocked(on)
  store.unlocked = on and true or nil
  if on then
    grip:Show()
  else
    grip:Hide()
  end
end

local function openMenu()
  if not (MenuUtil and MenuUtil.CreateContextMenu) then
    return
  end
  MenuUtil.CreateContextMenu(frame, function(_, root)
    root:CreateTitle("Emberkeep Farm")
    for _, item in ipairs(handlers.menu()) do
      root:CreateButton(item.text, item.fn)
    end
    root:CreateButton(store.unlocked and "Lock" or "Unlock (move and resize)", function()
      setUnlocked(not store.unlocked)
    end)
    root:CreateButton("Hide (/ekfarm to show)", function()
      Monitor.SetShown(false)
    end)
  end)
end

-- h: { tooltip(GameTooltip), menu() -> { {text, fn} }, click() }
function Monitor.Create(db, h)
  store, handlers = db, h
  frame = CreateFrame("Frame", "EmberkeepFarmMonitor", UIParent, "BackdropTemplate")
  local size = store.size or DEFAULT_SIZE
  frame:SetSize(size[1], size[2])
  local p = store.point
  if p then
    frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  else
    frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 32, 250)
  end
  frame:SetFrameStrata("MEDIUM")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:SetResizable(true)
  if frame.SetResizeBounds then
    frame:SetResizeBounds(BOUNDS[1], BOUNDS[2], BOUNDS[3], BOUNDS[4])
  end
  if frame.SetBackdrop then
    frame:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8X8",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      edgeSize = 12,
      insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    frame:SetBackdropColor(BG[1], BG[2], BG[3], BG[4])
    frame:SetBackdropBorderColor(EDGE[1], EDGE[2], EDGE[3], 1)
  end

  rateText = fontString(20)
  rateText:SetPoint("TOPLEFT", frame, "TOPLEFT", 9, -7)
  unitText = fontString(11)
  unitText:SetPoint("BOTTOMLEFT", rateText, "BOTTOMRIGHT", 4, 1)
  color(unitText, "dim")
  trendText = fontString(11)
  trendText:SetJustifyH("RIGHT")
  trendText:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -9, -9)
  splitText = fontString(11)
  splitText:SetPoint("TOPLEFT", rateText, "BOTTOMLEFT", 0, -3)
  color(splitText, "dim")
  totalText = fontString(11)
  totalText:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 9, 7)
  color(totalText, "dim")
  statusText = fontString(11)
  statusText:SetJustifyH("RIGHT")
  statusText:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -9, 7)

  graph = CreateFrame("Frame", nil, frame)
  local floor = graph:CreateTexture(nil, "BACKGROUND")
  floor:SetColorTexture(0.04, 0.06, 0.09, 1)
  floor:SetAllPoints(graph)

  grip = CreateFrame("Button", nil, frame)
  grip:SetSize(14, 14)
  grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:SetScript("OnMouseDown", function()
    frame:StartSizing("BOTTOMRIGHT")
  end)
  grip:SetScript("OnMouseUp", function()
    frame:StopMovingOrSizing()
    saveSize()
    savePoint()
  end)

  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function()
    if store.unlocked then
      frame:StartMoving()
    end
  end)
  frame:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    savePoint()
  end)
  frame:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then
      openMenu()
    elseif button == "LeftButton" and not store.unlocked then
      handlers.click()
    end
  end)
  frame:SetScript("OnEnter", function()
    GameTooltip:SetOwner(frame, "ANCHOR_TOP")
    handlers.tooltip(GameTooltip)
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  frame:SetScript("OnSizeChanged", layout)

  setUnlocked(store.unlocked)
  layout()
  Monitor.SetShown(store.shown ~= false)
  return frame
end

function Monitor.SetShown(on)
  store.shown = on and true or false
  if not frame then
    return
  end
  if on then
    frame:Show()
  else
    frame:Hide()
  end
end

function Monitor.IsShown()
  return frame and frame:IsShown() or false
end

function Monitor.Unlock(on)
  setUnlocked(on)
end
