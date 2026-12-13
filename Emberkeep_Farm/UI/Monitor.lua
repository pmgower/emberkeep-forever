-- Monitor: the small always-on window. Its own colours (dark green glass,
-- Vendor in green, AH in blue), a solid background, and two numbers side by
-- side, as Paul picked (design B):
--
--   Total 25g 70s/hr                +14% last 15 min
--   | Vendor/hr          | AH/hr
--   | 7g 40s             | 18g 30s
--   [stacked bars: vendor under AH, one per sample]
--   29g 52s · 1h 09m                            Live
--
-- Left-click starts a session when none is running. Right-click opens the
-- menu (Start, Pause, Stop and save, Reset, Farm tab, Unlock, Hide). While
-- unlocked, a left drag moves it and the corner grip resizes it; the text
-- scales with it. Hover shows the breakdown and the latest loot.
local _, ns = ...
local Monitor = {}
ns.Monitor = Monitor

local C = {
  bg = { 0.055, 0.09, 0.078, 1 }, -- solid (Paul's rule: no see-through windows)
  edge = { 0.25, 0.56, 0.45 },
  edgeDim = { 0.2, 0.35, 0.3 },
  floor = { 0.035, 0.067, 0.055, 1 },
  label = { 0.56, 0.71, 0.65 },
  vendor = { 0.35, 0.79, 0.54 },
  ah = { 0.48, 0.66, 1 },
  gold = { 1, 0.82, 0.35 },
  good = { 0.35, 0.79, 0.54 },
  bad = { 1, 0.42, 0.37 },
  warn = { 1, 0.70, 0.36 },
  dim = { 0.56, 0.71, 0.65 },
}
Monitor.COLORS = C
local DEFAULT_SIZE = { 280, 128 }
local BOUNDS = { 200, 100, 640, 320 }
local PAD = 9

local frame, store, handlers
local totalLabel, trendText, vendorLabel, vendorText, ahLabel, ahText, footText, statusText
local vendorStripe, ahStripe, graph, grip
local bars = {}
local lastView

local function rgb(fs, c)
  fs:SetTextColor(c[1], c[2], c[3])
end

local function fontString(justify)
  local fs = frame:CreateFontString(nil, "OVERLAY")
  fs:SetFont(STANDARD_TEXT_FONT, 11, "")
  fs:SetJustifyH(justify or "LEFT")
  fs:SetWordWrap(false)
  return fs
end

local function hex(c)
  return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
end

local function savePoint()
  local p, _, rp, x, y = frame:GetPoint(1)
  store.point = { p, rp, x, y }
end

local function saveSize()
  store.size = { frame:GetWidth(), frame:GetHeight() }
end

local function sizes()
  local h = frame:GetHeight() or DEFAULT_SIZE[2]
  local big = math.max(13, math.min(28, math.floor(h * 0.16)))
  local small = math.max(10, math.min(15, math.floor(h * 0.095)))
  return big, small
end

-- Everything is placed from the window's size, so a bigger monitor is easier to read.
local function layout()
  local w = frame:GetWidth() or DEFAULT_SIZE[1]
  local big, small = sizes()
  for _, fs in ipairs({ totalLabel, trendText, vendorLabel, ahLabel, footText, statusText }) do
    fs:SetFont(STANDARD_TEXT_FONT, small, "")
  end
  vendorText:SetFont(STANDARD_TEXT_FONT, big, "")
  ahText:SetFont(STANDARD_TEXT_FONT, big, "")
  local half = (w - PAD * 2) / 2
  local colTop = -(PAD + small + 6)
  vendorStripe:ClearAllPoints()
  vendorStripe:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, colTop)
  vendorStripe:SetSize(3, small + big + 4)
  ahStripe:ClearAllPoints()
  ahStripe:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD + half, colTop)
  ahStripe:SetSize(3, small + big + 4)
  vendorLabel:ClearAllPoints()
  vendorLabel:SetPoint("TOPLEFT", vendorStripe, "TOPRIGHT", 6, 0)
  vendorText:ClearAllPoints()
  vendorText:SetPoint("TOPLEFT", vendorLabel, "BOTTOMLEFT", 0, -2)
  ahLabel:ClearAllPoints()
  ahLabel:SetPoint("TOPLEFT", ahStripe, "TOPRIGHT", 6, 0)
  ahText:ClearAllPoints()
  ahText:SetPoint("TOPLEFT", ahLabel, "BOTTOMLEFT", 0, -2)
  vendorText:SetWidth(half - 12)
  ahText:SetWidth(half - 12)
  trendText:SetWidth(math.max(40, w * 0.5))
  graph:ClearAllPoints()
  graph:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, colTop - (small + big + 10))
  graph:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PAD, small + PAD + 4)
  if lastView then
    Monitor.Render(lastView)
  end
end

local function bar(i)
  local b = bars[i]
  if not b then
    b = {
      vendor = graph:CreateTexture(nil, "ARTWORK"),
      ah = graph:CreateTexture(nil, "ARTWORK"),
    }
    b.vendor:SetColorTexture(C.vendor[1], C.vendor[2], C.vendor[3], 0.85)
    b.ah:SetColorTexture(C.ah[1], C.ah[2], C.ah[3], 0.6)
    bars[i] = b
  end
  return b
end

-- One bar per sample (or per few, on a long session): vendor at the bottom, AH on top.
local function drawBars(points)
  for _, b in ipairs(bars) do
    b.vendor:Hide()
    b.ah:Hide()
  end
  local gw, gh = graph:GetWidth() or 0, graph:GetHeight() or 0
  local n = #points
  if n == 0 or gw <= 0 or gh <= 2 then
    return
  end
  local slots = math.max(1, math.min(n, math.floor(gw / 3)))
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
    local b = bar(i)
    local x = (i - 1) * slotW
    local vh = p.vendor / top * (gh - 1)
    local ah = p.ah / top * (gh - 1)
    local bw = math.max(1, slotW - 1)
    if vh >= 0.5 then
      b.vendor:ClearAllPoints()
      b.vendor:SetPoint("BOTTOMLEFT", graph, "BOTTOMLEFT", x, 0)
      b.vendor:SetSize(bw, vh)
      b.vendor:Show()
    end
    if ah >= 0.5 then
      b.ah:ClearAllPoints()
      b.ah:SetPoint("BOTTOMLEFT", graph, "BOTTOMLEFT", x, vh)
      b.ah:SetSize(bw, ah)
      b.ah:Show()
    end
  end
end

local TONES = { gold = C.gold, dim = C.dim, good = C.good, bad = C.bad, warn = C.warn }

function Monitor.Render(v)
  lastView = v
  if not frame then
    return
  end
  local rateHex = hex(TONES[v.rateTone] or C.gold)
  totalLabel:SetText("Total " .. rateHex .. v.rate .. "/hr|r")
  trendText:SetText(v.trend or "")
  rgb(trendText, TONES[v.trendTone] or C.dim)
  vendorText:SetText(v.vendor)
  ahText:SetText(v.ah)
  footText:SetText(v.total .. " · " .. v.clock)
  statusText:SetText(v.status)
  rgb(statusText, TONES[v.statusTone] or C.dim)
  local live = v.statusTone == "good"
  local e = live and C.edge or C.edgeDim
  if frame.SetBackdropBorderColor then
    frame:SetBackdropBorderColor(e[1], e[2], e[3], 1)
  end
  drawBars(v.bars or {})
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
  frame:SetSize(math.max(BOUNDS[1], size[1]), math.max(BOUNDS[2], size[2]))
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
    frame:SetBackdropColor(C.bg[1], C.bg[2], C.bg[3], C.bg[4])
    frame:SetBackdropBorderColor(C.edge[1], C.edge[2], C.edge[3], 1)
  end

  totalLabel = fontString()
  totalLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -PAD)
  rgb(totalLabel, C.label)
  trendText = fontString("RIGHT")
  trendText:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD, -PAD)
  vendorStripe = frame:CreateTexture(nil, "ARTWORK")
  vendorStripe:SetColorTexture(C.vendor[1], C.vendor[2], C.vendor[3], 1)
  ahStripe = frame:CreateTexture(nil, "ARTWORK")
  ahStripe:SetColorTexture(C.ah[1], C.ah[2], C.ah[3], 1)
  vendorLabel = fontString()
  vendorLabel:SetText("Vendor/hr")
  rgb(vendorLabel, C.label)
  vendorText = fontString()
  rgb(vendorText, C.vendor)
  ahLabel = fontString()
  ahLabel:SetText("AH/hr")
  rgb(ahLabel, C.label)
  ahText = fontString()
  rgb(ahText, C.ah)
  footText = fontString()
  footText:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD, PAD - 2)
  rgb(footText, C.label)
  statusText = fontString("RIGHT")
  statusText:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PAD - 8, PAD - 2)

  graph = CreateFrame("Frame", nil, frame)
  local floor = graph:CreateTexture(nil, "BACKGROUND")
  floor:SetColorTexture(C.floor[1], C.floor[2], C.floor[3], C.floor[4])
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
