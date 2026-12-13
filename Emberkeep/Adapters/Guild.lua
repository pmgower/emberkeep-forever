-- Guild: reads the guild roster into EmberkeepDB.guild. Read-only: it asks the
-- server for the roster and reads it, and never writes chat or notes.
-- Loads after App.lua, so ns.db is set by the time any event arrives.
local _, ns = ...
local GuildAdapter = {}
ns.GuildAdapter = GuildAdapter

local secret = issecretvalue or function()
  return false
end

local function plain(v)
  if v == nil or secret(v) then
    return nil
  end
  return v
end

-- GUILD_ROSTER_UPDATE fires for every login, logout and note change, so
-- several close together make one read.
local READ_DELAY = 2
local queued = false

local function canSeeOfficerNotes()
  local check = (C_GuildInfo and C_GuildInfo.CanViewOfficerNote) or CanViewOfficerNote
  return check and check() or false
end

-- What the roster reports right now, one entry per member it lists.
function GuildAdapter.Members()
  local total = plain(GetNumGuildMembers()) or 0
  local officer = canSeeOfficerNotes()
  local members = {}
  for i = 1, total do
    local name, _, _, level, class, _, note, officerNote, online, _, classFile = GetGuildRosterInfo(i)
    name = plain(name)
    if name then
      local years, months, days, hours = GetGuildRosterLastOnline(i)
      members[#members + 1] = {
        name = name,
        level = plain(level),
        class = plain(class),
        classFile = plain(classFile),
        note = plain(note),
        officerNote = officer and plain(officerNote) or nil,
        online = plain(online) and true or false,
        offline = { years = plain(years), months = plain(months), days = plain(days), hours = plain(hours) },
      }
    end
  end
  return members
end

function GuildAdapter.Read()
  if not (ns.db and IsInGuild()) then
    return 0
  end
  local guildName = plain(GetGuildInfo("player"))
  return ns.Guild.Observe(ns.db.guild, guildName, GuildAdapter.Members(), ns.Game.Now())
end

-- Ask the server for the roster; GUILD_ROSTER_UPDATE says when it's here.
-- The server ignores asks closer than about 10 seconds apart.
function GuildAdapter.Request()
  if not IsInGuild() then
    return
  end
  local ask = (C_GuildInfo and C_GuildInfo.GuildRoster) or GuildRoster
  if ask then
    ask()
  end
end

local function queueRead()
  if queued then
    return
  end
  if not (C_Timer and C_Timer.After) then
    return GuildAdapter.Read()
  end
  queued = true
  C_Timer.After(READ_DELAY, function()
    queued = false
    local ok, err = pcall(GuildAdapter.Read)
    if not ok and ns.App and ns.App.NoteError then
      ns.App.NoteError(ns.Feedback.ShortError("guild roster: " .. tostring(err)))
    end
  end)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("GUILD_ROSTER_UPDATE")
frame:SetScript("OnEvent", function(_, event)
  local ok, err = pcall(function()
    if event == "PLAYER_ENTERING_WORLD" then
      GuildAdapter.Request()
    else
      queueRead()
    end
  end)
  if not ok and ns.App and ns.App.NoteError then
    ns.App.NoteError(ns.Feedback.ShortError(event .. ": " .. tostring(err)))
  end
end)
