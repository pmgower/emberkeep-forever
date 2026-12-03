-- Junk: which grey items to sell at a vendor, and what to say about it. Pure Lua.
local _, ns = ...
ns = ns or {}
local Junk = {}
ns.Junk = Junk

-- The vendor's buyback tab holds the last 12 items sold.
Junk.BUYBACK = 12

local POOR = 0

-- Whether a bag slot holds junk: a grey item that's worth something, not
-- locked, and not part of a quest.
function Junk.IsJunk(slot)
  return slot.quality == POOR and (tonumber(slot.price) or 0) > 0 and not slot.locked and not slot.quest
end

-- The slots to sell, in bag order: at most `limit` of them when given, so
-- every one can still be bought back. Returns the picks, their value in
-- copper, and how much junk is left for the next visit.
function Junk.Pick(slots, limit)
  local picks, value, left = {}, 0, 0
  for _, slot in ipairs(slots or {}) do
    if Junk.IsJunk(slot) then
      if limit and #picks >= limit then
        left = left + 1
      else
        picks[#picks + 1] = slot
        value = value + slot.price * (tonumber(slot.count) or 1)
      end
    end
  end
  return picks, value, left
end

-- "Sold 7 junk items for 1g 23s." plus how many wait for the next visit.
function Junk.Summary(sold, value, left, Format)
  if sold == 0 then
    return nil
  end
  local m = Format.Money(value)
  local parts = {}
  for _, p in ipairs({ m.gold, m.silver, m.copper }) do
    if p ~= "" then
      parts[#parts + 1] = p
    end
  end
  local money = #parts > 0 and table.concat(parts, " ") or "0c"
  local text = string.format("Sold %d junk item%s for %s.", sold, sold == 1 and "" or "s", money)
  if left > 0 then
    text = text
      .. string.format(" %d more next time you open a vendor, so all of these can be bought back.", left)
  end
  return text
end

return Junk
