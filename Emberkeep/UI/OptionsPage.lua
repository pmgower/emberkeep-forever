-- OptionsPage: Options > AddOns > Emberkeep. Each control writes straight into
-- EmberkeepDB.settings and tells the window, so the page and /emberkeep agree.
-- Saved characters have their own page under it (UI/CharactersPage.lua).
--
-- The page is Emberkeep's own panel (a canvas page), not built from the
-- Settings window's shared controls. Those controls are reused from page to
-- page, and once they had shown Emberkeep's options they carried its taint
-- onto Blizzard's pages: scrolling the Social page then failed with
-- "Emberkeep tried to call the protected function IsUserOAuthed()".
-- Skipped quietly on clients without canvas settings pages; the slash
-- commands still work.
local _, ns = ...
local OptionsPage = {}
ns.OptionsPage = OptionsPage

local CHECKBOXES = {
  {
    "minimapButton",
    "Show minimap button",
    "Left-click shows or hides the window, right-click opens this page, ctrl-click reports a bug.",
  },
  {
    "loginHint",
    "Suggest an alt at login",
    "When you log in, one chat line names the alt with the most rested XP to play next.",
  },
  { "hideSurnames", "First names only", "Show 'Jango' instead of 'Jango Fett'." },
  {
    "locked",
    "Lock window position and size",
    "Stops the window from being dragged or resized.",
  },
  {
    "errorPrompt",
    "Offer a bug report on errors",
    "If Emberkeep hits an error, a small window offers to report it, once per session.",
  },
  {
    "mailWarning",
    "Warn about expiring mail",
    "When you log in, one chat line for each alt with items or gold in the mail that expires within 3 days.",
  },
  {
    "cooldownAlerts",
    "Say when a profession cooldown is ready",
    "When you log in, one chat line names the alts who can transmute, make Mooncloth or use a Salt Shaker."
      .. " While you play, another says when one comes ready.",
  },
  {
    "legacyPopup",
    "Remind me about Legacy points",
    "When you log in on a character with Legacy points to spend, a small window says so"
      .. " and lists your other alts that have points too.",
  },
  {
    "characterModels",
    "Show your model",
    "On the Character tab, show the character you're on as a 3D model between the gear slots."
      .. " Other alts show their card there. Turn off to show your card instead.",
  },
  {
    "madeByTooltip",
    "Show who can make an item",
    "Item tooltips get a 'Made by' line naming your alts with a recipe for it."
      .. " An alt's recipes are saved when you open that profession on it.",
  },
}

-- The Buff bar page: the row and each kind of button on it.
local BUFF_CHECKBOXES = {
  {
    "buffButtons",
    "Show the buff bar",
    "A row of buttons for buffs you're missing. Click one to get the buff back."
      .. " To move the row, right-click a button to unlock it, drag it, then right-click to lock it again."
      .. " /emberkeep reset puts it back. Same as /emberkeep buffs.",
  },
  {
    "foodButton",
    "   XP food",
    "A button to eat food when you're not Well Fed (+5% XP from kills). Below max level only.",
  },
  {
    "bagButton",
    "   Sleeping bag",
    "A button to lie down in your Cozy Sleeping Bag until its XP buff has 3 stacks. Below max level only.",
  },
  {
    "classBuffButtons",
    "   Class buffs",
    "A button for each buff your class gives (Mark of the Wild, Arcane Intellect, armors and the like)"
      .. " that you or someone in your party is missing. Click to cast it on them.",
  },
  {
    "weaponButtons",
    "   Weapon buffs",
    "A button for each weapon with no stone, oil, poison or imbue on it, or under 2 minutes left,"
      .. " when you carry one that fits or can cast one. Click to put it on that weapon.",
  },
  {
    "askBuffButtons",
    "   Ask for buffs",
    "A button when someone in your party can give a buff you don't have, like a mage and Arcane Intellect."
      .. " Click to whisper them a polite ask; you can ask them again after 5 minutes.",
  },
}

local LEFT, CONTROL_X, ROW_H, TOP = 20, 260, 30, 60

local category, page, buffPage, buffCategory
-- The page the helpers below add controls to while it is being built.
local building
-- The controls, by setting key, so the page can show the saved values when it
-- opens and specs can work them.
OptionsPage.controls = {}

local function settings()
  return ns.db.settings
end

local function changed()
  ns.MinimapButton.Apply(ns.db)
  ns.MainWindow.ApplySettings()
  ns.MainWindow.RefreshIfShown()
  ns.BuffBar.Apply()
end

-- Saves one option and applies it.
function OptionsPage.Set(key, value)
  settings()[key] = value
  changed()
  OptionsPage.Refresh()
end

local function label(text, y)
  local fs = building:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  fs:SetPoint("TOPLEFT", building, "TOPLEFT", LEFT, y)
  fs:SetText(text)
  return fs
end

local function tooltip(frame, title, text)
  frame:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title)
    GameTooltip:AddLine(text, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
end

local function button(text, width)
  local b = CreateFrame("Button", nil, building, "UIPanelButtonTemplate")
  b:SetSize(width, 22)
  b:SetText(text)
  return b
end

local function addCheckbox(row, y)
  local key, text, help = row[1], row[2], row[3]
  label(text, y - 6)
  local box = CreateFrame("CheckButton", nil, building, "UICheckButtonTemplate")
  box:SetPoint("TOPLEFT", building, "TOPLEFT", CONTROL_X, y)
  box:SetScript("OnClick", function(self)
    OptionsPage.Set(key, self:GetChecked() and true or false)
  end)
  tooltip(box, text, help)
  box.refresh = function()
    box:SetChecked(settings()[key] and true or false)
  end
  OptionsPage.controls[key] = box
end

local function themeName(key)
  for _, t in ipairs(ns.Window.THEMES) do
    if t.key == key then
      return t.name
    end
  end
  return tostring(key)
end

-- A dropdown: a button showing the current value that opens a list to pick
-- from. choices() returns { { label, value, selected } }; pick(value) saves.
local function addDropdown(key, text, help, y, current, choices, pick)
  label(text, y - 4)
  local b = button("", 200)
  b:SetPoint("TOPLEFT", building, "TOPLEFT", CONTROL_X, y)
  local arrow = b:CreateTexture(nil, "OVERLAY")
  arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
  arrow:SetSize(12, 12)
  arrow:SetPoint("RIGHT", -8, 0)
  arrow:SetRotation(-math.pi / 2)
  b:SetScript("OnClick", function(self)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then
      return
    end
    GameTooltip:Hide()
    MenuUtil.CreateContextMenu(self, function(_, root)
      root:CreateTitle((text:gsub("^%s+", "")))
      for _, c in ipairs(choices()) do
        root:CreateButton((c.selected and "* " or "") .. c.label, function()
          pick(c.value)
          OptionsPage.Refresh()
        end)
      end
    end)
  end)
  tooltip(b, text, help)
  local control = { button = b }
  control.refresh = function()
    control.value = current()
    b:SetText(control.value)
  end
  OptionsPage.controls[key] = control
end

local SCALES = { 0.7, 0.8, 0.9, 1, 1.1, 1.2, 1.3, 1.4, 1.5 }

local OPACITIES = { 0.5, 0.6, 0.7, 0.8, 0.9, 1 }

local function opacityChoices()
  local list = {}
  for _, v in ipairs(OPACITIES) do
    local now = math.abs((tonumber(settings().opacity) or 1) - v) < 0.001
    list[#list + 1] = { label = ns.Settings.ScaleLabel(v), value = v, selected = now }
  end
  return list
end

local function themeChoices()
  local list = {}
  for _, t in ipairs(ns.Window.THEMES) do
    list[#list + 1] = { label = t.name, value = t.key, selected = t.key == settings().theme }
  end
  return list
end

local function scaleChoices()
  local list = {}
  for _, v in ipairs(SCALES) do
    local now = math.abs((tonumber(settings().scale) or 1) - v) < 0.001
    list[#list + 1] = { label = ns.Settings.ScaleLabel(v), value = v, selected = now }
  end
  return list
end

-- This character's XP food: Emberkeep's choice or one of the XP foods in
-- the bags, the same pick as the food button's Shift-right-click menu.
local function foodChoices()
  local mine = ns.XpBuffButtons.Preferred()
  local list = { { label = "Emberkeep chooses", value = false, selected = mine == nil } }
  for _, c in ipairs(ns.XpBuffButtons.Choices()) do
    list[#list + 1] = { label = c.name .. " (" .. c.count .. ")", value = c.id, selected = c.id == mine }
  end
  return list
end

-- This character's weapon buff for one hand, the same pick as the weapon
-- button's Shift-right-click menu.
local function weaponChoices(hand)
  return function()
    local mine = ns.WeaponBuffButtons.Preferred(hand)
    local list = { { label = "Emberkeep chooses", value = false, selected = mine == nil } }
    for _, c in ipairs(ns.WeaponBuffButtons.Choices(hand)) do
      list[#list + 1] =
        { label = ns.WeaponBuffButtons.ChoiceLabel(c), value = c.value, selected = c.value == mine }
    end
    return list
  end
end

local BLESSING_HELP = "The order this character asks paladins for blessings in."
  .. " Each paladin gives one kind, so the first paladin is asked for the top one you don't have,"
  .. " the next paladin for the next, and so on. Starts as your class's order."
  .. " Also on a paladin's ask button: Shift-right-click."

-- The blessing priority: a row per blessing, each with up and down buttons, and a
-- button back to the class's order. Returns the y below it.
local function addBlessingOrder(y)
  label("      Paladin blessing priority", y - 6)
  local rows = {}
  for i = 1, #ns.ClassBuffs.BLESSING_KINDS do
    local rowY = y - (i - 1) * 24
    local text = building:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", building, "TOPLEFT", CONTROL_X, rowY - 6)
    local up = button("Up", 44)
    up:SetPoint("TOPLEFT", building, "TOPLEFT", CONTROL_X + 170, rowY)
    up:SetScript("OnClick", function()
      ns.AskBuffButtons.MoveBlessing(i, -1)
    end)
    local down = button("Down", 54)
    down:SetPoint("LEFT", up, "RIGHT", 4, 0)
    down:SetScript("OnClick", function()
      ns.AskBuffButtons.MoveBlessing(i, 1)
    end)
    tooltip(up, "Paladin blessing priority", BLESSING_HELP)
    tooltip(down, "Paladin blessing priority", BLESSING_HELP)
    rows[i] = { text = text, up = up, down = down }
  end
  local n = #rows
  local reset = button("Use my class's order", 170)
  reset:SetPoint("TOPLEFT", building, "TOPLEFT", CONTROL_X, y - n * 24 - 4)
  reset:SetScript("OnClick", function()
    ns.AskBuffButtons.ResetBlessingOrder()
  end)
  tooltip(
    reset,
    "Use my class's order",
    "Puts the blessings back in the order Emberkeep picks for your class."
  )
  local control = { rows = rows, reset = reset }
  control.refresh = function()
    local order = ns.AskBuffButtons.BlessingOrder()
    control.value = order
    for i, row in ipairs(rows) do
      row.text:SetText(i .. ". Blessing of " .. tostring(order[i]))
      row.up:SetEnabled(i > 1)
      row.down:SetEnabled(i < n)
    end
    reset:SetEnabled(ns.AskBuffButtons.CustomOrder())
  end
  OptionsPage.controls.blessingOrder = control
  return y - n * 24 - 34
end

local WEAPON_HELP = "What this character puts on this weapon when you click its weapon button."
  .. " Lists what fits the weapon you hold now. When your pick isn't in your bags, the next best is used."
  .. " Also on the weapon button: Shift-right-click."

local FOOD_HELP = "Which XP food this character eats when you click the food button."
  .. " Each food gives a different stat, so each alt keeps its own pick. When it runs out,"
  .. " the next XP food in your bags is used. Also on the food button: Shift-right-click."

local function build()
  page = CreateFrame("Frame")
  building = page
  local title = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  title:SetPoint("TOPLEFT", LEFT, -16)
  title:SetText("Emberkeep")
  local y = -TOP
  for _, row in ipairs(CHECKBOXES) do
    addCheckbox(row, y)
    y = y - ROW_H
  end
  addDropdown(
    "theme",
    "Color scheme",
    "Colors for the Emberkeep window.",
    y - 4,
    function()
      return themeName(settings().theme)
    end,
    themeChoices,
    function(key)
      OptionsPage.Set("theme", key)
    end
  )
  y = y - ROW_H - 4
  local scaleHelp = "Size of the Emberkeep window."
  addDropdown(
    "scale",
    "Window scale",
    scaleHelp,
    y - 4,
    function()
      return ns.Settings.ScaleLabel(settings().scale)
    end,
    scaleChoices,
    function(v)
      OptionsPage.Set("scale", v)
    end
  )
  y = y - ROW_H - 4
  addDropdown(
    "opacity",
    "Window opacity",
    "How solid the Emberkeep window's background is. 100% hides the world behind it.",
    y - 4,
    function()
      return ns.Settings.ScaleLabel(settings().opacity)
    end,
    opacityChoices,
    function(v)
      OptionsPage.Set("opacity", v)
    end
  )
  y = y - ROW_H - 12
  local report = button("Report a bug", 160)
  report:SetPoint("TOPLEFT", page, "TOPLEFT", LEFT, y)
  report:SetScript("OnClick", function()
    ns.App.OpenFeedback()
  end)
  local reportHelp = "Opens a link to a GitHub bug report with your details filled in."
    .. " Same as /emberkeep feedback."
  tooltip(report, "Report a bug", reportHelp)
  OptionsPage.reportButton = report
  page:SetScript("OnShow", OptionsPage.Refresh)
end

-- Options > AddOns > Emberkeep > Buff bar: the row of buff buttons, each
-- kind of button on it, and this character's XP food.
local function buildBuffs()
  buffPage = CreateFrame("Frame")
  building = buffPage
  local title = buffPage:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  title:SetPoint("TOPLEFT", LEFT, -16)
  title:SetText("Buff bar")
  local y = -TOP
  for _, row in ipairs(BUFF_CHECKBOXES) do
    addCheckbox(row, y)
    y = y - ROW_H
    if row[1] == "foodButton" then
      addDropdown(
        "xpFood",
        "      XP food to eat",
        FOOD_HELP,
        y - 4,
        ns.XpBuffButtons.PickLabel,
        foodChoices,
        function(id)
          ns.XpBuffButtons.SetPreferred(id or nil)
        end
      )
      y = y - ROW_H - 4
    elseif row[1] == "askBuffButtons" then
      y = addBlessingOrder(y - 4)
    elseif row[1] == "weaponButtons" then
      for _, hand in ipairs({ { "main", "Main hand (or two-hand)" }, { "off", "Off hand" } }) do
        addDropdown(
          "weapon_" .. hand[1],
          "      " .. hand[2],
          WEAPON_HELP,
          y - 4,
          function()
            return ns.WeaponBuffButtons.PickLabel(hand[1])
          end,
          weaponChoices(hand[1]),
          function(v)
            ns.WeaponBuffButtons.SetPreferred(hand[1], v or nil)
          end
        )
        y = y - ROW_H - 4
      end
    end
  end
  local hint = buffPage:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("TOPLEFT", buffPage, "TOPLEFT", LEFT, y - 8)
  hint:SetPoint("RIGHT", buffPage, "RIGHT", -LEFT, 0)
  hint:SetJustifyH("LEFT")
  hint:SetWordWrap(true)
  hint:SetText(
    "On the bar: right-click a button to unlock it, drag to move, Ctrl + mouse wheel to resize,"
      .. " right-click to lock. Shift-right-click a button for its menu."
  )
  buffPage:SetScript("OnShow", OptionsPage.Refresh)
end

-- Shows the saved values, when the page opens and after a change.
function OptionsPage.Refresh()
  if not (page and ns.db) then
    return
  end
  for _, control in pairs(OptionsPage.controls) do
    control.refresh()
  end
end

function OptionsPage.Init()
  if not (Settings and Settings.RegisterCanvasLayoutCategory) then
    return
  end
  build()
  category = Settings.RegisterCanvasLayoutCategory(page, "Emberkeep")
  ns.CharactersPage.Init(category)
  buildBuffs()
  buffCategory = Settings.RegisterCanvasLayoutSubcategory(category, buffPage, "Buff bar")
  ns.XpBarPage.Init(category)
  ns.HelpersPage.Init(category)
  Settings.RegisterAddOnCategory(category)
  OptionsPage.Refresh()
end

-- Opens the Buff bar page, where the blessing priority is.
function OptionsPage.OpenBuffBar()
  if buffCategory and buffCategory.GetID and Settings and Settings.OpenToCategory then
    Settings.OpenToCategory(buffCategory:GetID())
    return true
  end
  return OptionsPage.Open()
end

function OptionsPage.Open()
  if category and Settings and Settings.OpenToCategory then
    Settings.OpenToCategory(category:GetID())
    return true
  end
  DEFAULT_CHAT_FRAME:AddMessage(
    "|cff9fd0ffEmberkeep:|r the options page isn't available; type /emberkeep help"
  )
  return false
end
