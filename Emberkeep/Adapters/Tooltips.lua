-- Tooltips: adds "Made by" to an item's tooltip, naming the alts with a saved
-- recipe that makes it. The only file that hooks the game's item tooltips.
local _, ns = ...
local Tooltips = {}
ns.Tooltips = Tooltips

local MAX_NAMES = 4 -- past this, "+N"
local makers -- Recipes.Makers, kept until recipes change

local secret = issecretvalue or function()
  return false
end

-- Saved recipes changed: build the index again when next asked.
function Tooltips.Invalidate()
  makers = nil
end

local function classColored(name, classFile)
  local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if c and c.colorStr then
    return "|c" .. c.colorStr .. name .. "|r"
  end
  return name
end

-- The line for an item, or nil when no alt can make it: "Aldric, Bramble".
function Tooltips.MadeBy(id)
  local db = ns.db
  if not (db and id) then
    return nil
  end
  makers = makers or ns.Recipes.Makers(db.characters)
  local list = makers[id]
  if not list then
    return nil
  end
  local names, seen = {}, {}
  for _, m in ipairs(list) do
    local c = db.characters[m.key]
    if c and not seen[m.key] then
      seen[m.key] = true
      if #names < MAX_NAMES then
        names[#names + 1] = classColored(ns.Roster.DisplayName(c, db.settings.hideSurnames), c.classFile)
      end
    end
  end
  local count = 0
  for _ in pairs(seen) do
    count = count + 1
  end
  if count == 0 then
    return nil
  end
  local text = table.concat(names, ", ")
  if count > #names then
    text = text .. " +" .. (count - #names)
  end
  return text
end

local function onItem(tooltip, data)
  if not (ns.db and ns.db.settings.madeByTooltip) then
    return
  end
  if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then
    return
  end
  if tooltip.IsForbidden and tooltip:IsForbidden() then
    return
  end
  local id = type(data) == "table" and data.id or nil
  if secret(id) then
    return
  end
  if not id and tooltip.GetItem then
    local _, link = tooltip:GetItem()
    id = type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
  end
  local text = Tooltips.MadeBy(id)
  if text then
    tooltip:AddDoubleLine("Made by", text, 1, 0.82, 0, 1, 1, 1)
    tooltip:Show() -- resize to the new line
  end
end

function Tooltips.Init()
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, onItem)
  elseif GameTooltip and GameTooltip.HookScript then
    GameTooltip:HookScript("OnTooltipSetItem", onItem)
    if ItemRefTooltip then
      ItemRefTooltip:HookScript("OnTooltipSetItem", onItem)
    end
  end
end

return Tooltips
