-- Contacts: reads your friends list and your party into
-- EmberkeepDB.partners.contacts, so a partner's level is known even when
-- they aren't in your guild. Read-only. Loads after App.lua.
local _, ns = ...
local Contacts = {}
ns.Contacts = Contacts

local secret = issecretvalue or function()
  return false
end

local function plain(v)
  if v == nil or secret(v) then
    return nil
  end
  return v
end

-- What the friends list reports. Offline friends read level 0.
function Contacts.Friends()
  local list = {}
  local F = C_FriendList
  if not (F and F.GetNumFriends and F.GetFriendInfoByIndex) then
    return list
  end
  for i = 1, plain(F.GetNumFriends()) or 0 do
    local info = F.GetFriendInfoByIndex(i)
    local name = info and plain(info.name)
    if name then
      list[#list + 1] = {
        name = name,
        level = plain(info.level),
        class = plain(info.className),
        online = plain(info.connected) == true,
      }
    end
  end
  return list
end

-- Who's in your party or raid, not counting you.
function Contacts.Party()
  local list = {}
  local n = plain(GetNumGroupMembers and GetNumGroupMembers()) or 0
  local raid = IsInRaid and IsInRaid()
  for i = 1, n do
    local unit = raid and ("raid" .. i) or ("party" .. i)
    if UnitExists(unit) and not UnitIsUnit(unit, "player") then
      local name = plain(UnitName(unit))
      local class, classFile = UnitClass(unit)
      if name then
        list[#list + 1] = {
          name = name,
          level = plain(UnitLevel(unit)),
          class = plain(class),
          classFile = plain(classFile),
          online = plain(UnitIsConnected(unit)) == true,
        }
      end
    end
  end
  return list
end

function Contacts.Read(source)
  if not ns.db then
    return
  end
  local list = source == "friend" and Contacts.Friends() or Contacts.Party()
  ns.Partners.ObserveContacts(ns.db.partners, list, source, ns.Game.Now())
  if ns.PartyView and ns.PartyView.IsShown() then
    ns.MainWindow.Render()
  end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("FRIENDLIST_UPDATE")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
frame:RegisterEvent("UNIT_LEVEL")
frame:SetScript("OnEvent", function(_, event)
  local ok, err = pcall(function()
    if event == "PLAYER_ENTERING_WORLD" then
      -- Asks the server for the friends list; FRIENDLIST_UPDATE brings it.
      if C_FriendList and C_FriendList.ShowFriends then
        C_FriendList.ShowFriends()
      end
      Contacts.Read("party")
    elseif event == "FRIENDLIST_UPDATE" then
      Contacts.Read("friend")
    else
      Contacts.Read("party")
    end
  end)
  if not ok and ns.App and ns.App.NoteError then
    ns.App.NoteError(ns.Feedback.ShortError(event .. ": " .. tostring(err)))
  end
end)
