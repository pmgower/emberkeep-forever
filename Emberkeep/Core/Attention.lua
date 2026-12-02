-- Attention: what an alt has waiting that's worth showing beside their
-- name: mail to collect (a mail icon, colored by how soon it expires) and
-- Legacy points to spend (the count, in gold). Pure Lua.
local _, ns = ...
ns = ns or {}
local Attention = {}
ns.Attention = Attention

-- The mail icon's color for each state: green for mail to collect, orange
-- within a week of expiring, red within 3 days.
Attention.MAIL_RGB = {
  has = { 0.31, 0.82, 0.31 },
  soon = { 1, 0.56, 0.12 },
  warn = { 1, 0.3, 0.3 },
}

-- Returns { mail, legacy, reasons }: mail is nil or { state = "has" |
-- "soon" | "warn", count }; legacy is the points to spend, or nil; reasons
-- are the tooltip's lines, most pressing first. Legacy, Mail and Format are
-- the Core modules.
function Attention.For(db, c, now, Legacy, Mail, Format)
  local out = { reasons = {} }
  local view = Mail.View(c, now)
  local soonest = view and view.rows[1]
  if soonest then
    local left = soonest.expiresIn
    out.mail = { state = Mail.Urgency(left) or "has", count = #view.rows }
    out.reasons[#out.reasons + 1] = Mail.Summary(view)
    if left then
      local after = soonest.returns == false and "then it's deleted" or "then it goes back"
      out.reasons[#out.reasons + 1] = "Soonest: " .. Mail.Left(left, Format) .. ", " .. after
    end
  end
  local points = Legacy.Left(db, c)
  if points and points > 0 then
    out.legacy = points
    out.reasons[#out.reasons + 1] = Legacy.Points(points) .. " to spend"
  end
  return out
end

return Attention
