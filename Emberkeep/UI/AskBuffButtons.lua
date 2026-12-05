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

local function button(a)
  local buff = ns.ClassBuffs.AskFor(a.key, a.blessing)
  return {
    key = "ask-" .. a.key .. (a.blessing and "-" .. a.from or ""),
    icon = buff.icon,
    badge = "?",
    onClick = function()
      ask(a)
    end,
    tooltip = {
      title = "Ask for " .. buff.name,
      lines = {
        string.format("You don't have %s, and %s can give it.", buff.name, a.from),
        string.format('Click to whisper them: "%s"', ns.ClassBuffs.AskText(a.key, a.blessing)),
      },
    },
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
  for _, a in ipairs(ns.ClassBuffs.ToAsk(me.class, me, party, asked, ns.Game.Now())) do
    list[#list + 1] = button(a)
  end
  return list
end

-- For the specs: forget who was asked.
function AskBuffButtons.Forget()
  asked = {}
end

ns.BuffBar.AddSource(AskBuffButtons.List)
