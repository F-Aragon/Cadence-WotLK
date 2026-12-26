-- Core.lua
-- Saved variables (zones), roster, talents, combat-log tracking, slash commands.
local ADDON, Cad = ...   -- ADDON: used in the ADDON_LOADED handler

local GetTime = GetTime
local band = bit.band
local MAX = Cad.MAX_ZONES

-- Combat log affiliation flags (own numeric values, no dependency on Blizzard_CombatLog)
local GROUP_MASK = 0x00000001 + 0x00000002 + 0x00000004   -- mine + party + raid

---------------------------------------------------------------------
-- Defaults
---------------------------------------------------------------------
-- Profile options (shared by all zones). Zones and custom cooldowns are added by Profiles.lua.
Cad.globalDefaults = {
  offlineDelay = 0,     -- seconds a player must be offline before the bars disappear (0 = at once)
  dimRange = false,     -- dim players that are out of range
  hideAlone = false,    -- no bars while you are not in a group (fake players of the test modes still show)
  effectBar = true,     -- show the effect bar (the one that shows how long an effect lasts); off = no effect bar anywhere
  showTarget = true,    -- while a cooldown runs, the bar also shows who the spell was cast on ("Name > Target"), even without the effect bar
  hideBuff = {},        -- [spellID] = true: do not show the effect bar of that cooldown (all zones)
  overrides = {},       -- [spellID] = { dur, buff, talents }: edited cooldown / buff duration / talent conditions of built-in spells
  -- cooldown reset (Reset.lua): master switch, built-in sources, modules (by id) and spells each module must not reset
  resetEnabled = false,
  resetDBM = false,         -- reset when DBM reports a kill / wipe
  resetCompare = false,     -- reset when several of your cooldowns become ready at once
  resetMods = {},           -- [module id or option] = boolean (nil = the module's default)
  resetExcl = {},           -- .base = { [spellID] = true } never reset (one list for all sources); modules may keep their own non-spell lists
  showUnknownRole = false,  -- role filter: show every cooldown of a player whose role is not known yet
  -- Clicks on a bar: button = LeftButton|RightButton|MiddleButton|Button4|Button5, mod = NONE|SHIFT|CTRL|ALT
  clickWhisper = { button = "LeftButton", mod = "NONE" },    -- whisper the player
  clickRaid = { button = "LeftButton", mod = "SHIFT" },      -- say it in raid (party if not in a raid)
  -- Display of the bars (all zones; a zone can override it, see Cad.DISPLAY_KEYS)
  width = 175, height = 20, spacing = 0,
  iconSide = "LEFT",      -- LEFT | RIGHT
  growth = "DOWN_RIGHT",  -- DOWN_RIGHT | DOWN_LEFT | UP_RIGHT | UP_LEFT (fill a column, then the next one on that side)
  maxRows = 16,           -- bars per column before moving to the next one (0 = no limit)
  showReady = true,       -- show bars for spells that are ready
  border = true,          -- a thin dark border around each bar (useful with spacing 0)
  borderSize = 0.25,      -- thickness of that border (0.25 .. 2)
  buffBorder = true,      -- effect outline around the effect bar
  buffBorderSize = 0.25,  -- its thickness (0.25 .. 2)
  alphaCD = 100, alphaReady = 100, alphaBuff = 100,   -- opacity (%) on cooldown / ready / effect bar
  roles = {},             -- [spellID] = { dps, tank, heal } booleans that differ from Cad.ROLE_DEFAULTS
  -- Look of the bars (names from LibSharedMedia)
  texture = "Cadence Solid",
  texIntensity = 100,     -- how strongly the texture shows over the bar color (0 .. 200, 100 = the texture as the file is)
  font = "Cadence Condensed SemiBold",
  fontSize = 12,
  fontOutline = "NONE",   -- NONE | OUTLINE | THICKOUTLINE
  -- Text of the effect bar: "Caster > Target"
  txtName = true,         -- show the caster's name
  txtTarget = true,       -- show the target ("Group" when it hit several players)
  txtConnector = true,    -- show the connector between them
  txtSep = " > ",         -- the connector, spaces included (max 12 characters)
  txtNameMax = 0,         -- max letters of the name (0 = no limit)
  txtTargetMax = 0,       -- max letters of the target (0 = no limit)
  msgWhisper = "Use {spell} {when}",
  msgRaid = "{player}'s {spell} ({status})",
}

-- Own texture intensity of a class (texInt_<CLASS>): false = use texIntensity, a number 0 .. 200 = that class's own value
for _, cl in ipairs(Cad.classOrder) do Cad.globalDefaults["texInt_" .. cl] = false end
Cad.globalDefaults.texInt_PRIEST, Cad.globalDefaults.texInt_ROGUE, Cad.globalDefaults.texInt_HUNTER = 200, 200, 130

-- Default anchor position of each zone (offset from the screen center)
local ZONE_POS = { { -410, 250 }, { 240, 0 }, { -240, 0 }, { 0, 200 }, { 240, 200 }, { -240, 200 } }
local function ZonePos(i)
  local p = ZONE_POS[i]
  if p then return p[1], p[2] end
  return 30 * (i - 6), -30 * (i - 6)   -- beyond the first six: cascade from the center
end

function Cad.ZoneDefaults(i)
  local x, y = ZonePos(i)
  local z = {
    enabled = (i == 1),
    name = "Zone " .. i,
    point = "CENTER", relPoint = "CENTER", x = x, y = y,
    override = false,     -- while false, the display values below mirror the profile's (Cad:SyncDisplay)
    locked = true,        -- anchor locked (hidden)
    tracked = {},         -- [spellID] = true/false (nil = the spell's default, only if useDefaults)
    useDefaults = (i == 1),  -- the first zone of a profile starts with the default spells
  }
  for _, k in ipairs(Cad.DISPLAY_KEYS) do z[k] = Cad.globalDefaults[k] end   -- one source for the display defaults
  return z
end

-- Media (textures / fonts) by LibSharedMedia name; plain defaults if the library is missing
local LSM = LibStub and LibStub:GetLibrary("LibSharedMedia-3.0", true)
Cad.LSM = LSM

-- Display options that exist in the profile (general) and in every zone (own value when it overrides)
Cad.DISPLAY_KEYS = { "width", "height", "spacing", "iconSide", "growth", "maxRows", "showReady", "border", "borderSize", "buffBorder", "buffBorderSize",
                    "texture", "texIntensity", "font", "fontSize", "fontOutline", "alphaCD", "alphaReady", "alphaBuff",
                    "txtName", "txtTarget", "txtConnector", "txtSep", "txtNameMax", "txtTargetMax" }
Cad.STYLE_KEYS = { border = true, borderSize = true, buffBorder = true, buffBorderSize = true, texture = true, texIntensity = true, font = true, fontSize = true, fontOutline = true,
                  alphaCD = true, alphaReady = true, alphaBuff = true,
                  txtName = true, txtTarget = true, txtConnector = true, txtSep = true,
                  txtNameMax = true, txtTargetMax = true }
for _, cl in ipairs(Cad.classOrder) do
  Cad.DISPLAY_KEYS[#Cad.DISPLAY_KEYS + 1] = "texInt_" .. cl
  Cad.STYLE_KEYS["texInt_" .. cl] = true
end

-- Zones that don't override take the profile's values (zi = one zone, nil = all)
function Cad:SyncDisplay(zi)
  local db = self.db
  for i = 1, #db.zones do
    local z = db.zones[i]
    if (not zi or zi == i) and not z.override then
      for _, k in ipairs(Cad.DISPLAY_KEYS) do z[k] = db[k] end
    end
  end
end

function Cad:ApplyDisplay(key)
  if Cad.STYLE_KEYS[key] then
    self:RefreshStyle()
  elseif key == "showReady" then
    self:SyncRoster()
  else
    self:RefreshLayout()
  end
end

-- Profile-wide value (zones that don't override follow it)
function Cad:SetDisplay(key, value)
  self.db[key] = value
  self:SyncDisplay()
  self:ApplyDisplay(key)
end

-- Value of one zone (only meaningful while the zone overrides)
function Cad:SetZoneDisplay(zi, key, value)
  self.db.zones[zi][key] = value
  self:ApplyDisplay(key)
end

function Cad:SetOverride(zi, on)
  self.db.zones[zi].override = on and true or false
  self:SyncDisplay(zi)
  self:RefreshStyle()
  self:RefreshLayout(zi)
  self:SyncRoster()
end

-- zi = a zone (its own look), nil = the profile's
function Cad:GetTexturePath(zi)
  local src = zi and self.db.zones[zi] or self.db
  local name = src and src.texture
  return (LSM and LSM:Fetch("statusbar", name)) or "Interface\\TargetingFrame\\UI-StatusBar"
end

function Cad:GetFontPath(zi)
  local src = zi and self.db.zones[zi] or self.db
  local name = src and src.font
  return (LSM and LSM:Fetch("font", name)) or "Fonts\\FRIZQT__.TTF"
end

function Cad.ClassOK(s, r) return s.class == r.class end

Cad.roster = {}   -- [name] = { class = "PRIEST", unit = "raid5" }
Cad.seen = {}     -- [key] = true: talent spells observed in use (fallback when talents unknown)

local playerFaction
local offlineSince = {}   -- [name] = GetTime() when first seen offline
Cad.unitState = {}         -- [name] = { dead, oor, hidden }
local LGT                 -- LibGroupTalents-1.0 (optional)

local function Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff69ccf0Cadence|r: " .. tostring(msg))
end

Cad.Print = Print

-- Debug mode (Options > Tools > Testing, per account: Cad.root.debug): prints in the chat what the addon does.
-- cat = group of the message (colour); the text is only built while the mode is on.
local DEBUG_COLOR = { cd = "ffd100", reset = "ff6060", buff = "ffa00d", roster = "80ff80", state = "a0a0ff",
                      enc = "ff80ff", src = "40e0d0", comm = "ffb0b0" }
function Cad:Debug(cat, fmt, ...)
  if not (Cad.root and Cad.root.debug) then return end
  local args = { ... }
  for i = 1, select("#", ...) do args[i] = tostring(args[i]) end
  local ok, msg = pcall(format, fmt, unpack(args))
  DEFAULT_CHAT_FRAME:AddMessage(format("|cff69ccf0Cad|r |cff%s[%s]|r %s", DEBUG_COLOR[cat] or "ffffff", cat,
    ok and msg or fmt))
end

local function SpellName(id)
  local s = Cad.spells[id]
  return (s and s.label) or GetSpellInfo(id) or (s and s.name) or ("spell " .. tostring(id))
end
Cad.SpellName = SpellName

-- Saved variables: profiles, the profile of each character and running cooldowns (Profiles.lua).
local function InitDB()
  Cad:InitProfiles()
end

---------------------------------------------------------------------
-- Talents
---------------------------------------------------------------------
local function TalentsKnown(unit)
  return LGT and unit and LGT:GetUnitTalents(unit) and true or false
end

-- Points spent in the talent at (tab, index); used to know if a spell is available
-- Talent spell ID (any rank) -> talent name in the client's language
local talentNames = {}
local function TalentName(id)
  local n = talentNames[id]
  if n == nil then n = GetSpellInfo(id) or false; talentNames[id] = n end
  return n
end

-- Cooldown duration for this player, reduced by their talents.
-- Each entry of `minus` is { talent = talentSpellID, sec = n | {n1, n2, ..} } or { talent = talentSpellID, pct = n | {n1, n2, ..} }:
-- a number is the reduction per rank; a table is the reduction each rank adds (they add up over the ranks the player has).
-- `pct` is a percent of the base cooldown (s.dur).
local function RankReduction(v, rank)
  if type(v) == "table" then
    local sum = 0
    for j = 1, rank do sum = sum + (v[j] or 0) end
    return sum
  end
  return rank * v
end

function Cad:GetDuration(name, s)
  local dur = s.dur
  local r = self.roster[name]
  if s.minus and not s.fixedDur and r and TalentsKnown(r.unit) then
    for _, m in ipairs(s.minus) do
      local tname = TalentName(m.talent)
      local rank = tname and LGT:UnitHasTalent(r.unit, tname) or 0
      if rank > 0 then
        if m.pct then dur = dur - s.dur * RankReduction(m.pct, rank) / 100
        elseif m.sec then dur = dur - RankReduction(m.sec, rank) end
      end
    end
  end
  return dur
end

---------------------------------------------------------------------
-- Which spells are shown (per zone)
---------------------------------------------------------------------
-- Is this spell tracked in zone zi? (A zone with useDefaults starts with the default set.)
function Cad:IsTracked(zi, spellID)
  local z = self.db.zones[zi]
  local t = z.tracked[spellID]
  if t == nil then
    local s = self.spells[spellID]
    return z.useDefaults == true and s ~= nil and s.default == true
  end
  return t
end

-- Faction of a player of the group, from the race (UnitFactionGroup shows the faction of the local player on
-- servers with both factions, UnitRace the real race). The race token (2nd value) is the same in every client language.
-- Read once per player (cleared on every roster sync); when the game can't tell, it is the faction of the local player.
local factionCache = {}
local function FactionOf(name)
  local f = factionCache[name]
  if f == nil then
    local r = Cad.roster[name]
    local race
    if r and r.unit then race = select(2, UnitRace(r.unit)) end
    f = race and Cad.RACE_FACTION[race] or false
    factionCache[name] = f
  end
  return f or playerFaction
end

-- Does this player have this spell? (faction / talent)
local function SpellAvailable(s, name)
  -- a cooldown of a module that the user switched off
  if Cad.moduleSpells[s.id] and Cad.db and Cad.db.modOff and Cad.db.modOff[s.id] then return false end
  -- a spell of one faction: the faction of the caster decides; having used it proves they have it (servers with both)
  if s.faction and FactionOf(name) ~= s.faction and not Cad.seen[name .. ":" .. s.id] then return false end
  local tl = s.talents
  if tl and #tl > 0 then
    -- Talent conditions (spell IDs of talents; the names come from the client, so any language works): the spell is tracked
    -- when the player has points in at least one of them
    local r = Cad.roster[name]
    if r and TalentsKnown(r.unit) and LGT.UnitHasTalent then
      local resolved = false
      for _, tid in ipairs(tl) do
        local tname = TalentName(tid)
        if tname then
          resolved = true
          -- their talents are known: the talent decides (a spell seen before a respec no longer counts)
          if LGT:UnitHasTalent(r.unit, tname) ~= nil then return true end
        end
      end
      if resolved then return false end
    end
    -- a spell that is only tracked for its talent (Lay on Hands, or one the user conditioned): using it proves nothing,
    -- so without their talents it is hidden
    if s.talentOnly or s.userTalents then return false end
    -- talents unknown: having used the spell proves they have it
    return Cad.seen[name .. ":" .. s.id] and true or false
  end
  return true
end
Cad.SpellAvailable = SpellAvailable   -- read by the optional Cadence_Icons module

---------------------------------------------------------------------
-- Role filter: each spell is shown only for the roles that are ticked (profile.roles overrides the defaults)
---------------------------------------------------------------------
local ROLE_LETTER = { dps = "D", tank = "T", heal = "H" }
local ROLE_NAME = { dps = "DPS", tank = "Tank", heal = "Heal" }
Cad.ROLE_NAME = ROLE_NAME   -- also used by the config window
local ROLE_KEYS = { "dps", "tank", "heal" }
local roleCache = {}   -- [name] = role key or false (unknown); cleared on every roster sync

-- Can this class play that role? (greyed out in the config when not)
function Cad.RolePossible(class, key)
  return strfind(Cad.CLASS_ROLES[class] or "DTH", ROLE_LETTER[key], 1, true) ~= nil
end

-- Default for a spell
function Cad:RoleDefault(id, key)
  local sp = Cad.spells[id]
  local letters = Cad.ROLE_DEFAULTS[id] or (sp and (Cad.CLASS_ROLE_DEFAULT[sp.class] or Cad.CLASS_ROLES[sp.class])) or "DTH"
  return strfind(letters, ROLE_LETTER[key], 1, true) ~= nil
end

-- Current value: the user's own setting, or the default
function Cad:RoleValue(id, key)
  local t = self.db.roles[id]
  if t and t[key] ~= nil then return t[key] end
  return self:RoleDefault(id, key)
end

-- Is the spell shown for every role this class can play? Then the player's role doesn't matter.
function Cad:ShownForAllRoles(spellID)
  local sp = self.spells[spellID]
  local class = sp and sp.class
  for _, key in ipairs(ROLE_KEYS) do
    if (not class or Cad.RolePossible(class, key)) and not self:RoleValue(spellID, key) then return false end
  end
  return true
end

-- A zone draws bars when it is enabled, unless a module asks for the bars to be hidden for now
-- (Cad.barsSuppressed: function returning true; it must call Cad:SyncRoster() whenever its answer changes).
function Cad:ZoneDraws(zi)
  local z = self.db.zones[zi]
  if not (z and z.enabled) then return false end
  if self.barsSuppressed and self.barsSuppressed() then return false end
  if self.db.hideAlone and (GetNumRaidMembers() + GetNumPartyMembers()) == 0 and not next(self.testNames) then return false end
  return true
end

-- Puts (or refreshes) the bar of one player's spell in every zone that tracks it and lets that role through
function Cad:ShowBars(key, name, class, spellID, dur, exp, spellIndex)
  for zi = 1, #self.db.zones do
    if self:ZoneDraws(zi) and self:IsTracked(zi, spellID) and self:RoleAllowed(name, spellID) then
      self:SetBar(zi, key, name, class, spellID, dur, exp, spellIndex)
    end
  end
end

-- LibGroupTalents roles: tank / healer / melee / caster (melee and caster count as DPS).
-- Unknown role (talents not read yet): shown if the spell is shown for every role anyway, or if the
-- profile says so (showUnknownRole, off by default).
function Cad:RoleAllowed(name, spellID)
  local r = self.roster[name]
  local key = false
  if r and LGT and TalentsKnown(r.unit) then
    key = roleCache[name]
    if key == nil then
      local role = LGT:GetUnitRole(r.unit)
      if role == "tank" then key = "tank"
      elseif role == "healer" then key = "heal"
      elseif role then key = "dps"
      else key = false end
      roleCache[name] = key
    end
  end
  if not key then return self.db.showUnknownRole or self:ShownForAllRoles(spellID) end
  return self:RoleValue(spellID, key)
end

local function RoleText(id, class, fn)
  local out = {}
  for _, key in ipairs(ROLE_KEYS) do
    if Cad.RolePossible(class, key) and fn(id, key) then out[#out + 1] = ROLE_NAME[key] end
  end
  if #out == 0 then return "none" end
  return table.concat(out, ", ")
end

-- Spells (of one class, nil = all) whose role filter differs from the default: { name, class, from, to }
function Cad:RoleChanges(class)
  local out = {}
  for _, cl in ipairs(Cad.classOrder) do
    if not class or class == cl then
      for _, sp in ipairs(Cad.classSpells[cl] or {}) do
        local differs = false
        for _, key in ipairs(ROLE_KEYS) do
          if Cad.RolePossible(cl, key) and self:RoleValue(sp.id, key) ~= self:RoleDefault(sp.id, key) then
            differs = true
          end
        end
        if differs then
          out[#out + 1] = {
            name = GetSpellInfo(sp.id) or sp.name, class = cl,
            from = RoleText(sp.id, cl, function(id, k) return self:RoleValue(id, k) end),
            to = RoleText(sp.id, cl, function(id, k) return self:RoleDefault(id, k) end),
          }
        end
      end
    end
  end
  return out
end

-- Back to the default role filter (class = one class, nil = every class)
function Cad:ResetRoles(class)
  for _, cl in ipairs(Cad.classOrder) do
    if not class or class == cl then
      for _, sp in ipairs(Cad.classSpells[cl] or {}) do self.db.roles[sp.id] = nil end
    end
  end
  self:SyncRoster()
end

---------------------------------------------------------------------
-- Roster -> one bar per (zone, member, spell)
---------------------------------------------------------------------
-- Switch a module cooldown on / off (profile setting)
function Cad:SetModuleSpell(id, on)
  if not (self.db and self.moduleSpells[id]) then return end
  self.db.modOff[id] = (not on) or nil
  self:SyncRoster()
end
function Cad:ModuleSpellOn(id)
  return not (self.db and self.db.modOff and self.db.modOff[id])
end

-- Switch a spell change of a module on / off (key = "<module>:<spellID>")
function Cad:SetModuleChange(key, on)
  if not self.db then return end
  self.db.chgOff = self.db.chgOff or {}
  self.db.chgOff[key] = (not on) or nil
  self:ApplyOverrides()
  self:SyncRoster()
end
function Cad:ModuleChangeOn(key)
  return not (self.db and self.db.chgOff and self.db.chgOff[key])
end

function Cad:SyncRoster()
  if not self.db then return end
  wipe(roleCache)
  wipe(factionCache)

  local roster = {}
  local function add(unit)
    local name = UnitName(unit)
    local _, class = UnitClass(unit)
    if name and name ~= UNKNOWNOBJECT and class then
      roster[name] = { class = class, unit = unit }
    end
  end

  local nRaid = GetNumRaidMembers()
  if nRaid > 0 then
    for i = 1, nRaid do add("raid" .. i) end
  else
    add("player")
    for i = 1, GetNumPartyMembers() do add("party" .. i) end
  end
  if self.root and self.root.debug then
    for name, r in pairs(roster) do
      if not self.roster[name] then self:Debug("roster", "%s joined (%s)", name, r.class) end
    end
    for name in pairs(self.roster) do
      if not roster[name] and not Cad.testNames[name] then self:Debug("roster", "%s left", name) end
    end
  end
  self.roster = roster

  -- A player first seen OFFLINE (typically when you log in) gets no bars until they connect;
  -- someone who disconnects while you play keeps theirs for offlineDelay seconds (UpdateStates).
  local delay = self.db.offlineDelay or 0
  for name, r in pairs(roster) do
    if not self.unitState[name] then
      local st = {}
      self.unitState[name] = st
      if not UnitIsConnected(r.unit) then
        offlineSince[name] = GetTime() - delay
        st.hidden = true
      end
    end
  end

  -- Forget state of players who left
  for name in pairs(self.unitState) do
    if not roster[name] and not Cad.testNames[name] then
      self.unitState[name] = nil
      offlineSince[name] = nil
    end
  end

  local desired = {}
  for zi = 1, #self.db.zones do
    if self:ZoneDraws(zi) then
      for name, r in pairs(roster) do
        local st = self.unitState[name]
        if not (st and st.hidden) then
          for _, s in ipairs(self.classSpells[r.class] or {}) do
            if self:IsTracked(zi, s.id) and SpellAvailable(s, name) and self:RoleAllowed(name, s.id) then
              local key = name .. ":" .. s.id
              local fk = self:SetBar(zi, key, name, r.class, s.id, self:GetDuration(name, s), self.cdExp[key], s.index, true)
              desired[fk] = true
            end
          end
        end
      end
    end
  end

  -- Remove bars that are no longer wanted (keep test bars)
  for _, fk in ipairs(self:GetBarKeys()) do
    if not desired[fk] and not strfind(fk, "|TEST:", 1, true) then
      self:RemoveBar(fk)
    end
  end

  self:RefreshLayout()
end

-- Zones are created and deleted by the user (1 .. Cad.MAX_ZONES)
function Cad:AddZone()
  local zones = self.db.zones
  if #zones >= MAX then return false, "you can't have more than " .. MAX .. " zones" end
  local n = #zones + 1
  local z = Cad.ZoneDefaults(n)
  z.enabled = true
  z.useDefaults = false      -- only the first zone of a profile starts with the default spells
  zones[n] = z
  self:SyncDisplay(n)
  self:CreateAnchor(n)
  self:ZoneChanged(n)
  return true, n
end

-- Later zones move up one place (their bars are rebuilt). A profile can end up with no zones.
function Cad:DeleteZone(zi)
  local zones = self.db.zones
  if not zones[zi] then return false, "there is no such zone" end
  self:ClearBars()
  table.remove(zones, zi)
  for i = 1, MAX do self:ApplyAnchor(i) end
  self:SyncRoster()
  if self.RefreshConfig then self:RefreshConfig() end
  return true
end

-- Back to the default tracked spells. One zone: the default spell list. All zones: like a new profile
-- (zone 1 with the default list, the others empty).
function Cad:ResetTracked(zi)
  local z = self.db.zones[zi]
  if not z then return end
  wipe(z.tracked)
  z.useDefaults = true
  self:SyncRoster()
end

function Cad:ResetTrackedAll()
  for zi, z in ipairs(self.db.zones) do
    wipe(z.tracked)
    z.useDefaults = (zi == 1)
  end
  self:SyncRoster()
end

-- Back to the default look of one zone (it follows the profile's display again).
-- Its name, position and cooldowns are kept.
function Cad:ResetZoneLook(zi)
  local z = self.db.zones[zi]
  if not z then return end
  local d = Cad.ZoneDefaults(zi)
  z.override = false
  self:SyncDisplay(zi)
  self:RefreshStyle()
  self:RefreshLayout(zi)
  self:SyncRoster()
end

-- A zone was enabled/disabled or its anchor changed
function Cad:ZoneChanged(zi)
  self:ApplyAnchor(zi)
  self:SyncRoster()
end

-- Coalesce bursts of events into one sync
local syncFrame = CreateFrame("Frame")
local syncDelay
syncFrame:Hide()
syncFrame:SetScript("OnUpdate", function(self, elapsed)
  syncDelay = syncDelay - elapsed
  if syncDelay <= 0 then
    self:Hide()
    Cad:SyncRoster()
    if Cad.restorePending then Cad.restorePending = nil; Cad:RestoreBuffs() end
  end
end)

function Cad:ScheduleSync(delay)
  if not syncFrame:IsShown() or delay < syncDelay then syncDelay = delay end
  syncFrame:Show()
end

---------------------------------------------------------------------
-- Unit states: dead (red), out of range (dimmed), offline (hidden after a delay)
---------------------------------------------------------------------
local function UpdateStates()
  local now = GetTime()
  local delay = Cad.db.offlineDelay or 0
  local resync = false

  for name, r in pairs(Cad.roster) do
    local unit = r.unit
    local st = Cad.unitState[name]
    if not st then st = {}; Cad.unitState[name] = st end

    local dead = UnitIsDeadOrGhost(unit) and true or false

    local oor = false
    if UnitInRange and not UnitIsUnit(unit, "player") then
      local inRange, checked = UnitInRange(unit)
      if checked == nil then oor = not inRange else oor = checked and not inRange end
    end

    -- Offline: only hide after being offline for `delay` seconds in a row
    local hidden = false
    if UnitIsConnected(unit) then
      offlineSince[name] = nil
    else
      offlineSince[name] = offlineSince[name] or now
      hidden = (now - offlineSince[name]) >= delay
    end

    if st.dead ~= dead or st.oor ~= oor then
      if (st.dead or false) ~= dead then Cad:Debug("state", "%s %s", name, dead and "died" or "is alive") end
      st.dead, st.oor = dead, oor
      Cad:RefreshPlayerBars(name)
    end
    if (st.hidden or false) ~= hidden then
      Cad:Debug("state", "%s %s", name, hidden and "is offline: bars hidden" or "is back online")
      st.hidden = hidden
      resync = true
    end
  end

  if resync then Cad:SyncRoster() end
end

local stateFrame = CreateFrame("Frame")
local stateAcc = 0
stateFrame:SetScript("OnUpdate", function(_, elapsed)
  stateAcc = stateAcc + elapsed
  if stateAcc < 0.5 then return end
  stateAcc = 0
  if Cad.db then
    UpdateStates()
    Cad:SyncOwnCooldowns()
  end
end)

---------------------------------------------------------------------
-- Cooldown state
---------------------------------------------------------------------
-- Cooldowns in progress live in Cad.cdExp (GetTime clock) and are mirrored in the
-- saved variables with the real clock (time()), so /reload and relogs keep them.
Cad.cdStart = Cad.cdStart or {}   -- [key] = GetTime() when the cooldown was registered
Cad.cdSrc = Cad.cdSrc or {}     -- [key] = "log" | "seen" | "exact": where the running cooldown came from (comms)
-- Misdirection / Tricks of the Trade: after the cast the bar counts the 30 s window (light violet), the cooldown
-- itself only starts when the effect is used or the window ends. [key] = true while the bar shows the window.
Cad.threatWin = Cad.threatWin or {}
Cad.THREAT_WINDOW = 30

-- Optional listeners (modules): functions called as fn(key) when the cooldown or the effect of a "Player:spellID" key
-- starts, changes or is cleared early. The normal end of a cooldown is NOT announced (its end time is already known).
Cad.onChange = Cad.onChange or {}
function Cad:Notify(key)
  local l = self.onChange
  for i = 1, #l do l[i](key) end
end

function Cad:SetCD(key, exp)
  self.cdExp[key] = exp
  self.cdStart[key] = GetTime()
  self.root.cds[key] = time() + (exp - GetTime())
  self:Notify(key)
end

function Cad:ClearCD(key)
  self.cdExp[key] = nil
  self.cdSrc[key] = nil
  self.threatWin[key] = nil
  self.lastTarget[key] = nil
  if self.root then self.root.cds[key] = nil end
  self:Notify(key)
end

local function LoadSavedCooldowns()
  local now, clock = time(), GetTime()
  for key, endTime in pairs(Cad.root.cds) do
    local remaining = endTime - now
    if remaining > 0 then
      Cad.cdExp[key] = clock + remaining
      Cad.seen[key] = true   -- it was on cooldown, so the player has the spell
    else
      Cad.root.cds[key] = nil
    end
  end
end

-- Cooldown state is shared by all zones; each zone that tracks the spell gets its bar updated.
function Cad:StartCooldown(name, spellID, window, expOverride)
  local s, r = self.spells[spellID], self.roster[name]
  if not s or not r or not Cad.ClassOK(s, r) then return end

  local key = name .. ":" .. spellID
  if (s.talents and #s.talents > 0) or s.faction then self.seen[key] = true end   -- using it proves they have it
  if not SpellAvailable(s, name) then return end

  local dur = self:GetDuration(name, s)
  if window then dur = self.THREAT_WINDOW end      -- the window of Misdirection / Tricks, not the cooldown yet
  local exp = GetTime() + dur
  local lt = self.lastTarget[key]
  if lt and lt.at < GetTime() - 2 then self.lastTarget[key] = nil end   -- a new use: the target of the old one no longer applies
  if window and expOverride then exp = expOverride end   -- restored after a /reload: the real end of the window
  self:SetCD(key, exp)
  self.cdSrc[key] = "log"
  self.threatWin[key] = window and true or nil
  self:Notify(key)   -- (SetCD announced it before the window flag was set)
  self:Debug("cd", "%s used %s: %s%s", name, SpellName(spellID), window and "window " or "cooldown ",
    format("%ds", floor(exp - GetTime() + 0.5)))
  self:ShowBars(key, name, r.class, spellID, dur, exp, s.index)
end

function Cad:ResetCooldown(name, spellID)
  local s, r = self.spells[spellID], self.roster[name]
  if not s or not r or not Cad.ClassOK(s, r) then return end
  if not SpellAvailable(s, name) then return end

  local key = name .. ":" .. spellID
  if not self.inBulkReset then self:Debug("cd", "%s: %s is ready (reset)", name, SpellName(spellID)) end
  self:ClearCD(key)
  local dur = self:GetDuration(name, s)
  self:ShowBars(key, name, r.class, spellID, dur, nil, s.index)
end

-- Cooldown reported by other clients (comms module). The owner's own number beats our estimate.
--   how = "exact": the owner told us (MRT, Cadence): remaining seconds, 0 = ready, dur optional.
--   how = "seen":  somebody saw the cast (BLT): no time, we only start it when we were not tracking it,
--                  with our own table.
-- Your own cooldowns are never changed from here (SyncOwnCooldowns reads the game). Returns applied, reason.
function Cad:RemoteCooldown(name, spellID, remaining, dur, how)
  spellID = self.SPELL_ALIAS[spellID] or spellID
  local s, r = self.spells[spellID], self.roster[name]
  if not s or not r or not Cad.ClassOK(s, r) then return false, "not tracked" end
  if name == UnitName("player") then return false, "own" end
  local key = name .. ":" .. spellID
  local now = GetTime()
  if not SpellAvailable(s, name) and not (s.talents and #s.talents > 0) then return false, "not available" end

  if how == "seen" then
    local e = self.cdExp[key]
    if e and e > now then return false, "already tracked" end
    self:StartCooldown(name, spellID, self.THREAT_BUFF[spellID])
    self.cdSrc[key] = "seen"
    return true
  end

  if self.threatWin[key] then return false, "window" end
  remaining = tonumber(remaining)
  if not remaining or remaining < 0 then return false, "bad value" end
  if remaining == 0 then
    local e = self.cdExp[key]
    if not (e and e > now) then return false, "already ready" end
    if now - (self.cdStart[key] or 0) < 2 then return false, "just started" end
    self:ResetCooldown(name, spellID)
    self.cdSrc[key] = "exact"
    return true
  end
  local base = self:GetDuration(name, s)
  dur = tonumber(dur)
  if not dur or dur <= 0 or dur > 3600 then dur = base end
  if remaining > math.max(dur, base) * 1.5 + 5 or remaining > 7200 then return false, "out of range" end
  if remaining > dur then dur = remaining end
  if s.talents and #s.talents > 0 then self.seen[key] = true end
  local exp = now + remaining
  local cur = self.cdExp[key]
  if cur and cur > now and math.abs(cur - exp) < 1.2 and self.cdSrc[key] == "exact" then return false, "same" end
  self:SetCD(key, exp)
  self.cdSrc[key] = "exact"
  self:Debug("comm", "%s: %s %ds left (%s)", name, SpellName(spellID), floor(remaining + 0.5),
    cur and cur > now and format("was %ds", floor(cur - now + 0.5)) or "new")
  self:ShowBars(key, name, r.class, spellID, dur, exp, s.index)
  return true
end

-- Every tracked cooldown back to ready (boss kill / wipe / server reset / command).
-- reason: who asked (Reset.lua); modules can exclude spells (Cad:ResetExcluded).
function Cad:ResetAllCooldowns(reason)
  local keys = {}
  for key in pairs(self.cdExp) do keys[#keys + 1] = key end
  for key in pairs(self.root.cds) do if not self.cdExp[key] then keys[#keys + 1] = key end end
  local done, why, skipped, golden = 0, {}, {}, 0
  self.inBulkReset = true
  for _, key in ipairs(keys) do
    local name, id = key:match("^(.*):(%d+)$")
    id = tonumber(id)
    if not (name and self.ResetExcluded and self:ResetExcluded(name, id, reason)) then
      self:ClearCD(key)
      self.cdStart[key] = nil
      if name then self:ResetCooldown(name, id) end
      done = done + 1
      local info = name and self.buff[key]
      if info and info.exp > GetTime() then golden = golden + 1 end   -- the effect bar stays
    else
      local w = self.skipWhy or "?"
      why[w] = (why[w] or 0) + 1
      if w == "not eligible" then skipped[name] = true end
    end
  end
  self.inBulkReset = false
  if self.root.debug then
    local parts = {}
    for w, n in pairs(why) do parts[#parts + 1] = w .. ": " .. n end
    local names = {}
    for n in pairs(skipped) do names[#names + 1] = n end
    self:Debug("reset", "reset (%s): %d bars reset (%d with the effect bar active, kept), %d kept%s%s", tostring(reason), done, golden, #keys - done,
      #parts > 0 and (" (" .. table.concat(parts, ", ") .. ")") or "",
      #names > 0 and (" - not eligible: " .. table.concat(names, ", ")) or "")
  end
end

-- Your own cooldowns can be read from the game: if one is reset early (Cold Snap,
-- Readiness, a proc...) or its real length differs, the bars follow the real value.
-- Real cooldown of one of your spells: (start, duration), or nil if it can't be read.
local function RealCooldown(spellID)
  local item = Cad.COOLDOWN_ITEM[spellID]
  if item then
    -- cooldown of the item (soulstone): only comparable while you carry one
    if (GetItemCount(item) or 0) > 0 then return GetItemCooldown(item) end
    return nil
  end
  return GetSpellCooldown(spellID)
end

function Cad:SyncOwnCooldowns()
  local me = UnitName("player")
  if not me or not self.roster[me] then return end
  local prefix = me .. ":"
  local now = GetTime()
  local readyEarly = 0   -- cooldowns that are ready although they had a long time left (server reset?)

  for key, exp in pairs(self.cdExp) do
    if key:sub(1, #prefix) == prefix then
      local spellID = tonumber(key:match(":(%d+)$"))
      local s = spellID and self.spells[spellID]
      -- skip right after the cast: the game may not report the cooldown yet
      if s and (now - (self.cdStart[key] or 0)) > 2 then
        local start, duration = RealCooldown(spellID)
        if start then
          if start == 0 then
            if exp - now > 5 then readyEarly = readyEarly + 1 end
            self:ResetCooldown(me, spellID)            -- ready again
          elseif duration and duration > 2 then
            local real = start + duration
            if math.abs(real - exp) > 1.5 then         -- different from what we show
              self:Debug("cd", "own %s corrected to the real cooldown (%ds left, was %ds)", SpellName(spellID),
                floor(real - now + 0.5), floor(exp - now + 0.5))
              self:SetCD(key, real)
              self.cdStart[key] = now - 3
              self:ShowBars(key, me, self.roster[me].class, spellID, duration, real, s.index)
            end
          end
        end
      end
    end
  end
  -- several long cooldowns ready at once: tell Reset.lua (comparison source)
  if readyEarly > 0 then self:Debug("src", "comparison: %d own cooldowns are ready with more than 5 s left", readyEarly) end
  if readyEarly > 0 and self.OnReadyEarly then self:OnReadyEarly(readyEarly) end
end

---------------------------------------------------------------------
-- Active effects (buff bars on top of the cooldown bars)
---------------------------------------------------------------------
-- Real duration of an aura on `dst` (glyphs, talents or server changes make the fixed numbers wrong):
-- returns duration, expirationTime of the aura cast by `src`, or nil when it can't be read.
local function RealAura(self, src, dst, auraID)
  local r = dst and self.roster[dst]
  local unit = r and r.unit
  if not unit or not auraID then return end
  for i = 1, 40 do
    local n, _, _, _, _, dur, exp, caster, _, _, id = UnitBuff(unit, i)
    if not n then break end
    if id == auraID and dur and dur > 0 and dur <= 3600 and exp and (not caster or UnitName(caster) == src) then
      return dur, exp
    end
  end
end

-- Who the last use of a cooldown was cast on, remembered until the cooldown ends (the bar shows it while the cooldown runs).
-- A new use clears an older value (the aura of the same cast arrives within a moment, in either order).
Cad.lastTarget = Cad.lastTarget or {}   -- [caster:spellID] = { dst = name or "Group", at = GetTime() }
function Cad:SetLastTarget(key, dst)
  if dst and dst ~= "" then self.lastTarget[key] = { dst = dst, at = GetTime() } else self.lastTarget[key] = nil end
end

function Cad:BuffStart(src, spellID, dst, auraID)
  local dur = self.BUFF_DUR[spellID]
  local s = self.spells[spellID]
  local r = self.roster[src]
  if not dur or not s or not r or not Cad.ClassOK(s, r) then return end
  if self.CHANNELED[spellID] then return end   -- the channel itself drives the bar (ChannelUpdate)
  if s.buffPlus and TalentsKnown(r.unit) then
    -- a talent makes the effect last longer (only matters when the real aura duration can't be read)
    local tname = TalentName(s.buffPlus.talent)
    local rank = tname and LGT:UnitHasTalent(r.unit, tname) or 0
    dur = dur + RankReduction(s.buffPlus.sec, rank)
  end

  local key = src .. ":" .. spellID
  local now = GetTime()
  local cur = self.buff[key]
  self:Debug("buff", "%s: effect of %s on %s", src, SpellName(spellID), tostring(dst))

  if cur and (now - cur.start) < 1.5 and dst ~= cur.first then
    -- same cast hit several players (Bloodlust, Aura Mastery...)
    cur.dst = "Group"
    self:SetLastTarget(src .. ":" .. spellID, "Group")
  else
    local exp = now + dur
    local rd, re = RealAura(self, src, dst, auraID or spellID)
    if rd then dur, exp = rd, re end
    self.buff[key] = { start = exp - dur, exp = exp, dur = dur, first = dst, src = src, dst = (dst and dst ~= src) and dst or nil }   -- a spell on yourself has no target: the bar shows only your name
    self:SetLastTarget(key, self.buff[key].dst)
    if self.OnOwnBuff and src == UnitName("player") then self.OnOwnBuff(spellID, dur, exp - now, dst) end   -- comms module
  end
  self:RefreshBuff(key)
end

-- Effect of another player reported by their own client (comms module): real duration and time left.
function Cad:RemoteBuff(src, spellID, dst, dur, remaining)
  spellID = self.EFFECT_OF[spellID] or spellID
  local s, r = self.spells[spellID], self.roster[src]
  if not s or not r or not Cad.ClassOK(s, r) or not self.BUFF_DUR[spellID] then return false, "not tracked" end
  if src == UnitName("player") or self.CHANNELED[spellID] then return false, "own" end
  dur, remaining = tonumber(dur), tonumber(remaining)
  if not dur or not remaining or dur <= 0 or dur > 3600 or remaining <= 0 or remaining > dur * 1.1 then return false, "bad value" end
  local key = src .. ":" .. spellID
  local now = GetTime()
  local cur = self.buff[key]
  if dst == "" then dst = nil end
  if cur and cur.exp > now and math.abs(cur.exp - (now + remaining)) < 1.2 then return false, "same" end
  self.buff[key] = { start = now + remaining - dur, exp = now + remaining, dur = dur, first = cur and cur.first or dst, src = src,
    dst = cur and cur.dst or ((dst and dst ~= src) and dst or nil) }
  self:SetLastTarget(key, self.buff[key].dst)
  self:Debug("comm", "%s: effect of %s %ds left (real duration %ds)", src, SpellName(spellID), floor(remaining + 0.5), floor(dur + 0.5))
  self:RefreshBuff(key)
  return true
end

-- Misdirection / Tricks of the Trade: the effect aura (Cad.THREAT_EFFECT) just came up on `dst`.
-- Effect bar from now on, with the real duration of that aura ("Caster >> the one they redirected to").
Cad.threatDest = Cad.threatDest or {}   -- [caster:spellID] = target of the last cast
function Cad:ThreatEffectStart(src, eff, dst, auraID, restore)
  local s, r = self.spells[eff.spell], self.roster[src]
  if not s or not r or not Cad.ClassOK(s, r) then return end
  local now = GetTime()
  local dur, exp = eff.dur, now + eff.dur
  local rd, re = RealAura(self, src, dst, auraID)
  if rd then dur, exp = rd, re end
  local key = src .. ":" .. eff.spell
  self:Debug("buff", "%s: %s is active on %s (%ds)", src, SpellName(eff.spell), tostring(dst), floor(dur))
  local to = self.threatDest[key]
  if not to or to == "" then to = dst end
  self.buff[key] = { start = exp - dur, exp = exp, dur = dur, first = dst, src = src, dst = (to and to ~= src) and to or nil }
  self:SetLastTarget(key, self.buff[key].dst)
  self:RefreshBuff(key)
  -- the effect starts: the cooldown starts too (a restore after /reload keeps the saved cooldown)
  if not restore then self:StartCooldown(src, eff.spell) end
end

-- After a /reload or a zone change: effects that are still active are read again from the units
-- (effect bars; Misdirection / Tricks window in violet). Only what is not already known is restored.
function Cad:RestoreBuffs()
  local now = GetTime()
  local found = {}
  for dst, r in pairs(self.roster) do
    local unit = r.unit
    for i = 1, 40 do
      local n, _, _, _, _, dur, exp, caster, _, _, id = UnitBuff(unit, i)
      if not n then break end
      local src = caster and UnitName(caster)
      local rs = src and self.roster[src]
      if rs and dur and dur > 0 and exp and exp > now then
        local eff = self.THREAT_EFFECT[id]
        if self.THREAT_BUFF[id] then                      -- the 30 s window is still open
          local s = self.spells[id]
          if s and Cad.ClassOK(s, rs) and not self.threatWin[src .. ":" .. id] then
            self:StartCooldown(src, id, true, exp)
          end
        elseif eff then                                   -- the effect is active
          if not self.buff[src .. ":" .. eff.spell] then self:ThreatEffectStart(src, eff, dst, id, true) end
        else
          local bid = self.EFFECT_OF[id] or self.SPELL_ALIAS[id] or id
          local s = self.spells[bid]
          if s and self.BUFF_DUR[bid] and not self.CHANNELED[bid] and Cad.ClassOK(s, rs) then
            local key = src .. ":" .. bid
            local t = found[key]
            if not t then
              found[key] = { src = src, first = dst, n = 1, dur = dur, exp = exp, bid = bid }
            else
              t.n = t.n + 1
            end
          end
        end
      end
    end
  end
  for key, t in pairs(found) do
    if not self.buff[key] then
      local dst = (t.n > 1) and "Group" or ((t.first and t.first ~= t.src) and t.first or nil)
      self.buff[key] = { start = t.exp - t.dur, exp = t.exp, dur = t.dur, first = t.first, src = t.src, dst = dst }
      self:SetLastTarget(key, dst)
      self:RefreshBuff(key)
    end
  end
end

function Cad:BuffEnd(src, spellID, dst)
  local key = src .. ":" .. spellID
  local cur = self.buff[key]
  if cur and cur.first == dst then
    self:Debug("buff", "%s: effect of %s ended", src, SpellName(spellID))
    self.buff[key] = nil
    self:RefreshBuff(key)
  end
end

---------------------------------------------------------------------
-- Channeled spells: the effect bar = the channel (real duration, so haste counts)
---------------------------------------------------------------------
Cad.CHANNEL_BY_NAME = {}   -- [spell name] = tracked spellID (filled when the addon loads)

local function ChannelUnitOK(unit)
  if not unit then return false end
  if unit == "player" then return true end
  return (unit:find("^raid%d") or unit:find("^party%d")) and not unit:find("pet") and true or false
end

-- A channel started or changed (pushback): read its real start / end from the game
function Cad:ChannelUpdate(unit, spellName)
  local sid = self.CHANNEL_BY_NAME[spellName]
  if not sid or not ChannelUnitOK(unit) then return end
  local name = UnitName(unit)
  local s, r = self.spells[sid], name and self.roster[name]
  if not s or not r or not Cad.ClassOK(s, r) then return end

  local _, _, _, _, startMS, endMS = UnitChannelInfo(unit)
  local now = GetTime()
  local dur, exp
  if startMS and endMS then
    dur, exp = (endMS - startMS) / 1000, endMS / 1000
  else
    dur = self.BUFF_DUR[sid] or 0
    exp = now + dur
  end
  if dur <= 0 or exp <= now then return end

  local key = name .. ":" .. sid
  local cur = self.buff[key]
  self.buff[key] = { start = (cur and cur.channel and cur.start) or now, exp = exp, dur = dur, src = name, channel = true }
  self:RefreshBuff(key)
end

-- The channel ended (finished, cancelled or interrupted)
function Cad:ChannelEnd(name, sid)
  local key = name .. ":" .. sid
  local cur = self.buff[key]
  if cur and cur.channel then
    self.buff[key] = nil
    self:RefreshBuff(key)
  end
end

local function OnChannelStop(unit, spellName)
  local sid = Cad.CHANNEL_BY_NAME[spellName]
  if not sid or not ChannelUnitOK(unit) then return end
  local name = UnitName(unit)
  if name then Cad:ChannelEnd(name, sid) end
end

local function OnCombatLog(...)
  local _, sub, _, srcName, srcFlags, _, dstName, _, spellID = ...

  -- Interrupted channel (the interrupter can be an enemy, so this comes before the group filter)
  if sub == "SPELL_INTERRUPT" then
    local sid = Cad.CHANNEL_BY_NAME[select(13, ...) or ""]
    if sid and dstName then Cad:ChannelEnd(dstName, sid) end
    return
  end

  if not srcName or not spellID then return end
  if band(srcFlags or 0, GROUP_MASK) == 0 then return end
  if not Cad.roster[srcName] then return end

  local rawID = spellID   -- the aura / cast ID as the game reports it
  spellID = Cad.SPELL_ALIAS[spellID] or spellID

  if sub == "SPELL_CAST_SUCCESS" then
    if Cad.THREAT_BUFF[spellID] then Cad.threatDest[srcName .. ":" .. spellID] = dstName end
    local resets = Cad.SPELLS_RESET[spellID]
    if resets then
      -- you used Cold Snap / Readiness / Preparation: the cooldowns that end because of it are not a server reset
      if srcName == UnitName("player") then Cad.lastResetSpell = GetTime() end
      for _, id in ipairs(resets) do Cad:ResetCooldown(srcName, id) end
    end
    local share = Cad.SHARE_COOLDOWN[spellID]
    if share then
      for _, id in ipairs(share) do Cad:StartCooldown(srcName, id) end
    end
    if Cad.CAST_BUFF[spellID] then Cad:BuffStart(srcName, spellID, nil) end
    if Cad.spells[spellID] and not Cad.AURA_REMOVED_CDS[spellID] then
      Cad:StartCooldown(srcName, spellID, Cad.THREAT_BUFF[spellID])
    end

  elseif sub == "SPELL_AURA_APPLIED" or sub == "SPELL_AURA_REFRESH" then
    if Cad.SOULSTONES[spellID] then
      Cad:StartCooldown(srcName, 47883)
    elseif Cad.AURA_APPLIED_CDS[spellID] then
      Cad:StartCooldown(srcName, spellID)
    end
    local eff = Cad.THREAT_EFFECT[spellID]
    if eff then Cad:ThreatEffectStart(srcName, eff, dstName, spellID) end
    local bid = Cad.EFFECT_OF[spellID] or spellID   -- effect of a custom spell -> that spell
    if sub == "SPELL_AURA_APPLIED" and Cad.BUFF_DUR[bid] then
      Cad:BuffStart(srcName, bid, dstName, rawID)
    end

  elseif sub == "SPELL_AURA_REMOVED" then
    if Cad.THREAT_BUFF[spellID] then
      -- the window ended (or the effect started): the cooldown starts unless the effect already started it
      local key = srcName .. ":" .. spellID
      if Cad.threatWin[key] or not Cad.cdExp[key] then Cad:StartCooldown(srcName, spellID) end
    elseif Cad.AURA_REMOVED_CDS[spellID] then
      Cad:StartCooldown(srcName, spellID)
    end
    local eff = Cad.THREAT_EFFECT[spellID]
    if eff then Cad:BuffEnd(srcName, eff.spell, dstName) end
    local bid = Cad.EFFECT_OF[spellID] or spellID
    if Cad.BUFF_DUR[bid] then
      Cad:BuffEnd(srcName, bid, dstName)
    end

  elseif sub == "SPELL_RESURRECT" then
    Cad:StartCooldown(srcName, spellID)
  end
end

-- Some spells are only reliably detected by name (spell IDs differ per rank)
local castByName = {}
local function OnUnitSpellCast(unit, spellName)
  local id = castByName[spellName]
  if not id then return end
  local name = UnitName(unit)
  if not name or not Cad.roster[name] then return end
  local st = Cad.cdStart[name .. ":" .. id]   -- a channel (Penance) reports several times: only the first counts
  if st and GetTime() - st < 4 then return end
  Cad:StartCooldown(name, id)
end

---------------------------------------------------------------------
-- Clicks on bars: whisper / say in raid
---------------------------------------------------------------------
local function CurrentModifier()
  local sh, ct, al = IsShiftKeyDown(), IsControlKeyDown(), IsAltKeyDown()
  local n = (sh and 1 or 0) + (ct and 1 or 0) + (al and 1 or 0)
  if n == 0 then return "NONE" end
  if n > 1 then return nil end
  return sh and "SHIFT" or (ct and "CTRL" or "ALT")
end

local function FormatStatus(b)
  if b.exp then
    local rem = b.exp - GetTime()
    if rem > 0 then return "CD " .. Cad.FormatTime(rem) .. (rem >= 60 and "" or "s") end
  end
  return "ready"
end

-- "now!" if the spell is ready, "in 1:23" / "in 45s" while on cooldown
local function FormatWhen(b)
  if b.exp then
    local rem = b.exp - GetTime()
    if rem > 0 then return "in " .. Cad.FormatTime(rem) .. (rem >= 60 and "" or "s") end
  end
  return "now!"
end

local function FillTemplate(tpl, player, spell, status, when)
  tpl = tpl:gsub("{player}", function() return player end)
  tpl = tpl:gsub("{spell}", function() return spell end)
  tpl = tpl:gsub("{status}", function() return status end)
  tpl = tpl:gsub("{when}", function() return when end)
  return tpl
end

-- Spamming the click: the text only changes once per second ("in 4s"), and the server holds back chat that comes too fast
-- (later it dumps the delayed ones in bursts). So the same bar sends at most once per second.
local CLICK_GAP = 0.5
local lastClickSend = {}

-- Lock / unlock the anchor of a zone (Ctrl + Alt + click on one of its bars or on its anchor)
function Cad:ToggleZoneLock(zi)
  local db = self.db
  local z = db and zi and db.zones[zi]
  if not z then return end
  z.locked = not z.locked
  self:ApplyAnchor(zi)
  if self.UI and self.UI.RefreshAll then self.UI.RefreshAll() end
  Print(z.locked and ("zone " .. zi .. " locked.") or ("zone " .. zi .. " unlocked: drag its anchor. Ctrl + Alt + click again to lock it."))
end

function Cad:BarClicked(b, button)
  local db = self.db
  -- Ctrl + Alt + left click: unlock / lock the zone of the bar (the Move button of the zone)
  if button == "LeftButton" and IsControlKeyDown() and IsAltKeyDown() and not IsShiftKeyDown() then
    self:ToggleZoneLock(b.zone)
    return
  end
  if not db or not b.player or not b.spellID then return end
  local mod = CurrentModifier()
  if not mod then return end

  local action
  if db.clickWhisper.button == button and db.clickWhisper.mod == mod then
    action = "whisper"
  elseif db.clickRaid.button == button and db.clickRaid.mod == mod then
    action = "raid"
  else
    return
  end

  local key = action .. ":" .. b.player .. ":" .. b.spellID
  local now = GetTime()
  if lastClickSend[key] and now - lastClickSend[key] < CLICK_GAP then return end
  lastClickSend[key] = now

  -- clickable spell link ([Spell]) like shift+click on a spell; plain name if unavailable
  local spell = (GetSpellLink and GetSpellLink(b.spellID)) or GetSpellInfo(b.spellID) or "?"
  local status = FormatStatus(b)
  local when = FormatWhen(b)
  local isTest = b.cdKey and b.cdKey:find("^TEST:")

  if action == "whisper" then
    local msg = FillTemplate(db.msgWhisper, b.player, spell, status, when)
    if isTest or b.player == UnitName("player") then
      Print("(not sent) " .. b.player .. ": " .. msg)
    else
      SendChatMessage(msg, "WHISPER", nil, b.player)
      -- the comms module also puts the "use it" alert on that player's screen (his own cooldown decides whether it shows)
      if self.OnWhisperClick then self.OnWhisperClick(b.player, b.spellID) end
    end
  else
    local msg = FillTemplate(db.msgRaid, b.player, spell, status, when)
    local channel
    if GetNumRaidMembers() > 0 then channel = "RAID"
    elseif GetNumPartyMembers() > 0 then channel = "PARTY" end
    if isTest or not channel then
      Print("(not sent) " .. msg)
    else
      SendChatMessage(msg, channel)
    end
  end
end

---------------------------------------------------------------------
-- Test mode: animated fake players in every enabled zone (/cad test starts and stops it); each one plays the real mechanics of its spell.
-- How many: a zone with no bars shows 12; with some bars it is filled up to 12; with 12 or more it
-- gets 3 (effect, dead, offline). The first three actors are those demos; the last four are two Rogues and two Priests.
---------------------------------------------------------------------
local TEST_WANT = 12
-- The fake player of each class (the rotating slots take the name of the class they play)
local CLASS_NAME = {
  WARRIOR = "Shieldy", PALADIN = "Tankadin", HUNTER = "Bambi", ROGUE = "Stabby", PRIEST = "Healz",
  DEATHKNIGHT = "Deathy", SHAMAN = "Shammy", MAGE = "Frosty", WARLOCK = "Locky", DRUID = "Treebeard",
}
-- The first three are the demos (effect bar / dead / offline) and keep their player and class, rotating through
-- the spells of that class. The "cd" slots rotate through EVERY spell of every class, so all of them get shown.
local TEST_ACTORS = {
  { name = "Sneaky",    class = "ROGUE",  role = "golden"  },   -- starts with its effect running
  { name = "Holyprist", class = "PRIEST", role = "dead"    },   -- dies and comes back
  { name = "Boomkin",   class = "DRUID",  role = "offline" },   -- goes offline and comes back
  { role = "cd" }, { role = "cd" }, { role = "cd" }, { role = "cd" }, { role = "cd" },
  { name = "Backstab",   class = "ROGUE",  role = "class" },
  { name = "Vanishy",    class = "ROGUE",  role = "class" },
  { name = "Discy",      class = "PRIEST", role = "class" },
  { name = "Shadowy",    class = "PRIEST", role = "class" },
}
local testing = false
local function RefreshButtons()
  if Cad.UI and Cad.UI.RefreshAll then Cad.UI.RefreshAll() end
end
Cad.testNames = {}   -- [player] = true: fake players (their unit state must survive roster syncs)

local function TestKey(i) return "TEST:" .. i end

-- Spells a fake player can use: the real cooldown and, when the spell has one, the real buff duration
local function TestSpells(class)
  local out = {}
  for _, sp in ipairs(Cad.spellList) do
    if (not class or sp.class == class) and CLASS_NAME[sp.class] and not (sp.faction and sp.faction ~= playerFaction) then
      out[#out + 1] = sp
    end
  end
  return out
end

-- spells with a buff first (the longest buff first), then the rest
local function BuffFirst(list)
  local with, without = {}, {}
  for _, sp in ipairs(list) do
    if Cad.BUFF_DUR[sp.id] then with[#with + 1] = sp else without[#without + 1] = sp end
  end
  table.sort(with, function(x, y) return Cad.BUFF_DUR[x.id] > Cad.BUFF_DUR[y.id] end)
  for _, sp in ipairs(without) do with[#with + 1] = sp end
  return with
end

-- The actor now plays the next spell of its list (it shows as ready until it is used)
local function AssignTestSpell(a)
  local pool = a.pool
  if not pool or #pool == 0 then return end
  local sp = pool[a.pos]
  a.pos = ((a.pos - 1 + a.stride) % #pool) + 1
  if not a.fixed then a.name = CLASS_NAME[sp.class] end
  a.class, a.id, a.dur, a.index = sp.class, sp.id, sp.dur, sp.index
end

-- What the demo reproduces of the real behaviour of each spell:
--  * its real cooldown, from the full duration down to ready (a long cooldown is played as a time-lapse, see TestRemaining)
--  * its real buff (effect bar) with the real duration, running in real time
--  * cooldowns that only start when the aura is lost (Cad.AURA_REMOVED_CDS): the bar stays ready while the aura lasts
--  * Misdirection / Tricks of the Trade (Cad.THREAT_BUFF): the cooldown starts again when the threat window ends
local TEST_TAIL = 15          -- longest time (s) the part of a cooldown after its buff takes in the demo
local TEST_AURA_WAIT = 6      -- how long the aura of an "aura lost" cooldown lasts in the demo
local TEST_THREAT_WAIT = 8    -- when the threat window of Misdirection / Tricks ends in the demo
-- Channeled spells whose buff isn't in Cad.BUFF_DUR (the real channel gives the duration)
local TEST_CHANNEL = { [42650] = 4 }   -- Army of the Dead

local function TestBuffDur(id)
  return Cad.BUFF_DUR[id] or TEST_CHANNEL[id] or Cad.THREAT_EFFECT_DUR[id]
end

-- Cooldown left `e` seconds after it started, or nil when it is over. The buff part runs in real time (the bar
-- drains like in the game); what is left of a long cooldown is played in at most TEST_TAIL seconds, so the bar
-- still goes from the real full duration (Lay on Hands 15:00) down to ready without waiting for all of it.
local function TestRemaining(a, e)
  local real = a.dur
  local b = math.min(TestBuffDur(a.id) or 0, real)
  if e <= b then return real - e end
  local tail = math.max(1, math.min(real - b, TEST_TAIL))
  if e >= b + tail then return nil end
  return (real - b) * (1 - (e - b) / tail)
end

-- Uses the spell: a bar with its real cooldown and, if it has a buff, the effect bar with its real duration.
local function UseTestCooldown(a, now)
  a.used, a.cdStart, a.auraEnd, a.threatAt = true, now, nil, nil
  if Cad.AURA_REMOVED_CDS[a.id] then          -- the cooldown starts when the aura is lost
    a.cdStart, a.auraEnd = nil, now + TEST_AURA_WAIT
  elseif Cad.THREAT_BUFF[a.id] then           -- the cooldown starts again when the threat window ends
    a.threatAt = now + TEST_THREAT_WAIT
    Cad.threatWin[a.key] = true               -- violet bar while the window lasts
  end
  a.tUse = now
  a.exp = a.cdStart and (now + a.dur) or nil
  local buff = TestBuffDur(a.id)
  Cad.buff[a.key] = nil
  Cad.lastTarget[a.key] = nil
  if buff and not Cad.THREAT_BUFF[a.id] then   -- Misdirection / Tricks: the effect bar comes when the effect starts (TestStep)
    local m = a.id % 3     -- the three kinds of text: on the group, on a player, on itself
    local target = (m == 0) and "Group" or ((m == 1) and "Tankadin" or nil)
    if target == a.name then target = "Shieldy" end
    Cad.buff[a.key] = { start = now, exp = now + buff, dur = buff, first = target,
                       src = a.name, dst = target }
    Cad:SetLastTarget(a.key, target)
  end
  Cad:RefreshBuff(a.key)
end

-- One step of a used spell: updates the cooldown bar. Returns true when everything (cooldown and buff) is over.
local function TestStep(a, now)
  if a.auraEnd and now >= a.auraEnd then a.cdStart, a.auraEnd = now, nil end
  if a.threatAt and now >= a.threatAt then
    a.cdStart, a.threatAt = now, nil
    Cad.threatWin[a.key] = nil
    local d = Cad.THREAT_EFFECT_DUR[a.id]       -- the effect starts: effect bar with its duration, the cooldown starts again
    if d then
      Cad.buff[a.key] = { start = now, exp = now + d, dur = d, first = "Tankadin", src = a.name, dst = "Tankadin" }
      Cad:SetLastTarget(a.key, "Tankadin")
      Cad:RefreshBuff(a.key)
    end
  end
  if not a.cdStart then a.exp = nil; return false end     -- waiting for the aura to end: it shows as ready
  local rem = TestRemaining(a, now - a.cdStart)
  if rem then
    a.exp = now + rem
    return false
  end
  a.exp = nil
  return now >= a.tUse + (TestBuffDur(a.id) or 0)           -- a buff longer than the cooldown keeps going
end

local function TestOffline(a, now)
  return a.role == "offline" and ((now - a.t0) % 16) >= 8     -- 8 s online, 8 s offline
end

local function TestTick()
  local now = GetTime()
  local db = Cad.db
  if not db then return end

  -- the actors' own life
  for i, a in ipairs(TEST_ACTORS) do
    if a.used and TestStep(a, now) then
      a.used, a.exp, a.cdStart, a.readyAt = false, nil, nil, now
      Cad.buff[a.key] = nil
      Cad.threatWin[a.key] = nil
      Cad:RefreshBuff(a.key)
      AssignTestSpell(a)          -- next spell of its list
    end
    local st0 = Cad.unitState[a.name]
    local isDead = st0 and st0.dead
    if a.id and not a.used and not isDead and now - a.readyAt >= 3 then UseTestCooldown(a, now) end   -- ready for 3 s, then used
    if a.role == "dead" then
      local dead = ((now - a.t0) % 14) >= 6                    -- 6 s alive, 8 s dead
      local st = Cad.unitState[a.name]
      if not st then st = {}; Cad.unitState[a.name] = st end
      if (st.dead or false) ~= dead then
        st.dead = dead
        Cad:RefreshPlayerBars(a.name)
      end
    end
  end

  -- the bars of every enabled zone
  for zi = 1, #db.zones do
    local want = 0
    if db.zones[zi].enabled then
      local real = Cad:CountRealBars(zi)
      if real == 0 then want = TEST_WANT
      elseif real < TEST_WANT then want = TEST_WANT - real
      else want = 3 end
    end
    for i, a in ipairs(TEST_ACTORS) do
      if a.id and i <= want and not TestOffline(a, now) then
        Cad:SetBar(zi, a.key, a.name, a.class, a.id, a.dur, a.exp, a.index, true)
      else
        Cad:RemoveBar(zi .. "|" .. a.key)
      end
    end
    Cad:RefreshLayout(zi)
  end
end

local testFrame = CreateFrame("Frame")
testFrame:Hide()
local testAcc = 0
testFrame:SetScript("OnUpdate", function(_, elapsed)
  testAcc = testAcc + elapsed
  if testAcc < 0.2 then return end
  testAcc = 0
  TestTick()
end)

function Cad:StartTest()
  local now = GetTime()
  local all = TestSpells(nil)
  local rotating, slot = 0, 0
  for _, a in ipairs(TEST_ACTORS) do
    if a.role == "cd" then rotating = rotating + 1 end
  end
  for i, a in ipairs(TEST_ACTORS) do
    a.key = TestKey(i)
    a.fixed = (a.role ~= "cd")
    if a.fixed then
      a.pool, a.pos, a.stride = BuffFirst(TestSpells(a.class)), 1, 1
    else
      slot = slot + 1
      -- the slots start spread along the list and each use moves them `rotating` places on, so they never repeat a spell
      a.pool, a.stride = all, rotating
      a.pos = (#all > 0) and (1 + math.floor((slot - 1) * #all / rotating)) or 1
    end
    a.id = nil
    AssignTestSpell(a)
    a.t0 = now
    a.used, a.exp, a.cdStart, a.auraEnd, a.threatAt = false, nil, nil, nil, nil
    a.readyAt = now - 3 + (i % 4)       -- staggered first uses
    Cad.buff[a.key] = nil
  end
  for _, n in pairs(CLASS_NAME) do
    Cad.testNames[n] = true
    Cad.unitState[n] = nil
  end
  for _, a in ipairs(TEST_ACTORS) do
    if a.fixed then
      Cad.testNames[a.name] = true
      Cad.unitState[a.name] = nil
    end
  end
  -- the demo player with the effect bar starts with its effect already running
  if TEST_ACTORS[1].id then
    UseTestCooldown(TEST_ACTORS[1], now)
    TEST_ACTORS[1].readyAt = now
  end
  testing = true
  testFrame:Show()
  TestTick()
  Print("test mode on (/cad test to stop).")
  RefreshButtons()
end

function Cad:StopTest()
  testing = false
  testFrame:Hide()
  for _, fk in ipairs(self:GetBarKeys()) do
    if strfind(fk, "|TEST:", 1, true) and not strfind(fk, "|TEST:S", 1, true) then self:RemoveBar(fk) end
  end
  for _, n in pairs(CLASS_NAME) do
    Cad.unitState[n] = nil
    Cad.testNames[n] = nil
  end
  for _, a in ipairs(TEST_ACTORS) do
    if a.fixed and a.name then
      Cad.unitState[a.name] = nil
      Cad.testNames[a.name] = nil
    end
    if a.key then Cad.buff[a.key] = nil end
  end
  self:RefreshLayout()
  RefreshButtons()
end

-- Static test: one ready bar of each class, no animation (to adjust the look of a class). It runs next to the animated test.
local staticTesting = false
local staticNames = {}
local function StaticSpell(class)
  for _, sp in ipairs(Cad.spellList) do
    if sp.class == class and not (sp.faction and sp.faction ~= playerFaction) then return sp end
  end
end

local function StaticTick()
  local db = Cad.db
  if not db then return end
  for zi = 1, #db.zones do
    for _, class in ipairs(Cad.classOrder) do
      local sp = StaticSpell(class)
      local name = staticNames[class]
      if sp and name then
        if db.zones[zi].enabled then
          Cad:SetBar(zi, "TEST:S" .. class, name, class, sp.id, sp.dur, nil, sp.index, true)
        else
          Cad:RemoveBar(zi .. "|TEST:S" .. class)
        end
      end
    end
    Cad:RefreshLayout(zi)
  end
end

local staticFrame = CreateFrame("Frame")
staticFrame:Hide()
local staticAcc = 0
staticFrame:SetScript("OnUpdate", function(_, elapsed)
  staticAcc = staticAcc + elapsed
  if staticAcc < 1 then return end
  staticAcc = 0
  StaticTick()      -- only to follow zones that get enabled or disabled; the bars themselves do not change
end)

function Cad:IsTesting() return testing end
function Cad:IsStaticTesting() return staticTesting end

function Cad:StartStaticTest()
  for _, class in ipairs(Cad.classOrder) do
    local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class
    staticNames[class] = name
    Cad.testNames[name] = true
  end
  staticTesting = true
  staticAcc = 0
  staticFrame:Show()
  StaticTick()
  RefreshButtons()
end

function Cad:StopStaticTest()
  staticTesting = false
  staticFrame:Hide()
  for _, fk in ipairs(self:GetBarKeys()) do
    if strfind(fk, "|TEST:S", 1, true) then self:RemoveBar(fk) end
  end
  for class, name in pairs(staticNames) do
    Cad.unitState[name] = nil
    Cad.testNames[name] = nil
    staticNames[class] = nil
  end
  self:RefreshLayout()
  RefreshButtons()
end

function Cad:ToggleTest()
  if testing then
    self:StopTest()
    Print("test mode off.")
  else
    self:StartTest()
  end
end

function Cad:ResetZonePosition(zi)
  local d = Cad.ZoneDefaults(zi)
  local z = self.db.zones[zi]
  z.point, z.relPoint, z.x, z.y = d.point, d.relPoint, d.x, d.y
  self:ApplyAnchor(zi)
  self:RefreshLayout(zi)
end

---------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------
local function HandleSlash(msg)
  local raw = strtrim(msg or "")
  local verb, rest = raw:match("^(%S+)%s*(.-)$")
  verb = verb and strlower(verb) or ""

  if raw == "" then
    Cad:ToggleConfig()
  elseif verb == "add" then
    Cad:SlashAdd(rest)
  elseif verb == "test" then
    Cad:ToggleTest()
  elseif verb == "reset" then
    Cad:ResetConfigWindow()
  elseif verb == "cdreset" then
    Cad:ResetAllCooldowns("command")
    Print("all cooldown bars reset.")
  else
    Print("commands:")
    Print("/cad                - open / close the configuration window")
    Print("/cad add <spell link or ID> <cooldown seconds> <class> [buff seconds] [effect=ID]  - add your own cooldown")
    Print("/cad test           - start / stop animated test bars")
    Print("/cad cdreset        - reset every cooldown bar now")
    Print("/cad reset          - put the configuration window back in the center of the screen")
  end
end

SLASH_CADENCE1 = "/cad"
SLASH_CADENCE2 = "/cadence"
SlashCmdList["CADENCE"] = HandleSlash

---------------------------------------------------------------------
-- Events
---------------------------------------------------------------------
-- LibGroupTalents callback: talents of someone just became known / changed
function Cad:LibGroupTalents_Update()
  Cad:ScheduleSync(0.5)
end

-- Functions other files add to run once the saved data is loaded (their own files run before that)
Cad.onLoad = Cad.onLoad or {}

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, ...)
  if event == "ADDON_LOADED" then
    if ... ~= ADDON then return end
    InitDB()
    playerFaction = UnitFactionGroup("player")
    LoadSavedCooldowns()
    for _, fn in ipairs(Cad.onLoad) do fn() end

    for _, id in ipairs(Cad.CAST_BY_NAME) do
      local n = GetSpellInfo(id)
      if n then castByName[n] = id end
    end

    for id in pairs(Cad.CHANNELED) do
      local n = GetSpellInfo(id)
      if n then Cad.CHANNEL_BY_NAME[n] = id end
    end

    LGT = LibStub and LibStub:GetLibrary("LibGroupTalents-1.0", true)
    if LGT then
      LGT.RegisterCallback(Cad, "LibGroupTalents_Update")
    else
      Print("LibGroupTalents not found: talent-based cooldowns only show after being used.")
    end

    Cad:CreateAnchors()
    self:UnregisterEvent("ADDON_LOADED")
    self:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
    self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
    self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_UPDATE")
    self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
    self:RegisterEvent("RAID_ROSTER_UPDATE")
    self:RegisterEvent("PARTY_MEMBERS_CHANGED")
  elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
    OnCombatLog(...)
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    OnUnitSpellCast(...)
  elseif event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
    if event == "UNIT_SPELLCAST_CHANNEL_START" then OnUnitSpellCast(...) end   -- channels not reported as "succeeded" (by name)
    Cad:ChannelUpdate(...)
  elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
    OnChannelStop(...)
  else
    -- PLAYER_ENTERING_WORLD / RAID_ROSTER_UPDATE / PARTY_MEMBERS_CHANGED
    if event == "PLAYER_ENTERING_WORLD" then Cad.restorePending = true end
    Cad:ScheduleSync(0.3)
  end
end)
