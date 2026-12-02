-- CharacterView: the Character tab. One alt up close: their gear on a
-- paper doll around their model (or the Emberkeep crest), their key numbers
-- under it, and their bags, bank or mail in a list beside it. MainWindow lists the
-- alts down the left and places this view in the window's body.
local _, ns = ...
local CharacterView = {}
ns.CharacterView = CharacterView

local SLOT, SLOT_GAP, EDGE = 36, 4, 6
local DOLL_W, GAP = 320, 10
local NAME_H = 38 -- the name and gear summary above the slots
local COLUMN_H = 7 * SLOT + 6 * SLOT_GAP
local CELL, CELL_GAP = 34, 2
local ROW_H, ICON, SEG_H = 34, 28, 22
local DIM, WARN, GOLD = "|cff8f98a5", "|cffe0a040", "|cffffd100"
local MEDIA = "Interface\\AddOns\\Emberkeep\\Media\\"
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local COIN = "Interface\\Icons\\INV_Misc_Coin_01"
local SUBS = {
  { key = "bags", title = "Bags" },
  { key = "bank", title = "Bank" },
  { key = "mail", title = "Mail" },
}
-- The game's own names for the slots, for their empty-slot pictures.
local SLOT_NAMES = {
  [1] = "HeadSlot",
  [2] = "NeckSlot",
  [3] = "ShoulderSlot",
  [5] = "ChestSlot",
  [6] = "WaistSlot",
  [7] = "LegsSlot",
  [8] = "FeetSlot",
  [9] = "WristSlot",
  [10] = "HandsSlot",
  [11] = "Finger0Slot",
  [12] = "Finger1Slot",
  [13] = "Trinket0Slot",
  [14] = "Trinket1Slot",
  [15] = "BackSlot",
  [16] = "MainHandSlot",
  [17] = "SecondaryHandSlot",
  [18] = "RangedSlot",
}

local win, view, doll, list, shownKey
-- The list's width, worked out from the window: a frame placed this frame
-- has no size of its own until the next one.
local listWidth = 300
local slots, cells, mailRows, segs = {}, {}, {}, {}
local moreLine

local function settings()
  return ns.db.settings
end

local function classColored(name, classFile)
  local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  return c and c.colorStr and ("|c" .. c.colorStr .. name .. "|r") or name
end

local function classRgb(classFile)
  local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if c and c.r then
    return c.r, c.g, c.b
  end
  local e = ns.Window.Current().edge
  return e[1], e[2], e[3]
end

local function moneyText(copper)
  local m = ns.Format.Money(copper)
  local parts = {}
  if m.gold ~= "" then
    parts[#parts + 1] = GOLD .. m.gold .. "|r"
  end
  if m.silver ~= "" then
    parts[#parts + 1] = "|cffc7c7cf" .. m.silver .. "|r"
  end
  if m.copper ~= "" then
    parts[#parts + 1] = "|cffeda55f" .. m.copper .. "|r"
  end
  return #parts > 0 and table.concat(parts, " ") or (DIM .. "0|r")
end

-- The list beside the doll: bags unless the bank or mail was picked last.
local function sub()
  local tab = settings().panelTab
  if tab == "bank" or tab == "mail" then
    return tab
  end
  return "bags"
end

local function emptyTexture(id)
  if not (GetInventorySlotInfo and SLOT_NAMES[id]) then
    return nil
  end
  local ok, _, texture = pcall(GetInventorySlotInfo, SLOT_NAMES[id])
  return ok and texture or nil
end

local function itemTooltip(self)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if self.link then
    GameTooltip:SetHyperlink(self.link)
  elseif self.label then
    GameTooltip:AddLine(self.label)
    GameTooltip:AddLine(self.empty or "Empty", 0.56, 0.6, 0.65)
  end
  GameTooltip:Show()
end

local function hideTooltip()
  GameTooltip:Hide()
end

local function linkOnClick(self)
  if self.link then
    ns.Items.ModifiedClick(self.link)
  end
end

-- A themed button with a centred label, for the Bags / Bank / Mail switch.
local function segButton(parent, title, onClick)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetHeight(SEG_H)
  b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.label:SetPoint("CENTER")
  b.label:SetText(title)
  if b.SetBackdrop then
    b:SetBackdrop({
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeSize = 1,
    })
  end
  b:SetScript("OnClick", onClick)
  return b
end

local function slotButton(id)
  local b = slots[id]
  if not b then
    b = CreateFrame("Button", nil, doll)
    b:SetSize(SLOT, SLOT)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetAllPoints()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.level = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.level:SetPoint("BOTTOMRIGHT", -2, 2)
    -- An amber corner on gear the alt has outgrown.
    b.flag = b:CreateTexture(nil, "OVERLAY")
    b.flag:SetSize(9, 9)
    b.flag:SetPoint("TOPLEFT", 0, 0)
    b.flag:SetColorTexture(0.88, 0.63, 0.25, 1)
    b:SetScript("OnEnter", itemTooltip)
    b:SetScript("OnLeave", hideTooltip)
    b:SetScript("OnClick", linkOnClick)
    win:ForwardDrag(b)
    slots[id] = b
  end
  return b
end

local function placeSlot(id, x, y)
  local b = slotButton(id)
  b:ClearAllPoints()
  b:SetPoint("TOPLEFT", doll, "TOPLEFT", x, y)
  b:Show()
end

-- Left-drag on a model turns it.
local function turn(self)
  local x = GetCursorPosition()
  self.facing = (self.facing or 0) + (x - (self.turnedAt or x)) * 0.02
  self.turnedAt = x
  pcall(self.SetFacing, self, self.facing)
end

-- A model frame filling the space between the slot columns, or nil if this
-- client can't make one.
local function modelFrame(kind)
  local ok, m = pcall(CreateFrame, kind, nil, doll.stage)
  if not (ok and m) then
    return nil
  end
  m:SetAllPoints(doll.stage)
  m:EnableMouse(true)
  m:SetScript("OnMouseDown", function(self, button)
    if button == "LeftButton" then
      self.turnedAt = GetCursorPosition()
      self:SetScript("OnUpdate", turn)
    end
  end)
  m:SetScript("OnMouseUp", function(self)
    self:SetScript("OnUpdate", nil)
  end)
  m:Hide()
  return m
end

local function build(window)
  win = window
  view = CreateFrame("Frame", "EmberkeepCharacterView", win.frame)
  view:SetFrameLevel((win.frame:GetFrameLevel() or 1) + 5)
  win:ForwardDrag(view)

  doll = CreateFrame("Frame", nil, view, "BackdropTemplate")
  doll:SetPoint("TOPLEFT")
  doll:SetPoint("BOTTOMLEFT")
  doll:SetWidth(DOLL_W)
  if doll.SetBackdrop then
    doll:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  end
  doll.tint = doll:CreateTexture(nil, "BACKGROUND")
  doll.tint:SetPoint("TOPLEFT", 1, -1)
  doll.tint:SetPoint("BOTTOMRIGHT", -1, 1)
  win:ForwardDrag(doll)
  doll.name = doll:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  doll.name:SetPoint("TOP", 0, -6)
  doll.name:SetWidth(DOLL_W - 12)
  doll.name:SetWordWrap(false)
  doll.summary = doll:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  doll.summary:SetPoint("TOP", doll.name, "BOTTOM", 0, -3)
  doll.summary:SetWidth(DOLL_W - 12)
  doll.summary:SetWordWrap(false)

  -- Between the two columns: the alt's model, or the crest when there's no
  -- model to show.
  local stageW = DOLL_W - 2 * (EDGE + SLOT + 6)
  doll.stage = CreateFrame("Frame", nil, doll)
  doll.stage:SetPoint("TOPLEFT", doll, "TOPLEFT", EDGE + SLOT + 6, -NAME_H)
  doll.stage:SetSize(stageW, COLUMN_H)
  doll.crest = CreateFrame("Frame", nil, doll.stage, "BackdropTemplate")
  doll.crest:SetSize(92, 92)
  doll.crest:SetPoint("CENTER", 0, 10)
  if doll.crest.SetBackdrop then
    doll.crest:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      edgeSize = 2,
    })
  end
  doll.crest.icon = doll.crest:CreateTexture(nil, "ARTWORK")
  doll.crest.icon:SetSize(72, 72)
  doll.crest.icon:SetPoint("CENTER")
  doll.crest.icon:SetTexture(MEDIA .. "emberkeep")
  doll.crest.race = doll.crest:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  doll.crest.race:SetPoint("TOP", doll.crest, "BOTTOM", 0, -8)
  doll.crest.race:SetWidth(stageW)
  doll.crest.race:SetSpacing(3)
  doll.live = modelFrame("PlayerModel")
  doll.dressed = modelFrame("DressUpModel")

  for i, id in ipairs(ns.Gear.LEFT) do
    placeSlot(id, EDGE, -NAME_H - (i - 1) * (SLOT + SLOT_GAP))
  end
  for i, id in ipairs(ns.Gear.RIGHT) do
    placeSlot(id, DOLL_W - EDGE - SLOT, -NAME_H - (i - 1) * (SLOT + SLOT_GAP))
  end
  local weaponsW = #ns.Gear.BOTTOM * SLOT + (#ns.Gear.BOTTOM - 1) * SLOT_GAP
  local weaponsY = -NAME_H - COLUMN_H - 8
  for i, id in ipairs(ns.Gear.BOTTOM) do
    placeSlot(id, (DOLL_W - weaponsW) / 2 + (i - 1) * (SLOT + SLOT_GAP), weaponsY)
  end
  doll.stats = doll:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  doll.stats:SetPoint("TOP", doll, "TOP", 0, weaponsY - SLOT - 8)
  doll.stats:SetWidth(DOLL_W - 12)
  doll.stats:SetSpacing(3)

  list = CreateFrame("Frame", nil, view)
  list:SetPoint("TOPLEFT", doll, "TOPRIGHT", GAP, 0)
  list:SetPoint("BOTTOMRIGHT")
  win:ForwardDrag(list)
  for i, s in ipairs(SUBS) do
    segs[i] = segButton(list, s.title, function()
      settings().panelTab = s.key
      CharacterView.Refresh()
    end)
    segs[i].key = s.key
  end
  list.summary = list:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  list.summary:SetPoint("TOPLEFT", 2, -(SEG_H + 8))
  list.summary:SetPoint("TOPRIGHT", -2, -(SEG_H + 8))
  list.summary:SetJustifyH("LEFT")
  list.summary:SetWordWrap(false)
  list.scroll = CreateFrame("ScrollFrame", nil, list)
  list.scroll:SetPoint("TOPLEFT", 0, -(SEG_H + 26))
  list.scroll:SetPoint("BOTTOMRIGHT")
  list.content = CreateFrame("Frame", nil, list.scroll)
  list.content:SetSize(200, 10)
  list.scroll:SetScrollChild(list.content)
  list.scroll:EnableMouseWheel(true)
  list.scroll:SetScript("OnMouseWheel", function(s, delta)
    local max = ns.Window.Num(s:GetVerticalScrollRange(), 0)
    local at = ns.Window.Num(s:GetVerticalScroll(), 0) - delta * 30
    s:SetVerticalScroll(math.max(0, math.min(max, at)))
  end)
  CharacterView.ApplyTheme()
end

-- The Bags / Bank / Mail buttons share the list's width.
local function placeSegs(width)
  local w = (width - 2 * 4) / #segs
  for i, b in ipairs(segs) do
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", list, "TOPLEFT", (i - 1) * (w + 4), 0)
    b:SetWidth(w)
  end
end

local function paintSegs()
  local e = ns.Window.Current().edge
  for _, b in ipairs(segs) do
    local on = b.key == sub()
    if b.SetBackdropColor then
      b:SetBackdropColor(e[1], e[2], e[3], on and 0.22 or 0.06)
      b:SetBackdropBorderColor(e[1], e[2], e[3], on and 1 or 0.4)
    end
    if on then
      b.label:SetTextColor(0.9, 0.94, 1)
    else
      b.label:SetTextColor(0.56, 0.6, 0.65)
    end
  end
end

local function paintSlot(id, row)
  local b = slotButton(id)
  b.link, b.label = row and row.link or false, row and row.label or false
  b.empty = row and row.usedByTwoHander and "Two-handed weapon" or "Empty"
  if row and row.link then
    b.icon:SetTexture(row.icon or QUESTION)
    b.icon:SetDesaturated(false)
    b.icon:SetAlpha(1)
    b.level:SetText(row.itemLevel or "")
    local r, g, bl = ns.Items.Rgb(row.quality)
    b.border:SetColorTexture(r or 0.4, g or 0.45, bl or 0.5, 1)
  else
    b.icon:SetTexture(emptyTexture(id))
    b.icon:SetDesaturated(true)
    b.icon:SetAlpha(0.5)
    b.level:SetText("")
    b.border:SetColorTexture(0.3, 0.35, 0.42, 0.6)
  end
  if row and row.outleveled then
    b.flag:Show()
  else
    b.flag:Hide()
  end
  -- The tooltip follows when the slot changes under the mouse.
  if GameTooltip:IsOwned(b) then
    itemTooltip(b)
  end
end

-- An item in the bags or bank grid: icon, quality border, stack count.
local function cell(i)
  local b = cells[i]
  if not b then
    b = CreateFrame("Button", nil, list.content)
    b.link = false
    b:SetSize(CELL, CELL)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetAllPoints()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    b:SetScript("OnEnter", function(self)
      if self.link then
        itemTooltip(self)
      end
    end)
    b:SetScript("OnLeave", hideTooltip)
    b:SetScript("OnClick", linkOnClick)
    win:ForwardDrag(b)
    cells[i] = b
  end
  return b
end

-- Items first, then the free slots. Returns how tall the grid is.
local function layoutGrid(gridView, width)
  local perRow = math.max(1, math.floor((width + CELL_GAP) / (CELL + CELL_GAP)))
  local total = #gridView.rows + gridView.free
  for i = 1, total do
    local b, row = cell(i), gridView.rows[i] or {}
    local changed = b.link ~= (row.link or false)
    b.link = row.link or false
    -- Items shift along as one is used up; the tooltip has to follow.
    if changed and GameTooltip:IsOwned(b) then
      if b.link then
        GameTooltip:SetHyperlink(b.link)
      else
        GameTooltip:Hide()
      end
    end
    b.icon:SetTexture(row.link and (row.icon or QUESTION) or nil)
    b.count:SetText((row.count or 1) > 1 and row.count or "")
    local r, g, bl = ns.Items.Rgb(row.quality)
    b.border:SetColorTexture(r or 0.3, g or 0.35, bl or 0.4, row.link and 1 or 0.25)
    b:ClearAllPoints()
    local column, line = (i - 1) % perRow, math.floor((i - 1) / perRow)
    b:SetPoint("TOPLEFT", list.content, "TOPLEFT", column * (CELL + CELL_GAP), -line * (CELL + CELL_GAP))
    b:Show()
  end
  for i = total + 1, #cells do
    cells[i]:Hide()
  end
  return math.max(1, math.ceil(total / perRow)) * (CELL + CELL_GAP)
end

-- A mail in the list: the first item's icon (or a coin), who it's from, what's
-- in it, and how long is left.
local function mailRow(i)
  local b = mailRows[i]
  if not b then
    b = CreateFrame("Button", nil, list.content)
    b:SetHeight(ROW_H)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetSize(ICON + 2, ICON + 2)
    b.border:SetPoint("LEFT", 0, 0)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(ICON, ICON)
    b.icon:SetPoint("CENTER", b.border, "CENTER")
    b.left = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.left:SetPoint("RIGHT", b, "RIGHT", -2, 0)
    b.left:SetJustifyH("RIGHT")
    b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.name:SetPoint("TOPLEFT", b.border, "TOPRIGHT", 6, -2)
    b.name:SetPoint("RIGHT", b.left, "LEFT", -6, 0)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b.detail = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    b.detail:SetPoint("BOTTOMLEFT", b.border, "BOTTOMRIGHT", 6, 2)
    b.detail:SetPoint("RIGHT", b.left, "LEFT", -6, 0)
    b.detail:SetJustifyH("LEFT")
    b.detail:SetWordWrap(false)
    b:SetScript("OnEnter", function(self)
      local m = self.mail
      if not m then
        return
      end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(m.subject or "Mail")
      GameTooltip:AddLine("From " .. tostring(m.sender or "?"), 0.79, 0.81, 0.84)
      for _, item in ipairs(m.items) do
        local name = ns.Gear.LinkName(item.link) or ns.Items.Info(item.link).name or "Item"
        local q = ns.Items.Info(item.link).quality
        local count = (item.count or 1) > 1 and (" x" .. item.count) or ""
        GameTooltip:AddLine(ns.Items.Colored(name, q) .. count)
      end
      if (m.money or 0) > 0 then
        local money = ns.Format.Money(m.money)
        GameTooltip:AddLine(money.gold .. " " .. money.silver .. " " .. money.copper, 1, 0.82, 0)
      end
      local after = m.returns == false and "then it's deleted" or "then it goes back"
      GameTooltip:AddLine(ns.Mail.Left(m.expiresIn, ns.Format) .. ", " .. after, 0.56, 0.6, 0.65)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", hideTooltip)
    win:ForwardDrag(b)
    mailRows[i] = b
  end
  return b
end

-- At most this many mail rows, so a full mailbox stays quick to draw.
local MAIL_ROWS = 30

-- The Mail list: mail to collect, soonest to expire first. Returns its height.
local function layoutMail(c, width)
  local now = ns.Game.Now()
  local mailView = ns.Mail.View(c, now)
  local rows = mailView and mailView.rows or {}
  if mailView then
    list.summary:SetText(ns.Mail.Summary(mailView))
  else
    list.summary:SetText(DIM .. "No mail saved yet. Open a mailbox once on them to save it.|r")
  end
  local showing = math.min(#rows, MAIL_ROWS)
  for i = 1, showing do
    local m = rows[i]
    local b = mailRow(i)
    b.mail = m
    local first = m.items[1]
    local info = first and ns.Items.Info(first.link) or {}
    b.icon:SetTexture(first and (info.icon or QUESTION) or COIN)
    local r, g, bl = ns.Items.Rgb(info.quality)
    b.border:SetColorTexture(r or 0.3, g or 0.35, bl or 0.4, 1)
    local sender = tostring(m.sender or "?")
    b.name:SetText(m.sent and (sender .. " |cff4fd04f(" .. m.subject:lower() .. ")|r") or sender)
    local parts = {}
    if #m.items > 0 then
      parts[#parts + 1] = #m.items == 1 and "1 item" or (#m.items .. " items")
    end
    if (m.money or 0) > 0 then
      local money = ns.Format.Money(m.money)
      local biggest = money.silver ~= "" and money.silver or money.copper
      parts[#parts + 1] = money.gold ~= "" and money.gold or biggest
    end
    b.detail:SetText(table.concat(parts, ", "))
    local urgency = ns.Mail.Urgency(m.expiresIn)
    local color = urgency == "warn" and "|cffff6060" or (urgency == "soon" and WARN or DIM)
    local left = ns.Mail.Left(m.expiresIn, ns.Format)
    if m.returns == false and urgency == "warn" then
      left = left .. ", deleted"
    end
    b.left:SetText(color .. left .. "|r")
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", list.content, "TOPLEFT", 0, -(i - 1) * ROW_H)
    b:SetWidth(width)
    b:Show()
  end
  local height = showing * ROW_H
  if #rows > showing then
    moreLine = moreLine or list.content:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    moreLine:ClearAllPoints()
    moreLine:SetPoint("TOPLEFT", list.content, "TOPLEFT", 0, -height - 2)
    moreLine:SetText("+" .. (#rows - showing) .. " more, expiring later")
    moreLine:Show()
    height = height + 18
  end
  return height
end

-- The doll's two lines of numbers under the weapons.
local function statsText(c, key, gearView)
  local now = ns.Game.Now()
  local first, second = {}, {}
  if c.rest and (c.level or 0) < ns.Game.MaxLevel() then
    local p = ns.Rest.Project(c.rest, now, c.wellRested)
    local pct = ns.Rest.PercentText(p)
    first[#first + 1] = DIM .. "Rested|r " .. (p.full and ("|cff4da6ff" .. pct .. " full|r") or pct)
  elseif (c.level or 0) >= ns.Game.MaxLevel() then
    first[#first + 1] = DIM .. "Max level|r"
  end
  local average = gearView and ns.Gear.AverageLevel(gearView)
  if average then
    first[#first + 1] = DIM .. "Item level|r " .. average
  end
  first[#first + 1] = moneyText(c.money)
  local left = ns.Legacy.Left(ns.db, c)
  if left and left > 0 then
    second[#second + 1] = DIM .. "Legacy|r " .. GOLD .. left .. " to spend|r"
  end
  local played = ns.Played.Total(c, now, key == ns.Game.CurrentKey())
  if played then
    second[#second + 1] = DIM .. "Played|r " .. ns.Format.Duration(played)
  end
  local place = ns.Format.Place(c)
  if place then
    second[#second + 1] = place
  end
  return table.concat(first, "    ") .. "\n" .. table.concat(second, "    ")
end

-- What the alt wears, as one string, so a model is only dressed again when
-- it changes.
local function gearSignature(gearView)
  local links = {}
  for _, slot in ipairs(ns.Gear.SLOTS) do
    local row = gearView and gearView.slots[slot.id]
    links[#links + 1] = row and row.link or ""
  end
  return table.concat(links, ";")
end

-- Gives the model the alt's race and sex, or errors saying why it can't.
-- Forever's dress-up model has no SetCustomRace, and a race's bare body
-- by display id comes out untextured and won't wear gear (tried in game),
-- so there the other alts keep the crest.
local function setBody(m, raceId, sex)
  -- An empty model has no body to change, so it starts from yours.
  if m.SetUnit then
    m:SetUnit("player")
  end
  m:SetCustomRace(raceId, sex - 2)
end

-- Puts the saved gear on the dressed model. It loads the race's body a
-- moment after SetCustomRace, so this runs again shortly after.
local function dress(m, gearView)
  m:Undress()
  for _, slot in ipairs(ns.Gear.SLOTS) do
    local row = gearView and gearView.slots[slot.id]
    if row and row.link then
      m:TryOn(row.link)
    end
  end
end

-- Shows the alt's model and returns true, or returns false for the crest:
-- models turned off, an alt not seen since race and sex were saved, or a
-- client that refuses. The character you're on is the real one; the rest
-- are their race and sex in their saved gear, with the default look.
-- Why the last model couldn't show, for the crest's hint and one chat line.
local modelError, modelOnlyLive, modelErrorSaid

local function paintModel(c, key, gearView)
  local live, dressed = doll.live, doll.dressed
  modelError, modelOnlyLive = nil, nil
  if not settings().characterModels then
    return false
  end
  local look = tostring(c.raceId) .. "|" .. tostring(c.sex)
  local signature = key .. "|" .. look .. "|" .. gearSignature(gearView)
  if key == ns.Game.CurrentKey() and live then
    if live.shown == signature or pcall(live.SetUnit, live, "player") then
      live.shown = signature
      if dressed then
        dressed:Hide()
      end
      live:Show()
      return true
    end
  end
  if not (c.raceId and c.sex) then
    return false
  end
  if not (dressed and dressed.SetCustomRace) then
    modelOnlyLive = true
    return false
  end
  if dressed.shown ~= signature then
    local ok, err = pcall(function()
      setBody(dressed, c.raceId, c.sex)
      dress(dressed, gearView)
    end)
    if not ok then
      dressed.shown = nil
      modelError = tostring(err)
      return false
    end
    dressed.shown = signature
    if C_Timer and C_Timer.After then
      C_Timer.After(0.3, function()
        if dressed.shown == signature then
          pcall(dress, dressed, gearView)
        end
      end)
    end
  end
  if live then
    live:Hide()
  end
  dressed:Show()
  return true
end

local function paintCrest(c, modelShown)
  if modelShown then
    return doll.crest:Hide()
  end
  local hint = ""
  if settings().characterModels and not (c.raceId and c.sex) then
    hint = DIM .. "Log in on them once\nto show their model|r"
  elseif settings().characterModels and modelOnlyLive then
    hint = DIM .. "Their model shows when\nyou're logged in on them|r"
  elseif settings().characterModels and modelError then
    hint = DIM .. "Can't show their model here|r"
  end
  doll.crest.race:SetText(hint)
  if hint ~= "" and modelError and modelError ~= modelErrorSaid then
    modelErrorSaid = modelError
    pcall(function()
      DEFAULT_CHAT_FRAME:AddMessage("|cff9fd0ffEmberkeep:|r can't show another alt's model: " .. modelError)
    end)
  end
  doll.crest:Show()
  for _, m in ipairs({ doll.live or false, doll.dressed or false }) do
    if m then
      m:Hide()
    end
  end
end

local function paintDoll(c)
  local r, g, b = classRgb(c.classFile)
  doll.tint:SetColorTexture(r, g, b, 0.07)
  if doll.crest.SetBackdropColor then
    doll.crest:SetBackdropColor(0.03, 0.04, 0.07, 0.9)
    doll.crest:SetBackdropBorderColor(r, g, b, 1)
  end
  local shown = ns.Roster.DisplayName(c, settings().hideSurnames)
  local who = string.format("  Level %s %s %s", tostring(c.level or "?"), c.race or "", c.class or "")
  doll.name:SetText(classColored(shown, c.classFile) .. DIM .. who .. "|r")
  local gearView = ns.Gear.View(c, ns.Items.Info)
  paintCrest(c, paintModel(c, shownKey, gearView))
  if gearView then
    doll.summary:SetText(ns.Gear.Summary(gearView))
  else
    doll.summary:SetText(DIM .. "No gear saved yet. Log in on them once to save it.|r")
  end
  -- Every slot is repainted in place, never hidden first: hiding the one
  -- under the mouse would blink its tooltip and drop a click.
  for _, slot in ipairs(ns.Gear.SLOTS) do
    paintSlot(slot.id, gearView and gearView.slots[slot.id] or { label = slot.label })
  end
  doll.stats:SetText(statsText(c, shownKey, gearView))
end

local function paintList(c)
  local width = listWidth
  placeSegs(width)
  paintSegs()
  for _, r in pairs(mailRows) do
    r:Hide()
  end
  if moreLine then
    moreLine:Hide()
  end
  local tab = sub()
  local height
  if tab == "mail" then
    for _, b in pairs(cells) do
      b:Hide()
    end
    height = layoutMail(c, width - 4)
  else
    local gridView = ns.Bags.View(c, ns.Items.Info, tab)
    if gridView then
      list.summary:SetText(ns.Bags.Summary(gridView))
      height = layoutGrid(gridView, width - 4)
    else
      for _, b in pairs(cells) do
        b:Hide()
      end
      local hint = tab == "bank" and "Open the bank once on them to save it."
        or "Log in on them once to save it."
      list.summary:SetText(DIM .. "No " .. tab .. " saved yet. " .. hint .. "|r")
      height = 1
    end
  end
  list.content:SetSize(width, math.max(1, height))
end

-- The status line on this tab: when each part was last saved.
function CharacterView.Footer()
  local c = shownKey and ns.db.characters[shownKey]
  if not c then
    return ""
  end
  local now = ns.Game.Now()
  local mailView = ns.Mail.View(c, now)
  local function ago(saved)
    return saved and ns.Format.Ago(saved.at, now) or "never"
  end
  return string.format(
    "Saved: gear %s, bags %s, bank %s, mail %s",
    ago(c.gear),
    ago(c.bags),
    ago(c.bank),
    mailView and ns.Format.Ago(mailView.at, now) or "never"
  )
end

function CharacterView.Refresh()
  if not (view and view:IsShown() and shownKey) then
    return
  end
  local c = ns.db.characters[shownKey]
  if not c then
    -- Removed while shown: back to the character you're on.
    shownKey = ns.Game.CurrentKey()
    c = ns.db.characters[shownKey]
    if not c then
      return
    end
  end
  paintDoll(c)
  paintList(c)
end

-- Picks the alt to show (and the list beside the doll, if given); the
-- window draws it on its next render.
function CharacterView.Select(key, tab)
  for _, s in ipairs(SUBS) do
    if s.key == tab then
      settings().panelTab = tab
    end
  end
  shownKey = key
end

-- Draws the view in the window's body, from `left` px in.
function CharacterView.Show(window, left, top, bottom)
  if not view then
    build(window)
  end
  if not (shownKey and ns.db.characters[shownKey]) then
    shownKey = ns.Game.CurrentKey()
  end
  local frameW = ns.Window.Num(win.frame:GetWidth(), 0)
  listWidth = math.max(120, frameW - left - ns.Window.PAD - DOLL_W - GAP)
  view:ClearAllPoints()
  view:SetPoint("TOPLEFT", win.frame, "TOPLEFT", left, -top)
  view:SetPoint("BOTTOMRIGHT", win.frame, "BOTTOMRIGHT", -ns.Window.PAD, bottom)
  view:Show()
  CharacterView.Refresh()
end

function CharacterView.Hide()
  if view then
    view:Hide()
  end
end

-- The alt picked, shown or not.
function CharacterView.Shown()
  return shownKey
end

function CharacterView.IsShown()
  return view ~= nil and view:IsShown() and ns.MainWindow.IsShown()
end

-- Which alt is on screen, or nil when the tab isn't.
function CharacterView.Key()
  return CharacterView.IsShown() and shownKey or nil
end

-- Moves to the next or previous alt in the list down the left.
function CharacterView.Step(step)
  local key = ns.Gear.Step(ns.MainWindow.AltKeys(), shownKey, step)
  if key and key ~= shownKey then
    shownKey = key
    ns.MainWindow.Render()
  end
end

-- Redraws if the tab is on screen showing this character.
function CharacterView.RefreshIfShowing(key)
  if shownKey == key and CharacterView.IsShown() then
    ns.MainWindow.Render()
  end
end

function CharacterView.ApplyTheme()
  if not view then
    return
  end
  local e = ns.Window.Current().edge
  if doll.SetBackdropBorderColor then
    doll:SetBackdropBorderColor(e[1], e[2], e[3], 0.35)
  end
  paintSegs()
end

-- Item names and levels load a moment after they're asked for. A view full
-- of items answers one by one, so redraw once for the lot.
local pending = false
local loader = CreateFrame("Frame")
loader:RegisterEvent("GET_ITEM_INFO_RECEIVED")
loader:SetScript("OnEvent", function(_, _, _, success)
  -- A failed load isn't news; redrawing for it would ask again forever.
  if not success or pending or not CharacterView.IsShown() then
    return
  end
  if not (C_Timer and C_Timer.After) then
    return CharacterView.Refresh()
  end
  pending = true
  C_Timer.After(0.2, function()
    pending = false
    if CharacterView.IsShown() then
      CharacterView.Refresh()
    end
  end)
end)
