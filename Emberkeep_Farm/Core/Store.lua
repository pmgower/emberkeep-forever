-- Store: the shape of EmberkeepFarmDB. Pure Lua.
--
--   current[name]  the session in progress for each character (see Session)
--   sessions       every finished session, oldest first (Session.Record)
--   monitor        the monitor window: point, size, shown, unlocked
--   seenAt         when the addon last checked in (for Session.Recover)
local _, ns = ...
ns = ns or {}
local Store = {}
ns.Store = Store

Store.VERSION = 1

function Store.Init(db)
  db = type(db) == "table" and db or {}
  db.version = db.version or Store.VERSION
  db.current = type(db.current) == "table" and db.current or {}
  db.sessions = type(db.sessions) == "table" and db.sessions or {}
  db.monitor = type(db.monitor) == "table" and db.monitor or {}
  if db.monitor.shown == nil then
    db.monitor.shown = true
  end
  return db
end

return Store
