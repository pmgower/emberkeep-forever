-- LootMessage: reads your own loot out of chat messages. Pure Lua.
--
-- The game says what you looted only as chat text, built from format strings
-- like LOOT_ITEM_SELF ("You receive loot: %s."). This turns the client's own
-- format strings into patterns, so it reads any language, and it never matches
-- other players' loot, items pushed into your bags (quest rewards, vendor buys)
-- or crafting.
local _, ns = ...
ns = ns or {}
local LootMessage = {}
ns.LootMessage = LootMessage

-- "You receive loot: %sx%d." -> "^You receive loot: (.+)x(%d+)%.$"
function LootMessage.Pattern(fmt)
  local p = fmt:gsub("%%%d?%$?([sd])", "\0%1") -- "%s", "%d" and "%1$s" forms
  p = p:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
  p = p:gsub("%z([sd])", function(kind)
    return kind == "d" and "(%d+)" or "(.+)"
  end)
  return "^" .. p .. "$"
end

local Parser = {}
Parser.__index = Parser

-- strings: the client's YOU_LOOT_MONEY, LOOT_MONEY_SPLIT, YOU_LOOT_MONEY_GUILD,
-- LOOT_MONEY_SPLIT_GUILD, LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE, and the
-- GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT unit formats. Missing ones are skipped.
function LootMessage.New(strings)
  local self = setmetatable({ coin = {}, items = {}, units = {} }, Parser)
  -- Guild variants first: they hold a second amount (the guild's cut) that
  -- isn't yours.
  for _, key in ipairs({
    "YOU_LOOT_MONEY_GUILD",
    "LOOT_MONEY_SPLIT_GUILD",
    "YOU_LOOT_MONEY",
    "LOOT_MONEY_SPLIT",
  }) do
    if type(strings[key]) == "string" then
      self.coin[#self.coin + 1] = LootMessage.Pattern(strings[key])
    end
  end
  if type(strings.LOOT_ITEM_SELF_MULTIPLE) == "string" then
    self.items[#self.items + 1] =
      { pattern = LootMessage.Pattern(strings.LOOT_ITEM_SELF_MULTIPLE), multiple = true }
  end
  if type(strings.LOOT_ITEM_SELF) == "string" then
    self.items[#self.items + 1] = { pattern = LootMessage.Pattern(strings.LOOT_ITEM_SELF) }
  end
  self.units = { gold = strings.GOLD_AMOUNT, silver = strings.SILVER_AMOUNT, copper = strings.COPPER_AMOUNT }
  return self
end

-- Copper you looted, from a CHAT_MSG_MONEY text, or nil.
function Parser:Coin(text)
  if type(text) ~= "string" then
    return nil
  end
  for _, pattern in ipairs(self.coin) do
    local amount = text:match(pattern)
    if amount then
      return ns.Money.Parse(amount, self.units)
    end
  end
  return nil
end

-- The item link and count you looted, from a CHAT_MSG_LOOT text, or nil.
function Parser:Item(text)
  if type(text) ~= "string" then
    return nil
  end
  for _, it in ipairs(self.items) do
    local link, count = text:match(it.pattern)
    if link then
      return link, it.multiple and tonumber(count) or 1
    end
  end
  return nil
end

-- The item id inside a link ("|Hitem:2592:..."), or nil.
function LootMessage.ItemId(link)
  local id = type(link) == "string" and link:match("|Hitem:(%d+)")
  return id and tonumber(id) or nil
end

return LootMessage
