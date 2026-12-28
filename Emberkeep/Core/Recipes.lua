-- Recipes: the recipes each character knows, per profession. Pure Lua. The
-- game only lists a profession's recipes while its window is open, so the
-- adapter hands over a reading then, and this keeps it until the next one.
-- Saved as c.recipes[profession key] = { at, list = { [recipe id] = recipe } },
-- under the same key as the profession's skill (Professions.Key).
local _, ns = ...
ns = ns or {}
local Recipes = {}
ns.Recipes = Recipes

-- Professions without a recipe list of their own.
local NO_RECIPES = { Herbalism = true, Skinning = true, Fishing = true }

function Recipes.HasRecipes(key)
  return not NO_RECIPES[key]
end

local function copyReagents(list)
  if type(list) ~= "table" or #list == 0 then
    return nil
  end
  local out = {}
  for i, g in ipairs(list) do
    out[i] = { item = g.item, count = g.count }
  end
  return out
end

local function sameReagents(a, b)
  if a == nil or b == nil then
    return a == b
  end
  if #a ~= #b then
    return false
  end
  for i, g in ipairs(a) do
    if g.item ~= b[i].item or g.count ~= b[i].count then
      return false
    end
  end
  return true
end

local function copy(r)
  return {
    name = r.name,
    icon = r.icon,
    category = r.category,
    order = r.order,
    difficulty = r.difficulty,
    item = r.item,
    reagents = copyReagents(r.reagents),
  }
end

local function same(a, b)
  return a.name == b.name
    and a.icon == b.icon
    and a.category == b.category
    and a.order == b.order
    and a.difficulty == b.difficulty
    and a.item == b.item
    and sameReagents(a.reagents, b.reagents)
end

-- reading: { line, name, recipes = { { id, name, icon, category, order,
-- difficulty, item = the item it makes or nil,
-- reagents = { { item, count } } or nil } } }, the learned recipes of the open profession window.
-- Professions: ns.Professions, for the key. An empty reading is ignored: the
-- list may not be loaded yet, and it would look like recipes were forgotten.
-- Returns true if it changed anything.
function Recipes.Observe(c, reading, now, Professions)
  if not (reading and reading.recipes and #reading.recipes > 0) then
    return false
  end
  local key = Professions.Key(reading.line, reading.name)
  if not key then
    return false
  end
  c.recipes = c.recipes or {}
  local old = c.recipes[key] and c.recipes[key].list or {}
  local list, changed, count = {}, false, 0
  for _, r in ipairs(reading.recipes) do
    if r.id and r.name then
      list[r.id] = copy(r)
      count = count + 1
      if not (old[r.id] and same(old[r.id], list[r.id])) then
        changed = true
      end
    end
  end
  for _ in pairs(old) do
    count = count - 1
  end
  c.recipes[key] = { at = now, list = list }
  return changed or count ~= 0
end

-- A recipe just learned: added to its profession, if that has been read.
-- Before then a single recipe would look like the whole list.
function Recipes.Learn(c, reading, now, Professions)
  local r = reading and reading.recipes and reading.recipes[1]
  if not (r and r.id and r.name) then
    return false
  end
  local key = Professions.Key(reading.line, reading.name)
  local saved = key and c.recipes and c.recipes[key]
  if not saved then
    return false
  end
  saved.list[r.id] = copy(r)
  saved.at = now
  return true
end

local function count(list)
  local n = 0
  for _ in pairs(list) do
    n = n + 1
  end
  return n
end

-- A character's professions that have recipes, in the Professions tab's column
-- order: { { key, skill = { name, skill, max } } }.
function Recipes.ProfessionsOf(c, Professions)
  local skills, out = c.professions and c.professions.skills or {}, {}
  for _, column in ipairs(Professions.Columns({ c })) do
    if skills[column.key] and Recipes.HasRecipes(column.key) then
      out[#out + 1] = { key = column.key, skill = skills[column.key] }
    end
  end
  return out
end

-- The other characters who know a recipe, highest level first, as keys.
function Recipes.AlsoKnownBy(store, keys, id, profession, except)
  local out = {}
  for _, key in ipairs(keys) do
    local saved = store[key].recipes and store[key].recipes[profession]
    if key ~= except and saved and saved.list[id] then
      out[#out + 1] = key
    end
  end
  return out
end

-- What the recipes page shows for one character's profession:
-- { state = "none" (no recipe list), "unread" or "list", at, total, shown,
--   categories = { { name, recipes = { { id, name, icon, difficulty, reagents,
--   fromBags, withBank } } } } }, the last two as Recipes.Craftable gives them.
-- Categories in the game's order, recipes by name. search (any case) keeps
-- only recipes with it in their name.
function Recipes.View(c, key, search)
  if not Recipes.HasRecipes(key) then
    return { state = "none", categories = {}, total = 0, shown = 0 }
  end
  local saved = c.recipes and c.recipes[key]
  if not saved then
    return { state = "unread", categories = {}, total = 0, shown = 0 }
  end
  local find = search and search:lower() or ""
  local have = Recipes.Have(c)
  local byName, categories, shown = {}, {}, 0
  for id, r in pairs(saved.list) do
    if find == "" or r.name:lower():find(find, 1, true) then
      local name = r.category or "Other"
      local cat = byName[name]
      if not cat then
        cat = { name = name, order = r.category and (r.order or 0) or math.huge, recipes = {} }
        byName[name] = cat
        categories[#categories + 1] = cat
      end
      local entry = {
        id = id,
        name = r.name,
        icon = r.icon,
        difficulty = r.difficulty,
        reagents = r.reagents,
        item = r.item,
      }
      entry.fromBags, entry.withBank = Recipes.Craftable(r, have)
      cat.recipes[#cat.recipes + 1] = entry
      shown = shown + 1
    end
  end
  table.sort(categories, function(a, b)
    if a.order ~= b.order then
      return a.order < b.order
    end
    return a.name < b.name
  end)
  for _, cat in ipairs(categories) do
    table.sort(cat.recipes, function(a, b)
      return a.name < b.name
    end)
  end
  return { state = "list", at = saved.at, total = count(saved.list), shown = shown, categories = categories }
end

local function itemId(link)
  return tonumber(tostring(link or ""):match("item:(%d+)"))
end

-- What a character had when their bags and bank were last read, by item id:
-- { bags = { [id] = count }, bank = { [id] = count } }.
function Recipes.Have(c)
  local have = { bags = {}, bank = {} }
  for place, counts in pairs(have) do
    for _, item in ipairs(c[place] and c[place].items or {}) do
      local id = itemId(item.link)
      if id then
        counts[id] = (counts[id] or 0) + (item.count or 1)
      end
    end
  end
  return have
end

-- How many times a recipe can be made from what a character has: from the
-- bags alone, and with the bank too. nil when its reagents aren't saved.
function Recipes.Craftable(r, have)
  if not (r.reagents and #r.reagents > 0) then
    return nil
  end
  local fromBags, withBank = math.huge, math.huge
  for _, g in ipairs(r.reagents) do
    local bags = have.bags[g.item] or 0
    local bank = have.bank[g.item] or 0
    fromBags = math.min(fromBags, math.floor(bags / g.count))
    withBank = math.min(withBank, math.floor((bags + bank) / g.count))
  end
  return fromBags, withBank
end

-- Who can make each item, from every character's saved recipes:
-- { [item id] = { { key, profession } } }, characters by key. Built once and
-- kept, since item tooltips ask often.
function Recipes.Makers(characters)
  local index = {}
  for key, c in pairs(characters) do
    for profession, saved in pairs(type(c) == "table" and c.recipes or {}) do
      for _, r in pairs(saved.list) do
        if r.item then
          local makers = index[r.item] or {}
          index[r.item] = makers
          makers[#makers + 1] = { key = key, profession = profession }
        end
      end
    end
  end
  for _, makers in pairs(index) do
    table.sort(makers, function(a, b)
      return a.key < b.key
    end)
  end
  return index
end

-- Every saved recipe, once per recipe, with who knows it: { { id, name, icon,
-- item, profession, makers = { { key, difficulty } } } }, by name. keep(r)
-- says which to include, given { name (lower case), profession }.
function Recipes.All(characters, keep)
  local byId, list = {}, {}
  for key, c in pairs(characters) do
    for profession, saved in pairs(type(c) == "table" and c.recipes or {}) do
      for id, r in pairs(saved.list) do
        local entry = byId[id]
        if not entry and keep({ name = r.name:lower(), profession = profession:lower() }) then
          entry =
            { id = id, name = r.name, icon = r.icon, item = r.item, profession = profession, makers = {} }
          byId[id] = entry
          list[#list + 1] = entry
        end
        if entry then
          entry.makers[#entry.makers + 1] = { key = key, difficulty = r.difficulty }
        end
      end
    end
  end
  table.sort(list, function(a, b)
    if a.name ~= b.name then
      return a.name < b.name
    end
    return a.id < b.id
  end)
  for _, entry in ipairs(list) do
    table.sort(entry.makers, function(a, b)
      return a.key < b.key
    end)
  end
  return list
end

return Recipes
