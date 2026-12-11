-- Part of Cadence (communication): ALERTS FROM / FOR OTHER ADDONS AND WEAKAURAS.
--
-- Each format lives in its own file (Ext_*.lua, listed in the .toc after this one) and registers a "provider":
--
--   Cad.Comms.Ext.Register({
--     id = "example", name = "Example addon",
--     prefix = "MR_CDS",                       -- addon-message prefix it listens to (RECEIVE)
--     optIn = "mrIn",  defaultIn = true,       -- option (checkbox) to show its alerts
--     labelIn = "Show the alert when ...",
--     receive = function(sender, msg, channel) return spellID, playerWhoAsks end,   -- nil = not for us
--     -- optional: SEND when the user clicks a bar of somebody else
--     optOut = "mrOut", defaultOut = true, labelOut = "When I click a bar, also send ...",
--     skipCadence = true,                      -- do not send it to players we know have Cadence (they already got ours)
--     send = function(player, spellID) return prefix, text, channel, target end,
--     note = "short explanation shown under the checkboxes",
--   })
--
-- Everything received is shown with the same look, sound, duration and cooldown rules as an alert from another Cadence.
local Cad = CadenceAPI
if not Cad or not Cad.Comms then return end
local C = Cad.Comms
local X = { list = {}, byPrefix = {} }
C.Ext = X

function X.Register(p)
  if not p or not p.id then return end
  X.list[#X.list + 1] = p
  if p.prefix and p.receive and p.optIn then
    X.byPrefix[p.prefix] = p
    C.AddDefaults({ [p.optIn] = p.defaultIn ~= false })
  end
  if p.send and p.optOut then C.AddDefaults({ [p.optOut] = p.defaultOut ~= false }) end
end

-- a message arrived with one of our prefixes
function X.Receive(prefix, msg, channel, sender)
  local p = X.byPrefix[prefix]
  if not p or not C.Opt("alert") or not C.Opt(p.optIn) then return end
  local ok, id, who = pcall(p.receive, sender, msg, channel)
  id = ok and tonumber(id) or nil
  if not id then return end
  if sender ~= C.ME and not C.AllowedSender(sender) then
    Cad:Debug("comm", "%s from %s ignored (not leader / assistant)", prefix, sender)
    return
  end
  local name, _, icon = GetSpellInfo(id)
  if not name then return end
  if C.CdTooLong(name) then Cad:Debug("comm", "%s from %s: %s is on cooldown, ignored", prefix, sender, name) return end
  if not C.Throttle() then return end
  Cad:Debug("comm", "%s from %s: use %s", prefix, sender, name)
  C.ShowAlert(C.AlertText(who or sender, name), icon, true, name)
end

-- the user clicked a bar of `player` (the spell is ready): send every format that is switched on
function X.SendClick(player, spellID)
  if player == C.ME then return end
  local c = C.clients[player]
  for _, p in ipairs(X.list) do
    if p.send and p.optOut and C.Opt(p.optOut) and not (p.skipCadence and c and c.cad) then
      local ok, prefix, text, channel, target = pcall(p.send, player, spellID)
      if ok and prefix and text then
        SendAddonMessage(prefix, text, channel or "WHISPER", target or player)
        Cad:Debug("comm", "sent %s (%s to %s): %s", prefix, channel or "WHISPER", tostring(target or player), (text:gsub("\t", " | ")))
      end
    end
  end
end

-- the "External alerts" part of the page Cooldown alert > Alert (built from the registered providers):
-- one box with the explanation and one box per provider. st = the box stack of the page.
function X.BuildSection(st, UI, Opt, SetOpt)
  if #X.list == 0 then return end
  local L, F = Cad.L, Cad.F
  local function Row(b, label, key)
    b:Ctrl(UI.Check(b, label, function() return Opt(key) end, function(v) SetOpt(key, v) end), 14, 26)
  end
  for _, p in ipairs(X.list) do
    local b = st:Box(p.name or p.id)
    if p.optIn then Row(b, p.labelIn or F("Show the alerts of {1}", p.name or p.id), p.optIn) end
    if p.send and p.optOut then Row(b, p.labelOut or F("Also send the message of {1}", p.name or p.id), p.optOut) end
    if p.noteOut then b:Note(p.noteOut, 32) end
    b:Done()
  end
end
