-- HelpersPage: Options > AddOns > Emberkeep > Helpers. Selling junk and the
-- consumable macros. A canvas page of its own, like UI/XpBarPage.lua.
local _, ns = ...
local HelpersPage = {}
ns.HelpersPage = HelpersPage

local CHECKBOXES = {
  {
    "autoSellJunk",
    "Sell junk at vendors",
    "Sells your grey items when you open a vendor."
      .. " Hold Shift while opening the vendor to keep them that time.",
  },
  {
    "junkBuyback",
    "   At most 12 at a time",
    "Sells no more than the vendor's buyback tab holds, so you can always buy one back."
      .. " The rest sell next time you open a vendor.",
  },
  {
    "consumableMacros",
    "Food, drink and healing macros",
    "Keeps three macros up to date with the best items in your bags: EK Drink (drink and eat, mana"
      .. " potion in combat), EK Health (healthstone, then a healing potion in combat; food out of it)"
      .. " and EK Bandage. Find them in /macro under General macros.",
  },
}

local LEFT, CONTROL_X, ROW_H, TOP = 20, 260, 30, 60

local page
HelpersPage.controls = {}

local function settings()
  return ns.db.settings
end

function HelpersPage.Set(key, value)
  settings()[key] = value
  if key == "consumableMacros" and value then
    ns.Macros.Queue()
  end
  HelpersPage.Refresh()
end

local function addCheckbox(row, y)
  local key, text, help = row[1], row[2], row[3]
  local fs = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  fs:SetPoint("TOPLEFT", page, "TOPLEFT", LEFT, y - 6)
  fs:SetText(text)
  local box = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
  box:SetPoint("TOPLEFT", page, "TOPLEFT", CONTROL_X, y)
  box:SetScript("OnClick", function(self)
    HelpersPage.Set(key, self:GetChecked() and true or false)
  end)
  box:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(text)
    GameTooltip:AddLine(help, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  box:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  box.refresh = function()
    box:SetChecked(settings()[key] and true or false)
  end
  HelpersPage.controls[key] = box
end

local function build()
  page = CreateFrame("Frame")
  local title = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  title:SetPoint("TOPLEFT", LEFT, -16)
  title:SetText("Helpers")
  local y = -TOP
  for _, row in ipairs(CHECKBOXES) do
    addCheckbox(row, y)
    y = y - ROW_H
  end
  local hint = page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("TOPLEFT", page, "TOPLEFT", LEFT, y - 8)
  -- Wrapped inside the panel, which can be narrower than the sentence.
  hint:SetPoint("RIGHT", page, "RIGHT", -LEFT, 0)
  hint:SetJustifyH("LEFT")
  hint:SetWordWrap(true)
  hint:SetText(
    "Turning the macros off leaves them as they are; delete them in /macro if you don't want them."
  )
  page:SetScript("OnShow", HelpersPage.Refresh)
end

function HelpersPage.Refresh()
  if not (page and ns.db) then
    return
  end
  for _, control in pairs(HelpersPage.controls) do
    control.refresh()
  end
end

function HelpersPage.Init(category)
  if not (Settings and Settings.RegisterCanvasLayoutSubcategory and category) then
    return
  end
  build()
  Settings.RegisterCanvasLayoutSubcategory(category, page, "Helpers")
  HelpersPage.Refresh()
end
