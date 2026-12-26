-- Cadence_Icons: the cooldowns of the group as icons.
-- It does not track anything by itself: it READS the tables of Cadence (Cad.roster, Cad.cdExp, Cad.cdStart, Cad.buff,
-- Cad.threatWin, Cad.spells, Cad.classSpells) and draws them. By default it shows what the bars track (the spells ticked in any
-- active zone) and uses the role filter of the bars; each can be replaced by its own list (db.ownTrack / db.ownRoles). All its settings
-- are in the profile (Cad.db.icons). Only in a party (a raid of up to 5 players counts as one).
local Cad = CadenceAPI
if not Cad or not Cad.SpellAvailable then return end   -- needs Cadence 0.64.2 or later
local UI = Cad.UI
local L = Cad.L

local floor, ceil, max, min, sin = math.floor, math.ceil, math.max, math.min, math.sin
local GetTime = GetTime
local LGT = LibStub and LibStub:GetLibrary("LibGroupTalents-1.0", true)

local M = {}
Cad.Icons = M

---------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------
local DEFAULTS = {
  on = true, locked = true,
  mode = "ANCHOR",         -- FREE: our own place | ANCHOR: one row beside the frame of each player
  frames = "AUTO",        -- AUTO | BLIZZARD | ELVUI (which group frames the rows are anchored to)
  side = "RIGHT",         -- RIGHT | LEFT | TOP | BOTTOM of the frame of the player
  offX = 4, offY = 0,
  orient = "ROW",         -- ROW: the icons of a group go sideways | COL: downwards / upwards
  growth = "RIGHT",       -- RIGHT | LEFT: horizontal direction
  stack = "DOWN",         -- DOWN | UP: vertical direction
  width = 35, height = 35, spacing = 2, scale = 100,   -- scale in percent
  maxPerLine = 0,         -- icons in a line before the next line starts (0 = no limit)
  hideReady = false, showTime = true, tooltip = false, clicks = true,
  zoom = 5,               -- % of zoom on the spell texture (0 = the whole icon minus its border)
  effect = "OVERLAY",         -- what shows the effect (buff / window) while it lasts: OFF | BAR (below the icon) | OVERLAY (over the icon)
  effColor = "FFD100", effAlpha = 60,
  effBarW = 0, effBarH = 6,   -- bar below: width (0 = the width of the icon) and height
  effFont = "Cadence Condensed SemiBold", effFontSize = 20, effOutline = "NONE", effTime = true,
  effTextColor = "FFD100",   -- color of the time on the bar (gold)
  cdGray = true, cdDark = 0,         -- image of the icon while on cooldown (effect bar not up): gray, and darkening (%)
  effGray = false, effDark = 75,     -- image of the icon while the effect bar is up
  effBorder = 1, effBorderColor = "FFD933", effAdd = true,   -- the border starts with the gold of the effect bar of Cadence (not linked)   -- bright border around the icon while the effect lasts; bright (additive) fill of the bar over the icon
  iconFont = "Cadence Condensed SemiBold", iconFontSize = 14, iconOutline = "NONE",   -- number of the cooldown on the icon
  ownTrack = false,    -- false: the icons show what the bars of Cadence track; true: their own list (db.track)
  ownRoles = false,    -- false: the icons follow the role filter of the bars of Cadence; true: their own roles (db.roles)
  smallRaid = true,    -- a raid of 5 players or fewer counts as a party (a party converted to raid)
  split = false,       -- free mode: every player gets his own anchor (1, 2, 3 ... in the order of the group)
  slotPos = {},        -- ["1" .. "5"] = { point, relPoint, x, y } of the anchor of each slot
  hideBars = false,    -- hide the bars of Cadence while the icons are showing
  pos = { "CENTER", "CENTER", 300, 0 },
}
local db

local function FillDefaults(t)
  for k, v in pairs(DEFAULTS) do
    if t[k] == nil then
      if type(v) == "table" then t[k] = { unpack(v) } else t[k] = v end
    end
  end
  if type(t.iconFontSize) ~= "number" or t.iconFontSize <= 0 then t.iconFontSize = 14 end
  if type(t.track) ~= "table" then t.track = {} end     -- [spellID] = true / false (nil = default of Cadence)
  if type(t.roles) ~= "table" then t.roles = {} end     -- [spellID] = { dps = bool, tank = bool, heal = bool } (only what differs)
  if type(t.slotPos) ~= "table" then t.slotPos = {} end
  if type(t.pos) ~= "table" then t.pos = { unpack(DEFAULTS.pos) } end
end

-- The settings live in the profile of Cadence (Cad.db.icons): each profile has its own. A temporary table is used
-- only if Cadence has no profile yet.
db = {}
FillDefaults(db)
M.db = db

local function Attach()
  if not (Cad.db and type(Cad.db.icons) == "table") then return false end
  db = Cad.db.icons
  FillDefaults(db)
  M.db = db
  if M.OnProfile then M.OnProfile() end
  return true
end

---------------------------------------------------------------------
-- Export / import of Cadence: four parts of the settings (Cad.db.icons)
---------------------------------------------------------------------
if Cad.RegisterExportModule and Cad.FlatExportPart then
  local ENUM = {
    mode = { FREE = true, ANCHOR = true }, frames = { AUTO = true, BLIZZARD = true, ELVUI = true },
    side = { RIGHT = true, LEFT = true, TOP = true, BOTTOM = true }, orient = { ROW = true, COL = true },
    growth = { RIGHT = true, LEFT = true }, stack = { DOWN = true, UP = true }, effect = { OFF = true, BAR = true, OVERLAY = true },
    effOutline = { NONE = true, OUTLINE = true, THICKOUTLINE = true }, iconOutline = { NONE = true, OUTLINE = true, THICKOUTLINE = true },
  }
  local RANGE = { offX = { -1000, 1000 }, offY = { -1000, 1000 }, width = { 8, 200 }, height = { 8, 200 }, spacing = { 0, 100 },
    scale = { 25, 300 }, maxPerLine = { 0, 50 }, zoom = { 0, 40 }, effAlpha = { 0, 100 }, effBarW = { 0, 400 }, effBarH = { 1, 60 },
    effFontSize = { 6, 60 }, effBorder = { 0, 8 }, iconFontSize = { 6, 60 }, cdDark = { 0, 100 }, effDark = { 0, 100 } }
  local function Valid(k, v)
    if ENUM[k] then return ENUM[k][v] == true end
    if RANGE[k] then return v >= RANGE[k][1] and v <= RANGE[k][2] end
    if k:find("Color$") then return v:match("^%x%x%x%x%x%x$") ~= nil end
    return true
  end
  local SKIP = { ownTrack = true, ownRoles = true, locked = true }
  local POINTS = { CENTER = true, TOP = true, BOTTOM = true, LEFT = true, RIGHT = true,
    TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true }
  local function Num(v) return type(v) == "number" and v == v and v > -10000 and v < 10000 end
  local function CleanPos(t)
    if type(t) == "table" and POINTS[t[1]] and POINTS[t[2]] and Num(t[3]) and Num(t[4]) then return { t[1], t[2], t[3], t[4] } end
  end
  local function Own(p) return type(p.icons) == "table" and p.icons or {} end
  local function Set(p, k, v)
    if type(p.icons) ~= "table" then p.icons = {} end
    p.icons[k] = v
  end
  local Mk = Cad.FlatExportPart
  Cad:RegisterExportModule({ id = "icons", label = "Icons", order = 20, parts = {
    Mk("icons", DEFAULTS, function(k) return not SKIP[k] end, "display", "Display and layout", false, Valid),
    { key = "track", label = "Tracking list",
      get = function(p)
        local o, t = Own(p), {}
        for id, v in pairs(type(Own(p).track) == "table" and o.track or {}) do
          if type(id) == "number" and type(v) == "boolean" then t[id] = v end
        end
        return { ownTrack = o.ownTrack == true, track = t }
      end,
      clean = function(d)
        local t = {}
        if type(d.track) == "table" then
          for id, v in pairs(d.track) do if type(id) == "number" and type(v) == "boolean" then t[id] = v end end
        end
        return { ownTrack = d.ownTrack == true, track = t }
      end,
      apply = function(p, d) Set(p, "ownTrack", d.ownTrack); Set(p, "track", d.track) end },
    { key = "roles", label = "Roles",
      get = function(p)
        local o, t = Own(p), {}
        for id, r in pairs(type(o.roles) == "table" and o.roles or {}) do
          if type(id) == "number" and type(r) == "table" then t[id] = { dps = r.dps, tank = r.tank, heal = r.heal } end
        end
        return { ownRoles = o.ownRoles == true, roles = t }
      end,
      clean = function(d)
        local t = {}
        if type(d.roles) == "table" then
          for id, r in pairs(d.roles) do
            if type(id) == "number" and type(r) == "table" then
              local e = {}
              for _, k in ipairs({ "dps", "tank", "heal" }) do if type(r[k]) == "boolean" then e[k] = r[k] end end
              t[id] = e
            end
          end
        end
        return { ownRoles = d.ownRoles == true, roles = t }
      end,
      apply = function(p, d) Set(p, "ownRoles", d.ownRoles); Set(p, "roles", d.roles) end },
    { key = "pos", label = "Position on screen", defOff = true,
      get = function(p)
        local o, slots = Own(p), {}
        for k, v in pairs(type(o.slotPos) == "table" and o.slotPos or {}) do
          if type(k) == "string" and #k <= 4 and CleanPos(v) then slots[k] = CleanPos(v) end
        end
        return { pos = CleanPos(o.pos) or CleanPos(DEFAULTS.pos), slotPos = slots }
      end,
      clean = function(d)
        local slots = {}
        if type(d.slotPos) == "table" then
          for k, v in pairs(d.slotPos) do
            if type(k) == "string" and #k <= 4 and CleanPos(v) then slots[k] = CleanPos(v) end
          end
        end
        return { pos = CleanPos(d.pos), slotPos = slots }
      end,
      apply = function(p, d)
        if d.pos then Set(p, "pos", d.pos) end
        Set(p, "slotPos", d.slotPos)
      end },
  } })
end

---------------------------------------------------------------------
-- Own tracking and role tables (the same rules as the core, over our own data)
---------------------------------------------------------------------
local ROLE_KEYS = { "dps", "tank", "heal" }

-- what the bars of Cadence show: the spell is tracked in at least one active zone
function M.CadenceTracked(id)
  local zones = Cad.db and Cad.db.zones
  if not zones then return false end
  for zi, z in ipairs(zones) do
    if z.enabled and Cad:IsTracked(zi, id) then return true end
  end
  return false
end
function M.OwnTracked(id)
  local t = db.track[id]
  if t ~= nil then return t end
  local s = Cad.spells[id]
  return s ~= nil and s.default == true
end
function M.IsTracked(id)
  if db.ownTrack then return M.OwnTracked(id) end
  return M.CadenceTracked(id)
end
-- turn the own list on / off; the first time it starts as a copy of what Cadence tracks now
function M.SetOwnTrack(v)
  v = v and true or false
  if v and not db.ownTrack and next(db.track) == nil then
    for id, s in pairs(Cad.spells) do
      local on = M.CadenceTracked(id)
      if on ~= (s.default == true) then db.track[id] = on end
    end
  end
  db.ownTrack = v
  M.Dirty(true)
end
function M.SetTracked(id, v)
  if not db.ownTrack then return end
  local s = Cad.spells[id]
  if s and (s.default == true) == (v and true or false) then db.track[id] = nil else db.track[id] = v and true or false end
  M.Dirty(true)
end

function M.RoleValue(id, key)
  if not db.ownRoles then return Cad:RoleValue(id, key) end   -- the role filter of the bars
  local t = db.roles[id]
  if t and t[key] ~= nil then return t[key] end
  return Cad:RoleDefault(id, key)
end
-- turn the own roles on / off; the first time they start as a copy of the role filter of the bars
function M.SetOwnRoles(v)
  v = v and true or false
  if v and not db.ownRoles and next(db.roles) == nil then
    for id in pairs(Cad.spells) do
      local t
      for _, k in ipairs(ROLE_KEYS) do
        local cur = Cad:RoleValue(id, k)
        if cur ~= Cad:RoleDefault(id, k) then t = t or {}; t[k] = cur end
      end
      if t then db.roles[id] = t end
    end
  end
  db.ownRoles = v
  M.Dirty(true)
end
function M.SetRole(id, key, v)
  if not db.ownRoles then return end
  local t = db.roles[id] or {}
  t[key] = v and true or false
  -- keep only what differs from the default
  local differs = false
  for _, k in ipairs(ROLE_KEYS) do
    if t[k] ~= nil and t[k] == Cad:RoleDefault(id, k) then t[k] = nil end
    if t[k] ~= nil then differs = true end
  end
  db.roles[id] = differs and t or nil
  M.Dirty(true)
end

local function RoleKey(r)
  if not LGT or not r.unit or not LGT.GetUnitTalents or not LGT:GetUnitTalents(r.unit) then return nil end
  local role = LGT:GetUnitRole(r.unit)
  if role == "tank" then return "tank" end
  if role == "healer" then return "heal" end
  if role then return "dps" end
  return nil
end

local function RoleAllowed(key, id)
  if key then return M.RoleValue(id, key) end
  -- role not known yet: shown when the spell is shown for every role the class can play (or if the core says so)
  if Cad.db and Cad.db.showUnknownRole then return true end
  local s = Cad.spells[id]
  for _, k in ipairs(ROLE_KEYS) do
    if (not s or Cad.RolePossible(s.class, k)) and not M.RoleValue(id, k) then return false end
  end
  return true
end

---------------------------------------------------------------------
-- Demo: a few invented players, to see and place the icons without a group
---------------------------------------------------------------------
local demoAnim, demoStatic = false, false      -- test modes: animated (they use their cooldowns) and static (one ready icon of each class)
local function AnyDemo() return demoAnim or demoStatic end
local DEMO_NAMES = { "Demo1", "Demo2", "Demo3", "Demo4", "Demo5" }

local function DemoCandidates()
  local out = {}
  if demoAnim then
    for i, name in ipairs(DEMO_NAMES) do
      local class = Cad.classOrder[((i - 1) % #Cad.classOrder) + 1]
      local n = 0
      for _, s in ipairs(Cad.classSpells[class] or {}) do
        if n < 4 and s.default == true and GetSpellInfo(s.id) then
          n = n + 1
          out[#out + 1] = { name = name, class = class, s = s, key = name .. ":" .. s.id, demo = true,
            period = max(8, min(s.dur or 30, 40)) + n * 3, off = i * 7 + n * 5 }
        end
      end
    end
  end
  if demoStatic then
    for _, class in ipairs(Cad.classOrder) do
      local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class
      local n = 0
      for _, s in ipairs(Cad.classSpells[class] or {}) do
        if n < 4 and s.default == true and GetSpellInfo(s.id) then
          n = n + 1
          out[#out + 1] = { name = name, class = class, s = s, key = "S" .. name .. ":" .. s.id, demo = true, static = true }
        end
      end
    end
  end
  return out
end

-- State of a demo icon: it cycles ready -> used (effect, then cooldown) -> ready
local function DemoState(c, now)
  if c.static then return nil end
  local p = c.period
  local t = (now + c.off) % (p * 1.4)
  if t >= p then return nil end
  return now + (p - t), now - t, (t < 4) and (now + 4 - t) or nil
end

---------------------------------------------------------------------
-- Candidates: one per (player, spell) that is tracked, available and allowed for the role
---------------------------------------------------------------------
local cands = {}
local candSig = ""
local vehRecheck   -- seconds until the vehicle state of the group is read again (the client updates it a moment after the event)

local function InGroup()
  return (GetNumRaidMembers() + GetNumPartyMembers()) > 0
end

-- do the icons show for the real group now? (not counting the test modes)
local function GroupActive()
  if not db.on then return false end
  local r = GetNumRaidMembers()
  -- a raid group of up to 5 players is a party for this purpose (a party converted to raid)
  if r > (db.smallRaid and 5 or 0) then return false end
  return (r + GetNumPartyMembers()) > 0
end
function M.IconsShown() return GroupActive() end

-- the bars of Cadence hide while the icons show (option); Cadence asks this when it builds its bars
Cad.barsSuppressed = function() return db.hideBars and GroupActive() end
local lastSuppressed = false
local function SyncSuppression()
  local now = Cad.barsSuppressed() and true or false
  if now ~= lastSuppressed then lastSuppressed = now; Cad:SyncRoster() end
end

local BuildCandidates0
local function BuildCandidates()
  BuildCandidates0()
  local t = {}
  for i = 1, #cands do t[i] = cands[i].key end
  candSig = table.concat(t, ",")
end
BuildCandidates0 = function()
  wipe(cands)
  if AnyDemo() then
    for _, c in ipairs(DemoCandidates()) do cands[#cands + 1] = c end
    return
  end
  if not InGroup() then return end
  local names = {}
  for name in pairs(Cad.roster) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    local r = Cad.roster[name]
    local st = Cad.unitState[name]
    if not (st and st.hidden) and not (UnitInVehicle and r.unit and UnitInVehicle(r.unit)) then
      local rk = RoleKey(r)
      for _, s in ipairs(Cad.classSpells[r.class] or {}) do
        local id = s.id
        if M.IsTracked(id) and Cad.SpellAvailable(s, name) and RoleAllowed(rk, id) then
          cands[#cands + 1] = { name = name, class = r.class, unit = r.unit, s = s, key = name .. ":" .. id }
        end
      end
    end
  end
end

---------------------------------------------------------------------
-- Frames: container (our place), rows (groups) and icons, with pools
---------------------------------------------------------------------
local container = CreateFrame("Frame", "CadenceIconsFrame", UIParent)
container:SetWidth(1); container:SetHeight(1)
container:SetMovable(true)
container:SetFrameStrata("MEDIUM")
container:Hide()

local handle = CreateFrame("Frame", nil, container)   -- shown while the position is unlocked: drag it
handle:SetWidth(120); handle:SetHeight(16)
handle:EnableMouse(true)
handle:RegisterForDrag("LeftButton")
UI.Flat(handle, { 0.02, 0.17, 0.02, 0.95 }, UI.C.border)
do
  local t = handle:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  t:SetPoint("CENTER", handle, "CENTER", 0, 0)
  t:SetText(L("Cadence Icons"))
  handle.text = t
end
handle:Hide()

local function ApplyPos()
  container:ClearAllPoints()
  local p = db.pos
  container:SetPoint(p[1] or "CENTER", UIParent, p[2] or "CENTER", p[3] or 0, p[4] or 0)
end
handle:SetScript("OnDragStart", function() container:StartMoving() end)
handle:SetScript("OnDragStop", function()
  container:StopMovingOrSizing()
  local point, _, rel, x, y = container:GetPoint(1)
  db.pos = { point, rel, floor(x + 0.5), floor(y + 0.5) }
end)

-- Free mode with separate anchors: one movable anchor per slot ("1", "2" ... = the players in the order of the group),
-- so the groups of icons can be put in different places. Each one has its own handle while the position is unlocked.
local slotFrames = {}
local function SlotFrame(k)
  local sf = slotFrames[k]
  if sf then return sf end
  sf = CreateFrame("Frame", nil, UIParent)
  sf:SetWidth(1); sf:SetHeight(1)
  sf:SetMovable(true)
  sf:SetFrameStrata("MEDIUM")
  sf.key = k
  local h = CreateFrame("Frame", nil, sf)
  h:SetWidth(120); h:SetHeight(16)
  h:EnableMouse(true)
  h:RegisterForDrag("LeftButton")
  UI.Flat(h, { 0.02, 0.17, 0.02, 0.95 }, UI.C.border)
  local t = h:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  t:SetPoint("CENTER", h, "CENTER", 0, 0)
  t:SetText(k)
  h.text = t
  h:SetScript("OnDragStart", function() sf:StartMoving() end)
  h:SetScript("OnDragStop", function()
    sf:StopMovingOrSizing()
    local point, _, rel, x, y = sf:GetPoint(1)
    db.slotPos[sf.key] = { point, rel, floor(x + 0.5), floor(y + 0.5) }
  end)
  h:Hide()
  sf.handle = h
  slotFrames[k] = sf
  return sf
end
local function PlaceSlot(sf, ord, scale)
  sf:SetScale(scale)
  sf:ClearAllPoints()
  local p = db.slotPos[sf.key]
  if p then
    sf:SetPoint(p[1] or "CENTER", UIParent, p[2] or "CENTER", p[3] or 0, p[4] or 0)
  else   -- not placed yet: under the main place, one below the other
    local d = db.pos
    sf:SetPoint(d[1] or "CENTER", UIParent, d[2] or "CENTER", d[3] or 0, (d[4] or 0) - ord * (db.height + 24))
  end
end

local iconPool, rowPool, labelPool = {}, {}, {}
local rows, icons = {}, {}      -- in use (rebuilt on every layout)
local byKey = {}                 -- [cooldown key] = icon (real players only), to update just the icon that changed

-- text with the font of Cadence by default and its look: no outline, the soft shadow of the game fonts
local function ApplyFont(fs, name, size, outline)
  local path = (Cad.LSM and Cad.LSM:Fetch("font", name, true)) or STANDARD_TEXT_FONT
  local o = (outline == "NONE") and "" or outline
  if not fs:SetFont(path, size, o) then fs:SetFont("Fonts\\FRIZQT__.TTF", size, o) end
  if o == "" then
    fs:SetShadowColor(0, 0, 0, 1); fs:SetShadowOffset(1, -1)
  else
    fs:SetShadowColor(0, 0, 0, 0); fs:SetShadowOffset(0, 0)
  end
end
local function SetFont(fs, size) ApplyFont(fs, db.iconFont, size, db.iconOutline) end

local function NewIcon()
  local ic = CreateFrame("Frame", nil, container)
  ic.tex = ic:CreateTexture(nil, "ARTWORK")
  ic.tex:SetAllPoints(ic)
  ic.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  ic.cd = CreateFrame("Cooldown", nil, ic)
  ic.cd:SetAllPoints(ic)
  local over = CreateFrame("Frame", nil, ic)     -- above the clock: text and glow
  over:SetAllPoints(ic)
  over:SetFrameLevel(ic.cd:GetFrameLevel() + 2)
  -- effect: a bar below the icon, or a bar over all the icon (it shows the progress of the effect)
  local function MakeBar(parent)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetMinMaxValues(0, 1)
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints(bar)
    bar.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
    bar.bg:SetVertexColor(0, 0, 0, 0.55)
    bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    bar.text:SetPoint("CENTER", bar, "CENTER", 0, 0)
    bar:Hide()
    return bar
  end
  ic.bar = MakeBar(ic)                       -- below the icon
  ic.ovl = MakeBar(ic)                       -- over the icon, under the numbers
  ic.ovl:SetAllPoints(ic)
  ic.ovl:SetFrameLevel(ic.cd:GetFrameLevel() + 1)
  ic.ovl.bg:Hide()
  ic.eb = {}                                 -- bright border while the effect lasts (4 strips around the icon)
  for i = 1, 4 do
    local t = over:CreateTexture(nil, "OVERLAY")
    t:SetTexture("Interface\\Buttons\\WHITE8X8")
    t:Hide()
    ic.eb[i] = t
  end
  -- the bars move every frame (smooth) but only while they are shown
  local function Smooth(bar)
    bar:SetScript("OnUpdate", function(self)
      local left = self.expire - GetTime()
      self:SetValue(left < 0 and 0 or (left > self.dur and self.dur or left))
    end)
  end
  Smooth(ic.bar); Smooth(ic.ovl)
  ic.text = over:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  ic.text:SetPoint("CENTER", ic, "CENTER", 0, 0)
  ic.name = over:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  ic.name:SetPoint("BOTTOM", ic, "BOTTOM", 0, 1)
  ic:SetScript("OnEnter", function(self)
    if not db.tooltip then return end
    local c = self.c
    if not c then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("spell:" .. c.s.id)
    local col = RAID_CLASS_COLORS[c.class]
    GameTooltip:AddLine(c.name, col and col.r or 1, col and col.g or 1, col and col.b or 1)
    if self.left and self.left > 0 then
      GameTooltip:AddLine(Cad.FormatTime(self.left), 1, 1, 1)
    end
    GameTooltip:Show()
  end)
  ic:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- clicks: the click actions of Cadence (whisper the player / say in raid), the same as on its bars
  ic:SetScript("OnMouseUp", function(self, button)
    local c = self.c
    if not c or not db.clicks then return end
    if button == "LeftButton" and IsControlKeyDown() and IsAltKeyDown() and not IsShiftKeyDown() then
      db.locked = not db.locked      -- Ctrl + Alt + click: unlock / lock the position, as on the bars
      M.Dirty()
      return
    end
    Cad:BarClicked({ player = c.name, spellID = c.s.id, cdKey = c.demo and ("TEST:" .. c.key) or c.key, exp = self.cdExp }, button)
  end)
  return ic
end

local function NewRow()
  local row = CreateFrame("Frame", nil, container)
  row.label = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  return row
end

local function Release()
  for _, ic in ipairs(icons) do ic:Hide(); ic:ClearAllPoints(); ic.c = nil; CooldownFrame_SetTimer(ic.cd, 0, 0, 0); iconPool[#iconPool + 1] = ic end
  for _, row in ipairs(rows) do row:Hide(); row:ClearAllPoints(); row.label:SetText(""); rowPool[#rowPool + 1] = row end
  wipe(icons); wipe(rows); wipe(byKey)
end

---------------------------------------------------------------------
-- Unit frames of the group (Blizzard / ElvUI) to anchor the rows to
---------------------------------------------------------------------
local function FrameUnit(f)
  return f.unit or (f.GetAttribute and f:GetAttribute("unit"))
end

local function FrameMaps()
  local blizz, elv = {}, {}
  if _G.ElvUF and ElvUF.objects then
    -- the party / raid frames first: the player inside the group has his frame there, not in the personal one
    local fallback
    for _, obj in ipairs(ElvUF.objects) do
      local u, nm = obj.unit, obj.GetName and obj:GetName()
      if u and nm and not strfind(nm, "Pet") and not strfind(nm, "Target") and obj:IsVisible() then
        local n = UnitName(u)
        if n then
          if strfind(nm, "Party") or strfind(nm, "Raid") then
            if not elv[n] then elv[n] = obj end
          elseif strfind(nm, "Player") then
            fallback = fallback or {}
            if not fallback[n] then fallback[n] = obj end
          end
        end
      end
    end
    if fallback then for n, obj in pairs(fallback) do if not elv[n] then elv[n] = obj end end end
  end
  local function add(f)
    if f and f:IsVisible() then
      local u = FrameUnit(f)
      local n = u and UnitName(u)
      if n and not blizz[n] then blizz[n] = f end
    end
  end
  add(_G.PlayerFrame)
  for i = 1, 4 do add(_G["PartyMemberFrame" .. i]) end
  for p = 1, 8 do
    for b = 1, 5 do add(_G["RaidPullout" .. p .. "Button" .. b]) end
  end
  return blizz, elv
end

local function FrameOf(name, blizz, elv)
  local f = db.frames
  if f == "ELVUI" then return elv[name] end
  if f == "BLIZZARD" then return blizz[name] end
  return elv[name] or blizz[name]
end

---------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------
local dirtyBuild, dirtyLayout = true, true
local Evaluate
function M.Dirty(full)
  dirtyLayout = true
  if full then dirtyBuild = true end
  if Evaluate then Evaluate() end
end

local LABEL_W, LABEL_H = 64, 12

-- State of one icon: exp (cooldown end), start, effectEnd (buff or window), win (the window of Misdirection / Tricks)
local function State(c, now)
  if c.demo then
    local exp, start, eff = DemoState(c, now)
    return exp, start, eff, false, 4
  end
  local key = c.key
  local exp = Cad.cdExp[key]
  if exp and exp <= now then exp = nil end   -- the core may leave the value behind once it ended
  local eff, win, effDur = nil, false, nil
  if exp and Cad.threatWin[key] then eff, win, effDur = exp, true, Cad.THREAT_WINDOW or 30 end
  local b = Cad.buff[key]
  if b and b.exp and b.exp > now and not eff then
    eff = b.exp
    effDur = b.dur or (b.start and (b.exp - b.start)) or 0
  end
  return exp, exp and Cad.cdStart[key], eff, win, effDur
end

local function Place(w, corner, rel, dx, dy, ox, oy)
  w:ClearAllPoints()
  w:SetPoint(corner, rel, corner, dx * ox, dy * oy)
end

local function EffRGB()
  local r, g, b = UI.HexToRGB(db.effColor or "FFD100")
  return r or 1, g or 0.82, b or 0.1
end

local function EffFont(fs) ApplyFont(fs, db.effFont, db.effFontSize, db.effOutline) end

-- width of the cell of an icon (the bar below can be wider than the icon) and the extra height it needs
local function CellSize()
  if db.effect == "BAR" then
    local bw = (db.effBarW and db.effBarW > 0) and db.effBarW or db.width
    return max(db.width, bw), db.effBarH + 2
  end
  return db.width, 0
end

-- Fills a row with its icons. dx / dy: direction in which the icons grow, corner: where the row starts.
local function LayoutRow(row, list, dx, dy, lead, labelText)
  local W, H, sp = db.width, db.height, db.spacing
  local n = #list
  local cellW, extra = CellSize()
  local stepX, stepY = cellW + sp, H + extra + sp
  local corner = (dy == -1 and "TOP" or "BOTTOM") .. (dx == 1 and "LEFT" or "RIGHT")
  local alongX = (db.orient == "ROW")
  local per = ((db.maxPerLine or 0) > 0) and db.maxPerLine or n
  per = max(1, min(per, n))
  local lines = ceil(n / per)
  local leadX = alongX and lead or 0
  local leadY = alongX and 0 or lead
  local w, h
  if alongX then w = leadX + per * stepX - sp; h = lines * stepY - sp
  else w = lines * stepX - sp; h = leadY + per * stepY - sp end
  row:SetWidth(max(1, w)); row:SetHeight(max(1, h))
  -- name of the row (player) at its start, centered on all its lines
  row.label:ClearAllPoints()
  if labelText and lead > 0 then
    SetFont(row.label, 10)
    row.label:SetText(labelText)
    row.label:SetJustifyH(dx == 1 and "LEFT" or "RIGHT")
    row.label:SetWidth(alongX and (LABEL_W - 4) or W + 20)
    row.label:SetHeight(alongX and h or LABEL_H)
    row.label:SetPoint(corner, row, corner, 0, 0)
    row.label:SetJustifyV(alongX and "MIDDLE" or "TOP")
  else
    row.label:SetText("")
  end
  local xin = (cellW - W) / 2
  local yin = (dy == 1) and extra or 0       -- growing up: the bar hangs below the icon
  for i, ic in ipairs(list) do
    ic:SetParent(row)
    ic:ClearAllPoints()
    local k, ln = (i - 1) % per, floor((i - 1) / per)
    local x, y
    if alongX then x, y = leadX + k * stepX + xin, ln * stepY
    else x, y = ln * stepX + xin, leadY + k * stepY end
    ic:SetPoint(corner, row, corner, dx * x, dy * y + yin)
  end
  return w, h
end

local function SizeIcon(ic)
  local size = min(db.width, db.height)
  ic:SetWidth(db.width); ic:SetHeight(db.height)
  -- the image keeps its proportions: the sides of the icon are cut, not stretched
  local z = 0.07 + (db.zoom or 0) * 0.006
  local hx, hy = (1 - 2 * z) / 2, (1 - 2 * z) / 2
  local ar = db.width / db.height
  if ar > 1 then hy = hy / ar elseif ar < 1 then hx = hx * ar end
  ic.tex:SetTexCoord(0.5 - hx, 0.5 + hx, 0.5 - hy, 0.5 + hy)
  local r, g, b = EffRGB()
  local a = (db.effAlpha or 80) / 100
  ic.bar:ClearAllPoints(); ic.bar:SetPoint("TOP", ic, "BOTTOM", 0, -1)
  ic.bar:SetWidth((db.effBarW and db.effBarW > 0) and db.effBarW or db.width); ic.bar:SetHeight(db.effBarH)
  ic.bar:SetStatusBarColor(r, g, b, a)
  ic.ovl:SetStatusBarColor(r, g, b, a)
  EffFont(ic.bar.text); EffFont(ic.ovl.text)
  do
    local tr, tg, tb = UI.HexToRGB(db.effTextColor or "FFFFFF")
    ic.bar.text:SetTextColor(tr or 1, tg or 1, tb or 1); ic.ovl.text:SetTextColor(tr or 1, tg or 1, tb or 1)
  end
  ic.ovl:GetStatusBarTexture():SetBlendMode(db.effAdd and "ADD" or "BLEND")
  local t = db.effBorder or 0
  local e = ic.eb
  e[1]:ClearAllPoints(); e[1]:SetPoint("BOTTOMLEFT", ic, "TOPLEFT", -t, 0); e[1]:SetPoint("BOTTOMRIGHT", ic, "TOPRIGHT", t, 0); e[1]:SetHeight(max(t, 1))
  e[2]:ClearAllPoints(); e[2]:SetPoint("TOPLEFT", ic, "BOTTOMLEFT", -t, 0); e[2]:SetPoint("TOPRIGHT", ic, "BOTTOMRIGHT", t, 0); e[2]:SetHeight(max(t, 1))
  e[3]:ClearAllPoints(); e[3]:SetPoint("TOPRIGHT", ic, "TOPLEFT", 0, t); e[3]:SetPoint("BOTTOMRIGHT", ic, "BOTTOMLEFT", 0, -t); e[3]:SetWidth(max(t, 1))
  e[4]:ClearAllPoints(); e[4]:SetPoint("TOPLEFT", ic, "TOPRIGHT", 0, t); e[4]:SetPoint("BOTTOMLEFT", ic, "BOTTOMRIGHT", 0, -t); e[4]:SetWidth(max(t, 1))
  local br, bg, bb = UI.HexToRGB(db.effBorderColor or "FFD933")
  for i = 1, 4 do e[i]:SetVertexColor(br or 1, bg or 0.85, bb or 0.2, 1); e[i]:Hide() end
  ic.bar:Hide(); ic.ovl:Hide(); ic.cd:SetAlpha(1)
  ic.curBar = nil
  ic.winCol = false
  ic.bar.shownText, ic.ovl.shownText = nil, nil
  ApplyFont(ic.text, db.iconFont, (db.iconFontSize and db.iconFontSize > 0) and db.iconFontSize or max(8, floor(size * 0.42)), db.iconOutline)
  SetFont(ic.name, max(7, floor(size * 0.30)))
  ic:EnableMouse((db.tooltip or db.clicks) and true or false)
end

local function Layout()
  local now = GetTime()
  Release()
  for _, sf in pairs(slotFrames) do sf:Hide(); sf.handle:Hide() end
  local active = AnyDemo() or GroupActive()
  if not active then container:Hide(); handle:Hide(); return end
  container.scale = db.scale / 100
  container:SetScale(container.scale)
  ApplyPos()
  container:Show()

  -- icons of the candidates that are visible (a ready one is hidden when asked)
  local byGroup, order = {}, {}
  local anchored = (db.mode == "ANCHOR") and not AnyDemo()
  for _, c in ipairs(cands) do
    local exp = State(c, now)
    local ready = (exp == nil)
    c.ready = ready
    if not (db.hideReady and ready) then
      local gk = c.name
      local g = byGroup[gk]
      if not g then g = { key = gk, list = {}, sample = c }; byGroup[gk] = g; order[#order + 1] = g end
      g.list[#g.list + 1] = c
    end
  end
  local blizz, elv
  if anchored then blizz, elv = FrameMaps() end

  -- separate anchors (free mode): slot of each player. Me = "M"; the others are numbered in name order (the roster, so a
  -- player keeps his number while others have no icons to show)
  local split = db.split and not anchored
  local slotOf, slotOrd, slotUsed = {}, {}, {}
  if split then
    local names = {}
    if AnyDemo() then
      local seen = {}
      for _, c in ipairs(cands) do if not seen[c.name] then seen[c.name] = true; names[#names + 1] = c.name end end
    else
      -- the order of the group: the player, then party1 .. party4 (or raid1, raid2 ...)
      local function Pos(n)
        local r = Cad.roster[n]
        local u = r and r.unit or ""
        if u == "player" then return 0 end
        return tonumber(u:match("%d+")) or 99
      end
      for n in pairs(Cad.roster) do names[#names + 1] = n end
      table.sort(names, function(a, b)
        local pa, pb = Pos(a), Pos(b)
        if pa ~= pb then return pa < pb end
        return a < b
      end)
    end
    for i, n in ipairs(names) do slotOf[n] = tostring(i); slotOrd[tostring(i)] = i - 1 end
  end

  local dx = (db.growth == "RIGHT") and 1 or -1
  local dy = (db.stack == "DOWN") and -1 or 1
  local freeCorner = (dy == -1 and "TOP" or "BOTTOM") .. (dx == 1 and "LEFT" or "RIGHT")
  local alongX = (db.orient == "ROW")
  local gOff = 0     -- how far the free groups have advanced along the stacking axis
  local sp = db.spacing

  for _, g in ipairs(order) do
    local row = table.remove(rowPool) or NewRow()
    rows[#rows + 1] = row
    local list = {}
    for _, c in ipairs(g.list) do
      local ic = table.remove(iconPool) or NewIcon()
      icons[#icons + 1] = ic
      ic.c = c
      if not c.demo then byKey[c.key] = ic end
      ic.tex:SetTexture(select(3, GetSpellInfo(c.s.id)) or "Interface\\Icons\\INV_Misc_QuestionMark")
      SizeIcon(ic)
      ic.cdExp, ic.gray, ic.txt, ic.nextAt = nil, nil, nil, nil
      CooldownFrame_SetTimer(ic.cd, 0, 0, 0)     -- a reused icon must not keep the clock of its previous spell
      if ic.curBar then ic.curBar:Hide(); ic.curBar = nil end
      local col = RAID_CLASS_COLORS[c.class]
      ic.name:SetText("")
      if col then ic.name:SetTextColor(col.r, col.g, col.b) else ic.name:SetTextColor(1, 1, 1) end
      ic:Show()
      list[#list + 1] = ic
    end

    local f = anchored and FrameOf(g.key, blizz, elv) or nil
    if f then
      -- anchored: the row sits beside the frame of the player and grows outward
      local side = db.side
      local rdx = (side == "LEFT") and -1 or 1
      local rdy = (side == "BOTTOM") and -1 or 1
      local w, h = LayoutRow(row, list, rdx, -1, 0, nil)
      row:SetParent(container)
      row:ClearAllPoints()
      local ox, oy = db.offX, db.offY
      if side == "RIGHT" then row:SetPoint("LEFT", f, "RIGHT", ox, oy)
      elseif side == "LEFT" then row:SetPoint("RIGHT", f, "LEFT", -ox, oy)
      elseif side == "TOP" then row:SetPoint("BOTTOMLEFT", f, "TOPLEFT", ox, oy)
      else row:SetPoint("TOPLEFT", f, "BOTTOMLEFT", ox, -oy) end
    else
      -- free (or a player without a frame): in our own place, groups stacked
      local lead = 0
      local w, h = LayoutRow(row, list, dx, dy, lead, nil)
      row:ClearAllPoints()
      local slot = split and slotOf[g.key]
      if slot then
        -- its own anchor
        local sf = SlotFrame(slot)
        PlaceSlot(sf, slotOrd[slot] or 0, container.scale)
        sf:Show()
        sf.handle.text:SetText(slot .. ": " .. g.key)
        slotUsed[#slotUsed + 1] = sf
        row:SetParent(sf)
        row:SetPoint(freeCorner, sf, freeCorner, 0, 0)
      else
        row:SetParent(container)
        if alongX then row:SetPoint(freeCorner, container, freeCorner, 0, dy * gOff)
        else row:SetPoint(freeCorner, container, freeCorner, dx * gOff, 0) end
        gOff = gOff + (alongX and h or w) + sp + 2
      end
    end
    row:Show()
  end

  -- the handle to move the group
  if not db.locked and not anchored then
    local hp = (dy == -1 and "BOTTOM" or "TOP") .. (dx == 1 and "LEFT" or "RIGHT")
    local hr = (dy == -1 and "TOP" or "BOTTOM") .. (dx == 1 and "LEFT" or "RIGHT")
    for _, sf in ipairs(slotUsed) do
      sf.handle:ClearAllPoints()
      sf.handle:SetPoint(hp, sf, hr, 0, 0)
      sf.handle:Show()
    end
    if split and #slotUsed > 0 then
      handle:Hide()      -- every group has its own handle
    else
      handle:ClearAllPoints()
      handle:SetPoint(hp, container, hr, 0, 0)
      handle:Show()
    end
  elseif not db.locked then
    -- anchored mode: the handle moves the rows that have no frame (and the demo)
    handle:ClearAllPoints()
    handle:SetPoint("BOTTOMLEFT", container, "TOPLEFT", 0, 0)
    handle:Show()
  else
    handle:Hide()
  end
end

---------------------------------------------------------------------
-- Refresh of the icons (state of the cooldowns): one timer for all of them
---------------------------------------------------------------------
local function UpdateIcon(ic, now)
  local c = ic.c
  local exp, start, eff, win, effDur = State(c, now)
  ic.effEnd = eff
  local ready = (exp == nil)
  if ready ~= c.ready then
    c.ready = ready
    if db.hideReady then dirtyLayout = true end
  end
  -- the clock
  if exp ~= ic.cdExp then
    ic.cdExp = exp
    if exp then
      local st = start or (exp - (Cad:GetDuration(c.name, c.s) or 0))
      if st > exp then st = exp - 1 end
      CooldownFrame_SetTimer(ic.cd, st, exp - st, 1)
    else
      CooldownFrame_SetTimer(ic.cd, 0, 0, 0)
    end
  end
  -- colour / gray, effect bar and the numbers
  -- image of the icon: with the effect bar up it has its own settings; on cooldown (bar not up) the others
  local effUp = (eff ~= nil) and db.effect ~= "OFF"
  local state = effUp and 2 or (((exp ~= nil) and not win) and 1 or 0)
  if state ~= ic.gray then
    ic.gray = state
    local gray, v = false, 1
    if state == 2 then gray, v = db.effGray, 1 - (db.effDark or 0) / 100
    elseif state == 1 then gray, v = db.cdGray, 1 - (db.cdDark or 0) / 100 end
    if ic.tex.SetDesaturated and ic.tex:SetDesaturated(gray and true or false) then
      ic.tex:SetVertexColor(v, v, v)
    else
      if gray then v = v * 0.4 end
      ic.tex:SetVertexColor(v, v, v)
    end
  end
  -- the effect (buff / window): progress bar below or over the icon
  local mode = (eff and db.effect ~= "OFF") and db.effect or nil
  local bar = (mode == "BAR") and ic.bar or ((mode == "OVERLAY") and ic.ovl or nil)
  if bar ~= ic.curBar then
    ic.ovl:Hide(); ic.bar:Hide()
    ic.curBar = bar
    if bar then bar:Show() end
    local showB = bar and (db.effBorder or 0) > 0
    for i = 1, 4 do if showB then ic.eb[i]:Show() else ic.eb[i]:Hide() end end
    -- over the icon: the number of the cooldown goes to the corner and the clock does not cover the bar
    ic.cd:SetAlpha(bar == ic.ovl and 0 or 1)   -- the clock does not cover the bar over the icon
  end
  if bar then
    local left = eff - now
    local dur = (effDur and effDur > 0) and effDur or left
    local w = win and true or false
    if w ~= ic.winCol then
      -- Misdirection / Tricks window: vivid violet, like the bars of Cadence
      ic.winCol = w
      local r, g, b = 0.80, 0.20, 1.0
      if not w then r, g, b = EffRGB() end
      local a = (db.effAlpha or 80) / 100
      ic.bar:SetStatusBarColor(r, g, b, a); ic.ovl:SetStatusBarColor(r, g, b, a)
    end
    bar:SetMinMaxValues(0, dur)
    bar.dur, bar.expire = dur, eff
    local t = (db.effTime and left > 0) and Cad.FormatTime(left) or ""
    if t ~= bar.shownText then bar.shownText = t; bar.text:SetText(t) end
  end
  -- number on the icon: what is left of the cooldown
  local left = exp and (exp - now) or 0
  ic.left = left
  local txt = ""
  if db.showTime and left > 0 and not bar then txt = Cad.FormatTime(left) end   -- not while the effect bar shows
  if txt ~= ic.txt then
    ic.txt = txt
    ic.text:SetText(txt)
  end
end

-- Updating: the core announces what changes (Cad.onChange), so an icon is only redrawn when its cooldown / effect
-- starts, changes or ends early. The rest is the clock: a wake-up is planned for the next moment something visible
-- changes by itself (the next whole second of a number, or the exact end of a cooldown / effect), and there is a
-- safety refresh every 2 s. The test modes are animated and still update every 0.05 s.
local HOUSE = 0.25      -- seconds between the housekeeping checks (roster, tracked spells, group frames)
local TEST_TICK = 0.05
local lastRoster
local acc, demoAcc = 0, 0
local anchorAcc = 0
local trackAcc = 0
local nextWake = 0
local wakeAll = true
local changed, anyChanged = {}, false
local f = CreateFrame("Frame")

-- when does this icon change by itself?
local function NextEvent(ic, now, w)
  local exp, eff = ic.cdExp, ic.effEnd
  if exp then
    local left = exp - now
    local frac = left - floor(left)
    if frac < 0.02 then frac = frac + 1 end
    local t = now + frac + 0.001
    if t < w then w = t end
    if exp + 0.001 < w then w = exp + 0.001 end
  end
  if eff and eff > now then
    local left = eff - now
    local frac = left - floor(left)
    if frac < 0.02 then frac = frac + 1 end
    local t = now + frac + 0.001
    if t < w then w = t end
    if eff + 0.001 < w then w = eff + 0.001 end
  end
  return w
end

local function Tick(_, elapsed)
  acc = acc + elapsed
  if vehRecheck then
    vehRecheck = vehRecheck - elapsed
    if vehRecheck <= 0 then vehRecheck = nil; dirtyBuild = true; dirtyLayout = true end
  end
  if acc >= HOUSE then
    local dt = acc
    acc = 0
    if Cad.roster ~= lastRoster then lastRoster = Cad.roster; dirtyBuild = true; dirtyLayout = true end
    if (not db.ownTrack or not db.ownRoles) and not AnyDemo() then
      -- the zones / roles of Cadence can change what they track: look at it every 2 s (cheap) and rebuild only if it changed
      trackAcc = trackAcc + dt
      if trackAcc >= 2 then
        trackAcc = 0
        local old = candSig
        BuildCandidates()
        if candSig ~= old then dirtyLayout = true end
      end
    end
    if db.mode == "ANCHOR" and not AnyDemo() then
      anchorAcc = anchorAcc + dt
      if anchorAcc >= 2 then anchorAcc = 0; dirtyLayout = true end   -- the frames of the group change place / appear
    end
  end
  if dirtyBuild or dirtyLayout then
    if dirtyBuild then BuildCandidates() end
    dirtyBuild, dirtyLayout = false, false
    Layout()
    wakeAll = true
  end
  if not container:IsShown() then return end
  local now = GetTime()
  if AnyDemo() then
    demoAcc = demoAcc + elapsed
    if demoAcc < TEST_TICK then return end
    demoAcc = 0
    for i = 1, #icons do UpdateIcon(icons[i], now) end
    return
  end
  if anyChanged then
    anyChanged = false
    for key in pairs(changed) do
      changed[key] = nil
      local ic = byKey[key]
      if ic then
        UpdateIcon(ic, now)
        ic.nextAt = NextEvent(ic, now, now + 2)
        if ic.nextAt < nextWake then nextWake = ic.nextAt end
      end
    end
  end
  if wakeAll or now >= nextWake then
    local all = wakeAll
    wakeAll = false
    local w = now + 2
    for i = 1, #icons do
      local ic = icons[i]
      -- each icon has its own wake-up: only the ones that are due are redrawn
      if all or not ic.nextAt or now >= ic.nextAt then
        UpdateIcon(ic, now)
        ic.nextAt = NextEvent(ic, now, now + 2)
      end
      if ic.nextAt < w then w = ic.nextAt end
    end
    nextWake = w
  end
end

-- the core tells us which cooldown / effect changed
Cad.onChange = Cad.onChange or {}
Cad.onChange[#Cad.onChange + 1] = function(key)
  if byKey[key] then changed[key] = true; anyChanged = true end
end

-- The update loop only exists while there is something to show. Everything else is event driven:
-- group changes (events below), options and test modes (M.Dirty). Nothing runs while the icons are hidden.
Evaluate = function()
  SyncSuppression()
  if AnyDemo() or GroupActive() then
    if not f:GetScript("OnUpdate") then acc = HOUSE; wakeAll = true; dirtyBuild = true; dirtyLayout = true; f:SetScript("OnUpdate", Tick) end
  else
    if f:GetScript("OnUpdate") then f:SetScript("OnUpdate", nil) end
    if container:IsShown() then dirtyLayout = true; Layout() end
  end
end
f:RegisterEvent("RAID_ROSTER_UPDATE")
f:RegisterEvent("PARTY_MEMBERS_CHANGED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("UNIT_ENTERED_VEHICLE")
f:RegisterEvent("UNIT_EXITED_VEHICLE")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" then
    if name ~= "Cadence_Icons" then return end
    f:UnregisterEvent("ADDON_LOADED")
    Attach()
    lastSuppressed = nil
    ApplyPos()
  end
  if event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE" then
    -- only the players of the group matter (not every vehicle of the world)
    if not (name and (UnitIsUnit(name, "player") or UnitInParty(name) or UnitInRaid(name))) then return end
    vehRecheck = 0.5
  end
  M.Dirty(true)
end)

-- Another profile became active: its own Icons settings are used from now on
function M.OnProfile()
  lastSuppressed = nil
  ApplyPos()
  M.Dirty(true)
  if Cad.UI and Cad.UI.RefreshAll then Cad.UI.RefreshAll() end
end
Cad.onProfile = Cad.onProfile or {}
Cad.onProfile[#Cad.onProfile + 1] = function() Attach() end
Attach()   -- Cadence is already loaded (it is our dependency): its active profile exists
Evaluate()
if LGT then
  local h = {}
  LGT.RegisterCallback(h, "LibGroupTalents_Update", function() M.Dirty(true) end)
  LGT.RegisterCallback(h, "LibGroupTalents_RoleChange", function() M.Dirty(true) end)
end

---------------------------------------------------------------------
-- Public (for the config page and the slash command)
---------------------------------------------------------------------
function M.SetTest(kind, v)
  if kind == "static" then demoStatic = v and true or false else demoAnim = v and true or false end
  M.Dirty(true)
end
function M.IsTest(kind) if kind == "static" then return demoStatic end return demoAnim end
function M.SetDemo(v) M.SetTest("anim", v) end

function M.ResetPosition()
  db.pos = { unpack(DEFAULTS.pos) }
  db.slotPos = {}
  M.Dirty()
end

function M.ResetTracking() wipe(db.track); M.Dirty(true) end
function M.ResetRoles() wipe(db.roles); M.Dirty(true) end

SLASH_CADENCEICONS1 = "/cadicons"
SlashCmdList["CADENCEICONS"] = function(msg)
  msg = strlower(strtrim(msg or ""))
  if msg == "demo" then M.SetTest("anim", not demoAnim)
  elseif msg == "unlock" then db.locked = false; M.Dirty()
  elseif msg == "lock" then db.locked = true; M.Dirty()
  elseif msg == "reset" then M.ResetPosition()
  elseif msg == "on" then db.on = true; M.Dirty(true)
  elseif msg == "off" then db.on = false; M.Dirty(true)
  else
    DEFAULT_CHAT_FRAME:AddMessage("|cffFFD100Cadence Icons|r: /cadicons demo | lock | unlock | reset | on | off")
  end
end
