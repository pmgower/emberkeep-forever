-- AskBuffButtons: the buff row's ask buttons. When a party member can give
-- a buff you lack (a mage is with you, but you have no Arcane Intellect), a
-- button shows it. Click to whisper them a polite ask. The button then goes
-- away for five minutes, or until the buff arrives, so nobody gets nagged.
local _, ns = ...
local AskBuffButtons = {}
ns.AskBuffButtons = AskBuffButtons

-- When you last asked whom for what, "name:key" to time. This session only.
local asked = {}

local function ask(a)
  if SendChatMessage then
    SendChatMessage(ns.ClassBuffs.AskText(a.key, a.blessing), "WHISPER", nil, a.to)
  end
  asked[a.from .. ":" .. a.key] = ns.Game.Now()
  ns.Say(string.format("asked %s for %s", a.from, ns.ClassBuffs.AskFor(a.key, a.blessing).name))
  ns.BuffBar.Queue()
end

-- This character's blessing picks: { first = kind, from = { [paladin name]
-- = kind } }, kept per character like XP food.
local function character()
  local key = ns.Game.CurrentKey()
  return key and ns.db.characters[key]
end

function AskBuffButtons.BlessingPrefs()
  local c = character()
  return c and c.blessings or {}
end

local function savePrefs(change)
  local c = character()
  if not c then
    return
  end
  c.blessings = c.blessings or {}
  change(c.blessings)
  ns.BuffBar.Queue()
  if ns.OptionsPage and ns.OptionsPage.Refresh then
    ns.OptionsPage.Refresh()
  end
end

-- The blessing you want from one paladin, or nil to let Emberkeep choose.
function AskBuffButtons.SetPick(paladin, kind)
  savePrefs(function(p)
    p.from = p.from or {}
    p.from[paladin] = kind
  end)
end

-- The blessing you want most, or nil for your class's order.
function AskBuffButtons.SetFirst(kind)
  savePrefs(function(p)
    p.first = kind
  end)
end

-- The Shift-right-click menu on a paladin's ask button.
local function blessingMenu(paladin)
  return function(root)
    local from = AskBuffButtons.BlessingPrefs().from or {}
    local mine = from[paladin]
    root:CreateTitle("Blessing to ask " .. paladin .. " for")
    for _, kind in ipairs(ns.ClassBuffs.BLESSING_KINDS) do
      root:CreateButton((kind == mine and "* " or "") .. "Blessing of " .. kind, function()
        AskBuffButtons.SetPick(paladin, kind)
      end)
    end
    root:CreateButton((mine == nil and "* " or "") .. "Let Emberkeep choose", function()
      AskBuffButtons.SetPick(paladin, nil)
    end)
  end
end

local function button(a)
  local buff = ns.ClassBuffs.AskFor(a.key, a.blessing)
  local lines = {
    string.format("You don't have %s, and %s can give it.", buff.name, a.from),
    string.format('Click to whisper them: "%s"', ns.ClassBuffs.AskText(a.key, a.blessing)),
  }
  if a.picked then
    lines[#lines + 1] = "Your pick from " .. a.from .. "."
  end
  return {
    key = "ask-" .. a.key .. (a.blessing and "-" .. a.from or ""),
    icon = buff.icon,
    badge = "?",
    onClick = function()
      ask(a)
    end,
    menu = a.blessing and blessingMenu(a.from) or nil,
    menuHint = a.blessing and "choose the blessing to ask " .. a.from .. " for, or options" or nil,
    tooltip = { title = "Ask for " .. buff.name, lines = lines },
  }
end

-- The source for BuffBar: nil when the buffs can't be read right now.
function AskBuffButtons.List()
  if not ns.db.settings.askBuffButtons then
    return {}
  end
  local units = ns.Group.Units()
  if not units then
    return nil
  end
  local me, party = units[1], {}
  for i = 2, #units do
    party[#party + 1] = units[i]
  end
  if not me or #party == 0 then
    return {}
  end
  local list = {}
  for _, a in
    ipairs(ns.ClassBuffs.ToAsk(me.class, me, party, asked, ns.Game.Now(), AskBuffButtons.BlessingPrefs()))
  do
    list[#list + 1] = button(a)
  end
  return list
end

-- For the specs: forget who was asked.
function AskBuffButtons.Forget()
  asked = {}
end

ns.BuffBar.AddSource(AskBuffButtons.List)
