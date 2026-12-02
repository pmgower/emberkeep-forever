-- MainWindow: the Emberkeep window. A tab per focus along the top, and the
-- active focus's table below. Each focus says what its columns are and builds
-- its rows from Core, so a new focus is a new entry in `focuses`, nothing else.
local _, ns = ...
local MainWindow = {}
ns.MainWindow = MainWindow

local ROW_H, TAB_H, TAB_GAP = 18, 20, 4
-- A bar column keeps BAR_TEXT px for its "149.9%" text; the rest is bar, up to BAR_MAX.
local BAR_TEXT, BAR_MAX = 60, 220
local GOLD, SILVER, COPPER, DIM = "|cffffd100", "|cffc7c7cf", "|cffeda55f", "|cff8f98a5"
local BLUE, WARN = "|cff4da6ff", "|cffe0a040"
-- Bar colors: full (wasting rest), filling in an inn, filling outside.
local BAR_FULL, BAR_INN, BAR_OUT = { 0.30, 0.65, 1 }, { 0.50, 0.78, 0.50 }, { 0.88, 0.63, 0.25 }
-- The Resting column and the tooltip's "Last zone" line, by Rest.Where. A
-- sleeping bag rests you like an inn, so it shares the inn's bar color.
local WHERE = { bag = "|cff7fc77fSleeping bag|r", inn = DIM .. "Inn|r", outside = WARN .. "Outside|r" }
local WHERE_WORD = { bag = "sleeping bag", inn = "inn", outside = "outside" }

local function classColored(name, classFile)
  local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if c and c.colorStr then
    return "|c" .. c.colorStr .. name .. "|r"
  end
  return name
end

local function moneyText(m)
  local parts = {}
  if m.gold ~= "" then
    parts[#parts + 1] = GOLD .. m.gold .. "|r"
  end
  if m.silver ~= "" then
    parts[#parts + 1] = SILVER .. m.silver .. "|r"
  end
  if m.copper ~= "" then
    parts[#parts + 1] = COPPER .. m.copper .. "|r"
  end
  return #parts > 0 and table.concat(parts, " ") or (DIM .. "0|r")
end

-- The Overview tab's Mail column: how soon the alt's mail expires, red within
-- 3 days and amber within a week. Blank with nothing to collect.
local function mailCell(c, now)
  local left = c and ns.Mail.Soonest(c, now)
  if not left then
    return ""
  end
  local urgency = ns.Mail.Urgency(left)
  local color = urgency == "warn" and "|cffff6060" or (urgency == "soon" and WARN or "")
  return color .. ns.Mail.Short(left) .. (color ~= "" and "|r" or "")
end

-- The Overview tab's Legacy column: points left to spend, gold while there
-- are some. A dash for an alt never read.
local function legacyCell(c)
  local left = ns.Legacy.Left(ns.db, c)
  if not left then
    return DIM .. "-|r"
  end
  return left > 0 and (GOLD .. left .. "|r") or (DIM .. "0|r")
end

-- The tooltip's Legacy line: "3 to spend (13 of 16 spent)".
local function legacyText(c)
  local left, pool = ns.Legacy.Left(ns.db, c), ns.Legacy.Pool(ns.db)
  if not left then
    return "not read yet"
  elseif left == 0 then
    return "all " .. pool .. " spent"
  end
  return string.format("%s%d to spend|r (%d of %d spent)", GOLD, left, c.legacySpent, pool)
end

-- Who the last Rested build said to play next, for the row tooltips.
local nextKey

-- The Rested tab's Bag buff column: "+3%  1h 40m", or a dash.
local function bagCell(buff)
  if not buff then
    return DIM .. "-|r"
  end
  return "+" .. buff.stacks .. "%  " .. ns.Format.Duration(buff.left)
end

local function restedBuild(db, now)
  local rows, summary = ns.RestedView.Build(db.characters, ns, ns.Game.RestContext(db, now))
  nextKey = summary.next and summary.next.key
  return rows, summary
end

local focuses = {
  {
    key = "rested",
    title = "Rested",
    columns = {
      { "", 20 },
      { "Character", 140, grow = 2 },
      { "Lvl", 34 },
      { "Rested", 140, grow = 1 },
      { "Full in", 64 },
      { "Well Rested", 88 },
      { "Resting", 84 },
      { "Bag buff", 92 },
      { "Zone", 130, grow = 1 },
    },
    bar = 4, -- the column that draws a fill bar before its text
    pips = 6, -- the column that draws Well Rested pips before its text
    build = function(db, now)
      local rows, summary = restedBuild(db, now)
      local grid = {}
      for _, r in ipairs(rows) do
        grid[#grid + 1] = {
          key = r.key,
          fill = r.fill,
          pips = r.wellRested,
          color = r.full and BAR_FULL or (r.resting and BAR_INN or BAR_OUT),
          cells = {
            DIM .. r.rank .. "|r",
            classColored(r.name, r.classFile),
            r.level,
            (r.full and BLUE or "") .. r.percentText .. (r.full and "|r" or ""),
            r.full and (BLUE .. r.fullIn .. "|r") or r.fullIn,
            r.wellRested and (r.wellRested .. " / 5") or (DIM .. "Not read yet|r"),
            WHERE[r.where],
            bagCell(r.bagBuff),
            r.zone,
          },
        }
      end
      if #grid == 0 then
        grid[1] = { cells = { "", DIM .. "No levelling alts yet|r" } }
      end
      return grid, ns.RestedView.RightText(summary)
    end,
  },
  {
    key = "overview",
    title = "Overview",
    columns = {
      { "Character", 150, grow = 2 },
      { "Lvl", 34 },
      { "Legacy", 52 },
      { "Played", 70 },
      { "Gold", 100 },
      { "Zone", 130, grow = 1 },
      { "Last seen", 90 },
      { "Mail", 44 },
    },
    build = function(db, now)
      local rows, summary = ns.Overview.Build(
        db.characters,
        ns.Roster,
        ns.Format,
        now,
        { hideSurnames = db.settings.hideSurnames, currentKey = ns.Game.CurrentKey() },
        ns.Played
      )
      local grid = {}
      for _, r in ipairs(rows) do
        grid[#grid + 1] = {
          key = r.key,
          cells = {
            classColored(r.name, r.classFile),
            r.level,
            legacyCell(db.characters[r.key]),
            r.played,
            moneyText(r.money),
            r.zone,
            DIM .. r.seen .. "|r",
            mailCell(db.characters[r.key], now),
          },
        }
      end
      -- The account total gets its own row with no character name, so it
      -- can't be read as one character's gold.
      if #rows > 0 then
        grid[#grid + 1] = {
          cells = { DIM .. "All characters|r", "", "", summary.played, moneyText(summary.money), "", "", "" },
        }
      end
      return grid, summary.count == 1 and "1 alt" or (summary.count .. " alts")
    end,
  },
  {
    key = "professions",
    title = "Professions",
    columns = {}, -- set by build: a column per profession
  },
}

-- The Professions tab's sorted column, for this session: nil is by level.
local professionSort

focuses[3].build = function(db)
  local opts = { hideSurnames = db.settings.hideSurnames, sort = professionSort }
  local columns, rows = ns.Professions.Build(db.characters, ns.Roster, opts)
  local shown = { { "Character", 130, grow = 1 }, { "Lvl", 34 } }
  for _, c in ipairs(columns) do
    local sorted = professionSort ~= nil and professionSort.key == c.key
    local title = c.short
    if sorted then
      title = title .. (professionSort.ascending and " ^" or " v")
    end
    shown[#shown + 1] = {
      title,
      math.max(56, (strlenutf8 and strlenutf8(c.short) or #c.short) * 6 + 14),
      full = c.title,
      sort = c.key,
      dim = c.missing,
      sorted = sorted,
    }
  end
  focuses[3].columns = shown
  local grid = {}
  for _, r in ipairs(rows) do
    local line = { key = r.key, cells = { classColored(r.name, r.classFile), r.level } }
    if r.skills then
      for _, c in ipairs(columns) do
        local p = r.skills[c.key]
        line.cells[#line.cells + 1] = p and ns.Professions.Text(p) or (DIM .. "-|r")
      end
    else
      line.cells[3], line.span = DIM .. "Not read yet|r", 3
    end
    grid[#grid + 1] = line
  end
  return grid, #rows == 1 and "1 alt" or (#rows .. " alts")
end

-- The row tooltip on this tab: the character's professions.
focuses[3].tooltip = function(c)
  local saved = c.professions
  if not saved then
    GameTooltip:AddLine("Professions not read yet", 1, 1, 1)
    GameTooltip:AddLine("Log in on them once to read them", 0.56, 0.6, 0.65)
    return
  end
  if not next(saved.skills) then
    GameTooltip:AddLine("No professions", 1, 1, 1)
  end
  for _, column in ipairs(ns.Professions.Columns({ c })) do
    local p = saved.skills[column.key]
    if p then
      GameTooltip:AddDoubleLine(column.title, ns.Professions.Text(p), 1, 0.82, 0, 1, 1, 1)
    end
  end
  GameTooltip:AddLine("As of " .. ns.Format.Ago(saved.at, ns.Game.Now()), 0.56, 0.6, 0.65)
end

-- The Search tab: an item on any alt, from the box beside the tabs. Each
-- item gets a row, then a row for each alt that has it. Nothing is printed
-- to chat.
local searchText = ""

-- Rows that say how to search, while the box is empty.
local function searchHelp()
  local rows = {
    { cells = { "Type in the box to find an item on any of your alts.", "", "" }, span = 1 },
    { cells = { DIM .. "linen|r", "", "names with linen in them" } },
    { cells = { DIM .. "#epic|r", "", "only the keyword: epic quality" } },
    { cells = { DIM .. "#gear & >30|r", "", "gear above item level 30" } },
    { cells = { DIM .. "#bank | #mailbox|r", "", "anything in a bank or mailbox" } },
    { cells = { DIM .. "cloth & !#bags|r", "", "cloth, but not in bags" } },
    { cells = { DIM .. "20-30, <10, 25|r", "", "item levels between, below, exactly" } },
    { cells = { DIM .. "& and, | or, ! not, ( ) group|r", "", "" }, span = 1 },
  }
  for _, group in ipairs(ns.Search.KEYWORDS) do
    local label = group[1] ~= "" and (group[1] .. ": ") or ""
    rows[#rows + 1] = { cells = { DIM .. label .. group[2] .. "|r", "", "" }, span = 1 }
  end
  rows[#rows + 1] = {
    cells = { DIM .. "Searches what each alt had when last seen at their bags, bank and mailbox.|r", "", "" },
    span = 1,
  }
  return rows
end

focuses[#focuses + 1] = {
  key = "search",
  title = "Search",
  columns = { { "Item", 200, grow = 2 }, { "Count", 50 }, { "Where", 150, grow = 1 } },
  build = function(db, now)
    if searchText:match("^%s*$") then
      return searchHelp(), "Search"
    end
    local result = ns.Search.Run(db.characters, searchText, ns.Items.SearchInfo, now)
    if not result then
      return { { cells = { DIM .. "Not a whole search yet|r", "", "" }, span = 1 } }, ""
    end
    if #result.items == 0 then
      return { { cells = { DIM .. "No alt has anything that matches|r", "", "" }, span = 1 } }, "0 items"
    end
    local grid = {}
    for _, item in ipairs(result.items) do
      local icon = item.icon and ("|T" .. item.icon .. ":14:14|t ") or ""
      local where = #item.alts == 1 and "1 alt" or (#item.alts .. " alts")
      local name = ns.Items.Colored(item.name or "Item", item.quality)
      local cellsOf = { icon .. name, item.total, DIM .. where .. "|r" }
      grid[#grid + 1] = { link = item.link, item = item, cells = cellsOf }
      for _, alt in ipairs(item.alts) do
        local c = db.characters[alt.key]
        local shown = classColored(ns.Roster.DisplayName(c, db.settings.hideSurnames), c.classFile)
        grid[#grid + 1] = {
          key = alt.key,
          link = item.link,
          tab = ns.Search.Tab(alt),
          cells = { "      " .. shown, alt.total, ns.Search.Places(alt) },
        }
      end
    end
    if result.more > 0 then
      local more = "+" .. result.more .. " more items: add to the search to narrow it"
      grid[#grid + 1] = { cells = { DIM .. more .. "|r", "", "" }, span = 1 }
    end
    local count = #result.items + result.more
    return grid, count == 1 and "1 item" or (count .. " items")
  end,
}

local win, tabs, cells, stripes, headerLine, hovers, bars = nil, {}, {}, {}, nil, {}, {}
local pips = {}
local PIP, PIP_GAP, PIPS = 7, 2, 5
local active = focuses[1]
-- The rows on screen, top to bottom, as character keys, and the selected row's mark.
local keys, selected = {}, nil

local function settings()
  return ns.db.settings
end

local function tooltip(owner, key)
  local c = ns.db.characters[key]
  if not c then
    return
  end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  local shown = ns.Roster.DisplayName(c, settings().hideSurnames)
  GameTooltip:AddLine(classColored(shown, c.classFile))
  local who = string.format("Level %s %s %s", tostring(c.level or "?"), c.race or "", c.class or "")
  GameTooltip:AddLine(who, 0.79, 0.81, 0.84)
  if active.tooltip then
    active.tooltip(c)
    GameTooltip:AddLine("Click to see gear", 0.56, 0.6, 0.65)
    if MenuUtil and key ~= ns.Game.CurrentKey() then
      GameTooltip:AddLine("Right-click to remove", 0.56, 0.6, 0.65)
    end
    GameTooltip:Show()
    return
  end
  local now = ns.Game.Now()
  local levelling = c.rest and (c.level or 0) < ns.Game.MaxLevel()
  if levelling then
    local p = ns.Rest.Project(c.rest, now, c.wellRested)
    local pct = ns.Rest.PercentText(p)
    GameTooltip:AddDoubleLine("Rested", p.full and (BLUE .. pct .. " (full)|r") or pct, 1, 0.82, 0, 1, 1, 1)
    if p.full then
      -- At least this long: a reading taken already full can't say when it filled.
      GameTooltip:AddDoubleLine("Full for", ns.Format.Duration(now - p.fullAt), 1, 0.82, 0, 1, 1, 1)
    else
      GameTooltip:AddDoubleLine("Full in", ns.Format.Duration(p.secondsToFull), 1, 0.82, 0, 1, 1, 1)
    end
    local rank = c.wellRested
    GameTooltip:AddDoubleLine("Well Rested", rank and (rank .. " / 5") or "not read yet", 1, 0.82, 0, 1, 1, 1)
    local effect = "Log in on them once to read it"
    if not rank and key == ns.Game.CurrentKey() then
      effect = "Couldn't be read on this character"
    elseif rank then
      effect = rank > 0 and ns.Rest.RankEffect(rank) or "No points in it"
    end
    GameTooltip:AddLine(effect, 0.56, 0.6, 0.65)
    local current = key == ns.Game.CurrentKey()
    local buff = ns.Rest.BagBuff(c, now, current, ns.db.bagBuffOffline)
    if buff then
      local text = ns.Rest.BagBuffText(buff, ns.Format)
      GameTooltip:AddDoubleLine("Sleeping bag buff", text, 1, 0.82, 0, 1, 1, 1)
      if not current then
        local note = "As it was when they logged out"
        if ns.db.bagBuffOffline == "paused" then
          note = "Its timer waits while they're logged out"
        elseif ns.db.bagBuffOffline == "runs" then
          note = "Its timer kept running while they were logged out"
        end
        GameTooltip:AddLine(note, 0.56, 0.6, 0.65)
      end
    end
  end
  GameTooltip:AddDoubleLine("Legacy points", legacyText(c), 1, 0.82, 0, 1, 1, 1)
  GameTooltip:AddDoubleLine("Gold", moneyText(ns.Format.Money(c.money)), 1, 0.82, 0)
  local played = ns.Played.Total(c, now, key == ns.Game.CurrentKey())
  if played then
    GameTooltip:AddDoubleLine("Played", ns.Format.Duration(played), 1, 0.82, 0, 1, 1, 1)
  end
  local place = ns.Format.Place(c)
  if place then
    local where = place
    if levelling then
      where = where .. " (" .. WHERE_WORD[ns.Rest.Where(c.rest)] .. ")"
    end
    GameTooltip:AddDoubleLine("Last zone", where, 1, 0.82, 0, 1, 1, 1)
  end
  GameTooltip:AddDoubleLine("Last seen", ns.Format.Ago(c.lastSeen, now), 1, 0.82, 0, 1, 1, 1)
  if levelling and key == nextKey and ns.Rest.Project(c.rest, now, c.wellRested).full then
    GameTooltip:AddLine("Rested XP past full is wasted: play " .. shown .. " next.", 0.62, 0.82, 1, true)
  end
  GameTooltip:AddLine("Click to see gear", 0.56, 0.6, 0.65)
  if MenuUtil and key ~= ns.Game.CurrentKey() then
    GameTooltip:AddLine("Right-click to remove", 0.56, 0.6, 0.65)
  end
  GameTooltip:Show()
end

-- A search row's tooltip: the item, then who has it and where.
local function itemTooltip(owner)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  local link = tostring(owner.link)
  local hyperlink = link:match("|H(item:[^|]+)|h") or link:match("item:[%-%d:]+")
  if hyperlink then
    GameTooltip:SetHyperlink(hyperlink)
  end
  if owner.item then
    GameTooltip:AddLine(" ")
    for _, alt in ipairs(owner.item.alts) do
      local c = ns.db.characters[alt.key]
      local name = classColored(ns.Roster.DisplayName(c, settings().hideSurnames), c.classFile)
      GameTooltip:AddDoubleLine(name, ns.Search.Places(alt), 1, 1, 1, 0.79, 0.81, 0.84)
    end
  elseif owner.key then
    GameTooltip:AddLine("Click to see it in the alt panel", 0.56, 0.6, 0.65)
  end
  GameTooltip:AddLine("Shift-click to link it", 0.56, 0.6, 0.65)
  GameTooltip:Show()
end

local function cell(r, c)
  cells[r] = cells[r] or {}
  local fs = cells[r][c]
  if not fs then
    fs = win.content:CreateFontString(
      nil,
      "OVERLAY",
      r == 1 and "GameFontNormalSmall" or "GameFontHighlightSmall"
    )
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    cells[r][c] = fs
  end
  return fs
end

local function stripe(r)
  local t = stripes[r]
  if not t then
    t = win.content:CreateTexture(nil, "BACKGROUND")
    t:SetColorTexture(1, 1, 1, 0.04)
    stripes[r] = t
  end
  return t
end

-- A track and a fill texture per row, for a focus with a bar column.
local function bar(r)
  local b = bars[r]
  if not b then
    b =
      { track = win.content:CreateTexture(nil, "ARTWORK"), fill = win.content:CreateTexture(nil, "OVERLAY") }
    b.track:SetColorTexture(1, 1, 1, 0.08)
    bars[r] = b
  end
  return b
end

-- Five small squares per row; as many as the rank are gold.
local function pipRow(r)
  local row = pips[r]
  if not row then
    row = {}
    for i = 1, PIPS do
      row[i] = win.content:CreateTexture(nil, "ARTWORK")
      row[i].pip = i
      row[i]:SetSize(PIP, PIP)
    end
    pips[r] = row
  end
  return row
end

local function drawPips(r, x, y, rank)
  for i, pip in ipairs(pipRow(r)) do
    if i <= rank then
      pip:SetColorTexture(1, 0.82, 0, 1)
    else
      pip:SetColorTexture(1, 1, 1, 0.15)
    end
    pip:ClearAllPoints()
    pip:SetPoint("TOPLEFT", win.content, "TOPLEFT", x + (i - 1) * (PIP + PIP_GAP), y - 3)
    pip:Show()
  end
end

-- Right-click on a character's row: a menu with Remove. The All characters
-- row has no key, so it gets none.
local function rowMenu(owner)
  local key = owner.key
  local c = key and ns.db.characters[key]
  if not (c and MenuUtil and MenuUtil.CreateContextMenu) then
    return
  end
  GameTooltip:Hide()
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(ns.Roster.DisplayName(c))
    if key == ns.Game.CurrentKey() then
      root:CreateTitle("You're on this character")
    else
      root:CreateButton("Remove", function()
        ns.CharactersPage.Remove(key)
      end)
    end
  end)
end

-- An invisible button per row for the hover tooltip, the alt panel (left-click)
-- and the right-click menu; it forwards drags so the window still moves when
-- grabbed by a row.
local function hover(r)
  local b = hovers[r]
  if not b then
    b = CreateFrame("Button", nil, win.content)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    win:AddHighlight(hl)
    b:SetScript("OnEnter", function(self)
      if self.link then
        return itemTooltip(self)
      end
      tooltip(self, self.key)
    end)
    b:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button)
      if self.link then -- a search result
        if IsModifiedClick and IsModifiedClick() then
          ns.Items.ModifiedClick(self.link)
        elseif button == "LeftButton" and self.key and ns.db.characters[self.key] then
          ns.AltPanel.Open(win, self.key, self.tab or nil)
        end
      elseif button == "RightButton" then
        rowMenu(self)
      elseif self.key and ns.db.characters[self.key] then
        ns.AltPanel.Toggle(win, self.key)
      end
    end)
    win:ForwardDrag(b)
    hovers[r] = b
  end
  return b
end

-- A button over a sortable column's title.
local titleButtons = {}

local function titleButton(i)
  local b = titleButtons[i]
  if not b then
    b = CreateFrame("Button", nil, win.content)
    b:SetHeight(ROW_H)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    win:AddHighlight(hl)
    b:SetScript("OnClick", function(self)
      professionSort = ns.Professions.NextSort(professionSort, self.sort)
      MainWindow.Render()
    end)
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(self.full)
      GameTooltip:AddLine("Click to sort", 0.56, 0.6, 0.65)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    win:ForwardDrag(b)
    titleButtons[i] = b
  end
  return b
end

local function buildTabs()
  local x = 0
  for i, focus in ipairs(focuses) do
    local t = tabs[i]
    if not t then
      t = CreateFrame("Button", nil, win.frame, "BackdropTemplate")
      t:SetHeight(TAB_H)
      t.label = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      t.label:SetPoint("CENTER")
      if t.SetBackdrop then
        t:SetBackdrop({
          edgeFile = "Interface\\Buttons\\WHITE8x8",
          bgFile = "Interface\\Buttons\\WHITE8x8",
          edgeSize = 1,
        })
      end
      t:SetScript("OnClick", function()
        active = focus
        settings().focus = focus.key
        MainWindow.Render()
      end)
      tabs[i] = t
    end
    t.label:SetText(focus.title)
    t:SetWidth(math.max(70, (t.label:GetStringWidth() or 50) + 24))
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", win.frame, "TOPLEFT", ns.Window.PAD + x, -(ns.Window.HEADER_H + 4))
    -- Above the scrolling rows, so a row scrolled under the strip can't take the click.
    t:SetFrameLevel((win.frame:GetFrameLevel() or 1) + 10)
    x = x + t:GetWidth() + TAB_GAP
  end
end

-- The search box, to the right of the tabs, shown on the Search tab only.
local searchBox

local function buildSearchBox()
  searchBox = CreateFrame("EditBox", "EmberkeepSearchBox", win.frame, "SearchBoxTemplate")
  searchBox:SetHeight(TAB_H)
  searchBox:SetAutoFocus(false)
  searchBox:SetFrameLevel((win.frame:GetFrameLevel() or 1) + 10)
  local inherited = searchBox:GetScript("OnTextChanged") -- the template's clear button
  searchBox:SetScript("OnTextChanged", function(self, typed)
    if type(inherited) == "function" then
      inherited(self, typed)
    end
    local text = self:GetText() or ""
    if text ~= searchText then
      searchText = text
      MainWindow.Render()
    end
  end)
  searchBox:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
  end)
end

local function placeSearchBox()
  if active.key ~= "search" then
    return searchBox:Hide()
  end
  searchBox:ClearAllPoints()
  searchBox:SetPoint("TOPLEFT", tabs[#tabs], "TOPRIGHT", 14, 0)
  searchBox:SetPoint("TOPRIGHT", win.frame, "TOPRIGHT", -ns.Window.PAD, -(ns.Window.HEADER_H + 4))
  searchBox:Show()
end

local function paintTabs()
  local e = ns.Window.Current().edge
  for i, focus in ipairs(focuses) do
    local t, on = tabs[i], focus == active
    if t.SetBackdropColor then
      t:SetBackdropColor(e[1], e[2], e[3], on and 0.22 or 0)
      t:SetBackdropBorderColor(e[1], e[2], e[3], on and 1 or 0.35)
    end
    if on then
      t.label:SetTextColor(0.9, 0.94, 1)
    else
      t.label:SetTextColor(0.56, 0.6, 0.65)
    end
  end
end

-- Room the columns can stretch into: none until the player resizes the
-- window (it fits the table until then), after that the inner width (the
-- vertical scroll bar sits in the window's padding, outside it).
local function stretchWidth()
  if not win.store.size then
    return 0
  end
  return win:ContentWidth() - 4
end

-- Marks the row of the alt the panel is showing.
function MainWindow.PaintSelected()
  if selected then
    selected:Hide()
  end
  local key = ns.AltPanel.Key()
  if not (win and key) then
    return
  end
  for _, b in pairs(hovers) do
    if b:IsShown() and b.key == key then
      selected = selected or win.content:CreateTexture(nil, "BACKGROUND")
      local e = ns.Window.Current().edge
      selected:SetColorTexture(e[1], e[2], e[3], 0.25)
      selected:ClearAllPoints()
      selected:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
      selected:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
      selected:Show()
    end
  end
end

function MainWindow.Keys()
  return keys
end

local function layout(grid)
  local content = win.content
  local widths, width = ns.Columns.Fit(active.columns, stretchWidth())
  for _, row in pairs(cells) do
    for _, fs in pairs(row) do
      fs:Hide()
    end
  end
  for _, t in pairs(stripes) do
    t:Hide()
  end
  for _, b in pairs(hovers) do
    b:Hide()
  end
  for _, b in pairs(bars) do
    b.track:Hide()
    b.fill:Hide()
  end
  for _, row in pairs(pips) do
    for _, pip in ipairs(row) do
      pip:Hide()
    end
  end
  for _, b in pairs(titleButtons) do
    b:Hide()
  end
  local tr, tg, tb = ns.Window.Rgb(ns.Window.Current().title)
  local header = {}
  for i, col in ipairs(active.columns) do
    header[i] = col[1]
  end
  local lines = { { cells = header } }
  keys = {}
  for _, row in ipairs(grid) do
    lines[#lines + 1] = row
    if not row.link then
      keys[#keys + 1] = row.key -- rows without a character have none; search rows step nowhere
    end
  end
  for r, row in ipairs(lines) do
    local x, y = 2, -(r - 1) * ROW_H - (r > 1 and 4 or 0)
    if r > 1 then
      if r % 2 == 1 then
        local t = stripe(r)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y + 2)
        t:SetSize(width + 4, ROW_H)
        t:Show()
      end
      local b = hover(r)
      -- false, not nil: a reused button must forget the last row's fields
      b.key, b.link, b.item, b.tab = row.key or false, row.link or false, row.item or false, row.tab or false
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y + 2)
      b:SetSize(width + 4, ROW_H)
      b:Show()
    end
    for c, text in ipairs(row.cells) do
      local w = widths[c]
      local fs = cell(r, c)
      local textX, textW = x, w - 6
      if row.span == c then
        textW = width - x -- no other cells to its right
      end
      if r > 1 and c == active.bar and row.fill then
        local b = bar(r)
        b.track:ClearAllPoints()
        b.track:SetPoint("TOPLEFT", content, "TOPLEFT", x, y - 3)
        local barW = math.min(BAR_MAX, w - BAR_TEXT) -- the bar grows with its column
        b.track:SetSize(barW, 8)
        b.track:Show()
        local fillW = math.floor(barW * math.max(0, math.min(1, row.fill)) + 0.5)
        if fillW > 0 then
          b.fill:SetColorTexture(row.color[1], row.color[2], row.color[3], 1)
          b.fill:ClearAllPoints()
          b.fill:SetPoint("TOPLEFT", b.track, "TOPLEFT", 0, 0)
          b.fill:SetSize(fillW, 8)
          b.fill:Show()
        end
        textX, textW = x + barW + 6, w - barW - 12
      end
      if r > 1 and c == active.pips and row.pips then
        drawPips(r, x, y, row.pips)
        local pipsW = PIPS * (PIP + PIP_GAP)
        textX, textW = x + pipsW + 4, w - pipsW - 8
      end
      fs:ClearAllPoints()
      fs:SetPoint("TOPLEFT", content, "TOPLEFT", textX, y)
      fs:SetWidth(textW)
      fs:SetText(text)
      fs:Show()
      if r == 1 then
        local col = active.columns[c]
        if col.sorted then
          fs:SetTextColor(1, 0.82, 0)
        elseif col.dim then
          fs:SetTextColor(0.5, 0.53, 0.58)
        else
          fs:SetTextColor(tr, tg, tb)
        end
        if col.sort then
          local b = titleButton(c)
          b.sort, b.full = col.sort, col.full
          b:ClearAllPoints()
          -- Not above the top edge: the scroll range would count it.
          b:SetPoint("TOPLEFT", content, "TOPLEFT", x - 2, y)
          b:SetWidth(w)
          b:Show()
        end
      end
      x = x + w
    end
  end
  headerLine = headerLine or content:CreateTexture(nil, "ARTWORK")
  local e = ns.Window.Current().edge
  headerLine:SetColorTexture(e[1], e[2], e[3], 0.45)
  headerLine:ClearAllPoints()
  headerLine:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -ROW_H + 2)
  headerLine:SetSize(width + 4, 1)
  local height = #lines * ROW_H + 8
  content:SetSize(width + 4, height)
  return width + 4, height
end

local function build()
  win = ns.Window.New({
    name = "EmberkeepMainWindow",
    title = "Emberkeep",
    store = settings().window,
    defaultPoint = { "CENTER", "CENTER", 0, 80 },
    defaultSize = { 520, 220 },
    bounds = { 300, 120, 1200, 900 },
    isLocked = function()
      return settings().locked
    end,
    onResize = function()
      if win and win.frame:IsShown() then
        MainWindow.Render()
      end
    end,
    onMove = function()
      ns.AltPanel.Dock()
    end,
    onTheme = function()
      ns.AltPanel.ApplyTheme()
      if tabs[1] then
        paintTabs()
      end
    end,
  })
  MainWindow.ApplySettings()
  -- Room for the tab strip between the title bar and the table.
  local top = -(ns.Window.HEADER_H + 4 + TAB_H + 6)
  win.scroll:SetPoint("TOPLEFT", ns.Window.PAD, top)
  win.vbar:SetPoint("TOPRIGHT", -2, top) -- same inset as Window.lua's bars
  tinsert(UISpecialFrames, "EmberkeepMainWindow") -- Esc closes it
  win.frame:Hide()
  for _, focus in ipairs(focuses) do
    if focus.key == settings().focus then
      active = focus
    end
  end
  buildTabs()
  buildSearchBox()
end

local function render()
  local grid, right = active.build(ns.db, ns.Game.Now())
  win:UpdateGrip()
  win:SetRightText(right)
  paintTabs()
  placeSearchBox()
  local w, h = layout(grid)
  win:AutoFit(w, h + TAB_H + 6)
  ns.AltPanel.Refresh()
  MainWindow.PaintSelected()
end

-- Resizing calls back into Render while it lays out; the flag stops that
-- loop, and pcall makes sure one error can't leave the flag stuck on.
function MainWindow.Render()
  if MainWindow._inRender then
    return
  end
  MainWindow._inRender = true
  local ok, err = pcall(render)
  MainWindow._inRender = false
  if not ok then
    error(err, 0)
  end
end

function MainWindow.IsShown()
  return win ~= nil and win.frame:IsShown()
end

-- Theme, scale and lock from the options page.
function MainWindow.ApplySettings()
  if not win then
    return
  end
  ns.Window.SetTheme(settings().theme)
  local frame, new = win.frame, settings().scale
  local old = win.appliedScale
  win.appliedScale = new
  if old == nil or old == new then
    -- First build: the saved position was saved at this scale already.
    frame:SetScale(new)
  else
    -- Positions are in the frame's own scaled units, so convert the centre
    -- to screen units and back, or the window jumps when the scale changes.
    local x, y = frame:GetCenter()
    frame:SetScale(new)
    if x and y then
      frame:ClearAllPoints()
      frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x * old / new, y * old / new)
      win:SavePosition()
    end
  end
  win:UpdateGrip()
end

function MainWindow.Toggle()
  if not win then
    build()
  end
  if win.frame:IsShown() then
    win.frame:Hide()
  else
    MainWindow.Render()
    win.frame:Show()
  end
end

-- Opens the window with the alt panel on one character. If the panel is
-- already open, closes the window instead.
function MainWindow.ShowAlt(key)
  if not (key and ns.db.characters[key]) then
    return
  end
  if MainWindow.IsShown() and ns.AltPanel.Key() then
    return MainWindow.Toggle()
  end
  if not MainWindow.IsShown() then
    MainWindow.Toggle()
  end
  if ns.AltPanel.Key() ~= key then
    ns.AltPanel.Toggle(win, key)
  end
end

-- Opens the window on the Search tab with this text in the box (/emberkeep search).
function MainWindow.Search(text)
  if not win then
    build()
  end
  for _, focus in ipairs(focuses) do
    if focus.key == "search" then
      active = focus
    end
  end
  settings().focus = "search"
  searchText = tostring(text or "")
  searchBox:SetText(searchText)
  if win.frame:IsShown() then
    MainWindow.Render()
  else
    MainWindow.Toggle()
  end
  if searchText == "" then
    searchBox:SetFocus()
  end
end

function MainWindow.RefreshIfShown()
  if win and win.frame:IsShown() then
    MainWindow.Render()
  end
end

ns.App.OnChange(MainWindow.RefreshIfShown)
