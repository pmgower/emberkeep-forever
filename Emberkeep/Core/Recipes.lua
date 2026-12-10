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

local function copy(r)
  return {
    name = r.name,
    icon = r.icon,
    category = r.category,
    order = r.order,
    difficulty = r.difficulty,
  }
end

local function same(a, b)
  return a.name == b.name
    and a.icon == b.icon
    and a.category == b.category
    and a.order == b.order
    and a.difficulty == b.difficulty
end

-- reading: { line, name, recipes = { { id, name, icon, category, order,
-- difficulty } } }, the learned recipes of the open profession window.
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

-- What the recipe window shows for one character's profession:
-- { state = "none" (no recipe list), "unread" or "list", at, total, shown,
--   categories = { { name, recipes = { { id, name, icon, difficulty } } } } }.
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
      cat.recipes[#cat.recipes + 1] = { id = id, name = r.name, icon = r.icon, difficulty = r.difficulty }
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

return Recipes
