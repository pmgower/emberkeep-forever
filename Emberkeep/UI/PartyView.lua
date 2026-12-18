-- PartyView: the Party tab's body. For the alt picked in the list down the
-- left: a Duo card and a Trio card with you and your partners side by side
-- (level bar towards the goal, level, last online), a line on whether the
-- group is still together, and the goal and gap settings. Clicking an empty
-- slot or Change swaps the cards for the chooser: friends, guildmates and
-- party members to pick from.
local _, ns = ...
local PartyView = {}
ns.PartyView = PartyView

local ROW_H, CARD_HEAD, CARD_PAD, GAP = 22, 22, 8, 10
local NAME_W, CLASS_W, LEVEL_W, SEEN_W, ACT_W = 150, 70, 30, 80, 110
local CHOICE_H, TABLE_HEAD = 20, 18
local DIM, WARN, OK = "|cff8f98a5", "|cffe0a040", "|cff7fc77f"
local WARN_RGB, BAR_RGB = { 0.88, 0.63, 0.25 }, { 0.44, 0.66, 0.91 }
local SOURCES = {
  { key = "all", label = "All" },
  { key = "friend", label = "Friends" },
  { key = "guild", label = "Guild" },
  { key = "party", label = "Party" },
}
local GROUPS = { { key = "duo", label = "Duo" }, { key = "trio", label = "Trio" } }

local win, view, overview, chooser
local cards, choiceRows = {}, {}
local shownKey
-- The slot the chooser is filling, or nil while the cards show.
local target
local filter = { text = "", source = "all", showOffline = true }
local picked -- the chooser's selected row's name
-- The chooser's sorted column ({ key, reverse }), or nil for nearest level.
local sortBy

local function store()
  return ns.db.partners
end

local function classFileOf(e)
  if e.classFile then
    return e.classFile
  end
  for _, names in ipairs({ LOCALIZED_CLASS_NAMES_MALE or {}, LOCALIZED_CLASS_NAMES_FEMALE or {} }) do
    for file, name in pairs(names) do
      if name == e.class then
        return file
      end
    end
  end
end

local function colored(text, classFile)
  local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if c and c.colorStr then
    return "|c" .. c.colorStr .. text .. "|r"
  end
  return text
end

local function seenText(e, now)
  if e.online then
    return "online"
  end
  return e.lastOnline and ns.Format.Ago(e.lastOnline, now) or "not seen yet"
end

local function edge()
  return ns.Window.Current().edge
end

-- A bordered box in the theme's edge colour.
local function box(parent)
  local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  if f.SetBackdrop then
    f:SetBackdrop({
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeSize = 1,
    })
  end
  return f
end

local function paintBox(f, strong)
  if f.SetBackdropColor then
    local e = edge()
    f:SetBackdropColor(e[1], e[2], e[3], strong and 0.12 or 0.04)
    f:SetBackdropBorderColor(e[1], e[2], e[3], strong and 0.9 or 0.35)
  end
end

-- A small text button: "Change", "+ Choose duo partner".
local function textButton(parent, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(18)
  b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.label:SetPoint("LEFT", 2, 0)
  b.label:SetPoint("RIGHT", -2, 0)
  b.label:SetJustifyH("LEFT")
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.08)
  b:SetScript("OnClick", onClick)
  return b
end

-- Widen a button to fit its text (never narrower than minWidth), so a long
-- character name is never cut off or spills over the edge.
local function fitText(b, minWidth)
  local text = b:GetText() or ""
  local measured = ns.Window.Num(b.GetTextWidth and b:GetTextWidth(), #text * 7)
  b:SetWidth(math.max(minWidth, math.ceil(measured) + 24))
end

local function themedButton(parent, text, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(math.max(70, #text * 7 + 16), 20)
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  return b
end

-- Cards --------------------------------------------------------------------

local function newRow(card)
  local r = CreateFrame("Frame", nil, card)
  r:SetHeight(ROW_H)
  r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  r.name:SetPoint("LEFT", 0, 0)
  r.name:SetWidth(NAME_W)
  r.name:SetJustifyH("LEFT")
  r.name:SetWordWrap(false)
  r.class = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  r.class:SetPoint("LEFT", NAME_W + 6, 0)
  r.class:SetWidth(CLASS_W)
  r.class:SetJustifyH("LEFT")
  r.barBg = r:CreateTexture(nil, "BACKGROUND")
  r.barBg:SetHeight(8)
  r.barBg:SetColorTexture(1, 1, 1, 0.08)
  r.bar = r:CreateTexture(nil, "ARTWORK")
  r.bar:SetHeight(8)
  r.level = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  r.level:SetWidth(LEVEL_W)
  r.level:SetJustifyH("RIGHT")
  r.seen = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  r.seen:SetWidth(SEEN_W)
  r.seen:SetJustifyH("LEFT")
  r.change = textButton(r, function(self)
    PartyView.Choose(self.group, self.index)
  end)
  r.change:SetWidth(52)
  r.change.label:SetText("|cff9fd0ffChange|r")
  r.remove = textButton(r, function(self)
    ns.Partners.Set(store(), shownKey, self.group, self.index, nil)
    ns.MainWindow.Render()
  end)
  r.remove:SetWidth(56)
  r.remove.label:SetText(DIM .. "Remove|r")
  r.empty = textButton(r, function(self)
    PartyView.Choose(self.group, self.index)
  end)
  r.empty:SetPoint("LEFT", 0, 0)
  r.empty:SetWidth(220)
  win:ForwardDrag(r)
  return r
end

local function card(i)
  local c = cards[i]
  if c then
    return c
  end
  c = box(overview)
  c.title = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  c.title:SetPoint("TOPLEFT", CARD_PAD + 2, -6)
  c.status = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  c.status:SetPoint("TOPRIGHT", -CARD_PAD - 2, -8)
  c.status:SetJustifyH("RIGHT")
  c.rows = {}
  for r = 1, 3 do
    c.rows[r] = newRow(c)
  end
  win:ForwardDrag(c)
  cards[i] = c
  return c
end

-- One row: you or a partner, or an empty slot.
local function fillRow(r, width, entry, goal, now)
  local barX = NAME_W + 6 + CLASS_W + 6
  local barW = math.max(40, width - barX - LEVEL_W - SEEN_W - ACT_W - 24)
  r.barBg:ClearAllPoints()
  r.barBg:SetPoint("LEFT", barX, 0)
  r.barBg:SetWidth(barW)
  r.level:ClearAllPoints()
  r.level:SetPoint("LEFT", barX + barW + 6, 0)
  r.seen:ClearAllPoints()
  r.seen:SetPoint("LEFT", barX + barW + LEVEL_W + 14, 0)
  r.change:ClearAllPoints()
  r.change:SetPoint("LEFT", barX + barW + LEVEL_W + SEEN_W + 18, 0)
  r.remove:ClearAllPoints()
  r.remove:SetPoint("LEFT", r.change, "RIGHT", 2, 0)
  local parts = { r.name, r.class, r.barBg, r.bar, r.level, r.seen }
  if entry.empty then
    for _, p in ipairs(parts) do
      p:Hide()
    end
    r.change:Hide()
    r.remove:Hide()
    r.empty.group, r.empty.index = entry.group, entry.index
    r.empty.label:SetText("|cff9fd0ff+ Choose " .. entry.group .. " partner|r")
    r.empty:Show()
    return
  end
  r.empty:Hide()
  for _, p in ipairs(parts) do
    p:Show()
  end
  local name = colored(entry.name, classFileOf(entry))
  if entry.you then
    name = DIM .. "You · |r" .. name
  elseif entry.owner then
    name = name .. DIM .. " · " .. entry.owner .. "|r"
  end
  r.name:SetText(name)
  r.class:SetText(entry.class or "")
  r.level:SetText(entry.level and tostring(entry.level) or DIM .. "?|r")
  r.seen:SetText(entry.you and "you" or seenText(entry, now))
  local top = goal or ns.Game.MaxLevel()
  local done = math.min(1, math.max(0, ((entry.level or 0) + (entry.partial or 0)) / top))
  local ahead = goal and entry.level and entry.level >= goal
  local rgb = ahead and WARN_RGB or BAR_RGB
  r.bar:ClearAllPoints()
  r.bar:SetPoint("LEFT", r.barBg, "LEFT", 0, 0)
  r.bar:SetWidth(math.max(1, barW * done))
  r.bar:SetColorTexture(rgb[1], rgb[2], rgb[3], done > 0 and 1 or 0)
  r.change.group, r.change.index = entry.group, entry.index
  r.remove.group, r.remove.index = entry.group, entry.index
  r.change:SetShown(not entry.you)
  r.remove:SetShown(not entry.you)
end

-- You, as a card row.
local function you(c)
  local partial = 0
  if c.rest and (c.rest.xpMax or 0) > 0 then
    partial = (c.rest.xp or 0) / c.rest.xpMax
  end
  return {
    you = true,
    name = ns.Roster.DisplayName(c, ns.db.settings.hideSurnames),
    class = c.class,
    classFile = c.classFile,
    level = c.level,
    partial = partial,
  }
end

local function drawCards(width, now)
  local c = ns.db.characters[shownKey]
  local known = ns.Partners.Known(ns.db)
  local picks = ns.Partners.For(store(), shownKey)
  local goal, gap = ns.Partners.Goal(store()), ns.Partners.Gap(store())
  local me = you(c)
  local y = 0
  local newest
  for i, g in ipairs(GROUPS) do
    local box_ = card(i)
    box_:ClearAllPoints()
    box_:SetPoint("TOPLEFT", overview, "TOPLEFT", 0, -y)
    box_:SetWidth(width)
    paintBox(box_)
    box_.title:SetText(g.label)
    local members, entries = { me }, { me }
    for index = 1, ns.Partners.SLOTS[g.key] do
      local name = picks[g.key][index]
      if name then
        local e = ns.Partners.Info(known, name)
        local entry = {}
        for k, v in pairs(e) do
          entry[k] = v
        end
        entry.name = entry.name or name
        entry.group, entry.index = g.key, index
        entries[#entries + 1] = entry
        members[#members + 1] = entry
        if e.levelAt and (not newest or e.levelAt > newest) then
          newest = e.levelAt
        end
      else
        entries[#entries + 1] = { empty = true, group = g.key, index = index }
      end
    end
    local spread = ns.Partners.Spread(members, gap)
    if #members == 1 then
      box_.status:SetText(DIM .. "No " .. g.key .. " partner yet|r")
    elseif spread.state == "apart" then
      box_.status:SetText(WARN .. spread.text .. "|r")
    elseif spread.state == "together" then
      box_.status:SetText(OK .. spread.text .. "|r")
    else
      box_.status:SetText(DIM .. spread.text .. "|r")
    end
    local rowW = width - 2 * CARD_PAD
    for r, row in ipairs(box_.rows) do
      local entry = entries[r]
      if entry then
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", box_, "TOPLEFT", CARD_PAD, -(CARD_HEAD + 4 + (r - 1) * ROW_H))
        row:SetWidth(rowW)
        fillRow(row, rowW, entry, goal, now)
        row:Show()
      else
        row:Hide()
      end
    end
    local h = CARD_HEAD + 8 + #entries * ROW_H
    box_:SetHeight(h)
    box_:Show()
    y = y + h + GAP
  end
  return y, newest, me, known, picks, goal
end

-- The goal strip: goal level, gap, and how many levels each still needs.
local function drawGoal(y, width, me, known, picks, goal)
  local g = overview.goal
  g:ClearAllPoints()
  g:SetPoint("TOPLEFT", overview, "TOPLEFT", 0, -y)
  g:SetWidth(width)
  g:SetHeight(34)
  paintBox(g)
  if not g.goalBox:HasFocus() then
    g.goalBox:SetText(goal and tostring(goal) or "")
  end
  if not g.gapBox:HasFocus() then
    g.gapBox:SetText(tostring(ns.Partners.Gap(store())))
  end
  local seen, parts = {}, {}
  local function add(name, level)
    local left = ns.Partners.ToGo(level, goal)
    if left and not seen[name] then
      seen[name] = true
      parts[#parts + 1] = name .. " " .. (left == 0 and "there" or left)
    end
  end
  add("You", me.level)
  for _, group in pairs(picks) do
    for _, name in pairs(group) do
      local e = ns.Partners.Info(known, name)
      add(e.name or name, e.level)
    end
  end
  g.togo:SetText(
    goal and (DIM .. "To go: |r" .. table.concat(parts, " · "))
      or DIM .. "Set a goal level to see who has how far to go|r"
  )
  g:Show()
  return y + 34 + GAP
end

local function saveNumber(field)
  return function(self)
    local n = tonumber(self:GetText() or "")
    store()[field] = n
    self:ClearFocus()
    ns.MainWindow.Render()
  end
end

local function numberBox(parent, field, w)
  local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  e:SetSize(w, 18)
  e:SetAutoFocus(false)
  e:SetNumeric(true)
  e:SetMaxLetters(2)
  e:SetScript("OnEnterPressed", saveNumber(field))
  e:SetScript("OnEditFocusLost", function(self)
    local n = tonumber(self:GetText() or "")
    if n ~= tonumber(store()[field]) then
      store()[field] = n
      ns.MainWindow.Render()
    end
  end)
  return e
end

local function buildOverview()
  overview = CreateFrame("Frame", nil, view)
  overview:SetPoint("TOPLEFT", 0, -26)
  overview:SetPoint("BOTTOMRIGHT", 0, 0)
  local g = box(overview)
  local label = g:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  label:SetPoint("LEFT", CARD_PAD + 2, 0)
  label:SetText("Goal level")
  g.goalBox = numberBox(g, "goal", 28)
  g.goalBox:SetPoint("LEFT", label, "RIGHT", 10, 0)
  local within = g:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  within:SetPoint("LEFT", g.goalBox, "RIGHT", 14, 0)
  within:SetText("Warn when apart by more than")
  g.gapBox = numberBox(g, "gap", 22)
  g.gapBox:SetPoint("LEFT", within, "RIGHT", 10, 0)
  g.togo = g:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  g.togo:SetPoint("LEFT", g.gapBox, "RIGHT", 16, 0)
  g.togo:SetPoint("RIGHT", -CARD_PAD, 0)
  g.togo:SetJustifyH("RIGHT")
  g.togo:SetWordWrap(false)
  overview.goal = g
  overview.note = overview:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  overview.note:SetJustifyH("LEFT")
  overview.note:SetText(
    "Levels come from your guild roster, friends list and party, so partners don't need Emberkeep."
      .. " Friends outside your guild show the level they had when last seen online."
  )
end

-- The chooser ---------------------------------------------------------------

-- The chooser's columns: title, sort key and x position as a share of the
-- table's width.
local COLUMNS = {
  { title = "Character", sort = "name", at = 0 },
  { title = "Class", sort = "class", at = 0.27 },
  { title = "Level", sort = "level", at = 0.4 },
  { title = "Last online", sort = "lastOnline", at = 0.48 },
  { title = "Guild note", sort = "note", at = 0.63 },
  { title = "From", at = 0.85 },
}
local SHARES = {}
for c, col in ipairs(COLUMNS) do
  SHARES[c] = col.at
end

local function choiceRow(i)
  local b = choiceRows[i]
  if b then
    return b
  end
  b = CreateFrame("Button", nil, chooser.list)
  b:SetHeight(CHOICE_H)
  b.sel = b:CreateTexture(nil, "BACKGROUND")
  b.sel:SetAllPoints()
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.06)
  b.cols = {}
  for c = 1, #COLUMNS do
    local fs =
      b:CreateFontString(nil, "OVERLAY", c == 1 and "GameFontHighlightSmall" or "GameFontDisableSmall")
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    b.cols[c] = fs
  end
  b:SetScript("OnClick", function(self)
    picked = self.choice
    PartyView.RefreshChooser()
  end)
  b:SetScript("OnDoubleClick", function(self)
    picked = self.choice
    PartyView.Confirm()
  end)
  choiceRows[i] = b
  return b
end

local function placeColumns(cols, width)
  for c, fs in ipairs(cols) do
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", 6 + width * SHARES[c], 0)
    fs:SetWidth(width * ((SHARES[c + 1] or 1) - SHARES[c]) - 8)
  end
end

local function buildChooser()
  chooser = CreateFrame("Frame", nil, view)
  chooser:SetPoint("TOPLEFT", 0, -26)
  chooser:SetPoint("BOTTOMRIGHT", 0, 0)
  local search = CreateFrame("EditBox", "EmberkeepPartySearch", chooser, "SearchBoxTemplate")
  search:SetHeight(20)
  search:SetAutoFocus(false)
  search:SetPoint("TOPLEFT", 6, 0)
  search:SetWidth(220)
  local inherited = search:GetScript("OnTextChanged")
  search:SetScript("OnTextChanged", function(self, typed)
    if type(inherited) == "function" then
      inherited(self, typed)
    end
    filter.text = self:GetText() or ""
    PartyView.RefreshChooser()
  end)
  search:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
  end)
  chooser.search = search
  chooser.sources = {}
  local prev = search
  for _, s in ipairs(SOURCES) do
    local b = themedButton(chooser, s.label, function()
      filter.source = s.key
      PartyView.RefreshChooser()
    end)
    b:SetWidth(64)
    b:SetPoint("LEFT", prev, "RIGHT", prev == search and 10 or 2, 0)
    b.key = s.key
    chooser.sources[#chooser.sources + 1] = b
    prev = b
  end
  local offline = CreateFrame("CheckButton", nil, chooser, "UICheckButtonTemplate")
  offline:SetSize(22, 22)
  offline:SetPoint("LEFT", prev, "RIGHT", 8, 0)
  offline:SetChecked(filter.showOffline)
  offline:SetScript("OnClick", function(self)
    filter.showOffline = self:GetChecked() and true or false
    PartyView.RefreshChooser()
  end)
  local offLabel = chooser:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  offLabel:SetPoint("LEFT", offline, "RIGHT", 0, 0)
  offLabel:SetText("Show offline")
  -- The table: a header line, then a scrolling list.
  local tbl = box(chooser)
  tbl:SetPoint("TOPLEFT", 0, -28)
  tbl:SetPoint("BOTTOMRIGHT", 0, 34)
  chooser.tbl = tbl
  chooser.head = {}
  for c, col in ipairs(COLUMNS) do
    local b = CreateFrame("Button", nil, tbl)
    b:SetHeight(TABLE_HEAD)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    b.text:SetPoint("LEFT", 0, 0)
    b.text:SetText(col.title)
    if col.sort then
      local hl = b:CreateTexture(nil, "HIGHLIGHT")
      hl:SetAllPoints()
      hl:SetColorTexture(1, 1, 1, 0.06)
      b:SetScript("OnClick", function()
        sortBy = ns.Partners.NextSort(sortBy, col.sort)
        PartyView.RefreshChooser()
      end)
      b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(col.title)
        GameTooltip:AddLine(
          "Click to sort, again to reverse, a third time for nearest level",
          0.56,
          0.6,
          0.65
        )
        GameTooltip:Show()
      end)
      b:SetScript("OnLeave", function()
        GameTooltip:Hide()
      end)
    end
    chooser.head[c] = b
  end
  chooser.scroll = CreateFrame("ScrollFrame", nil, tbl)
  chooser.scroll:SetPoint("TOPLEFT", 1, -TABLE_HEAD - 2)
  chooser.scroll:SetPoint("BOTTOMRIGHT", -1, 1)
  chooser.list = CreateFrame("Frame", nil, chooser.scroll)
  chooser.list:SetSize(10, 10)
  chooser.scroll:SetScrollChild(chooser.list)
  chooser.scroll:EnableMouseWheel(true)
  chooser.scroll:SetScript("OnMouseWheel", function(s, delta)
    local max = ns.Window.Num(s:GetVerticalScrollRange(), 0)
    local at = ns.Window.Num(s:GetVerticalScroll(), 0) - delta * CHOICE_H * 3
    s:SetVerticalScroll(math.max(0, math.min(max, at)))
  end)
  chooser.empty = chooser.list:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  chooser.empty:SetPoint("TOPLEFT", 6, -6)
  chooser.empty:SetText("Nobody matches. Type their name in the search box to choose them anyway.")
  chooser.note = chooser:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  chooser.note:SetPoint("BOTTOMLEFT", 2, 10)
  chooser.note:SetText("Click a row to pick it, or double-click to choose at once.")
  chooser.ok = themedButton(chooser, "Choose", function()
    PartyView.Confirm()
  end)
  chooser.ok:SetWidth(150)
  chooser.ok:SetPoint("BOTTOMRIGHT", 0, 6)
  chooser.cancel = themedButton(chooser, "Cancel", function()
    PartyView.Cancel()
  end)
  chooser.cancel:SetPoint("RIGHT", chooser.ok, "LEFT", -6, 0)
end

local function choices()
  local known = ns.Partners.Known(ns.db)
  local c = ns.db.characters[shownKey]
  -- Your own alts, and whoever is already in the group being filled.
  local own = ns.Partners.OwnKeys(ns.db.characters)
  ns.Partners.Taken(store(), shownKey, target.group, target.index, own)
  local list = ns.Partners.Choices(known, {
    exclude = own,
    text = filter.text,
    source = filter.source,
    showOffline = filter.showOffline,
    level = c and c.level,
    sort = sortBy,
  })
  local typed = filter.text:match("^%s*(.-)%s*$")
  local key = ns.Partners.NameKey(typed)
  if key and not known[key] and not own[key] then
    table.insert(list, 1, { name = typed, typed = true })
  end
  return list
end

local function fromText(e)
  local from = {}
  for _, s in ipairs(SOURCES) do
    if e[s.key] then
      from[#from + 1] = s.label
    end
  end
  return table.concat(from, ", ")
end

function PartyView.RefreshChooser()
  if not (chooser and chooser:IsShown() and view:IsShown() and target) then
    return
  end
  for _, b in ipairs(chooser.sources) do
    if b.key == filter.source then
      b:LockHighlight()
    else
      b:UnlockHighlight()
    end
  end
  paintBox(chooser.tbl)
  local width = ns.Window.Num(chooser.tbl:GetWidth(), 400) - 4
  for c, b in ipairs(chooser.head) do
    local col = COLUMNS[c]
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", chooser.tbl, "TOPLEFT", 6 + width * SHARES[c], -1)
    b:SetWidth(width * ((SHARES[c + 1] or 1) - SHARES[c]) - 8)
    local title = col.title
    if sortBy and sortBy.key == col.sort then
      title = title .. (sortBy.reverse and " ^" or " v")
    end
    b.text:SetText(title)
  end
  local now = ns.Game.Now()
  local list = choices()
  for _, b in pairs(choiceRows) do
    b:Hide()
  end
  local e = edge()
  local pickedShown = false
  for i, entry in ipairs(list) do
    local b = choiceRow(i)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", chooser.list, "TOPLEFT", 0, -(i - 1) * CHOICE_H)
    b:SetWidth(width)
    placeColumns(b.cols, width)
    b.choice = entry.name
    if entry.typed then
      b.cols[1]:SetText('"' .. entry.name .. '"')
      b.cols[2]:SetText("")
      b.cols[3]:SetText("")
      b.cols[4]:SetText("not seen yet")
      b.cols[5]:SetText("")
      b.cols[6]:SetText("typed")
    else
      local name = colored(entry.name, classFileOf(entry))
      if entry.owner then
        name = name .. DIM .. " · " .. entry.owner .. "|r"
      end
      b.cols[1]:SetText(name)
      b.cols[2]:SetText(entry.class or "")
      b.cols[3]:SetText(entry.level and tostring(entry.level) or "?")
      b.cols[4]:SetText(seenText(entry, now))
      b.cols[5]:SetText(entry.note or "")
      b.cols[6]:SetText(fromText(entry))
    end
    local on = picked and ns.Partners.NameKey(picked) == ns.Partners.NameKey(entry.name)
    pickedShown = pickedShown or on
    b.sel:SetColorTexture(e[1], e[2], e[3], on and 0.25 or 0)
    b:Show()
  end
  if not pickedShown then
    picked = nil
  end
  chooser.empty:SetShown(#list == 0)
  chooser.list:SetSize(width, math.max(#list * CHOICE_H, 30))
  chooser.ok:SetText(picked and ("Choose " .. picked) or "Choose")
  fitText(chooser.ok, 150)
  if picked then
    chooser.ok:Enable()
  else
    chooser.ok:Disable()
  end
end

-- View --------------------------------------------------------------------

local function build(window)
  win = window
  view = CreateFrame("Frame", nil, win.frame)
  view.title = view:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  view.title:SetPoint("TOPLEFT", 2, -2)
  view.right = view:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  view.right:SetPoint("TOPRIGHT", -2, -4)
  win:ForwardDrag(view)
  buildOverview()
  buildChooser()
end

function PartyView.Refresh()
  if not (view and view:IsShown()) then
    return
  end
  local c = shownKey and ns.db.characters[shownKey]
  if not c then
    return
  end
  local who = colored(ns.Roster.DisplayName(c, ns.db.settings.hideSurnames), c.classFile)
  if target then
    overview:Hide()
    chooser:Show()
    view.title:SetText("Choose " .. who .. "'s " .. target.group .. " partner")
    view.right:SetText(target.group == "trio" and ("slot " .. target.index .. " of 2") or "")
    return PartyView.RefreshChooser()
  end
  chooser:Hide()
  overview:Show()
  view.title:SetText(who .. "'s partners")
  local width = ns.Window.Num(view:GetWidth(), 600)
  local now = ns.Game.Now()
  local y, newest, me, known, picks, goal = drawCards(width, now)
  y = drawGoal(y, width, me, known, picks, goal)
  overview.note:ClearAllPoints()
  overview.note:SetPoint("TOPLEFT", overview, "TOPLEFT", 2, -y)
  overview.note:SetWidth(width - 4)
  view.right:SetText(newest and ("Levels read " .. ns.Format.Ago(newest, now)) or "")
end

-- Draws the view in the window's body, from `left` px in.
function PartyView.Show(window, left, top, bottom)
  if not view then
    build(window)
  end
  if not (shownKey and ns.db.characters[shownKey]) then
    shownKey = ns.Game.CurrentKey()
    target = nil
  end
  view:ClearAllPoints()
  view:SetPoint("TOPLEFT", win.frame, "TOPLEFT", left, -top)
  view:SetPoint("BOTTOMRIGHT", win.frame, "BOTTOMRIGHT", -ns.Window.PAD, bottom)
  view:Show()
  PartyView.Refresh()
end

function PartyView.Hide()
  if view then
    view:Hide()
  end
end

function PartyView.IsShown()
  return view ~= nil and view:IsShown() and ns.MainWindow.IsShown()
end

function PartyView.Footer()
  return "Click a slot to choose a partner from your friends, guild or party."
end

-- The alt picked in the list down the left.
function PartyView.Select(key)
  if key ~= shownKey then
    target = nil
  end
  shownKey = key
end

function PartyView.Shown()
  return shownKey
end

-- Opens the chooser for one slot of the shown alt's duo or trio.
function PartyView.Choose(group, index)
  target = { group = group, index = index }
  picked = ns.Partners.For(store(), shownKey)[group][index]
  filter.text = ""
  if chooser then
    chooser.search:SetText("")
  end
  ns.MainWindow.Render()
end

function PartyView.Confirm(name)
  name = name or picked
  if target and name and name ~= "" then
    ns.Partners.Set(store(), shownKey, target.group, target.index, name)
  end
  target, picked = nil, nil
  ns.MainWindow.Render()
end

function PartyView.Cancel()
  target, picked = nil, nil
  ns.MainWindow.Render()
end

function PartyView.Choosing()
  return target
end

return PartyView
