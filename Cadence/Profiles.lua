-- Profiles.lua
-- Saved variables layout:
--   CadenceDB.profiles[name] = profile (options, zones, click actions, custom cooldowns, and the settings of the
--                              modules: .comms = Communication, .icons = Cadence_Icons)
--   CadenceDB.chars["Name-Realm"] = name of the profile that character uses
--   CadenceDB.cds = running cooldowns (shared by all profiles)
--   CadenceDB.ui / .debug / .lang / .setupDone = settings of the account (window, debug, language, first-run window)
-- Profiles can be exported / imported as a text string ("CAD2:" + base64).
local _, Cad = ...

local floor, format = math.floor, string.format
local MAX = Cad.MAX_ZONES
local charKey

local function CopyDefault(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = CopyDefault(x) end
  return t
end

---------------------------------------------------------------------
-- Validation: fills missing values and fixes anything out of range (also used on imports)
---------------------------------------------------------------------
local BUTTON_SET = { LeftButton = true, RightButton = true, MiddleButton = true, Button4 = true, Button5 = true }
local MOD_SET = { NONE = true, SHIFT = true, CTRL = true, ALT = true }
local GROWTH_SET = { DOWN_RIGHT = true, DOWN_LEFT = true, UP_RIGHT = true, UP_LEFT = true }
local SIDE_SET = { LEFT = true, RIGHT = true }
local POINT_SET = { TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true,
                    BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true }

-- The zone numbers of a { [number] = table } list, valid and in order
local function SortedZoneKeys(zones)
  local keys = {}
  for k, v in pairs(zones) do
    if type(k) == "number" and k >= 1 and k == floor(k) and type(v) == "table" then keys[#keys + 1] = k end
  end
  table.sort(keys)
  return keys
end

local function Clamp(t, k, lo, hi, default)
  local v = t[k]
  if type(v) ~= "number" or v ~= v then v = default end
  if v < lo then v = lo elseif v > hi then v = hi end
  t[k] = v
end

local function ValidClass(c)
  for _, class in ipairs(Cad.classOrder) do
    if class == c then return true end
  end
  return false
end

-- The display values (profile and zones have the same ones); defaults come from Cad.globalDefaults
local function CleanDisplay(t)
  local d = Cad.globalDefaults
  Clamp(t, "width", 60, 500, d.width)
  Clamp(t, "height", 10, 50, d.height)
  Clamp(t, "spacing", 0, 20, d.spacing)
  Clamp(t, "borderSize", 0.25, 2, d.borderSize)
  Clamp(t, "buffBorderSize", 0.25, 2, d.buffBorderSize)
  Clamp(t, "fontSize", 6, 24, d.fontSize)
  t.fontSize = floor(t.fontSize)
  if t.fontOutline ~= "NONE" and t.fontOutline ~= "OUTLINE" and t.fontOutline ~= "THICKOUTLINE" then
    t.fontOutline = d.fontOutline
  end
  t.texture = strsub(t.texture, 1, 80)
  Clamp(t, "texIntensity", 0, 200, d.texIntensity)
  t.texIntensity = floor(t.texIntensity)
  for _, cl in ipairs(Cad.classOrder) do
    local k = "texInt_" .. cl
    if type(t[k]) == "number" and t[k] == t[k] then
      t[k] = floor(math.max(0, math.min(200, t[k])))
    elseif t[k] ~= false then
      t[k] = d[k]       -- missing: the default (false = the general intensity)
    end
  end
  t.shade = nil
  t.font = strsub(t.font, 1, 80)
  for _, k in ipairs({ "alphaCD", "alphaReady", "alphaBuff" }) do
    Clamp(t, k, 10, 100, 100)
    t[k] = floor(t[k])
  end
  if not SIDE_SET[t.iconSide] then t.iconSide = d.iconSide end
  if not GROWTH_SET[t.growth] then t.growth = d.growth end
  Clamp(t, "maxRows", 0, 40, d.maxRows)
  t.maxRows = floor(t.maxRows)
  for _, k in ipairs({ "border", "buffBorder", "txtName", "txtTarget", "txtConnector" }) do
    if type(t[k]) ~= "boolean" then t[k] = d[k] end
  end
  if type(t.txtSep) ~= "string" then t.txtSep = d.txtSep end
  t.txtSep = strsub(t.txtSep, 1, 12)
  for _, k in ipairs({ "txtNameMax", "txtTargetMax" }) do
    Clamp(t, k, 0, 30, 0)
    t[k] = floor(t[k])
  end
end

-- talent conditions: a short list of spell IDs, without repeats
local function CleanTalents(t)
  local out, seen = {}, {}
  for _, id in ipairs(t) do
    if type(id) == "number" and id >= 1 and id == floor(id) and not seen[id] and #out < 6 then
      seen[id] = true
      out[#out + 1] = id
    end
  end
  return out
end

local function CompleteProfile(p)
  -- plain options (same type as the defaults)
  for k, v in pairs(Cad.globalDefaults) do
    if type(p[k]) ~= type(v) then
      p[k] = CopyDefault(v)
    elseif type(v) == "table" then
      for k2, v2 in pairs(v) do
        if type(p[k][k2]) ~= type(v2) then p[k][k2] = CopyDefault(v2) end
      end
    end
  end
  Clamp(p, "offlineDelay", 0, 60, 0)
  -- settings of the modules that live in the profile (each module validates its own contents)
  if type(p.comms) ~= "table" then p.comms = {} end
  if type(p.icons) ~= "table" then p.icons = {} end
  for k, v in pairs(p.resetMods) do
    if type(k) ~= "string" or type(v) ~= "boolean" then p.resetMods[k] = nil end
  end
  for k, v in pairs(p.resetExcl) do
    if type(k) ~= "string" or type(v) ~= "table" then
      p.resetExcl[k] = nil                      -- (only tables of IDs are valid)
    else
      for id, flag in pairs(v) do
        if flag ~= true or not (type(id) == "number" or (type(id) == "string" and #id <= 80)) then v[id] = nil end
      end
    end
  end
  CleanDisplay(p)
  for id, v in pairs(p.hideBuff) do
    if type(id) ~= "number" or v ~= true then p.hideBuff[id] = nil end
  end
  -- edits of built-in spells: only known spells with sane numbers
  for id, o in pairs(p.overrides) do
    local ok = type(id) == "number" and Cad.isBase[id] and type(o) == "table"
    if ok then
      local clean = {}
      if type(o.dur) == "number" and o.dur >= 1 and o.dur <= 86400 then clean.dur = o.dur end
      if type(o.buff) == "number" and o.buff >= 1 and o.buff <= 3600 then clean.buff = o.buff end
      if type(o.talents) == "table" then clean.talents = CleanTalents(o.talents) end
      if clean.dur or clean.buff or clean.talents then p.overrides[id] = clean else ok = false end
    end
    if not ok then p.overrides[id] = nil end
  end
  -- role filter: only well formed entries (booleans for dps / tank / heal)
  for id, t in pairs(p.roles) do
    local ok = type(id) == "number" and id == floor(id) and id > 0 and type(t) == "table"
    if ok then
      local clean, any = {}, false
      for _, k in ipairs({ "dps", "tank", "heal" }) do
        if type(t[k]) == "boolean" then clean[k] = t[k]; any = true end
      end
      if any then p.roles[id] = clean else ok = false end
    end
    if not ok then p.roles[id] = nil end
  end
  for _, key in ipairs({ "clickWhisper", "clickRaid" }) do
    local b = p[key]
    local d = Cad.globalDefaults[key]
    if not BUTTON_SET[b.button] then b.button = d.button end
    if not MOD_SET[b.mod] then b.mod = d.mod end
  end
  p.msgWhisper = strsub(p.msgWhisper, 1, 200)
  p.msgRaid = strsub(p.msgRaid, 1, 200)

  -- zones
  -- any number of zones (0 .. MAX): keep the valid ones as a compact list; a new profile gets one
  local list = {}
  if type(p.zones) ~= "table" then
    list[1] = {}
  else
    local keys = SortedZoneKeys(p.zones)
    for _, k in ipairs(keys) do
      if #list < MAX then list[#list + 1] = p.zones[k] end
    end
  end
  p.zones = list
  for i = 1, #p.zones do
    local z = p.zones[i]
    for k, v in pairs(Cad.ZoneDefaults(i)) do
      if type(z[k]) ~= type(v) then z[k] = CopyDefault(v) end
    end
    CleanDisplay(z)
    Clamp(z, "x", -4000, 4000, 0)
    Clamp(z, "y", -4000, 4000, 0)
    if not POINT_SET[z.point] then z.point = "CENTER" end
    if not POINT_SET[z.relPoint] then z.relPoint = "CENTER" end
    z.name = strsub(z.name, 1, 24)
    for k, v in pairs(z.tracked) do
      if type(k) ~= "number" or type(v) ~= "boolean" then z.tracked[k] = nil end
    end
    -- zones that don't override show the profile's display
    if not z.override then
      for _, k in ipairs(Cad.DISPLAY_KEYS) do z[k] = p[k] end
    end
  end

  -- module cooldowns switched off by the user: [spellID] = true
  if type(p.modOff) ~= "table" then p.modOff = {} end
  for id, v in pairs(p.modOff) do if type(id) ~= "number" or v ~= true then p.modOff[id] = nil end end

  -- module spell changes switched off by the user: ["<module>:<spellID>"] = true
  if type(p.chgOff) ~= "table" then p.chgOff = {} end
  for k, v in pairs(p.chgOff) do if type(k) ~= "string" or v ~= true then p.chgOff[k] = nil end end

  -- custom cooldowns
  if type(p.customs) ~= "table" then p.customs = {} end
  for id, c in pairs(p.customs) do
    local ok = type(id) == "number" and id == floor(id) and id > 0 and not Cad.isBase[id]
      and type(c) == "table" and type(c.dur) == "number" and c.dur > 0 and c.dur <= 86400
      and ValidClass(c.class)
    if ok then
      if type(c.name) ~= "string" then c.name = "Spell " .. id end
      c.name = strsub(c.name, 1, 40)
      if type(c.buff) ~= "number" or c.buff <= 0 or c.buff > 3600 then c.buff = nil end
      if type(c.talents) == "table" then
        c.talents = CleanTalents(c.talents)
        if #c.talents == 0 then c.talents = nil end
      else
        c.talents = nil
      end
      -- the effect (aura) needs a buff duration; it can't be a tracked spell
      if type(c.effect) ~= "number" or c.effect ~= floor(c.effect) or c.effect <= 0 or not c.buff
         or c.effect == id or Cad.isBase[c.effect] or Cad.SPELL_ALIAS[c.effect] then
        c.effect = nil
      end
    else
      p.customs[id] = nil
    end
  end
end

---------------------------------------------------------------------
-- Serialization (numbers, strings, booleans and tables only) + base64
---------------------------------------------------------------------
local function Ser(v, out)
  local t = type(v)
  if t == "number" then
    out[#out + 1] = "n" .. format("%.14g", v) .. ";"
  elseif t == "string" then
    out[#out + 1] = "s" .. #v .. ":" .. v
  elseif t == "boolean" then
    out[#out + 1] = v and "T" or "F"
  elseif t == "table" then
    out[#out + 1] = "{"
    for k, x in pairs(v) do
      local tk, tx = type(k), type(x)
      if (tk == "number" or tk == "string") and (tx == "number" or tx == "string" or tx == "boolean" or tx == "table") then
        Ser(k, out)
        Ser(x, out)
      end
    end
    out[#out + 1] = "}"
  end
end

local count
local function Des(s, pos, depth)
  if depth > 8 then error("too deep") end
  local c = s:sub(pos, pos)
  if c == "n" then
    local e = s:find(";", pos, true)
    if not e then error("bad number") end
    local n = tonumber(s:sub(pos + 1, e - 1))
    if not n or n ~= n or n == math.huge or n == -math.huge then error("bad number") end
    return n, e + 1
  elseif c == "s" then
    local colon = s:find(":", pos, true)
    if not colon then error("bad string") end
    local len = tonumber(s:sub(pos + 1, colon - 1))
    if not len or len < 0 or len > 2000 or len ~= floor(len) then error("bad string") end
    local str = s:sub(colon + 1, colon + len)
    if #str ~= len then error("bad string") end
    return str, colon + len + 1
  elseif c == "T" then
    return true, pos + 1
  elseif c == "F" then
    return false, pos + 1
  elseif c == "{" then
    local t = {}
    pos = pos + 1
    while s:sub(pos, pos) ~= "}" do
      if pos > #s then error("unfinished") end
      count = count + 1
      if count > 20000 then error("too big") end
      local k, v
      k, pos = Des(s, pos, depth + 1)
      if type(k) ~= "number" and type(k) ~= "string" then error("bad key") end
      v, pos = Des(s, pos, depth + 1)
      t[k] = v
    end
    return t, pos + 1
  end
  error("bad data")
end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64DEC = {}
for i = 1, #B64 do B64DEC[B64:sub(i, i)] = i - 1 end

local function Encode(s)
  local out = {}
  for i = 1, #s, 3 do
    local a, b, c = s:byte(i, i + 2)
    local n = a * 65536 + (b or 0) * 256 + (c or 0)
    local c1, c2, c3, c4 = floor(n / 262144) % 64, floor(n / 4096) % 64, floor(n / 64) % 64, n % 64
    out[#out + 1] = B64:sub(c1 + 1, c1 + 1) .. B64:sub(c2 + 1, c2 + 1)
      .. (b and B64:sub(c3 + 1, c3 + 1) or "=") .. (c and B64:sub(c4 + 1, c4 + 1) or "=")
  end
  return table.concat(out)
end

local function Decode(s)
  s = s:gsub("%s", "")
  if #s == 0 or #s % 4 ~= 0 then return nil end
  local out = {}
  for i = 1, #s, 4 do
    local c1, c2, c3, c4 = s:sub(i, i), s:sub(i + 1, i + 1), s:sub(i + 2, i + 2), s:sub(i + 3, i + 3)
    local n1, n2 = B64DEC[c1], B64DEC[c2]
    local n3 = (c3 == "=") and 0 or B64DEC[c3]
    local n4 = (c4 == "=") and 0 or B64DEC[c4]
    if not (n1 and n2 and n3 and n4) then return nil end
    local n = n1 * 262144 + n2 * 4096 + n3 * 64 + n4
    out[#out + 1] = string.char(floor(n / 65536))
    if c3 ~= "=" then out[#out + 1] = string.char(floor(n / 256) % 256) end
    if c4 ~= "=" then out[#out + 1] = string.char(n % 256) end
  end
  return table.concat(out)
end


---------------------------------------------------------------------
-- Profile management
---------------------------------------------------------------------
function Cad:InitProfiles()
  CadenceDB = CadenceDB or {}
  local root = CadenceDB
  if type(root.profiles) ~= "table" then root.profiles = {} end
  -- first-run window (Setup.lua): only for a new installation, not for an existing one
  if root.setupDone == nil then root.setupDone = next(root.profiles) ~= nil end
  if type(root.chars) ~= "table" then root.chars = {} end
  if type(root.cds) ~= "table" then root.cds = {} end
  Cad.root = root
  charKey = (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
  local name = root.chars[charKey]
  if not name or type(root.profiles[name]) ~= "table" then name = "Default" end
  if type(root.profiles[name]) ~= "table" then root.profiles[name] = {} end
  self:ActivateProfile(name, true)
end

Cad.onProfile = Cad.onProfile or {}   -- functions run every time a profile becomes the active one

function Cad:ActivateProfile(name, init)
  local root = self.root
  local p = root.profiles[name]
  if type(p) ~= "table" then return false end
  CompleteProfile(p)
  root.chars[charKey] = name
  self.db = p
  self.profileName = name
  self:RebuildCustoms(p.customs)

  if not init then
    self:CreateAnchors()
    for zi = 1, MAX do self:ApplyAnchor(zi) end
    self:ClearBars()
    self:SyncRoster()
    if self.RefreshConfig then self:RefreshConfig() end
  end
  if self.UpdateModules then self:UpdateModules() end   -- modules only work while their check box is ticked
  for _, fn in ipairs(self.onProfile) do fn() end       -- modules re-read their settings (they live in the profile)
  return true
end

function Cad:GetProfileNames()
  local names = {}
  for name in pairs(self.root.profiles) do names[#names + 1] = name end
  table.sort(names, function(a, b) return strlower(a) < strlower(b) end)
  return names
end

-- Returns the cleaned name, or nil + reason
local function ValidName(name)
  name = strtrim(name or "")
  if name == "" then return nil, "write a profile name first" end
  if #name > 24 then return nil, "the name is too long (24 letters max)" end
  if name:find("|", 1, true) or name:find("[%c]") then return nil, "the name has invalid characters" end
  return name
end

function Cad:SwitchProfile(name)
  local real
  for n in pairs(self.root.profiles) do
    if n == name or strlower(n) == strlower(name or "") then real = n break end
  end
  if not real then return false, Cad.F("there is no profile called \"{1}\"", tostring(name)) end
  self:ActivateProfile(real)
  return true, real
end

-- copyActive = true: the new profile starts as a copy of the active one; false: default settings
function Cad:CreateProfile(name, copyActive)
  local clean, err = ValidName(name)
  if not clean then return false, err end
  if self.root.profiles[clean] then return false, Cad.F("a profile called \"{1}\" already exists", clean) end
  self.root.profiles[clean] = copyActive and CopyDefault(self.db) or {}
  self:ActivateProfile(clean)
  return true, clean
end

function Cad:DeleteProfile(name)
  local profiles = self.root.profiles
  if not profiles[name] then return false, "there is no such profile" end
  local others = {}
  for n in pairs(profiles) do if n ~= name then others[#others + 1] = n end end
  if #others == 0 then return false, "you can't delete the only profile" end

  profiles[name] = nil
  for char, n in pairs(self.root.chars) do
    if n == name then self.root.chars[char] = nil end
  end
  if self.profileName == name then
    local target = profiles["Default"] and "Default" or nil
    if not target then table.sort(others); target = others[1] end
    self:ActivateProfile(target)
  elseif self.RefreshConfig then
    self:RefreshConfig()
  end
  return true
end

-- Renames a profile (the settings and the characters that use it follow the new name)
function Cad:RenameProfile(old, new)
  local profiles = self.root.profiles
  if not profiles[old] then return false, "there is no such profile" end
  local clean, err = ValidName(new)
  if not clean then return false, err end
  if clean == old then return false, "that is already its name" end
  if profiles[clean] then return false, Cad.F("a profile called \"{1}\" already exists", clean) end

  profiles[clean] = profiles[old]
  profiles[old] = nil
  for char, n in pairs(self.root.chars) do
    if n == old then self.root.chars[char] = clean end
  end
  if self.profileName == old then self.profileName = clean end
  if self.RefreshConfig then self:RefreshConfig() end
  return true, clean
end

function Cad:ResetProfile()
  local p = self.db
  for k in pairs(p) do p[k] = nil end
  self:ActivateProfile(self.profileName)
end

---------------------------------------------------------------------
-- Export / import by parts.
-- A "pack" is what travels in the text (prefix CAD2:); every part is optional (they follow the config tree):
--   tracking = { hideBuff }   modoff = { modOff }   roles = { roles, showUnknownRole }   players = { offlineDelay, dimRange, hideAlone }
--   reset = { resetEnabled, resetDBM, resetCompare, resetMods, resetExcl }
--   mods = { [moduleId] = { _label, _labels = { [part] = label }, [part] = data } }   (parts of the modules: Comms, Icons ...)
--   clicks = { clickWhisper, clickRaid, msgWhisper, msgRaid }
--   look = { the display keys of the profile + effectBar + showTarget }       customs = { [spellID] = custom cooldown }
--   zones = { { name, on, aspect = {override, growth, maxRows, display keys}, pos = {point, relPoint, x, y}, tracked = { [spellID] = true } }, ... }
-- Zones travel by name (their number does not matter) and are added as NEW zones when imported.
-- Selection keys: "tracking" "modoff" "roles" "players" "reset" "clicks" "look" "customs:<id>" "edits:<id>" "mod:<id>:<part>"
--   "zone:<i>:on" "zone:<i>:look" "zone:<i>:pos" "zone:<i>:cds"
-- (<i> = place in the pack / in the profile).
---------------------------------------------------------------------
local XPREFIX = "CAD2:"
local TRACK_KEYS = { "hideBuff" }
local MODOFF_KEYS = { "modOff", "chgOff" }
local PLAYER_KEYS = { "offlineDelay", "dimRange", "hideAlone" }
local ROLE_KEYS = { "roles", "showUnknownRole" }
local RESET_KEYS = { "resetEnabled", "resetDBM", "resetCompare", "resetMods", "resetExcl" }
local CLICK_KEYS = { "clickWhisper", "clickRaid", "msgWhisper", "msgRaid" }
local ASPECT_KEYS = { "override" }
local POS_KEYS = { "point", "relPoint", "x", "y" }

-- the display keys + the global effect bar switch (the "Look" part)
local lookKeys
local function LookKeys()
  if not lookKeys then
    lookKeys = {}
    for _, k in ipairs(Cad.DISPLAY_KEYS) do lookKeys[#lookKeys + 1] = k end
    lookKeys[#lookKeys + 1] = "effectBar"
    lookKeys[#lookKeys + 1] = "showTarget"
  end
  return lookKeys
end

local function CopyKeys(from, keys, to)
  for _, k in ipairs(keys) do
    if from[k] ~= nil then to[k] = CopyDefault(from[k]) end
  end
  return to
end

-- spells that zone z (index zi of the active profile) tracks
local function TrackedList(self, zi)
  local t = {}
  for _, sp in ipairs(self.spellList) do
    if self:IsTracked(zi, sp.id) then t[sp.id] = true end
  end
  return t
end

---------------------------------------------------------------------
-- Parts of the modules in the export / import (Comms, Icons ...). A module registers once:
--   Cad:RegisterExportModule({ id = "icons", label = "Icons", order = 20, parts = {
--     { key = "display", label = "Display and layout", defOff = false,   -- defOff: starts unticked (positions)
--       get = function(p) return table or nil end,          -- reads the part from the profile table p
--       clean = function(data) return cleaned table or nil end,   -- validates data that comes from a text
--       apply = function(p, data) end } } })                -- writes the cleaned data into the profile table p
---------------------------------------------------------------------
Cad.exportMods = Cad.exportMods or {}
function Cad:RegisterExportModule(def)
  if type(def) ~= "table" or type(def.id) ~= "string" or type(def.parts) ~= "table" then return end
  def.order = def.order or 50
  def.byKey = {}
  for _, part in ipairs(def.parts) do def.byKey[part.key] = part end
  Cad.exportMods[def.id] = def
end

-- the registered modules, in the order of the tree
function Cad:ExportModuleList()
  local list = {}
  for _, def in pairs(Cad.exportMods) do list[#list + 1] = def end
  table.sort(list, function(a, b) if a.order ~= b.order then return a.order < b.order end return a.id < b.id end)
  return list
end

-- ready-made part for flat options kept in p[profKey] (numbers, strings, booleans); `accept(k)` picks the keys,
-- `valid(k, v)` (optional) rejects a value that is out of range. A key the profile does not hold exports its default.
function Cad.FlatExportPart(profKey, defaults, accept, key, label, defOff, valid)
  local function Take(src, useDefault)
    local t = {}
    for k, dv in pairs(defaults) do
      if type(k) == "string" and accept(k) and type(dv) ~= "table" then
        local v = src and src[k]
        if type(v) == type(dv) and (type(v) ~= "number" or (v == v and v > -1e6 and v < 1e6))
          and (type(v) ~= "string" or #v <= 120) and (not valid or valid(k, v)) then
          t[k] = v
        elseif useDefault then
          t[k] = dv
        end
      end
    end
    return t
  end
  return { key = key, label = label, defOff = defOff,
    get = function(p) return Take(type(p[profKey]) == "table" and p[profKey] or nil, true) end,
    clean = function(d) return Take(d, false) end,
    apply = function(p, d)
      if type(p[profKey]) ~= "table" then p[profKey] = {} end
      for k, v in pairs(d) do p[profKey][k] = v end
    end }
end

function Cad:BuildExport(sel)
  local p, pack, any = self.db, { zones = {}, customs = {}, edits = {} }, false
  if sel.tracking then pack.tracking = CopyKeys(p, TRACK_KEYS, {}); any = true end
  if sel.modoff then pack.modoff = CopyKeys(p, MODOFF_KEYS, {}); any = true end
  if sel.players then pack.players = CopyKeys(p, PLAYER_KEYS, {}); any = true end
  if sel.roles then pack.roles = CopyKeys(p, ROLE_KEYS, {}); any = true end
  if sel.reset then pack.reset = CopyKeys(p, RESET_KEYS, {}); any = true end
  if sel.clicks then pack.clicks = CopyKeys(p, CLICK_KEYS, {}); any = true end
  if sel.look then pack.look = CopyKeys(p, LookKeys(), {}); any = true end
  for _, def in ipairs(self:ExportModuleList()) do
    for _, part in ipairs(def.parts) do
      if sel["mod:" .. def.id .. ":" .. part.key] then
        local ok, data = pcall(part.get, p)
        if ok and type(data) == "table" then
          pack.mods = pack.mods or {}
          local m = pack.mods[def.id]
          if not m then m = { _label = def.label, _labels = {} }; pack.mods[def.id] = m end
          m[part.key] = data
          m._labels[part.key] = part.label
          any = true
        end
      end
    end
  end
  for id, c in pairs(p.customs) do
    if sel["customs:" .. id] then pack.customs[id] = CopyDefault(c); any = true end
  end
  for id, o in pairs(p.overrides) do
    if sel["edits:" .. id] then pack.edits[id] = CopyDefault(o); any = true end
  end
  for i, z in ipairs(p.zones) do
    local wantLook, wantCds, wantPos = sel["zone:" .. i .. ":look"], sel["zone:" .. i .. ":cds"], sel["zone:" .. i .. ":pos"]
    local wantOn = sel["zone:" .. i .. ":on"]
    if wantLook or wantCds or wantPos or wantOn then
      local e = { name = z.name }
      if wantOn then e.on = z.enabled and true or false end
      if wantPos then e.pos = CopyKeys(z, POS_KEYS, {}) end
      if wantLook then
        e.aspect = CopyKeys(z, Cad.DISPLAY_KEYS, CopyKeys(z, ASPECT_KEYS, {}))
      end
      if wantCds then e.tracked = TrackedList(self, i) end
      pack.zones[#pack.zones + 1] = e
      any = true
    end
  end
  if not any then return nil, "tick at least one thing to export" end
  local out = {}
  Ser(pack, out)
  return XPREFIX .. Encode(table.concat(out))
end

-- Turns a decoded table into a clean pack (validated with CompleteProfile). Returns pack or nil, error.
local function CleanPack(raw, kind)
  -- a temporary profile holding the parts, so the same validation as for a profile applies
  local tmp = {}
  local zonesIn = {}
  local hasTrack, hasModOff, hasPlayers, hasRoles, hasReset, hasClicks, hasLook
  local mods                              -- parts of the modules (see RegisterExportModule)
  if kind == "profile" then               -- a whole stored profile (to copy parts of it)
    CopyKeys(raw, TRACK_KEYS, tmp); CopyKeys(raw, MODOFF_KEYS, tmp); CopyKeys(raw, PLAYER_KEYS, tmp)
    CopyKeys(raw, ROLE_KEYS, tmp); CopyKeys(raw, RESET_KEYS, tmp)
    CopyKeys(raw, CLICK_KEYS, tmp); CopyKeys(raw, LookKeys(), tmp)
    hasTrack, hasModOff, hasPlayers, hasRoles, hasReset, hasClicks, hasLook = true, true, true, true, true, true, true
    for _, def in ipairs(Cad:ExportModuleList()) do          -- the installed modules read their part of that profile
      for _, part in ipairs(def.parts) do
        local ok, data = pcall(part.get, raw)
        if ok and type(data) == "table" then
          mods = mods or {}
          mods[def.id] = mods[def.id] or {}
          mods[def.id][part.key] = data
        end
      end
    end
    tmp.customs = type(raw.customs) == "table" and raw.customs or {}
    if type(raw.overrides) == "table" then tmp.overrides = raw.overrides end
    if type(raw.zones) == "table" then
      local keys = SortedZoneKeys(raw.zones)
      for _, k in ipairs(keys) do zonesIn[#zonesIn + 1] = { z = raw.zones[k], full = true } end
    end
  else                                    -- CAD2
    if type(raw.tracking) == "table" then CopyKeys(raw.tracking, TRACK_KEYS, tmp); hasTrack = true end
    if type(raw.modoff) == "table" then CopyKeys(raw.modoff, MODOFF_KEYS, tmp); hasModOff = true end
    if type(raw.players) == "table" then CopyKeys(raw.players, PLAYER_KEYS, tmp); hasPlayers = true end
    if type(raw.roles) == "table" then CopyKeys(raw.roles, ROLE_KEYS, tmp); hasRoles = true end
    if type(raw.reset) == "table" then CopyKeys(raw.reset, RESET_KEYS, tmp); hasReset = true end
    if type(raw.clicks) == "table" then CopyKeys(raw.clicks, CLICK_KEYS, tmp); hasClicks = true end
    if type(raw.look) == "table" then CopyKeys(raw.look, LookKeys(), tmp); hasLook = true end
    if type(raw.mods) == "table" then
      local nm = 0
      for id, m in pairs(raw.mods) do
        if type(id) == "string" and #id <= 24 and type(m) == "table" and nm < 10 then
          nm = nm + 1
          local def = Cad.exportMods[id]
          local out = {}
          local labels = type(m._labels) == "table" and m._labels or {}
          if def then
            for key, data in pairs(m) do
              local part = type(key) == "string" and def.byKey[key]
              if part and type(data) == "table" then
                local ok, cleaned = pcall(part.clean, data)
                if ok and type(cleaned) == "table" then out[key] = cleaned end
              end
            end
          else                                -- module not installed: only the names, to show what is missing
            out._missing = true
            out._label = type(m._label) == "string" and strsub((m._label:gsub("|", "")), 1, 40) or id
            out._labels = {}
            local np = 0
            for key, data in pairs(m) do
              if type(key) == "string" and key:sub(1, 1) ~= "_" and type(data) == "table" and np < 20 then
                np = np + 1
                out[key] = true
                out._labels[key] = type(labels[key]) == "string" and strsub((labels[key]:gsub("|", "")), 1, 60) or key
              end
            end
          end
          mods = mods or {}
          mods[id] = out
        end
      end
    end
    tmp.customs = type(raw.customs) == "table" and raw.customs or {}
    if type(raw.edits) == "table" then tmp.overrides = raw.edits end
    if type(raw.zones) == "table" then
      local keys = SortedZoneKeys(raw.zones)
      for _, k in ipairs(keys) do
        local e = raw.zones[k]
        local z = {}
        if type(e.name) == "string" then z.name = e.name end
        if type(e.on) == "boolean" then z.enabled = e.on end
        if type(e.aspect) == "table" then CopyKeys(e.aspect, Cad.DISPLAY_KEYS, CopyKeys(e.aspect, ASPECT_KEYS, z)) end
        if type(e.pos) == "table" then CopyKeys(e.pos, POS_KEYS, z) end
        if type(e.tracked) == "table" then z.tracked = e.tracked end
        z.useDefaults = false
        zonesIn[#zonesIn + 1] = { z = z, on = type(e.on) == "boolean", aspect = type(e.aspect) == "table", cds = type(e.tracked) == "table", pos = type(e.pos) == "table" }
      end
    end
  end
  tmp.zones = {}
  for i, zi in ipairs(zonesIn) do
    if i > MAX then break end
    tmp.zones[i] = zi.z
  end
  CompleteProfile(tmp)

  local pack = { zones = {}, customs = tmp.customs, edits = tmp.overrides, mods = mods or {} }
  if hasTrack then pack.tracking = CopyKeys(tmp, TRACK_KEYS, {}) end
  if hasModOff then pack.modoff = CopyKeys(tmp, MODOFF_KEYS, {}) end
  if hasPlayers then pack.players = CopyKeys(tmp, PLAYER_KEYS, {}) end
  if hasRoles then pack.roles = CopyKeys(tmp, ROLE_KEYS, {}) end
  if hasReset then pack.reset = CopyKeys(tmp, RESET_KEYS, {}) end
  if hasClicks then pack.clicks = CopyKeys(tmp, CLICK_KEYS, {}) end
  if hasLook then pack.look = CopyKeys(tmp, LookKeys(), {}) end
  for i, z in ipairs(tmp.zones) do
    local info = zonesIn[i]
    local e = { name = z.name }
    if info.full or info.on then e.on = z.enabled and true or false end
    if info.full or info.pos then e.pos = CopyKeys(z, POS_KEYS, {}) end
    if info.full or info.aspect then
      e.aspect = CopyKeys(z, Cad.DISPLAY_KEYS, CopyKeys(z, ASPECT_KEYS, {}))
    end
    if info.full or info.cds then
      local t = {}
      for _, sp in ipairs(Cad.spellList) do
        local v = z.tracked[sp.id]
        if v == nil and z.useDefaults and sp.default then v = true end
        if v then t[sp.id] = true end
      end
      for id in pairs(pack.customs) do
        if z.tracked[id] then t[id] = true end
      end
      e.tracked = t
    end
    pack.zones[i] = e
  end
  return pack
end

-- Reads an export text (CAD2: the parts of a profile)
function Cad:ParseImport(text)
  text = strtrim(text or "")
  local kind, prefix
  if text:sub(1, #XPREFIX) == XPREFIX then kind, prefix = "pack", XPREFIX
  else return nil, "that is not a Cadence export text" end
  local raw = Decode(text:sub(#prefix + 1))
  local damaged = "the text is damaged (copy it again, all of it)"
  if not raw then return nil, damaged end
  count = 0
  local ok, data, pos = pcall(Des, raw, 1, 0)
  if not ok or type(data) ~= "table" or pos ~= #raw + 1 then return nil, damaged end
  local ok2, pack = pcall(CleanPack, data, kind)
  if not ok2 or not pack then return nil, damaged end
  return pack
end

-- Everything one stored profile holds, as a pack (to copy parts of it into the active profile)
function Cad:PackOfProfile(name)
  local src = self.root.profiles[name]
  if type(src) ~= "table" then return nil, "there is no such profile" end
  local ok, pack = pcall(CleanPack, CopyDefault(src), "profile")
  if not ok or not pack then return nil, "that profile can't be read" end
  return pack
end

-- Applies the ticked parts (sel[key] = true) of a pack to the active profile
function Cad:ApplyImport(pack, sel, replaceZones)
  local p = self.db
  local done, skipped = 0, 0
  local missing = 0                       -- spells of the text that this game does not know (their module is not installed)
  if sel.tracking and pack.tracking then CopyKeys(pack.tracking, TRACK_KEYS, p); done = done + 1 end
  if sel.modoff and pack.modoff then CopyKeys(pack.modoff, MODOFF_KEYS, p); done = done + 1 end
  if sel.players and pack.players then CopyKeys(pack.players, PLAYER_KEYS, p); done = done + 1 end
  if sel.roles and pack.roles then CopyKeys(pack.roles, ROLE_KEYS, p); done = done + 1 end
  if sel.reset and pack.reset then CopyKeys(pack.reset, RESET_KEYS, p); done = done + 1 end
  if sel.clicks and pack.clicks then CopyKeys(pack.clicks, CLICK_KEYS, p); done = done + 1 end
  if sel.look and pack.look then CopyKeys(pack.look, LookKeys(), p); done = done + 1 end
  for id, m in pairs(pack.mods or {}) do
    local def = Cad.exportMods[id]
    if def and not m._missing then
      for _, part in ipairs(def.parts) do
        local data = m[part.key]
        if sel["mod:" .. id .. ":" .. part.key] and type(data) == "table" then
          local ok = pcall(part.apply, p, data)
          if ok then done = done + 1 else skipped = skipped + 1 end
        end
      end
    end
  end

  -- custom cooldowns: only the ones this profile doesn't have (and that don't clash with its effects)
  local added = false
  for id, c in pairs(pack.customs) do
    if sel["customs:" .. id] then
      if p.customs[id] then
        skipped = skipped + 1
      else
        local clash = false
        if c.effect then
          for _, o in pairs(p.customs) do if o.effect == c.effect then clash = true end end
        end
        c = CopyDefault(c)
        if clash then c.effect = nil end
        p.customs[id] = c
        added = true
        done = done + 1
      end
    end
  end
  if added then self:RebuildCustoms(p.customs) end

  -- edited built-in spells replace the profile's own edit of the same spell (applied by ActivateProfile below)
  for id, o in pairs(pack.edits) do
    if sel["edits:" .. id] then
      if self.spells[id] then
        p.overrides[id] = CopyDefault(o)
        done = done + 1
      else
        missing = missing + 1
      end
    end
  end

  -- zones: always new ones at the end, with the imported name
  -- (replaceZones, for a brand new profile: the zones of the text take the place of its empty default zone)
  if replaceZones then
    for i, e in ipairs(pack.zones) do
      if (sel["zone:" .. i .. ":look"] and e.aspect) or (sel["zone:" .. i .. ":cds"] and e.tracked) or (sel["zone:" .. i .. ":pos"] and e.pos)
        or (sel["zone:" .. i .. ":on"] and e.on ~= nil) then
        p.zones = {}
        break
      end
    end
  end
  local newZones = 0
  for i, e in ipairs(pack.zones) do
    local wantLook, wantCds, wantPos = sel["zone:" .. i .. ":look"], sel["zone:" .. i .. ":cds"], sel["zone:" .. i .. ":pos"]
    local wantOn = sel["zone:" .. i .. ":on"]
    if (wantLook and e.aspect) or (wantCds and e.tracked) or (wantPos and e.pos) or (wantOn and e.on ~= nil) then
      if #p.zones >= MAX then skipped = skipped + 1
      else
        local z = Cad.ZoneDefaults(#p.zones + 1)
        z.enabled = true
        if wantOn and e.on ~= nil then z.enabled = e.on end
        z.useDefaults = false
        z.name = e.name
        if wantPos and e.pos then CopyKeys(e.pos, POS_KEYS, z) end
        if wantLook and e.aspect then CopyKeys(e.aspect, Cad.DISPLAY_KEYS, CopyKeys(e.aspect, ASPECT_KEYS, z)) end
        if wantCds and e.tracked then
          for id in pairs(e.tracked) do
            if self.spells[id] then z.tracked[id] = true else missing = missing + 1 end
          end
        end
        p.zones[#p.zones + 1] = z
        newZones = newZones + 1
      end
    end
  end
  done = done + newZones
  self:ActivateProfile(self.profileName)   -- validates and rebuilds everything
  return true, done, skipped, newZones, missing
end
