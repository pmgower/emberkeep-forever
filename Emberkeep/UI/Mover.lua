-- Mover: the one way Emberkeep's small frames move. Right-click unlocks a
-- frame, a left drag then moves it, and right-click locks it again. Locked,
-- a frame stays put and its clicks do their normal job. Combat locks
-- everything, since secure buttons can't change then.
--
--   local m = ns.Mover.New(frame, {
--     save = function(point, relPoint, x, y) end, -- after a drag
--     changed = function(unlocked) end, -- after lock or unlock (optional)
--   })
--   m:Handle(region) -- drag and right-click on region (default: the frame)
--   m:Toggle(), m:SetUnlocked(on), m:Unlocked(), m:Hint() -> text, r, g, b
--   m:Wheel(delta) -- from the frame's OnMouseWheel: Ctrl + wheel resizes
--                  -- while unlocked, through opts.resize(step)
--
-- A secure button that already takes right clicks calls m:Toggle() from its
-- own PostClick instead, and passes { rightClick = false } to Handle.
local _, ns = ...
local Mover = {}
ns.Mover = Mover

local all = {}
local UNLOCKED_COLOR = { 0.3, 0.9, 0.3 }

local function ctrlDown()
  return IsControlKeyDown and IsControlKeyDown() and true or false
end

local function inCombat()
  return InCombatLockdown and InCombatLockdown() or false
end

local Instance = {}
Instance.__index = Instance

-- While Ctrl is held after a resize starts, a screen-wide catcher takes the
-- wheel, so a frame that shrinks out from under the cursor (or a gap between
-- buttons) keeps resizing instead of zooming the camera. It takes the wheel
-- only, never clicks, and goes away when Ctrl is let go or the frame locks.
local catcher, resizing -- resizing: the Mover the catcher feeds

local function endResize()
  resizing = nil
  if catcher then
    catcher:Hide()
  end
end

local function catcherFrame()
  if not catcher then
    catcher = CreateFrame("Frame", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catcher:EnableMouse(false)
    if catcher.EnableMouseWheel then
      catcher:EnableMouseWheel(true)
    end
    catcher:SetScript("OnMouseWheel", function(_, delta)
      if resizing then
        resizing:Wheel(delta)
      end
    end)
    catcher:Hide()
  end
  return catcher
end

-- The catcher while a resize is under way, else nil (for tests).
function Mover.Resizing()
  return resizing and catcher or nil
end

-- Keeps the frame's center where it was on screen before a resize. A frame
-- grows and shrinks from its anchor, so one anchored by a corner slid away
-- under the cursor with each step. It's anchored again by its bottom-left
-- corner, so a row that gains buttons still grows to the right.
local function keepCenter(m, cx, cy, before)
  local frame = m.frame
  local after = frame.GetEffectiveScale and frame:GetEffectiveScale()
  if not (cx and cy and before and after and before > 0 and after > 0) then
    return
  end
  local x = cx * before / after - (frame:GetWidth() or 0) / 2
  local y = cy * before / after - (frame:GetHeight() or 0) / 2
  frame:ClearAllPoints()
  frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
  if m.opts.save then
    m.opts.save("BOTTOMLEFT", "BOTTOMLEFT", x, y)
  end
end

function Instance:Wheel(delta)
  if not (self.unlocked and ctrlDown() and self.opts.resize) then
    endResize()
    return
  end
  local frame = self.frame
  local cx, cy = frame:GetCenter()
  local before = frame.GetEffectiveScale and frame:GetEffectiveScale()
  self.opts.resize(delta > 0 and 1 or -1)
  keepCenter(self, cx, cy, before)
  resizing = self
  catcherFrame():Show()
end

function Mover.New(frame, opts)
  frame:SetMovable(true)
  frame:SetClampedToScreen(true)
  local m = setmetatable({ frame = frame, opts = opts or {}, unlocked = false }, Instance)
  all[#all + 1] = m
  return m
end

function Instance:Unlocked()
  return self.unlocked
end

function Instance:SetUnlocked(on)
  on = on and true or false
  if (on and inCombat()) or on == self.unlocked then
    return
  end
  self.unlocked = on
  if not on and resizing == self then
    endResize()
  end
  if self.opts.changed then
    self.opts.changed(on)
  end
end

function Instance:Toggle()
  self:SetUnlocked(not self.unlocked)
end

-- The tooltip line that says how to move it, and its color.
function Instance:Hint()
  if self.unlocked then
    local c = UNLOCKED_COLOR
    return "Unlocked: drag to move. Right-click to lock.", c[1], c[2], c[3]
  end
  return "Right-click to unlock and move.", 1, 0.82, 0
end

-- The border color while unlocked, or nil while locked.
function Instance:EdgeColor()
  return self.unlocked and UNLOCKED_COLOR or nil
end

function Instance:Handle(region, opts)
  region = region or self.frame
  opts = opts or {}
  local m, frame = self, self.frame
  region:RegisterForDrag("LeftButton")
  region:SetScript("OnDragStart", function()
    if m.unlocked and not inCombat() then
      frame:StartMoving()
      m.moving = true
    end
  end)
  region:SetScript("OnDragStop", function()
    if not m.moving then
      return
    end
    m.moving = false
    frame:StopMovingOrSizing()
    local point, _, relPoint, x, y = frame:GetPoint()
    if m.opts.save then
      m.opts.save(point, relPoint, x, y)
    end
  end)
  if opts.rightClick ~= false then
    region:EnableMouse(true)
    region:HookScript("OnMouseUp", function(_, mouse)
      if mouse == "RightButton" then
        m:Toggle()
      end
    end)
  end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("MODIFIER_STATE_CHANGED")
events:SetScript("OnEvent", function(_, event)
  if event == "MODIFIER_STATE_CHANGED" then
    if not ctrlDown() then
      endResize()
    end
    return
  end
  endResize()
  for _, m in ipairs(all) do
    if m.moving then
      m.moving = false
      m.frame:StopMovingOrSizing()
    end
    if m.unlocked then
      m.unlocked = false
      if m.opts.changed then
        m.opts.changed(false)
      end
    end
  end
end)
