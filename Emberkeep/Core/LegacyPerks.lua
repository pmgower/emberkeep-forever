-- LegacyPerks: which Legacy perks each alt has, and the rows the Legacy view
-- draws from that. Pure Lua. The trees themselves are in LegacyTrees; points
-- earned and spent are in Legacy.
local _, ns = ...
ns = ns or {}
local LegacyPerks = {}
ns.LegacyPerks = LegacyPerks

-- Set on first use, so specs can load the files in any order.
local function trees()
  return ns.LegacyTrees.TREES
end

local byNode
local function perk(node)
  if not byNode then
    byNode = {}
    for _, tree in ipairs(trees()) do
      for _, p in ipairs(tree.perks) do
        byNode[p.node] = { perk = p, tree = tree }
      end
    end
  end
  local found = byNode[node]
  if found then
    return found.perk, found.tree
  end
end
LegacyPerks.Perk = perk

-- Saves the ranks of the character you're on: ranks is { [node] = rank }, or
-- nil when the game couldn't say. Only perks they have are kept. Returns true
-- when anything saved changed. Call after Legacy.Observe: a reading with no
-- perks at all, for a character with points spent, came before the trees
-- loaded, so it's ignored.
function LegacyPerks.Observe(c, ranks)
  if type(ranks) ~= "table" then
    return false
  end
  local new, any = {}, false
  for node, rank in pairs(ranks) do
    if type(rank) == "number" and rank > 0 then
      new[node], any = rank, true
    end
  end
  if not any and c.legacySpent ~= 0 then
    return false
  end
  local old = c.legacyPerks
  local changed = type(old) ~= "table"
  for node, rank in pairs(new) do
    changed = changed or old[node] ~= rank
  end
  for node in pairs(old or {}) do
    changed = changed or new[node] == nil
  end
  if changed then
    c.legacyPerks = new
  end
  return changed
end

function LegacyPerks.Read(c)
  return type(c.legacyPerks) == "table"
end

local function rankOf(c, node)
  return c.legacyPerks and c.legacyPerks[node] or 0
end

function LegacyPerks.SpentIn(c, tree)
  local n = 0
  for _, p in ipairs(tree.perks) do
    n = n + rankOf(c, p.node)
  end
  return n
end

-- Points the account has earned. The game counts them on their own, past what
-- one character can spend; the pool (spent + left) stands in until it's read.
function LegacyPerks.Earned(db)
  local pool = type(db.legacyPool) == "number" and db.legacyPool or nil
  local earned = type(db.legacyEarned) == "number" and db.legacyEarned or nil
  if pool and earned then
    return math.max(pool, earned)
  end
  return earned or pool
end

-- Points are never taken away, so a lower reading came too early.
function LegacyPerks.ObserveEarned(db, earned)
  if type(earned) ~= "number" or earned <= (db.legacyEarned or 0) then
    return false
  end
  db.legacyEarned = earned
  return true
end

-- The line above the lists, in two parts: "12 points" and the rest.
function LegacyPerks.Headline(db)
  local earned = LegacyPerks.Earned(db)
  if not earned then
    return nil, "Legacy points not read yet"
  end
  local spend = math.min(db.legacyPool or earned, ns.LegacyTrees.CAP)
  local points = earned == 1 and "1 point" or (earned .. " points")
  if spend < earned then
    return points, "earned by your account. Each alt can spend " .. spend .. "."
  end
  return points, "earned by your account. Each alt can spend " .. (earned == 1 and "it." or "all of them.")
end

-- One alt in the By alt list:
--   left    points to spend, nil when never read
--   spent   points spent, nil when never read
--   trees   points in each tree, nil until their perks are read
--   pips    { "left" | "unearned" | "spent" | 1 | 2 | 3 (a tree) }, one per
--           point they could ever spend
function LegacyPerks.Row(db, c)
  local left = ns.Legacy.Left(db, c)
  local row = { left = left, spent = left and c.legacySpent or nil, pips = {} }
  if not left then
    return row
  end
  local pips = row.pips
  if LegacyPerks.Read(c) then
    row.trees = {}
    for i, tree in ipairs(trees()) do
      row.trees[i] = LegacyPerks.SpentIn(c, tree)
      for _ = 1, row.trees[i] do
        pips[#pips + 1] = i
      end
    end
  end
  -- Points we know are spent but not on what: perks not read yet, or a perk
  -- newer than our list.
  while #pips < c.legacySpent do
    pips[#pips + 1] = "spent"
  end
  for _ = 1, left do
    pips[#pips + 1] = "left"
  end
  while #pips < ns.LegacyTrees.CAP do
    pips[#pips + 1] = "unearned"
  end
  return row
end

-- What still keeps a character from a perk: "5 points in Adventure", "full
-- Well Rested", or nil when it's open to them. The gate is named first, as
-- it's the further one.
local function missing(c, p, tree)
  local gate = ns.LegacyTrees.GATES[p.column]
  if LegacyPerks.SpentIn(c, tree) < gate then
    return gate .. " points in " .. tree.name
  end
  local before = p.needs and perk(p.needs)
  if before and rankOf(c, before.node) < #before.values then
    return "full " .. before.name
  end
  return nil
end

-- A perk for one alt: { perk, tree, rank, max, state, missing }. state is
-- "full", "can" (they have a point for it and it's open), "some" (begun, no
-- points left), "locked" or "none" (open, but no points left).
function LegacyPerks.State(db, c, node)
  local p, tree = perk(node)
  local rank, max = rankOf(c, node), #p.values
  local out = { perk = p, tree = tree, rank = rank, max = max, missing = missing(c, p, tree) }
  if rank >= max then
    out.state = "full"
  elseif out.missing then
    out.state = rank > 0 and "some" or "locked"
  elseif (ns.Legacy.Left(db, c) or 0) > 0 then
    out.state = "can"
  else
    out.state = rank > 0 and "some" or "none"
  end
  return out
end

-- The One alt screen: per tree { tree, spent, columns }, each column
-- { label, open, perks = State... }.
function LegacyPerks.Trees(db, c)
  local out = {}
  for i, tree in ipairs(trees()) do
    local spent = LegacyPerks.SpentIn(c, tree)
    local t = { tree = tree, spent = spent, columns = {} }
    for n, gate in ipairs(ns.LegacyTrees.GATES) do
      local open = spent >= gate
      local label = "Open from the start"
      if gate > 0 then
        label = (open and "Opened at " or "Opens at ") .. gate .. " points"
      end
      t.columns[n] = { label = label, open = open, perks = {} }
    end
    for _, p in ipairs(tree.perks) do
      local list = t.columns[p.column].perks
      list[#list + 1] = LegacyPerks.State(db, c, p.node)
    end
    out[i] = t
  end
  return out
end

-- The By perk grid for these characters (in order): the ones whose perks are
-- read, a row per perk { perk, tree, max, ranks }, and how many weren't read.
-- Perks nobody has are left out unless all is true.
function LegacyPerks.Grid(characters, all)
  local grid = { characters = {}, rows = {}, unread = 0 }
  for _, c in ipairs(characters) do
    if LegacyPerks.Read(c) then
      grid.characters[#grid.characters + 1] = c
    else
      grid.unread = grid.unread + 1
    end
  end
  for _, tree in ipairs(trees()) do
    for _, p in ipairs(tree.perks) do
      local row, any = { perk = p, tree = tree, max = #p.values, ranks = {} }, false
      for i, c in ipairs(grid.characters) do
        row.ranks[i] = rankOf(c, p.node)
        any = any or row.ranks[i] > 0
      end
      if any or all then
        grid.rows[#grid.rows + 1] = row
      end
    end
  end
  return grid
end

-- What a perk does at a rank: "rested XP builds 8% faster and ...".
function LegacyPerks.Effect(p, rank)
  return (p.text:gsub("#", tostring(p.values[rank])))
end

-- What a perk does, first and last rank: "Rank 1: ... Rank 5: ...".
function LegacyPerks.Describe(p)
  local max = #p.values
  if max == 1 then
    local text = LegacyPerks.Effect(p, 1)
    return text:sub(1, 1):upper() .. text:sub(2) .. "."
  end
  return string.format("Rank 1: %s. Rank %d: %s.", LegacyPerks.Effect(p, 1), max, LegacyPerks.Effect(p, max))
end

-- The strip under One alt: a status and what the perk does for them now and
-- next. name is the alt's.
function LegacyPerks.Explain(state, name)
  local p, rank = state.perk, state.rank
  local status
  if state.state == "full" then
    status = "Full"
  elseif state.state == "can" then
    status = name .. " can take " .. (rank > 0 and "the next rank" or "this") .. " now"
  elseif state.missing then
    status = "Needs " .. state.missing
  else
    status = "No points left"
  end
  if rank == 0 then
    return status, LegacyPerks.Describe(p)
  end
  local text = "Now: " .. LegacyPerks.Effect(p, rank) .. "."
  if rank < state.max then
    text = text .. " Next: " .. LegacyPerks.Effect(p, rank + 1) .. "."
  end
  return status, text
end

-- The account reward track: { earned, share (0 to 1 of the track), togo and
-- next (the reward), marks = { { at, name, share, got } } }, or nil until
-- the points are read.
function LegacyPerks.Rewards(db)
  local earned = LegacyPerks.Earned(db)
  if not earned then
    return nil
  end
  local rewards = ns.LegacyTrees.REWARDS
  local last = rewards[#rewards].at
  local out = { earned = earned, share = math.min(1, earned / last), marks = {} }
  for i, r in ipairs(rewards) do
    out.marks[i] = { at = r.at, name = r.name, share = r.at / last, got = earned >= r.at }
    if not out.next and earned < r.at then
      out.next, out.togo = r, r.at - earned
    end
  end
  return out
end

return LegacyPerks
