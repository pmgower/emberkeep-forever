-- Money: copper amounts in and out of text. Pure Lua.
--
-- Parse reads the coin part of a loot message ("1 Gold, 18 Silver, 40 Copper")
-- using the client's own unit words, so it works in any language. Format
-- writes copper the short way the monitor shows it ("25g 70s").
local _, ns = ...
ns = ns or {}
local Money = {}
ns.Money = Money

-- The unit words in a format string like "%d Gold": everything but the number.
local function word(fmt)
  local w = fmt:gsub("%%d", ""):gsub("^%s+", ""):gsub("%s+$", "")
  return w
end

local function escape(s)
  return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
end

-- units: { gold = "%d Gold", silver = "%d Silver", copper = "%d Copper" }
-- (the client's GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT). Returns copper,
-- or nil when the text holds no coin at all.
function Money.Parse(text, units)
  if type(text) ~= "string" then
    return nil
  end
  local total, found = 0, false
  for unit, mult in pairs({ gold = 10000, silver = 100, copper = 1 }) do
    local fmt = units[unit]
    if fmt then
      local pattern = escape(fmt):gsub("%%%%d", "(%%d+)")
      local n = text:match(pattern)
      if not n and word(fmt) ~= "" then
        -- Spacing can differ from the format string; match the number before the bare word too.
        n = text:match("(%d+)%s*" .. escape(word(fmt)))
      end
      if n then
        total = total + tonumber(n) * mult
        found = true
      end
    end
  end
  return found and total or nil
end

-- "25g 70s", "18s 40c", "7c". Copper is dropped once there's gold.
function Money.Format(copper)
  copper = math.floor(tonumber(copper) or 0)
  local sign = copper < 0 and "-" or ""
  copper = math.abs(copper)
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  if g > 0 then
    return sign .. (s > 0 and string.format("%dg %02ds", g, s) or string.format("%dg", g))
  end
  if s > 0 then
    return sign .. (c > 0 and string.format("%ds %02dc", s, c) or string.format("%ds", s))
  end
  return sign .. c .. "c"
end

-- A rough figure for the first minutes, when the rate swings: "~12g".
function Money.Rough(copper)
  copper = math.floor(tonumber(copper) or 0)
  if copper >= 10000 then
    return "~" .. math.floor(copper / 10000 + 0.5) .. "g"
  end
  return "~" .. math.floor(copper / 100 + 0.5) .. "s"
end

return Money
