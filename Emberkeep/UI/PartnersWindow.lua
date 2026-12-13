-- PartnersWindow: each of your alts with its duo partner and two trio
-- partners (/emberkeep partners). Click a slot to choose who goes in it from
-- your friends list, guild or party; right-click a filled slot to empty it.
-- The chooser is a second window of the same theme.
local _, ns = ...
local PartnersWindow = {}
ns.PartnersWindow = PartnersWindow

local ROW_H, NAME_W, SLOT_W, GAP = 22, 150, 130, 6
local CHOICE_H, TOP_H = 18, 52
local DIM = "|cff8f98a5"
local GROUPS = { { key = "duo", label = "Duo" }, { key = "trio", label = "Trio" } }
local SOURCES = {
  { key = "all", label = "All" },
  { key = "friend", label = "Friends" },
  { key = "guild", label = "Guild" },
  { key = "party", label = "Party" },
}

local win, chooser
local rows, choiceRows = {}, {}
-- What the chooser is filling: { alt, group, index, level }.
local target
local filter = { text = "", source = "all", showOffline = true }

-- Friends report a localized class name only; find its class token.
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

-- "Holypally 24 · Jesus", or a dim "+ Choose" for an empty slot.
local function slotText(known, name)
  if not name then
    return DIM .. "+ Choose|r"
  end
  local e = ns.Partners.Info(known, name)
  local text = colored(e.name, classFileOf(e)) .. " " .. (e.level and tostring(e.level) or DIM .. "?|r")
  if e.owner then
    text = text .. DIM .. " · " .. e.owner .. "|r"
  end
  return text
end

local function newButton(parent, w)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, ROW_H - 2)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.label:SetPoint("LEFT", 4, 0)
  b.label:SetPoint("RIGHT", -4, 0)
  b.label:SetJustifyH("LEFT")
  b.label:SetWordWrap(false)
  return b, hl
end

local function slotClicked(self, button)
  if button == "RightButton" then
    ns.Partners.Set(ns.db.partners, self.alt, self.group, self.index, nil)
    return PartnersWindow.Refresh()
  end
  PartnersWindow.Choose(self.alt, self.group, self.index)
end

local function row(i)
  local r = rows[i]
  if r then
    return r
  end
  r = CreateFrame("Frame", nil, win.content)
  r:SetHeight(ROW_H)
  r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  r.name:SetPoint("LEFT", 4, 0)
  r.name:SetWidth(NAME_W - 8)
  r.name:SetJustifyH("LEFT")
  r.name:SetWordWrap(false)
  r.slots = {}
  local x = NAME_W
  for _, g in ipairs(GROUPS) do
    for index = 1, ns.Partners.SLOTS[g.key] do
      local b, hl = newButton(r, SLOT_W)
      win:AddHighlight(hl)
      b:SetPoint("LEFT", x, 0)
      b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      b:SetScript("OnClick", slotClicked)
      b.group, b.index = g.key, index
      r.slots[#r.slots + 1] = b
      x = x + SLOT_W + GAP
    end
  end
  win:ForwardDrag(r)
  rows[i] = r
  return r
end

local function build()
  ns.db.settings.partnersWindow = ns.db.settings.partnersWindow or {}
  win = ns.Window.New({
    name = "EmberkeepPartners",
    title = "Partners",
    store = ns.db.settings.partnersWindow,
    defaultPoint = { "CENTER", "CENTER", 0, 60 },
    defaultSize = { NAME_W + 3 * (SLOT_W + GAP) + 24, 300 },
    bounds = { 400, 160, 900, 900 },
    onResize = function()
      PartnersWindow.Refresh()
    end,
  })
  win.frame:SetFrameStrata("HIGH")
  tinsert(UISpecialFrames, "EmberkeepPartners")
  -- Column titles under the title bar.
  local f = win.frame
  local heads = { { "Your alt", 0 }, { "Duo partner", NAME_W }, { "Trio partners", NAME_W + SLOT_W + GAP } }
  for _, h in ipairs(heads) do
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    t:SetPoint("TOPLEFT", ns.Window.PAD + 4 + h[2], -(ns.Window.HEADER_H + 6))
    t:SetText(h[1])
  end
  win.scroll:SetPoint("TOPLEFT", ns.Window.PAD, -(ns.Window.HEADER_H + 22))
  win:SetRightText("right-click a slot to empty it")
  f:Hide()
end

function PartnersWindow.Refresh()
  if not (win and win.frame:IsShown()) then
    return
  end
  local known = ns.Partners.Known(ns.db)
  local alts = ns.Roster.Characters(ns.db.characters)
  local hide = ns.db.settings.hideSurnames
  for _, r in pairs(rows) do
    r:Hide()
  end
  local width = win:ContentWidth() - 4
  for i, c in ipairs(alts) do
    local r = row(i)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", win.content, "TOPLEFT", 0, -(i - 1) * ROW_H)
    r:SetWidth(width)
    r.name:SetText(
      colored(ns.Roster.DisplayName(c, hide), c.classFile) .. " " .. DIM .. (c.level or "?") .. "|r"
    )
    local picks = ns.Partners.For(ns.db.partners, c.key)
    for _, b in ipairs(r.slots) do
      b.alt, b.level = c.key, c.level
      b.label:SetText(slotText(known, picks[b.group][b.index]))
    end
    r:Show()
  end
  win.content:SetSize(width, #alts * ROW_H + 4)
  win:UpdateScrollBars()
end

function PartnersWindow.RefreshIfShown()
  PartnersWindow.Refresh()
  PartnersWindow.RefreshChooser()
end

function PartnersWindow.Toggle()
  if not ns.db then
    return false
  end
  if not win then
    build()
  end
  if win.frame:IsShown() then
    win.frame:Hide()
    if chooser then
      chooser.frame:Hide()
    end
    return false
  end
  win.frame:Show()
  PartnersWindow.Refresh()
  return true
end

function PartnersWindow.IsShown()
  return win ~= nil and win.frame:IsShown()
end

-- The chooser -------------------------------------------------------------

local function pick(name)
  if not (target and name and name ~= "") then
    return
  end
  ns.Partners.Set(ns.db.partners, target.alt, target.group, target.index, name)
  chooser.frame:Hide()
  PartnersWindow.Refresh()
end

local function choiceRow(i)
  local b = choiceRows[i]
  if b then
    return b
  end
  local hl
  b, hl = newButton(chooser.content, 200)
  b:SetHeight(CHOICE_H)
  chooser:AddHighlight(hl)
  b.right = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  b.right:SetPoint("RIGHT", -4, 0)
  b.label:SetPoint("RIGHT", b.right, "LEFT", -6, 0)
  b:SetScript("OnClick", function(self)
    pick(self.choice)
  end)
  chooser:ForwardDrag(b)
  choiceRows[i] = b
  return b
end

local function sourceText(e)
  local from = {}
  for _, s in ipairs(SOURCES) do
    if e[s.key] then
      from[#from + 1] = s.label
    end
  end
  return table.concat(from, ", ")
end

local function buildChooser()
  ns.db.settings.partnerChooser = ns.db.settings.partnerChooser or {}
  chooser = ns.Window.New({
    name = "EmberkeepPartnerChooser",
    title = "Choose a partner",
    store = ns.db.settings.partnerChooser,
    defaultPoint = { "CENTER", "CENTER", 0, 0 },
    defaultSize = { 420, 380 },
    bounds = { 340, 220, 800, 900 },
    onResize = function()
      PartnersWindow.RefreshChooser()
    end,
  })
  local f = chooser.frame
  f:SetFrameStrata("DIALOG")
  tinsert(UISpecialFrames, "EmberkeepPartnerChooser")
  local top = -(ns.Window.HEADER_H + 4)
  local search = CreateFrame("EditBox", "EmberkeepPartnerSearch", f, "SearchBoxTemplate")
  search:SetHeight(20)
  search:SetAutoFocus(false)
  search:SetPoint("TOPLEFT", f, "TOPLEFT", ns.Window.PAD + 6, top)
  search:SetPoint("TOPRIGHT", f, "TOPRIGHT", -ns.Window.PAD, top)
  local inherited = search:GetScript("OnTextChanged")
  search:SetScript("OnTextChanged", function(self, typed)
    if type(inherited) == "function" then
      inherited(self, typed)
    end
    filter.text = self:GetText() or ""
    PartnersWindow.RefreshChooser()
  end)
  search:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    local first = choiceRows[1]
    if first and first:IsShown() then
      pick(first.choice)
    end
  end)
  chooser.search = search
  chooser.sources = {}
  local x = ns.Window.PAD + 2
  for _, s in ipairs(SOURCES) do
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(64, 20)
    b:SetPoint("TOPLEFT", f, "TOPLEFT", x, top - 24)
    b:SetText(s.label)
    b:SetScript("OnClick", function()
      filter.source = s.key
      PartnersWindow.RefreshChooser()
    end)
    b.key = s.key
    chooser.sources[#chooser.sources + 1] = b
    x = x + 66
  end
  local offline = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
  offline:SetSize(22, 22)
  offline:SetPoint("TOPLEFT", f, "TOPLEFT", x + 4, top - 23)
  offline:SetChecked(filter.showOffline)
  offline:SetScript("OnClick", function(self)
    filter.showOffline = self:GetChecked() and true or false
    PartnersWindow.RefreshChooser()
  end)
  local label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  label:SetPoint("LEFT", offline, "RIGHT", 0, 0)
  label:SetText("Offline")
  chooser.offline = offline
  chooser.scroll:SetPoint("TOPLEFT", ns.Window.PAD, top - TOP_H)
  chooser.empty = chooser.content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  chooser.empty:SetPoint("TOPLEFT", 4, -6)
  chooser.empty:SetJustifyH("LEFT")
  f:Hide()
end

-- Choices as the chooser lists them: a typed name nobody matches comes
-- first, so anyone can be picked before they're seen.
local function choices()
  local known = ns.Partners.Known(ns.db)
  local list = ns.Partners.Choices(known, {
    text = filter.text,
    source = filter.source,
    showOffline = filter.showOffline,
    level = target and target.level,
  })
  local typed = filter.text:match("^%s*(.-)%s*$")
  local key = ns.Partners.NameKey(typed)
  if key and not known[key] then
    table.insert(list, 1, { name = typed, typed = true })
  end
  return list
end

function PartnersWindow.RefreshChooser()
  if not (chooser and chooser.frame:IsShown() and target) then
    return
  end
  for _, b in ipairs(chooser.sources) do
    if b.key == filter.source then
      b:LockHighlight()
    else
      b:UnlockHighlight()
    end
  end
  local now = ns.Game.Now()
  local list = choices()
  for _, b in pairs(choiceRows) do
    b:Hide()
  end
  local width = chooser:ContentWidth() - 4
  for i, e in ipairs(list) do
    local b = choiceRow(i)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", chooser.content, "TOPLEFT", 0, -(i - 1) * CHOICE_H)
    b:SetWidth(width)
    b.choice = e.name
    if e.typed then
      b.label:SetText('Choose "' .. e.name .. '"')
      b.right:SetText("not seen yet")
    else
      local text = colored(e.name, classFileOf(e)) .. " " .. (e.level and tostring(e.level) or DIM .. "?|r")
      if e.owner then
        text = text .. DIM .. " · " .. e.owner .. "|r"
      end
      b.label:SetText(text)
      local seen = e.online and "online" or (e.lastOnline and ns.Format.Ago(e.lastOnline, now)) or "offline"
      b.right:SetText(seen .. "  " .. sourceText(e))
    end
    b:Show()
  end
  chooser.empty:SetShown(#list == 0)
  chooser.empty:SetText(DIM .. "Nobody matches. Type a name to choose someone not listed.|r")
  chooser.content:SetSize(width, math.max(#list * CHOICE_H + 4, 40))
  chooser:UpdateScrollBars()
end

-- Opens the chooser for one slot of an alt's duo or trio.
function PartnersWindow.Choose(alt, group, index)
  if not ns.db then
    return
  end
  if not chooser then
    buildChooser()
  end
  local c = ns.db.characters[alt]
  target = { alt = alt, group = group, index = index, level = c and c.level }
  local who = c and ns.Roster.DisplayName(c, ns.db.settings.hideSurnames) or alt
  chooser.titleText:SetText("Choose " .. who .. "'s " .. group .. " partner")
  filter.text = ""
  chooser.search:SetText("")
  chooser.frame:Show()
  PartnersWindow.RefreshChooser()
end

-- For tests: picks a name for the slot the chooser is open on.
PartnersWindow.Pick = pick

return PartnersWindow
