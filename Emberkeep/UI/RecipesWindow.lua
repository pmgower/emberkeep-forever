-- RecipesWindow: one character's recipes in one profession, opened by
-- clicking a skill on the Professions tab or a profession on the alt card.
-- A search box under the title bar, then the recipes by category (click a
-- category to fold it), each with its colour for the character when last
-- read. Same themed frame as the main window (UI/Window.lua).
local _, ns = ...
local RecipesWindow = {}
ns.RecipesWindow = RecipesWindow

local ROW_H, SEARCH_H = 18, 24
local DIM, GOLD, GREEN = "|cff8f98a5", "|cffffd100", "|cff40c040"
-- The game's skill-up colours: orange, yellow, green, grey.
local DIFFICULTY = {
  [0] = { 1, 0.5, 0.25 },
  [1] = { 1, 1, 0 },
  [2] = { 0.25, 0.75, 0.25 },
  [3] = { 0.5, 0.5, 0.5 },
}
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

local win, searchBox, message
local rows = {}
local shownKey, shownProfession
local have -- what the shown character has, by item id (Recipes.Have)
local search = ""
local folded = {} -- category names folded away, this session

local function classColored(name, classFile)
  local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if c and c.colorStr then
    return "|c" .. c.colorStr .. name .. "|r"
  end
  return name
end

-- Under the recipe's own tooltip: how long its cooldown is, and when it's ready.
local function addCooldown(tooltip, r)
  local cd = r.cooldown
  if not cd then
    return
  end
  if cd.seconds then
    tooltip:AddLine(ns.Cooldowns.Length(cd.seconds), 0.79, 0.81, 0.84)
  end
  if cd.left then
    local at = ns.Cooldowns.When(cd.readyAt, ns.Game.Now(), ns.Game.Date)
    tooltip:AddLine("Ready in " .. ns.Format.Duration(cd.left) .. " (" .. at .. ")", 0.67, 0.59, 0.85)
  else
    tooltip:AddLine("Ready", 0.55, 0.8, 0.61)
  end
  if cd.shared then
    local note = "Shared with the other transmutes, except Iron to Gold and Mithril to Truesilver"
    tooltip:AddLine(note, 0.56, 0.6, 0.65, true)
  end
end

local function recipeTooltip(self)
  if not self.recipe then
    return
  end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  -- A recipe is a spell: its tooltip says what it makes. Not every client
  -- can show one for a recipe this character doesn't know.
  local ok = GameTooltip.SetSpellByID and pcall(GameTooltip.SetSpellByID, GameTooltip, self.recipe.id)
  if not ok then
    GameTooltip:AddLine(self.recipe.name)
  end
  addCooldown(GameTooltip, self.recipe)
  RecipesWindow.AddReagents(GameTooltip, self.recipe)
  GameTooltip:Show()
end

-- Under that: each reagent with how many the character
-- has of what it needs, then how many they can make.
function RecipesWindow.AddReagents(tooltip, r)
  if not (r.reagents and have) then
    return
  end
  tooltip:AddLine(" ")
  tooltip:AddLine("Reagents, in bags and bank")
  for _, g in ipairs(r.reagents) do
    local got = (have.bags[g.item] or 0) + (have.bank[g.item] or 0)
    local name = ns.Items.Name(g.item) or ("Item " .. g.item)
    local enough = got >= g.count
    local count = got .. "/" .. g.count
    tooltip:AddDoubleLine(
      name,
      count,
      1,
      1,
      1,
      enough and 0.25 or 1,
      enough and 0.75 or 0.35,
      enough and 0.25 or 0.35
    )
  end
  if (r.withBank or 0) > 0 then
    local text = "Can make " .. r.fromBags .. " from the bags"
    if r.withBank > r.fromBags then
      text = text .. ", " .. r.withBank .. " with the bank"
    end
    tooltip:AddLine(text, 0.25, 0.75, 0.25)
  end
end

-- The count at the end of a recipe's row: how many it can make, or nothing.
function RecipesWindow.CountText(r)
  if (r.withBank or 0) <= 0 then
    return ""
  end
  local text = r.fromBags > 0 and (GREEN .. r.fromBags .. "|r") or (DIM .. "0|r")
  if r.withBank > r.fromBags then
    text = text .. DIM .. " +" .. (r.withBank - r.fromBags) .. " bank|r"
  end
  return text
end

local function hideTooltip()
  GameTooltip:Hide()
end

local function row(i)
  local b = rows[i]
  if not b then
    b = CreateFrame("Button", nil, win.content)
    b:SetHeight(ROW_H)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    win:AddHighlight(hl)
    b.dot = b:CreateTexture(nil, "ARTWORK")
    b.dot:SetSize(6, 6)
    b.dot:SetPoint("LEFT", 14, 0)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(14, 14)
    b.icon:SetPoint("LEFT", 26, 0)
    b.count = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.count:SetPoint("RIGHT", -6, 0)
    b.count:SetJustifyH("RIGHT")
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.label:SetJustifyH("LEFT")
    b.label:SetWordWrap(false)
    b:SetScript("OnClick", function(self)
      if self.category then
        folded[self.category] = not folded[self.category] or nil
        RecipesWindow.Refresh()
      end
    end)
    b:SetScript("OnEnter", recipeTooltip)
    b:SetScript("OnLeave", hideTooltip)
    win:ForwardDrag(b)
    rows[i] = b
  end
  return b
end

local function build()
  win = ns.Window.New({
    name = "EmberkeepRecipes",
    title = "Recipes",
    store = {},
    defaultPoint = { "CENTER", "CENTER", 260, 40 },
    defaultSize = { 340, 440 },
    bounds = { 260, 200, 700, 900 },
    onResize = function()
      RecipesWindow.Refresh()
    end,
  })
  local f = win.frame
  f:SetFrameStrata("HIGH")
  tinsert(UISpecialFrames, "EmberkeepRecipes") -- Esc closes it
  -- The search box sits under the title bar, above the scrolling list.
  searchBox = CreateFrame("EditBox", "EmberkeepRecipesSearch", f, "SearchBoxTemplate")
  searchBox:SetHeight(SEARCH_H - 4)
  searchBox:SetAutoFocus(false)
  searchBox:SetPoint("TOPLEFT", f, "TOPLEFT", ns.Window.PAD + 6, -(ns.Window.HEADER_H + 4))
  searchBox:SetPoint("TOPRIGHT", f, "TOPRIGHT", -ns.Window.PAD, -(ns.Window.HEADER_H + 4))
  local inherited = searchBox:GetScript("OnTextChanged") -- the template's clear button
  searchBox:SetScript("OnTextChanged", function(self, typed)
    if type(inherited) == "function" then
      inherited(self, typed)
    end
    local text = self:GetText() or ""
    if text ~= search then
      search = text
      RecipesWindow.Refresh()
    end
  end)
  searchBox:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
  end)
  win.scroll:SetPoint("TOPLEFT", ns.Window.PAD, -(ns.Window.HEADER_H + 4 + SEARCH_H))
  message = win.content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  message:SetPoint("TOPLEFT", win.content, "TOPLEFT", 4, -6)
  message:SetJustifyH("LEFT")
  message:SetSpacing(3)
  f:Hide()
end

-- What the window says when there's no list to show.
local function emptyText(view, name, profession)
  if view.state == "none" then
    return profession .. " has no recipes to show."
  elseif view.state == "unread" then
    return "Recipes not read yet\n\n"
      .. DIM
      .. "Log in on "
      .. name
      .. " and open "
      .. profession
      .. " once.\nEmberkeep saves the recipes then, and adds\nnew ones as "
      .. name
      .. " learns them.|r"
  elseif view.total > 0 then
    return DIM .. "No recipes match the search.|r"
  end
  return DIM .. "No recipes.|r"
end

-- The lines the list shows: a header per category, its recipes unless folded.
-- A timer the category's recipes share goes on its header, not on each one.
local function lines(view, c, now)
  local out = {}
  for _, cat in ipairs(view.categories) do
    local closed = folded[cat.name] and search == ""
    local head = { category = cat.name, count = #cat.recipes, closed = closed }
    out[#out + 1] = head
    for _, r in ipairs(cat.recipes) do
      r.cooldown = ns.Cooldowns.Recipe(c, r.id, now)
      if r.cooldown and r.cooldown.shared then
        head.timer = r.cooldown
      end
    end
    if not closed then
      for _, r in ipairs(cat.recipes) do
        out[#out + 1] = { recipe = r }
      end
    end
  end
  return out
end

function RecipesWindow.Refresh()
  if not (win and win.frame:IsShown() and shownKey) then
    return
  end
  local c = ns.db.characters[shownKey]
  if not c then
    return win.frame:Hide()
  end
  local settings = ns.db.settings
  local name = ns.Roster.DisplayName(c, settings.hideSurnames)
  local skill = c.professions and c.professions.skills and c.professions.skills[shownProfession]
  local profession = skill and skill.name or shownProfession
  local title = classColored(name, c.classFile) .. "  " .. profession
  if skill then
    title = title .. "  " .. DIM .. ns.Professions.Text(skill) .. "|r"
  end
  win.titleText:SetText(title)
  have = ns.Recipes.Have(c)
  local view = ns.Recipes.View(c, shownProfession, search)
  win:SetRightText(view.at and ("read " .. ns.Format.Ago(view.at, ns.Game.Now())) or "")
  for _, b in pairs(rows) do
    b:Hide()
  end
  local width = win:ContentWidth() - 4
  if view.shown == 0 then
    searchBox:SetShown(view.state == "list")
    message:SetWidth(width - 8)
    message:SetText(emptyText(view, name, profession))
    message:Show()
    win.content:SetSize(width, 120)
    win:UpdateScrollBars()
    return
  end
  searchBox:Show()
  message:Hide()
  local y = 0
  for i, line in ipairs(lines(view, c, ns.Game.Now())) do
    local b = row(i)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", win.content, "TOPLEFT", 0, -y)
    b:SetWidth(width)
    b.label:ClearAllPoints()
    if line.category then
      b.category, b.recipe = line.category, false
      b.dot:Hide()
      b.icon:Hide()
      local timer = line.timer
      local clock = timer
        and (ns.CooldownsView.Clock(timer.state, 0) .. " " .. ns.CooldownsView.Status(timer))
      b.count:SetText(clock and (clock .. DIM .. ", shared|r") or "")
      b.label:SetPoint("LEFT", 4, 0)
      b.label:SetText(
        GOLD .. (line.closed and "+ " or "- ") .. line.category .. "|r " .. DIM .. line.count .. "|r"
      )
    else
      local r = line.recipe
      b.category, b.recipe = false, r
      local rgb = DIFFICULTY[r.difficulty]
      b.dot:SetShown(rgb ~= nil)
      if rgb then
        b.dot:SetColorTexture(rgb[1], rgb[2], rgb[3], 1)
      end
      b.icon:SetTexture(r.icon or QUESTION)
      b.icon:Show()
      b.label:SetPoint("LEFT", 46, 0)
      b.label:SetText(r.name)
      local own = r.cooldown and not r.cooldown.shared and ns.CooldownsView.Status(r.cooldown) or ""
      local count = RecipesWindow.CountText(r)
      b.count:SetText(own .. ((own ~= "" and count ~= "") and "  " or "") .. count)
    end
    local countWidth = b.count:GetStringWidth() or 0
    b.label:SetPoint("RIGHT", -(countWidth > 0 and countWidth + 12 or 4), 0)
    b:Show()
    y = y + ROW_H
  end
  win.content:SetSize(width, y + 4)
  win:UpdateScrollBars()
end

-- Opens the window on one character's profession (keys as in
-- c.professions.skills). Opening the one already shown closes it.
function RecipesWindow.Show(key, profession)
  if not (ns.db and key and profession and ns.db.characters[key]) then
    return false
  end
  if not win then
    build()
  end
  if win.frame:IsShown() and shownKey == key and shownProfession == profession then
    win.frame:Hide()
    return false
  end
  if shownKey ~= key or shownProfession ~= profession then
    search = ""
    searchBox:SetText("")
  end
  shownKey, shownProfession = key, profession
  win.frame:Show()
  RecipesWindow.Refresh()
  return true
end

-- Redraws after a read, when it shows that character.
function RecipesWindow.RefreshIfShowing(key)
  if win and win.frame:IsShown() and shownKey == key then
    RecipesWindow.Refresh()
  end
end

function RecipesWindow.IsShown()
  return win ~= nil and win.frame:IsShown()
end

-- What it shows, for tests.
function RecipesWindow.Shown()
  return shownKey, shownProfession
end

return RecipesWindow
