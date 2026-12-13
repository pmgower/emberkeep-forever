-- Guild: a snapshot of your guild's members, so friends' levels can be read
-- later from SavedVariables without them installing anything.
-- Pure Lua. The adapter hands it what the guild roster reported just now; it
-- keeps the last good value of each field, so a blank read never wipes what
-- was saved, and a member who leaves the guild stays in the snapshot.
local _, ns = ...
ns = ns or {}
local Guild = {}
ns.Guild = Guild

local function present(v)
  return type(v) == "string" and v ~= ""
end

local function titleCase(word)
  return word:sub(1, 1):upper() .. word:sub(2):lower()
end

-- Who a character belongs to, from a guild note: "Jesus alt", "jeff's alt",
-- "Alt of Paul", "Paul main". nil when the note names nobody that way.
function Guild.OwnerFromNote(note)
  if not present(note) then
    return nil
  end
  local text = note:lower()
  local owner = text:match("^%s*([%a]+)'?s?%s+alt%f[%A]")
    or text:match("^%s*([%a]+)'?s?%s+main%f[%A]")
    or text:match("^%s*alt%s+of%s+([%a]+)")
  if not owner or owner == "alt" or owner == "main" then
    return nil
  end
  return titleCase(owner)
end

-- The owner of one member: a manual override (by full roster name or first
-- name) wins, then the public note, then the officer note.
function Guild.Owner(overrides, member)
  overrides = overrides or {}
  local first = Guild.FirstName(member.name)
  local manual = overrides[member.name] or (first and overrides[first])
  if present(manual) then
    return manual
  end
  return Guild.OwnerFromNote(member.note) or Guild.OwnerFromNote(member.officerNote)
end

-- "Jesus" from "Jesus-Doombringer". On Forever the part after the dash can be
-- the surname, not a realm.
function Guild.FirstName(rosterName)
  if not present(rosterName) then
    return nil
  end
  return (rosterName:gsub("%-.*$", ""))
end

local HOUR, DAY = 3600, 86400

-- When a member was last online, as a time() value. Online members are online
-- now. The roster only says "years, months, days, hours ago", so it's rough:
-- a month counts as 30 days and a year as 365.
function Guild.LastOnline(now, online, years, months, days, hours)
  if online then
    return now
  end
  local n = function(v)
    return type(v) == "number" and v > 0 and v or 0
  end
  if not (years or months or days or hours) then
    return nil
  end
  return now - (n(years) * 365 * DAY + n(months) * 30 * DAY + n(days) * DAY + n(hours) * HOUR)
end

-- members: a list of { name, level, class, classFile, note, officerNote,
-- online, offline = { years, months, days, hours } } as the roster reported
-- them. store: EmberkeepDB.guild. Returns how many members were saved; an
-- empty read (the roster not loaded yet) saves nothing.
function Guild.Observe(store, guildName, members, now)
  local saved = 0
  for _, m in ipairs(members or {}) do
    if present(m.name) then
      local c = store.members[m.name] or {}
      c.name = Guild.FirstName(m.name)
      if present(guildName) then
        c.guild = guildName
      end
      for _, field in ipairs({ "class", "classFile", "note" }) do
        if present(m[field]) then
          c[field] = m[field]
        end
      end
      if type(m.level) == "number" and m.level > 0 then
        c.level = m.level
      end
      c.owner = Guild.Owner(store.owners, m) or c.owner
      local off = m.offline or {}
      local last = Guild.LastOnline(now, m.online, off.years, off.months, off.days, off.hours)
      if last then
        c.lastOnline = last
      end
      c.seenAt = now
      store.members[m.name] = c
      saved = saved + 1
    end
  end
  return saved
end

-- Owners with their characters, each owner's list sorted by class then name.
-- Copies, so nothing a window adds ends up in SavedVariables.
function Guild.ByOwner(store)
  local owners, order = {}, {}
  for key, c in pairs(store.members) do
    if c.owner then
      if not owners[c.owner] then
        owners[c.owner] = {}
        order[#order + 1] = c.owner
      end
      local copy = { key = key }
      for k, v in pairs(c) do
        copy[k] = v
      end
      table.insert(owners[c.owner], copy)
    end
  end
  table.sort(order)
  local result = {}
  for _, owner in ipairs(order) do
    local list = owners[owner]
    table.sort(list, function(a, b)
      if tostring(a.class) ~= tostring(b.class) then
        return tostring(a.class) < tostring(b.class)
      end
      return tostring(a.key) < tostring(b.key)
    end)
    result[#result + 1] = { owner = owner, characters = list }
  end
  return result
end

return Guild
