-- LegacyPopup: at login, a small window when the character you're on has
-- Legacy points to spend, with the other alts that have some too. It's a
-- doorway into the main window: click an alt to open their Character tab, or
-- the button for the Roster's Legacy focus. A "Don't show again" box in the
-- footer turns it off; the options page turns it back on.
-- Same themed frame as the main window (UI/Window.lua).
local _, ns = ...
local LegacyPopup = {}
ns.LegacyPopup = LegacyPopup

local GOLD, DIM = "|cffffd100", "|cff8f98a5"
local MAX_OTHERS = 8 -- past this, "and N more"
local ROW_H, FOOT_H, WIDTH = 21, 38, 340

local win, dontShow
local headline, othersLine, moreLine, openButton, footLine
local rows = {}
local function classColored(name, classFile)
  local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if c and c.colorStr then
    return "|c" .. c.colorStr .. name .. "|r"
  end
  return name
end

-- The popup's message for a Legacy.Reminder result, as one text. The
-- window draws the same as a headline and a row per alt.
function LegacyPopup.Text(reminder, name)
  local lines = {
    string.format("%s has %s%s|r to spend.", name, GOLD, ns.Legacy.Points(reminder.left)),
    DIM .. "Spend them in the Legacy window.|r",
  }
  local others = reminder.others
  if #others > 0 then
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Other alts with points to spend:"
    for i, o in ipairs(others) do
      if i > MAX_OTHERS then
        lines[#lines + 1] = DIM .. "and " .. (#others - MAX_OTHERS) .. " more|r"
        break
      end
      lines[#lines + 1] = string.format("  %s  %s%d|r", classColored(o.name, o.classFile), GOLD, o.left)
    end
  end
  return table.concat(lines, "\n")
end

local function close()
  win.frame:Hide()
end

-- An alt in the list: like a row of the main window's list, with their
-- points to spend in gold.
local function row(i)
  local b = rows[i]
  if not b then
    b = CreateFrame("Button", nil, win.content, "BackdropTemplate")
    b:SetHeight(ROW_H - 2)
    if b.SetBackdrop then
      b:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
      })
    end
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    win:AddHighlight(hl)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.label:SetPoint("LEFT", 8, 0)
    b.points = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.points:SetPoint("RIGHT", -8, 0)
    b:SetScript("OnClick", function(self)
      close()
      ns.MainWindow.ShowCharacter(self.key)
    end)
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine("Click to open their character", 0.56, 0.6, 0.65)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    rows[i] = b
  end
  return b
end

local function build()
  win = ns.Window.New({
    name = "EmberkeepLegacyPopup",
    title = "Legacy points to spend",
    store = {},
    defaultPoint = { "TOP", "TOP", 0, -160 },
    defaultSize = { WIDTH, 150 },
    bounds = { 280, 120, 600, 500 },
    onTheme = function()
      LegacyPopup.ApplyTheme()
    end,
  })
  local f, c = win.frame, win.content
  f:SetFrameStrata("DIALOG")
  tinsert(UISpecialFrames, "EmberkeepLegacyPopup") -- Esc closes it
  headline = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  headline:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -4)
  headline:SetJustifyH("LEFT")
  othersLine = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  othersLine:SetJustifyH("LEFT")
  othersLine:SetText("Other alts with points to spend:")
  moreLine = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  moreLine:SetJustifyH("LEFT")
  openButton = CreateFrame("Button", nil, c, "UIPanelButtonTemplate")
  openButton:SetHeight(22)
  openButton:SetText("Open Legacy in Emberkeep")
  openButton:SetScript("OnClick", function()
    close()
    ns.MainWindow.ShowFocus("legacy")
  end)

  -- The footer strip, like the main window's status line.
  footLine = f:CreateTexture(nil, "ARTWORK")
  footLine:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 4, FOOT_H)
  footLine:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, FOOT_H)
  footLine:SetHeight(1)
  dontShow = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
  dontShow:SetSize(22, 22)
  dontShow:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 8, 9)
  -- Saved as soon as it's ticked, so closing the popup any way keeps it.
  dontShow:SetScript("OnClick", function(self)
    ns.db.settings.legacyPopup = not self:GetChecked()
    if ns.OptionsPage then
      ns.OptionsPage.Refresh()
    end
  end)
  local label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  label:SetPoint("LEFT", dontShow, "RIGHT", 2, 0)
  label:SetText("Don't show again")
  dontShow:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Don't show again")
    GameTooltip:AddLine("Turn it back on in Options > AddOns > Emberkeep.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  dontShow:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  local ok = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  ok:SetSize(70, 22)
  ok:SetText("OK")
  ok:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 9)
  ok:SetScript("OnClick", close)
  LegacyPopup.dontShow, LegacyPopup.okButton, LegacyPopup.openButton = dontShow, ok, openButton -- for tests
  win:ApplyTheme()
  f:Hide()
end

function LegacyPopup.ApplyTheme()
  if not footLine then
    return
  end
  local theme = ns.Window.Current()
  local e = theme.edge
  footLine:SetColorTexture(e[1], e[2], e[3], 0.45)
  headline:SetTextColor(ns.Window.Rgb(theme.title))
  for _, b in pairs(rows) do
    if b.SetBackdropColor then
      b:SetBackdropColor(1, 1, 1, 0.03)
      b:SetBackdropBorderColor(e[1], e[2], e[3], 0.3)
    end
  end
end

-- Lays out the headline, a row per other alt and the button. Returns how
-- tall that is.
local function layout(reminder, name, width)
  headline:SetWidth(width)
  headline:SetText(string.format("%s has %s%s|r to spend.", name, GOLD, ns.Legacy.Points(reminder.left)))
  local y = 28
  local others = reminder.others
  for _, b in pairs(rows) do
    b:Hide()
  end
  moreLine:Hide()
  if #others > 0 then
    othersLine:ClearAllPoints()
    othersLine:SetPoint("TOPLEFT", win.content, "TOPLEFT", 0, -y)
    othersLine:Show()
    y = y + 16
    for i, o in ipairs(others) do
      if i > MAX_OTHERS then
        moreLine:ClearAllPoints()
        moreLine:SetPoint("TOPLEFT", win.content, "TOPLEFT", 0, -y)
        moreLine:SetText("and " .. (#others - MAX_OTHERS) .. " more")
        moreLine:Show()
        y = y + 16
        break
      end
      local b = row(i)
      b.key = o.key
      b.label:SetText(classColored(o.name, o.classFile))
      b.points:SetText(GOLD .. o.left .. " to spend|r")
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", win.content, "TOPLEFT", 0, -y)
      b:SetWidth(width)
      b:Show()
      y = y + ROW_H
    end
  else
    othersLine:Hide()
  end
  openButton:ClearAllPoints()
  openButton:SetPoint("TOPLEFT", win.content, "TOPLEFT", 0, -(y + 6))
  openButton:SetWidth(width)
  LegacyPopup.ApplyTheme()
  return y + 6 + 22 + 4
end

-- Opens the popup for the character you're on. force: show it even when the
-- option is off (/emberkeep legacy). Returns true if it showed.
function LegacyPopup.Show(force)
  local db = ns.db
  if not (db and (force or db.settings.legacyPopup)) then
    return false
  end
  local key = ns.Game.CurrentKey()
  local reminder = key and ns.Legacy.Reminder(db, key, ns, { hideSurnames = db.settings.hideSurnames })
  if not reminder then
    return false
  end
  if not win then
    build()
  end
  local name = ns.Roster.DisplayName(db.characters[key], db.settings.hideSurnames)
  local words = LegacyPopup.Text(reminder, name)
  LegacyPopup.shownText = words -- for tests
  win.frame:SetWidth(WIDTH)
  local width = win:ContentWidth() - 4
  local height = layout(reminder, name, width)
  win.content:SetSize(width, height)
  -- Title bar, the body and the footer strip.
  win.frame:SetHeight(ns.Window.HEADER_H + 8 + height + FOOT_H)
  dontShow:SetChecked(not db.settings.legacyPopup)
  win.frame:Show()
  return true
end

function LegacyPopup.IsShown()
  return win ~= nil and win.frame:IsShown()
end

return LegacyPopup
