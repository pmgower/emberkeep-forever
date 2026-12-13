-- Store: the shape of EmberkeepDB, the account-wide SavedVariables table.
-- Pure Lua: given whatever the game loaded (nil on first run), return a table
-- with every part the addon reads, keeping what is already there.
local _, ns = ...
ns = ns or {}
local Store = {}
ns.Store = Store

function Store.Ensure(db)
  db = type(db) == "table" and db or {}
  db.characters = type(db.characters) == "table" and db.characters or {}
  db.settings = type(db.settings) == "table" and db.settings or {}
  db.settings.window = type(db.settings.window) == "table" and db.settings.window or {}
  -- Guild members' levels, and who owns which (owners: manual overrides).
  db.guild = type(db.guild) == "table" and db.guild or {}
  db.guild.members = type(db.guild.members) == "table" and db.guild.members or {}
  db.guild.owners = type(db.guild.owners) == "table" and db.guild.owners or {}
  -- Each alt's duo and trio partners, and friends' and party members' levels.
  db.partners = type(db.partners) == "table" and db.partners or {}
  db.partners.alts = type(db.partners.alts) == "table" and db.partners.alts or {}
  db.partners.contacts = type(db.partners.contacts) == "table" and db.partners.contacts or {}
  db.wellRested = nil -- before 0.3.1, one rank for every character
  for _, c in pairs(db.characters) do
    if type(c) == "table" and type(c.rest) == "table" then
      c.rest.wellRested = nil -- could be another character's
    end
  end
  return db
end

return Store
