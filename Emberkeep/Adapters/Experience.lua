-- Experience: reads the logged-in character's XP, rested XP and quest XP for
-- the XP bar, as a reading Core/XpBar.lua understands.
--
-- Quest XP uses C_QuestLog (GetNumQuestLogEntries, GetInfo, IsComplete) and
-- GetQuestLogRewardXP(questID), the calls Forever's own XP bar addons use.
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

-- XP from the quests in the log: ready to turn in, and still in progress,
-- with how many of each. nil when the game can't say.
function Experience.Quests()
  local Q = C_QuestLog
  if not (Q and Q.GetNumQuestLogEntries and Q.GetInfo and Q.IsComplete and GetQuestLogRewardXP) then
    return nil
  end
  local out = { done = 0, doneCount = 0, open = 0, openCount = 0 }
  local seen = {}
  local count = number(Q.GetNumQuestLogEntries()) or 0
  for i = 1, count do
    local info = Q.GetInfo(i)
    local id = info and not info.isHeader and not info.isHidden and number(info.questID)
    if id and not seen[id] then
      seen[id] = true
      local xp = number(GetQuestLogRewardXP(id)) or 0
      if xp > 0 then
        if plain(Q.IsComplete(id)) then
          out.done, out.doneCount = out.done + xp, out.doneCount + 1
        else
          out.open, out.openCount = out.open + xp, out.openCount + 1
        end
      end
    end
  end
  return out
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
    r.done, r.doneCount, r.open, r.openCount = quests.done, quests.doneCount, quests.open, quests.openCount
  end
  local buff = c and ns.Rest.BagBuff(c, ns.Game.Now(), true)
  r.bagStacks = buff and buff.stacks or 0
  return r
end
