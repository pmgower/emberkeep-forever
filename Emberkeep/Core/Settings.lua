-- Settings: the options a player can change, with their defaults. Pure Lua.
local _, ns = ...
ns = ns or {}
local Settings = {}
ns.Settings = Settings

Settings.DEFAULTS = {
  minimapButton = true,
  loginHint = true,
  hideSurnames = false,
  locked = false,
  theme = "dusk",
  themeVersion = 2, -- 2: Pheubar Dusk became the default (players on the old default move to it once)
  scale = 1.0,
  opacity = 1.0, -- the window background: 1 is solid
  errorPrompt = true,
  mailWarning = true, -- a chat line at login for mail about to expire
  cooldownAlerts = true, -- a chat line at login for ready profession cooldowns, and as each comes ready
  legacyPopup = true, -- a popup at login when this character has Legacy points to spend
  characterModels = true, -- the Character tab shows each alt's model, not the crest
  panelTab = "bags", -- the Character tab's list beside the gear: bags, bank or mail
  buffButtons = true, -- the row of buttons for missing buffs
  foodButton = true, -- on it: XP food
  bagButton = true, -- on it: the sleeping bag
  classBuffButtons = true, -- on it: your class buffs, for you and your party
  weaponButtons = true, -- on it: a stone, oil, poison or imbue for each weapon
  askBuffButtons = true, -- on it: buffs a party member could give you, to ask for
  xpBar = true, -- Emberkeep's XP bar in place of the game's
  xpBarText = true, -- level, XP and rested written on the bar
  xpBarRested = true, -- the rested band
  xpBarQuestsDone = true, -- XP from quests ready to turn in
  xpBarQuestsOpen = true, -- XP from quests still in progress
  xpBarTicks = true, -- a mark every 10%
  xpBarTimeToLevel = true, -- chip: time to level
  xpBarRate = true, -- chip: XP per hour
  xpBarBag = true, -- chip: the sleeping bag's XP bonus
  xpBarSlim = false, -- a thin line with no text
  xpBarClassic = false, -- the game's colors: blue while rested, purple when not
  xpBarScale = 1.0, -- the bar's size, 0.5 to 2
  autoSellJunk = true, -- sell grey items at vendors
  junkBuyback = true, -- at most 12 per visit, so all can be bought back
  consumableMacros = true, -- keep the EK Drink, EK Health and EK Bandage macros
  madeByTooltip = true, -- item tooltips name the alts that can make the item
}

Settings.SCALE_MIN, Settings.SCALE_MAX = 0.7, 1.5
Settings.OPACITY_MIN, Settings.OPACITY_MAX = 0.5, 1.0

-- Fills in any option the player hasn't set and pulls bad values back in
-- range, so the windows never read a nil or a scale of 0. themeKeys is a set
-- of the color schemes the window has; an unknown one falls back to the default.
function Settings.Apply(settings, themeKeys)
  -- Frost Steel was the default before Pheubar Dusk. Someone still on it never picked it, so move them
  -- to the new default once; a scheme picked after that is kept.
  if settings.themeVersion == nil and settings.theme == "frost" then
    settings.theme = Settings.DEFAULTS.theme
  end
  for key, value in pairs(Settings.DEFAULTS) do
    if settings[key] == nil or type(settings[key]) ~= type(value) then
      settings[key] = value
    end
  end
  if themeKeys and not themeKeys[settings.theme] then
    settings.theme = Settings.DEFAULTS.theme
  end
  settings.scale = math.max(Settings.SCALE_MIN, math.min(Settings.SCALE_MAX, settings.scale))
  settings.opacity = math.max(Settings.OPACITY_MIN, math.min(Settings.OPACITY_MAX, settings.opacity))
  return settings
end

-- "100%" for the scale and opacity choices' labels.
function Settings.ScaleLabel(scale)
  return string.format("%d%%", math.floor(scale * 100 + 0.5))
end

return Settings
