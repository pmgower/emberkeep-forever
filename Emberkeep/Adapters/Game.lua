-- Game: reads what the game knows about the logged-in character right now and
-- hands it to Core as a sighting. The only file that asks the game about the
-- character, so a Forever API change lands here alone.
local _, ns = ...
local Game = {}
ns.Game = Game

local secret = issecretvalue or function()
  return false
end

-- A value the client hides from addons (a "secret value") reads as nil.
local function plain(v)
  if v == nil or secret(v) then
    return nil
  end
  return v
end

-- WoW Forever reports an empty realm name, so try the other ways the client
-- names the realm and fall back to one fixed name. Every character then
-- still gets a stable key ("Jango-Forever").
Game.DEFAULT_REALM = "Forever"

local function nonEmpty(v)
  v = plain(v)
  return type(v) == "string" and v ~= "" and v or nil
end

function Game.Realm()
  local fromFull = UnitFullName and select(2, UnitFullName("player"))
  return nonEmpty(GetRealmName())
    or nonEmpty(GetNormalizedRealmName and GetNormalizedRealmName())
    or nonEmpty(fromFull)
    or Game.DEFAULT_REALM
end

-- On Forever, UnitName's second value is the character's surname, not a
-- realm (Forever names have two parts; AllTheThings issue #2630).
function Game.Sighting()
  local class, classFile = UnitClass("player")
  local first, second = UnitName("player")
  return {
    name = plain(first),
    surname = nonEmpty(second),
    realm = Game.Realm(),
    class = plain(class),
    classFile = plain(classFile),
    race = plain(UnitRace("player")),
    raceId = plain(select(3, UnitRace("player"))),
    sex = plain(UnitSex and UnitSex("player")),
    faction = plain(UnitFactionGroup("player")),
    level = plain(UnitLevel("player")),
    money = plain(GetMoney()),
    zone = plain(GetRealZoneText()),
    subzone = plain(GetSubZoneText and GetSubZoneText()),
    mapId = plain(C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")),
  }
end

-- The world map's art for a zone, for the Character tab's card: its tiles'
-- files in rows, the tile size and the whole map's size. nil when the game
-- has none for that map.
function Game.MapArt(mapId)
  local M = C_Map
  if not (M and M.GetMapArtLayers and M.GetMapArtLayerTextures) then
    return nil
  end
  local ok, layers = pcall(M.GetMapArtLayers, mapId)
  local layer = ok and type(layers) == "table" and layers[1]
  if not (layer and plain(layer.tileWidth) and plain(layer.layerWidth)) then
    return nil
  end
  local ok2, tiles = pcall(M.GetMapArtLayerTextures, mapId, 1)
  if not (ok2 and type(tiles) == "table" and #tiles > 0) then
    return nil
  end
  local w, h, tileW, tileH = layer.layerWidth, layer.layerHeight, layer.tileWidth, layer.tileHeight
  if not (w > 0 and h > 0 and tileW > 0 and tileH > 0) then
    return nil
  end
  return { tiles = tiles, tileW = tileW, tileH = tileH, w = w, h = h }
end

-- The roster key of the character you're logged in on.
function Game.CurrentKey()
  local s = Game.Sighting()
  if not (s.name and s.realm) then
    return nil
  end
  return ns.Roster.Key(s.name, s.realm, s.surname)
end

function Game.Now()
  return time()
end

function Game.MaxLevel()
  return plain(GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
end

-- Legacy's Well Rested perk: trait node 110301 in the Legacy trees
-- (a trait config of type Generic). Node id as found in game by the author of
-- Alts Forever (MIT). Returns nil when it can't be read.
local WELL_RESTED_NODE = 110301

-- Several trees are Generic (Skyriding is one), so the Legacy config is the
-- one that has the Well Rested node. Returns the config and that node's info,
-- or nil when the game can't say.
local function legacyConfig()
  local T = C_Traits
  if not (T and T.GetConfigsByType and T.GetNodeInfo) then
    return nil
  end
  local generic = Enum and Enum.TraitConfigType and Enum.TraitConfigType.Generic or 3
  local ok, configs = pcall(T.GetConfigsByType, generic)
  if not (ok and type(configs) == "table") then
    return nil
  end
  for _, config in ipairs(configs) do
    config = plain(config)
    if config then
      local ok2, info = pcall(T.GetNodeInfo, config, WELL_RESTED_NODE)
      if ok2 and type(info) == "table" and plain(info.ID) == WELL_RESTED_NODE then
        return config, info
      end
    end
  end
  return nil
end

function Game.WellRestedRank()
  local _, info = legacyConfig()
  if not info then
    return nil
  end
  -- activeRank is what's committed; currentRank can include points
  -- placed in the window but not applied.
  local rank = plain(info.activeRank)
  if type(rank) ~= "number" then
    rank = plain(info.currentRank)
  end
  return type(rank) == "number" and rank or nil
end

-- This character's Legacy points: left to spend, and spent. The Legacy trees
-- share one currency; the first tree has none, so it's the first currency any
-- of them reports (checked in game by Alts Forever's author, 2026-10-12).
-- Returns nil when it can't be read.
function Game.LegacyPoints()
  local T = C_Traits
  local config = legacyConfig()
  if not (config and T.GetConfigInfo and T.GetTreeCurrencyInfo) then
    return nil
  end
  local ok, cinfo = pcall(T.GetConfigInfo, config)
  local trees = ok and type(cinfo) == "table" and cinfo.treeIDs
  if type(trees) ~= "table" then
    return nil
  end
  for _, tree in ipairs(trees) do
    local ok2, list = pcall(T.GetTreeCurrencyInfo, config, plain(tree), false)
    local cur = ok2 and type(list) == "table" and list[1]
    if type(cur) == "table" then
      local left, spent = plain(cur.quantity), plain(cur.spent)
      if type(left) == "number" and type(spent) == "number" then
        return left, spent
      end
    end
  end
  return nil
end

-- The committed rank of every Legacy perk on this character, { [node] = rank },
-- or nil when any tree can't be read (then nothing is known, not "no perks").
function Game.LegacyPerkRanks()
  local T = C_Traits
  local shared = legacyConfig()
  if not shared then
    return nil
  end
  local ranks = {}
  for _, tree in ipairs(ns.LegacyTrees.TREES) do
    -- The game's own window asks for a config per tree; they share one so far.
    local config = shared
    if T.GetConfigIDByTreeID then
      local ok, id = pcall(T.GetConfigIDByTreeID, tree.id)
      config = ok and plain(id) or shared
    end
    local read = false
    for _, perk in ipairs(tree.perks) do
      local ok, info = pcall(T.GetNodeInfo, config, perk.node)
      if ok and type(info) == "table" and plain(info.ID) == perk.node then
        local rank = plain(info.activeRank)
        if type(rank) ~= "number" then
          rank = plain(info.currentRank)
        end
        if type(rank) == "number" then
          ranks[perk.node], read = rank, true
        end
      end
    end
    if not read then
      return nil
    end
  end
  return ranks
end

-- Points the account has earned: the game keeps them as the renown level of a
-- hidden faction. nil when it can't be read; 0 is read as "not loaded yet".
local LEGACY_FACTION = 2802

function Game.LegacyEarned()
  local get = C_MajorFactions and C_MajorFactions.GetCurrentRenownLevel
  local ok, level = pcall(get or error, LEGACY_FACTION)
  level = ok and plain(level) or nil
  return type(level) == "number" and level > 0 and level or nil
end

-- A spell's icon, or the question mark.
function Game.SpellIcon(spell)
  local get = C_Spell and C_Spell.GetSpellTexture
  local ok, icon = pcall(get or error, spell)
  return ok and plain(icon) or 134400
end

-- The "Resting" aura the game gives while you lie in a Cozy Sleeping Bag
-- (checked in game on Forever, 2026-11-27). IsResting() is true there too, so
-- this aura is what tells a sleeping bag from an inn.
local SLEEPING_BAG_AURA = 1331671

-- Whether the player has that aura. Asks whichever aura API this client has.
function Game.InSleepingBag()
  local auras = C_UnitAuras
  if auras and auras.GetPlayerAuraBySpellID then
    local ok, aura = pcall(auras.GetPlayerAuraBySpellID, SLEEPING_BAG_AURA)
    if ok then
      return aura ~= nil
    end
  end
  if not UnitBuff then
    return false
  end
  -- Auras the game hides from addons (in combat) can make this throw.
  local ok, found = pcall(function()
    for i = 1, 40 do
      local name, _, _, _, _, _, _, _, _, spellId = UnitBuff("player", i)
      if not name then
        return false
      end
      if plain(spellId) == SLEEPING_BAG_AURA then
        return true
      end
    end
    return false
  end)
  return ok and found or false
end

-- Logging out sits you up out of the bag, so its aura goes during the logout
-- countdown while the game keeps the bag's rest. A bag seen this recently
-- still counts, or every alt logged out in one would be saved as at an inn.
Game.BAG_GRACE = 30
local bagSeenAt

-- A cheap read, so it can run on every XP change.
function Game.RestObservation()
  local resting = plain(IsResting())
  local now = time()
  local bag = false
  if resting then
    if Game.InSleepingBag() then
      bag, bagSeenAt = true, now
    else
      bag = bagSeenAt ~= nil and now - bagSeenAt <= Game.BAG_GRACE
    end
  end
  return {
    rested = plain(GetXPExhaustion()),
    xp = plain(UnitXP and UnitXP("player")),
    xpMax = plain(UnitXPMax("player")),
    resting = resting,
    bag = bag,
    at = now,
  }
end

-- /played time. The game answers RequestTimePlayed with TIME_PLAYED_MSG, and
-- every chat window prints that answer as two lines. Asking on each login
-- would spam chat, so while our own request is out the chat windows stop
-- listening for the answer, and listen again once it arrives (or after 10
-- seconds, if it never does).
local muted

function Game.PlayedAnswered()
  if not muted then
    return
  end
  for _, f in ipairs(muted) do
    f:RegisterEvent("TIME_PLAYED_MSG")
  end
  muted = nil
end

function Game.RequestPlayed()
  if not RequestTimePlayed or muted then
    return false
  end
  muted = {}
  for i = 1, NUM_CHAT_WINDOWS or 10 do
    local f = _G["ChatFrame" .. i]
    if f and f.IsEventRegistered and f:IsEventRegistered("TIME_PLAYED_MSG") then
      f:UnregisterEvent("TIME_PLAYED_MSG")
      muted[#muted + 1] = f
    end
  end
  RequestTimePlayed()
  if C_Timer and C_Timer.After then
    C_Timer.After(10, Game.PlayedAnswered)
  end
  return true
end

-- The skill list, for Professions.Observe: two main professions, then the
-- secondary ones, with a gap for each the character doesn't have.
function Game.Professions()
  if not (GetProfessions and GetProfessionInfo) then
    return nil
  end
  local reading = { list = {}, unread = false }
  local function add(index)
    if index == nil then
      return
    end
    local name, _, skill, max, _, _, line = GetProfessionInfo(index)
    name, skill = plain(name), plain(skill)
    max = plain(max)
    -- A learned profession is at least 1 of something; 0 means not loaded.
    if type(name) == "string" and (tonumber(skill) or 0) > 0 and (tonumber(max) or 0) > 0 then
      reading.list[#reading.list + 1] = { line = plain(line), name = name, skill = skill, max = max }
    else
      reading.unread = true
    end
  end
  local a, b, c, d, e, f = GetProfessions()
  add(a)
  add(b)
  add(c)
  add(d)
  add(e)
  add(f)
  return reading
end

-- The open profession window's recipes, for Recipes.Observe. Forever has the
-- modern C_TradeSkillUI (as Alts Forever reads it): the list is only there
-- while the window is open. nil when no window of the character's own is
-- ready (a linked or guild window shows someone else's recipes).
local function tradeSkills()
  local ts = C_TradeSkillUI
  if not (ts and ts.GetAllRecipeIDs and ts.GetRecipeInfo and ts.GetBaseProfessionInfo) then
    return nil
  end
  if ts.IsTradeSkillReady and not ts.IsTradeSkillReady() then
    return nil
  end
  if
    (ts.IsTradeSkillLinked and ts.IsTradeSkillLinked()) or (ts.IsTradeSkillGuild and ts.IsTradeSkillGuild())
  then
    return nil
  end
  return ts
end

local function professionName(info)
  if type(info) ~= "table" then
    return nil
  end
  return plain(info.professionName) or plain(info.parentProfessionName)
end

-- A category's name and the game's order for it, once per reading.
local function category(ts, id, seen)
  if id == nil or not ts.GetCategoryInfo then
    return nil
  end
  if seen[id] == nil then
    local ok, cat = pcall(ts.GetCategoryInfo, id)
    local name = ok and type(cat) == "table" and plain(cat.name)
    seen[id] = (type(name) == "string" and name ~= "") and { name = name, order = plain(cat.uiOrder) }
      or false
  end
  return seen[id] or nil
end

-- The item a recipe makes, or nil (an enchant makes none). The schematic's
-- field is the retail one, so the recipe's item link is the fallback.
local function madeItem(ts, id, schematic)
  local item = schematic and plain(schematic.outputItemID)
  if not item and ts.GetRecipeItemLink then
    local link = plain(ts.GetRecipeItemLink(id))
    item = type(link) == "string" and tonumber(link:match("|Hitem:(%d+)"))
  end
  return type(item) == "number" and item > 0 and item or nil
end

-- A recipe's reagents, { { item, count } }, or nil. Each slot's first item,
-- as Alts Forever reads them on Forever.
local function reagents(schematic)
  local slots = schematic and plain(schematic.reagentSlotSchematics)
  if type(slots) ~= "table" then
    return nil
  end
  local out = {}
  for _, slot in ipairs(slots) do
    local r = type(slot) == "table" and type(slot.reagents) == "table" and slot.reagents[1]
    local item = r and plain(r.itemID)
    local count = plain(slot.quantityRequired)
    if type(item) == "number" and type(count) == "number" and count > 0 then
      out[#out + 1] = { item = item, count = count }
    end
  end
  return #out > 0 and out or nil
end

-- One recipe as Core keeps it, or nil.
local function recipe(ts, id, seen)
  local r = ts.GetRecipeInfo(id)
  local name = type(r) == "table" and plain(r.name)
  if type(name) ~= "string" then
    return nil
  end
  local cat = category(ts, plain(r.categoryID), seen)
  local difficulty = plain(r.relativeDifficulty)
  local ok, schematic = pcall(ts.GetRecipeSchematic or error, id, false)
  schematic = ok and type(schematic) == "table" and schematic or nil
  return {
    id = id,
    name = name,
    icon = plain(r.icon),
    category = cat and cat.name,
    order = cat and type(cat.order) == "number" and cat.order or nil,
    difficulty = type(difficulty) == "number" and difficulty or nil,
    item = madeItem(ts, id, schematic),
    reagents = reagents(schematic),
  }
end

function Game.Recipes()
  local ts = tradeSkills()
  if not ts then
    return nil
  end
  local base = ts.GetBaseProfessionInfo()
  local name = professionName(base)
  if type(name) ~= "string" then
    return nil
  end
  local reading = { line = plain(base.professionID), name = name, recipes = {} }
  -- The list can hold another profession's recipes just after switching
  -- (Alts Forever saw it on Forever), so each learned one is checked.
  local function ours(id)
    if not ts.GetProfessionInfoByRecipeID then
      return true
    end
    return professionName(ts.GetProfessionInfoByRecipeID(id)) == name
  end
  local seen = {}
  for _, id in ipairs(ts.GetAllRecipeIDs() or {}) do
    id = plain(id)
    local info = id and ts.GetRecipeInfo(id)
    if type(info) == "table" and plain(info.learned) and ours(id) then
      local r = recipe(ts, id, seen)
      if r then
        reading.recipes[#reading.recipes + 1] = r
      end
    end
  end
  return reading
end

-- A recipe just learned (NEW_RECIPE_LEARNED), in the same shape, or nil.
function Game.Recipe(id)
  local ts = C_TradeSkillUI
  id = plain(id)
  if not (id and ts and ts.GetRecipeInfo and ts.GetProfessionInfoByRecipeID) then
    return nil
  end
  local info = ts.GetProfessionInfoByRecipeID(id)
  local name = professionName(info)
  local r = name and recipe(ts, id, {})
  if not r then
    return nil
  end
  return { line = plain(info.professionID), name = name, recipes = { r } }
end

-- How long each recipe's cooldown has left: fills in `left` (seconds) and
-- `isDay` on the ones that have one, and returns the list. GetRecipeCooldown is
-- undocumented, but Forever's own profession window asks it.
function Game.RecipeCooldowns(recipes)
  local get = C_TradeSkillUI and C_TradeSkillUI.GetRecipeCooldown
  for _, r in ipairs(get and recipes or {}) do
    local ok, left, isDay = pcall(get, r.id)
    left = ok and plain(left)
    if type(left) == "number" then
      r.left, r.isDay = ns.Cooldowns.Unwrap(left), plain(isDay) == true
    end
  end
  return recipes
end

-- A spell id from an event, or nil when the game hides it.
function Game.SpellId(id)
  id = plain(id)
  return type(id) == "number" and id or nil
end

-- The player's local time, for Core.
function Game.Date(format, at)
  return date(format, at)
end

-- What the Rested views need to know about this moment.
function Game.RestContext(db, now)
  return {
    maxLevel = Game.MaxLevel(),
    now = now or time(),
    currentKey = Game.CurrentKey(),
    hideSurnames = db.settings.hideSurnames,
    bagBuffOffline = db.bagBuffOffline,
  }
end

-- The player's buffs, as { name, spellId, count, duration, expires, points }.
-- Asks whichever aura API this client has.
local function readBuffs()
  local list = {}
  for i = 1, 40 do
    local name, count, duration, expires, spellId, points
    if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
      local aura = C_UnitAuras.GetBuffDataByIndex("player", i)
      if aura then
        name, count, duration = plain(aura.name), plain(aura.applications), plain(aura.duration)
        expires, spellId = plain(aura.expirationTime), plain(aura.spellId)
        points = type(aura.points) == "table" and plain(aura.points[1]) or nil
      end
    elseif UnitBuff then
      local n, _, c, _, d, e, _, _, _, id = UnitBuff("player", i)
      name, count, duration, expires, spellId = plain(n), plain(c), plain(d), plain(e), plain(id)
    end
    if not name then
      return list
    end
    list[#list + 1] = {
      name = name,
      spellId = spellId,
      count = count,
      duration = duration,
      expires = expires,
      points = points,
    }
  end
  return list
end

-- The player's buffs, or nil when the game wouldn't say: it hides auras from
-- addons in combat, and asking then throws an error.
function Game.PlayerBuffs()
  local ok, list = pcall(readBuffs)
  return ok and list or nil
end

-- The Cozy Sleeping Bag's XP buff, "Well-Rested" (see Core/XpBuffs.lua):
-- { stacks, left (seconds), spellId, count, points } while the player has
-- it, else nil. count and points are what the game said, for /emberkeep
-- debug. The second value is true when the game wouldn't say.
function Game.BagXpBuff()
  local list = Game.PlayerBuffs()
  if not list then
    return nil, true
  end
  local now = GetTime and GetTime() or 0
  for _, b in ipairs(list) do
    if ns.XpBuffs.IsBagXpBuff(b.name, b.duration, b.spellId) and tonumber(b.expires) then
      return {
        stacks = ns.XpBuffs.BagStacks(b.count, b.points),
        left = math.max(0, b.expires - now),
        spellId = b.spellId,
        count = b.count,
        points = b.points,
      },
        false
    end
  end
  return nil, false
end

-- Dead or a ghost: no buffs to remind of.
function Game.IsDead()
  return plain(UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) and true or false
end

-- True while combat locks protected frames, like the buff buttons.
function Game.InCombat()
  return InCombatLockdown and InCombatLockdown() and true or false
end
