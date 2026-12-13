-- Partners: who each of your alts levels with. A duo has one partner, a trio
-- two. Partners are other players' characters, picked from your friends list,
-- your guild (online or not) or your party, so they never need Emberkeep.
-- Pure Lua. Their levels come from three readings: the guild snapshot
-- (EmberkeepDB.guild, see Guild.lua), and contacts saved here from the
-- friends list and party, which only report a level while the player is online.
local _, ns = ...
ns = ns or {}
local Partners = {}
ns.Partners = Partners

Partners.SLOTS = { duo = 1, trio = 2 }

local function present(v)
  return type(v) == "string" and v ~= ""
end

-- "holypally" from "Holypally-Doombringer": names match on the first name,
-- any case, since the friends list, the guild and a party write them
-- differently (on Forever the part after the dash can be a surname).
function Partners.NameKey(name)
  if not present(name) then
    return nil
  end
  return (name:gsub("%-.*$", ""):lower())
end

-- One alt's picks: { duo = { name }, trio = { name, name } }, holes allowed.
function Partners.For(store, altKey)
  local p = store.alts[altKey]
  return {
    duo = p and p.duo and { p.duo[1] } or {},
    trio = p and p.trio and { p.trio[1], p.trio[2] } or {},
  }
end

-- Puts a character in one slot of an alt's duo or trio, or clears it with a
-- nil name. Returns false for a slot that doesn't exist.
function Partners.Set(store, altKey, group, index, name)
  local size = Partners.SLOTS[group]
  if not (size and type(index) == "number" and index >= 1 and index <= size) then
    return false
  end
  local p = store.alts[altKey] or {}
  p[group] = p[group] or {}
  p[group][index] = present(name) and name or nil
  if next(p[group]) == nil then
    p[group] = nil
  end
  store.alts[altKey] = next(p) and p or nil
  return true
end

-- contacts: a list of { name, class, classFile, level, online } as the
-- friends list or party reported them. source: "friend" or "party". A level
-- of 0 (an offline friend) never overwrites a saved one.
function Partners.ObserveContacts(store, contacts, source, now)
  for _, m in ipairs(contacts or {}) do
    local key = Partners.NameKey(m.name)
    if key then
      local c = store.contacts[key] or {}
      c.name = m.name:gsub("%-.*$", "")
      c[source] = true
      for _, field in ipairs({ "class", "classFile" }) do
        if present(m[field]) then
          c[field] = m[field]
        end
      end
      if type(m.level) == "number" and m.level > 0 then
        c.level, c.levelAt = m.level, now
      end
      c.online = m.online == true
      if m.online then
        c.lastOnline = now
      end
      store.contacts[key] = c
    end
  end
end

-- Everyone you can pick, merged by name: { name, class, classFile, level,
-- lastOnline, online, owner, guild, friend, party }. The newest level wins.
function Partners.Known(db)
  local byKey = {}
  local function entry(name)
    local key = Partners.NameKey(name)
    if not key then
      return nil
    end
    byKey[key] = byKey[key] or { key = key, name = name:gsub("%-.*$", "") }
    return byKey[key]
  end
  local guild = db.guild and db.guild.members or {}
  for rosterName, m in pairs(guild) do
    local e = entry(rosterName)
    if e then
      e.guild, e.owner = true, m.owner
      e.class, e.classFile = m.class or e.class, m.classFile or e.classFile
      e.level, e.levelAt = m.level, m.seenAt
      e.lastOnline = m.lastOnline
      -- Online at the last roster read.
      e.online = m.lastOnline ~= nil and m.lastOnline == m.seenAt
    end
  end
  local contacts = db.partners and db.partners.contacts or {}
  for _, c in pairs(contacts) do
    local e = entry(c.name)
    if e then
      e.friend, e.party = e.friend or c.friend, e.party or c.party
      e.class, e.classFile = e.class or c.class, e.classFile or c.classFile
      if c.level and (not e.level or (c.levelAt or 0) > (e.levelAt or 0)) then
        e.level, e.levelAt = c.level, c.levelAt
      end
      if c.lastOnline and c.lastOnline > (e.lastOnline or 0) then
        e.lastOnline = c.lastOnline
      end
      e.online = e.online or c.online
    end
  end
  return byKey
end

-- What's known about one partner by name, or a bare { name } when nothing is.
function Partners.Info(known, name)
  local key = Partners.NameKey(name)
  return key and known[key] or { name = name }
end

-- The chooser's list: who matches the typed text (any part of the name),
-- from the picked source ("all", "friend", "guild" or "party"), online at
-- the last read unless offline ones are shown. Sorted by the level nearest
-- `level`, then by name.
function Partners.Choices(known, opts)
  opts = opts or {}
  local text = (opts.text or ""):lower()
  local source = opts.source or "all"
  local list = {}
  for _, e in pairs(known) do
    local fromSource = source == "all" or e[source]
    local matches = text == "" or e.key:find(text, 1, true) ~= nil
    local online = opts.showOffline or e.online
    if fromSource and matches and online then
      list[#list + 1] = e
    end
  end
  local near = opts.level or 0
  table.sort(list, function(a, b)
    local da, db = math.abs((a.level or 999) - near), math.abs((b.level or 999) - near)
    if da ~= db then
      return da < db
    end
    return a.key < b.key
  end)
  return list
end

-- How far apart a group may drift before it's flagged, and the level it's
-- heading for (nil until the player sets one).
Partners.DEFAULT_GAP = 1

function Partners.Gap(store)
  local gap = tonumber(store.gap)
  return gap and gap >= 0 and math.floor(gap) or Partners.DEFAULT_GAP
end

function Partners.Goal(store)
  local goal = tonumber(store.goal)
  return goal and goal > 1 and math.floor(goal) or nil
end

-- Whether a group (you and your partners) is still together. members: a
-- list of { name, level, you } with the levels known; unknown levels are
-- left out. Returns { state = "together" | "apart" | "unknown", text }.
function Partners.Spread(members, gap)
  local known = {}
  for _, m in ipairs(members) do
    if type(m.level) == "number" and m.level > 0 then
      known[#known + 1] = m
    end
  end
  if #known < 2 then
    return { state = "unknown", text = "Levels not known yet" }
  end
  table.sort(known, function(a, b)
    if a.level ~= b.level then
      return a.level > b.level
    end
    return (a.you and 1 or 0) > (b.you and 1 or 0)
  end)
  local top, low = known[1], known[#known]
  local spread = top.level - low.level
  if spread <= gap then
    return {
      state = "together",
      text = spread == 0 and "Same level" or "Within " .. gap .. " level" .. (gap == 1 and "" or "s"),
    }
  end
  local levels = spread == 1 and "1 level" or (spread .. " levels")
  local text
  if low.you then
    text = "You're " .. levels .. " behind " .. top.name .. ": catch up"
  elseif top.you then
    text = "You're " .. levels .. " ahead of " .. low.name .. ": let them catch up"
  else
    text = top.name .. " is " .. levels .. " ahead of " .. low.name
  end
  return { state = "apart", text = text, spread = spread }
end

-- Levels left to the goal, never below 0; nil without a goal or a level.
function Partners.ToGo(level, goal)
  if not (goal and type(level) == "number" and level > 0) then
    return nil
  end
  return math.max(0, goal - level)
end

return Partners
