-- Commands: /ekfarm shows or hides the monitor; words run the session.
local _, ns = ...

local HELP = "/ekfarm (show or hide), /ekfarm start, pause, stop, reset, unlock, lock"

SLASH_EMBERKEEPFARM1 = "/ekfarm"
SlashCmdList.EMBERKEEPFARM = function(msg)
  local word = (msg or ""):lower():match("^%s*(%S*)")
  local App, Monitor = ns.App, ns.Monitor
  if word == "" then
    Monitor.SetShown(not Monitor.IsShown())
  elseif word == "start" then
    App.Start()
  elseif word == "pause" then
    App.TogglePause()
  elseif word == "stop" then
    App.Stop()
  elseif word == "reset" then
    App.Reset()
  elseif word == "unlock" or word == "lock" then
    Monitor.Unlock(word == "unlock")
  else
    DEFAULT_CHAT_FRAME:AddMessage("|cff9fd0ffEmberkeep Farm|r: " .. HELP)
  end
end
