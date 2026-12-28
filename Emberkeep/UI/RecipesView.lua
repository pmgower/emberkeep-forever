-- RecipesView: the Professions tab's Recipes section, one alt's recipes in one
-- profession. Along the top: a way back to where it was opened from, a button
-- per profession of the alt's, and a search box. Then the recipes by category
-- (click a category to fold it), and beside them the picked recipe: its
-- cooldown, its reagents and who else knows it. The alts who share the
-- profession list under the sections, on the left (Side).
local _, ns = ...
local RecipesView = {}
ns.RecipesView = RecipesView

local ROW_H, BAR_H, GAP, SEARCH_W = 18, 22, 6, 150
-- The details panel's share of the width, and its bounds.
local DETAIL_SHARE, DETAIL_MIN, DETAIL_MAX = 0.42, 200, 320
local MAX_ALTS = 5 -- past this, "+N more": the panel fits the smallest window
local DIM, GOLD, GREEN = "|cff8f98a5", "|cffffd100", "|cff40c040"
local WHITE_RGB, DIM_RGB, GOLD_RGB = { 0.92, 0.92, 0.95 }, { 0.56, 0.6, 0.65 }, { 1, 0.82, 0 }
local GREEN_RGB, RED_RGB, PURPLE_RGB = { 0.25, 0.75, 0.25 }, { 1, 0.35, 0.35 }, { 0.67, 0.59, 0.85 }
local WHITE = "Interface\\Buttons\\WHITE8x8"
-- The game's skill-up colours: orange, yellow, green, grey.
local DIFFICULTY = {
  [0] = { 1, 0.5, 0.25 },
  [1] = { 1, 1, 0 },
  [2] = { 0.25, 0.75, 0.25 },
  [3] = { 0.5, 0.5, 0.5 },
}
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

local win, view, head, list, detail
local rows, lines, chips = {}, {}, {}
local shownKey, shownProfession, picked
local search = ""
local folded = {} -- category names folded away, this session

local function num(v, default)
  return ns.Window.Num(v, default)
end

local function nameOf(key)
  return ns.CooldownsView.NameOf(key)
end

local function text(parent, font, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  fs:SetJustifyH(justify or "LEFT")
  fs:SetWordWrap(false)
  return fs
end

-- Who and what is shown ------------------------------------------------------

-- Falls back to the alt you're on, then to any with a profession that has
-- recipes, and to the alt's first such profession.
local function settle()
  local chars = ns.db.characters
  local function first(key)
    local c = key and chars[key]
    return c and ns.Recipes.ProfessionsOf(c, ns.Professions)[1]
  end
  if not chars[shownKey or ""] then
    shownKey, shownProfession = nil, nil
    local current = ns.Game.CurrentKey()
    if first(current) then
      shownKey = current
    end
    for _, key in ipairs(shownKey and {} or ns.Roster.Keys(chars)) do
      if first(key) then
        shownKey = key
        break
      end
    end
  end
  if shownKey and not shownProfession then
    shownProfession = first(shownKey) and first(shownKey).key
  end
  return shownKey and chars[shownKey]
end

-- What it shows next, before the window draws it.
function RecipesView.Select(key, profession)
  if key ~= shownKey or profession ~= shownProfession then
    if profession ~= shownProfession then
      search, picked = "", nil
      if head then
        head.search:SetText("")
      end
    end
    if list then
      list:SetVerticalScroll(0)
    end
  end
  shownKey, shownProfession = key, profession
end

function RecipesView.Shown()
  return shownKey, shownProfession
end

local function professionName(c)
  local skill = c.professions and c.professions.skills and c.professions.skills[shownProfession]
  return skill and skill.name or shownProfession
end

function RecipesView.RightText()
  local c = settle()
  local saved = c and c.recipes and c.recipes[shownProfession]
  return saved and ("read " .. ns.Format.Ago(saved.at, ns.Game.Now())) or ""
end

-- The alts with the profession shown, for the list on the left.
function RecipesView.Side()
  local c = settle()
  if not (c and shownProfession) then
    return {}
  end
  local now = ns.Game.Now()
  local entries = { { head = "Alts with " .. professionName(c) } }
  for _, key in ipairs(ns.Roster.Keys(ns.db.characters)) do
    local each = ns.db.characters[key]
    local skill = each.professions and each.professions.skills and each.professions.skills[shownProfession]
    if skill or key == shownKey then
      entries[#entries + 1] = {
        key = key,
        text = nameOf(key),
        badge = ns.CooldownsView.Clock((ns.Cooldowns.Marker(each, shownProfession, now)), 0),
        note = skill and tostring(skill.skill) or "",
        selected = key == shownKey,
        onClick = function(self, button)
          if button == "RightButton" then
            return ns.MainWindow.RowMenu(self)
          end
          ns.MainWindow.ShowRecipes(key, shownProfession)
        end,
      }
    end
  end
  return entries
end

-- Words -----------------------------------------------------------------------

-- The count at the end of a recipe's row: how many it can make, or nothing.
function RecipesView.CountText(r)
  if (r.withBank or 0) <= 0 then
    return ""
  end
  local words = r.fromBags > 0 and (GREEN .. r.fromBags .. "|r") or (DIM .. "0|r")
  if r.withBank > r.fromBags then
    words = words .. DIM .. " +" .. (r.withBank - r.fromBags) .. " bank|r"
  end
  return words
end

-- What the page says when there's no list to show.
local function emptyText(v, c)
  if not c then
    return "No recipes yet\n\n"
      .. DIM
      .. "None of your alts has a profession with recipes that Emberkeep has read.|r"
  end
  local name, profession = ns.Roster.DisplayName(c, ns.db.settings.hideSurnames), professionName(c)
  if v.state == "none" then
    return profession .. " has no recipes to show."
  elseif v.state == "unread" then
    return "Recipes not read yet\n\n"
      .. DIM
      .. ("Log in on " .. name .. " and open " .. profession .. " once. Emberkeep saves the recipes then,")
      .. (" and adds new ones as " .. name .. " learns them.|r")
  elseif v.total > 0 then
    return DIM .. "No recipes match the search.|r"
  end
  return DIM .. "No recipes.|r"
end

-- The lines the list shows: a header per category, its recipes unless folded.
-- A timer the category's recipes share goes on its header, not on each one.
local function listLines(v, c, now)
  local out = {}
  for _, cat in ipairs(v.categories) do
    local closed = folded[cat.name] and search == ""
    local line = { category = cat.name, count = #cat.recipes, closed = closed }
    out[#out + 1] = line
    for _, r in ipairs(cat.recipes) do
      r.cooldown = ns.Cooldowns.Recipe(c, r.id, now)
      if r.cooldown and r.cooldown.shared then
        line.timer = r.cooldown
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

-- The details panel's lines: { left, right, rgb, rightRgb, gap = space above,
-- wrap, item = shown on hover, alt = opened by a click }.
local function detailLines(r, c, now)
  local out = {}
  local function add(line)
    out[#out + 1] = line
    return line
  end
  local cd = r.cooldown
  if cd then
    if cd.seconds then
      add({ left = ns.Cooldowns.Length(cd.seconds), rgb = DIM_RGB })
    end
    if cd.left then
      local at = ns.Cooldowns.When(cd.readyAt, now, ns.Game.Date)
      add({ left = "Ready in " .. ns.Format.Duration(cd.left) .. " (" .. at .. ")", rgb = PURPLE_RGB })
    else
      add({ left = "Ready", rgb = ns.CooldownsView.GREEN_RGB })
    end
    if cd.shared then
      local note = "Shared with the other transmutes, except Iron to Gold and Mithril to Truesilver"
      add({ left = note, rgb = DIM_RGB, wrap = true })
    end
  end
  add({ left = "Reagents, in bags and bank", rgb = GOLD_RGB, gap = 10 })
  if r.reagents then
    local have = ns.Recipes.Have(c)
    for _, g in ipairs(r.reagents) do
      local got = (have.bags[g.item] or 0) + (have.bank[g.item] or 0)
      local rightRgb = got >= g.count and GREEN_RGB or RED_RGB
      local name = ns.Items.Name(g.item) or ("Item " .. g.item)
      add({ left = name, right = got .. "/" .. g.count, rightRgb = rightRgb, item = g.item })
    end
    if (r.withBank or 0) > 0 then
      local words = "Can make " .. r.fromBags .. " from the bags"
      if r.withBank > r.fromBags then
        words = words .. ", " .. r.withBank .. " with the bank"
      end
      add({ left = words, rgb = GREEN_RGB, wrap = true })
    end
  else
    local words = "Open " .. professionName(c) .. " again on this alt to save them"
    add({ left = words, rgb = DIM_RGB, wrap = true })
  end
  add({ left = "Also known by", rgb = GOLD_RGB, gap = 10 })
  local chars = ns.db.characters
  local others = ns.Recipes.AlsoKnownBy(chars, ns.Roster.Keys(chars), r.id, shownProfession, shownKey)
  for i = 1, math.min(MAX_ALTS, #others) do
    local other = chars[others[i]]
    local theirs = ns.Cooldowns.Recipe(other, r.id, now)
    local saved = other.recipes[shownProfession].list[r.id]
    local fromBags, withBank = ns.Recipes.Craftable(saved, ns.Recipes.Have(other))
    local right = theirs and ns.CooldownsView.Status(theirs)
      or RecipesView.CountText({ fromBags = fromBags, withBank = withBank })
    add({ left = nameOf(others[i]), right = right, alt = others[i] })
  end
  if #others == 0 then
    add({ left = "None of your other alts", rgb = DIM_RGB })
  elseif #others > MAX_ALTS then
    add({ left = "+" .. (#others - MAX_ALTS) .. " more", rgb = DIM_RGB })
  end
  return out
end

-- Building --------------------------------------------------------------------

local function hideTooltip()
  GameTooltip:Hide()
end

-- The game's own tooltip for what a recipe makes, or for the recipe itself.
local function gameTooltip(owner, item, spell)
  GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
  local ok
  if item then
    ok = GameTooltip.SetHyperlink and pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. item)
  elseif spell then
    ok = GameTooltip.SetSpellByID and pcall(GameTooltip.SetSpellByID, GameTooltip, spell)
  end
  if ok then
    GameTooltip:Show()
  else
    GameTooltip:Hide()
  end
end

local function button(parent, onClick)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetHeight(BAR_H)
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

local function setButton(b, words, on)
  b.label:SetText(words)
  b:SetWidth(math.ceil(num(b.label:GetStringWidth(), 40)) + 18)
  local e = ns.Window.Current().accent or ns.Window.Current().edge
  if b.SetBackdropColor then
    b:SetBackdropColor(e[1], e[2], e[3], on and 0.22 or 0.06)
    b:SetBackdropBorderColor(e[1], e[2], e[3], on and 1 or 0.35)
  end
end

local function chip(i)
  local b = chips[i]
  if not b then
    b = button(head, function(self)
      ns.MainWindow.ShowRecipes(shownKey, self.profession)
    end)
    chips[i] = b
  end
  return b
end

local function row(i)
  local b = rows[i]
  if b then
    return b
  end
  b = CreateFrame("Button", nil, list.content)
  b:SetHeight(ROW_H)
  b.mark = b:CreateTexture(nil, "BACKGROUND")
  b.mark:SetAllPoints()
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  win:AddHighlight(hl)
  b.dot = b:CreateTexture(nil, "ARTWORK")
  b.dot:SetSize(6, 6)
  b.dot:SetPoint("LEFT", 14, 0)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(14, 14)
  b.icon:SetPoint("LEFT", 26, 0)
  b.count = text(b, nil, "RIGHT")
  b.count:SetPoint("RIGHT", -6, 0)
  b.label = text(b)
  b:SetScript("OnClick", function(self)
    if self.category then
      folded[self.category] = not folded[self.category] or nil
    elseif self.recipe then
      picked = self.recipe.id
    end
    RecipesView.Refresh()
  end)
  win:ForwardDrag(b)
  rows[i] = b
  return b
end

local function detailLine(i)
  local b = lines[i]
  if b then
    return b
  end
  b = CreateFrame("Button", nil, detail)
  b.left, b.right = text(b), text(b, nil, "RIGHT")
  b.left:SetPoint("TOPLEFT", 0, -2)
  b.right:SetPoint("TOPRIGHT", 0, -2)
  -- Only an alt's line lights up: a click opens their recipes.
  b.light = b:CreateTexture(nil, "HIGHLIGHT")
  b.light:SetAllPoints()
  b.light:SetColorTexture(1, 1, 1, 0.08)
  b:SetScript("OnClick", function(self)
    if self.line.alt then
      ns.MainWindow.ShowRecipes(self.line.alt, shownProfession)
    end
  end)
  b:SetScript("OnEnter", function(self)
    if self.line.item then
      gameTooltip(self, self.line.item)
    end
  end)
  b:SetScript("OnLeave", hideTooltip)
  win:ForwardDrag(b)
  lines[i] = b
  return b
end

local function buildSearch()
  local box = CreateFrame("EditBox", "EmberkeepRecipesSearch", head, "SearchBoxTemplate")
  box:SetSize(SEARCH_W, BAR_H - 2)
  box:SetAutoFocus(false)
  box:SetPoint("TOPRIGHT", 0, -1)
  local inherited = box:GetScript("OnTextChanged") -- the template's clear button
  box:SetScript("OnTextChanged", function(self, typed)
    if type(inherited) == "function" then
      inherited(self, typed)
    end
    local words = self:GetText() or ""
    if words ~= search then
      search = words
      RecipesView.Refresh()
    end
  end)
  box:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
  end)
  return box
end

local function scrollTo(y)
  local max = math.max(0, num(list.content:GetHeight(), 0) - num(list:GetHeight(), 0))
  list:SetVerticalScroll(math.max(0, math.min(max, y)))
end

local function build(window)
  win = window
  view = CreateFrame("Frame", nil, win.frame)
  view:SetFrameLevel((win.frame:GetFrameLevel() or 1) + 5)
  win:ForwardDrag(view)
  head = CreateFrame("Frame", nil, view)
  head:SetPoint("TOPLEFT")
  head:SetPoint("TOPRIGHT")
  win:ForwardDrag(head)
  head.back = button(head, function()
    ns.MainWindow.GoBack()
  end)
  head.name = text(head, "GameFontNormalLarge")
  head.search = buildSearch()
  head.line = head:CreateTexture(nil, "ARTWORK")
  head.line:SetPoint("BOTTOMLEFT")
  head.line:SetPoint("BOTTOMRIGHT")
  head.line:SetHeight(1)

  detail = CreateFrame("Frame", nil, view)
  detail.edge = detail:CreateTexture(nil, "ARTWORK")
  detail.edge:SetPoint("TOPLEFT", -10, 0)
  detail.edge:SetPoint("BOTTOMLEFT", -10, 0)
  detail.edge:SetWidth(1)
  detail.top = CreateFrame("Button", nil, detail)
  detail.top:SetPoint("TOPLEFT", 0, -6)
  detail.top:SetPoint("TOPRIGHT", 0, -6)
  detail.top:SetHeight(28)
  detail.top.icon = detail.top:CreateTexture(nil, "ARTWORK")
  detail.top.icon:SetSize(26, 26)
  detail.top.icon:SetPoint("LEFT")
  detail.top.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  detail.top.name = text(detail.top, "GameFontHighlight")
  detail.top.name:SetPoint("LEFT", detail.top.icon, "RIGHT", 8, 0)
  detail.top.name:SetPoint("RIGHT")
  detail.top.name:SetWordWrap(true)
  if detail.top.name.SetMaxLines then
    detail.top.name:SetMaxLines(2)
  end
  detail.top:SetScript("OnEnter", function(self)
    if self.recipe then
      gameTooltip(self, self.recipe.item, self.recipe.id)
    end
  end)
  detail.top:SetScript("OnLeave", hideTooltip)
  win:ForwardDrag(detail.top)
  win:ForwardDrag(detail)

  list = CreateFrame("ScrollFrame", nil, view)
  list.content = CreateFrame("Frame", nil, list)
  list.content:SetSize(10, 10)
  list:SetScrollChild(list.content)
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(s, delta)
    scrollTo(num(s:GetVerticalScroll(), 0) - delta * ROW_H * 3)
  end)
  view.message = text(view)
  view.message:SetWordWrap(true)
  view.message:SetSpacing(3)
  -- For the tests.
  RecipesView.parts = { head = head, rows = rows, lines = lines, chips = chips, detail = detail, view = view }
end

-- Drawing ---------------------------------------------------------------------

-- Lays the top bar out left to right; profession buttons that don't fit
-- before the search box go on the next line. Returns its height.
local function drawHead(c, width)
  local from = ns.MainWindow.CameFrom()
  local x, y = 0, 0
  head.back:SetShown(from ~= nil)
  if from then
    setButton(head.back, "< " .. from)
    head.back:ClearAllPoints()
    head.back:SetPoint("TOPLEFT", 0, 0)
    x = num(head.back:GetWidth(), 60) + 8
  end
  head.name:SetText(c and nameOf(shownKey) or "")
  head.name:ClearAllPoints()
  head.name:SetPoint("TOPLEFT", x, -3)
  x = x + num(head.name:GetStringWidth(), 60) + 12
  local used, edge = 0, width - SEARCH_W - 12
  for _, p in ipairs(c and ns.Recipes.ProfessionsOf(c, ns.Professions) or {}) do
    used = used + 1
    local b = chip(used)
    b.profession = p.key
    setButton(b, p.skill.name .. " " .. DIM .. ns.Professions.Text(p.skill) .. "|r", p.key == shownProfession)
    local w = num(b:GetWidth(), 80)
    if x > 0 and x + w > edge then
      x, y, edge = 0, y + BAR_H + 4, width
    end
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", x, -y)
    b:Show()
    x = x + w + 4
  end
  for i = used + 1, #chips do
    chips[i]:Hide()
  end
  local e = ns.Window.Current().edge
  head.line:SetColorTexture(e[1], e[2], e[3], 0.35)
  head:SetHeight(y + BAR_H + 7)
  return y + BAR_H + 7
end

local function drawDetail(r, c, width, now)
  local e = ns.Window.Current().edge
  detail.edge:SetColorTexture(e[1], e[2], e[3], 0.35)
  detail.top.recipe = r
  detail.top.icon:SetTexture(r.icon or QUESTION)
  detail.top.name:SetText(r.name)
  local y, used = 40, 0
  for i, line in ipairs(detailLines(r, c, now)) do
    used = i
    local b = detailLine(i)
    b.line = line
    y = y + (line.gap or 0)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", 0, -y)
    b:SetWidth(width)
    b.right:SetText(line.right or "")
    local rightRgb = line.rightRgb or WHITE_RGB
    b.right:SetTextColor(rightRgb[1], rightRgb[2], rightRgb[3])
    local rgb = line.rgb or WHITE_RGB
    b.left:SetTextColor(rgb[1], rgb[2], rgb[3])
    b.left:SetWordWrap(line.wrap == true)
    b.left:SetWidth(math.max(1, width - (line.right and num(b.right:GetStringWidth(), 30) + 8 or 0)))
    b.left:SetText(line.left)
    local height = line.wrap and math.max(16, num(b.left:GetStringHeight(), 12) + 4) or 16
    b.light:SetShown(line.alt ~= nil)
    b:SetHeight(height)
    b:Show()
    y = y + height
  end
  for i = used + 1, #lines do
    lines[i]:Hide()
  end
end

local function drawRow(b, line)
  b.category, b.recipe = line.category or false, line.recipe or false
  b.label:ClearAllPoints()
  local a = ns.Window.Current().accent or ns.Window.Current().edge
  local on = line.recipe and line.recipe.id == picked
  b.mark:SetColorTexture(a[1], a[2], a[3], on and 0.2 or 0)
  if line.category then
    b.dot:Hide()
    b.icon:Hide()
    local timer = line.timer
    local clock = timer and (ns.CooldownsView.Clock(timer.state, 0) .. " " .. ns.CooldownsView.Status(timer))
    b.count:SetText(clock and (clock .. DIM .. ", shared|r") or "")
    b.label:SetPoint("LEFT", 4, 0)
    local sign = line.closed and "+ " or "- "
    b.label:SetText(GOLD .. sign .. line.category .. "|r " .. DIM .. line.count .. "|r")
  else
    local r = line.recipe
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
    local count = RecipesView.CountText(r)
    b.count:SetText(own .. ((own ~= "" and count ~= "") and "  " or "") .. count)
  end
  local countWidth = num(b.count:GetStringWidth(), 0)
  b.label:SetPoint("RIGHT", -(countWidth > 0 and countWidth + 12 or 4), 0)
end

function RecipesView.Refresh()
  if not (view and view:IsShown()) then
    return
  end
  local c, now = settle(), ns.Game.Now()
  local width = num(view:GetWidth(), 680)
  local top = drawHead(c, width)
  local v = c and ns.Recipes.View(c, shownProfession, search)
  local any = v ~= nil and v.shown > 0
  head.search:SetShown(v ~= nil and v.state == "list")
  view.message:SetShown(not any)
  list:SetShown(any)
  detail:SetShown(any)
  if not any then
    view.message:ClearAllPoints()
    view.message:SetPoint("TOPLEFT", 6, -top - 8)
    view.message:SetWidth(math.max(1, math.min(460, width - 12)))
    view.message:SetText(emptyText(v, c))
    return
  end
  -- The picked recipe, or the first on screen when this alt doesn't know it.
  local shown, first, pick = listLines(v, c, now), nil, nil
  for _, cat in ipairs(v.categories) do
    for _, r in ipairs(cat.recipes) do
      first = first or r
      pick = r.id == picked and r or pick
    end
  end
  for _, line in ipairs(shown) do
    if line.recipe then
      first = line.recipe
      break
    end
  end
  pick = pick or first
  picked = pick.id

  local detailW = math.max(DETAIL_MIN, math.min(DETAIL_MAX, math.floor(width * DETAIL_SHARE)))
  local listW = width - detailW - 20
  list:ClearAllPoints()
  list:SetPoint("TOPLEFT", 0, -top - GAP)
  list:SetPoint("BOTTOMLEFT")
  list:SetWidth(listW)
  detail:ClearAllPoints()
  detail:SetPoint("TOPRIGHT", 0, -top)
  detail:SetPoint("BOTTOMRIGHT")
  detail:SetWidth(detailW)
  for i, line in ipairs(shown) do
    local b = row(i)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", list.content, "TOPLEFT", 0, -(i - 1) * ROW_H)
    b:SetWidth(listW)
    drawRow(b, line)
    b:Show()
  end
  for i = #shown + 1, #rows do
    rows[i]:Hide()
  end
  list.content:SetSize(listW, #shown * ROW_H + 4)
  scrollTo(num(list:GetVerticalScroll(), 0))
  drawDetail(pick, c, detailW, now)
end

-- What MainWindow calls -------------------------------------------------------

function RecipesView.Show(window, left, top, bottom)
  if not view then
    build(window)
  end
  view:ClearAllPoints()
  view:SetPoint("TOPLEFT", win.frame, "TOPLEFT", left, -top)
  view:SetPoint("BOTTOMRIGHT", win.frame, "BOTTOMRIGHT", -ns.Window.PAD, bottom)
  view:Show()
  RecipesView.Refresh()
end

function RecipesView.Hide()
  if view then
    view:Hide()
  end
end

function RecipesView.Footer()
  return "Click a recipe to see what it needs and who else knows it"
end

return RecipesView
