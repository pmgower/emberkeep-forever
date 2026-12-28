-- Cooldowns: profession cooldowns that last hours or days (transmutes,
-- Mooncloth, the Salt Shaker), for every alt. Pure Lua. The game only says how
-- long is left for the character you're on, so what's saved is the clock time
-- each one is ready, and everything else is worked out from that.
-- Saved as c.cooldowns[timer key] = { readyAt, total (seconds), profession,
-- name, made = recipe id last made on a shared timer, short }.
local _, ns = ...
ns = ns or {}
local Cooldowns = {}
ns.Cooldowns = Cooldowns

local HOUR = 3600
-- Shorter ones are ready again before you'd log back in for them, so only the
-- recipes window shows them.
Cooldowns.SHORT = 2 * HOUR
-- Readings of the same countdown differ by a second or so; less than this
-- isn't a change.
local DRIFT = 60

-- Transmutes lock each other: making one starts a timer all of them share.
local SHARED = { transmute = { name = "Transmute", profession = "Alchemy" } }

-- Recipes with a cooldown, by recipe (spell) id, from WoW Forever's client data
-- (build 1.60.1.70888). A recipe that isn't here is still kept once the game
-- reports it on cooldown.
local KNOWN = {
  [17187] = { seconds = 47 * HOUR, shared = "transmute" }, -- Arcanite
  [1317279] = { seconds = 47 * HOUR, shared = "transmute" }, -- Legionite
  [25146] = { seconds = 600, shared = "transmute" }, -- Elemental Fire
  [22430] = { seconds = 2 * HOUR, shared = "transmute" }, -- Refined Scale of Onyxia
  [11479] = { seconds = HOUR, profession = "Alchemy" }, -- Iron to Gold
  [11480] = { seconds = HOUR, profession = "Alchemy" }, -- Mithril to Truesilver
  [18560] = { seconds = 95 * HOUR, profession = "Tailoring" }, -- Mooncloth
}
for id = 17559, 17566 do -- the essence transmutes, such as Air to Fire
  KNOWN[id] = { seconds = 23 * HOUR, shared = "transmute" }
end

-- Items whose own cooldown goes with a profession, and the reagent they use up.
Cooldowns.ITEMS = {
  { id = 15846, name = "Salt Shaker", profession = "Leatherworking", uses = 8150 }, -- Deeprock Salt
}

-- Professions with a long cooldown to learn, and the skill from which an alt
-- whose recipes were never read is worth a line saying so.
local LEARNABLE = {
  { profession = "Alchemy", name = "Transmute", skill = 250 },
  { profession = "Tailoring", name = "Mooncloth", skill = 250 },
}

-- The game's clock wraps every 2^32 ms (49.7 days), which can put a time left
-- one whole turn out.
local WRAP = 4294967.296

function Cooldowns.Unwrap(left)
  if left > WRAP / 2 then
    return left - WRAP
  elseif left < -WRAP / 2 then
    return left + WRAP
  end
  return left
end

local function recipeKey(id)
  local known = KNOWN[id]
  return known and known.shared or ("recipe:" .. id)
end

local function itemKey(item)
  return "item:" .. item.id
end

local function hasProfession(c, key)
  local skills = c.professions and c.professions.skills
  return not skills or skills[key] ~= nil
end

local function savedRecipe(c, profession, id)
  local saved = c.recipes and c.recipes[profession]
  return saved and saved.list[id]
end

-- Reading -----------------------------------------------------------------

-- Every recipe a character knows, for the adapter to ask the game about:
-- { { id, name, profession } }.
function Cooldowns.Watched(c)
  local list = {}
  for profession, saved in pairs(c.recipes or {}) do
    for id, r in pairs(saved.list) do
      list[#list + 1] = { id = id, name = r.name, profession = profession }
    end
  end
  return list
end

-- The timer a recipe starts, if the character knows that recipe.
function Cooldowns.KeyOf(c, id)
  for _, saved in pairs(c.recipes or {}) do
    if saved.list[id] then
      return recipeKey(id)
    end
  end
  return nil
end

-- Saves one countdown. Returns true if it's new or its end moved.
local function save(c, key, left, now, entry)
  local had = c.cooldowns and c.cooldowns[key]
  entry.readyAt = math.floor(now + left + 0.5)
  local counting = had and had.readyAt > now
  if counting and math.abs(had.readyAt - entry.readyAt) <= DRIFT and (entry.made or had.made) == had.made then
    return false
  end
  if counting and not entry.made then
    -- The same countdown, read better: it still belongs to what was made.
    entry.made, entry.total, entry.short = had.made, had.total, had.short
  end
  entry.total = math.max(entry.total or 0, math.floor(left + 0.5))
  c.cooldowns = c.cooldowns or {}
  c.cooldowns[key] = entry
  return true
end

-- How long a shared timer runs when we didn't see what started it: the
-- shortest of the character's own recipes that explains the time left.
local function sharedTotal(c, key, left)
  local best
  for id, known in pairs(KNOWN) do
    if known.shared == key and known.seconds >= left - DRIFT then
      if savedRecipe(c, SHARED[key].profession, id) and (not best or known.seconds < best) then
        best = known.seconds
      end
    end
  end
  return best
end

-- readings: { { id, name, profession, left, isDay } }, left in seconds or nil
-- when the game gave none. made: { [timer key] = recipe id } for what was just
-- made; each is cleared once its countdown is saved.
-- No time left never ends a countdown: the game can say so before it has
-- loaded the cooldown, and these can't be cut short. Returns true if anything
-- changed.
function Cooldowns.Observe(c, readings, now, made)
  local longest = {}
  for _, r in ipairs(readings or {}) do
    if r.left and r.left > 0 then
      local key = recipeKey(r.id)
      if not longest[key] or r.left > longest[key].left then
        longest[key] = r
      end
    end
  end
  local changed = false
  for key, r in pairs(longest) do
    local shared, known = SHARED[key], KNOWN[r.id]
    local entry = { profession = r.profession, name = shared and shared.name or r.name }
    if shared then
      entry.made = made and made[key]
      local by = KNOWN[entry.made or 0]
      entry.total = by and by.seconds or sharedTotal(c, key, r.left)
    else
      entry.total = known and known.seconds
      entry.short = (known and known.seconds or (r.isDay and math.huge) or r.left) < Cooldowns.SHORT or nil
    end
    changed = save(c, key, r.left, now, entry) or changed
    if made then
      made[key] = nil
    end
  end
  return changed
end

-- An item's own cooldown (one of ITEMS): seconds left, and how long it runs.
function Cooldowns.ObserveItem(c, item, left, total, now)
  if not (left and left > 0) or not hasProfession(c, item.profession) then
    return false
  end
  return save(c, itemKey(item), left, now, { profession = item.profession, name = item.name, total = total })
end

-- Showing -----------------------------------------------------------------

-- Fills in where a timer stands: state "ready" (since readyAt, if it was ever
-- seen running) or "counting", with the seconds left and the share that's done.
local function stand(timer, entry, now)
  timer.state, timer.fill = "ready", 1
  if entry then
    timer.readyAt, timer.made = entry.readyAt, entry.made
    timer.short = timer.short or entry.short
    if entry.readyAt > now then
      timer.state, timer.left = "counting", entry.readyAt - now
      timer.fill = math.max(0, math.min(1, 1 - timer.left / math.max(1, entry.total or 1)))
    else
      timer.since = now - entry.readyAt
    end
  end
  return timer
end

local function byMost(a, b)
  if (a.withBank or 0) ~= (b.withBank or 0) then
    return (a.withBank or 0) > (b.withBank or 0)
  elseif a.name ~= b.name then
    return a.name < b.name
  end
  return a.id < b.id
end

-- A character's cooldowns: { { key, name, profession, shared, state, left,
-- readyAt, since, fill, made, recipes = { { id, name, fromBags, withBank } },
-- fromBags, withBank } }, by profession then name. A recipe they know shows as
-- ready until it's first seen on cooldown. Short ones are left out.
function Cooldowns.Timers(c, now)
  local saved, timers, byKey = c.cooldowns or {}, {}, {}
  local have
  local function add(key, timer)
    if not hasProfession(c, timer.profession) then
      return nil
    end
    byKey[key], timers[#timers + 1] = timer, timer
    timer.key = key
    return stand(timer, saved[key], now)
  end
  for id, known in pairs(KNOWN) do
    local shared = known.shared and SHARED[known.shared]
    local profession = shared and shared.profession or known.profession
    local r = savedRecipe(c, profession, id)
    if r and known.seconds >= Cooldowns.SHORT then
      local key = recipeKey(id)
      local timer = byKey[key]
        or add(key, {
          name = shared and shared.name or r.name,
          profession = profession,
          shared = shared ~= nil,
          recipes = {},
        })
      if timer then
        have = have or ns.Recipes.Have(c)
        local fromBags, withBank = ns.Recipes.Craftable(r, have)
        table.insert(timer.recipes, { id = id, name = r.name, fromBags = fromBags, withBank = withBank })
      end
    end
  end
  for _, item in ipairs(Cooldowns.ITEMS) do
    if hasProfession(c, item.profession) then
      have = have or ns.Recipes.Have(c)
      local function count(id)
        return have.bags[id] or 0, have.bank[id] or 0
      end
      local bags, bank = count(item.id)
      if saved[itemKey(item)] or bags + bank > 0 then
        local timer = add(itemKey(item), { name = item.name, profession = item.profession, recipes = {} })
        bags, bank = count(item.uses)
        timer.fromBags, timer.withBank = bags, bags + bank
      end
    end
  end
  -- Ones the client data didn't have, once seen running.
  for key, entry in pairs(saved) do
    if not byKey[key] and not entry.short and not SHARED[key] and not key:find("^item:") then
      local id = tonumber(key:match("^recipe:(%d+)"))
      local r = id and savedRecipe(c, entry.profession, id)
      if r then
        local timer = add(key, { name = r.name, profession = entry.profession, recipes = {} })
        if timer then
          have = have or ns.Recipes.Have(c)
          local fromBags, withBank = ns.Recipes.Craftable(r, have)
          timer.recipes[1] = { id = id, name = r.name, fromBags = fromBags, withBank = withBank }
        end
      end
    end
  end
  for _, timer in ipairs(timers) do
    table.sort(timer.recipes, byMost)
    -- What can be made: more of the last one made, else whichever they have most for.
    local pick = timer.recipes[1]
    for _, r in ipairs(timer.recipes) do
      if r.id == timer.made then
        pick = r
      end
    end
    if pick then
      timer.fromBags, timer.withBank = pick.fromBags, pick.withBank
      timer.madeName = pick.id == timer.made and Cooldowns.ShortName(pick.name) or nil
    end
  end
  table.sort(timers, function(a, b)
    if a.profession ~= b.profession then
      return a.profession < b.profession
    end
    return a.name < b.name
  end)
  return timers
end

-- "Arcanite" from "Transmute: Arcanite".
function Cooldowns.ShortName(name)
  return name:match(":%s*(.+)$") or name
end

-- Every alt's cooldowns: { ready, counting, unread }, each a list of rows. A
-- row is a timer as above with its alt's key; an unread one has key, name,
-- profession and skill, for an alt who may have one but whose recipes were
-- never read. keys: the alts in the order ready ones should show; counting
-- ones are soonest first.
function Cooldowns.List(store, keys, now)
  local out = { ready = {}, counting = {}, unread = {} }
  for _, key in ipairs(keys) do
    local c = store[key]
    for _, timer in ipairs(Cooldowns.Timers(c, now)) do
      timer.character = key
      table.insert(out[timer.state], timer)
    end
    for _, l in ipairs(LEARNABLE) do
      local skill = c.professions and c.professions.skills and c.professions.skills[l.profession]
      if skill and skill.skill >= l.skill and not (c.recipes and c.recipes[l.profession]) then
        table.insert(out.unread, { character = key, name = l.name, profession = l.profession, skill = skill })
      end
    end
  end
  for i, timer in ipairs(out.counting) do
    timer.order = i
  end
  table.sort(out.counting, function(a, b)
    if a.left ~= b.left then
      return a.left < b.left
    end
    return a.order < b.order
  end)
  return out
end

-- How many are ready across every character.
function Cooldowns.ReadyCount(store, now)
  local n = 0
  for _, c in pairs(store) do
    for _, timer in ipairs(Cooldowns.Timers(c, now)) do
      n = n + (timer.state == "ready" and 1 or 0)
    end
  end
  return n
end

-- One profession's cooldowns on a character, for the clock beside its skill:
-- "ready" when any is, "counting" when all are running, or nil with none.
-- Second value: the timers.
function Cooldowns.Marker(c, profession, now)
  local state, found = nil, {}
  for _, timer in ipairs(Cooldowns.Timers(c, now)) do
    if timer.profession == profession then
      found[#found + 1] = timer
      state = (state == "ready" or timer.state == "ready") and "ready" or "counting"
    end
  end
  return state, found
end

-- One recipe's cooldown on a character: { state, left, readyAt, seconds (how
-- long it runs, if known), shared }, short ones too, or nil if it has none.
function Cooldowns.Recipe(c, id, now)
  local known, key = KNOWN[id], recipeKey(id)
  local entry = c.cooldowns and c.cooldowns[key]
  if not (known or entry) then
    return nil
  end
  local shared = known ~= nil and known.shared ~= nil
  return stand({ seconds = known and known.seconds, shared = shared }, entry, now)
end

-- "47 hour cooldown", "10 minute cooldown".
function Cooldowns.Length(seconds)
  if seconds >= HOUR then
    return math.floor(seconds / HOUR + 0.5) .. " hour cooldown"
  end
  return math.floor(seconds / 60 + 0.5) .. " minute cooldown"
end

-- "Today 9:45 PM", "Wed 2:30 AM", "Dec 3 2:30 AM". date: the game's own, so
-- it's the player's local time.
function Cooldowns.When(at, now, date)
  local clock = date("%I:%M %p", at):gsub("^0", "")
  local day = date("%Y-%m-%d", at)
  if day == date("%Y-%m-%d", now) then
    return "Today " .. clock
  elseif day == date("%Y-%m-%d", now - 86400) then
    return "Yesterday " .. clock
  elseif math.abs(at - now) < 6 * 86400 then
    return date("%a ", at) .. clock
  end
  return date("%b ", at) .. date("%d ", at):gsub("^0", "") .. clock
end

-- Chat --------------------------------------------------------------------

-- The next time a countdown ends on any character, or nil.
function Cooldowns.NextReady(store, now)
  local soonest
  for _, c in pairs(store) do
    for _, timer in ipairs(Cooldowns.Timers(c, now)) do
      if timer.left and (not soonest or timer.readyAt < soonest) then
        soonest = timer.readyAt
      end
    end
  end
  return soonest
end

-- The rows that came ready after `from`, up to now.
function Cooldowns.CameReady(store, keys, from, now)
  local out = {}
  for _, timer in ipairs(Cooldowns.List(store, keys, now).ready) do
    if timer.readyAt and timer.readyAt > from then
      out[#out + 1] = timer
    end
  end
  return out
end

-- How many the login line names before it only counts the rest.
local NAMED = 5

-- "2 cooldowns ready: Pheubar Transmute, Dieb Salt Shaker.", or nil with none.
-- nameOf(key) is how the alt's name is written.
function Cooldowns.LoginText(ready, nameOf)
  if #ready == 0 then
    return nil
  end
  local names = {}
  for i = 1, math.min(NAMED, #ready) do
    names[i] = nameOf(ready[i].character) .. " " .. ready[i].name
  end
  local more = #ready > NAMED and (" and " .. (#ready - NAMED) .. " more") or ""
  local count = #ready == 1 and "1 cooldown ready: " or (#ready .. " cooldowns ready: ")
  return count .. table.concat(names, ", ") .. more .. "."
end

-- "Eiskalt can make Mooncloth again."
function Cooldowns.ReadyText(timer, nameOf)
  local who = nameOf(timer.character)
  if timer.shared then
    return who .. " can transmute again."
  elseif timer.key:find("^item:") then
    return who .. " can use the " .. timer.name .. " again."
  end
  return who .. " can make " .. Cooldowns.ShortName(timer.name) .. " again."
end

return Cooldowns
