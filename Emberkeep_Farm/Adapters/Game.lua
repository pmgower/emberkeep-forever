-- Game: the WoW API reads the farm module needs, in one place.
local _, ns = ...
local Game = {}
ns.Game = Game

-- Forever's secret values can't be compared or stored; treat them as unknown.
local function plain(v)
  if issecretvalue and issecretvalue(v) then
    return nil
  end
  return v
end

function Game.Now()
  return time()
end

-- Forever's realm name is empty, so a character is just its name here.
function Game.Name()
  return plain(UnitName("player"))
end

function Game.Level()
  return plain(UnitLevel("player"))
end

function Game.Class()
  local _, class = UnitClass("player")
  return plain(class)
end

function Game.Zone()
  return plain(GetRealZoneText and GetRealZoneText()) or ""
end

-- Where you are, as precisely as the game says: "Tarren Mill" over "Hillsbrad Foothills".
function Game.Place()
  local sub = plain(GetSubZoneText and GetSubZoneText())
  if sub and sub ~= "" then
    return sub
  end
  return Game.Zone()
end

-- True in a city or an inn.
function Game.IsResting()
  return plain(IsResting and IsResting()) and true or false
end

function Game.IsAFK()
  return plain(UnitIsAFK and UnitIsAFK("player")) and true or false
end

-- name, quality, sell price (copper for one) of an item, or nil while the
-- client hasn't loaded it yet (it asks for it; GET_ITEM_INFO_RECEIVED follows).
function Game.ItemInfo(id)
  local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not getInfo then
    return nil
  end
  local name, _, quality, _, _, _, _, _, _, _, sellPrice = getInfo(id)
  if not name then
    if C_Item and C_Item.RequestLoadItemDataByID then
      C_Item.RequestLoadItemDataByID(id)
    end
    return nil
  end
  return { name = name, quality = quality, sellPrice = tonumber(sellPrice) or 0 }
end

-- How many of an item are in your bags (not the bank), or nil if unknown.
function Game.ItemCount(id)
  local count = (C_Item and C_Item.GetItemCount) or GetItemCount
  return count and plain(count(id)) or nil
end

-- The item id on the cursor (picked up to move or destroy), or nil.
function Game.CursorItem()
  if not GetCursorInfo then
    return nil
  end
  local kind, id = GetCursorInfo()
  if kind == "item" then
    return plain(tonumber(id))
  end
  return nil
end

-- Calls fn after the game destroys the item on the cursor.
function Game.OnDestroy(fn)
  if hooksecurefunc and DeleteCursorItem then
    hooksecurefunc("DeleteCursorItem", fn)
  end
end

-- The client's own wording of loot messages, for LootMessage.New.
function Game.LootStrings()
  return {
    YOU_LOOT_MONEY = YOU_LOOT_MONEY,
    LOOT_MONEY_SPLIT = LOOT_MONEY_SPLIT,
    YOU_LOOT_MONEY_GUILD = YOU_LOOT_MONEY_GUILD,
    LOOT_MONEY_SPLIT_GUILD = LOOT_MONEY_SPLIT_GUILD,
    LOOT_ITEM_SELF = LOOT_ITEM_SELF,
    LOOT_ITEM_SELF_MULTIPLE = LOOT_ITEM_SELF_MULTIPLE,
    GOLD_AMOUNT = GOLD_AMOUNT,
    SILVER_AMOUNT = SILVER_AMOUNT,
    COPPER_AMOUNT = COPPER_AMOUNT,
  }
end

-- The quality's color as a hex string for |c escapes, or white.
function Game.QualityHex(quality)
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
  if c and c.hex then
    return c.hex
  end
  return "|cffffffff"
end
