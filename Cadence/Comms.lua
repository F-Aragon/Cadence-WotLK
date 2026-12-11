-- Communication between clients (part of Cadence).
--
-- RECEIVE (each source can be switched off in Communication):
--   Cadence  prefix "CADENCE"   exact remaining time + full duration of the owner, effects (effect bars)
--   MRT              prefixes EXRTADD / MRTADDA..I, "rcd<TAB>SQ<TAB>id:seconds[:target];..."  (the owner's real remaining time)
--   BLT              prefix "BLT", "CD:caster;name;spellID;target"  (somebody saw the cast: no time, only a fallback)
-- Priority when sources coincide: owner's number (Cadence / MRT) > our own combat log > BLT.
-- Spells are always recognised by spellID (BLT sends the localized name, which is ignored).
--
-- SEND: only YOUR OWN cooldowns and casts, never what you see of others:
--   Cadence: cooldowns + effects, MRT: cooldowns in its format, BLT: your casts in its format.
local Cad = CadenceAPI
if not Cad then return end
local UI = Cad.UI
local L, F = Cad.L, Cad.F

local format, floor, abs = string.format, math.floor, math.abs
local ME = UnitName("player")

local PREFIX_CAD = "CADENCE"
local PREFIX_MRT = "EXRTADD"
local MRT_PREFIXES = { EXRTADD = true, MRTADDA = true, MRTADDB = true, MRTADDC = true, MRTADDD = true,
                       MRTADDE = true, MRTADDF = true, MRTADDG = true, MRTADDH = true, MRTADDI = true }
local PREFIX_BLT = "BLT"
local VERSION = GetAddOnMetadata("Cadence", "Version") or "?"

---------------------------------------------------------------------
-- Options (per profile: Cad.db.comms)
---------------------------------------------------------------------
local DEFAULTS = {
  -- look of the alert (colors are "RRGGBB"; sizes in pixels; percents 0-100)
  alertSoundName = "AlarmClockWarning3", alertChannel = "Master", alertFont = "Friz Quadrata TT", alertFontSize = 16, alertOutline = "NONE",
  alertTextColor = "FFD100", alertTextAlign = "CENTER", alertText = "{sender}: use {spell}!",
  alertBg = "000000", alertBgAlpha = 25,
  alertIconPos = "LEFT", alertIconSize = 38, alertCdIcon = true, alertCdSize = 20,
  alertBorder = false, alertBorderColor = "FFD100", alertBorderSize = 1, alertBorderAlpha = 100,
  alertScale = 100,
  alert = true, alertSound = true, alertLeader = false, alertCdCheck = true, alertMaxCd = 6, alertDur = 6, on = true, cadIn = true, mrtIn = true, bltIn = true, cadOut = true, mrtOut = true, bltOut = true }
local function Opt(k)
  local t = Cad.db and Cad.db.comms
  if t and t[k] ~= nil then return t[k] end
  return DEFAULTS[k]
end
local Apply   -- starts / stops the communication (defined below)
local ApplyLook   -- paints the alert frame with the options (defined below)
local function SetOpt(k, v)
  if not Cad.db then return end
  Cad.db.comms = Cad.db.comms or {}
  if type(DEFAULTS[k]) == "number" then Cad.db.comms[k] = tonumber(v) or DEFAULTS[k]
  elseif type(DEFAULTS[k]) == "string" then Cad.db.comms[k] = tostring(v)
  else Cad.db.comms[k] = v and true or false end
  -- the cooldown allowed can never be more than the seconds on screen
  local t = Cad.db.comms
  if (k == "alertDur" or k == "alertMaxCd") and t.alertMaxCd and t.alertMaxCd > Opt("alertDur") then
    t.alertMaxCd = Opt("alertDur")
    if UI and UI.RefreshAll then UI.RefreshAll() end
  end
  if ApplyLook and k:find("^alert") then ApplyLook() end
  Cad:Debug("comm", "option %s = %s", k, tostring(v))
  if k == "on" and Apply then Apply() end
end

---------------------------------------------------------------------
-- Sending: one message at a time (no flooding)
---------------------------------------------------------------------
local queue, qacc = {}, 0

local function Channel()
  local _, kind = IsInInstance()
  if kind == "pvp" then return "BATTLEGROUND" end
  if GetNumRaidMembers() > 0 then return "RAID" end
  if GetNumPartyMembers() > 0 then return "PARTY" end
end

-- to (optional): a player name = whisper only to him; without it, the group channel. Both need a group.
local function Send(prefix, text, to)
  local ch = Channel()
  if not ch or #queue >= 30 then return end
  queue[#queue + 1] = { prefix, text, to and "WHISPER" or ch, to }
end

---------------------------------------------------------------------
-- Who is who (to show in the page; only group members count)
---------------------------------------------------------------------
local clients = {}   -- [name] = { cad = time, mrt = time, blt = time, ver = "x" }
local function Seen(name, kind, ver)
  local c = clients[name]
  if not c then c = {}; clients[name] = c end
  c[kind] = GetTime()
  if ver then c.ver = ver end
end
-- Is there somebody in the group who uses this addon? (we only send in a format somebody can read)
local function HasPeer(kind)
  for name, c in pairs(clients) do
    if c[kind] and Cad.roster[name] then return true end
  end
  return false
end
local function CadRecent(name)
  local c = clients[name]
  return c and c.cad and GetTime() - c.cad < 90
end

---------------------------------------------------------------------
-- Alert: "use this cooldown now" (sent by another Cadence with /cadalert)
---------------------------------------------------------------------
local FLAT = "Interface\\Buttons\\WHITE8X8"
local alert = CreateFrame("Frame", "CadenceAlert", UIParent)
alert:SetSize(340, 46)
alert:SetFrameStrata("HIGH")
alert:SetClampedToScreen(true)
alert:SetMovable(true)
alert.bg = alert:CreateTexture(nil, "BACKGROUND")
alert.bg:SetTexture(FLAT)
alert.bg:SetAllPoints(alert)
alert.edge = {}
for i = 1, 4 do
  local t = alert:CreateTexture(nil, "OVERLAY")
  t:SetTexture(FLAT)
  alert.edge[i] = t
end
alert.icon = alert:CreateTexture(nil, "ARTWORK")
alert.icon:SetSize(38, 38)
alert.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
alert.cdText = alert:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")   -- seconds of cooldown, over the icon
alert.cdText:SetJustifyH("CENTER")
alert.text = alert:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
alert.text:SetJustifyH("CENTER")
alert.text:SetJustifyV("MIDDLE")
alert:Hide()

-- "RRGGBB" -> r, g, b (0-1); nil if it is not a color
local function HexRGB(hex)
  local r, g, b = tostring(hex or ""):match("^#?(%x%x)(%x%x)(%x%x)$")
  if not r then return nil end
  return tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255
end
local function OptRGB(k)
  local r, g, b = HexRGB(Opt(k))
  if not r then r, g, b = HexRGB(DEFAULTS[k]) end
  return r, g, b
end

function ApplyLook()
  local pad = 4
  local bsz = Opt("alertBorder") and Opt("alertBorderSize") or 0
  local isz, fsz, pos = Opt("alertIconSize"), Opt("alertFontSize"), Opt("alertIconPos")
  if pos == "HIDE" then isz = 0 end
  alert:SetHeight(max(isz, fsz + 6) + 2 * (pad + bsz))
  alert:SetScale(Opt("alertScale") / 100)
  -- background
  local r, g, b = OptRGB("alertBg")
  alert.bg:SetVertexColor(r, g, b, Opt("alertBgAlpha") / 100)
  -- border (four overlay textures)
  local e = alert.edge
  if bsz > 0 then
    r, g, b = OptRGB("alertBorderColor")
    local a = Opt("alertBorderAlpha") / 100
    for i = 1, 4 do e[i]:SetVertexColor(r, g, b, a); e[i]:ClearAllPoints(); e[i]:Show() end
    e[1]:SetPoint("TOPLEFT", alert, "TOPLEFT", 0, 0);     e[1]:SetPoint("TOPRIGHT", alert, "TOPRIGHT", 0, 0);     e[1]:SetHeight(bsz)
    e[2]:SetPoint("BOTTOMLEFT", alert, "BOTTOMLEFT", 0, 0); e[2]:SetPoint("BOTTOMRIGHT", alert, "BOTTOMRIGHT", 0, 0); e[2]:SetHeight(bsz)
    e[3]:SetPoint("TOPLEFT", alert, "TOPLEFT", 0, 0);     e[3]:SetPoint("BOTTOMLEFT", alert, "BOTTOMLEFT", 0, 0);   e[3]:SetWidth(bsz)
    e[4]:SetPoint("TOPRIGHT", alert, "TOPRIGHT", 0, 0);   e[4]:SetPoint("BOTTOMRIGHT", alert, "BOTTOMRIGHT", 0, 0); e[4]:SetWidth(bsz)
  else
    for i = 1, 4 do e[i]:Hide() end
  end
  -- icon and text
  local inset = pad + bsz
  alert.icon:ClearAllPoints()
  alert.text:ClearAllPoints()
  if pos == "HIDE" then
    alert.icon:Hide()
    alert.text:SetPoint("LEFT", alert, "LEFT", inset, 0)
    alert.text:SetPoint("RIGHT", alert, "RIGHT", -inset, 0)
    alert.text:SetJustifyH(Opt("alertTextAlign"))
  else
    alert.icon:SetSize(isz, isz)
    alert.icon:Show()
    alert.text:SetJustifyH(Opt("alertTextAlign"))
    if pos == "RIGHT" then
      alert.icon:SetPoint("RIGHT", alert, "RIGHT", -inset, 0)
      alert.text:SetPoint("LEFT", alert, "LEFT", inset + 2, 0)
      alert.text:SetPoint("RIGHT", alert.icon, "LEFT", -3, 0)
    else
      alert.icon:SetPoint("LEFT", alert, "LEFT", inset, 0)
      alert.text:SetPoint("LEFT", alert.icon, "RIGHT", 3, 0)
      alert.text:SetPoint("RIGHT", alert, "RIGHT", -inset - 2, 0)
    end
  end
  local path = (Cad.LSM and Cad.LSM:Fetch("font", Opt("alertFont"), true)) or "Fonts\\FRIZQT__.TTF"
  local flags = Opt("alertOutline")
  alert.text:SetFont(path, fsz, flags == "NONE" and "" or flags)
  -- cooldown number over the icon (like the WeakAura): only when the icon is shown and the option is on
  local cdt = alert.cdText
  cdt:ClearAllPoints()
  if pos == "HIDE" or not Opt("alertCdIcon") then
    cdt:Hide()
  else
    cdt:SetPoint("CENTER", alert.icon, "CENTER", 0, 0)
    cdt:SetFont(path, Opt("alertCdSize"), "OUTLINE")
    cdt:SetTextColor(1, 0.82, 0)
    cdt:Show()
  end
  r, g, b = OptRGB("alertTextColor")
  alert.text:SetTextColor(r, g, b)
  -- width: always fitted to the text (icon, border and background follow it)
  local iconPart = (pos == "HIDE") and 0 or (isz + 3)
  alert:SetWidth(min(floor((alert.text:GetStringWidth() or 0) + iconPart + 2 * inset + 6), 1000))
end

local function PlaceAlert()
  local p = Cad.db and Cad.db.comms and Cad.db.comms.alertPos
  alert:ClearAllPoints()
  if p then alert:SetPoint(p[1], UIParent, p[1], p[2], p[3]) else alert:SetPoint("CENTER", UIParent, "CENTER", 0, 200) end
end

local alertEnd, unlocked = 0, false

-- Sounds: the ones of the game (PlaySound) plus those registered in LibSharedMedia (PlaySoundFile)
local BLIZZ_SOUNDS = { "RaidWarning", "RaidBossEmoteWarning", "ReadyCheck", "LevelUp", "AuctionWindowOpen",
                       "TellMessage", "AlarmClockWarning1", "AlarmClockWarning2", "AlarmClockWarning3" }
-- File of each game sound: a file can be played in the channel the player chooses (PlaySound by name cannot)
local BLIZZ_FILE = { TellMessage = "Sound\\Interface\\iTellMessage.wav" }
local function BlizzFile(name) return BLIZZ_FILE[name] or ("Sound\\Interface\\" .. name .. ".wav") end
local function SoundList()
  local t, seen = {}, {}
  for _, n in ipairs(BLIZZ_SOUNDS) do t[#t + 1] = n; seen[n] = true end
  if Cad.LSM then
    for _, n in ipairs(Cad.LSM:List("sound")) do
      if n ~= "None" and not seen[n] then t[#t + 1] = n; seen[n] = true end
    end
  end
  return t
end
local function PlayAlertSound(sound)
  local name = sound or Opt("alertSoundName")
  local path = Cad.LSM and Cad.LSM:Fetch("sound", name, true)
  if not path then
    for _, n in ipairs(BLIZZ_SOUNDS) do if n == name then path = BlizzFile(name) break end end
  end
  -- "Master" plays even when the sound effects / music are switched off (the same channel WeakAuras and DBM use)
  if path then PlaySoundFile(path, Opt("alertChannel")) else PlaySound(name) end
end

-- Text of the alert from the template ({sender}, {spell}, {cd})
local function AlertText(sender, spell)
  local tpl = Opt("alertText")
  if not tpl or tpl == "" then tpl = DEFAULTS.alertText end
  tpl = tpl:gsub("{sender}", function() return sender end)
  tpl = tpl:gsub("{spell}", function() return spell end)
  return tpl      -- {cd} stays: it is filled in live while the alert is on screen
end

-- Seconds of cooldown left on me for a spell (the global cooldown does not count); 0 = ready / unknown
local function CdLeft(name)
  if not name then return 0 end
  local start, dur = GetSpellCooldown(name)
  if not (start and dur) or start <= 0 or dur <= 1.5 then return 0 end
  return max(0, start + dur - GetTime())
end

local alertSpell   -- name of the spell the alert on screen asks for (it hides when you cast it)
local alertTest = false   -- the alert on screen is a test (fixed duration, sample number)
local alertRaw, alertShown, alertTick = "", "", 0   -- text with {cd} / the text now on screen / last refresh

-- Paints the text, with {cd} = seconds of cooldown left on the spell (empty when it is ready)
local function RenderAlertText(force)
  local cd = CdLeft(alertSpell)
  local str = cd > 0 and (math.ceil(cd) .. "s") or ""
  local text = alertRaw:gsub("{cd}", function() return str end)
  text = strtrim(text)
  -- number over the icon: whole seconds, empty when the spell is ready (a sample "5" while the alert is being moved)
  local num = cd > 0 and tostring(math.ceil(cd)) or ""
  if (unlocked or alertTest) and not alertSpell then num = "5" end
  alert.cdText:SetText(num)
  if force or text ~= alertShown then
    alertShown = text
    alert.text:SetText(text)
    ApplyLook()
  end
end

local function ShowAlert(text, icon, sound, spellName, test)
  alertTest = test and true or false
  alertSpell = not test and spellName or nil
  alertRaw = text
  RenderAlertText(true)
  alert.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
  alert:SetAlpha(1)
  alert:Show()
  -- at least the seconds on screen; if the spell is still on cooldown, at least 3 s after it is ready
  local cd = test and 0 or CdLeft(spellName)
  alertEnd = GetTime() + max(Opt("alertDur"), cd > 0 and (cd + 3) or 0)
  if sound and Opt("alertSound") then PlayAlertSound() end
end

alert:SetScript("OnUpdate", function(self)
  if unlocked then self:SetAlpha(1) return end
  local left = alertEnd - GetTime()
  if left <= 0 then self:Hide() elseif left < 1 then self:SetAlpha(left) end
  if alertSpell and (Opt("alertCdIcon") or alertRaw:find("{cd}", 1, true)) and GetTime() - alertTick > 0.2 then
    alertTick = GetTime()
    RenderAlertText()
  end
end)
alert:SetScript("OnDragStart", function(self) if unlocked then self:StartMoving() end end)
alert:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  local point, _, _, x, y = self:GetPoint()
  Cad.db.comms = Cad.db.comms or {}
  Cad.db.comms.alertPos = { point, floor(x + 0.5), floor(y + 0.5) }
end)
alert:RegisterForDrag("LeftButton")

local function SetUnlocked(v)
  unlocked = v and true or false
  alert:EnableMouse(unlocked)
  if unlocked then
    ShowAlert(L("Drag me where you want the alert"), select(3, GetSpellInfo(48788)))
    alertEnd = math.huge
  else
    alertEnd = 0
  end
  UI.RefreshAll()   -- lights / turns off the Move alert button
end

local function AllowedSender(name)
  if not Opt("alertLeader") then return true end
  local r = Cad.roster[name]
  local unit = r and r.unit
  if not unit then return false end
  if GetNumRaidMembers() > 0 then return UnitIsRaidOfficer(unit) and true or false end
  return UnitIsPartyLeader(unit) and true or false
end

-- Does the spell have more cooldown left on me than the user allows? (the global cooldown does not count)
local function CdTooLong(name)
  if not (name and Opt("alertCdCheck")) then return false end
  return CdLeft(name) > min(Opt("alertMaxCd"), Opt("alertDur"))
end

local lastAlert = 0
local function OnAlert(sender, data)
  if not Opt("alert") then return end
  local id, target = strsplit(";", data)
  id = tonumber(id)
  if not id then return end
  if target and target ~= "" and target ~= ME then return end
  if not AllowedSender(sender) then Cad:Debug("comm", "alert from %s ignored (not leader / assistant)", sender) return end
  if GetTime() - lastAlert < 2 then return end
  lastAlert = GetTime()
  local name, _, icon = GetSpellInfo(id)
  if CdTooLong(name) then Cad:Debug("comm", "alert from %s: %s is on cooldown, ignored", sender, name) return end
  Cad:Debug("comm", "alert from %s: use %s", sender, tostring(name))
  ShowAlert(AlertText(sender, name or ("spell " .. id)), icon, true, name)
end

-- /cadalert <player|all> <spell name or ID>     /cadalert test     /cadalert move
local function FindSpell(text)
  local id = tonumber(text)
  if id then return id end
  text = text:lower()
  for sid in pairs(Cad.spells) do
    local n = GetSpellInfo(sid)
    if n and n:lower() == text then return sid end
  end
end

SLASH_CADALERT1 = "/cadalert"
SlashCmdList["CADALERT"] = function(msg)
  msg = strtrim(msg or "")
  if msg == "test" then
    local n, _, icon = GetSpellInfo(48788)
    ShowAlert(AlertText(ME, n or "spell 48788"), icon, true, n, true)
    return
  elseif msg == "move" then
    SetUnlocked(not unlocked)
    return
  end
  local who, spell = msg:match("^(%S+)%s+(.+)$")
  local id = spell and FindSpell(spell)
  if not id then Cad.Print("/cadalert <player|all> <spell name or ID>  -  also: /cadalert test, /cadalert move") return end
  if not Opt("on") then Cad.Print("Communication is off (Communication > Cooldown sharing).") return end
  if not Channel() then Cad.Print("You are not in a group.") return end
  local target = (who:lower() == "all") and "" or who
  -- to one player: whisper to him only; "all" (to test): the group channel
  Send(PREFIX_CAD, format("ALERT;%d;%s", id, target), target ~= "" and target or nil)
  Cad.Print(format("alert sent: %s -> %s", who, GetSpellInfo(id) or id))
end

-- Clicking a bar whispers the player (core); when the spell is ready it also asks his Cadence to show the alert
-- Other formats (External alerts) are sent by External.lua
Cad.OnWhisperClick = function(player, spellID)
  if not Opt("on") then return end
  if Channel() then
    Send(PREFIX_CAD, format("ALERT;%d;%s", spellID, player), player)
    Cad:Debug("comm", "sent CADENCE (WHISPER to %s): ALERT | spell %d | for %s", player, spellID, player)
  else
    Cad:Debug("comm", "CADENCE alert not sent: no group")
  end
  local X = Cad.Comms and Cad.Comms.Ext
  if X then X.SendClick(player, spellID) end
end

-- What the external-alert files (External.lua, Ext_*.lua) can use
Cad.Comms = {
  ME = ME, Opt = Opt, SetOpt = SetOpt, clients = clients,
  AddDefaults = function(t) for k, v in pairs(t) do if DEFAULTS[k] == nil then DEFAULTS[k] = v end end end,
  AllowedSender = AllowedSender, CdTooLong = CdTooLong, AlertText = AlertText, ShowAlert = ShowAlert,
  Throttle = function()          -- at most one alert every 2 s
    if GetTime() - lastAlert < 2 then return false end
    lastAlert = GetTime()
    return true
  end,
}

---------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------
local MAXITEMS = 40

local replyAt, resyncAt, lastReply = nil, nil, -100   -- pending answer to a hello / last full resend / last answer sent
local sentCAD, sentMRT = {}, {}   -- [spellID] = end time of the cooldown we told that format

local function OnCad(sender, msg)
  -- every message of Cadence is "KIND;data": KIND = CD, BUF, HI or ALERT; the data has its own ";" and ":" inside
  local kind, data = strsplit(";", msg, 2)
  local now = GetTime()
  Seen(sender, "cad")
  if kind == "HI" then
    -- "HI;<version>" = somebody joined / reloaded (they may have lost their state); "HI;<version>;1" = an ANSWER to a hello
    local ver, isReply = strsplit(";", data or "")
    clients[sender].ver = ver
    Cad:Debug("comm", "Cadence %s detected (%s)%s", sender, tostring(ver), isReply == "1" and " - answer" or "")
    if isReply == "1" then
      replyAt = nil          -- somebody already answered: we stay quiet (an answer never starts another answer)
    else
      -- answer ONCE after a random wait (a single answer reaches everybody; more than one is harmless, just wasteful)
      if not replyAt and now - lastReply > 10 then replyAt = now + 1 + math.random() * 3 end
      -- their client may have lost its state: send our cooldowns again (at most once every 20 s)
      if not resyncAt or now - resyncAt > 20 then resyncAt = now; wipe(sentCAD) end
    end
    return
  end
  if kind == "ALERT" and data then OnAlert(sender, data) return end
  if not Opt("cadIn") or not data then return end
  if kind == "CD" then
    local n = 0
    for item in data:gmatch("[^;]+") do
      n = n + 1
      if n > MAXITEMS then break end
      local id, rem, dur = strsplit(":", item)
      id = tonumber(id)
      if id then Cad:RemoteCooldown(sender, id, rem, dur, "exact") end
    end
  elseif kind == "BUF" then
    local id, dur, rem, dst = strsplit(":", data)
    id = tonumber(id)
    if id then Cad:RemoteBuff(sender, id, dst, dur, rem) end
  end
end

local function OnMRT(sender, msg)
  local mod, sub, data = strsplit("\t", msg, 3)
  if mod ~= "rcd" or sub ~= "SQ" or not data then return end
  if not Opt("mrtIn") then return end
  if CadRecent(sender) and Opt("cadIn") then return end   -- the same person already tells us with Cadence (and the duration)
  local n = 0
  for item in data:gmatch("[^;]+") do
    n = n + 1
    if n > MAXITEMS then break end
    local id, rem = strsplit(":", item)
    id = tonumber(id)
    if id then Cad:RemoteCooldown(sender, id, rem, nil, "exact") end
  end
end

local function OnBLT(sender, msg)
  local kind, data = strsplit(":", msg, 2)
  if kind ~= "CD" or not data then return end
  if not Opt("bltIn") then return end
  local caster, _, id, _, isItem = strsplit(";", data)
  id = tonumber(id)
  if not caster or not id or isItem == "true" then return end
  Cad:RemoteCooldown(caster, id, nil, nil, "seen")
end

local f = CreateFrame("Frame")
f:SetScript("OnEvent", function(self, event, ...)
  if event == "CHAT_MSG_ADDON" then
    local prefix, msg, channel, sender = ...
    local X = Cad.Comms and Cad.Comms.Ext      -- messages of other addons / WeakAuras (External.lua + Ext_*.lua)
    if X and X.byPrefix[prefix] then
      if Opt("on") and sender then X.Receive(prefix, msg, channel, sender) end
      return
    end
    if not Opt("on") or not msg or sender == ME or not Cad.roster[sender] then return end
    if channel == "WHISPER" then
      -- only the alert (sent to one player) travels by whisper
      if prefix ~= PREFIX_CAD or msg:sub(1, 6) ~= "ALERT;" then return end
    elseif channel ~= "RAID" and channel ~= "PARTY" and channel ~= "BATTLEGROUND" then return end
    if prefix == PREFIX_CAD then OnCad(sender, msg)
    elseif MRT_PREFIXES[prefix] then
      Seen(sender, "mrt")      -- any MRT message (version, raid check, cooldowns...) shows that they have it
      OnMRT(sender, msg)
    elseif prefix == PREFIX_BLT then
      Seen(sender, "blt")      -- same for BLT (version, glyphs, casts)
      OnBLT(sender, msg) end
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    -- you used the spell the alert asks for: the alert goes away
    local unit, spellName = ...
    if unit == "player" and alertSpell and spellName == alertSpell and not unlocked then
      alertSpell = nil; alertEnd = 0; alert:Hide()
    end
  elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
    local _, sub, srcGUID, _, _, _, dstName, _, spellID, spellName = ...
    if sub ~= "SPELL_CAST_SUCCESS" or srcGUID ~= UnitGUID("player") then return end
    if not (Opt("on") and Opt("bltOut") and HasPeer("blt")) then return end
    spellID = Cad.SPELL_ALIAS[spellID] or spellID
    if not Cad.spells[spellID] then return end
    Send(PREFIX_BLT, format("CD:%s;%s;%d;%s", ME, spellName or "", spellID, dstName or ""))
  end
end)

---------------------------------------------------------------------
-- Sending your own cooldowns (checked once a second, only what changed)
---------------------------------------------------------------------
local lastRoster, helloAt = 0, nil

-- Own cooldowns that changed since the last time we told this format (sentT), as { {id, remaining, duration} }
local function Changes(sentT, now)
  local prefix = ME .. ":"
  local list = {}
  for key, exp in pairs(Cad.cdExp) do
    if key:sub(1, #prefix) == prefix and not Cad.threatWin[key] and exp - now > 2 then
      local id = tonumber(key:match(":(%d+)$"))
      local s = id and Cad.spells[id]
      if s and (not sentT[id] or abs(sentT[id] - exp) > 1.5) then
        list[#list + 1] = { id, exp - now, Cad:GetDuration(ME, s) }
        sentT[id] = exp
      end
    end
  end
  for id, sentExp in pairs(sentT) do
    local e = Cad.cdExp[prefix .. id]
    if not e or e <= now then
      -- "ready" is only worth a message when it ended EARLY (reset, reduction); the others already know when it ends by itself
      if sentExp - now > 2 then list[#list + 1] = { id, 0, 0 } end
      sentT[id] = nil
    end
  end
  return list
end

-- Each format is only sent when somebody in the group uses that addon
local function SendOwn()
  if not Opt("on") or not Channel() then return end
  local now = GetTime()
  if Opt("cadOut") and HasPeer("cad") then
    local list = Changes(sentCAD, now)
    if #list > 0 then Cad:Debug("comm", "sending %d own cooldown(s) to Cadence users", #list) end
    for i = 1, #list, 10 do
      local a = {}
      for j = i, math.min(i + 9, #list) do
        local c = list[j]
        a[#a + 1] = format("%d:%d:%d", c[1], floor(c[2] + 0.5), floor(c[3] + 0.5))
      end
      Send(PREFIX_CAD, "CD;" .. table.concat(a, ";"))
    end
  else
    wipe(sentCAD)         -- the next time somebody shows up we tell them everything
  end
  if Opt("mrtOut") and HasPeer("mrt") then
    local list = Changes(sentMRT, now)
    if #list > 0 then Cad:Debug("comm", "sending %d own cooldown(s) to MRT users", #list) end
    for i = 1, #list, 10 do
      local b = {}
      for j = i, math.min(i + 9, #list) do b[#b + 1] = format("%d:%d", list[j][1], floor(list[j][2])) end
      Send(PREFIX_MRT, "rcd\tSQ\t" .. table.concat(b, ";"))
    end
  else
    wipe(sentMRT)
  end
end

-- Effect of your own spell (effect bar): real duration and time left
local function OnOwnBuff(spellID, dur, remaining, dst)
  if not (Opt("on") and Opt("cadOut") and HasPeer("cad")) then return end
  Send(PREFIX_CAD, format("BUF;%d:%d:%d:%s", spellID, floor(dur + 0.5), floor(remaining + 0.5), dst or ""))
end

local acc = 0
local function OnUpdate(self, elapsed)
  qacc = qacc + elapsed
  if qacc >= 0.3 then
    qacc = 0
    local m = table.remove(queue, 1)
    if m then SendAddonMessage(m[1], m[2], m[3], m[4]) end
  end
  acc = acc + elapsed
  if acc < 1 then return end
  acc = 0
  if not Opt("on") then return end
  -- we joined a group / somebody joined: ONE hello so the other Cadence clients find us
  local n = GetNumRaidMembers() + GetNumPartyMembers()
  if n ~= lastRoster then
    if n > lastRoster and not helloAt then helloAt = GetTime() + 3 + math.random() * 3 end
    lastRoster = n
  end
  local now = GetTime()
  if helloAt and now >= helloAt then
    helloAt, replyAt = nil, nil
    if Opt("cadOut") then Send(PREFIX_CAD, "HI;" .. VERSION) end
  end
  if replyAt and now >= replyAt then                  -- answer a hello (nobody else did)
    replyAt, lastReply = nil, now
    if Opt("cadOut") then Send(PREFIX_CAD, "HI;" .. VERSION .. ";1") end
  end
  SendOwn()
end

-- The module does nothing while "Enable communication" is off: no events, no timer, no messages
function Apply()
  local on = Opt("on")
  if on then
    lastRoster = 0       -- if we are in a group, the hello goes out again
    f:RegisterEvent("CHAT_MSG_ADDON")
    f:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
    f:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
  else
    f:UnregisterEvent("CHAT_MSG_ADDON")
    f:UnregisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
    f:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    wipe(queue); wipe(sentCAD); wipe(sentMRT); wipe(clients); helloAt, replyAt = nil, nil
  end
  f:SetScript("OnUpdate", on and OnUpdate or nil)
  Cad.OnOwnBuff = on and OnOwnBuff or nil
end
-- Starts once the saved options are loaded (this file runs before that)
Cad.onLoad[#Cad.onLoad + 1] = function()
  PlaceAlert()
  Apply()
end
-- Export / import: the options travel in three parts (sharing, alert, alert position)
do
  local ENUM = {
    alertChannel = { Master = true, SFX = true, Music = true, Ambience = true },
    alertOutline = { NONE = true, OUTLINE = true, THICKOUTLINE = true },
    alertTextAlign = { LEFT = true, CENTER = true, RIGHT = true },
    alertIconPos = { LEFT = true, RIGHT = true, HIDE = true },
  }
  local RANGE = { alertFontSize = { 8, 32 }, alertIconSize = { 16, 64 }, alertCdSize = { 8, 40 }, alertBorderSize = { 1, 6 },
    alertBgAlpha = { 0, 100 }, alertBorderAlpha = { 0, 100 }, alertScale = { 50, 200 }, alertDur = { 2, 15 }, alertMaxCd = { 0, 120 } }
  local function Valid(k, v)
    if ENUM[k] then return ENUM[k][v] == true end
    if RANGE[k] then return v >= RANGE[k][1] and v <= RANGE[k][2] end
    if k == "alertTextColor" or k == "alertBg" or k == "alertBorderColor" then return v:match("^%x%x%x%x%x%x$") ~= nil end
    return true
  end
  local POINTS = { CENTER = true, TOP = true, BOTTOM = true, LEFT = true, RIGHT = true,
    TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true }
  local Mk = Cad.FlatExportPart
  Cad:RegisterExportModule({ id = "comms", label = "Communication", order = 10, parts = {
    Mk("comms", DEFAULTS, function(k) return not k:find("^alert") end, "share", "Cooldown sharing", false, Valid),
    Mk("comms", DEFAULTS, function(k) return k:find("^alert") ~= nil end, "alert", "Cooldown alert (sound, text, look)", false, Valid),
    { key = "pos", label = "Alert position on screen", defOff = true,
      get = function(p)
        local pos = type(p.comms) == "table" and p.comms.alertPos
        if type(pos) == "table" then return { alertPos = { pos[1], pos[2], pos[3] } } end
        return {}
      end,
      clean = function(d)
        local a = d.alertPos
        if type(a) == "table" and POINTS[a[1]] and type(a[2]) == "number" and type(a[3]) == "number"
          and a[2] > -5000 and a[2] < 5000 and a[3] > -5000 and a[3] < 5000 then
          return { alertPos = { a[1], a[2], a[3] } }
        end
        return {}
      end,
      apply = function(p, d)
        if d.alertPos then
          if type(p.comms) ~= "table" then p.comms = {} end
          p.comms.alertPos = d.alertPos
        end
      end },
  } })
end

-- The options are in the profile: when another profile is activated, everything is read again
Cad.onProfile = Cad.onProfile or {}
Cad.onProfile[#Cad.onProfile + 1] = function()
  if not Cad.db then return end
  PlaceAlert()
  Apply()
  ApplyLook()
  if UI and UI.RefreshAll then UI.RefreshAll() end
end

---------------------------------------------------------------------
-- Page
---------------------------------------------------------------------
local function Names(kind)
  local t = {}
  for name, c in pairs(clients) do
    if c[kind] and Cad.roster[name] then t[#t + 1] = name .. ((kind == "cad" and c.ver) and (" " .. c.ver) or "") end
  end
  table.sort(t)
  return #t > 0 and table.concat(t, ", ") or "-"
end

-- A block of the page: the stack of framed boxes of the configuration window (Cad.cfgStack).
-- Inside a tab panel the stack grows the panel (tabs.SetHeight); in a page it grows the page.
local function PanelStack(s, tabs, panel)
  if not tabs then return Cad.cfgStack(s, -10) end
  return Cad.cfgStack({ child = panel, SetContentHeight = function(_, h) tabs.SetHeight(panel, h) end }, -10)
end

-- check box of an option, as a row of a box
local function CheckRow(b, label, key)
  return b:Ctrl(UI.Check(b, label, function() return Opt(key) end, function(v) SetOpt(key, v) end), 14, 26)
end

-- row "label  [control]": make(parent) builds the control, which goes at labelW to the right of the label
local function LabelRow(b, label, labelW, make, h)
  local f = CreateFrame("Frame", nil, b)
  f:SetWidth(labelW + 260)
  f:SetHeight(h or 24)
  UI.Label(f, label, 0, 0, h or 24)
  local w = make(f)
  UI.Place(w, f, labelW, 0)
  return b:Ctrl(f, 14, (h or 24) + 6)
end

Cad.cfgPages[#Cad.cfgPages + 1] = {
  key = "comms", label = "CD sharing", title = "Cooldown sharing with other clients",
  group = "comms",
  build = function(s)
    local st = PanelStack(s)
    local b = st:Box("Communication")
    CheckRow(b, "Enable communication", "on")
    b:Note("Group members only. Spells are recognised by their ID. The owner's own number wins over our estimate; BLT is only used when we did not see the cast.", 14)
    b:Done()

    b = st:Box("Receive from")
    CheckRow(b, "Cadence (exact time and duration, effects)", "cadIn")
    CheckRow(b, "MRT - Method Raid Tools (the owner's remaining time)", "mrtIn")
    CheckRow(b, "BLT Raid Cooldowns (only when we did not see the cast)", "bltIn")
    b:Done()

    b = st:Box("Send (only yours, and only if someone has that addon)")
    CheckRow(b, "To Cadence users", "cadOut")
    CheckRow(b, "To MRT users (in MRT's format)", "mrtOut")
    CheckRow(b, "To BLT users (your casts in BLT's format)", "bltOut")
    b:Done()

    b = st:Box("Detected in your group")
    local det = b:Note("", 14)
    b:Done()
    UI.OnRefresh(function()
      det:SetText(F("Cadence: {1}\nMRT: {2}\nBLT: {3}", Names("cad"), Names("mrt"), Names("blt")))
      b:Relayout()
    end)
  end,
}

-- The alert has its own page (same options table)
-- Test and Move alert live in the header of the page (only on this page)
local function AlertHeadControls(parent)
  local fr = CreateFrame("Frame", nil, parent)
  fr:SetWidth(212); fr:SetHeight(24)
  local moveBtn = UI.Button(fr, "Move alert", 100, 22, function() SetUnlocked(not unlocked) end)
  moveBtn:SetPoint("TOPRIGHT", fr, "TOPRIGHT", 0, 0)
  local testBtn = UI.Button(fr, "Test", 80, 22, function() SlashCmdList["CADALERT"]("test") end)
  testBtn:SetPoint("RIGHT", moveBtn, "LEFT", -6, 0)
  UI.OnRefresh(function() moveBtn:SetActive(unlocked) end)   -- lit while the alert can be dragged
  return fr
end

Cad.cfgPages[#Cad.cfgPages + 1] = {
  key = "commsAlert", label = "CD alert", title = "Cooldown alert",
  group = "comms", headControls = AlertHeadControls,
  build = function(s)
    local tabs = Cad.cfgMakeTabs(s, { "Alert", "Appearance" })

    -- ---- tab Alert ----
    local c = tabs.NewPanel(400)
    local st = PanelStack(s, tabs, c)
    local b = st:Box("When somebody asks me to use a cooldown")
    CheckRow(b, "Show an alert when somebody asks me to use a cooldown", "alert")
    CheckRow(b, "Only from the raid leader / assistants (party: leader)", "alertLeader")
    b:Done()

    b = st:Box("Sound")
    CheckRow(b, "Play a sound", "alertSound")
    LabelRow(b, "Sound", 120, function(f)
      local p = UI.Picker(f, 200, SoundList, function() return Opt("alertSoundName") end,
        function(v) SetOpt("alertSoundName", v) end,
        function(row, item) row.onPlay = function(name) PlayAlertSound(name) end end)
      UI.Place(UI.Button(f, "Play", 60, 22, function() PlayAlertSound() end), f, 210 + 120, 0)
      return p
    end)
    LabelRow(b, "Audio channel", 120, function(f)
      return UI.Choice(f, 200, { { "Master", "Master (plays even if effects are off)" }, { "SFX", "Sound effects" },
        { "Music", "Music" }, { "Ambience", "Ambience" } },
        function() return Opt("alertChannel") end, function(v) SetOpt("alertChannel", v); PlayAlertSound() end)
    end)
    b:Done()

    b = st:Box("When the spell is on cooldown")
    CheckRow(b, "Do not show the alert if the spell still has too much cooldown left", "alertCdCheck")
    LabelRow(b, "Cooldown left allowed (s)", 190, function(f)
      local e = UI.BoundEdit(f, 50, function() return tostring(Opt("alertMaxCd")) end, function(t)
        local n = tonumber(t)
        if not n then UI.RefreshAll() return end
        SetOpt("alertMaxCd", min(max(floor(n), 0), Opt("alertDur")))   -- never more than the seconds on screen
        UI.RefreshAll()
      end, 3)
      local h = UI.Help(f, "Cooldown left allowed", {
        "Type the seconds of cooldown the spell can still have on you for the alert to show.",
        "0 = only when the spell is ready.",
        "It can never be more than the seconds on screen: a bigger number is changed to that value.",
      })
      UI.Place(h, f, 190 + 60, 2)
      return e
    end)
    b:Ctrl(UI.Slider(b, "Seconds on screen", function() return Opt("alertDur") end,
      function(v) SetOpt("alertDur", v) end, 2, 15, 1, 300), 14, 44)
    b:Done()

    local X = Cad.Comms and Cad.Comms.Ext
    if X then X.BuildSection(st, UI, Opt, SetOpt) end

    -- ---- tab Appearance ----
    c = tabs.NewPanel(700)
    st = PanelStack(s, tabs, c)
    local function Slide(box, label, key, lo, hi, step)
      box:Ctrl(UI.Slider(box, label, function() return Opt(key) end, function(v) SetOpt(key, v) end, lo, hi, step, 300), 14, 44)
    end
    -- color: a swatch (click it to open the color picker) and the hex "RRGGBB" to type; alphaKey = its opacity option
    local function ColorField(box, label, key, alphaKey)
      local f = CreateFrame("Frame", nil, box)
      f:SetWidth(440); f:SetHeight(24)
      UI.Label(f, label, 0, 0, 24)
      local sw = CreateFrame("Button", nil, f)
      sw:SetSize(22, 22)
      UI.Place(sw, f, 120, -1)
      UI.Flat(sw, UI.C.field, UI.C.border)
      local tex = sw:CreateTexture(nil, "ARTWORK")
      tex:SetPoint("TOPLEFT", sw, "TOPLEFT", 2, -2)
      tex:SetPoint("BOTTOMRIGHT", sw, "BOTTOMRIGHT", -2, 2)
      tex:SetTexture(FLAT)
      local function Paint() tex:SetVertexColor(OptRGB(key)) end
      sw:SetScript("OnClick", function()
        UI.PickColor(Opt(key), alphaKey and Opt(alphaKey) or nil, function(hex, a)
          SetOpt(key, hex)
          if alphaKey and a then SetOpt(alphaKey, a) end
          Paint()
        end, UI.RefreshAll)
      end)
      UI.Tip(sw, alphaKey and "Pick color and opacity" or "Pick color")
      local edit = UI.BoundEdit(f, 80, function() return Opt(key) end, function(t)
        t = tostring(t or ""):gsub("#", ""):upper()
        if HexRGB(t) then SetOpt(key, t) end
        Paint()
      end, 7)
      UI.Place(edit, f, 150, 0)
      UI.Label(f, "hex RRGGBB, or click the square", 240, 0, 24, "GameFontHighlightSmall", UI.C.dim)
      UI.OnRefresh(Paint)
      Paint()
      box:Ctrl(f, 14, 30)
    end

    b = st:Box("Reset")
    local pv = CreateFrame("Frame", nil, b)
    pv:SetWidth(460); pv:SetHeight(24)
    -- back to the default look (text, background, icon and border; the sound and the position stay)
    UI.Place(UI.Button(pv, "Reset to default", 130, 22, function()
      UI.Confirm("Reset the look of the alert to the defaults?", "Reset", function()
        for _, k in ipairs({ "alertFont", "alertFontSize", "alertOutline", "alertTextColor", "alertTextAlign", "alertText",
          "alertBg", "alertBgAlpha", "alertIconPos", "alertIconSize", "alertCdIcon", "alertCdSize",
          "alertBorder", "alertBorderColor", "alertBorderSize", "alertBorderAlpha" }) do
          SetOpt(k, DEFAULTS[k])
        end
        UI.RefreshAll()
      end, true)
    end), pv, 0, 0)
    b:Ctrl(pv, 14, 30)
    b:Done()

    b = st:Box("Text")
    LabelRow(b, "Font", 120, function(f)
      return UI.Picker(f, 220, function() return Cad.LSM and Cad.LSM:List("font") or { "Friz Quadrata TT" } end,
        function() return Opt("alertFont") end, function(v) SetOpt("alertFont", v) end)
    end)
    Slide(b, "Font size", "alertFontSize", 8, 32, 1)
    LabelRow(b, "Outline", 120, function(f)
      return UI.Choice(f, 140, { { "NONE", "None" }, { "OUTLINE", "Outline" }, { "THICKOUTLINE", "Thick outline" } },
        function() return Opt("alertOutline") end, function(v) SetOpt("alertOutline", v) end)
    end)
    ColorField(b, "Text color", "alertTextColor")
    LabelRow(b, "Alignment", 120, function(f)
      return UI.Choice(f, 140, { { "LEFT", "Left" }, { "CENTER", "Center" }, { "RIGHT", "Right" } },
        function() return Opt("alertTextAlign") end, function(v) SetOpt("alertTextAlign", v) end)
    end)
    LabelRow(b, "Message", 120, function(f)
      UI.Place(UI.Help(f, "Words you can use in the message", {
        "{sender}: the name of the player who sent you the alert.",
        "{spell}: the name of the spell they ask you to use.",
        "{cd}: the seconds of cooldown that spell still has on you, counting down (empty when it is ready).",
        "Example: {spell} NOW! ({sender}) {cd}",
        "Up to 80 letters. If you leave it empty the default message is used.",
      }), f, 120 + 230, 2)
      return UI.BoundEdit(f, 220, function() return Opt("alertText") end,
        function(t) if t ~= "" then SetOpt("alertText", t) end end, 80)
    end)
    b:Done()

    b = st:Box("Background")
    ColorField(b, "Color", "alertBg", "alertBgAlpha")
    Slide(b, "Opacity %", "alertBgAlpha", 0, 100, 5)
    b:Done()

    b = st:Box("Icon")
    LabelRow(b, "Position", 120, function(f)
      return UI.Choice(f, 140, { { "LEFT", "Left" }, { "RIGHT", "Right" }, { "HIDE", "Hidden" } },
        function() return Opt("alertIconPos") end, function(v) SetOpt("alertIconPos", v) end)
    end)
    Slide(b, "Icon size", "alertIconSize", 16, 64, 2)
    CheckRow(b, "Show the cooldown time on the icon", "alertCdIcon")
    Slide(b, "Time size", "alertCdSize", 8, 40, 1)
    b:Done()

    b = st:Box("Border")
    CheckRow(b, "Show the border", "alertBorder")
    ColorField(b, "Color", "alertBorderColor", "alertBorderAlpha")
    Slide(b, "Thickness", "alertBorderSize", 1, 6, 1)
    Slide(b, "Opacity %", "alertBorderAlpha", 0, 100, 5)
    b:Done()

    tabs.Show(1)
  end,
}

-- The WeakAura for players who do not have Cadence (it only shows the alerts Cadence sends)
local GOLD = "|cffFFD100"
Cad.cfgPages[#Cad.cfgPages + 1] = {
  key = "commsWA", label = "WeakAura alert", title = "WeakAura alert",
  group = "comms",
  build = function(s)
    local st = PanelStack(s)
    local b = st:Box("What it is")
    b:Note("A " .. GOLD .. "WeakAura|r that shows on screen the alerts Cadence generates (\"use this cooldown!\"). It only shows alerts; it does not track cooldowns.", 14, true)
    b:Done()

    b = st:Box("Who it is for")
    b:Note("Players who " .. GOLD .. "do not have Cadence|r but use WeakAuras. When you click one of their bars, the alert goes to them and the WeakAura shows it on their screen. Players who have Cadence do not need it.", 14, true)
    b:Done()

    b = st:Box("How to share it")
    b:Note("Press " .. GOLD .. "Export WeakAura|r and copy the text. Send it to the player: they paste it in WeakAuras with " .. GOLD .. "Import|r. Its look and options are set inside WeakAuras, in its Custom Options.", 14, true)
    local row = CreateFrame("Frame", nil, b)
    row:SetWidth(440); row:SetHeight(26)
    local export = UI.Button(row, "Export WeakAura", 160, 24, function()
      if Cad.Comms.OpenWeakAuraExport then Cad.Comms.OpenWeakAuraExport() end
    end)
    UI.Place(export, row, 0, 0)
    local tested = UI.Text(row, "Tested with WeakAuras 5.22.1 Beta and 4.0.0.", "GameFontHighlightSmall", UI.C.dim)
    tested:SetPoint("LEFT", export, "RIGHT", 12, 0)
    b:Ctrl(row, 14, 30)
    b:Done()
  end,
}
