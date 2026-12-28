-- MainWindow: the Emberkeep window. Icon tabs along the top for each area
-- (Roster, Character, Professions, Search), a list down the left for an area
-- that has one (the Roster's focuses, the Character tab's alts), the active
-- focus's table or the Character view in the middle and a status line along
-- the bottom. Each focus says which area it's in, what its
-- columns are and builds its rows from Core, so a new focus is a new entry in
-- `focuses`, nothing else.
local _, ns = ...
local MainWindow = {}
ns.MainWindow = MainWindow

local ROW_H, TAB_H, TAB_GAP = 18, 22, 4
-- The section list's width, the status line's height, and where the body
-- starts under the title bar and tabs.
local SIDE_W, SIDE_ROW, FOOT_H = 132, 20, 22
-- The Character tab's alt list takes this share of the window's width, so
-- longer names fit as the window grows; the paper doll keeps its size.
local ALT_LIST_SHARE, ALT_LIST_MAX = 0.2, 220
-- The window opens at this size, big enough for every area, and can be
-- resized from there down to the smallest, which still fits the Character
-- tab's paper doll and its two lines of numbers under the weapons.
local SIZE, MIN = { 840, 520 }, { 680, 510 }
-- A card row in the section list (Playing now): tag, name and a line under.
local CARD_ROW = 46
local BODY_TOP = 24 + 4 + TAB_H + 8
local ICONS = "Interface\\Icons\\"
-- Emberkeep's own tab icons, drawn to match the Pheubar family. They have no frame to crop.
local MEDIA = "Interface\\AddOns\\Emberkeep\\Media\\"
local WARN_RGB, GOLD_RGB = { 0.88, 0.63, 0.25 }, { 1, 0.82, 0 }
local MAIL_ICON = ICONS .. "INV_Letter_15"
-- After a skill on the Professions tab whose recipes are saved: click it to see them.
local BOOK = "|T" .. ICONS .. "INV_Misc_Book_09:12:12:2:0|t"
-- The areas, in tab order. An area's sections are the focuses that name it.
local AREAS = {
  { key = "roster", title = "Roster", icon = MEDIA .. "tab-roster" },
  { key = "character", title = "Character", icon = MEDIA .. "tab-character" },
  { key = "professions", title = "Professions", icon = MEDIA .. "tab-professions" },
  { key = "search", title = "Search", icon = MEDIA .. "tab-search" },
  { key = "party", title = "Party", icon = MEDIA .. "tab-party" },
}
-- Areas besides the Roster whose sections list down the left: the
-- Professions tab, and any a module added.
local sectioned = { professions = true }

local function titleOf(area)
  for _, a in ipairs(AREAS) do
    if a.key == area then
      return a.title
    end
  end
  return area
end

-- The views a focus can draw in place of the table, hidden when another is active.
local VIEWS = { "CharacterView", "PartyView", "LegacyView", "CooldownsView", "RecipesView" }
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
    area = "roster",
    footer = "Click an alt to open their character",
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
    area = "roster",
    footer = "Click an alt to open their character",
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
    key = "legacy",
    title = "Legacy",
    area = "roster",
    view = "LegacyView", -- who has points, each alt's perks, and who has which perk
    columns = {},
    -- Picking it again in the list goes back to every alt.
    onPick = function()
      ns.LegacyView.ShowAlts()
    end,
    -- Under the sections, while one alt's perks show: the alts to switch to.
    side = function()
      return ns.LegacyView.Side()
    end,
    build = function(db)
      local waiting = 0
      for _, c in pairs(db.characters) do
        if (ns.Legacy.Left(db, c) or 0) > 0 then
          waiting = waiting + 1
        end
      end
      return {}, waiting == 1 and "1 alt with points to spend" or (waiting .. " alts with points to spend")
    end,
    -- The section list marks it while any alt has points to spend.
    badge = function(db)
      for _, c in pairs(db.characters) do
        local left = ns.Legacy.Left(db, c)
        if left and left > 0 then
          return "!"
        end
      end
    end,
  },
  {
    key = "professions",
    title = "Skills",
    area = "professions",
    footer = "Click a skill to see its recipes, or a title to sort",
    columns = {}, -- set by build: a column per profession
  },
}

-- The Professions tab's sorted column, for this session: nil is by level.
local professionSort

local PROFESSIONS = focuses[4]

-- The clock after a skill with cooldowns: green when one is ready, purple
-- while they count down.
local function clockFor(c, profession, now)
  return ns.CooldownsView.Clock((ns.Cooldowns.Marker(c, profession, now)))
end

PROFESSIONS.build = function(db, now)
  local opts = { hideSurnames = db.settings.hideSurnames, sort = professionSort }
  local columns, rows = ns.Professions.Build(db.characters, ns.Roster, opts)
  local shown = { { "Character", 130, grow = 1 }, { "Lvl", 34 } }
  local clocks = {} -- by profession, then character
  for _, c in ipairs(columns) do
    clocks[c.key] = {}
    for _, r in ipairs(rows) do
      if r.skills and r.skills[c.key] then
        local clock = clockFor(db.characters[r.key], c.key, now)
        clocks[c.key][r.key] = clock ~= "" and clock or nil
      end
    end
    local sorted = professionSort ~= nil and professionSort.key == c.key
    local title = c.short
    if sorted then
      title = title .. (professionSort.ascending and " ^" or " v")
    end
    shown[#shown + 1] = {
      title,
      -- "245/300" and a book, and a clock where someone has one
      math.max(next(clocks[c.key]) and 84 or 70, (strlenutf8 and strlenutf8(c.short) or #c.short) * 6 + 14),
      full = c.title,
      sort = c.key,
      dim = c.missing,
      sorted = sorted,
    }
  end
  PROFESSIONS.columns = shown
  local grid = {}
  for _, r in ipairs(rows) do
    local line = { key = r.key, cells = { classColored(r.name, r.classFile), r.level }, profs = {} }
    if r.skills then
      local saved = db.characters[r.key] and db.characters[r.key].recipes or {}
      for _, c in ipairs(columns) do
        local p = r.skills[c.key]
        local text = p and ns.Professions.Text(p) or (DIM .. "-|r")
        local book = p and saved[c.key] and ns.Recipes.HasRecipes(c.key)
        line.cells[#line.cells + 1] = text .. (book and BOOK or "") .. (clocks[c.key][r.key] or "")
        -- clicking this cell opens its recipes; gathering skills have none
        line.profs[#line.cells] = (p and ns.Recipes.HasRecipes(c.key)) and c.key or nil
      end
    else
      line.cells[3], line.span = DIM .. "Not read yet|r", 3
    end
    grid[#grid + 1] = line
  end
  return grid, #rows == 1 and "1 alt" or (#rows .. " alts")
end

-- The row tooltip on this tab: the character's professions.
PROFESSIONS.tooltip = function(c)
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

-- The Professions tab's other section: who can transmute or make Mooncloth.
focuses[#focuses + 1] = {
  key = "cooldowns",
  title = "Cooldowns",
  area = "professions",
  view = "CooldownsView",
  columns = {},
  build = function(db, now)
    return {}, ns.Cooldowns.ReadyCount(db.characters, now) .. " ready"
  end,
  -- The section list counts the ready ones.
  badge = function(db)
    local ready = ns.Cooldowns.ReadyCount(db.characters, ns.Game.Now())
    return ready > 0 and tostring(ready) or nil
  end,
  badgeRgb = { 0.55, 0.8, 0.61 },
}

-- And the recipes of one alt in one profession, which a click on a skill, a
-- cooldown, an alt card or a search result opens too (MainWindow.ShowRecipes).
local RECIPES = {
  key = "recipes",
  title = "Recipes",
  area = "professions",
  view = "RecipesView",
  columns = {},
}
RECIPES.build = function()
  return {}, ns.RecipesView.RightText()
end
-- Under the sections: the alts who share the profession shown.
RECIPES.side = function()
  return ns.RecipesView.Side()
end
focuses[#focuses + 1] = RECIPES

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
  area = "search",
  footer = "Shift-click an item to link it; click an alt to see where it is",
  columns = { { "Item", 200, grow = 2 }, { "Count", 50 }, { "Where", 150, grow = 1 } },
  build = function(db, now)
    if searchText:match("^%s*$") then
      return searchHelp(), "Search"
    end
    local result = ns.Search.Run(db.characters, searchText, ns.Items.SearchInfo, now)
    local recipes = ns.Search.Recipes(db.characters, searchText, ns.Recipes)
    if not result then
      return { { cells = { DIM .. "Not a whole search yet|r", "", "" }, span = 1 } }, ""
    end
    if #result.items == 0 and #recipes.recipes == 0 then
      return { { cells = { DIM .. "No alt has anything that matches|r", "", "" }, span = 1 } }, "0 items"
    end
    local grid = {}
    local function altName(key)
      local c = db.characters[key]
      return classColored(ns.Roster.DisplayName(c, db.settings.hideSurnames), c.classFile)
    end
    for _, item in ipairs(result.items) do
      local icon = item.icon and ("|T" .. item.icon .. ":14:14|t ") or ""
      local where = #item.alts == 1 and "1 alt" or (#item.alts .. " alts")
      local name = ns.Items.Colored(item.name or "Item", item.quality)
      local cellsOf = { icon .. name, item.total, DIM .. where .. "|r" }
      grid[#grid + 1] = { link = item.link, item = item, cells = cellsOf }
      for _, alt in ipairs(item.alts) do
        grid[#grid + 1] = {
          key = alt.key,
          link = item.link,
          tab = ns.Search.Tab(alt),
          cells = { "      " .. altName(alt.key), alt.total, ns.Search.Places(alt) },
        }
      end
    end
    if result.more > 0 then
      local more = "+" .. result.more .. " more items: add to the search to narrow it"
      grid[#grid + 1] = { cells = { DIM .. more .. "|r", "", "" }, span = 1 }
    end
    -- Then the recipes your alts know that match: who can make it. Clicking
    -- an alt opens their recipes in that profession.
    if #recipes.recipes > 0 then
      grid[#grid + 1] = { cells = { GOLD .. "Recipes your alts know|r", "", "" }, span = 1 }
    end
    for _, r in ipairs(recipes.recipes) do
      local icon = r.icon and ("|T" .. r.icon .. ":14:14|t ") or ""
      local who = #r.makers == 1 and "1 alt" or (#r.makers .. " alts")
      grid[#grid + 1] = { cells = { icon .. r.name, "", DIM .. who .. " can make it|r" } }
      for _, m in ipairs(r.makers) do
        grid[#grid + 1] = {
          key = m.key,
          recipeProfession = r.profession,
          cells = { "      " .. altName(m.key), "", DIM .. r.profession .. "|r" },
        }
      end
    end
    if recipes.more > 0 then
      local more = "+" .. recipes.more .. " more recipes: add to the search to narrow it"
      grid[#grid + 1] = { cells = { DIM .. more .. "|r", "", "" }, span = 1 }
    end
    local count = #result.items + result.more
    local status = count == 1 and "1 item" or (count .. " items")
    local made = #recipes.recipes + recipes.more
    if made > 0 then
      status = status .. ", " .. (made == 1 and "1 recipe" or (made .. " recipes"))
    end
    return grid, status
  end,
}

-- The Character tab: not a table but CharacterView, beside a list of alts.
local CHARACTER =
  { key = "character", title = "Character", area = "character", view = "CharacterView", columns = {} }
CHARACTER.build = function()
  return {}, ""
end
focuses[#focuses + 1] = CHARACTER

-- The Party tab: PartyView (each alt's duo and trio partners), beside a list of alts.
local PARTY = { key = "party", title = "Party", area = "party", view = "PartyView", columns = {} }
PARTY.build = function()
  return {}, ""
end
focuses[#focuses + 1] = PARTY

local win, tabs, cells, stripes, headerLine, hovers, bars = nil, {}, {}, {}, nil, {}, {}
-- Where the body starts, from the window's left edge.
local bodyLeft = 10
local pips = {}
local PIP, PIP_GAP, PIPS = 7, 2, 5
local active = focuses[1]
-- The rows on screen, top to bottom, as character keys.
local keys = {}
-- The alts in the Character tab's list, top to bottom.
local altKeys = {}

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
    GameTooltip:AddLine("Click to open their character", 0.56, 0.6, 0.65)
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
  GameTooltip:AddLine("Click to open their character", 0.56, 0.6, 0.65)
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
    GameTooltip:AddLine("Click to see it on their character", 0.56, 0.6, 0.65)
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

MainWindow.RowMenu = rowMenu -- for views that list alts themselves

-- The column under the cursor on a row button, from the x and width of each
-- column as last laid out (b.edges).
local function columnAt(b)
  local left, scale = b:GetLeft(), b:GetEffectiveScale()
  if not (b.edges and left and scale and scale > 0) then
    return nil
  end
  local x = GetCursorPosition() / scale - left
  for c, e in ipairs(b.edges) do
    if x >= e[1] and x < e[1] + e[2] then
      return c
    end
  end
  return nil
end

-- Lights up one skill cell on a row button (e = { x, width }), or none.
local function skillLight(b, e)
  b.rowLight:SetAlpha(e and 0 or 1)
  if not e then
    b.cellLight:Hide()
    for _, t in ipairs(b.cellEdge) do
      t:Hide()
    end
    return
  end
  local h = b:GetHeight() or ROW_H
  local x, w = e[1] - 2, e[2] - 2
  b.cellLight:ClearAllPoints()
  b.cellLight:SetPoint("TOPLEFT", b, "TOPLEFT", x, 0)
  b.cellLight:SetSize(w, h)
  b.cellLight:Show()
  local edges = { { x, 0, w, 1 }, { x, -(h - 1), w, 1 }, { x, 0, 1, h }, { x + w - 1, 0, 1, h } }
  for i, t in ipairs(b.cellEdge) do
    local d = edges[i]
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", b, "TOPLEFT", d[1], d[2])
    t:SetSize(d[3], d[4])
    t:Show()
  end
end

-- The tooltip over a skill with recipes: which skill, and what a click does.
local function skillTooltip(b, skill)
  local c = ns.db.characters[b.key]
  local p = c and c.professions and c.professions.skills and c.professions.skills[skill]
  GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
  GameTooltip:AddLine(p and (p.name .. "  " .. ns.Professions.Text(p)) or skill)
  if c then
    local now = ns.Game.Now()
    ns.CooldownsView.AddLines(GameTooltip, select(2, ns.Cooldowns.Marker(c, skill, now)), now)
  end
  GameTooltip:AddLine("Click to see the recipes", 0.56, 0.6, 0.65)
  GameTooltip:Show()
end

-- An invisible button per row for the hover tooltip, their Character tab (left-click)
-- and the right-click menu; it forwards drags so the window still moves when
-- grabbed by a row.
local function hover(r)
  local b = hovers[r]
  if not b then
    b = CreateFrame("Button", nil, win.content)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    win:AddHighlight(hl)
    b.rowLight = hl
    -- On the Professions tab, a skill with recipes looks and reads differently
    -- from the rest of the row, as clicking it opens the recipes instead of
    -- the character: the row light goes out, the skill lights up gold with an
    -- outline, and the tooltip names the recipes.
    b.cellLight = b:CreateTexture(nil, "OVERLAY")
    b.cellLight:SetColorTexture(1, 0.82, 0, 0.18)
    b.cellLight:Hide()
    b.cellEdge = {}
    for i = 1, 4 do
      b.cellEdge[i] = b:CreateTexture(nil, "OVERLAY")
      b.cellEdge[i]:SetColorTexture(1, 0.82, 0, 0.8)
      b.cellEdge[i]:Hide()
    end
    b:SetScript("OnEnter", function(self)
      self.overSkill, self.hovered = nil, true
      if self.link then
        return itemTooltip(self)
      end
      if self.recipeProfession then
        return skillTooltip(self, self.recipeProfession)
      end
      tooltip(self, self.key)
    end)
    b:SetScript("OnLeave", function(self)
      self.overSkill, self.hovered = nil, false
      skillLight(self, nil)
      GameTooltip:Hide()
    end)
    -- Every shown row runs this, so only the one under the mouse lights a skill.
    b:SetScript("OnUpdate", function(self)
      if not self.hovered then
        return
      end
      local col = self.profs and columnAt(self)
      local skill = col and self.profs[col] or nil
      if skill == self.overSkill then
        return
      end
      self.overSkill = skill
      skillLight(self, skill and self.edges[col])
      if skill then
        skillTooltip(self, skill)
      else
        tooltip(self, self.key)
      end
    end)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button)
      if self.link then -- a search result
        if IsModifiedClick and IsModifiedClick() then
          ns.Items.ModifiedClick(self.link)
        elseif button == "LeftButton" and self.key and ns.db.characters[self.key] then
          MainWindow.ShowCharacter(self.key, self.tab or nil)
        end
      elseif button == "RightButton" then
        rowMenu(self)
      elseif self.recipeProfession then -- an alt who knows a recipe, on the Search tab
        MainWindow.ShowRecipes(self.key, self.recipeProfession)
      elseif self.profs and self.profs[columnAt(self) or 0] then -- a skill on the Professions tab
        MainWindow.ShowRecipes(self.key, self.profs[columnAt(self)])
      elseif self.key and ns.db.characters[self.key] then
        MainWindow.ShowCharacter(self.key)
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

-- The focus last shown in each area, so a tab goes back where it was.
local lastFocus = {}

local function areaOf(focus)
  return focus.area or "roster"
end

-- The focus a page was opened from, for its back button; nil when it was
-- picked from the tabs or the section list.
local cameFrom

local function setFocus(focus, from)
  active, cameFrom = focus, from
  lastFocus[areaOf(focus)] = focus
  settings().focus = focus.key
  MainWindow.Render()
end

local function focusesIn(area)
  local list = {}
  for _, focus in ipairs(focuses) do
    if areaOf(focus) == area then
      list[#list + 1] = focus
    end
  end
  return list
end

local function tabTooltip(self)
  GameTooltip:SetOwner(self, "ANCHOR_TOP")
  GameTooltip:AddLine(self.tip)
  GameTooltip:Show()
end

local function hideTooltip()
  GameTooltip:Hide()
end

-- A tab: an icon and a title, framed in the theme's edge color.
local function tabButton(icon, text)
  local t = CreateFrame("Button", nil, win.frame, "BackdropTemplate")
  t:SetHeight(TAB_H)
  t.icon = t:CreateTexture(nil, "ARTWORK")
  t.icon:SetSize(14, 14)
  t.icon:SetPoint("LEFT", 8, 0)
  t.icon:SetTexture(icon)
  if type(icon) == "string" and icon:find(MEDIA, 1, true) == 1 then
    t.icon:SetSize(16, 16) -- drawn with its own margin, so a touch larger than a game icon
  else
    t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- trim the game icon's border
  end
  t.label = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  t.label:SetPoint("LEFT", t.icon, "RIGHT", 5, 0)
  t.label:SetText(text or "")
  -- A line along the top of the open tab, in the title color.
  t.accent = t:CreateTexture(nil, "OVERLAY")
  t.accent:SetPoint("TOPLEFT", 1, -1)
  t.accent:SetPoint("TOPRIGHT", -1, -1)
  t.accent:SetHeight(2)
  if t.SetBackdrop then
    t:SetBackdrop({
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeSize = 1,
    })
  end
  -- Above the scrolling rows, so a row scrolled under the strip can't take the click.
  t:SetFrameLevel((win.frame:GetFrameLevel() or 1) + 10)
  return t
end

local optionsButton, tabLine

local function buildTabs()
  local x = 0
  for i, area in ipairs(AREAS) do
    local t = tabButton(area.icon, area.title)
    t.area = area.key
    t:SetScript("OnClick", function()
      setFocus(lastFocus[area.key] or focusesIn(area.key)[1])
    end)
    t:SetWidth(math.max(70, (t.label:GetStringWidth() or 50) + t.icon:GetWidth() + 27))
    t:SetPoint("TOPLEFT", win.frame, "TOPLEFT", ns.Window.PAD + x, -(ns.Window.HEADER_H + 4))
    x = x + t:GetWidth() + TAB_GAP
    tabs[i] = t
  end
  optionsButton = tabButton(MEDIA .. "tab-settings")
  optionsButton:SetWidth(TAB_H + 8)
  optionsButton.icon:ClearAllPoints()
  optionsButton.icon:SetPoint("CENTER")
  optionsButton:SetPoint("TOPRIGHT", win.frame, "TOPRIGHT", -ns.Window.PAD, -(ns.Window.HEADER_H + 4))
  optionsButton.tip = "Options"
  optionsButton:SetScript("OnEnter", tabTooltip)
  optionsButton:SetScript("OnLeave", hideTooltip)
  optionsButton:SetScript("OnClick", function()
    ns.OptionsPage.Open()
  end)
  tabLine = win.frame:CreateTexture(nil, "ARTWORK")
  tabLine:SetPoint("TOPLEFT", win.frame, "TOPLEFT", 4, -(ns.Window.HEADER_H + 4 + TAB_H))
  tabLine:SetPoint("TOPRIGHT", win.frame, "TOPRIGHT", -4, -(ns.Window.HEADER_H + 4 + TAB_H))
  tabLine:SetHeight(1)
end

-- The search box, between the tabs and the options button, shown on the
-- Search tab only.
local searchBox

local function buildSearchBox()
  searchBox = CreateFrame("EditBox", "EmberkeepSearchBox", win.frame, "SearchBoxTemplate")
  searchBox:SetHeight(TAB_H - 2)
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
  searchBox:SetPoint("TOPLEFT", tabs[#tabs], "TOPRIGHT", 14, -1)
  searchBox:SetPoint("TOPRIGHT", optionsButton, "TOPLEFT", -10, -1)
  searchBox:Show()
end

local function paintTab(t, on)
  local e = ns.Window.Current().edge
  if t.SetBackdropColor then
    t:SetBackdropColor(e[1], e[2], e[3], on and 0.22 or 0.06)
    t:SetBackdropBorderColor(e[1], e[2], e[3], on and 1 or 0.35)
  end
  local r, g, b = ns.Window.Rgb(ns.Window.Current().title)
  t.accent:SetColorTexture(r, g, b, on and 1 or 0)
  if on then
    t.label:SetTextColor(0.9, 0.94, 1)
    t.icon:SetDesaturated(false)
    t.icon:SetAlpha(1)
  else
    t.label:SetTextColor(0.56, 0.6, 0.65)
    t.icon:SetDesaturated(true)
    t.icon:SetAlpha(0.7)
  end
end

local function paintTabs()
  for _, t in ipairs(tabs) do
    paintTab(t, t.area == areaOf(active))
  end
  paintTab(optionsButton, false)
  local e = ns.Window.Current().edge
  tabLine:SetColorTexture(e[1], e[2], e[3], 0.55)
end

-- The section list down the left: a frame with its own scrolling list of
-- headers and rows. Each row has a title, an optional amber badge and a dim
-- note on the right; the open one is marked.
local side
local sideRows, sideHeads = {}, {}
local sideW = SIDE_W

local function buildSide()
  side = CreateFrame("Frame", nil, win.frame)
  side:SetPoint("TOPLEFT", win.frame, "TOPLEFT", ns.Window.PAD, -BODY_TOP)
  side:SetPoint("BOTTOMLEFT", win.frame, "BOTTOMLEFT", ns.Window.PAD, FOOT_H + 4)
  side:SetWidth(SIDE_W)
  side:SetFrameLevel((win.frame:GetFrameLevel() or 1) + 10)
  side.bg = side:CreateTexture(nil, "BACKGROUND")
  side.bg:SetAllPoints()
  side.bg:SetColorTexture(1, 1, 1, 0.03)
  side.edge = side:CreateTexture(nil, "ARTWORK")
  side.edge:SetPoint("TOPRIGHT")
  side.edge:SetPoint("BOTTOMRIGHT")
  side.edge:SetWidth(1)
  side.scroll = CreateFrame("ScrollFrame", nil, side)
  side.scroll:SetPoint("TOPLEFT", 0, -4)
  side.scroll:SetPoint("BOTTOMRIGHT", -2, 4)
  side.list = CreateFrame("Frame", nil, side.scroll)
  side.list:SetSize(SIDE_W - 2, 10)
  side.scroll:SetScrollChild(side.list)
  side.scroll:EnableMouseWheel(true)
  side.scroll:SetScript("OnMouseWheel", function(s, delta)
    local max = ns.Window.Num(s:GetVerticalScrollRange(), 0)
    local at = ns.Window.Num(s:GetVerticalScroll(), 0) - delta * SIDE_ROW * 2
    s:SetVerticalScroll(math.max(0, math.min(max, at)))
  end)
  win:ForwardDrag(side)
end

local function sideHead(i)
  local fs = sideHeads[i]
  if not fs then
    fs = side.list:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    fs:SetJustifyH("LEFT")
    sideHeads[i] = fs
  end
  return fs
end

local function sideRow(i)
  local b = sideRows[i]
  if not b then
    b = CreateFrame("Button", nil, side.list)
    b:SetHeight(SIDE_ROW)
    b.mark = b:CreateTexture(nil, "BACKGROUND")
    b.mark:SetAllPoints()
    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetPoint("TOPLEFT")
    b.bar:SetPoint("BOTTOMLEFT")
    b.bar:SetWidth(2)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    win:AddHighlight(hl)
    b.note = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    b.note:SetPoint("RIGHT", -6, 0)
    b.note:SetJustifyH("RIGHT")
    b.badge = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.badge:SetPoint("RIGHT", b.note, "LEFT", -4, 0)
    -- A small tinted picture left of the badge, such as the mail icon.
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetSize(13, 13)
    b.icon:SetPoint("RIGHT", b.badge, "LEFT", -3, 0)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.icon:SetDesaturated(true)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.label:SetPoint("LEFT", 9, 0)
    b.label:SetPoint("RIGHT", b.icon, "LEFT", -4, 0)
    b.label:SetJustifyH("LEFT")
    b.label:SetWordWrap(false)
    -- Only a card row (Playing now) shows these: a tag above the name and a
    -- dim line under it.
    b.tag = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.tag:SetPoint("TOPLEFT", 9, -4)
    b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    b.sub:SetPoint("BOTTOMLEFT", 9, 4)
    b.sub:SetPoint("RIGHT", -6, 0)
    b.sub:SetJustifyH("LEFT")
    b.sub:SetWordWrap(false)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button)
      if self.entry and self.entry.onClick then
        self.entry.onClick(self, button)
      end
    end)
    b:SetScript("OnEnter", function(self)
      if self.entry and self.entry.onEnter then
        self.entry.onEnter(self)
      end
    end)
    b:SetScript("OnLeave", hideTooltip)
    win:ForwardDrag(b)
    sideRows[i] = b
  end
  return b
end

-- Draws the list: entries are { head = "text" } or { text, badge,
-- badgeRgb (amber when not given), icon = { texture, rgb }, note, selected,
-- key, onClick(self, button), onEnter(self), card = { tag, sub } }. A card
-- row is taller, framed, with the tag above the name and sub under it.
function MainWindow.SetSide(entries)
  for _, b in pairs(sideRows) do
    b:Hide()
  end
  for _, fs in pairs(sideHeads) do
    fs:Hide()
  end
  local e = ns.Window.Current().edge
  local tr, tg, tb = ns.Window.Rgb(ns.Window.Current().title)
  side.edge:SetColorTexture(e[1], e[2], e[3], 0.3)
  local y, rows, heads = 0, 0, 0
  for _, entry in ipairs(entries) do
    if entry.head then
      heads = heads + 1
      local fs = sideHead(heads)
      fs:ClearAllPoints()
      fs:SetPoint("TOPLEFT", side.list, "TOPLEFT", 8, -(y + 6))
      fs:SetText(entry.head)
      fs:Show()
      y = y + SIDE_ROW
    else
      rows = rows + 1
      local b = sideRow(rows)
      -- false, not nil: a reused row must forget the last entry's key
      b.entry, b.key = entry, entry.key or false
      b.label:SetText(entry.text)
      b.badge:SetText(entry.badge or "")
      local br = entry.badgeRgb or WARN_RGB
      b.badge:SetTextColor(br[1], br[2], br[3])
      if entry.icon then
        b.icon:SetTexture(entry.icon[1])
        b.icon:SetVertexColor(entry.icon[2][1], entry.icon[2][2], entry.icon[2][3])
        b.icon:SetWidth(13)
        b.icon:Show()
      else
        -- No width, so the name runs up to the badge.
        b.icon:SetWidth(0.1)
        b.icon:Hide()
      end
      b.note:SetText(entry.note or "")
      local card = entry.card
      local height = card and CARD_ROW or SIDE_ROW
      b.tag:SetText(card and card.tag or "")
      b.tag:SetTextColor(tr, tg, tb)
      b.sub:SetText(card and card.sub or "")
      -- A card is always tinted, more so while it's the one open.
      local tint = entry.selected and 0.22 or (card and 0.1 or 0)
      b.mark:SetColorTexture(e[1], e[2], e[3], tint)
      b.bar:SetColorTexture(tr, tg, tb, (entry.selected or card) and 1 or 0)
      b:SetHeight(height)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", side.list, "TOPLEFT", 2, -y)
      b:SetWidth(sideW - 6)
      b:Show()
      y = y + height + (card and 6 or 1)
    end
  end
  side.list:SetHeight(math.max(10, y))
end

-- The Roster area's sections: one row per focus in it.
-- The list down the left of an area whose sections are its focuses: the
-- Roster, and any area a module adds with sections.
local function sectionSide(area, title)
  local entries = { { head = title } }
  for _, focus in ipairs(focusesIn(area)) do
    entries[#entries + 1] = {
      text = focus.title,
      badge = focus.badge and focus.badge(ns.db) or nil,
      badgeRgb = focus.badgeRgb,
      selected = focus == active,
      onClick = function()
        if focus.onPick then
          focus.onPick()
        end
        setFocus(focus)
      end,
    }
  end
  -- A page can list more under the sections, such as the alts to switch between.
  for _, entry in ipairs(active.side and active.side(ns.db) or {}) do
    entries[#entries + 1] = entry
  end
  return entries
end

-- An alt's row tooltip in the Character tab's list: who they are and what's
-- waiting for them.
local function altTooltip(self)
  local c = ns.db.characters[self.key]
  if not c then
    return
  end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:AddLine(classColored(ns.Roster.DisplayName(c, settings().hideSurnames), c.classFile))
  local who = string.format("Level %s %s %s", tostring(c.level or "?"), c.race or "", c.class or "")
  GameTooltip:AddLine(who, 0.79, 0.81, 0.84)
  local a = self.entry.attention
  for i, reason in ipairs(a and a.reasons or {}) do
    -- The mail lines in the icon's color, the Legacy line (always last) in gold.
    local rgb = (a.legacy and i == #a.reasons) and GOLD_RGB
      or ns.Attention.MAIL_RGB[a.mail and a.mail.state or "has"]
    GameTooltip:AddLine(reason, rgb[1], rgb[2], rgb[3])
  end
  if MenuUtil and self.key ~= ns.Game.CurrentKey() then
    GameTooltip:AddLine("Right-click to remove", 0.56, 0.6, 0.65)
  end
  GameTooltip:Show()
end

-- The line under the Playing now card's name: "29 Tauren Hunter", and how
-- rested while levelling.
local function playingSub(c, now, max)
  local sub = string.format("%s %s %s", tostring(c.level or "?"), c.race or "", c.class or "")
  if c.rest and (c.level or 0) < max then
    sub = sub .. " · Rested " .. ns.Rest.PercentText(ns.Rest.Project(c.rest, now, c.wellRested))
  end
  return sub
end

-- The Character tab's list: the alt you're on as a Playing now card at the
-- top, then levelling alts, then max level, each with a mail icon colored
-- by how soon their mail expires and their Legacy points to spend in gold
-- (Attention).
local function characterSide()
  local db, now, max = ns.db, ns.Game.Now(), ns.Game.MaxLevel()
  local current = ns.Game.CurrentKey()
  local playing, levelling, top = {}, {}, {}
  for _, c in ipairs(ns.Roster.Characters(db.characters)) do
    if c.key == current then
      playing[1] = c
    else
      table.insert((c.level or 0) >= max and top or levelling, c)
    end
  end
  altKeys = {}
  local entries = {}
  local function add(head, group, card)
    if #group == 0 then
      return
    end
    if head then
      entries[#entries + 1] = { head = head }
    end
    for _, c in ipairs(group) do
      altKeys[#altKeys + 1] = c.key
      local a = ns.Attention.For(db, db.characters[c.key], now, ns.Legacy, ns.Mail, ns.Format)
      entries[#entries + 1] = {
        card = card and { tag = "Playing now", sub = playingSub(db.characters[c.key], now, max) },
        key = c.key,
        text = classColored(ns.Roster.DisplayName(c, settings().hideSurnames), c.classFile),
        badge = a.legacy and tostring(a.legacy) or nil,
        badgeRgb = GOLD_RGB,
        icon = a.mail and { MAIL_ICON, ns.Attention.MAIL_RGB[a.mail.state] } or nil,
        attention = a,
        note = not card and tostring(c.level or "?") or nil,
        selected = c.key == ns.CharacterView.Shown(),
        onClick = function(self, button)
          if button == "RightButton" then
            return rowMenu(self)
          end
          ns.CharacterView.Select(c.key)
          MainWindow.Render()
        end,
        onEnter = altTooltip,
      }
    end
  end
  add(nil, playing, true)
  add("Levelling", levelling)
  add("Max level", top)
  return entries
end

-- The Party tab's list: your alts, those with partners first, with an amber
-- "!" on any whose duo or trio has drifted apart.
local function partySide()
  local db = ns.db
  local known = ns.Partners.Known(db)
  local gap = ns.Partners.Gap(db.partners)
  local with, without = {}, {}
  for _, c in ipairs(ns.Roster.Characters(db.characters)) do
    local picks = ns.Partners.For(db.partners, c.key)
    local apart, any = false, false
    for _, group in pairs(picks) do
      local members = { { level = c.level, you = true, name = c.name } }
      for _, name in pairs(group) do
        any = true
        members[#members + 1] = ns.Partners.Info(known, name)
      end
      apart = apart or ns.Partners.Spread(members, gap).state == "apart"
    end
    table.insert(any and with or without, { c = c, apart = apart })
  end
  local entries = {}
  local function add(head, group)
    if #group == 0 then
      return
    end
    entries[#entries + 1] = { head = head }
    for _, it in ipairs(group) do
      local c = it.c
      entries[#entries + 1] = {
        key = c.key,
        text = classColored(ns.Roster.DisplayName(c, settings().hideSurnames), c.classFile),
        note = tostring(c.level or "?"),
        badge = it.apart and "!" or nil,
        selected = c.key == ns.PartyView.Shown(),
        onClick = function()
          ns.PartyView.Select(c.key)
          MainWindow.Render()
        end,
      }
    end
  end
  add("With partners", with)
  add("No partners yet", without)
  return entries
end

-- Shows the list down the left for an area that has one, and returns where
-- the body starts from the window's left edge.
local function placeSide()
  local area = areaOf(active)
  if area == "roster" or area == "character" or area == "party" or sectioned[area] then
    if area == "character" and not ns.CharacterView.Shown() then
      ns.CharacterView.Select(ns.Game.CurrentKey())
    end
    if area == "party" and not ns.PartyView.Shown() then
      ns.PartyView.Select(ns.Game.CurrentKey())
    end
    sideW = SIDE_W
    if area == "character" or area == "party" then
      local w = ns.Window.Num(win.frame:GetWidth(), SIZE[1])
      sideW = math.max(SIDE_W, math.min(ALT_LIST_MAX, math.floor(w * ALT_LIST_SHARE)))
    end
    side:SetWidth(sideW)
    side.list:SetWidth(sideW - 2)
    local entries = area == "party" and partySide()
      or area == "character" and characterSide()
      or sectionSide(area, titleOf(area))
    MainWindow.SetSide(entries)
    side:Show()
    return ns.Window.PAD + sideW + 8
  end
  MainWindow.SetSide({}) -- so no row of another area keeps its key
  side:Hide()
  return ns.Window.PAD
end

-- The table's scroll area sits right of the section list and above the
-- status line; its bars follow it.
local function placeBody(left)
  win.scroll:ClearAllPoints()
  win.scroll:SetPoint("TOPLEFT", win.frame, "TOPLEFT", left, -BODY_TOP)
  win.scroll:SetPoint("BOTTOMRIGHT", win.frame, "BOTTOMRIGHT", -ns.Window.PAD, FOOT_H + 4)
  win.vbar:ClearAllPoints()
  win.vbar:SetPoint("TOPRIGHT", win.frame, "TOPRIGHT", -2, -BODY_TOP)
  win.vbar:SetPoint("BOTTOMRIGHT", win.frame, "BOTTOMRIGHT", -2, FOOT_H + 4)
  win.hbar:ClearAllPoints()
  win.hbar:SetPoint("BOTTOMLEFT", win.frame, "BOTTOMLEFT", left, FOOT_H - 5)
  win.hbar:SetPoint("BOTTOMRIGHT", win.frame, "BOTTOMRIGHT", -20, FOOT_H - 5)
  bodyLeft = left
end

-- Room the columns can stretch into: the body's width, less a little so
-- the vertical scroll bar never covers the last column.
local function stretchWidth()
  local w = ns.Window.Num(win.frame:GetWidth(), 0)
  return math.max(0, w - bodyLeft - ns.Window.PAD - 4)
end

function MainWindow.Keys()
  return keys
end

function MainWindow.AltKeys()
  return altKeys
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
  local edges = {} -- each column's x and width, for clicks on a cell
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
      b.profs, b.edges = row.profs or false, edges
      b.recipeProfession = row.recipeProfession or false
      b.overSkill, b.hovered = nil, b:IsMouseOver() == true
      skillLight(b, nil)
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
      edges[c] = edges[c] or { x, w }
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

-- Sizes saved by the old auto-fitting window can be too small for it, so
-- those start over.

local function build()
  local store = settings().window
  if store.size and ((store.size[1] or 0) < MIN[1] or (store.size[2] or 0) < MIN[2]) then
    store.size = nil
  end
  win = ns.Window.New({
    name = "EmberkeepMainWindow",
    title = "Emberkeep",
    store = store,
    defaultPoint = { "CENTER", "CENTER", 0, 80 },
    defaultSize = SIZE,
    bounds = { MIN[1], MIN[2], 1600, 1100 },
    isLocked = function()
      return settings().locked
    end,
    onResize = function()
      if win and win.frame:IsShown() then
        MainWindow.Render()
      end
    end,
    onTheme = function()
      ns.CharacterView.ApplyTheme()
      if tabs[1] then
        paintTabs()
      end
    end,
  })
  MainWindow.ApplySettings()
  -- The status line along the bottom, left of the size grip.
  win.footer = win.frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  win.footer:SetPoint("BOTTOMLEFT", win.frame, "BOTTOMLEFT", ns.Window.PAD + 2, 7)
  win.footer:SetPoint("BOTTOMRIGHT", win.frame, "BOTTOMRIGHT", -24, 7)
  win.footer:SetJustifyH("LEFT")
  win.footer:SetWordWrap(false)
  tinsert(UISpecialFrames, "EmberkeepMainWindow") -- Esc closes it
  win.frame:Hide()
  for _, focus in ipairs(focuses) do
    if focus.key == settings().focus then
      active = focus
    end
  end
  lastFocus[areaOf(active)] = active
  buildTabs()
  buildSearchBox()
  buildSide()
end

local function render()
  local grid, right = active.build(ns.db, ns.Game.Now())
  win:UpdateGrip()
  win:SetRightText(right)
  paintTabs()
  placeSearchBox()
  local left = placeSide()
  placeBody(left)
  layout(grid)
  -- A focus with a view draws it in place of the table.
  for _, name in ipairs(VIEWS) do
    if active.view ~= name then
      ns[name].Hide()
    end
  end
  if active.view then
    -- The empty table above leaves nothing to scroll, so its bars hide.
    win.scroll:Hide()
    ns[active.view].Show(win, left, BODY_TOP, FOOT_H + 4)
    win.footer:SetText(ns[active.view].Footer())
  else
    win.scroll:Show()
    win.footer:SetText(active.footer or "")
  end
  win:UpdateScrollBars()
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

-- Theme, opacity, scale and lock from the options page.
function MainWindow.ApplySettings()
  if not win then
    return
  end
  ns.Window.SetOpacity(settings().opacity)
  ns.Window.SetTheme(settings().theme)
  if ns.XpBarUI then
    ns.XpBarUI.Apply() -- the XP bar's fill follows the scheme too
  end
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

-- Opens the window on the Character tab showing one alt, and on one of
-- the lists beside their gear ("bags", "bank", "mail") if given.
function MainWindow.ShowCharacter(key, tab)
  if not (key and ns.db.characters[key]) then
    return
  end
  if not win then
    build()
  end
  ns.CharacterView.Select(key, tab)
  setFocus(CHARACTER)
  if not win.frame:IsShown() then
    win.frame:Show()
  end
end

-- Opens the window on one alt's recipes in a profession (keys as in
-- c.professions.skills), with a way back to what was showing.
function MainWindow.ShowRecipes(key, profession)
  if not (key and profession and ns.db.characters[key]) then
    return
  end
  local from = cameFrom
  if not MainWindow.IsShown() then
    from = nil
  elseif active ~= RECIPES then
    from = active
  end
  if not win then
    build()
  end
  ns.RecipesView.Select(key, profession)
  setFocus(RECIPES, from)
  if not win.frame:IsShown() then
    win.frame:Show()
  end
end

-- What a back button says ("Cooldowns"), or nil when there's nowhere to go back to.
function MainWindow.CameFrom()
  return cameFrom and cameFrom.title
end

function MainWindow.GoBack()
  if cameFrom then
    setFocus(cameFrom)
  end
end

-- Opens the window on one focus ("legacy", "overview", ...).
function MainWindow.ShowFocus(key)
  if not win then
    build()
  end
  for _, focus in ipairs(focuses) do
    if focus.key == key then
      if focus.onPick then
        focus.onPick()
      end
      setFocus(focus)
    end
  end
  if not win.frame:IsShown() then
    win.frame:Show()
  end
end

-- The game's Character window button: opens the Character tab on this alt,
-- or closes the window when it's already showing them.
function MainWindow.ShowAlt(key)
  if not (key and ns.db.characters[key]) then
    return
  end
  if MainWindow.IsShown() and ns.CharacterView.Key() == key then
    return MainWindow.Toggle()
  end
  MainWindow.ShowCharacter(key)
end

-- Opens the window on the Search tab with this text in the box (/emberkeep search).
function MainWindow.Search(text)
  if not win then
    build()
  end
  for _, focus in ipairs(focuses) do
    if focus.key == "search" then
      active = focus
      lastFocus.search = focus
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

-- For addons beside Emberkeep: add a tab, its sections and views. Call while
-- loading, before the window is first opened. Kept after Emberkeep_Farm was
-- dropped so a folder of it left over from 0.8.0 still loads without errors.
--   area: { key, title, icon }. Its focuses list down the left as sections.
--   focus: as the ones above, with area = that key; view = a name given to AddView.
--   view: { Show(window, left, top, bottom), Hide(), Footer() }
function MainWindow.AddArea(area)
  AREAS[#AREAS + 1] = { key = area.key, title = area.title, icon = area.icon }
  sectioned[area.key] = true
end

function MainWindow.AddFocus(focus)
  focuses[#focuses + 1] = focus
end

function MainWindow.AddView(name, view)
  ns[name] = view
  VIEWS[#VIEWS + 1] = name
end

-- True while the window is open on this focus.
function MainWindow.IsShowing(key)
  return win ~= nil and win.frame:IsShown() and active.key == key
end

EmberkeepAPI = {
  AddArea = MainWindow.AddArea,
  AddFocus = MainWindow.AddFocus,
  AddView = MainWindow.AddView,
  IsShowing = MainWindow.IsShowing,
  Render = MainWindow.RefreshIfShown,
  ShowFocus = MainWindow.ShowFocus,
}
