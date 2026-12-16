-- XpBarPage: Options > AddOns > Emberkeep > XP bar. A canvas page of its own,
-- like the main options page (UI/OptionsPage.lua), for the same taint reason.
local _, ns = ...
local XpBarPage = {}
ns.XpBarPage = XpBarPage

local CHECKBOXES = {
  {
    "xpBar",
    "Use Emberkeep's XP bar",
    "Emberkeep's XP bar in place of the game's while you level. Turn it off to get the game's bar back"
      .. " (a /reload may be needed to put it back exactly). Same as /emberkeep xpbar.",
  },
  { "xpBarText", "   Text on the bar", "Your level, XP and rested XP, written on the bar." },
  {
    "xpBarRested",
    "   Rested XP",
    "A band showing how far your rested XP reaches. The tooltip has your cap, from your Well Rested rank.",
  },
  {
    "xpBarQuestsDone",
    "   Finished quests",
    "Gold: the XP waiting in quests whose objectives are done. Softer gold: 'go and speak to' quests,"
      .. " which have no objectives, so you travel to their NPC to turn them in.",
  },
  {
    "xpBarQuestsOpen",
    "   Quests in progress",
    "Faint gold: the XP from quests in your log you haven't finished yet.",
  },
  { "xpBarTicks", "   10% marks", "A thin mark every 10% along the bar." },
  {
    "xpBarTimeToLevel",
    "   Time to level",
    "A chip above the bar: time to level at this session's pace, or 'Turn in to level' when your"
      .. " finished quests would do it ('Travel and turn in to level' when it takes the 'go and speak to'"
      .. " ones too).",
  },
  { "xpBarRate", "   XP per hour", "A chip above the bar: XP per hour since you logged in." },
  {
    "xpBarBag",
    "   Sleeping bag bonus",
    "A chip above the bar while the Cozy Sleeping Bag's XP buff is up.",
  },
  { "xpBarSlim", "   Slim bar", "A thin line with no text. Hover it for the numbers." },
  {
    "xpBarClassic",
    "   Classic colors",
    "The game's XP bar colors instead of your color scheme's: blue while you have rested XP, purple"
      .. " when you don't, with the rested stretch in faint blue. Quests stay gold.",
  },
}

local LEFT, CONTROL_X, ROW_H, TOP = 20, 260, 30, 60

local page
XpBarPage.controls = {}

local function settings()
  return ns.db.settings
end

function XpBarPage.Set(key, value)
  settings()[key] = value
  ns.XpBarUI.Apply()
  XpBarPage.Refresh()
end

local function addCheckbox(row, y)
  local key, text, help = row[1], row[2], row[3]
  local fs = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  fs:SetPoint("TOPLEFT", page, "TOPLEFT", LEFT, y - 6)
  fs:SetText(text)
  local box = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
  box:SetPoint("TOPLEFT", page, "TOPLEFT", CONTROL_X, y)
  box:SetScript("OnClick", function(self)
    XpBarPage.Set(key, self:GetChecked() and true or false)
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
  XpBarPage.controls[key] = box
end

local function stepButton(text, onClick)
  local b = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  b:SetSize(28, 22)
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Bar scale")
    GameTooltip:AddLine(
      "How big the XP bar is. You can also right-click the bar to unlock it, then hold Ctrl and scroll.",
      1,
      1,
      1,
      true
    )
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  return b
end

-- Bar scale: < 100% >, like the main page's window scale.
local function addScale(y)
  local fs = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  fs:SetPoint("TOPLEFT", page, "TOPLEFT", LEFT, y - 4)
  fs:SetText("Bar scale")
  local function step(by)
    ns.XpBarUI.SetScale(ns.XpBar.StepScale(settings().xpBarScale, by))
  end
  local back = stepButton("<", function()
    step(-1)
  end)
  back:SetPoint("TOPLEFT", page, "TOPLEFT", CONTROL_X, y)
  local value = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  value:SetPoint("LEFT", back, "RIGHT", 8, 0)
  value:SetWidth(60)
  local forward = stepButton(">", function()
    step(1)
  end)
  forward:SetPoint("LEFT", value, "RIGHT", 8, 0)
  XpBarPage.controls.xpBarScale = {
    back = back,
    forward = forward,
    value = value,
    refresh = function()
      value:SetText(ns.XpBar.ScaleLabel(settings().xpBarScale))
    end,
  }
end

local function build()
  page = CreateFrame("Frame")
  local title = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  title:SetPoint("TOPLEFT", LEFT, -16)
  title:SetText("XP bar")
  local y = -TOP
  for _, row in ipairs(CHECKBOXES) do
    addCheckbox(row, y)
    y = y - ROW_H
  end
  addScale(y - 4)
  y = y - ROW_H - 4
  local hint = page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("TOPLEFT", page, "TOPLEFT", LEFT, y - 8)
  -- Wrapped inside the panel, which can be narrower than the sentence.
  hint:SetPoint("RIGHT", page, "RIGHT", -LEFT, 0)
  hint:SetJustifyH("LEFT")
  hint:SetWordWrap(true)
  hint:SetText(
    "Right-click the bar to unlock it, drag to move, right-click to lock."
      .. " While unlocked, Ctrl + mouse wheel resizes it. /emberkeep reset puts both back."
  )
  page:SetScript("OnShow", XpBarPage.Refresh)
end

function XpBarPage.Refresh()
  if not (page and ns.db) then
    return
  end
  for _, control in pairs(XpBarPage.controls) do
    control.refresh()
  end
end

function XpBarPage.Init(category)
  if not (Settings and Settings.RegisterCanvasLayoutSubcategory and category) then
    return
  end
  build()
  Settings.RegisterCanvasLayoutSubcategory(category, page, "XP bar")
  XpBarPage.Refresh()
end
