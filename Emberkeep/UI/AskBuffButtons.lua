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

-- This character's blessing priority: a list of kinds, kept per character
-- like XP food. nil follows the class's order.
local function character()
  local key = ns.Game.CurrentKey()
  return key and ns.db.characters[key]
end

local function myClass()
  local _, class = UnitClass("player")
  return class
end

-- All six kinds, in the order this character asks for them.
function AskBuffButtons.BlessingOrder()
  local c = character()
  return ns.ClassBuffs.BlessingOrder(myClass(), c and c.blessingOrder)
end

-- Whether the order is the character's own, not their class's.
function AskBuffButtons.CustomOrder()
  local c = character()
  return c and c.blessingOrder ~= nil or false
end

local function saved()
  ns.BuffBar.Queue()
  if ns.OptionsPage and ns.OptionsPage.Refresh then
    ns.OptionsPage.Refresh()
  end
end

-- Moves the blessing at position i up (delta -1) or down (+1).
function AskBuffButtons.MoveBlessing(i, delta)
  local c = character()
  local order = AskBuffButtons.BlessingOrder()
  local j = i + delta
  if not (c and order[i] and order[j]) then
    return
  end
  order[i], order[j] = order[j], order[i]
  c.blessingOrder = order
  saved()
end

-- Back to the class's order.
function AskBuffButtons.ResetBlessingOrder()
  local c = character()
  if c then
    c.blessingOrder = nil
    saved()
  end
end

-- The Shift-right-click menu on a paladin's ask button: the priority, and
-- a way to the options page to change it.
local function blessingMenu(root)
  root:CreateTitle("Your blessing priority")
  for i, kind in ipairs(AskBuffButtons.BlessingOrder()) do
    root:CreateTitle(i .. ". Blessing of " .. kind)
  end
  root:CreateButton("Change the order", function()
    ns.OptionsPage.OpenBuffBar()
  end)
end

local function button(a)
  local buff = ns.ClassBuffs.AskFor(a.key, a.blessing)
  local lines = {
    string.format("You don't have %s, and %s can give it.", buff.name, a.from),
    string.format('Click to whisper them: "%s"', ns.ClassBuffs.AskText(a.key, a.blessing)),
  }
  if a.blessing then
    lines[#lines + 1] = "Asked by your blessing priority, one kind from each paladin."
  end
  return {
    key = "ask-" .. a.key .. (a.blessing and "-" .. a.from or ""),
    icon = buff.icon,
    badge = "?",
    onClick = function()
      ask(a)
    end,
    menu = a.blessing and blessingMenu or nil,
    menuHint = a.blessing and "your blessing priority, or options" or nil,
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
    ipairs(ns.ClassBuffs.ToAsk(me.class, me, party, asked, ns.Game.Now(), AskBuffButtons.BlessingOrder()))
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
