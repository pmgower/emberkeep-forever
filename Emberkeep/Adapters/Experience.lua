-- Experience: reads the logged-in character's XP, rested XP and quest XP for
-- the XP bar, as a reading Core/XpBar.lua understands.
--
-- Quest XP uses C_QuestLog (GetNumQuestLogEntries, GetInfo, IsComplete) and
-- GetQuestLogRewardXP(questID), the calls Forever's own XP bar addons use.
-- C_QuestLog.GetQuestObjectives tells "go and speak to" quests, which have no
-- objectives, from finished ones; Questie reads it on Forever the same way.
local _, ns = ...
local Experience = {}
ns.Experience = Experience

local secret = issecretvalue or function()
  return false
end

local function plain(v)
  if v == nil or secret(v) then
    return nil
  end
  return v
end

local function number(v)
  v = plain(v)
  return type(v) == "number" and v or nil
end

-- How many objective rows a quest has, or nil when the game can't say.
local function objectiveCount(Q, id)
  if not Q.GetQuestObjectives then
    return nil
  end
  local ok, rows = pcall(Q.GetQuestObjectives, id)
  return ok and type(rows) == "table" and #rows or nil
end

-- The quests in the log, each { id, title, xp, complete, objectives }, as
-- Core/XpBar.lua's QuestTotals takes them. nil when the game can't say.
function Experience.QuestList()
  local Q = C_QuestLog
  if not (Q and Q.GetNumQuestLogEntries and Q.GetInfo and Q.IsComplete and GetQuestLogRewardXP) then
    return nil
  end
  local list, seen = {}, {}
  local count = number(Q.GetNumQuestLogEntries()) or 0
  for i = 1, count do
    local info = Q.GetInfo(i)
    local id = info and not info.isHeader and not info.isHidden and number(info.questID)
    if id and not seen[id] then
      seen[id] = true
      list[#list + 1] = {
        id = id,
        title = plain(info.title),
        xp = number(GetQuestLogRewardXP(id)) or 0,
        complete = plain(Q.IsComplete(id)) and true or false,
        objectives = objectiveCount(Q, id),
      }
    end
  end
  return list
end

-- XP from the quests in the log: ready to turn in, to travel to turn in, and
-- still in progress, with how many of each. nil when the game can't say.
function Experience.Quests()
  local list = Experience.QuestList()
  return list and ns.XpBar.QuestTotals(list)
end

-- The logged-in character's saved record, for what App already reads and
-- keeps: their Well Rested rank and the sleeping bag buff. Auras aren't read
-- here, since the game hides them in combat (App reads them while resting).
local function character()
  local key = ns.db and ns.Game.CurrentKey()
  return key and ns.db.characters[key]
end

-- Everything the bar needs right now.
function Experience.Reading()
  local level = number(UnitLevel("player"))
  local xpMax = number(UnitXPMax("player"))
  local c = character()
  local rank = c and tonumber(c.wellRested) or 0
  local r = {
    level = level,
    maxLevel = ns.Game.MaxLevel(),
    xp = number(UnitXP and UnitXP("player")),
    xpMax = xpMax,
    rested = number(GetXPExhaustion()) or 0,
  }
  if xpMax and xpMax > 0 then
    r.restCap = xpMax * ns.Rest.CAP * (1 + ns.Rest.WELL_RESTED_STEP * rank)
  end
  local ok, quests = pcall(Experience.Quests)
  if ok and quests then
    for k, v in pairs(quests) do
      r[k] = v
    end
  end
  local buff = c and ns.Rest.BagBuff(c, ns.Game.Now(), true)
  r.bagStacks = buff and buff.stacks or 0
  return r
end
