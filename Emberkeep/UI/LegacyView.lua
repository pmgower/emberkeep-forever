-- LegacyView: the Roster's Legacy section. Three screens in one frame:
--   alts   every alt's points to spend, where the rest went, and the
--          account's next reward along the bottom
--   alt    one alt's perks, tree by tree, with what they can take now
--   perks  a grid of who has which perk
-- What each shows comes from Core/LegacyPerks; this only draws it. A strip
-- along the bottom of the last two says what the perk under the mouse does.
local _, ns = ...
local LegacyView = {}
ns.LegacyView = LegacyView

local HEAD_H, TITLE_H, ROW_H, PERK_H, GRID_H = 28, 18, 22, 25, 22
local STRIP_H, TRACK_H = 44, 62
local PIP_W, PIP_H, PIP_GAP = 8, 11, 2
local GOLD, DIM = "|cffffd100", "|cff8f98a5"
local GOLD_RGB, WHITE_RGB, DIM_RGB = { 1, 0.82, 0 }, { 0.92, 0.92, 0.95 }, { 0.56, 0.6, 0.65 }
local WHITE = "Interface\\Buttons\\WHITE8x8"
-- The By alt list's columns: title, share of the width, justify.
local ALT_COLUMNS = {
  { "Character", 0.21, "LEFT" },
  { "Lvl", 0.06, "RIGHT" },
  { "To spend", 0.11, "RIGHT" },
  { "Points", 0.27, "LEFT" },
  { "Prof.", 0.08, "RIGHT", tree = 1 },
  { "Adv.", 0.08, "RIGHT", tree = 2 },
  { "Res.", 0.08, "RIGHT", tree = 3 },
  { "Well Rested", 0.11, "RIGHT" },
}
-- The By perk grid: the perk names' width, and the least an alt's column takes.
local PERK_NAME_W, ALT_MIN_W = 168, 58

local win, view, head, list, detail, strip, track
local mode, shownKey, picked, showAll = "alts", nil, nil, false
-- The perk the strip explains until the mouse finds another.
local DEFAULT_PERK = 110301 -- Well Rested

local function num(v, default)
  return ns.Window.Num(v, default)
end

local function accent()
  local theme = ns.Window.Current()
  return theme.accent or theme.edge
end

local function colored(c)
  local name = ns.Roster.DisplayName(c, ns.db.settings.hideSurnames)
  local rgb = c.classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.classFile]
  return rgb and rgb.colorStr and ("|c" .. rgb.colorStr .. name .. "|r") or name
end

-- Every alt in the Roster's order, highest level first.
local function characters()
  return ns.Roster.Characters(ns.db.characters)
end

local function text(parent, font, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  fs:SetJustifyH(justify or "LEFT")
  fs:SetWordWrap(false)
  return fs
end

local function place(region, parent, x, y, w)
  region:ClearAllPoints()
  region:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
  if w then
    region:SetWidth(math.max(1, w))
  end
end

local function hideAll(pool)
  for _, f in pairs(pool) do
    f:Hide()
  end
end

-- A plain colored square or line.
local function block(parent, layer)
  return parent:CreateTexture(nil, layer or "ARTWORK")
end

local function button(parent, onClick)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetHeight(20)
  if b.SetBackdrop then
    b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  end
  b.label = text(b, nil, "CENTER")
  b.label:SetPoint("CENTER")
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  win:AddHighlight(hl)
  b:SetScript("OnClick", onClick)
  return b
end

local function setButton(b, label, on)
  b.label:SetText(label)
  b:SetWidth(math.max(24, math.ceil(num(b.label:GetStringWidth(), 40)) + 20))
  local a = accent()
  if b.SetBackdropColor then
    b:SetBackdropColor(a[1], a[2], a[3], on and 0.85 or 0.08)
    b:SetBackdropBorderColor(a[1], a[2], a[3], on and 1 or 0.4)
  end
  if on then
    b.label:SetTextColor(0.07, 0.07, 0.09)
  else
    b.label:SetTextColor(WHITE_RGB[1], WHITE_RGB[2], WHITE_RGB[3])
  end
end

local function go(newMode, key)
  mode, shownKey = newMode, key or shownKey
  if list then
    list.scroll:SetVerticalScroll(0)
    list.scroll:SetHorizontalScroll(0)
  end
  ns.MainWindow.Render()
end

-- The strip -------------------------------------------------------------------

local function explain(node)
  local perk = ns.LegacyPerks.Perk(node)
  local c = mode == "alt" and ns.db.characters[shownKey]
  local status, words
  local rgb = DIM_RGB
  if c then
    local state = ns.LegacyPerks.State(ns.db, c, node)
    status, words = ns.LegacyPerks.Explain(state, ns.Roster.DisplayName(c, true))
    rgb = state.state == "can" and GOLD_RGB or DIM_RGB
  else
    local have = 0
    for _, each in ipairs(characters()) do
      if each.legacyPerks and each.legacyPerks[node] then
        have = have + 1
      end
    end
    status = have == 0 and "Nobody has it" or (have == 1 and "1 alt has it" or (have .. " alts have it"))
    words = ns.LegacyPerks.Describe(perk)
  end
  strip.icon:SetTexture(ns.Game.SpellIcon(perk.spell))
  strip.name:SetText(perk.name)
  strip.status:SetText(status)
  strip.status:SetTextColor(rgb[1], rgb[2], rgb[3])
  strip.words:SetText(words)
end

-- Marks the row or button of the perk the strip explains.
local function pick(node)
  picked = node
  explain(node)
  for _, pool in ipairs({ detail.perks, list.rows }) do
    for _, b in pairs(pool) do
      if b.mark then
        b.mark:SetShown(b.node == node)
      end
    end
  end
end

local function perkScripts(b)
  b:SetScript("OnEnter", function(self)
    if self.node then
      pick(self.node)
    end
  end)
end

-- By alt ----------------------------------------------------------------------

local function listRow(i)
  local b = list.rows[i]
  if b then
    return b
  end
  b = CreateFrame("Button", nil, list.content)
  b.stripe = block(b, "BACKGROUND")
  b.stripe:SetAllPoints()
  b.stripe:SetColorTexture(1, 1, 1, 0.04)
  b.mark = block(b, "BACKGROUND")
  b.mark:SetAllPoints()
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  win:AddHighlight(hl)
  b.icon = block(b)
  b.icon:SetSize(16, 16)
  b.icon:SetPoint("LEFT", 4, 0)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.cells, b.chips, b.pips = {}, {}, {}
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", function(self, mouse)
    if not self.key then
      return
    elseif mouse == "RightButton" then
      return ns.MainWindow.RowMenu(self)
    end
    go("alt", self.key)
  end)
  perkScripts(b)
  win:ForwardDrag(b)
  list.rows[i] = b
  return b
end

-- Empties a row for its next use: an alt, or a perk in the grid.
local function resetRow(i, y, width, height)
  local b = listRow(i)
  b.key, b.node = false, false
  hideAll(b.cells)
  hideAll(b.chips)
  hideAll(b.pips)
  b.icon:Hide()
  b.mark:Hide()
  b.stripe:SetShown(i % 2 == 0)
  place(b, list.content, 0, y, width)
  b:SetHeight(height)
  b:Show()
  return b
end

local function cell(b, i, x, w, justify, words, rgb)
  local fs = b.cells[i]
  if not fs then
    fs = text(b)
    b.cells[i] = fs
  end
  fs:SetJustifyH(justify)
  fs:ClearAllPoints()
  fs:SetPoint("LEFT", b, "LEFT", x, 0)
  fs:SetWidth(math.max(1, w))
  fs:SetText(words)
  rgb = rgb or WHITE_RGB
  fs:SetTextColor(rgb[1], rgb[2], rgb[3])
  fs:Show()
  return fs
end

-- One square per point: filled in its tree's color, a gold outline for one to
-- spend, grey for one spent on we don't know what, faint for one not earned.
local function drawPips(b, x, width, pips)
  local step = math.min(PIP_W + PIP_GAP, math.floor(width / math.max(1, #pips)))
  for i, kind in ipairs(pips) do
    local p = b.pips[i]
    if not p then
      p = CreateFrame("Frame", nil, b, "BackdropTemplate")
      if p.SetBackdrop then
        p:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
      end
      b.pips[i] = p
    end
    p.pip = kind
    p:SetSize(math.max(2, step - PIP_GAP), PIP_H)
    p:ClearAllPoints()
    p:SetPoint("LEFT", b, "LEFT", x + (i - 1) * step, 0)
    if p.SetBackdropColor then
      local tree = ns.LegacyTrees.TREES[kind]
      if tree then
        p:SetBackdropColor(tree.rgb[1], tree.rgb[2], tree.rgb[3], 1)
        p:SetBackdropBorderColor(tree.rgb[1], tree.rgb[2], tree.rgb[3], 1)
      elseif kind == "left" then
        p:SetBackdropColor(1, 0.82, 0, 0.1)
        p:SetBackdropBorderColor(1, 0.82, 0, 0.9)
      elseif kind == "spent" then
        p:SetBackdropColor(0.5, 0.5, 0.56, 1)
        p:SetBackdropBorderColor(0.5, 0.5, 0.56, 1)
      else
        p:SetBackdropColor(1, 1, 1, 0.03)
        p:SetBackdropBorderColor(1, 1, 1, 0.12)
      end
    end
    p:Show()
  end
end

-- The titles above a list stay put while it scrolls down.
local function title(i, x, w, justify, words, rgb)
  local fs = list.titles[i]
  if not fs then
    fs = text(list.head, "GameFontNormalSmall")
    list.titles[i] = fs
  end
  fs:SetJustifyH(justify)
  place(fs, list.head, x, 2, w)
  fs:SetText(words)
  if rgb then
    fs:SetTextColor(rgb[1], rgb[2], rgb[3])
  else
    fs:SetTextColor(ns.Window.Rgb(ns.Window.Current().title))
  end
  fs:Show()
end

-- Sizes the scrolled list, and the thumb that shows there's more below.
local function fitList(width, height, bottom)
  list:ClearAllPoints()
  list:SetPoint("TOPLEFT", view, "TOPLEFT", 0, -HEAD_H)
  list:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", 0, bottom)
  list.head:SetWidth(width)
  list.content:SetSize(width, math.max(10, height))
  local room = num(view:GetHeight(), 0) - HEAD_H - bottom - TITLE_H
  local max = math.max(0, height - room)
  list.maxY = max
  list.maxX = math.max(0, width - num(view:GetWidth(), 0))
  list.room, list.full = room, height
  list.scrollTo(num(list.scroll:GetVerticalScroll(), 0), num(list.scroll:GetHorizontalScroll(), 0))
  list:Show()
end

local function drawAlts(width)
  hideAll(list.rows)
  hideAll(list.titles)
  local x, edges = 4, {}
  for i, col in ipairs(ALT_COLUMNS) do
    local w = math.floor((width - 12) * col[2])
    edges[i] = { x, w - 8 }
    title(i, x, w - 8, col[3], col[1], col.tree and ns.LegacyTrees.TREES[col.tree].rgb)
    x = x + w
  end
  local function put(b, i, words, rgb)
    cell(b, i, edges[i][1], edges[i][2], ALT_COLUMNS[i][3], words, rgb)
  end
  local y = 0
  for i, c in ipairs(characters()) do
    local b = resetRow(i, y, width, ROW_H)
    b.key = c.key
    local row = ns.LegacyPerks.Row(ns.db, c)
    put(b, 1, colored(c))
    put(b, 2, tostring(c.level or "?"))
    if row.left then
      put(b, 3, tostring(row.left), row.left > 0 and GOLD_RGB or DIM_RGB)
      drawPips(b, edges[4][1], edges[4][2], row.pips)
      for t = 1, 3 do
        local n = row.trees and row.trees[t]
        put(b, 4 + t, n and (n > 0 and tostring(n) or "-") or "?", n and n > 0 and WHITE_RGB or DIM_RGB)
      end
    else
      cell(b, 3, edges[3][1], edges[4][1] + edges[4][2] - edges[3][1], "LEFT", "Not read yet", DIM_RGB)
    end
    local rank = c.wellRested
    put(b, 8, rank and (rank .. " / 5") or "-", rank and rank > 0 and WHITE_RGB or DIM_RGB)
    y = y + ROW_H
  end
  return y
end

-- The account's rewards as a track with a mark at each.
local function drawTrack(width)
  local r = ns.LegacyPerks.Rewards(ns.db)
  track:SetShown(r ~= nil)
  if not r then
    return 0
  end
  local e, a = ns.Window.Current().edge, accent()
  track.line:SetColorTexture(e[1], e[2], e[3], 0.45)
  if r.next then
    local more = r.togo == 1 and "1 more point" or (r.togo .. " more points")
    track.title:SetText(more .. DIM .. " to the next account reward|r")
  else
    track.title:SetText("Every account reward earned")
  end
  local w = width - 8
  place(track.bg, track, 4, 26, w)
  track.bg:SetColorTexture(1, 1, 1, 0.12)
  place(track.fill, track, 4, 26, w * r.share)
  track.fill:SetColorTexture(a[1], a[2], a[3], 1)
  local slot = math.floor(w / (#r.marks + 1))
  for i, m in ipairs(r.marks) do
    local mark = track.marks[i]
    if not mark then
      mark = { tick = block(track, "OVERLAY"), label = text(track, "GameFontDisableSmall") }
      mark.tick:SetSize(2, 11)
      mark.label:SetWordWrap(true)
      if mark.label.SetMaxLines then
        mark.label:SetMaxLines(2)
      end
      track.marks[i] = mark
    end
    local at = m.share * w
    place(mark.tick, track, 4 + math.min(at, w - 2), 23)
    local rgb = m.got and a or WHITE_RGB
    mark.tick:SetColorTexture(rgb[1], rgb[2], rgb[3], 1)
    local last = i == #r.marks
    -- Centered under its mark, but the last ends with the track.
    mark.label:SetJustifyH(last and "RIGHT" or "CENTER")
    place(mark.label, track, last and (4 + w - slot) or (4 + at - slot / 2), 36, slot)
    mark.label:SetText("|cffffffff" .. m.at .. "|r " .. m.name)
  end
  track.earned:SetText("|cffffffff" .. r.earned .. "|r earned")
  return TRACK_H
end

-- By perk ---------------------------------------------------------------------

local function chip(b, i, x, w, rank, max, rgb)
  local t = b.chips[i]
  if not t then
    t = block(b)
    b.chips[i] = t
  end
  t:SetSize(34, 15)
  t:ClearAllPoints()
  t:SetPoint("CENTER", b, "LEFT", x + w / 2, 0)
  local full = rank == max
  t:SetColorTexture(full and rgb[1] or 1, full and rgb[2] or 1, full and rgb[3] or 1, full and 1 or 0.12)
  t:SetShown(rank > 0)
  local words = rank > 0 and (rank .. " / " .. max) or "-"
  cell(b, i + 1, x, w, "CENTER", words, full and { 0.07, 0.07, 0.09 } or (rank > 0 and WHITE_RGB or DIM_RGB))
end

local function drawGrid(width)
  hideAll(list.rows)
  hideAll(list.titles)
  local grid = ns.LegacyPerks.Grid(characters(), showAll)
  local n = #grid.characters
  local w = math.max(ALT_MIN_W, math.min(92, math.floor((width - PERK_NAME_W) / math.max(1, n))))
  local full = math.max(width, PERK_NAME_W + n * w)
  title(1, 4, PERK_NAME_W - 8, "LEFT", "Perk")
  for i, c in ipairs(grid.characters) do
    title(i + 1, PERK_NAME_W + (i - 1) * w + 2, w - 4, "CENTER", colored(c), WHITE_RGB)
  end
  local a, y = accent(), 0
  for r, row in ipairs(grid.rows) do
    local b = resetRow(r, y, full, GRID_H)
    b.node = row.perk.node
    b.mark:SetColorTexture(a[1], a[2], a[3], 0.2)
    b.icon:SetTexture(ns.Game.SpellIcon(row.perk.spell))
    b.icon:Show()
    cell(b, 1, 26, PERK_NAME_W - 30, "LEFT", row.perk.name)
    for i, rank in ipairs(row.ranks) do
      chip(b, i, PERK_NAME_W + (i - 1) * w, w, rank, row.max, row.tree.rgb)
    end
    y = y + GRID_H
  end
  if #grid.rows == 0 then
    local b = resetRow(1, y, full, GRID_H)
    cell(b, 1, 4, full - 8, "LEFT", "No perks read yet", DIM_RGB)
    y = y + GRID_H
  end
  if grid.unread > 0 then
    local b = resetRow(#grid.rows + 2, y, full, GRID_H)
    b.stripe:Hide()
    local who = grid.unread == 1 and "1 alt isn't" or (grid.unread .. " alts aren't")
    cell(b, 1, 4, width - 8, "LEFT", who .. " here yet: log in on them once to read their perks", DIM_RGB)
    y = y + GRID_H
  end
  return full, y
end

-- One alt ---------------------------------------------------------------------

local function treeBox(i)
  local t = detail.trees[i]
  if t then
    return t
  end
  t = CreateFrame("Frame", nil, detail, "BackdropTemplate")
  if t.SetBackdrop then
    t:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  end
  t.name = text(t, "GameFontHighlight")
  t.name:SetPoint("TOPLEFT", 8, -6)
  t.spent = text(t, "GameFontDisableSmall", "RIGHT")
  t.spent:SetPoint("TOPRIGHT", -8, -8)
  t.line = block(t)
  t.line:SetPoint("TOPLEFT", 1, -23)
  t.line:SetPoint("TOPRIGHT", -1, -23)
  t.line:SetHeight(2)
  t.labels = {}
  for n = 1, #ns.LegacyTrees.GATES do
    t.labels[n] = text(t, "GameFontDisableSmall")
  end
  win:ForwardDrag(t)
  detail.trees[i] = t
  return t
end

local function perkButton(i)
  local b = detail.perks[i]
  if b then
    return b
  end
  b = CreateFrame("Button", nil, detail)
  b:SetHeight(PERK_H)
  b.mark = block(b, "BACKGROUND")
  b.mark:SetAllPoints()
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  win:AddHighlight(hl)
  -- The icon's frame: gold when they can take it, the tree's color when begun.
  b.ring = block(b, "BORDER")
  b.ring:SetSize(20, 20)
  b.ring:SetPoint("LEFT", 7, 0)
  b.icon = block(b)
  b.icon:SetSize(18, 18)
  b.icon:SetPoint("CENTER", b.ring)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.rank = text(b, nil, "RIGHT")
  b.rank:SetPoint("RIGHT", -8, 0)
  b.name = text(b)
  b.name:SetPoint("LEFT", b.ring, "RIGHT", 6, 0)
  b.name:SetPoint("RIGHT", b.rank, "LEFT", -4, 0)
  perkScripts(b)
  win:ForwardDrag(b)
  detail.perks[i] = b
  return b
end

local function fillPerk(b, s)
  b.node = s.perk.node
  local can, have = s.state == "can", s.rank > 0
  b.icon:SetTexture(ns.Game.SpellIcon(s.perk.spell))
  b.icon:SetDesaturated(not (can or have))
  b.icon:SetAlpha((can or have) and 1 or 0.5)
  local ring = can and GOLD_RGB or (have and s.tree.rgb or { 0.25, 0.25, 0.3 })
  b.ring:SetColorTexture(ring[1], ring[2], ring[3], 1)
  b.name:SetText(s.perk.name)
  local rgb = (can or have) and WHITE_RGB or DIM_RGB
  b.name:SetTextColor(rgb[1], rgb[2], rgb[3])
  rgb = have and WHITE_RGB or (can and GOLD_RGB or DIM_RGB)
  b.rank:SetText(s.rank .. " / " .. s.max)
  b.rank:SetTextColor(rgb[1], rgb[2], rgb[3])
  local a = accent()
  b.mark:SetColorTexture(a[1], a[2], a[3], 0.2)
end

local function drawAlt(c, width)
  hideAll(detail.perks)
  hideAll(detail.trees)
  local read = ns.LegacyPerks.Read(c)
  detail.unread:SetShown(not read)
  if not read then
    detail.unread:SetText(
      "Perks not read yet\n"
        .. DIM
        .. "Log in once on "
        .. ns.Roster.DisplayName(c, true)
        .. " to see them here.|r"
    )
    return
  end
  local e, gap = ns.Window.Current().edge, 6
  local w = math.floor((width - 2 * gap) / 3)
  local used = 0
  for i, t in ipairs(ns.LegacyPerks.Trees(ns.db, c)) do
    local f = treeBox(i)
    local x = (i - 1) * (w + gap)
    place(f, detail, x, 0, w)
    f:SetHeight(math.max(60, num(detail:GetHeight(), 300)))
    if f.SetBackdropColor then
      f:SetBackdropColor(1, 1, 1, 0.03)
      f:SetBackdropBorderColor(e[1], e[2], e[3], 0.35)
    end
    f.name:SetText(t.tree.name)
    f.spent:SetText(t.spent .. " spent")
    f.line:SetColorTexture(t.tree.rgb[1], t.tree.rgb[2], t.tree.rgb[3], 1)
    f:Show()
    local y = 28
    for n, column in ipairs(t.columns) do
      place(f.labels[n], f, 8, y + 3, w - 16)
      f.labels[n]:SetText(column.label)
      y = y + 17
      for _, s in ipairs(column.perks) do
        used = used + 1
        local b = perkButton(used)
        fillPerk(b, s)
        place(b, detail, x + 1, y, w - 2)
        b:SetFrameLevel((f:GetFrameLevel() or 1) + 2)
        b:Show()
        y = y + PERK_H
      end
      y = y + 2
    end
  end
end

-- Building --------------------------------------------------------------------

local function buildHead()
  head = CreateFrame("Frame", nil, view)
  head:SetPoint("TOPLEFT")
  head:SetPoint("TOPRIGHT")
  head:SetHeight(HEAD_H)
  win:ForwardDrag(head)
  head.title = text(head, "GameFontNormalLarge")
  head.sub = text(head, "GameFontDisableSmall")
  head.sub:SetPoint("LEFT", head.title, "RIGHT", 6, -1)
  head.byPerk = button(head, function()
    go("perks")
  end)
  head.byPerk:SetPoint("TOPRIGHT", 0, -2)
  head.byAlt = button(head, function()
    go("alts")
  end)
  head.byAlt:SetPoint("RIGHT", head.byPerk, "LEFT", 1, 0)
  head.all = CreateFrame("CheckButton", nil, head, "UICheckButtonTemplate")
  head.all:SetSize(20, 20)
  head.all.words = text(head, "GameFontDisableSmall")
  head.all.words:SetText("Show perks nobody has")
  head.all.words:SetPoint("RIGHT", head.byAlt, "LEFT", -12, 0)
  head.all:SetPoint("RIGHT", head.all.words, "LEFT", -2, 0)
  head.all:SetScript("OnClick", function(self)
    showAll = self:GetChecked() and true or false
    ns.MainWindow.Render()
  end)
  head.back = button(head, function()
    go("alts")
  end)
  head.back:SetPoint("TOPLEFT", 0, -2)
  head.left = text(head, "GameFontNormalSmall", "RIGHT")
  head.left:SetPoint("TOPRIGHT", -4, -6)
end

local function buildList()
  list = CreateFrame("Frame", nil, view)
  list.rows, list.titles = {}, {}
  -- The titles sit in a scroll frame of their own, so they follow sideways
  -- but not down.
  list.headScroll = CreateFrame("ScrollFrame", nil, list)
  list.headScroll:SetPoint("TOPLEFT")
  list.headScroll:SetPoint("TOPRIGHT")
  list.headScroll:SetHeight(TITLE_H)
  list.head = CreateFrame("Frame", nil, list.headScroll)
  list.head:SetSize(10, TITLE_H)
  list.headScroll:SetScrollChild(list.head)
  list.line = block(list)
  list.line:SetPoint("TOPLEFT", 0, -TITLE_H + 1)
  list.line:SetPoint("TOPRIGHT", 0, -TITLE_H + 1)
  list.line:SetHeight(1)
  list.scroll = CreateFrame("ScrollFrame", nil, list)
  list.scroll:SetPoint("TOPLEFT", 0, -TITLE_H)
  list.scroll:SetPoint("BOTTOMRIGHT")
  list.content = CreateFrame("Frame", nil, list.scroll)
  list.content:SetSize(10, 10)
  list.scroll:SetScrollChild(list.content)
  list.thumb = block(list, "OVERLAY")
  list.thumb:SetWidth(3)
  function list.scrollTo(y, x)
    y = math.max(0, math.min(list.maxY or 0, y))
    x = math.max(0, math.min(list.maxX or 0, x))
    list.scroll:SetVerticalScroll(y)
    list.scroll:SetHorizontalScroll(x)
    list.headScroll:SetHorizontalScroll(x)
    local more = (list.maxY or 0) > 0
    list.thumb:SetShown(more)
    if more then
      local size = math.max(16, list.room * list.room / list.full)
      list.thumb:SetHeight(size)
      list.thumb:ClearAllPoints()
      list.thumb:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, -TITLE_H - (list.room - size) * y / list.maxY)
    end
  end
  list.scroll:EnableMouseWheel(true)
  list.scroll:SetScript("OnMouseWheel", function(s, delta)
    local x, y = num(s:GetHorizontalScroll(), 0), num(s:GetVerticalScroll(), 0)
    if IsShiftKeyDown() then
      return list.scrollTo(y, x - delta * ALT_MIN_W)
    end
    list.scrollTo(y - delta * ROW_H * 2, x)
  end)
  win:ForwardDrag(list)
end

local function buildStrip()
  strip = CreateFrame("Frame", nil, view)
  strip:SetPoint("BOTTOMLEFT")
  strip:SetPoint("BOTTOMRIGHT")
  strip:SetHeight(STRIP_H)
  strip.line = block(strip)
  strip.line:SetPoint("TOPLEFT")
  strip.line:SetPoint("TOPRIGHT")
  strip.line:SetHeight(1)
  strip.icon = block(strip)
  strip.icon:SetSize(28, 28)
  strip.icon:SetPoint("TOPLEFT", 4, -8)
  strip.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  strip.name = text(strip, "GameFontHighlight")
  strip.name:SetPoint("TOPLEFT", strip.icon, "TOPRIGHT", 8, 2)
  strip.status = text(strip)
  strip.status:SetPoint("LEFT", strip.name, "RIGHT", 10, 0)
  strip.words = text(strip, "GameFontDisableSmall")
  strip.words:SetPoint("TOPLEFT", strip.icon, "TOPRIGHT", 8, -13)
  strip.words:SetPoint("RIGHT", -2, 0)
  strip.words:SetWordWrap(true)
  if strip.words.SetMaxLines then
    strip.words:SetMaxLines(2)
  end
  win:ForwardDrag(strip)
end

local function buildTrack()
  track = CreateFrame("Frame", nil, view)
  track:SetPoint("BOTTOMLEFT")
  track:SetPoint("BOTTOMRIGHT")
  track:SetHeight(TRACK_H)
  track.marks = {}
  track.line = block(track)
  track.line:SetPoint("TOPLEFT")
  track.line:SetPoint("TOPRIGHT")
  track.line:SetHeight(1)
  track.title = text(track)
  track.title:SetPoint("TOPLEFT", 4, -7)
  track.earned = text(track, "GameFontDisableSmall")
  track.earned:SetPoint("TOPLEFT", 4, -36)
  track.bg = block(track, "BORDER")
  track.bg:SetHeight(5)
  track.fill = block(track)
  track.fill:SetHeight(5)
  win:ForwardDrag(track)
end

local function build(window)
  win = window
  view = CreateFrame("Frame", nil, win.frame)
  view:SetFrameLevel((win.frame:GetFrameLevel() or 1) + 5)
  buildHead()
  buildList()
  buildStrip()
  buildTrack()
  detail = CreateFrame("Frame", nil, view)
  detail:SetPoint("TOPLEFT", 0, -HEAD_H)
  detail:SetPoint("BOTTOMRIGHT", 0, STRIP_H + 6)
  detail.trees, detail.perks = {}, {}
  detail.unread = text(detail, "GameFontHighlight", "CENTER")
  detail.unread:SetPoint("CENTER")
  detail.unread:SetWordWrap(true)
  LegacyView.parts = { head = head, strip = strip, track = track, detail = detail, list = list } -- for tests
end

-- Drawing ---------------------------------------------------------------------

local function drawHead(c)
  local one = c ~= nil
  for _, b in ipairs({ head.byAlt, head.byPerk, head.sub }) do
    b:SetShown(not one)
  end
  for _, b in ipairs({ head.back, head.left }) do
    b:SetShown(one)
  end
  head.all:SetShown(mode == "perks")
  head.all.words:SetShown(mode == "perks")
  head.title:ClearAllPoints()
  if one then
    setButton(head.back, "< All alts")
    head.title:SetPoint("LEFT", head.back, "RIGHT", 10, 0)
    head.title:SetPoint("RIGHT", head.left, "LEFT", -8, 0) -- a long name gives way to the points
    local level = DIM .. "  " .. tostring(c.level or "?") .. " " .. (c.class or "") .. "|r"
    head.title:SetText(colored(c) .. level)
    local left = ns.Legacy.Left(ns.db, c)
    local words = ""
    if left then
      words = left > 0 and (GOLD .. ns.Legacy.Points(left) .. " to spend|r")
        or (DIM .. "All " .. ns.Legacy.Pool(ns.db) .. " points spent|r")
    end
    head.left:SetText(words)
    return
  end
  setButton(head.byAlt, "By alt", mode == "alts")
  setButton(head.byPerk, "By perk", mode == "perks")
  head.all:SetChecked(showAll)
  local points, rest = ns.LegacyPerks.Headline(ns.db)
  head.title:SetPoint("LEFT", 4, 0)
  head.title:SetText(points or "")
  -- The checkbox needs the room on By perk.
  head.sub:SetText(mode == "perks" and "earned by your account" or rest)
end

-- Falls back to every alt when the one shown was removed.
local function settle()
  if mode == "alt" and not ns.db.characters[shownKey or ""] then
    mode = "alts"
  end
end

function LegacyView.Refresh()
  if not (view and view:IsShown()) then
    return
  end
  settle()
  local c = mode == "alt" and ns.db.characters[shownKey] or nil
  local width = num(view:GetWidth(), 680)
  local e, a = ns.Window.Current().edge, accent()
  list.line:SetColorTexture(e[1], e[2], e[3], 0.45)
  list.thumb:SetColorTexture(a[1], a[2], a[3], 0.6)
  strip.line:SetColorTexture(e[1], e[2], e[3], 0.45)
  drawHead(c)
  detail:SetShown(c ~= nil)
  local explains = mode == "perks" or (c ~= nil and ns.LegacyPerks.Read(c))
  strip:SetShown(explains)
  if mode == "alts" then
    local height = drawAlts(width)
    fitList(width, height, drawTrack(width))
  else
    track:Hide()
    if c then
      list:Hide()
      drawAlt(c, width)
    else
      local full, height = drawGrid(width)
      fitList(full, height, STRIP_H)
    end
  end
  if explains then
    pick(picked or DEFAULT_PERK)
  end
end

-- What MainWindow calls -------------------------------------------------------

function LegacyView.Show(window, left, top, bottom)
  if not view then
    build(window)
  end
  view:ClearAllPoints()
  view:SetPoint("TOPLEFT", win.frame, "TOPLEFT", left, -top)
  view:SetPoint("BOTTOMRIGHT", win.frame, "BOTTOMRIGHT", -ns.Window.PAD, bottom)
  view:Show()
  LegacyView.Refresh()
end

function LegacyView.Hide()
  if view then
    view:Hide()
  end
end

function LegacyView.Footer()
  if mode == "alt" then
    return "Hover a perk to see what it does. Spend points in the game's Legacy window."
  elseif mode == "perks" then
    if (list.maxX or 0) > 0 then
      return "Hover a perk to see what it does. Shift-scroll for more alts."
    end
    return "Hover a perk to see what it does"
  end
  return "Click an alt to see their perks"
end

-- While one alt's perks show: every alt, for the list on the left, with their
-- points to spend in gold.
function LegacyView.Side()
  settle()
  if mode ~= "alt" then
    return {}
  end
  local entries = { { head = "Alts" } }
  for _, c in ipairs(characters()) do
    local left = ns.Legacy.Left(ns.db, c)
    entries[#entries + 1] = {
      key = c.key,
      text = colored(c),
      note = tostring(c.level or "?"),
      badge = left and left > 0 and tostring(left) or nil,
      badgeRgb = GOLD_RGB,
      selected = c.key == shownKey,
      onClick = function(self, mouse)
        if mouse == "RightButton" then
          return ns.MainWindow.RowMenu(self)
        end
        go("alt", c.key)
      end,
    }
  end
  return entries
end

-- Back to every alt, for the next time it's drawn.
function LegacyView.ShowAlts()
  mode = "alts"
end

-- The screen showing ("alts", "alt" or "perks") and, on "alt", whose.
function LegacyView.Mode()
  return mode, mode == "alt" and shownKey or nil
end

return LegacyView
