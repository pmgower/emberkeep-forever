-- Attention: what an alt has waiting that's worth flagging beside their
-- name, such as Legacy points to spend or mail about to expire. Pure Lua.
local _, ns = ...
ns = ns or {}
local Attention = {}
ns.Attention = Attention

-- The reasons to look at this alt, as short lines, most pressing first; an
-- empty list when there's nothing. Legacy and Mail are the Core modules.
function Attention.Reasons(db, c, now, Legacy, Mail, Format)
  local reasons = {}
  local left = Mail.Soonest(c, now, Mail.WARN_WITHIN)
  if left then
    reasons[#reasons + 1] = "Mail: " .. Mail.Left(left, Format)
  end
  local points = Legacy.Left(db, c)
  if points and points > 0 then
    reasons[#reasons + 1] = Legacy.Points(points) .. " to spend"
  end
  return reasons
end

return Attention
