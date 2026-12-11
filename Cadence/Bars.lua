-- Bars.lua
-- Zones: each zone has its own anchor + list of bars [icon | progress bar with name and time].
-- A bar is either READY (full, "R") or on COOLDOWN (depleting + time).
local _, Cad = ...

local floor, ceil, format = math.floor, math.ceil, string.format
local GetTime = GetTime

local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local MAX = Cad.MAX_ZONES

local pool = {}      -- released bar frames (shared by all zones)
local lists = {}     -- [zone] = active bars of that zone, ordered
local byKey = {}     -- [fullKey] = bar   (fullKey = zone .. "|" .. key)
local anchors = {}   -- [zone] = anchor frame
for i = 1, MAX do lists[i] = {} end

Cad.cdExp = Cad.cdExp or {}   -- [key] = expiration time of cooldowns in progress
Cad.buff = Cad.buff or {}     -- [key] = { exp, dur, text, first, start }: effects currently active

---------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------
local function FormatTime(t)
  if t >= 60 then
    return format("%d:%02d", floor(t / 60), floor(t % 60))
  end
  return format("%d", ceil(t))     -- whole seconds only (no tenths)
end
Cad.FormatTime = FormatTime   -- also used by the click messages (Core.lua)

-- The text only changes when the visible number does (once a second): no string is built on every tick.
local function TimeKey(t)
  if t >= 60 then return floor(t) end
  return ceil(t)
end

---------------------------------------------------------------------
-- Anchors (one per zone)
---------------------------------------------------------------------
function Cad:CreateAnchor(zi)
  if anchors[zi] then return anchors[zi] end

  local a = CreateFrame("Frame", "CadenceAnchor" .. zi, UIParent)
  a:SetFrameStrata("HIGH")
  a:SetMovable(true)
  a:SetClampedToScreen(true)
  a:RegisterForDrag("LeftButton")
  a:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 10,
    insets = { left = 2, right = 2, top = 2, bottom = 2 },
  })
  a:SetBackdropColor(0.02, 0.17, 0.02, 0.95)   -- dark, so the label and the arrows stand out

  a.label = a:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  a.label:SetJustifyH("LEFT")
  a.label:SetTextColor(1, 1, 1)

  a:SetScript("OnMouseDown", function(self) self.dragged = false end)
  -- Ctrl + Alt + click on the anchor locks the zone (the same as on one of its bars)
  a:SetScript("OnMouseUp", function(self, button)
    if button == "LeftButton" and not self.dragged and IsControlKeyDown() and IsAltKeyDown() and not IsShiftKeyDown() then
      Cad:ToggleZoneLock(zi)
    end
  end)
  a:SetScript("OnDragStart", function(self) self.dragged = true; self.moving = true; self:StartMoving() end)
  a:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    self.moving = false
    local z = Cad.db.zones[zi]
    local point, _, relPoint, x, y = self:GetPoint()
    z.point, z.relPoint, z.x, z.y = point, relPoint, x, y
  end)

  -- arrows inside the anchor, on its right (only while the zone is unlocked, like the anchor itself): one pixel per click
  local ARROWS = {
    { "Move 1 pixel left", -1, 0, 0, 1, 1, 1, 0, 0, 1, 0 },
    { "Move 1 pixel up", 0, 1, 0, 1, 1, 0 },
    { "Move 1 pixel down", 0, -1, 0, 1, 0, 1 },
    { "Move 1 pixel right", 1, 0, 1, 0, 0, 0, 1, 1, 0, 1 },
  }
  a.arrows = {}
  for i, def in ipairs(ARROWS) do
    local btn = CreateFrame("Button", nil, a)
    a.arrows[i] = btn
    btn:SetBackdrop({
      bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      edgeSize = 8,
      insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    btn:SetBackdropColor(0.08, 0.08, 0.1, 0.9)
    local tex = btn:CreateTexture(nil, "OVERLAY")
    tex:SetPoint("TOPLEFT", btn, "TOPLEFT", 3, -3)
    tex:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -3, 3)
    tex:SetTexture("Interface\\AddOns\\Cadence\\Media\\Textures\\CadenceArrow.tga")   -- a triangle that points down
    tex:SetVertexColor(0.85, 0.85, 0.85)
    if def[4] == 0 and def[5] == 1 and def[6] == 1 and def[7] == 0 and #def == 7 then
      tex:SetTexCoord(0, 1, 1, 0)                   -- up: the same triangle upside down
    elseif #def == 11 then
      tex:SetTexCoord(def[4], def[5], def[6], def[7], def[8], def[9], def[10], def[11])   -- left / right: turned a quarter
    end                                              -- down: as the file is
    btn:SetScript("OnEnter", function(self)
      tex:SetVertexColor(1, 0.82, 0)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(Cad.L(def[1]), 1, 1, 1)
      GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() tex:SetVertexColor(0.85, 0.85, 0.85); GameTooltip:Hide() end)
    btn:SetScript("OnClick", function() Cad:NudgeZone(zi, def[2], def[3]) end)
  end
  -- chained from the right edge: left, up, down, right (the sizes are set in ApplyAnchor)
  a.arrows[4]:SetPoint("RIGHT", a, "RIGHT", -3, 0)
  for i = 3, 1, -1 do a.arrows[i]:SetPoint("RIGHT", a.arrows[i + 1], "LEFT", -1, 0) end
  a.label:SetPoint("LEFT", a, "LEFT", 6, 0)
  a.label:SetPoint("RIGHT", a.arrows[1], "LEFT", -4, 0)

  anchors[zi] = a
  self:ApplyAnchor(zi)
  return a
end

-- Moves the zone by whole units of the screen (the arrows next to the anchor)
function Cad:NudgeZone(zi, dx, dy)
  local z = self.db.zones[zi]
  if not z then return end
  z.x, z.y = (z.x or 0) + dx, (z.y or 0) + dy
  self:ApplyAnchor(zi)
end

function Cad:ApplyAnchor(zi)
  local a = anchors[zi]
  if not a then return end
  local z = self.db.zones[zi]
  if not z then              -- zone deleted: its anchor goes away
    a:EnableMouse(false)
    a:Hide()
    return
  end
  if not a.moving then      -- while the user drags it, layout ticks must not snap it back
    a:ClearAllPoints()
    a:SetPoint(z.point, UIParent, z.relPoint, z.x, z.y)
  end
  a:SetWidth(z.width)
  a:SetHeight(z.height)
  -- the arrows fit inside the anchor (smaller when the bar is low or narrow)
  local sz = math.max(8, math.min(16, z.height - 4, math.floor((z.width - 12) / 4) - 1))
  for _, btn in ipairs(a.arrows or {}) do btn:SetWidth(sz); btn:SetHeight(sz) end
  a.label:SetText(format("Zone %d: %s", zi, z.name or ""))
  local show = z.enabled and not z.locked
  a:EnableMouse(show and true or false)
  if show then a:Show() else a:Hide() end
end

function Cad:CreateAnchors()
  for i = 1, #self.db.zones do self:CreateAnchor(i) end
end

---------------------------------------------------------------------
-- Bar widget
---------------------------------------------------------------------
-- Texture intensity: 100 = the texture as the file is. Below 100 a flat layer of the bar color is mixed over the fill
-- (0 = flat color); above 100 a black gradient darkens the texture's own shading (200 = twice the darkening).
local function TexProfile(path)
  path = tostring(path or "")
  if path:find("CadenceSoftLight", 1, true) then return 1, 0.843 end
  if path:find("CadenceSolid", 1, true) then return 0.843, 0.843 end
  return 1, 0.92
end

local function ApplyIntensity(sb)
  local t, k = sb.shade, sb.shadeK or 1
  if not t then return end
  if sb.noShade then t.mode = nil; t:Hide() return end   -- the bar of a dead player: plain texture, the intensity does not apply
  t:SetAllPoints(sb:GetStatusBarTexture())
  if k < 1 then
    local r, g, bl = sb:GetStatusBarColor()
    t:SetTexture(1, 1, 1, 1)
    t:SetVertexColor(r or 1, g or 1, bl or 1, 1 - k)
    t.mixA = 1 - k
    t.mode = "mix"
    t:Show()
  elseif k > 1 then
    local top, bot = TexProfile(sb.shadeTex)
    local function A(v) local f = (1 - k * (1 - v)) / v; if f < 0 then f = 0 end; return 1 - f end
    t:SetTexture(1, 1, 1, 1)
    t:SetGradientAlpha("VERTICAL", 0, 0, 0, A(bot), 0, 0, 0, A(top))
    t.mode = "dark"
    t:Show()
  else
    t.mode = nil
    t:Hide()
  end
end

local function SBC(sb, r, g, bl)
  sb:SetStatusBarColor(r, g, bl)
  local t = sb.shade
  if t and t.mode == "mix" then t:SetVertexColor(r, g, bl, t.mixA) end
end

local function CreateBar()
  local b = CreateFrame("Frame", nil, UIParent)

  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

  b.bar = CreateFrame("StatusBar", nil, b)
  b.bar:SetStatusBarTexture(BAR_TEXTURE)

  b.bg = b.bar:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints(b.bar)
  b.bg:SetTexture(0, 0, 0, 0.5)

  -- texture intensity layer over the fill (Bars > Appearance > Texture intensity), drawn above the fill and below the texts
  b.shade = b.bar:CreateTexture(nil, "OVERLAY")
  b.shade:SetTexture(1, 1, 1, 1)
  b.shade:SetAllPoints(b.bar:GetStatusBarTexture())
  b.shade:Hide()
  b.bar.shade = b.shade   -- ApplyIntensity / SBC read the layer from the status bar

  -- Clicks (whisper / raid announce) are handled in Core
  b:EnableMouse(true)
  b:SetScript("OnMouseUp", function(self, button) Cad:BarClicked(self, button) end)

  b.time = b.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.time:SetPoint("RIGHT", b.bar, "RIGHT", -4, 0)
  b.time:SetJustifyH("RIGHT")

  b.name = b.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.name:SetPoint("LEFT", b.bar, "LEFT", 4, 0)
  b.name:SetPoint("RIGHT", b.time, "LEFT", -4, 0)
  b.name:SetJustifyH("LEFT")

  -- Buff bar: sits on top of the cooldown bar while the spell's effect is active
  b.buff = CreateFrame("StatusBar", nil, b.bar)
  b.buff:SetAllPoints(b.bar)
  b.buff:SetFrameLevel(b.bar:GetFrameLevel() + 3)
  b.buff:SetStatusBarTexture(BAR_TEXTURE)
  b.buff.bg = b.buff:CreateTexture(nil, "BACKGROUND")
  b.buff.bg:SetAllPoints(b.buff)
  b.buff.bg:SetTexture(0.15, 0.08, 0, 0.9)
  b.buff.shade = b.buff:CreateTexture(nil, "OVERLAY")
  b.buff.shade:SetTexture(1, 1, 1, 1)
  b.buff.shade:SetAllPoints(b.buff:GetStatusBarTexture())
  b.buff.shade:Hide()
  -- bright gold outline around the whole bar (icon included): 4 thin textures in the OVERLAY layer of the effect bar, so they are drawn above its fill
  -- (the frame's own backdrop is always drawn under the fill)
  local function Line(p1, r1, p2, r2, w, h)
    local l = b.buff:CreateTexture(nil, "OVERLAY")
    l:SetTexture(1, 0.85, 0.2, 1)
    l:SetPoint(p1, b, r1, 0, 0)         -- the whole bar (icon + bar), not just the bar
    l:SetPoint(p2, b, r2, 0, 0)
    if w then l:SetWidth(w) end
    if h then l:SetHeight(h) end
    return l
  end
  b.buff.lines = {
    { Line("TOPLEFT", "TOPLEFT", "TOPRIGHT", "TOPRIGHT", nil, 1), "h" },
    { Line("BOTTOMLEFT", "BOTTOMLEFT", "BOTTOMRIGHT", "BOTTOMRIGHT", nil, 1), "h" },
    { Line("TOPLEFT", "TOPLEFT", "BOTTOMLEFT", "BOTTOMLEFT", 1, nil), "w" },
    { Line("TOPRIGHT", "TOPRIGHT", "BOTTOMRIGHT", "BOTTOMRIGHT", 1, nil), "w" },
  }
  b.buff.spark = b.buff:CreateTexture(nil, "OVERLAY")
  b.buff.spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
  b.buff.spark:SetBlendMode("ADD")
  b.buff.spark:SetWidth(18)
  b.buff.time = b.buff:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.buff.time:SetPoint("RIGHT", b.buff, "RIGHT", -4, 0)
  b.buff.time:SetJustifyH("RIGHT")
  b.buff.text = b.buff:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.buff.text:SetPoint("LEFT", b.buff, "LEFT", 4, 0)
  b.buff.text:SetPoint("RIGHT", b.buff.time, "LEFT", -4, 0)
  b.buff.text:SetJustifyH("LEFT")
  b.buff:Hide()

  -- thin border around the whole bar (icon + bar), above the cooldown bar but below the effect bar; optional (zone / Bars > Appearance: "border")
  b.border = CreateFrame("Frame", nil, b)
  b.border:SetAllPoints(b)
  b.border:SetFrameLevel(b.bar:GetFrameLevel() + 2)   -- below the effect bar (+3), which covers it
  b.border:EnableMouse(false)
  b.border:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
  b.border:SetBackdropBorderColor(0, 0, 0, 1)
  b.border:Hide()

  return b
end

-- Texture and font of the profile (names from LibSharedMedia). Cached per bar.
local function ApplyStyle(b)
  local db = Cad.db
  local zi = db.zones[b.zone] and b.zone or nil
  local src = zi and db.zones[zi] or db
  local tex, font = Cad:GetTexturePath(zi), Cad:GetFontPath(zi)
  local size, outline = src.fontSize, src.fontOutline
  local own = b.class and src["texInt_" .. b.class]
  local intensity = type(own) == "number" and own or src.texIntensity
  local key = tex .. "|" .. font .. "|" .. size .. "|" .. outline .. "|" .. tostring(src.border) .. "|" .. tostring(src.borderSize) .. "|" .. tostring(src.buffBorderSize) .. "|" .. tostring(src.buffBorder) .. "|" .. tostring(intensity) .. "|" .. tostring(src.texIntensity)
  if b.styleKey == key then return end
  b.styleKey = key

  local flags = (outline == "NONE") and "" or outline
  -- effect outline of the effect bar (optional, with its own thickness)
  local gw = src.buffBorderSize or 0.25
  for _, ln in ipairs(b.buff.lines) do
    if src.buffBorder == false then
      ln[1]:Hide()
    else
      if ln[2] == "h" then ln[1]:SetHeight(gw) else ln[1]:SetWidth(gw) end
      ln[1]:Show()
    end
  end
  if src.border then
    b.border:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = src.borderSize or 1 })
    b.border:SetBackdropBorderColor(0, 0, 0, 1)
    b.border:Show()
  else
    b.border:Hide()
  end
  b.bar:SetStatusBarTexture(tex)
  b.buff:SetStatusBarTexture(tex)
  -- the class value only changes the cooldown bar; the effect bar always follows the general intensity
  local k = (tonumber(intensity) or 100) / 100
  local kBuff = (tonumber(src.texIntensity) or 100) / 100
  b.bar.shadeK, b.buff.shadeK, b.bar.shadeTex, b.buff.shadeTex = k, kBuff, tex, tex
  ApplyIntensity(b.bar)
  ApplyIntensity(b.buff)
  b.time:SetFont(font, size, flags)
  b.name:SetFont(font, size, flags)
  b.buff.time:SetFont(font, size, flags)
  b.buff.text:SetFont(font, size, flags)
  -- the four texts of a bar: one line, centred on the bar. A long text must not wrap to a second line
  -- (it would move up/down and look misaligned between the cooldown bar and the effect bar).
  for _, fs in ipairs({ b.time, b.name, b.buff.time, b.buff.text }) do
    fs:SetHeight(size + 4)
    fs:SetJustifyV("MIDDLE")
  end
end

-- Size + icon side of this bar's zone.
local function ApplyBarSize(b)
  local z = Cad.db.zones[b.zone]
  local w, h = z.width, z.height

  b:SetWidth(w)
  b:SetHeight(h)

  b.icon:SetWidth(h)
  b.icon:SetHeight(h)
  b.icon:ClearAllPoints()
  b.bar:ClearAllPoints()

  if z.iconSide == "RIGHT" then
    b.icon:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    b.bar:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.bar:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMLEFT", -1, 0)
  else
    b.icon:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.bar:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 1, 0)
    b.bar:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
  end
end

local function SetBuffValue(b, rem, dur)
  b.buff:SetValue(rem)
  local w = b.buff:GetWidth() or 0
  b.buff.spark:SetHeight(b:GetHeight() * 2.2)
  b.buff.spark:ClearAllPoints()
  b.buff.spark:SetPoint("CENTER", b.buff, "LEFT", w * (rem / dur), 0)
end

-- Text of the effect bar from the zone's options: name, connector, target, each one optional and with a letter limit
local function Cut(s, max)
  if not s or max <= 0 then return s end
  local n, pos = 0, 1
  for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    n = n + 1
    if n > max then return strsub(s, 1, pos - 1) end
    pos = pos + #ch
  end
  return s
end

local function BuffText(info, z)
  local name = (z.txtName ~= false) and Cut(info.src, z.txtNameMax or 0) or nil
  local dst = (z.txtTarget ~= false) and info.dst and Cut(info.dst, z.txtTargetMax or 0) or nil
  if name and dst then
    if z.txtConnector ~= false then return name .. (z.txtSep or " > ") .. dst end
    return name .. " " .. dst
  end
  if name then return info.dst and name or info.src end   -- no target at all (a spell on yourself): the limit is for "Name > Target", the name is shown complete
  return dst or ""
end

-- Is the effect of this cooldown running? (a reset must not take the bar away while it is)
local function BuffHidden(id)
  local db = Cad.db
  if not db then return false end
  if db.effectBar == false then return true end   -- the effect bar is switched off for every cooldown
  local h = db.hideBuff
  return h and id and h[id] and true or false
end

local function BuffActive(key)
  local info = key and Cad.buff and Cad.buff[key]
  if info and BuffHidden(tonumber(key:match(":(%d+)$"))) then return false end
  return info and info.exp > GetTime() and true or false
end

-- The text of the bar: the player's name; while the cooldown runs it also shows who the spell was cast on ("Name > Target"),
-- with the same text options as the effect bar. Works without the effect bar (switched off or hidden for that spell).
local function NameText(b, zb)
  local lt = b.exp and Cad.db.showTarget ~= false and zb and Cad.lastTarget and Cad.lastTarget[b.cdKey]
  if lt then return BuffText({ src = b.player, dst = lt.dst }, zb) end
  return b.player or "?"
end

-- Buff bar on top of the cooldown bar ("Caster > Target"), if the effect is active.
-- While the effect lasts the icon keeps its colors; it only turns grey when the effect
-- is over and the spell is still on cooldown.
local function ApplyBuff(b)
  b.buffKey = nil   -- the driver rewrites the text on its next tick
  local zb = Cad.db.zones[b.zone]
  b.name:SetText(NameText(b, zb))
  b.buff:SetAlpha(((zb and zb.alphaBuff) or 100) / 100)
  local info = b.cdKey and Cad.buff and Cad.buff[b.cdKey]
  if info and BuffHidden(b.spellID) then info = nil end
  local rem = info and (info.exp - GetTime())
  local active = info and rem > 0
  if active then
    SBC(b.buff, 1, 0.65, 0.05)            -- gold / orange, stands out from class colors
    b.buff:SetMinMaxValues(0, info.dur)
    b.buff.text:SetText(zb and BuffText(info, zb) or (info.src or ""))
    b.buff.text:SetTextColor(1, 1, 1)
    b.buff.time:SetText(FormatTime(rem))
    b.buff.time:SetTextColor(1, 0.95, 0.5)
    b.buff:Show()
    SetBuffValue(b, rem, info.dur)
  else
    b.buff:Hide()
  end
  local window = Cad.threatWin and Cad.threatWin[b.cdKey]
  b.icon:SetDesaturated((b.exp and not active and not window) and true or false)
end

-- Visual state: READY (b.exp == nil) or ON COOLDOWN.
local function ApplyState(b)
  b.timeKey = nil
  local c = b.class and RAID_CLASS_COLORS[b.class]
  local r, g, bl = 0.6, 0.6, 0.6
  if c then r, g, bl = c.r, c.g, c.b end

  -- Unit state: dead -> dark muted red bar (the focus stays on the bars you can use; the texts keep their look, "Dead" in red), out of range -> dimmed
  local st = Cad.unitState and Cad.unitState[b.player]
  local dead = st and st.dead
  if dead then r, g, bl = 0.36, 0.05, 0.05 end
  b:SetAlpha((st and st.oor and Cad.db.dimRange) and 0.4 or 1)

  if b.exp then
    -- On cooldown: darker bar, grey icon, depleting
    if Cad.threatWin and Cad.threatWin[b.cdKey] and not dead then
      -- Misdirection / Tricks: the 30 s window before the effect, vivid violet (stands out from every class color)
      SBC(b.bar, 0.80, 0.20, 1.0)
      b.icon:SetDesaturated(false)
    else
      SBC(b.bar, r * 0.5, g * 0.5, bl * 0.5)
      b.icon:SetDesaturated(true)
    end
    b.bar:SetMinMaxValues(0, b.dur)
    local rem = b.exp - GetTime()
    b.bar:SetValue(rem)
    b.time:SetText(FormatTime(rem))
    b.time:SetTextColor(1, 1, 1)
  else
    -- Ready: full bar, full color
    SBC(b.bar, r, g, bl)
    b.icon:SetDesaturated(false)
    b.bar:SetMinMaxValues(0, 1)
    b.bar:SetValue(1)
    if dead then
      b.time:SetText("Dead")
      b.time:SetTextColor(1, 0.2, 0.2)
    else
      b.time:SetText("R")
      b.time:SetTextColor(0.2, 1, 0.2)
    end
  end
  -- opacity of the bar by state (the effect bar has its own, see ApplyBuff)
  local z = Cad.db.zones[b.zone]
  local pct = z and (b.exp and z.alphaCD or z.alphaReady) or 100
  local a = pct / 100
  b.icon:SetAlpha(a)
  b.bar:GetStatusBarTexture():SetAlpha(a)
  b.bg:SetAlpha(a)
  b.time:SetAlpha(a)
  b.name:SetAlpha(a)
  -- a dead player's bar does not get the texture intensity (plain texture); it comes back when he is alive again
  local noShade = dead and true or nil
  if b.bar.noShade ~= noShade then b.bar.noShade = noShade; ApplyIntensity(b.bar) end
  ApplyBuff(b)
end

-- Bar #1 sits on the zone's anchor; the rest follow in the growth direction.
local function PlaceBar(b, index)
  local z = Cad.db.zones[b.zone]
  local stepY = z.height + z.spacing
  local stepX = z.width + z.spacing
  local n = index - 1
  -- fill a column of maxRows bars (down or up), then start the next column (right or left)
  local vdir, hdir = string.match(z.growth, "^(%u+)_(%u+)$")
  local rows = (z.maxRows and z.maxRows > 0) and z.maxRows or 100000
  local col, row = floor(n / rows), n % rows
  local y = (vdir == "UP") and row * stepY or -row * stepY
  local x = (hdir == "LEFT") and -col * stepX or col * stepX

  b:ClearAllPoints()
  b:SetPoint("TOPLEFT", anchors[b.zone], "TOPLEFT", x, y)
end

-- Same spell together, then by player name: the order never depends on the cooldown state.
local function SortFn(a, b)
  if a.spellIndex ~= b.spellIndex then return a.spellIndex < b.spellIndex end
  if a.sortName ~= b.sortName then return a.sortName < b.sortName end
  return (a.fk or "") < (b.fk or "")
end

local function LayoutZone(zi)
  if not anchors[zi] then return end
  Cad:ApplyAnchor(zi)
  local list = lists[zi]
  table.sort(list, SortFn)
  for i, b in ipairs(list) do
    ApplyBarSize(b)
    PlaceBar(b, i)
  end
end

-- zi = one zone, nil = all zones
function Cad:RefreshLayout(zi)
  if zi then
    LayoutZone(zi)
  else
    for i = 1, MAX do LayoutZone(i) end
  end
end

local function Release(b)
  byKey[b.fk] = nil
  local list = lists[b.zone]
  for i = 1, #list do
    if list[i] == b then table.remove(list, i) break end
  end
  b.fk = nil
  b.exp = nil
  b.buff:Hide()
  b:Hide()
  pool[#pool + 1] = b
end

---------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------
-- zi: zone. key: unique id inside the zone ("Name:spellID"); exp: expiration (GetTime) or nil if READY.
-- defer = true skips the relayout (caller must call RefreshLayout).
-- Returns the full key (used by SyncRoster to know which bars are wanted).
function Cad:SetBar(zi, key, name, class, spellID, dur, exp, spellIndex, defer)
  local z = self.db.zones[zi]
  local fk = zi .. "|" .. key
  if not anchors[zi] then self:CreateAnchor(zi) end

  if exp and exp <= GetTime() then exp = nil end

  -- Ready bars can be turned off per zone
  if not exp and not z.showReady and not BuffActive(key) then
    self:RemoveBar(fk)
    if not defer then self:RefreshLayout(zi) end
    return fk
  end

  local b = byKey[fk]
  if not b then
    b = table.remove(pool) or CreateBar()
    b.fk = fk
    b.zone = zi
    byKey[fk] = b
    local list = lists[zi]
    list[#list + 1] = b
  end

  b.class = class
  ApplyStyle(b)
  b.cdKey = key
  b.spellID = spellID
  b.exp = exp
  b.dur = dur
  b.class = class
  b.spellIndex = spellIndex or 999
  b.sortName = name or ""
  b.player = name
  b.name:SetText(name or "?")
  b.icon:SetTexture(select(3, GetSpellInfo(spellID)))

  ApplyState(b)
  b:Show()
  if not defer then self:RefreshLayout(zi) end
  return fk
end

-- A buff of this cooldown started / ended: update every bar of that cooldown.
function Cad:RefreshBuff(key)
  self:Notify(key)   -- every change of an effect goes through here
  for zi = 1, MAX do
    local list = lists[zi]
    for i = 1, #list do
      if list[i].cdKey == key then ApplyBuff(list[i]) end
    end
  end
end

function Cad:BuffShown(id)
  return not (Cad.db.hideBuff and Cad.db.hideBuff[id])
end

function Cad:SetBuffShown(id, shown)
  if not id then return end
  Cad.db.hideBuff = Cad.db.hideBuff or {}
  Cad.db.hideBuff[id] = (not shown) or nil
  Cad:RefreshBuffVisibility()
  if Cad.UI then Cad.UI.RefreshAll() end
end

-- The effect bar is switched on / off for every cooldown (Quick setup, Bars > Appearance > Effect bar)
function Cad:SetEffectBar(on)
  Cad.db.effectBar = on and true or false
  Cad:RefreshBuffVisibility()
  if Cad.UI then Cad.UI.RefreshAll() end
end

-- "Show the target during the cooldown" (Quick setup, Bars > Appearance > Effect bar)
function Cad:SetShowTarget(on)
  Cad.db.showTarget = on and true or false
  Cad:RefreshBuffVisibility()
  if Cad.UI then Cad.UI.RefreshAll() end
end

-- The "effect bar" setting of a spell changed: apply it to the bars that exist now
function Cad:RefreshBuffVisibility()
  for zi = 1, MAX do
    local list = lists[zi]
    local changed = false
    for i = #list, 1, -1 do
      local b = list[i]
      ApplyBuff(b)
      if not b.exp and not BuffActive(b.cdKey) and not Cad.db.zones[zi].showReady then
        Release(b); changed = true
      end
    end
    if changed then LayoutZone(zi) end
  end
end

-- The texture / font / size changed: restyle every bar (unused ones are restyled when they come back)
function Cad:RefreshStyle()
  for _, b in ipairs(pool) do b.styleKey = nil end
  for zi = 1, MAX do
    local list = lists[zi]
    for i = 1, #list do
      list[i].styleKey = nil
      ApplyStyle(list[i])
      ApplyState(list[i])   -- the status bar color has to be set again
    end
  end
end

function Cad:RemoveBar(fk)
  local b = byKey[fk]
  if b then Release(b) end
end

-- Re-apply dead / range look to the bars of one player (nil = all bars)
function Cad:RefreshPlayerBars(name)
  for zi = 1, MAX do
    local list = lists[zi]
    for i = 1, #list do
      local b = list[i]
      if not name or b.player == name then ApplyState(b) end
    end
  end
end

-- Bars of a zone that belong to real players (test bars not counted)
function Cad:CountRealBars(zi)
  local n = 0
  for _, b in ipairs(lists[zi] or {}) do
    if not (b.cdKey and strfind(b.cdKey, "^TEST:")) then n = n + 1 end
  end
  return n
end

function Cad:GetBarKeys()
  local keys = {}
  for zi = 1, MAX do
    local list = lists[zi]
    for i = 1, #list do keys[#keys + 1] = list[i].fk end
  end
  return keys
end

function Cad:ClearBars()
  for zi = 1, MAX do
    local list = lists[zi]
    for i = #list, 1, -1 do Release(list[i]) end
  end
end

---------------------------------------------------------------------
-- Update driver
---------------------------------------------------------------------
local driver = CreateFrame("Frame")
local acc = 0
driver:SetScript("OnUpdate", function(_, elapsed)
  acc = acc + elapsed
  if acc < 0.05 then return end
  acc = 0
  if not Cad.db then return end

  local now = GetTime()
  for zi = 1, MAX do
    local list = lists[zi]
    local changed = false
    for i = #list, 1, -1 do
      local b = list[i]
      if b.buff:IsShown() then
        local info = Cad.buff[b.cdKey]
        local brem = info and (info.exp - now)
        if brem and brem > 0 then
          SetBuffValue(b, brem, info.dur)
          local k = TimeKey(brem)
          if k ~= b.buffKey then b.buffKey = k; b.buff.time:SetText(FormatTime(brem)) end
        else
          Cad.buff[b.cdKey] = nil
          ApplyBuff(b)      -- hides the buff bar and greys the icon
          if not b.exp and not Cad.db.zones[zi].showReady then   -- it only stayed for the effect (after a reset)
            Release(b)
            changed = true
          end
        end
      end
      if b.exp then
        local rem = b.exp - now
        if rem <= 0 then
          -- Cooldown finished: back to READY
          Cad:ClearCD(b.cdKey)
          b.exp = nil
          if Cad.db.zones[zi].showReady or BuffActive(b.cdKey) then ApplyState(b) else Release(b) end
          changed = true
        else
          b.bar:SetValue(rem)
          local k = TimeKey(rem)
          if k ~= b.timeKey then b.timeKey = k; b.time:SetText(FormatTime(rem)) end
        end
      end
    end
    if changed then LayoutZone(zi) end
  end
end)
