-- UI.lua
-- Small widget kit with a flat dark look (WeakAuras-like). No Blizzard templates, no libraries.
-- Everything here is generic; the windows are built in Config.lua / ConfigPages.lua.
local _, Cad = ...

local UI = {}
Cad.UI = UI

local floor, max, min = math.floor, math.max, math.min
local L = Cad.L          -- translation of the texts of the window (Locales.lua); a text without translation stays as it is
local format = string.format

local FLAT = "Interface\\Buttons\\WHITE8X8"
UI.FLAT = FLAT

UI.C = {
  bg     = { 0.06, 0.06, 0.07, 0.98 },
  panel  = { 0.11, 0.11, 0.12, 1 },
  panel2 = { 0.15, 0.15, 0.17, 1 },
  field  = { 0.04, 0.04, 0.05, 1 },
  border = { 0.28, 0.28, 0.31, 1 },
  hover  = { 0.22, 0.22, 0.25, 1 },
  gold   = { 1, 0.82, 0, 1 },
  text   = { 0.92, 0.92, 0.92, 1 },
  dim    = { 0.55, 0.55, 0.58, 1 },
  good   = { 0.3, 1, 0.3, 1 },
  bad    = { 1, 0.4, 0.3, 1 },
}
local C = UI.C

local BACKDROP = {
  bgFile = FLAT, edgeFile = FLAT, edgeSize = 1,
  insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

function UI.Flat(f, bg, border)
  f:SetBackdrop(BACKDROP)
  f:SetBackdropColor(unpack(bg or C.panel))
  f:SetBackdropBorderColor(unpack(border or C.border))
end

---------------------------------------------------------------------
-- Window font: own font objects (the Blizzard ones are never touched). Every text of the window uses
-- them, so changing the font or the size updates all of it at once.
---------------------------------------------------------------------
local FONT_DEFS = {   -- Blizzard object -> { own object, size offset, color }
  GameFontNormal         = { "CadenceFontNormal", 0, { 1, 0.82, 0 } },
  GameFontHighlight      = { "CadenceFontHighlight", 0, { 1, 1, 1 } },
  GameFontHighlightSmall = { "CadenceFontHighlightSmall", -2, { 1, 1, 1 } },
  GameFontNormalSmall    = { "CadenceFontNormalSmall", -2, { 1, 0.82, 0 } },
  GameFontNormalLarge    = { "CadenceFontNormalLarge", 4, { 1, 0.82, 0 } },
}
local fontObjs, fontListeners = {}, {}
for blizz, d in pairs(FONT_DEFS) do
  local f = CreateFont(d[1])
  f:SetFont(STANDARD_TEXT_FONT, 12 + d[2], "")
  f:SetTextColor(d[3][1], d[3][2], d[3][3])
  fontObjs[blizz] = f
end

UI.MIN_FONT_SIZE, UI.MAX_FONT_SIZE = 9, 15

-- name of our font object for a Blizzard one (other names pass through)
function UI.FontName(name)
  local d = FONT_DEFS[name]
  return d and d[1] or name
end

function UI.FontObject(name)
  return fontObjs[name] or _G[name]
end

function UI.GetFont()
  local ui = Cad.root and Cad.root.ui
  return (ui and type(ui.font) == "string" and ui.font) or "Friz Quadrata TT"
end

function UI.GetFontSize()
  local ui = Cad.root and Cad.root.ui
  local n = ui and tonumber(ui.fontSize) or 12
  return math.max(UI.MIN_FONT_SIZE, math.min(UI.MAX_FONT_SIZE, math.floor(n + 0.5)))
end

-- Applies the saved font and size (per account, Cad.root.ui)
function UI.ApplyFont()
  local path = (Cad.LSM and Cad.LSM:Fetch("font", UI.GetFont())) or STANDARD_TEXT_FONT
  local size = UI.GetFontSize()
  for blizz, d in pairs(FONT_DEFS) do
    if not fontObjs[blizz]:SetFont(path, size + d[2], "") then
      fontObjs[blizz]:SetFont(STANDARD_TEXT_FONT, size + d[2], "")
    end
  end
  for _, fn in ipairs(fontListeners) do fn() end
end

function UI.SetFont(name, size)
  Cad.root.ui = Cad.root.ui or {}
  Cad.root.ui.font = name
  Cad.root.ui.fontSize = size
  UI.ApplyFont()
end

---------------------------------------------------------------------
-- Refreshers: every bound widget registers a function that re-reads its value
---------------------------------------------------------------------
local refreshers = {}

function UI.OnRefresh(fn)
  refreshers[#refreshers + 1] = fn
end

function UI.RefreshAll()
  for i = 1, #refreshers do refreshers[i]() end
end

---------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------
-- Spell tooltip of the client over an icon. One small frame per icon, made once with the row; it only works
-- on OnEnter / OnLeave (no OnUpdate). Set hit.spellID (nil = no tooltip).
function UI.IconTip(row, icon)
  local hit = CreateFrame("Frame", nil, row)
  hit:SetAllPoints(icon)
  hit:EnableMouse(true)
  hit:SetScript("OnEnter", function(self)
    local id = self.spellID
    if not (id and GetSpellInfo(id)) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("spell:" .. id)
    GameTooltip:Show()
  end)
  hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return hit
end

function UI.FormatDur(d)
  d = floor((d or 0) + 0.5)
  if d >= 60 then return format("%d:%02d", floor(d / 60), d % 60) end
  return format("%ds", d)
end

function UI.ClassLabel(class)
  if not class then return "?" end
  return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class
end

function UI.Cut(text, n)
  text = text or ""
  if #text > n then return strsub(text, 1, n - 2) .. ".." end
  return text
end

-- Font string. font = font object name, color = one of UI.C or nil
function UI.Text(parent, text, font, color)
  local fs = parent:CreateFontString(nil, "OVERLAY", UI.FontName(font or "GameFontHighlight"))
  fs:SetJustifyH("LEFT")
  if color then fs:SetTextColor(color[1], color[2], color[3]) end
  if text then fs:SetText(L(text)) end
  return fs
end

function UI.Place(w, parent, x, y)
  w:ClearAllPoints()
  w:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  return w
end

-- Label vertically centred on a control that starts at y and is h tall (22 by default):
-- it stays aligned with the control whatever the font size of the window is
function UI.Label(parent, text, x, y, h, font, color)
  local fs = UI.Text(parent, text, font, color)
  fs:SetPoint("LEFT", parent, "TOPLEFT", x, y - (h or 22) / 2)
  return fs
end

-- Section title (gold) with a thin line under it that runs to the right edge
function UI.Section(parent, text, x, y)
  local fs = UI.Text(parent, text, "GameFontNormal")
  fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  local line = parent:CreateTexture(nil, "ARTWORK")
  line:SetTexture(FLAT)
  line:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.3)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 18)
  line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -10, y - 18)
  return fs
end

-- Place + stretch: the width follows the parent (clamped), for edits, sliders, pickers, hints
function UI.Fit(w, parent, x, y, margin, minW, maxW)
  UI.Place(w, parent, x, y)
  local function apply()
    local pw = parent:GetWidth() or 0
    w:SetWidth(max(minW or 40, min(maxW or 9999, pw - x - (margin or 10))))
  end
  if not parent.fits then
    parent.fits = {}
    parent:HookScript("OnSizeChanged", function(self)
      for _, fn in ipairs(self.fits) do fn() end
    end)
  end
  parent.fits[#parent.fits + 1] = apply
  apply()
  return w
end

function UI.Tip(frame, text)
  frame:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(L(text), 1, 1, 1, 1, 1)
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- A small "?" that explains something when the mouse is over it. lines = { "text", ... } (each one a wrapped line)
function UI.Help(parent, title, lines)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(18, 18)
  f:EnableMouse(true)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  bg:SetTexture(UI.FLAT)
  bg:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.18)
  local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  t:SetPoint("CENTER", f, "CENTER", 0, 0)
  t:SetText("?")
  f:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L(title), C.gold[1], C.gold[2], C.gold[3])
    for _, line in ipairs(lines) do GameTooltip:AddLine(L(line), 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return f
end

---------------------------------------------------------------------
-- Button
---------------------------------------------------------------------
local function ButtonRest(b)
  b:SetBackdropColor(unpack(b.baseBg or C.panel))
  b:SetBackdropBorderColor(unpack(b.baseBorder or C.border))
end

function UI.Button(parent, label, w, h, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetWidth(w)
  b:SetHeight(h or 22)
  UI.Flat(b, C.panel, C.border)
  b.text = b:CreateFontString(nil, "OVERLAY", UI.FontName("GameFontHighlight"))
  b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
  b.text:SetText(L(label or ""))
  -- never narrower than its text (translations are longer): the given width is the minimum
  b.minW = w
  local function GrowToText()
    local need = (b.text:GetStringWidth() or 0) + 20
    b:SetWidth(need > b.minW and math.ceil(need) or b.minW)
  end
  GrowToText()
  b.GrowToText = GrowToText
  fontListeners[#fontListeners + 1] = GrowToText
  b:SetScript("OnEnter", function(self)
    self:SetBackdropColor(unpack(C.hover))
    self:SetBackdropBorderColor(unpack(C.gold))
  end)
  b:SetScript("OnLeave", ButtonRest)
  b:SetScript("OnClick", function(self, ...) if onClick then onClick(self, ...) end end)
  function b:SetLabel(t) self.text:SetText(L(t)); GrowToText() end
  -- "active" look (toggles, selected options)
  function b:SetActive(on)
    if on then
      self.baseBg, self.baseBorder = { 0.30, 0.24, 0.04, 1 }, C.gold
      self.text:SetTextColor(1, 0.82, 0)
    else
      self.baseBg, self.baseBorder = nil, nil
      self.text:SetTextColor(0.92, 0.92, 0.92)
    end
    ButtonRest(self)
  end
  return b
end

---------------------------------------------------------------------
-- Check box (raw) and labelled check bound to a setting
---------------------------------------------------------------------
function UI.CheckBox(parent, size, onToggle)
  local b = CreateFrame("Button", nil, parent)
  b:SetWidth(size or 16)
  b:SetHeight(size or 16)
  UI.Flat(b, C.field, C.border)
  b.mark = b:CreateTexture(nil, "OVERLAY")
  b.mark:SetTexture(FLAT)
  b.mark:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3)
  b.mark:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
  b.mark:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 1)
  b.mark:Hide()
  b.checked = false
  function b:SetChecked(v)
    self.checked = v and true or false
    if self.checked then self.mark:Show() else self.mark:Hide() end
  end
  b:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(unpack(C.gold)) end)
  b:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(unpack(C.border)) end)
  b:SetScript("OnClick", function(self)
    self:SetChecked(not self.checked)
    if onToggle then onToggle(self.checked) end
  end)
  return b
end

function UI.Check(parent, label, get, set)
  local b = UI.CheckBox(parent, 16, function(v) set(v) end)
  b.label = UI.Text(parent, label)
  b.label:SetPoint("LEFT", b, "RIGHT", 6, 0)
  local function Hit() b:SetHitRectInsets(0, -(b.label:GetStringWidth() + 8), 0, 0) end
  Hit()
  fontListeners[#fontListeners + 1] = Hit
  UI.OnRefresh(function() b:SetChecked(get()) end)
  return b
end

---------------------------------------------------------------------
-- Slider with label and value
---------------------------------------------------------------------
function UI.Slider(parent, label, get, set, minV, maxV, step, width)
  local f = CreateFrame("Frame", nil, parent)
  f:SetWidth(width or 300)
  f:SetHeight(36)

  local lab = UI.Text(f, label)
  lab:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
  lab:SetPoint("TOPRIGHT", f, "TOPRIGHT", -40, 0)   -- never runs over the value; one line (cut if it does not fit)
  lab:SetHeight(16)
  local val = UI.Text(f, "", "GameFontNormal")
  val:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
  val:SetJustifyH("RIGHT")

  local s = CreateFrame("Slider", nil, f)
  s:SetOrientation("HORIZONTAL")
  s:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -20)
  s:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -20)
  s:SetHeight(14)
  local track = s:CreateTexture(nil, "BACKGROUND")
  track:SetTexture(FLAT)
  track:SetVertexColor(0.22, 0.22, 0.25, 1)
  track:SetPoint("LEFT", s, "LEFT", 0, 0)
  track:SetPoint("RIGHT", s, "RIGHT", 0, 0)
  track:SetHeight(4)
  -- filled part of the track (from the left to the thumb)
  local fill = s:CreateTexture(nil, "BORDER")
  fill:SetTexture(FLAT)
  fill:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.5)
  fill:SetPoint("LEFT", s, "LEFT", 0, 0)
  fill:SetHeight(4)
  s:SetThumbTexture(FLAT)
  local thumb = s:GetThumbTexture()
  thumb:SetWidth(8)
  thumb:SetHeight(14)
  thumb:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 1)
  s:SetMinMaxValues(minV, maxV)
  s:SetValueStep(step)

  local function UpdateFill(value)
    local w = s:GetWidth() or 0
    if maxV > minV and w > 0 then
      fill:SetWidth(max(1, w * (min(max(value, minV), maxV) - minV) / (maxV - minV)))
    else
      fill:SetWidth(1)
    end
  end
  s:SetScript("OnSizeChanged", function(self) UpdateFill(get() or minV) end)

  s:SetScript("OnValueChanged", function(self, value)
    value = floor(value / step + 0.5) * step
    val:SetText(tostring(value))
    UpdateFill(value)
    if self.refreshing then return end
    if get() ~= value then set(value) end
  end)

  UI.OnRefresh(function()
    s.refreshing = true
    s:SetValue(get())
    s.refreshing = false
    val:SetText(tostring(get()))
    UpdateFill(get() or minV)
  end)
  f.slider = s
  f.label = lab
  return f
end

---------------------------------------------------------------------
-- Edit boxes
---------------------------------------------------------------------
function UI.Edit(parent, w, maxLetters)
  local e = CreateFrame("EditBox", nil, parent)
  e:SetWidth(w)
  e:SetHeight(22)
  UI.Flat(e, C.field, C.border)
  e:SetFontObject(UI.FontObject("GameFontHighlight"))
  e:SetTextInsets(6, 6, 0, 0)
  e:SetAutoFocus(false)
  e:SetMaxLetters(maxLetters or 24)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(unpack(C.gold)) end)
  e:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(unpack(C.border)) end)
  return e
end

-- Edit box tied to a setting
function UI.BoundEdit(parent, w, get, set, maxLetters)
  local e = UI.Edit(parent, w, maxLetters)
  e:SetScript("OnEnterPressed", function(self) set(self:GetText()); self:ClearFocus() end)
  e:HookScript("OnEditFocusLost", function(self) set(self:GetText()) end)
  e:HookScript("OnEscapePressed", function(self) self:SetText(get() or "") end)
  UI.OnRefresh(function() e:SetText(get() or "") end)
  return e
end

---------------------------------------------------------------------
-- Drop-down choice (value <-> label) and radio row (one active)
---------------------------------------------------------------------
-- options = { { value, label }, ... }; get() returns a value, set(value) receives the chosen value
function UI.Choice(parent, w, options, get, set)
  local labels, byLabel, byValue = {}, {}, {}
  for i, opt in ipairs(options) do
    labels[i] = L(opt[2])          -- the value stays in English; only the text that is shown changes
    byLabel[labels[i]] = opt[1]
    byValue[opt[1]] = labels[i]
  end
  return UI.Picker(parent, w, function() return labels end,
    function() return byValue[get()] or labels[1] end,
    function(label) set(byLabel[label]) end)
end

-- options = { { value, label }, ... }
function UI.Radio(parent, options, get, set, itemW)
  local f = CreateFrame("Frame", nil, parent)
  itemW = itemW or 72
  f:SetWidth(#options * (itemW + 4))
  f:SetHeight(22)
  local buttons = {}
  for i, opt in ipairs(options) do
    local b = UI.Button(f, opt[2], itemW, 22, function(self)
      set(opt[1])
      for _, o in ipairs(buttons) do o:SetActive(o.value == get()) end
    end)
    b.value = opt[1]
    b:SetPoint("TOPLEFT", f, "TOPLEFT", (i - 1) * (itemW + 4), 0)
    buttons[i] = b
  end
  UI.OnRefresh(function()
    for _, b in ipairs(buttons) do b:SetActive(b.value == get()) end
  end)
  return f
end

---------------------------------------------------------------------
-- Scroll area with a thin scroll bar. `holder` is a frame sized by the caller.
-- Returns s with: s.child (put the content there), s:SetContentHeight(h), s:ScrollTop()
---------------------------------------------------------------------
function UI.Scroll(holder)
  local s = {}
  local sf = CreateFrame("ScrollFrame", nil, holder)
  sf:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
  sf:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -10, 0)
  local child = CreateFrame("Frame", nil, sf)
  child:SetWidth(10)
  child:SetHeight(10)
  sf:SetScrollChild(child)

  local bar = CreateFrame("Slider", nil, holder)
  bar:SetOrientation("VERTICAL")
  bar:SetWidth(6)
  bar:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
  bar:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)
  local track = bar:CreateTexture(nil, "BACKGROUND")
  track:SetTexture(FLAT)
  track:SetVertexColor(0.14, 0.14, 0.16, 1)
  track:SetAllPoints(bar)
  bar:SetThumbTexture(FLAT)
  local thumb = bar:GetThumbTexture()
  thumb:SetWidth(6)
  thumb:SetHeight(36)
  thumb:SetVertexColor(0.45, 0.45, 0.5, 1)
  bar:SetMinMaxValues(0, 0)
  bar:SetValueStep(1)
  bar:SetValue(0)

  -- horizontal bar: only when the content has a minimum width (s.minWidth) wider than the area
  local hbar = CreateFrame("Slider", nil, holder)
  hbar:SetOrientation("HORIZONTAL")
  hbar:SetHeight(6)
  hbar:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, 0)
  hbar:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -10, 0)
  local htrack = hbar:CreateTexture(nil, "BACKGROUND")
  htrack:SetTexture(FLAT)
  htrack:SetVertexColor(0.14, 0.14, 0.16, 1)
  htrack:SetAllPoints(hbar)
  hbar:SetThumbTexture(FLAT)
  local hthumb = hbar:GetThumbTexture()
  hthumb:SetWidth(36)
  hthumb:SetHeight(6)
  hthumb:SetVertexColor(0.45, 0.45, 0.5, 1)
  hbar:SetMinMaxValues(0, 0)
  hbar:SetValueStep(1)
  hbar:SetValue(0)
  hbar:Hide()
  hbar:SetFrameLevel(holder:GetFrameLevel() + 10)
  hbar:SetScript("OnValueChanged", function(self, v)
    sf:SetHorizontalScroll(v)
    if s.afterUpdate then s.afterUpdate() end
  end)

  local function Update()
    local sfw = sf:GetWidth() or 0
    local minW = s.minWidth or 0
    child:SetWidth(max(sfw, minW, 10))
    local hrange = max(0, floor(minW - sfw + 0.5))
    hbar:SetMinMaxValues(0, hrange)
    if hbar:GetValue() > hrange then hbar:SetValue(hrange) end
    if hrange <= 0 then hbar:Hide() else hbar:Show() end
    local range = max(0, floor(child:GetHeight() - sf:GetHeight() + 0.5))
    bar:SetMinMaxValues(0, range)
    if bar:GetValue() > range then bar:SetValue(range) end
    if range <= 0 then bar:Hide() else bar:Show() end
    if s.afterUpdate then s.afterUpdate() end   -- e.g. a fixed header that follows the horizontal scroll
  end

  bar:SetScript("OnValueChanged", function(self, v)
    sf:SetVerticalScroll(v)
    if s.onScroll then s.onScroll() end   -- e.g. a long list that only keeps the visible rows shown
  end)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, delta) bar:SetValue(bar:GetValue() - delta * 40) end)
  sf:SetScript("OnSizeChanged", function() Update() end)
  holder:HookScript("OnShow", Update)

  s.sf, s.child, s.bar, s.Update = sf, child, bar, Update
  function s:SetContentHeight(h)
    child:SetHeight(max(h, 1))
    Update()
  end
  function s:ScrollTop()
    sf:SetVerticalScroll(0)
    bar:SetValue(0)
  end
  return s
end

---------------------------------------------------------------------
-- Drop-down list (one shared popup). items = array of strings.
-- decorate(row, item) can style the row (texture / font preview).
---------------------------------------------------------------------
local ROW_H, VISIBLE = 20, 12   -- VISIBLE = rows shown at once (fonts, textures, sounds...); longer lists scroll
local popup, catcher

-- The list does not use a ScrollFrame: only VISIBLE rows exist and they are filled from p.items starting at p.offset.
-- The mouse wheel (on the popup and on every row) and the thin bar change the offset.
local function FillRows()
  local p = popup
  local n = #p.items
  for i = 1, VISIBLE do
    local row = p.rows[i]
    local item = p.items[p.offset + i]
    if not item then
      row:Hide()
    else
      row.item = item
      row.bg:SetTexture(nil)
      row.iconPath = nil
      row.onPlay = nil
      -- always start from the normal font: the rows are shared with the other lists (a font preview must not leak)
      local f, sz, fl = UI.FontObject("GameFontHighlight"):GetFont()
      row.text:SetFont(f, sz, fl)
      if p.decorate then p.decorate(row, item) end
      if row.onPlay then row.play:Show() else row.play:Hide() end
      row.text:ClearAllPoints()
      if row.iconPath then
        row.icon:SetTexture(row.iconPath)
        row.icon:Show()
        row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
      else
        row.icon:Hide()
        row.text:SetPoint("LEFT", row, "LEFT", 6, 0)
      end
      if row.onPlay then row.text:SetPoint("RIGHT", row, "RIGHT", -26, 0) else row.text:SetPoint("RIGHT", row, "RIGHT", -6, 0) end
      if item == p.current then
        row.text:SetText("|cffffd100" .. item .. "|r")
      else
        row.text:SetText(item)
      end
      row:Show()
    end
  end
end

local function SetOffset(v)
  local p = popup
  local maxOff = max(0, #p.items - VISIBLE)
  v = max(0, min(maxOff, floor(v + 0.5)))
  if v ~= p.offset then
    p.offset = v
    FillRows()
  end
  if p.bar:GetValue() ~= v then p.bar:SetValue(v) end
end

local function BuildPopup()
  catcher = CreateFrame("Button", nil, UIParent)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("FULLSCREEN_DIALOG")
  catcher:Hide()

  popup = CreateFrame("Frame", nil, UIParent)
  popup:SetFrameStrata("FULLSCREEN_DIALOG")
  popup:SetFrameLevel(catcher:GetFrameLevel() + 5)
  popup:EnableMouse(true)
  popup:SetClampedToScreen(true)
  UI.Flat(popup, C.field, C.gold)
  popup:Hide()
  popup.items, popup.offset, popup.rows = {}, 0, {}

  local function Wheel(self, delta) SetOffset(popup.offset - delta * 2) end
  popup:EnableMouseWheel(true)
  popup:SetScript("OnMouseWheel", Wheel)

  local bar = CreateFrame("Slider", nil, popup)
  bar:SetOrientation("VERTICAL")
  bar:SetWidth(6)
  bar:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -2, -2)
  bar:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -2, 2)
  local track = bar:CreateTexture(nil, "BACKGROUND")
  track:SetTexture(FLAT)
  track:SetVertexColor(0.14, 0.14, 0.16, 1)
  track:SetAllPoints(bar)
  bar:SetThumbTexture(FLAT)
  local thumb = bar:GetThumbTexture()
  thumb:SetWidth(6)
  thumb:SetHeight(30)
  thumb:SetVertexColor(0.45, 0.45, 0.5, 1)
  bar:SetMinMaxValues(0, 0)
  bar:SetValueStep(1)
  bar:SetValue(0)
  bar:EnableMouseWheel(true)
  bar:SetScript("OnMouseWheel", Wheel)
  -- the thumb of a vertical slider goes from top (min) to bottom (max): the value is the offset as it is
  bar:SetScript("OnValueChanged", function(self, v) SetOffset(v) end)
  bar:Hide()
  popup.bar = bar

  for i = 1, VISIBLE do
    local row = CreateFrame("Button", nil, popup)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", popup, "TOPLEFT", 2, -2 - (i - 1) * ROW_H)
    row:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -2, -2 - (i - 1) * ROW_H)
    row.rightGap = 0
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", Wheel)
    row:SetHighlightTexture(FLAT)
    row:GetHighlightTexture():SetVertexColor(1, 0.82, 0, 0.18)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetPoint("TOPLEFT", row, "TOPLEFT", 1, -1)
    row.bg:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -1, 1)
    row.icon = row:CreateTexture(nil, "ARTWORK")   -- optional: decorate sets row.iconPath
    row.icon:SetWidth(16)
    row.icon:SetHeight(16)
    row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.text = row:CreateFontString(nil, "OVERLAY", UI.FontName("GameFontHighlight"))
    row.text:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.text:SetJustifyH("LEFT")
    -- optional "play" button at the right: decorate sets row.onPlay(item) (used by the sound lists)
    row.play = CreateFrame("Button", nil, row)
    row.play:SetSize(18, 18)
    row.play:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.play:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
    row.play:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Down")
    row.play:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    row.play:EnableMouseWheel(true)
    row.play:SetScript("OnMouseWheel", Wheel)
    row.play:SetScript("OnClick", function(self) if row.onPlay then row.onPlay(row.item) end end)
    row.play:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(L("Play"))
      GameTooltip:Show()
    end)
    row.play:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", function(self)
      local cb = popup.onPick
      popup:Hide()
      if cb then cb(self.item) end
      UI.RefreshAll()
    end)
    popup.rows[i] = row
  end

  catcher:SetScript("OnClick", function() popup:Hide() end)
  popup:SetScript("OnShow", function() catcher:Show() end)
  popup:SetScript("OnHide", function() catcher:Hide() end)
end

function UI.CloseList()
  if popup then popup:Hide() end
end

function UI.OpenList(anchor, items, current, onPick, decorate)
  if UI.CloseMenu then UI.CloseMenu() end
  if not popup then BuildPopup() end
  local p = popup
  local width = anchor.listW or max(anchor:GetWidth(), 220)   -- anchor.listW: a narrower list is asked for
  local n = #items
  local shown = min(max(n, 1), VISIBLE)
  p:SetWidth(width)
  p:SetHeight(shown * ROW_H + 4)
  p:ClearAllPoints()
  -- below the button; above it when there is not enough room under it
  local below = (anchor:GetBottom() or 0) * anchor:GetEffectiveScale()
  if below - (shown * ROW_H + 8) * p:GetEffectiveScale() < 0 then
    p:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 2)
  else
    p:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  end
  p.onPick = onPick   -- the rows are shared: always use the setter of the list that is open NOW
  p.items, p.current, p.decorate = items, current, decorate

  local needBar = n > VISIBLE
  for i = 1, VISIBLE do
    -- leave room for the thin bar at the right when the list scrolls
    local row = p.rows[i]
    row:SetPoint("TOPRIGHT", p, "TOPRIGHT", needBar and -10 or -2, -2 - (i - 1) * ROW_H)
  end
  p.bar:SetMinMaxValues(0, max(0, n - VISIBLE))
  if needBar then p.bar:Show() else p.bar:Hide() end

  -- start with the current item in view
  local cur = 0
  for i, item in ipairs(items) do if item == current then cur = i break end end
  p.offset = -1   -- force the first fill
  local start = 0
  if cur > VISIBLE then start = cur - VISIBLE end
  p:Show()
  SetOffset(start)
  p.offset = start
  p.bar:SetValue(start)
  FillRows()
end

-- Button that shows the current value and opens the list
function UI.Picker(parent, w, getItems, get, set, decorate)
  local b = UI.Button(parent, "", w, 22, function(self)
    UI.OpenList(self, getItems(), get(), set, decorate)
  end)
  b.text:ClearAllPoints()
  b.text:SetPoint("LEFT", b, "LEFT", 8, 0)
  b.text:SetPoint("RIGHT", b, "RIGHT", -20, 0)
  b.text:SetJustifyH("LEFT")
  local arrow = b:CreateTexture(nil, "OVERLAY")
  arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
  arrow:SetWidth(18)
  arrow:SetHeight(18)
  arrow:SetPoint("RIGHT", b, "RIGHT", -2, 0)
  UI.OnRefresh(function() b:SetLabel(get() or "") end)
  return b
end

---------------------------------------------------------------------
-- Plain window frame (flat) with title bar; returns frame, titleBar
---------------------------------------------------------------------
function UI.Window(name, w, h, strata, minW, minH)
  local f = CreateFrame("Frame", name, UIParent)
  f:SetWidth(w)
  f:SetHeight(h)
  f:SetPoint("CENTER")
  f:SetFrameStrata(strata or "DIALOG")
  f:SetMovable(true)
  f:EnableMouse(true)
  f:SetClampedToScreen(false)
  UI.Flat(f, C.bg, C.border)

  local bar = CreateFrame("Frame", nil, f)
  bar:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
  bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
  bar:SetHeight(28)
  bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", function() f:StartMoving() end)
  bar:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
  local bg = bar:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(bar)
  bg:SetTexture(FLAT)
  bg:SetVertexColor(0.13, 0.13, 0.15, 1)

  local close = UI.Button(bar, "X", 24, 20, function() f:Hide() end)
  close:SetPoint("RIGHT", bar, "RIGHT", -4, 0)

  -- centred title (f.title:SetText), kept clear of the close button, one line
  f.title = UI.Text(bar, "", "GameFontNormal")
  f.title:SetPoint("LEFT", bar, "LEFT", 34, 0)
  f.title:SetPoint("RIGHT", bar, "RIGHT", -34, 0)
  f.title:SetHeight(14)
  f.title:SetJustifyH("CENTER")
  local accent = bar:CreateTexture(nil, "ARTWORK")
  accent:SetTexture(FLAT)
  accent:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.6)
  accent:SetHeight(1)
  accent:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
  accent:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)

  -- resize grip (bottom right corner): drag to change width and height
  if minW then
    f:SetResizable(true)
    f:SetMinResize(minW, minH)
    f:SetMaxResize(floor(UIParent:GetWidth()), floor(UIParent:GetHeight()))
    local grip = CreateFrame("Button", nil, f)
    grip:SetWidth(16)
    grip:SetHeight(16)
    grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    grip:SetFrameLevel(f:GetFrameLevel() + 20)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
      f:StopMovingOrSizing()
      if f.onResized then f.onResized(f) end
    end)
  end

  return f, bar
end

---------------------------------------------------------------------
-- Confirmation dialog in the addon's style (instead of the Blizzard popup).
-- UI.Confirm(text, acceptLabel, onAccept, danger): danger = red accept button.
---------------------------------------------------------------------
local confirm

local function BuildConfirm()
  local dim = CreateFrame("Frame", nil, UIParent)   -- darkens the screen and blocks the clicks behind the dialog
  dim:SetAllPoints(UIParent)
  dim:SetFrameStrata("FULLSCREEN_DIALOG")
  dim:EnableMouse(true)
  dim:Hide()
  local dimTex = dim:CreateTexture(nil, "BACKGROUND")
  dimTex:SetAllPoints(dim)
  dimTex:SetTexture(FLAT)
  dimTex:SetVertexColor(0, 0, 0, 0.5)

  local f = CreateFrame("Frame", "CadenceConfirm", UIParent)
  f:SetWidth(400)
  f:SetHeight(150)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetFrameLevel(dim:GetFrameLevel() + 10)
  f:EnableMouse(true)
  UI.Flat(f, C.bg, C.gold)
  f:Hide()

  local bar = f:CreateTexture(nil, "BACKGROUND")
  bar:SetTexture(FLAT)
  bar:SetVertexColor(0.13, 0.13, 0.15, 1)
  bar:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
  bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
  bar:SetHeight(26)
  local accent = f:CreateTexture(nil, "ARTWORK")
  accent:SetTexture(FLAT)
  accent:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.6)
  accent:SetHeight(1)
  accent:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -27)
  accent:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -27)
  f.title = UI.Text(f, "Please confirm", "GameFontNormal")
  f.title:SetPoint("CENTER", bar, "CENTER", 0, 0)

  f.text = UI.Text(f, "")
  f.text:SetWidth(360)
  f.text:SetJustifyH("CENTER")
  f.text:SetPoint("TOP", f, "TOP", 0, -44)

  f.accept = UI.Button(f, "OK", 140, 26, function()
    local fn = f.onAccept
    f.onAccept = nil
    f:Hide()
    if fn then fn() end
  end)
  f.accept:SetPoint("BOTTOM", f, "BOTTOM", -76, 16)
  f.cancel = UI.Button(f, "Cancel", 140, 26, function() f:Hide() end)
  f.cancel:SetPoint("BOTTOM", f, "BOTTOM", 76, 16)

  f:SetScript("OnShow", function() dim:Show() end)
  f:SetScript("OnHide", function()
    f.onAccept = nil
    dim:Hide()
  end)
  tinsert(UISpecialFrames, "CadenceConfirm")   -- Esc cancels
  confirm = f
end

function UI.Confirm(text, acceptLabel, onAccept, danger)
  if not confirm then BuildConfirm() end
  local f = confirm
  UI.CloseList()
  if UI.CloseMenu then UI.CloseMenu() end
  f.text:SetText(L(text or ""))
  f.onAccept = onAccept
  f.accept:SetLabel(acceptLabel or "OK")
  local col = danger and C.bad or C.text
  f.accept.text:SetTextColor(col[1], col[2], col[3])
  f:SetHeight(44 + max(f.text:GetStringHeight() or 14, 14) + 20 + 26 + 16)
  f:Show()
end

---------------------------------------------------------------------
-- Color picker: UI.PickColor(hex, alpha, onChange)
-- hex = "RRGGBB"; alpha = 0-100 or nil (nil = no opacity slider). onChange(hex, alpha) is called at once with every
-- change (so the thing being edited shows it live), and with the original values if the window is cancelled.
-- onClose() (optional) runs when the window closes, whatever the way.
-- The color wheel and the brightness bar are the game's own ColorSelect widget, inside our flat window.
---------------------------------------------------------------------
local picker

local function HexToRGB(hex)
  local r, g, b = tostring(hex or ""):match("^#?(%x%x)(%x%x)(%x%x)$")
  if not r then return nil end
  return tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255
end
local function RGBToHex(r, g, b)
  return string.format("%02X%02X%02X", floor(r * 255 + 0.5), floor(g * 255 + 0.5), floor(b * 255 + 0.5))
end
UI.HexToRGB, UI.RGBToHex = HexToRGB, RGBToHex

local function BuildPicker()
  local f = CreateFrame("Frame", "CadenceColorPicker", UIParent)
  f:SetWidth(330)
  f:SetPoint("CENTER")
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetMovable(true)
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  UI.Flat(f, C.bg, C.border)
  f:Hide()

  local bar = CreateFrame("Frame", nil, f)
  bar:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
  bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
  bar:SetHeight(26)
  bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", function() f:StartMoving() end)
  bar:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
  local barBg = bar:CreateTexture(nil, "BACKGROUND")
  barBg:SetAllPoints(bar)
  barBg:SetTexture(FLAT)
  barBg:SetVertexColor(0.13, 0.13, 0.15, 1)
  local title = UI.Text(bar, "Color", "GameFontNormal")
  title:SetPoint("CENTER", bar, "CENTER", 0, 0)
  local accent = f:CreateTexture(nil, "ARTWORK")
  accent:SetTexture(FLAT)
  accent:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.6)
  accent:SetHeight(1)
  accent:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -27)
  accent:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -27)

  -- wheel + brightness bar
  local cs = CreateFrame("ColorSelect", nil, f)
  cs:SetSize(190, 128)
  cs:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -40)
  local wheel = cs:CreateTexture(nil, "ARTWORK")
  wheel:SetSize(128, 128)
  wheel:SetPoint("TOPLEFT", cs, "TOPLEFT", 0, 0)
  cs:SetColorWheelTexture(wheel)
  local wheelThumb = cs:CreateTexture(nil, "OVERLAY")
  wheelThumb:SetSize(10, 10)
  wheelThumb:SetTexture("Interface\\Buttons\\UI-ColorPicker-Buttons")
  wheelThumb:SetTexCoord(0, 0.15625, 0, 0.625)
  cs:SetColorWheelThumbTexture(wheelThumb)
  local value = cs:CreateTexture(nil, "ARTWORK")
  value:SetSize(32, 128)
  value:SetPoint("TOPLEFT", cs, "TOPLEFT", 148, 0)
  cs:SetColorValueTexture(value)
  local valueThumb = cs:CreateTexture(nil, "OVERLAY")
  valueThumb:SetSize(48, 14)
  valueThumb:SetTexture("Interface\\Buttons\\UI-ColorPicker-Buttons")
  valueThumb:SetTexCoord(0.25, 1, 0.875, 0)
  cs:SetColorValueThumbTexture(valueThumb)
  f.cs = cs

  -- new / old
  UI.Label(f, "New", 224, -40, 14, "GameFontHighlightSmall", C.dim)
  f.new = CreateFrame("Frame", nil, f)
  f.new:SetSize(90, 30)
  f.new:SetPoint("TOPLEFT", f, "TOPLEFT", 224, -56)
  UI.Flat(f.new, { 1, 1, 1, 1 }, C.border)
  UI.Label(f, "Current", 224, -94, 14, "GameFontHighlightSmall", C.dim)
  f.old = CreateFrame("Frame", nil, f)
  f.old:SetSize(90, 30)
  f.old:SetPoint("TOPLEFT", f, "TOPLEFT", 224, -110)
  UI.Flat(f.old, { 1, 1, 1, 1 }, C.border)

  -- hex
  UI.Label(f, "Hex", 16, -182)
  f.hex = UI.Edit(f, 90, 7)
  f.hex:SetPoint("TOPLEFT", f, "TOPLEFT", 52, -178)
  UI.Label(f, "RRGGBB", 150, -182, 14, "GameFontHighlightSmall", C.dim)

  -- opacity
  f.state = {}
  f.opacity = UI.Slider(f, "Opacity %", function() return f.state.a or 100 end,
    function(v) f.state.a = v; f.Changed() end, 0, 100, 1, 298)
  f.opacity:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -210)

  local function Paint()
    local st = f.state
    f.new:SetBackdropColor(st.r, st.g, st.b, (st.a or 100) / 100)
  end
  function f.Changed()
    local st = f.state
    Paint()
    if f.onChange then f.onChange(RGBToHex(st.r, st.g, st.b), st.a) end
  end

  cs:SetScript("OnColorSelect", function(self, r, g, b)
    if f.loading then return end
    f.state.r, f.state.g, f.state.b = r, g, b
    if not f.hex:HasFocus() then f.hex:SetText(RGBToHex(r, g, b)) end
    f.Changed()
  end)
  local function ApplyHex(self)
    local r, g, b = HexToRGB(self:GetText():gsub("#", ""))
    if r then
      f.state.r, f.state.g, f.state.b = r, g, b
      cs:SetColorRGB(r, g, b)
      f.Changed()
    else
      self:SetText(RGBToHex(f.state.r, f.state.g, f.state.b))
    end
  end
  f.hex:SetScript("OnEnterPressed", function(self) ApplyHex(self); self:ClearFocus() end)
  f.hex:HookScript("OnEditFocusLost", ApplyHex)
  f.hex:SetScript("OnTextChanged", function(self, user)
    -- while typing a full valid hex, show it at once
    if user and HexToRGB(self:GetText():gsub("#", "")) then
      local r, g, b = HexToRGB(self:GetText():gsub("#", ""))
      f.state.r, f.state.g, f.state.b = r, g, b
      cs:SetColorRGB(r, g, b)
      f.Changed()
    end
  end)

  f.ok = UI.Button(f, "Okay", 120, 26, function()
    f.accepted = true
    f:Hide()
  end)
  f.ok:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 30, 16)
  f.cancel = UI.Button(f, "Cancel", 120, 26, function() f:Hide() end)
  f.cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -30, 16)

  f:SetScript("OnHide", function()
    if not f.accepted and f.orig and f.onChange then f.onChange(f.orig.hex, f.orig.a) end   -- cancelled: back to the original
    f.onChange = nil
    local done = f.onClose
    f.onClose = nil
    if done then done() end
  end)
  tinsert(UISpecialFrames, "CadenceColorPicker")   -- Esc cancels
  picker = f
end

function UI.PickColor(hex, alpha, onChange, onClose)
  if not picker then BuildPicker() end
  local f = picker
  UI.CloseList()
  if UI.CloseMenu then UI.CloseMenu() end
  if f:IsShown() then f:Hide() end   -- a window still open is cancelled before the new one starts
  local r, g, b = HexToRGB(hex)
  if not r then r, g, b = 1, 1, 1 end
  f.accepted = false
  f.orig = { hex = RGBToHex(r, g, b), a = alpha }
  f.onChange = nil
  f.state = { r = r, g = g, b = b, a = alpha }
  f.loading = true
  f.cs:SetColorRGB(r, g, b)
  f.loading = false
  f.hex:SetText(RGBToHex(r, g, b))
  f.old:SetBackdropColor(r, g, b, (alpha or 100) / 100)
  f.new:SetBackdropColor(r, g, b, (alpha or 100) / 100)
  if alpha then
    f.opacity:Show()
    f.opacity.slider.refreshing = true
    f.opacity.slider:SetValue(alpha)
    f.opacity.slider.refreshing = false
    f:SetHeight(298)
  else
    f.opacity:Hide()
    f:SetHeight(258)
  end
  f.onChange = onChange
  f.onClose = onClose   -- called when the window closes (accepted or not)
  f:Show()
end

---------------------------------------------------------------------
-- Context menu (right click). UI.ContextMenu({ { label = "Export", fn = function() end, danger = false }, ... })
-- opens at the mouse cursor; any click outside closes it.
---------------------------------------------------------------------
local menu, menuCatcher

function UI.CloseMenu()
  if menu then menu:Hide() end
end

function UI.ContextMenu(items)
  if not menu then
    menuCatcher = CreateFrame("Button", nil, UIParent)
    menuCatcher:SetAllPoints(UIParent)
    menuCatcher:SetFrameStrata("FULLSCREEN_DIALOG")
    menuCatcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    menuCatcher:Hide()

    menu = CreateFrame("Frame", nil, UIParent)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetFrameLevel(menuCatcher:GetFrameLevel() + 5)
    menu:EnableMouse(true)
    menu:SetClampedToScreen(true)
    UI.Flat(menu, C.field, C.gold)
    menu:Hide()
    menu.rows = {}
    menuCatcher:SetScript("OnClick", function() menu:Hide() end)
    menu:SetScript("OnShow", function() menuCatcher:Show() end)
    menu:SetScript("OnHide", function() menuCatcher:Hide() end)
  end
  UI.CloseList()

  local width = 150
  for i, it in ipairs(items) do
    local row = menu.rows[i]
    if not row then
      row = CreateFrame("Button", nil, menu)
      row:SetHeight(22)
      row:SetHighlightTexture(FLAT)
      row:GetHighlightTexture():SetVertexColor(1, 0.82, 0, 0.18)
      row.text = row:CreateFontString(nil, "OVERLAY", UI.FontName("GameFontHighlight"))
      row.text:SetPoint("LEFT", row, "LEFT", 10, 0)
      row:SetScript("OnClick", function(self)
        local fn = self.fn
        menu:Hide()
        if fn then fn() end
      end)
      menu.rows[i] = row
    end
    row.fn = it.fn
    row.text:SetText(L(it.label))
    local col = it.danger and C.bad or C.text
    row.text:SetTextColor(col[1], col[2], col[3])
    width = max(width, row.text:GetStringWidth() + 28)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", menu, "TOPLEFT", 3, -3 - (i - 1) * 22)
    row:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -3, -3 - (i - 1) * 22)
    row:Show()
  end
  for i = #items + 1, #menu.rows do menu.rows[i]:Hide() end
  menu:SetWidth(width)
  menu:SetHeight(#items * 22 + 6)

  local x, y = GetCursorPosition()
  local scale = UIParent:GetEffectiveScale()
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
  menu:Show()
end
