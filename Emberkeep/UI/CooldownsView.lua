-- CooldownsView: the Professions tab's Cooldowns section. Every alt's
-- profession cooldowns in three groups: ready now, counting down (soonest
-- first), and alts whose recipes were never read. Click a row for that alt's
-- recipes. What each row says comes from Core/Cooldowns; this draws it, and
-- the clock other windows put beside a skill.
local _, ns = ...
local CooldownsView = {}
ns.CooldownsView = CooldownsView

local ROW_H, HEAD_H, TITLE_H, GAP = 34, 22, 18, 8
local BAR_H, BAR_TEXT = 6, 104 -- the room a status keeps for "Ready for 12d 3h"
local GOLD, DIM, WHITE, GREEN = "|cffffd100", "|cff8f98a5", "|cffeaeaf2", "|cff8ccb9b"
local GREEN_RGB = { 0.55, 0.8, 0.61 }
CooldownsView.GREEN_RGB = GREEN_RGB
-- Title and share of the width.
local COLUMNS = {
  { "Character", 0.15 },
  { "Cooldown", 0.26 },
  { "Status", 0.27 },
  { "Ready at", 0.2 },
  { "Can make", 0.12 },
}
-- The countdowns on screen are redrawn this often while it's open.
local REDRAW = 20

-- A white clock, tinted green when something is ready and purple while it
-- counts down.
local CLOCK = "|TInterface\\AddOns\\Emberkeep\\Media\\clock:12:12:%d:0:64:64:0:64:0:64:%s|t"
local TINT = { ready = "140:203:155", counting = "170:150:218" }
local COLOR = { ready = GREEN, counting = "|cffaa96da" }

function CooldownsView.Clock(state, indent)
  return state and CLOCK:format(indent or 2, TINT[state]) or ""
end

-- "Ready" or "1d 7h", in its color.
function CooldownsView.Status(timer)
  local words = timer.state == "ready" and "Ready" or ns.Format.Duration(timer.left)
  return COLOR[timer.state] .. words .. "|r"
end

local function when(at, now)
  return ns.Cooldowns.When(at, now, ns.Game.Date)
end

-- A line per cooldown for a tooltip: "Transmute   1d 7h (Wed 2:30 AM)".
function CooldownsView.AddLines(tooltip, timers, now)
  for _, timer in ipairs(timers) do
    local words = CooldownsView.Status(timer)
    if timer.left then
      words = words .. DIM .. " (" .. when(timer.readyAt, now) .. ")|r"
    end
    tooltip:AddDoubleLine(timer.name, words, 1, 0.82, 0, 1, 1, 1)
  end
end

-- "4 +2 bank", or a dash when it can't be told.
function CooldownsView.MakeText(fromBags, withBank)
  if not fromBags then
    return DIM .. "-|r"
  end
  local text = (fromBags > 0 and GREEN or DIM) .. fromBags .. "|r"
  if withBank > fromBags then
    text = text .. DIM .. " +" .. (withBank - fromBags) .. " bank|r"
  end
  return text
end

local win, view, scroll, content, empty
local heads, titles, rows = {}, {}, {}

local function num(v, default)
  return ns.Window.Num(v, default)
end

local function colored(key)
  local c = ns.db.characters[key]
  local name = ns.Roster.DisplayName(c, ns.db.settings.hideSurnames)
  local rgb = c.classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.classFile]
  return rgb and rgb.colorStr and ("|c" .. rgb.colorStr .. name .. "|r") or name
end
CooldownsView.NameOf = colored

local function text(parent, font)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  return fs
end

local function rowTooltip(self)
  local timer = self.timer
  local c = timer and ns.db.characters[timer.character]
  if not c then
    return
  end
  local now = ns.Game.Now()
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:AddLine(colored(timer.character))
  if timer.skill then
    GameTooltip:AddLine("Recipes not read yet", 1, 1, 1)
    GameTooltip:AddLine("Log in on them and open " .. timer.profession .. " once", 0.56, 0.6, 0.65)
  else
    CooldownsView.AddLines(GameTooltip, { timer }, now)
    if timer.shared then
      GameTooltip:AddLine("Every transmute here shares one timer", 0.56, 0.6, 0.65)
    end
    for _, r in ipairs(timer.recipes) do
      local name = ns.Cooldowns.ShortName(r.name)
      GameTooltip:AddDoubleLine(name, CooldownsView.MakeText(r.fromBags, r.withBank), 1, 1, 1, 1, 1, 1)
    end
  end
  GameTooltip:AddLine("Click to open their recipes", 0.56, 0.6, 0.65)
  if MenuUtil and self.key ~= ns.Game.CurrentKey() then
    GameTooltip:AddLine("Right-click to remove", 0.56, 0.6, 0.65)
  end
  GameTooltip:Show()
end

local function row(i)
  local b = rows[i]
  if b then
    return b
  end
  b = CreateFrame("Button", nil, content)
  b:SetHeight(ROW_H)
  b.stripe = b:CreateTexture(nil, "BACKGROUND")
  b.stripe:SetAllPoints()
  b.stripe:SetColorTexture(1, 1, 1, 0.04)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  win:AddHighlight(hl)
  b.name, b.what, b.sub = text(b), text(b), text(b, "GameFontDisableSmall")
  b.status, b.at, b.make = text(b), text(b), text(b)
  b.track = b:CreateTexture(nil, "ARTWORK")
  b.track:SetColorTexture(1, 1, 1, 0.12)
  b.track:SetHeight(BAR_H)
  b.fill = b:CreateTexture(nil, "OVERLAY")
  b.fill:SetHeight(BAR_H)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
      ns.MainWindow.RowMenu(self)
    elseif self.timer then
      ns.RecipesWindow.Show(self.timer.character, self.timer.profession)
    end
  end)
  b:SetScript("OnEnter", rowTooltip)
  b:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  win:ForwardDrag(b)
  rows[i] = b
  return b
end

-- The line under a cooldown's name.
local function subText(timer)
  if timer.skill then
    return timer.profession .. " " .. ns.Professions.Text(timer.skill)
  elseif timer.madeName and timer.shared then
    return timer.profession .. ", last made " .. timer.madeName
  elseif timer.shared then
    return timer.profession .. ", one shared timer"
  end
  return timer.profession
end

local function at(region, parent, x, y, w)
  region:ClearAllPoints()
  region:SetPoint("LEFT", parent, "LEFT", x, y)
  if w then
    region:SetWidth(math.max(1, w))
  end
end

local function fillRow(b, timer, edges, now)
  -- key: whose row it is, for the right-click menu
  b.timer, b.key = timer, timer.character
  at(b.name, b, edges[1][1], 0, edges[1][2])
  b.name:SetText(colored(timer.character))
  at(b.what, b, edges[2][1], 7, edges[2][2])
  b.what:SetText(timer.name)
  at(b.sub, b, edges[2][1], -7, edges[2][2])
  b.sub:SetText(subText(timer))
  local x, w = edges[3][1], edges[3][2]
  local bar = not timer.skill
  b.track:SetShown(bar)
  b.fill:SetShown(bar and timer.fill > 0)
  if not bar then
    -- Nothing to its right but dashes, so it can run on over them.
    at(b.status, b, x, 0, edges[5][1] + edges[5][2] - x)
    b.status:SetText(DIM .. "Log in and open " .. timer.profession .. " once|r")
    b.at:SetText("")
    b.make:SetText("")
    return
  end
  local barW = math.max(30, w - BAR_TEXT)
  at(b.track, b, x, 0, barW)
  at(b.fill, b, x, 0, barW * timer.fill)
  local a = ns.Window.Current().accent or ns.Window.Current().edge
  local rgb = timer.state == "ready" and GREEN_RGB or a
  b.fill:SetColorTexture(rgb[1], rgb[2], rgb[3], 1)
  at(b.status, b, x + barW + 8, 0, w - barW - 8)
  local status = WHITE .. ns.Format.Duration(timer.left) .. "|r"
  if timer.state == "ready" then
    status = GREEN
      .. "Ready|r"
      .. (timer.since and (DIM .. " for " .. ns.Format.Duration(timer.since) .. "|r") or "")
  end
  b.status:SetText(status)
  at(b.at, b, edges[4][1], 0, edges[4][2])
  b.at:SetText(timer.readyAt and when(timer.readyAt, now) or (DIM .. "-|r"))
  at(b.make, b, edges[5][1], 0, edges[5][2])
  b.make:SetText(CooldownsView.MakeText(timer.fromBags, timer.withBank))
end

local function keysInOrder()
  local keys = {}
  for _, c in ipairs(ns.Roster.Characters(ns.db.characters)) do
    keys[#keys + 1] = c.key
  end
  return keys
end

-- Every alt's cooldowns, ready ones by level as in the Roster.
function CooldownsView.List(now)
  return ns.Cooldowns.List(ns.db.characters, keysInOrder(), now)
end

local function scrollTo(y)
  local max = math.max(0, num(content:GetHeight(), 0) - num(scroll:GetHeight(), 0))
  scroll:SetVerticalScroll(math.max(0, math.min(max, y)))
end

function CooldownsView.Refresh()
  if not (view and view:IsShown()) then
    return
  end
  local now = ns.Game.Now()
  local list = CooldownsView.List(now)
  local width = num(view:GetWidth(), 680)
  local edges, x = {}, 6
  for i, col in ipairs(COLUMNS) do
    local w = math.floor((width - 8) * col[2])
    edges[i] = { x, w - 8 }
    x = x + w
  end
  local groups = {
    { "Ready now", #list.ready, list.ready },
    { "Counting down", "soonest first", list.counting },
    { "Not read yet", "", list.unread },
  }
  local y, usedHeads, usedRows = 2, 0, 0
  for _, group in ipairs(groups) do
    if #group[3] > 0 then
      usedHeads = usedHeads + 1
      local head = heads[usedHeads] or text(content, "GameFontNormalSmall")
      heads[usedHeads] = head
      head:ClearAllPoints()
      head:SetPoint("TOPLEFT", content, "TOPLEFT", 6, -y - 4)
      head:SetText(GOLD .. group[1] .. "|r  " .. DIM .. group[2] .. "|r")
      head:Show()
      y = y + HEAD_H
      if usedHeads == 1 then
        for i, col in ipairs(COLUMNS) do
          titles[i] = titles[i] or text(content, "GameFontDisableSmall")
          titles[i]:ClearAllPoints()
          titles[i]:SetPoint("TOPLEFT", content, "TOPLEFT", edges[i][1], -y - 2)
          titles[i]:SetWidth(math.max(1, edges[i][2]))
          titles[i]:SetText(col[1])
        end
        y = y + TITLE_H
      end
      for i, timer in ipairs(group[3]) do
        usedRows = usedRows + 1
        local b = row(usedRows)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        b:SetWidth(width - 4)
        b.stripe:SetShown(i % 2 == 1)
        fillRow(b, timer, edges, now)
        b:Show()
        y = y + ROW_H
      end
      y = y + GAP
    end
  end
  -- Only the spare ones hide: hiding the row under the mouse would blink its tooltip.
  for i = usedHeads + 1, #heads do
    heads[i]:Hide()
  end
  for i = usedRows + 1, #rows do
    rows[i]:Hide()
    rows[i].timer, rows[i].key = nil, false
  end
  for _, fs in ipairs(titles) do
    fs:SetShown(usedHeads > 0)
  end
  empty:SetShown(usedHeads == 0)
  empty:SetWidth(math.max(1, width - 40))
  content:SetSize(width, math.max(10, y))
  scrollTo(num(scroll:GetVerticalScroll(), 0))
end

local function build(window)
  win = window
  view = CreateFrame("Frame", nil, win.frame)
  view:SetFrameLevel((win.frame:GetFrameLevel() or 1) + 5)
  scroll = CreateFrame("ScrollFrame", nil, view)
  scroll:SetAllPoints()
  content = CreateFrame("Frame", nil, scroll)
  content:SetSize(10, 10)
  scroll:SetScrollChild(content)
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(s, delta)
    scrollTo(num(s:GetVerticalScroll(), 0) - delta * ROW_H * 2)
  end)
  empty = text(view)
  empty:SetPoint("TOPLEFT", 6, -8)
  empty:SetWordWrap(true)
  empty:SetSpacing(4)
  empty:SetText(
    "No cooldowns yet\n"
      .. DIM
      .. "Alts show up here once they know a transmute or Mooncloth, or carry a Salt Shaker."
      .. " Open each profession once on each alt so Emberkeep can read their recipes.|r"
  )
  local waited = 0
  view:SetScript("OnUpdate", function(_, elapsed)
    waited = waited + (tonumber(elapsed) or 0)
    if waited >= REDRAW then
      waited = 0
      CooldownsView.Refresh()
    end
  end)
  win:ForwardDrag(view)
  CooldownsView.parts = { rows = rows, heads = heads, empty = empty, view = view } -- for tests
end

-- What MainWindow calls -------------------------------------------------------

function CooldownsView.Show(window, left, top, bottom)
  if not view then
    build(window)
  end
  view:ClearAllPoints()
  view:SetPoint("TOPLEFT", win.frame, "TOPLEFT", left, -top)
  view:SetPoint("BOTTOMRIGHT", win.frame, "BOTTOMRIGHT", -ns.Window.PAD, bottom)
  view:Show()
  CooldownsView.Refresh()
end

function CooldownsView.Hide()
  if view then
    view:Hide()
  end
end

function CooldownsView.Footer()
  return "Click a row to open that alt's recipes"
end

return CooldownsView
