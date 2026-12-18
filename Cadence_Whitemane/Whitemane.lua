-- Module of Cadence for the server that resets all cooldowns on a boss kill / wipe.
-- The server sends an addon message to yourself: prefix WME_CDOWN_RESET, text "0".
local Cad = CadenceAPI
if not Cad then return end

local f = CreateFrame("Frame")
f:SetScript("OnEvent", function(self, event, prefix, msg, channel, sender)
  if prefix ~= "WME_CDOWN_RESET" then return end
  if sender ~= UnitName("player") then return end
  if msg ~= nil and msg ~= "" and msg ~= "0" then return end
  Cad:Debug("src", "whitemane: server message %s received", prefix)
  Cad:RequestReset("whitemane", "whitemane")
end)

Cad:RegisterModule({
  id = "whitemane",
  -- it only listens while its check box is ticked
  onToggle = function(on)
    if on then f:RegisterEvent("CHAT_MSG_ADDON") else f:UnregisterEvent("CHAT_MSG_ADDON") end
  end,
  label = "Whitemane",
  title = "Whitemane: server reset message and spell changes",
  description = "Resets the bars when the server announces a boss kill or a wipe, and uses the cooldowns of this server.",
  default = false,
  -- spell changes of the server, only while this module is ticked (each one can be switched off in Custom cooldowns > Modules cooldowns)
  changes = {
    -- Divine Hymn: 8:00 -> 6:40 / 5:20 / 4:00 with the talent (rank 1 / 2 / 3)
    [64843] = { minus = { { talent = 47558, sec = { 80, 80, 80 } } } },
  },
  -- the server keeps these two on cooldown after a boss kill / wipe: Soulstone Resurrection and Reincarnation
  shortLabel = "Whitemane",
  noReset = { 47883, 21169 },
})

-- Time Warp exists on this server (it is not a 3.3.5 spell): the module brings it, so it is tracked wherever the module is installed
Cad:RegisterModuleSpells({
  { id = 80989, name = "Time Warp", class = "MAGE", dur = 300, buff = 40, roles = "D" },
}, "Whitemane")
