-- LegacyPopup: at login, a small window when the character you're on has
-- Legacy points to spend, with the other alts that have some too. A "Don't
-- show again" box turns it off; the options page turns it back on.
-- Same themed frame as the main window (UI/Window.lua).
local _, ns = ...
local LegacyPopup = {}
ns.LegacyPopup = LegacyPopup

local GOLD, DIM = "|cffffd100", "|cff8f98a5"
local MAX_OTHERS = 8 -- past this, "and N more"

local win, text, dontShow

local function classColored(name, classFile)
  local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if c and c.colorStr then
    return "|c" .. c.colorStr .. name .. "|r"
  end
  return name
end

-- The popup's words for a Legacy.Reminder result.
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

local function build()
  win = ns.Window.New({
    name = "EmberkeepLegacyPopup",
    title = "Legacy points to spend",
    store = {},
    defaultPoint = { "TOP", "TOP", 0, -160 },
    defaultSize = { 340, 150 },
    bounds = { 280, 120, 600, 500 },
    onTheme = function(theme)
      if text then
        text:SetTextColor(ns.Window.Rgb(theme.title))
      end
    end,
  })
  local f, c = win.frame, win.content
  f:SetFrameStrata("DIALOG")
  tinsert(UISpecialFrames, "EmberkeepLegacyPopup") -- Esc closes it
  text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  text:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -2)
  text:SetJustifyH("LEFT")
  text:SetJustifyV("TOP")
  dontShow = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
  dontShow:SetSize(22, 22)
  dontShow:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 14)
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
  ok:SetSize(90, 22)
  ok:SetText("OK")
  ok:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 14)
  ok:SetScript("OnClick", function()
    f:Hide()
  end)
  LegacyPopup.dontShow, LegacyPopup.okButton = dontShow, ok -- for tests
  win:ApplyTheme()
  f:Hide()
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
  local width = win:ContentWidth() - 4
  text:SetWidth(width)
  text:SetText(words)
  -- Tall enough for the list: title bar, the text and the checkbox row.
  local lines = select(2, words:gsub("\n", "")) + 1
  win.frame:SetHeight(math.max(150, 70 + lines * 15))
  win.content:SetSize(width, lines * 15 + 4)
  dontShow:SetChecked(not db.settings.legacyPopup)
  win.frame:Show()
  return true
end

function LegacyPopup.IsShown()
  return win ~= nil and win.frame:IsShown()
end

return LegacyPopup
