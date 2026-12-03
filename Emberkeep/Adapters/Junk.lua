-- Junk seller: sells grey items when a vendor opens, a few at a time so the
-- server keeps up. Hold Shift while opening the vendor to keep them this time.
local _, ns = ...
local JunkSeller = {}
ns.JunkSeller = JunkSeller

-- Seconds between sales; selling a whole bag in one frame can drop some.
local STEP = 0.15

local open = false
local selling = false

local function say(text)
  if text and DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|cff9fd0ffEmberkeep:|r " .. text)
  end
end

local function sellNext(queue, i, sold, value, left)
  if not open or i > #queue then
    selling = false
    say(ns.Junk.Summary(sold, value, left, ns.Format))
    return
  end
  local slot = queue[i]
  local info = C_Container.GetContainerItemInfo(slot.bag, slot.slot)
  -- Still the same grey item, and not moved or locked since the bags were read.
  if info and info.quality == 0 and not info.isLocked then
    C_Container.UseContainerItem(slot.bag, slot.slot)
    sold, value = sold + 1, value + slot.price * (slot.count or 1)
  end
  C_Timer.After(STEP, function()
    sellNext(queue, i + 1, sold, value, left)
  end)
end

function JunkSeller.Sell()
  local s = ns.db and ns.db.settings
  if
    selling
    or not (s and s.autoSellJunk)
    or not (C_Container and C_Container.UseContainerItem and C_Timer)
  then
    return
  end
  if IsShiftKeyDown and IsShiftKeyDown() then
    return
  end
  local picks, _, left = ns.Junk.Pick(ns.Items.GreySlots(), s.junkBuyback and ns.Junk.BUYBACK or nil)
  if #picks == 0 then
    return
  end
  selling = true
  sellNext(picks, 1, 0, 0, left)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("MERCHANT_SHOW")
frame:RegisterEvent("MERCHANT_CLOSED")
frame:SetScript("OnEvent", function(_, event)
  open = event == "MERCHANT_SHOW"
  if open then
    -- After the game's own merchant code has run.
    C_Timer.After(0.2, JunkSeller.Sell)
  end
end)
