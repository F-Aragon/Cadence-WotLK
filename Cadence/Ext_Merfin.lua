-- External alerts: Merfin's "Reminders" WeakAura.
-- His bars whisper an addon message when you click a bar: prefix "MR_CDS", text "<player>-<spellID>", channel WHISPER.
local Cad = CadenceAPI
if not Cad or not Cad.Comms or not Cad.Comms.Ext then return end
local C = Cad.Comms

Cad.Comms.Ext.Register({
  id = "merfin", name = "Merfin RCD (WeakAura)",
  prefix = "MR_CDS",
  optIn = "mrIn", defaultIn = true,
  labelIn = "Show the alert when a Merfin RCD message arrives",
  receive = function(sender, msg, channel)
    if channel ~= "WHISPER" then return end
    local who, id = (msg or ""):match("^(.+)%-(%d+)$")
    return tonumber(id), who
  end,
  optOut = "mrOut", defaultOut = true,
  labelOut = "Send the Merfin message when I click a bar",
  skipCadence = true,
  send = function(player, spellID)
    return "MR_CDS", C.ME .. "-" .. spellID, "WHISPER", player
  end,
  noteOut = "Only to players who do not have Cadence.",
})
