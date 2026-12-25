-- Commands: /emberkeep and its subcommands. Thin adapter over Core and the windows.
local addonName, ns = ...

local function say(text)
  DEFAULT_CHAT_FRAME:AddMessage("|cff9fd0ffEmberkeep:|r " .. text)
end
ns.Say = say

local function metadata(field)
  local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  return get and get(addonName, field) or nil
end

local commands
commands = {
  version = function()
    say(ns.Version.Line("version", metadata("Version")))
  end,
  remove = function(name)
    if name == "" then
      return say("type /emberkeep remove <name>")
    end
    local s = ns.Game.Sighting()
    local me = s.name and ns.Roster.DisplayName(s)
    local wanted = name:lower()
    if me and (wanted == me:lower() or wanted == s.name:lower()) then
      return say(
        "you're logged in on "
          .. me
          .. ", so they'd be added straight back. Remove them from another character."
      )
    end
    local n = ns.Roster.Forget(ns.db.characters, name)
    say(string.format("removed %d character(s) named %s", n, name))
    ns.MainWindow.RefreshIfShown()
  end,
  -- The command's old name, still accepted.
  forget = function(name)
    return commands.remove(name)
  end,
  -- What the game reports and what Emberkeep saved, for bug reports.
  debug = function()
    local s = ns.Game.Sighting()
    say(
      string.format(
        "you: name=%s surname=%s realm=%s level=%s class=%s",
        tostring(s.name),
        tostring(s.surname),
        tostring(s.realm),
        tostring(s.level),
        tostring(s.classFile)
      )
    )
    local ok, rest = pcall(ns.Game.RestObservation)
    if ok then
      say(
        string.format(
          "rest: rested=%s xpMax=%s resting=%s maxLevel=%s",
          tostring(rest.rested),
          tostring(rest.xpMax),
          tostring(rest.resting),
          tostring(ns.Game.MaxLevel())
        )
      )
    else
      say("rest read failed: " .. tostring(rest))
    end
    local db = ns.db
    if not db then
      return say("no saved data loaded (ADDON_LOADED didn't finish)")
    end
    local ok2, buff = pcall(ns.Game.BagXpBuff)
    if ok2 and buff then
      local line = "sleeping bag buff: %d stack(s), %ds left, spell %s (count %s, value %s)"
      local raw = { tostring(buff.count), tostring(buff.points) }
      say(string.format(line, buff.stacks, buff.left, tostring(buff.spellId), raw[1], raw[2]))
    else
      say("sleeping bag buff: not on you")
    end
    say("its timer while logged out: " .. (db.bagBuffOffline or "not measured yet"))
    local buffs = ns.Game.PlayerBuffs()
    for _, b in ipairs(buffs or {}) do
      say(string.format("buff %s: spell %s", tostring(b.name), tostring(b.spellId)))
    end
    local ok3, foods = pcall(ns.Items.FoodReport)
    for _, f in ipairs(ok3 and foods or {}) do
      say(
        string.format("food %d %s: xp food=%s, %s", f.id, tostring(f.name), tostring(f.fed), tostring(f.use))
      )
    end
    local ok4, heals = pcall(ns.Macros.Report)
    for _, line in ipairs(ok4 and heals or { "health macro read failed: " .. tostring(heals) }) do
      say(line)
    end
    local count = 0
    for key, c in pairs(db.characters) do
      count = count + 1
      say(string.format("saved %s: level=%s rest=%s", key, tostring(c.level), c.rest and "yes" or "no"))
    end
    say(count .. " character(s) saved")
    for _, e in ipairs(ns.App.errors) do
      say("|cffff6060error|r " .. e)
    end
  end,
  feedback = function()
    ns.App.OpenFeedback()
  end,
  options = function()
    ns.OptionsPage.Open()
  end,
  -- The Legacy popup on demand, even when it's turned off.
  legacy = function()
    if not ns.LegacyPopup.Show(true) then
      say("no Legacy points to spend on this character (or not read yet)")
    end
  end,
  -- The Party tab: each alt's duo and trio partners.
  party = function()
    ns.MainWindow.ShowFocus("party")
  end,
  partners = function()
    ns.MainWindow.ShowFocus("party")
  end,
  search = function(text)
    ns.MainWindow.Search(text)
  end,
  reset = function()
    if ns.Game.InCombat() then
      return say("that has to wait until combat ends")
    end
    ns.Window.ResetAll()
    ns.BuffBar.Reset()
    ns.XpBarUI.Reset()
    say("windows, buff buttons and the XP bar moved back to where they started")
  end,
  buffs = function()
    local s = ns.db.settings
    s.buffButtons = not s.buffButtons
    ns.BuffBar.Apply()
    say(s.buffButtons and "buff buttons on" or "buff buttons off")
  end,
  -- Each quest in the log and which pile the XP bar puts it in.
  quests = function()
    local list = ns.Experience.QuestList()
    if not list then
      return say("the game didn't give a quest log to read")
    end
    local names = { done = "ready to turn in", travel = "travel to turn in", open = "in progress" }
    for _, q in ipairs(list) do
      say(
        string.format(
          "%s (%d): %s XP, %s, complete=%s, objectives=%s",
          tostring(q.title),
          q.id,
          ns.XpBar.Number(q.xp),
          names[ns.XpBar.QuestKind(q)],
          tostring(q.complete),
          tostring(q.objectives)
        )
      )
    end
    say(#list .. " quest(s) in the log")
  end,
  xpbar = function()
    local s = ns.db.settings
    s.xpBar = not s.xpBar
    ns.XpBarUI.Apply()
    say(s.xpBar and "XP bar on" or "XP bar off: the game's bar is back (a /reload may tidy its layout)")
  end,
}

SLASH_EMBERKEEP1 = "/emberkeep"
SlashCmdList.EMBERKEEP = function(input)
  local cmd, rest = tostring(input or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = cmd:lower()
  if cmd == "" then
    return ns.MainWindow.Toggle()
  end
  local fn = commands[cmd]
  if fn then
    return fn(rest)
  end
  say(
    "/emberkeep opens the window. Also: party, search <item>, buffs, xpbar, quests, legacy, options,"
      .. " feedback, version, remove <name>, reset"
  )
end
