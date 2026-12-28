-- Items: reads what the logged-in character is wearing, and looks up items by
-- link. The only file that asks the game about items.
local _, ns = ...
local Items = {}
ns.Items = Items

local secret = issecretvalue or function()
  return false
end

local function plain(v)
  if v == nil or secret(v) then
    return nil
  end
  return v
end

-- A reading for Gear.Observe: only the slots with something in them.
function Items.Worn()
  local reading = {}
  if not GetInventoryItemID then
    return reading
  end
  for _, slot in ipairs(ns.Gear.SLOTS) do
    local id = plain(GetInventoryItemID("player", slot.id))
    if id then
      local link = plain(GetInventoryItemLink("player", slot.id))
      -- A link whose name hasn't loaded reads "[]"; treat it as not loaded.
      if link and (ns.Gear.LinkName(link) or "") == "" then
        link = nil
      end
      reading[slot.id] = { id = id, link = link }
    end
  end
  return reading
end

-- Free slots count only bags that hold anything (family 0). The keyring's
-- items are listed, its slots aren't counted. "missing" says a link hasn't
-- loaded, so read again shortly.
-- Reads containers into a reading: items in slot order, and the free and total
-- slots of the ones that `counts(bag, family)` says hold anything.
local function readContainers(bags, counts, extra)
  local C = C_Container
  if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo) then
    return nil
  end
  local reading = { items = {}, free = 0, total = 0, missing = false }
  local function readSlots(bag, size)
    for slot = 1, size do
      local info = C.GetContainerItemInfo(bag, slot)
      local id = info and plain(info.itemID)
      if id then
        local link = plain(info.hyperlink)
        if link and (ns.Gear.LinkName(link) or "") == "" then
          link = nil
        end
        reading.missing = reading.missing or link == nil
        reading.items[#reading.items + 1] = { id = id, link = link, count = plain(info.stackCount) or 1 }
      end
    end
  end
  for _, bag in ipairs(bags) do
    local size = plain(C.GetContainerNumSlots(bag)) or 0
    local free, family = C.GetContainerNumFreeSlots(bag)
    if size > 0 and counts(bag, plain(family) or 0) then
      reading.total = reading.total + size
      reading.free = reading.free + (plain(free) or 0)
    end
    readSlots(bag, size)
  end
  if extra then
    readSlots(extra.bag, extra.size)
  end
  return reading
end

-- Every bag's contents, for Bags.Observe: the backpack, then each equipped bag.
function Items.Carried()
  local bags = {}
  for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5 do
    bags[#bags + 1] = bag
  end
  local keyring = Enum and Enum.BagIndex and Enum.BagIndex.Keyring
  local extra = keyring and GetKeyRingSize and { bag = keyring, size = plain(GetKeyRingSize()) or 0 }
  return readContainers(bags, function(bag, family)
    return family == 0 and bag <= 4 -- bag 5 is the reagent bag
  end, extra)
end

-- The bank's containers: Forever's bank tabs (tab 1 the bank itself, then the
-- bank bag slots; unbought ones have no slots), or the classic bank and its bags.
function Items.BankBags()
  local index = Enum and Enum.BagIndex
  local bags = {}
  for i = 1, 9 do
    local bag = index and index["CharacterBankTab_" .. i]
    if bag then
      bags[#bags + 1] = bag
    end
  end
  if #bags > 0 then
    return bags
  end
  -- The bank and its bag slots by name, as newer clients number them.
  local bank = index and index.Bank or BANK_CONTAINER
  if not bank then
    return bags
  end
  bags[1] = bank
  for i = 1, NUM_BANKBAGSLOTS or 7 do
    local bag = index and index["BankBag_" .. i]
    bags[#bags + 1] = bag or ((NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) + i)
  end
  return bags
end

-- Whether a bank tab that's been bought still reads as having no slots: the
-- bank isn't fully loaded yet.
local function bankLoading()
  local kind = Enum and Enum.BankType and Enum.BankType.Character
  if not (kind and C_Bank and C_Bank.FetchPurchasedBankTabIDs) then
    return false
  end
  local ok, ids = pcall(C_Bank.FetchPurchasedBankTabIDs, kind)
  if not ok or type(ids) ~= "table" then
    return false
  end
  for _, id in ipairs(ids) do
    if (plain(C_Container.GetContainerNumSlots(plain(id))) or 0) <= 0 then
      return true
    end
  end
  return false
end

-- The bank's contents, for Bags.Observe(..., "bank"). Only right while the
-- bank is open.
function Items.Banked()
  local reading = readContainers(Items.BankBags(), function(_, family)
    return family == 0
  end)
  if reading and bankLoading() then
    reading.incomplete, reading.missing = true, true -- read again shortly
  end
  return reading
end

-- One mail in the inbox: { sender, subject, money, daysLeft, returns, items },
-- and whether some of it hasn't loaded yet.
function Items.InboxMail(i)
  if not (GetInboxHeaderInfo and GetInboxItem) then
    return nil, false
  end
  local _, _, sender, subject, money, _, daysLeft, count, _, returned, _, canReply = GetInboxHeaderInfo(i)
  local items, missing = {}, false
  if (plain(count) or 0) > 0 then
    for slot = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
      local _, id, _, stack = GetInboxItem(i, slot)
      id = plain(id)
      if id then
        local link = GetInboxItemLink and plain(GetInboxItemLink(i, slot))
        if link and (ns.Gear.LinkName(link) or "") == "" then
          link = nil
        end
        missing = missing or link == nil
        items[#items + 1] = { link = link or ("item:" .. id), count = plain(stack) or 1 }
      end
    end
    missing = missing or #items < plain(count) -- some not loaded yet
  end
  local mail = {
    sender = plain(sender),
    subject = plain(subject),
    money = plain(money) or 0,
    daysLeft = plain(daysLeft),
    -- Mail already sent back once, or from a mailbox that can't take a
    -- reply (the auction house, a vendor), is deleted when it expires.
    returns = not (plain(returned) or not plain(canReply)),
    items = items,
  }
  return mail, missing
end

-- The whole inbox, for Mail.Observe. Only right while the mailbox is open.
function Items.Inbox()
  if not (GetInboxNumItems and GetInboxHeaderInfo and GetInboxItem) then
    return nil
  end
  local shown, total = GetInboxNumItems()
  shown = plain(shown) or 0
  local reading = { mails = {}, missing = false, total = plain(total) or shown }
  if shown == 0 and reading.total > 0 then
    reading.incomplete, reading.missing = true, true -- not loaded yet: read again shortly
  end
  for i = 1, shown do
    local mail, missing = Items.InboxMail(i)
    reading.mails[#reading.mails + 1] = mail
    reading.missing = reading.missing or missing
  end
  return reading
end

-- What's attached to the mail being sent, for Mail.Sent.
function Items.Outgoing()
  local mail = { items = {}, money = GetSendMailMoney and plain(GetSendMailMoney()) or 0 }
  if not GetSendMailItem then
    return mail
  end
  for slot = 1, ATTACHMENTS_MAX_SEND or 12 do
    local _, id, _, count = GetSendMailItem(slot)
    id = plain(id)
    if id then
      local link = GetSendMailItemLink and plain(GetSendMailItemLink(slot))
      mail.items[#mail.items + 1] = { link = link or ("item:" .. id), count = plain(count) or 1 }
    end
  end
  return mail
end

local requested = {}

-- For Gear.View. Asks the game once to load an item it doesn't know yet; the
-- answer arrives as GET_ITEM_INFO_RECEIVED.
function Items.Info(link)
  local id = ns.Gear.ItemId(link)
  if not (C_Item and id) then
    return {}
  end
  local info = {}
  local _, _, _, equipLoc, icon = C_Item.GetItemInfoInstant(link)
  info.icon, info.twoHanded = icon, equipLoc == "INVTYPE_2HWEAPON"
  info.name, _, info.quality = C_Item.GetItemInfo(link)
  if info.name and C_Item.GetDetailedItemLevelInfo then
    info.itemLevel = C_Item.GetDetailedItemLevelInfo(link)
  elseif not info.name and not requested[id] and C_Item.RequestLoadItemDataByID then
    requested[id] = true
    C_Item.RequestLoadItemDataByID(id)
  end
  return info
end

-- What Search matches on: Items.Info plus the item's kind, slot and binding.
-- Kind and slot are known straight away; binding once the item has loaded.
function Items.SearchInfo(link)
  local info = Items.Info(link)
  if C_Item and C_Item.GetItemInfoInstant and ns.Gear.ItemId(link) then
    local _, _, _, equipLoc, _, classID, subclassID = C_Item.GetItemInfoInstant(link)
    info.equipLoc, info.classID, info.subclassID = equipLoc, classID, subclassID
  end
  if info.name and C_Item.GetItemInfo then
    info.bindType = select(14, C_Item.GetItemInfo(link))
  end
  return info
end

-- "|cff1eff00Name|r" in the item's quality color.
function Items.Colored(name, quality)
  local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
  return c and c.hex and (c.hex .. name .. "|r") or name
end

-- r, g, b of an item quality, or nil when it isn't known.
function Items.Rgb(quality)
  local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
  if c then
    return c.r, c.g, c.b
  end
end

-- Shift-click links the item in chat: whatever the game does with a modified
-- click on an item. A bare "item:1234" can't be linked.
function Items.ModifiedClick(link)
  if IsModifiedClick and IsModifiedClick() and tostring(link):find("|H", 1, true) then
    HandleModifiedItemClick(link)
  end
end

-- XP food, by item ID: only a yes is kept. A food's tooltip loads in parts:
-- first "Use: Restores 72 health ... while eating.", and only later the
-- spell text with "experience gained from kills is increased by 5%". No
-- line says the tooltip is complete, so a no is never kept and the tooltip
-- is read again on the next look (Spiced Wolf Meat and Slitherskin Mackerel
-- were missed for a whole session when an early no was kept).
local wellFed = {}
local CONSUMABLE = 0
local scanner

-- Lines from the game's tooltip data. Some builds hand the text over only
-- after TooltipUtil.SurfaceArgs, and some leave the "Use:" line empty here.
local function dataLines(id)
  local lines = {}
  if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then
    return lines
  end
  local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
  if not (ok and type(data) == "table") then
    return lines
  end
  if TooltipUtil and TooltipUtil.SurfaceArgs then
    pcall(TooltipUtil.SurfaceArgs, data)
  end
  for _, line in ipairs(data.lines or {}) do
    if TooltipUtil and TooltipUtil.SurfaceArgs then
      pcall(TooltipUtil.SurfaceArgs, line)
    end
    local text = plain(line.leftText)
    if text and text ~= "" then
      lines[#lines + 1] = text
    end
  end
  return lines
end

-- Lines from a hidden tooltip of our own, read as the game draws it: the
-- same text you see on hover, green "Use:" line included.
local function drawnLines(id)
  local lines = {}
  if not (CreateFrame and UIParent) then
    return lines
  end
  if not scanner then
    scanner = CreateFrame("GameTooltip", "EmberkeepScanTooltip", UIParent, "GameTooltipTemplate")
  end
  scanner:SetOwner(UIParent, "ANCHOR_NONE")
  pcall(scanner.SetItemByID, scanner, id)
  for i = 1, plain(scanner:NumLines()) or 0 do
    local left = _G["EmberkeepScanTooltipTextLeft" .. i]
    local text = left and plain(left:GetText())
    if text and text ~= "" then
      lines[#lines + 1] = text
    end
  end
  scanner:Hide()
  return lines
end

-- Forever's tooltip data came back without the "Use:" text for every food
-- (/emberkeep debug, 2026-12-05), so XP food and the macros never saw it.
-- The data is tried first; when it has no "Use:" text, the drawn tooltip.
local function tooltipLines(id)
  local lines = dataLines(id)
  if ns.XpBuffs.UseTextLoaded(lines) then
    return lines
  end
  local drawn = drawnLines(id)
  if ns.XpBuffs.UseTextLoaded(drawn) or #drawn > #lines then
    return drawn
  end
  return lines
end

-- An item's tooltip text, line by line (the first is its name). Fewer than
-- two lines means it hasn't loaded yet.
Items.TooltipLines = tooltipLines

local function isWellFedFood(id)
  if wellFed[id] ~= nil then
    return wellFed[id]
  end
  -- Any consumable: Classic-era food (Longjaw Mud Snapper) is filed as a
  -- plain consumable, not under Food & Drink, so the tooltip decides.
  local _, _, _, _, _, class = C_Item.GetItemInfoInstant(id)
  if plain(class) ~= CONSUMABLE then
    wellFed[id] = false -- not a consumable: that never changes
    return false
  end
  if ns.XpBuffs.MentionsWellFed(tooltipLines(id)) then
    wellFed[id] = true
    return true
  end
  return false
end

-- The tooltip's "Use:" line, or how many lines it had without one.
local function useLine(lines)
  for _, line in ipairs(lines) do
    if tostring(line):lower():sub(1, 4) == "use:" then
      return line
    end
  end
  return "no Use: line in " .. #lines .. " lines"
end

-- For /emberkeep debug: each carried consumable's ID, whether it counts as
-- well-fed food, and its tooltip's "Use:" line.
function Items.FoodReport()
  local out, seen = {}, {}
  local reading = Items.Carried()
  for _, it in ipairs(reading and reading.items or {}) do
    local _, _, _, _, _, class = C_Item.GetItemInfoInstant(it.id)
    if not seen[it.id] and plain(class) == CONSUMABLE then
      seen[it.id] = true
      local lines = tooltipLines(it.id)
      out[#out + 1] = {
        id = it.id,
        name = Items.Name(it.id),
        fed = isWellFedFood(it.id),
        use = useLine(lines),
      }
    end
  end
  return out
end

-- Well-fed food in the bags, for XpBuffs.PickFood: { id, count, minLevel }.
-- Food whose level isn't loaded yet is left out until it is.
function Items.WellFedFoods()
  local reading = Items.Carried()
  local counts, order = {}, {}
  for _, it in ipairs(reading and reading.items or {}) do
    if not counts[it.id] then
      order[#order + 1] = it.id
      counts[it.id] = 0
    end
    counts[it.id] = counts[it.id] + (it.count or 1)
  end
  local foods = {}
  for _, id in ipairs(order) do
    if isWellFedFood(id) then
      local minLevel = select(5, C_Item.GetItemInfo(id))
      if plain(minLevel) then
        foods[#foods + 1] = { id = id, count = counts[id], minLevel = plain(minLevel) }
      elseif C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(id)
      end
    end
  end
  return foods
end

-- How many of an item are in the bags.
-- The weapons in the main and off hand that a weapon buff can go on:
-- { main = { id, subclass, twoHand }, off = ... }. A shield or held-in-off-hand
-- item isn't a weapon (item class 2), so the off hand is left out then.
local WEAPON = 2
function Items.Weapons()
  local out = {}
  if not (GetInventoryItemID and C_Item and C_Item.GetItemInfoInstant) then
    return out
  end
  for _, hand in ipairs(ns.WeaponBuffs.HANDS) do
    local id = plain(GetInventoryItemID("player", hand.slot))
    if id then
      local _, _, _, equipLoc, _, classId, subclass = C_Item.GetItemInfoInstant(id)
      if plain(classId) == WEAPON and plain(subclass) then
        out[hand.key] = { id = id, subclass = subclass, twoHand = equipLoc == "INVTYPE_2HWEAPON" or nil }
      end
    end
  end
  return out
end

-- Each hand's temporary buff: { main = { has, msLeft }, off = ... }, or nil
-- when the game can't say.
function Items.WeaponEnchants()
  if not GetWeaponEnchantInfo then
    return nil
  end
  local hasMain, mainLeft, _, _, hasOff, offLeft = GetWeaponEnchantInfo()
  return {
    main = { has = plain(hasMain) and true or false, msLeft = plain(mainLeft) },
    off = { has = plain(hasOff) and true or false, msLeft = plain(offLeft) },
  }
end

-- Stones, oils and poisons in the bags: { { id, name, count, minLevel } }.
-- Told apart by name (WeaponBuffs.Kind). Items whose name hasn't loaded are
-- asked for and read next time.
function Items.WeaponBuffItems()
  local reading = Items.Carried()
  local counts, order = {}, {}
  for _, it in ipairs(reading and reading.items or {}) do
    if not counts[it.id] then
      order[#order + 1] = it.id
      counts[it.id] = 0
    end
    counts[it.id] = counts[it.id] + (it.count or 1)
  end
  local list = {}
  for _, id in ipairs(order) do
    local name, _, _, _, minLevel = C_Item.GetItemInfo(id)
    name = plain(name)
    if name then
      if ns.WeaponBuffs.Kind(name) then
        list[#list + 1] = { id = id, name = name, count = counts[id], minLevel = plain(minLevel) or 0 }
      end
    elseif C_Item.RequestLoadItemDataByID then
      C_Item.RequestLoadItemDataByID(id)
    end
  end
  return list
end

function Items.Count(id)
  local count = C_Item.GetItemCount and plain(C_Item.GetItemCount(id))
  return tonumber(count) or 0
end

-- An item's icon, its cooldown (start, duration) and name.
function Items.Icon(id)
  local icon = C_Item.GetItemIconByID and plain(C_Item.GetItemIconByID(id))
  return icon or plain(select(5, C_Item.GetItemInfoInstant(id)))
end

function Items.Cooldown(id)
  if not (C_Container and C_Container.GetItemCooldown) then
    return 0, 0
  end
  local start, duration = C_Container.GetItemCooldown(id)
  return plain(start) or 0, plain(duration) or 0
end

-- How long an item's cooldown has left and how long it runs in all, in
-- seconds, or nil when it's ready. 2 seconds or less is only the pause every
-- item shares after a cast.
function Items.CooldownLeft(id)
  local ok, start, duration = pcall(Items.Cooldown, id)
  if not (ok and type(start) == "number" and type(duration) == "number") or start <= 0 or duration <= 2 then
    return nil
  end
  local left = ns.Cooldowns.Unwrap(start + duration - GetTime())
  return left > 0 and left or nil, duration
end

function Items.Name(id)
  return plain((C_Item.GetItemInfo(id)))
end

-- Junk the bags hold, for Junk.Pick: { bag, slot, quality, price, count,
-- locked, quest } for every grey item, in bag order. Bag 5 is the reagent bag.
function Items.GreySlots()
  local C = C_Container
  if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo and C_Item and C_Item.GetItemInfo) then
    return {}
  end
  local slots = {}
  for bag = 0, math.min(NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4, 4) do
    for slot = 1, plain(C.GetContainerNumSlots(bag)) or 0 do
      local info = C.GetContainerItemInfo(bag, slot)
      if info and plain(info.quality) == 0 and plain(info.itemID) then
        local price = select(11, C_Item.GetItemInfo(info.itemID))
        local quest = C.GetContainerItemQuestInfo and C.GetContainerItemQuestInfo(bag, slot)
        slots[#slots + 1] = {
          bag = bag,
          slot = slot,
          quality = 0,
          price = plain(price) or 0,
          count = plain(info.stackCount) or 1,
          locked = plain(info.isLocked) and true or false,
          noValue = plain(info.hasNoValue) and true or false,
          quest = quest and (plain(quest.isQuestItem) or plain(quest.questID)) and true or false,
        }
        if slots[#slots].noValue then
          slots[#slots].price = 0
        end
      end
    end
  end
  return slots
end

-- What each consumable does, by item ID, once its tooltip has loaded.
local consumable = {}
-- Reads of a tooltip whose "Use:" text hadn't loaded yet, by item ID. An
-- item without any "Use:" line stops being asked after a few.
local unloadedReads = {}
local MAX_UNLOADED_READS = 5

-- The food, drink, potions and bandages in the bags, for Consumables.Pick:
-- { id, count, minLevel, kind, value, skill, wellFed, conjured }. Items still loading
-- are left out and asked for; `missing` says to read again shortly.
function Items.Consumables()
  local reading = Items.Carried()
  local counts, order = {}, {}
  for _, it in ipairs(reading and reading.items or {}) do
    if not counts[it.id] then
      order[#order + 1] = it.id
      counts[it.id] = 0
    end
    counts[it.id] = counts[it.id] + (it.count or 1)
  end
  local list, missing = {}, false
  for _, id in ipairs(order) do
    local class = plain(select(6, C_Item.GetItemInfoInstant(id)))
    if class == CONSUMABLE then
      local what = consumable[id]
      local minLevel = plain(select(5, C_Item.GetItemInfo(id)))
      if what == nil then
        local lines = tooltipLines(id)
        -- A tooltip can arrive before its "Use:" text; classifying that
        -- would file food as nothing for the whole session (Wild Hog Shank
        -- was missed this way), so it's read again until the text is there.
        local tries = unloadedReads[id] or 0
        if #lines >= 2 and minLevel and (ns.XpBuffs.UseTextLoaded(lines) or tries >= MAX_UNLOADED_READS) then
          what = ns.Consumables.Classify(lines) or false
          -- Food's "well fed" sentence loads after its "Use:" line, so food
          -- that doesn't say it yet is read again next time, not kept.
          if not (what and (what.kind == "food" or what.kind == "both") and not what.wellFed) then
            consumable[id] = what
          end
        elseif #lines >= 2 and minLevel then
          unloadedReads[id] = tries + 1
        end
      end
      if what == nil or not minLevel then
        missing = true
        if C_Item.RequestLoadItemDataByID then
          C_Item.RequestLoadItemDataByID(id)
        end
      elseif what then
        list[#list + 1] = {
          id = id,
          count = counts[id],
          minLevel = minLevel,
          kind = what.kind,
          value = what.value,
          skill = what.skill,
          wellFed = what.wellFed,
          conjured = what.conjured,
        }
      end
    end
  end
  return list, missing
end

-- For /emberkeep debug: every carried healthstone and healing potion, with
-- all that decides whether EK Health uses it.
function Items.HealReport()
  local kinds, out, seen = {}, {}, {}
  for _, it in ipairs((Items.Consumables())) do
    kinds[it.id] = it.kind
  end
  local reading = Items.Carried()
  for _, it in ipairs(reading and reading.items or {}) do
    local name = Items.Name(it.id)
    if not seen[it.id] and (kinds[it.id] == "potion" or ns.Consumables.IsHealthstone(name)) then
      seen[it.id] = true
      local start, duration = Items.Cooldown(it.id)
      out[#out + 1] = string.format(
        "heal %d %s: kind=%s class=%s needs level %s cooldown=%.0f/%.0f, %s",
        it.id,
        tostring(name),
        tostring(kinds[it.id]),
        tostring(plain(select(6, C_Item.GetItemInfoInstant(it.id)))),
        tostring(plain(select(5, C_Item.GetItemInfo(it.id)))),
        start > 0 and start + duration - GetTime() or 0,
        duration,
        useLine(tooltipLines(it.id))
      )
    end
  end
  return out
end
