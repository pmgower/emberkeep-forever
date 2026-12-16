-- XpBar: Emberkeep's XP bar, in place of the game's while levelling. Shows
-- XP, the rested band, XP waiting in quests (ready to turn in, then in
-- progress), a mark every 10%, and chips above it for the sleeping bag bonus,
-- XP per hour and time to level. Hover for the breakdown; right-click to unlock and drag to move.
--
-- What it shows is worked out in Core/XpBar.lua from Adapters/Experience.lua.
-- The game's bar is hidden only while this one is on and below max level.
-- Turning ours off brings the game's back, though its layout can need a /reload.
local _, ns = ...
local XpBarUI = {}
ns.XpBarUI = XpBarUI

local WIDTH, HEIGHT, SLIM_HEIGHT, INSET = 720, 22, 10, 2
local TICK_SECONDS = 30
local QUEUE_DELAY = 0.2
local WHITE = "Interface\\Buttons\\WHITE8x8"

-- Colors (0-1 RGBA) the palettes don't change; XP and rested colors come
-- from XpBar.Palette in Core.
local COLORS = {
  done = { 0.91, 0.70, 0.32, 1 },
  travel = { 0.91, 0.70, 0.32, 0.70 },
  open = { 0.91, 0.70, 0.32, 0.40 },
  tick = { 0.05, 0.07, 0.11, 0.55 },
  well = { 0.05, 0.07, 0.11, 1 },
}
local CHIP_COLORS = {
  bag = { text = { 1.00, 0.70, 0.48 }, edge = { 0.94, 0.54, 0.24 } },
  turnin = { text = { 0.95, 0.80, 0.52 }, edge = { 0.91, 0.70, 0.32 } },
  default = { text = { 0.84, 0.89, 0.96 } }, -- edge: the scheme's
}

-- The game's own XP bar: the main tracking bar on modern clients, the old
-- experience bar on older ones.
local GAME_BARS = { "MainStatusTrackingBarContainer", "MainMenuExpBar" }

local bar, session, mover
local paintFrame -- below; the mover repaints the edge when it locks or unlocks
local chips = {}
local ticking = false
local hooked = {}
local gameBarHidden = false

local function settings()
  return ns.db and ns.db.settings
end

local function now()
  return ns.Game.Now()
end

local function inCombat()
  return ns.Game.InCombat()
end

local function on()
  local s = settings()
  return s and s.xpBar
end

-- The game's bar: hidden while ours is up. Alpha can change in combat; a
-- protected frame's Hide can't, so that waits for combat to end.
local function enforce(frame)
  if not gameBarHidden then
    return
  end
  frame:SetAlpha(0)
  if not inCombat() then
    frame:Hide()
  end
end

-- Also run on every redraw while hidden, so a Hide put off by combat happens.
local function setGameBar(hide)
  if gameBarHidden == hide and not hide then
    return
  end
  gameBarHidden = hide
  for _, name in ipairs(GAME_BARS) do
    local frame = _G[name]
    if frame then
      if hide then
        if not hooked[frame] then
          hooked[frame] = true
          hooksecurefunc(frame, "Show", enforce)
          if frame.SetShown then
            hooksecurefunc(frame, "SetShown", function(f, shown)
              if shown then
                enforce(f)
              end
            end)
          end
        end
        enforce(frame)
      else
        frame:SetAlpha(1)
        if not inCombat() then
          frame:Show()
        end
      end
    end
  end
end

local function texture(layer, sub, color)
  local t = bar.well:CreateTexture(nil, layer, nil, sub)
  t:SetTexture(WHITE)
  t:SetVertexColor(color[1], color[2], color[3], color[4])
  t:SetPoint("TOP")
  t:SetPoint("BOTTOM")
  return t
end

-- Places a layer from `from` to `to`, both shares of the bar.
local function span(t, from, to)
  local w = bar.well:GetWidth()
  if to - from <= 0 or w <= 0 then
    t:Hide()
    return
  end
  t:ClearAllPoints()
  t:SetPoint("TOP", bar.well, "TOP")
  t:SetPoint("BOTTOM", bar.well, "BOTTOM")
  t:SetPoint("LEFT", bar.well, "LEFT", from * w, 0)
  t:SetWidth(math.max(1, (to - from) * w))
  t:Show()
end

local function place()
  bar:ClearAllPoints()
  local s = settings()
  local scale = ns.XpBar.Scale(s and s.xpBarScale)
  bar:SetScale(scale)
  local p = s and s.xpBarPos
  if type(p) == "table" and p[1] then
    bar:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  else
    -- 130 pixels up from the bottom of the screen, whatever the scale.
    bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 130 / scale)
  end
end

-- Resizes the bar, keeping it where it is on screen.
function XpBarUI.SetScale(scale)
  local s = settings()
  if not s then
    return
  end
  local to = ns.XpBar.Scale(scale)
  s.xpBarPos = ns.XpBar.Rescale(s.xpBarPos, s.xpBarScale, to)
  s.xpBarScale = to
  if bar then
    place()
  end
  if ns.XpBarPage and ns.XpBarPage.Refresh then
    ns.XpBarPage.Refresh()
  end
end

local function showTooltip()
  local r = ns.Experience.Reading()
  if not ns.XpBar.Shows(r) then
    return
  end
  local perHour = session and ns.XpBar.PerHour(session, now())
  local tip = ns.XpBar.Tooltip(r, perHour, ns.Format)
  -- Lined up with the bar's left edge, above it.
  GameTooltip:SetOwner(bar, "ANCHOR_NONE")
  GameTooltip:ClearAllPoints()
  GameTooltip:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 4)
  GameTooltip:AddLine(tip.title)
  for _, line in ipairs(tip.lines) do
    GameTooltip:AddDoubleLine(line[1], line[2], 1, 1, 1, 1, 1, 1)
  end
  if tip.footer then
    GameTooltip:AddLine(tip.footer, 0.62, 0.71, 0.82, true)
  end
  GameTooltip:AddLine(mover:Hint())
  if mover:Unlocked() then
    GameTooltip:AddLine("Ctrl + mouse wheel to resize.", 0.3, 0.9, 0.3)
  end
  GameTooltip:Show()
  -- A bar near the top of the screen has no room above it: show it below.
  -- Measured from the bar, since the game keeps tooltips on screen by
  -- sliding them down over the bar, so the tooltip's own top never says.
  local function scale(f)
    local v = tonumber(f:GetEffectiveScale())
    return (v and v > 0) and v or 1
  end
  local barTop, height = tonumber(bar:GetTop()), tonumber(GameTooltip:GetHeight())
  local screen = tonumber(UIParent:GetTop())
  local needed = barTop and height and (barTop * scale(bar) + (height + 4) * scale(GameTooltip))
  if needed and screen and screen > 0 and needed > screen * scale(UIParent) then
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -4)
  end
end

local function create()
  bar = CreateFrame("Frame", "EmberkeepXpBar", UIParent, "BackdropTemplate")
  bar:SetSize(WIDTH, HEIGHT + INSET * 2)
  bar:SetFrameStrata("LOW")
  bar:EnableMouse(true)
  if bar.SetBackdrop then
    bar:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  end
  bar.well = CreateFrame("Frame", nil, bar)
  bar.well:SetPoint("TOPLEFT", INSET, -INSET)
  bar.well:SetPoint("BOTTOMRIGHT", -INSET, INSET)
  -- Layers are placed by width, so redraw once the bar has its size.
  bar.well:SetScript("OnSizeChanged", function()
    XpBarUI.Queue("size")
  end)
  bar.bg = texture("BACKGROUND", 0, COLORS.well)
  bar.bg:SetAllPoints(bar.well)
  bar.rested = texture("BORDER", 0, COLORS.well)
  bar.restedMark = texture("BORDER", 1, COLORS.well)
  bar.xp = texture("ARTWORK", 0, COLORS.well)
  bar.done = texture("ARTWORK", 1, COLORS.done)
  bar.travel = texture("ARTWORK", 1, COLORS.travel)
  bar.open = texture("ARTWORK", 2, COLORS.open)
  bar.ticks = {}
  for i = 1, 9 do
    local t = texture("ARTWORK", 3, COLORS.tick)
    t:SetWidth(1)
    bar.ticks[i] = t
  end
  local overlay = CreateFrame("Frame", nil, bar)
  overlay:SetAllPoints(bar.well)
  overlay:SetFrameLevel(bar.well:GetFrameLevel() + 2)
  bar.left = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  bar.left:SetPoint("LEFT", 8, 0)
  bar.middle = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  bar.middle:SetPoint("CENTER")
  bar.right = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  bar.right:SetPoint("RIGHT", -8, 0)
  bar.chipRow = CreateFrame("Frame", nil, bar)
  bar.chipRow:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 4)
  bar.chipRow:SetSize(WIDTH, 18)
  -- Right-click unlocks, drag moves, right-click locks: like the buff buttons.
  mover = ns.Mover.New(bar, {
    save = function(p, rp, x, y)
      settings().xpBarPos = { p, rp, x, y }
    end,
    resize = function(step)
      local s = settings()
      if s then
        XpBarUI.SetScale(ns.XpBar.StepScale(s.xpBarScale, step))
      end
    end,
    changed = function(unlocked)
      if bar.EnableMouseWheel and not unlocked then
        bar:EnableMouseWheel(false)
      end
      paintFrame()
      if GameTooltip:IsOwned(bar) then
        showTooltip()
      end
    end,
  })
  mover:Handle(bar)
  -- While unlocked, Ctrl and the mouse wheel resize it, like the buff
  -- buttons. The wheel is only caught then, so scrolling over the bar
  -- otherwise still zooms the camera.
  local function catchWheel()
    if bar.EnableMouseWheel then
      bar:EnableMouseWheel(mover:Unlocked() and IsControlKeyDown and IsControlKeyDown() and true or false)
    end
  end
  bar:RegisterEvent("MODIFIER_STATE_CHANGED")
  bar:SetScript("OnEvent", catchWheel)
  bar:SetScript("OnMouseWheel", function(_, delta)
    mover:Wheel(delta)
  end)
  bar:SetScript("OnEnter", showTooltip)
  bar:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  place()
  bar:Hide()
end

local function chip(i)
  local c = chips[i]
  if c then
    return c
  end
  c = CreateFrame("Frame", nil, bar.chipRow, "BackdropTemplate")
  c:SetHeight(18)
  if c.SetBackdrop then
    c:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  end
  c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  c.text:SetPoint("CENTER")
  chips[i] = c
  return c
end

local function drawChips(list)
  local x = 0
  local bg = ns.Window.Current().bg
  for i = #list, 1, -1 do
    local item = list[i]
    local c = chip(#list - i + 1)
    local colors = CHIP_COLORS[item.key] or CHIP_COLORS.default
    local edge = colors.edge or ns.Window.Current().edge
    c.text:SetText(item.text)
    c.text:SetTextColor(unpack(colors.text))
    if c.SetBackdropBorderColor then
      -- Chips float above the bar, so they get the scheme's solid window color, not a see-through one.
      c:SetBackdropColor(bg[1], bg[2], bg[3], 1)
      c:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
    end
    c:SetWidth(c.text:GetStringWidth() + 16)
    c:ClearAllPoints()
    c:SetPoint("BOTTOMRIGHT", bar.chipRow, "BOTTOMRIGHT", -x, 0)
    x = x + c:GetWidth() + 6
    c:Show()
  end
  for i = #list + 1, #chips do
    chips[i]:Hide()
  end
end

function paintFrame()
  local theme = ns.Window.Current()
  if bar.SetBackdropColor then
    bar:SetBackdropColor(theme.bg[1], theme.bg[2], theme.bg[3], theme.bg[4])
    local edge = mover and mover:EdgeColor() or theme.edge
    bar:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
  end
  -- The empty part of the bar and the 10% marks take the scheme's window color.
  local bg = theme.bg
  bar.bg:SetVertexColor(bg[1], bg[2], bg[3], 1)
  for _, t in ipairs(bar.ticks) do
    t:SetVertexColor(bg[1], bg[2], bg[3], COLORS.tick[4])
  end
end

-- Redraws the bar from a fresh reading.
-- Paints the XP and rested layers in the chosen palette. Only repaints when
-- the palette changes (Classic turns blue or purple with rested XP).
local painted
local function paintColors(palette)
  if painted == palette then
    return
  end
  painted = palette
  local top, bottom = palette.xpTop, palette.xpBottom
  if bar.xp.SetGradient and CreateColor then
    bar.xp:SetVertexColor(1, 1, 1, 1)
    bar.xp:SetGradient("VERTICAL", CreateColor(unpack(bottom)), CreateColor(unpack(top)))
  else
    bar.xp:SetVertexColor(unpack(top))
  end
  bar.rested:SetVertexColor(unpack(palette.rested))
  bar.restedMark:SetVertexColor(unpack(palette.restedMark))
  bar.right:SetTextColor(unpack(palette.restedText))
end

function XpBarUI.Refresh()
  if not bar then
    return
  end
  local s = settings()
  local r = ns.Experience.Reading()
  local wanted = on() and ns.XpBar.Shows(r)
  setGameBar(wanted and true or false)
  if not wanted then
    bar:Hide()
    return
  end
  session = session and ns.XpBar.Gain(session, r, now()) or ns.XpBar.NewSession(r, now())
  bar:SetHeight((s.xpBarSlim and SLIM_HEIGHT or HEIGHT) + INSET * 2)
  paintFrame()
  paintColors(ns.XpBar.Palette(s.xpBarClassic, r, s.theme))
  local seg = ns.XpBar.Segments(r)
  span(bar.xp, 0, seg.xp)
  if s.xpBarRested then
    span(bar.rested, seg.rested[1], seg.rested[2])
    local mark = seg.rested[2] > seg.xp and seg.rested[2] < 1
    span(bar.restedMark, seg.rested[2], mark and seg.rested[2] + 0.002 or 0)
  else
    bar.rested:Hide()
    bar.restedMark:Hide()
  end
  local doneTo = s.xpBarQuestsDone and seg.done[2] or seg.xp
  span(bar.done, seg.xp, doneTo)
  local travelTo = s.xpBarQuestsDone and seg.travel[2] or seg.xp
  span(bar.travel, doneTo, travelTo)
  if s.xpBarQuestsOpen then
    local width = seg.open[2] - seg.open[1]
    span(bar.open, travelTo, math.min(1, travelTo + width))
  else
    bar.open:Hide()
  end
  for i, t in ipairs(bar.ticks) do
    if s.xpBarTicks then
      span(t, i / 10, i / 10 + 0.0015)
    else
      t:Hide()
    end
  end
  local left, middle, right = ns.XpBar.Texts(r)
  local text = s.xpBarText and not s.xpBarSlim
  bar.left:SetText(text and left or "")
  bar.middle:SetText(text and middle or "")
  bar.right:SetText((text and s.xpBarRested) and right or "")
  local perHour = ns.XpBar.PerHour(session, now())
  drawChips(ns.XpBar.Chips(r, perHour, {
    bag = s.xpBarBag,
    rate = s.xpBarRate,
    timeToLevel = s.xpBarTimeToLevel,
  }, ns.Format))
  bar:Show()
end

-- Many events come at once (auras above all), so they make one redraw.
local queued = false
local function safeRefresh(why)
  queued = false
  local ok, err = pcall(XpBarUI.Refresh)
  if not ok then
    ns.App.NoteError(ns.Feedback.ShortError("XP bar " .. tostring(why) .. ": " .. tostring(err)))
  end
end

function XpBarUI.Queue(why)
  if queued then
    return
  end
  if C_Timer and C_Timer.After then
    queued = true
    C_Timer.After(QUEUE_DELAY, function()
      safeRefresh(why)
    end)
  else
    safeRefresh(why)
  end
end

-- The rate and time to level change with the clock, so they redraw now and then.
local function tick()
  if not (bar and on()) then
    ticking = false
    return
  end
  safeRefresh("tick")
  C_Timer.After(TICK_SECONDS, tick)
end

local function startTicking()
  if ticking or not (C_Timer and C_Timer.After) then
    return
  end
  ticking = true
  C_Timer.After(TICK_SECONDS, tick)
end

local EVENTS = {
  "PLAYER_ENTERING_WORLD",
  "PLAYER_XP_UPDATE",
  "PLAYER_LEVEL_UP",
  "UPDATE_EXHAUSTION",
  "PLAYER_UPDATE_RESTING",
  "QUEST_LOG_UPDATE",
  "PLAYER_REGEN_ENABLED",
}

function XpBarUI.Init()
  if bar then
    return
  end
  create()
  local events = CreateFrame("Frame")
  for _, e in ipairs(EVENTS) do
    events:RegisterEvent(e)
  end
  events:SetScript("OnEvent", function(_, event)
    XpBarUI.Queue(event)
  end)
  XpBarUI.Apply()
end

-- After an option changes.
function XpBarUI.Apply()
  XpBarUI.Refresh()
  if on() then
    startTicking()
  end
end

-- /emberkeep reset: back to its default spot.
function XpBarUI.Reset()
  if bar and settings() then
    settings().xpBarPos = nil
    settings().xpBarScale = 1.0
    place()
  end
end

-- For the specs.
function XpBarUI.Frame()
  return bar
end

function XpBarUI.Mover()
  return mover
end
