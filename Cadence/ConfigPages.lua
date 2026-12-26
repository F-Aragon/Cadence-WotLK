-- ConfigPages.lua
-- The pages of the config window (the left tree sections Spells, Bars, Cooldown reset, Options and Profiles):
--   Cooldown tracking, Role filter, Custom cooldowns, Appearance, Players, Click actions, Reset rules, Window, Tools, Profiles
--   (Communication and the module pages register their own in Cad.cfgPages).
-- Config.lua builds the window and the per-zone pages. Each page is built the first time it is opened.
local _, Cad = ...
local UI = Cad.UI
local C = UI.C
local floor, max, format = math.floor, math.max, string.format
local Place, Text = UI.Place, UI.Text
local L, F = Cad.L, Cad.F

-- A line of feedback text (green = ok, red = error) at the given place; returns the function that sets it
local function MakeStatus(parent, y)
  local status = Text(parent, "", "GameFontHighlightSmall")
  UI.Fit(status, parent, 10, y, 10, 200, 900)
  return function(text, ok)
    status:SetText(L(text or ""))
    local col = ok and C.good or C.bad
    status:SetTextColor(col[1], col[2], col[3])
  end
end

-- The "effect" box of a custom cooldown: empty = none; otherwise a spell ID or link. Returns ok, effect
local function ReadEffect(text, Status)
  text = strtrim(text or "")
  if text == "" then return true end
  local effect = Cad.ParseSpell(text)
  if not effect then Status("The effect must be a spell ID or a spell link.", false) return false end
  return true, effect
end

-- A spell as a link you can hover to see its tooltip. Returns an object with :Set(id) (nil / unknown = empty).
local function SpellLink(parent, x, y)
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(16)
  f:SetWidth(300)
  Place(f, parent, x, y)
  f:EnableMouse(true)
  f.text = Text(f, "", "GameFontHighlightSmall")
  f.text:SetPoint("LEFT", f, "LEFT", 0, 0)
  f:SetScript("OnEnter", function(self)
    if not self.id then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("spell:" .. self.id)
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function() GameTooltip:Hide() end)
  function f:Set(id)
    local name = id and GetSpellInfo(id)
    if not name then
      self.id = nil
      self.text:SetText("")
      self:SetWidth(1)
      return
    end
    self.id = id
    self.text:SetText((GetSpellLink and GetSpellLink(id)) or format("|cff71d5ff|Hspell:%d|h[%s]|h|r", id, name))
    self:SetWidth(max(20, self.text:GetStringWidth() + 4))
  end
  return f
end

-- keeps `link` in step with what is typed in an "effect" box
local function FollowEffect(edit, link)
  edit:SetScript("OnTextChanged", function(self)
    local t = strtrim(self:GetText() or "")
    link:Set(t ~= "" and Cad.ParseSpell(t) or nil)
  end)
end

Cad.cfgPages = {}
local function AddPage(key, label, title, build, group)
  Cad.cfgPages[#Cad.cfgPages + 1] = { key = key, label = label, title = title, build = build, group = group }
end

---------------------------------------------------------------------
-- Cooldown tracking: one table [class / spell] x [zone] (built in Config.lua)
---------------------------------------------------------------------
AddPage("tracking", "Cooldown tracking", "Cooldown tracking", function(s)
  Cad.cfgBuildTable(s, "matrix")
end, "spells")

AddPage("roles", "Role filter", "Role filter (who casts it)", function(s)
  Cad.cfgBuildTable(s, "roles")
end, "spells")

---------------------------------------------------------------------
-- Bars > Players, Options > Window, Options > Tools
---------------------------------------------------------------------
AddPage("players", "Players", "Bars: players", function(s)
  local c = s.child
  local b = Cad.cfgBox(c, -10, 136, "Players")
  Cad.cfgCol(UI.Slider(b, "Hide offline after (sec)",
    function() return Cad.db.offlineDelay end,
    function(v) Cad.db.offlineDelay = v end, 0, 60, 5, 200), b, 1, 2, -34, true)
  Cad.cfgCol(UI.Check(b, "Dim players out of range",
    function() return Cad.db.dimRange end,
    function(v) Cad.db.dimRange = v; Cad:RefreshPlayerBars() end), b, 2, 2, -38)
  Cad.cfgCol(UI.Check(b, "Hide the bars when I'm alone",
    function() return Cad.db.hideAlone end,
    function(v) Cad.db.hideAlone = v; Cad:SyncRoster() end), b, 1, 2, -72)
  Cad.cfgNote(b, "An offline player keeps the bars for that time (0 = they disappear at once). With the box ticked, a player out of range is shown dimmed.", 14, -104)
  s:SetContentHeight(168)
end, "bars")

-- Language drop-down (Options > Window and Quick setup). The new language is used after reloading the interface.
function Cad.cfgLanguage(parent, w)
  local opts = {}
  for _, o in ipairs(Cad.LANGUAGES) do opts[#opts + 1] = o end
  if Cad.root and Cad.root.debug then opts[#opts + 1] = { "xx", "Test language (xx)" } end
  return UI.Choice(parent, w, opts,
    function() return Cad.Lang() end,   -- until the user picks one, the language of the game client
    function(v)
      if Cad.Lang() == v then return end
      Cad.root.lang = v
      UI.Confirm("The language changes after reloading the interface. Reload now?", "Reload", function() ReloadUI() end)
    end)
end

AddPage("window", "Window", "Options: this window", function(s)
  local c = s.child
  local lb = Cad.cfgBox(c, -10, 92, "Language")
  UI.Label(lb, "Language of this window", 14, -34, 22)
  UI.Fit(Cad.cfgLanguage(lb, 240), lb, 190, -34, 14, 140, 280)
  Cad.cfgNote(lb, "Names of spells and classes come from the game and keep its language. Zone names are the ones you write.", 14, -64)

  local b = Cad.cfgBox(c, -112, 80, "This window")
  Cad.cfgCol(UI.Slider(b, "Window opacity (%)",
    function() return math.floor(Cad.GetWindowAlpha() * 100 + 0.5) end,
    function(v) Cad.SetWindowAlpha(v / 100) end, 30, 100, 5, 200), b, 1, 2, -32, true)

  b = Cad.cfgBox(c, -202, 124, "Window text")
  UI.Label(b, "Font", 14, -42, 22)
  UI.Fit(UI.Picker(b, 260,
    function() return Cad.LSM and Cad.LSM:List("font") or { "Friz Quadrata TT" } end,
    function() return UI.GetFont() end,
    function(v) UI.SetFont(v, UI.GetFontSize()) end,
    function(row, name)
      local path = Cad.LSM and Cad.LSM:Fetch("font", name) or STANDARD_TEXT_FONT
      if not row.text:SetFont(path, 12) then row.text:SetFontObject(UI.FontObject("GameFontHighlight")) end
    end), b, 84, -34, 14, 160, 420)
  Cad.cfgCol(UI.Slider(b, "Font size", function() return UI.GetFontSize() end,
    function(v) UI.SetFont(UI.GetFont(), v); UI.RefreshAll() end,
    UI.MIN_FONT_SIZE, UI.MAX_FONT_SIZE, 1, 200), b, 1, 2, -72, true)
  s:SetContentHeight(340)
end, "options")

AddPage("tools", "Tools", "Options: tools", function(s)
  local c = s.child
  local b = Cad.cfgBox(c, -10, 76, "Testing")
  Cad.cfgCol(UI.Check(b, "Debug mode: print in the chat what the addon does",
    function() return Cad.root and Cad.root.debug and true or false end,
    function(v)
      Cad.root.debug = v and true or nil
      Cad.Print(v and "debug mode on" or "debug mode off")
    end), b, 1, 1, -40)

  b = Cad.cfgBox(c, -98, 76, "Setup")
  Cad.cfgCol(UI.Button(b, "Run setup again", 150, 22, function() Cad:OpenSetup() end), b, 1, 3, -36)
  s:SetContentHeight(194)
end, "options")

---------------------------------------------------------------------
-- Cooldown reset (sources in Reset.lua; modules are separate addons that register themselves)
---------------------------------------------------------------------
AddPage("reset", "Reset rules", "Cooldown reset: rules", function(s)
  local st = Cad.cfgStack(s, -10)
  s.stack = st

  local a = st:Box("Cooldown reset")
  a:Ctrl(UI.Check(a, "Enable cooldown reset",
    function() return Cad.db.resetEnabled end,
    function(v) Cad.db.resetEnabled = v; Cad:UpdateModules() end), 14, 28)
  a:Done()

  -- the sources: only one is active at a time
  local b = st:Box("Detect it with (only one at a time: ticking one unticks the others)")
  b:Ctrl(UI.Check(b, "DBM: reset when it reports a kill or a wipe",
    function() return Cad.db.resetDBM end,
    function(v) Cad:SetResetSource("dbm", v) end), 14, 26)
  b:Ctrl(UI.Check(b, "Comparison: when several cooldowns become ready at once",
    function() return Cad.db.resetCompare end,
    function(v) Cad:SetResetSource("compare", v) end), 14, 26)
  local mods = Cad.resetModules or {}
  if #mods == 0 then b:Note("No module installed (Cadence_Whitemane...).", 14) end
  for _, m in ipairs(mods) do
    b:Ctrl(UI.Check(b, m.label,
      function() return Cad:ModOpt(m.id, m.default) end,
      function(v) Cad:SetResetSource(m.id, v) end), 14, 26)
  end
  b:Done()

  local m = st:Box("Manual")
  m:Ctrl(UI.Button(m, "Reset all bars now", 150, 22, function() Cad:ResetAllCooldowns("command") end), 14, 28)
  m:Note("The button and /cad cdreset always reset, whatever the boxes say.", 14)
  m:Done()

  -- the spells that are never reset (list with its own framed block, at the end of the same stack)
  Cad.BuildSpellExclusion(s, -10, "base", "Spells that are NOT reset (DBM, Comparison and every module)")
end, "reset")

---------------------------------------------------------------------
-- Bar display: size, layout, texture, font. Used twice with different get / set:
--   page "Appearance" (Bars) (the profile's values for ALL zones) and the zone's Display tab (when it overrides).
---------------------------------------------------------------------
local function MediaList(kind)
  if Cad.LSM then return Cad.LSM:List(kind) end
  if kind == "font" then return { "Friz Quadrata TT" } end
  return { "Blizzard" }
end

local function MediaPath(kind, name)
  if Cad.LSM then return Cad.LSM:Fetch(kind, name) end
  if kind == "font" then return "Fonts\\FRIZQT__.TTF" end
  return "Interface\\TargetingFrame\\UI-StatusBar"
end

local function DecorateTexture(row, name)
  row.bg:SetTexture(MediaPath("statusbar", name))
  row.bg:SetVertexColor(0.25, 0.45, 0.8, 0.9)
end

local function DecorateFont(row, name)
  if not row.text:SetFont(MediaPath("font", name), 12) then row.text:SetFontObject(GameFontHighlight) end
end

Cad.cfgMediaList, Cad.cfgDecorateTexture, Cad.cfgDecorateFont = MediaList, DecorateTexture, DecorateFont   -- used by Setup.lua

local GROWTH_OPTIONS = {
  { "DOWN_RIGHT", "Down then right" }, { "DOWN_LEFT", "Down then left" },
  { "UP_RIGHT", "Up then right" }, { "UP_LEFT", "Up then left" },
}
Cad.GROWTH_OPTIONS = GROWTH_OPTIONS
local OUTLINE_OPTIONS = { { "NONE", "None" }, { "OUTLINE", "Outline" }, { "THICKOUTLINE", "Thick outline" } }

-- ---- layout helpers for the framed blocks --------------------------------------------------------
-- A framed block: title + controls, which are children of the block (so nothing is drawn under it).
local function Box(c, top, height, title)
  local f = CreateFrame("Frame", nil, c)
  UI.Flat(f, UI.C.panel, UI.C.border)
  f:SetPoint("TOPLEFT", c, "TOPLEFT", 10, top)
  f:SetPoint("TOPRIGHT", c, "TOPRIGHT", -10, top)
  f:SetHeight(height)
  if title then
    local t = UI.Text(f, title, "GameFontNormal")
    t:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -8)
    t:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -8)   -- cut at the edge of the block instead of running out of it
    t:SetHeight(14)
  end
  return f
end
Cad.cfgBox = Box

-- Small grey text inside a block that wraps to the width of the block (both sides are anchored), so it never
-- runs out of it when the window is narrow. x = left, right = margin at the right, y = from the top of the block.
local function Note(b, text, x, y, right)
  local t = UI.Text(b, text, "GameFontHighlightSmall", UI.C.dim)
  t:SetPoint("TOPLEFT", b, "TOPLEFT", x, y)
  t:SetPoint("TOPRIGHT", b, "TOPRIGHT", -(right or 14), y)
  t:SetJustifyV("TOP")
  return t
end
Cad.cfgNote = Note

-- A stack of framed blocks one under the other, whose height follows their content: texts that wrap (notes) take the
-- lines they need at the current width, and what is below moves with them. The page height follows the stack.
--   local st = Cad.cfgStack(s, topY)
--   local b = st:Box("Title"); b:Note("text", x); b:Ctrl(widget, x, height)   (items go from top to bottom)
--   st:Attach(frame) puts an already created block at the end of the stack.
function Cad.cfgStack(s, y0)
  local st = { boxes = {}, y0 = y0 }
  function st:Update()
    local h = -y0
    for _, b in ipairs(self.boxes) do h = h + (b:GetHeight() or 0) + 10 end
    st.height = h + 10
    s:SetContentHeight(h + 10)
  end
  function st:Attach(b)
    local prev = self.boxes[#self.boxes]
    b:ClearAllPoints()
    if prev then
      b:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -10)
      b:SetPoint("TOPRIGHT", prev, "BOTTOMRIGHT", 0, -10)
    else
      b:SetPoint("TOPLEFT", s.child, "TOPLEFT", 10, y0)
      b:SetPoint("TOPRIGHT", s.child, "TOPRIGHT", -10, y0)
    end
    self.boxes[#self.boxes + 1] = b
    self:Update()
  end
  function st:Box(title)
    local b = Box(s.child, y0, 60, title)
    b.items = {}
    function b:Note(text, x, white)   -- white = an explanation to read (normal color); default = small grey note
      local t = UI.Text(self, text, "GameFontHighlightSmall", white and UI.C.text or UI.C.dim)
      t:SetJustifyV("TOP")
      self.items[#self.items + 1] = { note = t, x = x or 14 }
      return t
    end
    function b:Ctrl(w, x, h)
      self.items[#self.items + 1] = { ctrl = w, x = x or 14, h = h or 26 }
      return w
    end
    function b:Relayout()
      local y = -32
      for _, it in ipairs(self.items) do
        if it.note then
          it.note:ClearAllPoints()
          it.note:SetPoint("TOPLEFT", self, "TOPLEFT", it.x, y)
          it.note:SetWidth(math.max(60, (self:GetWidth() or 0) - it.x - 14))   -- the text takes the width of the block
          y = y - math.ceil(it.note:GetStringHeight() or 12) - 8
        else
          UI.Place(it.ctrl, self, it.x, y)
          y = y - it.h
        end
      end
      if math.abs((self:GetHeight() or 0) - (-y + 8)) > 0.5 then self:SetHeight(-y + 8) end
      st:Update()
    end
    -- again whenever the width changes (the notes wrap in other places)
    b:HookScript("OnSizeChanged", function(self)
      local w = self:GetWidth() or 0
      if w ~= self.lastW then self.lastW = w; self:Relayout() end
    end)
    b:HookScript("OnShow", function(self) self:Relayout() end)
    b.Done = b.Relayout
    st:Attach(b)
    return b
  end
  return st
end

-- Puts `w` in column `col` of `n` equal columns of the block `b`, `y` below its top (follows the width).
-- width = true also gives it the width of the column (sliders, edits); checks and buttons keep their own.
local function Col(w, b, col, n, y, width, x0, x1)
  x0, x1 = x0 or 14, x1 or 14
  local function apply()
    local bw = b:GetWidth() or 0
    local cw = math.max(110, (bw - x0 - x1 - 16 * (n - 1)) / n)
    w:ClearAllPoints()
    w:SetPoint("TOPLEFT", b, "TOPLEFT", x0 + (col - 1) * (cw + 16), y)
    if width then w:SetWidth(cw) end
  end
  if not b.cols then
    b.cols = {}
    b:HookScript("OnSizeChanged", function(self) for _, fn in ipairs(self.cols) do fn() end end)
  end
  b.cols[#b.cols + 1] = apply
  apply()
  return w
end
Cad.cfgCol = Col

local function Slide(b, col, n, y, label, key, get, set, minV, maxV, step)
  return Col(UI.Slider(b, label, function() return get(key) end, function(v) set(key, v) end, minV, maxV, step, 160),
    b, col, n, y, true)
end

-- "?" next to the texture intensity (here and in Quick setup)
function Cad.TexIntensityHelp(parent, slider)
  local h = UI.Help(parent, "Texture intensity", {
    "Some classes have their own intensity by default: Priest 200, Rogue 200, Hunter 130.",
    "You can change them in /cad > Bars > Appearance > Texture.",
  })
  -- right after the label of the slider: "Texture intensity (?)"
  h:SetPoint("TOPLEFT", slider, "TOPLEFT", math.ceil(slider.label:GetStringWidth() or 90) + 8, 1)
  return h
end

local DISPLAY_PARTS = { "layout", "texture", "effect", "opacity" }
local PartText   -- the "Bar text" box (built at the end of the Layout tab, defined below)

local function PartLayout(c, y, get, set)
  local b = Box(c, y, 84, "Growth")
  Col(UI.Text(b, "Grow direction"), b, 1, 2, -32)
  Col(UI.Choice(b, 180, GROWTH_OPTIONS, function() return get("growth") end,
    function(v) set("growth", v) end), b, 1, 2, -50)
  Slide(b, 2, 2, -32, "Bars per column (0 = all)", "maxRows", get, set, 0, 40, 1)
  y = y - 94

  b = Box(c, y, 80, "Size")
  Slide(b, 1, 3, -32, "Bar width", "width", get, set, 60, 500, 5)
  Slide(b, 2, 3, -32, "Bar height", "height", get, set, 10, 50, 1)
  Slide(b, 3, 3, -32, "Spacing", "spacing", get, set, 0, 20, 1)
  y = y - 90

  b = Box(c, y, 116, "Bars")
  UI.Label(b, "Icon side", 14, -34, 22)
  UI.Place(UI.Radio(b, { { "LEFT", "Left" }, { "RIGHT", "Right" } },
    function() return get("iconSide") end, function(v) set("iconSide", v) end, 70), b, 84, -34)
  Col(UI.Check(b, "Show spells that are ready",
    function() return get("showReady") end, function(v) set("showReady", v) end), b, 2, 2, -36)
  Col(UI.Check(b, "Border around each bar",
    function() return get("border") end, function(v) set("border", v) end), b, 1, 2, -74)
  Slide(b, 2, 2, -66, "Border thickness", "borderSize", get, set, 0.25, 2, 0.25)
  y = y - 126
  return PartText(c, y, get, set)
end

local function PartTexture(c, y, get, set)
  -- general texture (all bars, and the effect bar)
  local b1 = Box(c, y, 118, "General texture (all bars, and the effect bar)")
  UI.Label(b1, "Texture", 14, -42, 22)
  UI.Fit(UI.Picker(b1, 280, function() return MediaList("statusbar") end,
    function() return get("texture") end, function(v) set("texture", v) end, DecorateTexture),
    b1, 84, -34, 14, 160, 420)
  local intensity = Slide(b1, 1, 1, -70, "Texture intensity (100 = as is)", "texIntensity", get, set, 0, 200, 5)
  Cad.TexIntensityHelp(b1, intensity)

  -- intensity of one class: only the cooldown bars of that class (not the effect bar)
  local selClass = "PRIEST"
  local classByLabel = {}
  local function ClassLabels()
    local out = {}
    classByLabel = {}
    for _, cl in ipairs(Cad.classOrder) do
      local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cl]) or cl
      local col = RAID_CLASS_COLORS and RAID_CLASS_COLORS[cl]
      local lab = col and format("|cff%02x%02x%02x%s|r", col.r * 255, col.g * 255, col.b * 255, name) or name
      if type(get("texInt_" .. cl)) == "number" then lab = lab .. " *" end
      out[#out + 1] = lab
      classByLabel[lab] = cl
    end
    return out
  end
  local function ClassLabel()
    ClassLabels()
    for lab, cl in pairs(classByLabel) do
      if cl == selClass then return lab end
    end
    return selClass
  end
  local function Own() return type(get("texInt_" .. selClass)) == "number" end
  local b2 = Box(c, y - 128, 158, "Texture intensity by class (cooldown bars only)")
  UI.Label(b2, "Class", 14, -42, 22)
  UI.Fit(UI.Picker(b2, 200, ClassLabels, ClassLabel,
    function(lab) selClass = classByLabel[lab] or selClass; UI.RefreshAll() end), b2, 84, -34, 14, 120, 240)
  Col(UI.Check(b2, "Use its own intensity (* in the list)", Own,
    function(on)
      set("texInt_" .. selClass, on and (tonumber(get("texIntensity")) or 100) or false)
      UI.RefreshAll()
    end), b2, 1, 1, -66)
  local cs = UI.Slider(b2, "Intensity of this class", function()
      local v = get("texInt_" .. selClass)
      return type(v) == "number" and v or (tonumber(get("texIntensity")) or 100)
    end,
    function(v)
      if Own() then set("texInt_" .. selClass, v) end
    end, 0, 200, 5, 280)
  Col(cs, b2, 1, 1, -92, true)
  Note(b2, "The effect bar does not change: it follows the general intensity.", 14, -132)
  -- the slider looks off (and does not move) until the box above is ticked
  UI.OnRefresh(function()
    local on = Own()
    cs:SetAlpha(on and 1 or 0.35)
    cs.slider:EnableMouse(on)
  end)
  return y - 296
end

function PartText(c, y, get, set)
  local b = Box(c, y, 118, "Bar text")
  UI.Label(b, "Font", 14, -42, 22)
  UI.Fit(UI.Picker(b, 280, function() return MediaList("font") end,
    function() return get("font") end, function(v) set("font", v) end, DecorateFont),
    b, 84, -34, 14, 160, 420)
  Slide(b, 1, 2, -70, "Font size", "fontSize", get, set, 6, 24, 1)
  local lab = UI.Text(b, "Outline")
  Col(lab, b, 2, 2, -72)
  Col(UI.Choice(b, 160, OUTLINE_OPTIONS,
    function() return get("fontOutline") end, function(v) set("fontOutline", v) end), b, 2, 2, -88)
  return y - 128
end

local function PartEffect(c, y, get, set)
  local b = Box(c, y, 80, "Effect bar border")
  Col(UI.Check(b, "Border on the effect bar",
    function() return get("buffBorder") end, function(v) set("buffBorder", v) end), b, 1, 2, -40)
  Slide(b, 2, 2, -32, "Border thickness", "buffBorderSize", get, set, 0.25, 2, 0.25)
  y = y - 90

  b = Box(c, y, 160, "Effect bar text: Caster > Target")
  Col(UI.Check(b, "Caster's name",
    function() return get("txtName") end, function(v) set("txtName", v) end), b, 1, 3, -34)
  Col(UI.Check(b, "Target",
    function() return get("txtTarget") end, function(v) set("txtTarget", v) end), b, 2, 3, -34)
  Col(UI.Check(b, "Connector",
    function() return get("txtConnector") end, function(v) set("txtConnector", v) end), b, 3, 3, -34)
  UI.Label(b, "Connector", 14, -72, 22)
  UI.Place(UI.BoundEdit(b, 80, function() return get("txtSep") end,
    function(v) set("txtSep", v or "") end, 12), b, 84, -62)
  Note(b, "The spaces count: \" > \" is not the same as \">\".", 180, -66)
  Slide(b, 1, 2, -104, "Name letters (0 = all)", "txtNameMax", get, set, 0, 30, 1)
  Slide(b, 2, 2, -104, "Target letters (0 = all)", "txtTargetMax", get, set, 0, 30, 1)
  return y - 170
end

local function PartOpacity(c, y, get, set)
  local b = Box(c, y, 80, "Opacity (%)")
  Slide(b, 1, 3, -32, "On cooldown", "alphaCD", get, set, 10, 100, 5)
  Slide(b, 2, 3, -32, "Ready", "alphaReady", get, set, 10, 100, 5)
  Slide(b, 3, 3, -32, "Effect bar", "alphaBuff", get, set, 10, 100, 5)
  return y - 90
end

local PART_BUILD = { layout = PartLayout, texture = PartTexture, effect = PartEffect, opacity = PartOpacity }
Cad.DISPLAY_PART_LABELS = { layout = "Layout", texture = "Texture", effect = "Effect bar", opacity = "Opacity" }
Cad.DISPLAY_PARTS = DISPLAY_PARTS

-- get(key) / set(key, value) with the keys of Cad.DISPLAY_KEYS. y = top of the block; returns its bottom.
-- part = one of DISPLAY_PARTS (a tab of the Bars > Appearance page), or nil for all of them one after the other.
function Cad.cfgBuildDisplay(c, y, get, set, part)
  if part then return PART_BUILD[part](c, y, get, set) end
  for _, p in ipairs(DISPLAY_PARTS) do y = PART_BUILD[p](c, y, get, set) end
  return y
end

---------------------------------------------------------------------
-- Click actions + messages
---------------------------------------------------------------------
local BUTTONS = { "LeftButton", "RightButton", "MiddleButton", "Button4", "Button5" }
local BUTTON_LABEL = { LeftButton = "Left click", RightButton = "Right click", MiddleButton = "Middle click",
                       Button4 = "Button 4", Button5 = "Button 5" }
local MODS = { "NONE", "SHIFT", "CTRL", "ALT" }
local MOD_LABEL = { NONE = "No key", SHIFT = "Shift", CTRL = "Ctrl", ALT = "Alt" }

-- "<label>  [modifier] + [mouse button]"; the two actions can't share the same combination
local function Options(values, labels)
  local o = {}
  for i, v in ipairs(values) do o[i] = { v, labels[v] } end
  return o
end
local MOD_OPTIONS = Options(MODS, MOD_LABEL)
local BUTTON_OPTIONS = Options(BUTTONS, BUTTON_LABEL)

-- "<label>  [modifier] + [mouse button]"; the two actions can't share the same combination
local function MakeBinding(c, label, y, key, other)
  UI.Label(c, label, 14, y)

  local function Set(field, value)
    local bind, otherBind = Cad.db[key], Cad.db[other]
    local old = bind[field]
    bind[field] = value
    if bind.button == otherBind.button and bind.mod == otherBind.mod then
      bind[field] = old
      Cad.Print("that combination is already used by the other click action.")
    end
  end

  Place(UI.Choice(c, 100, MOD_OPTIONS, function() return Cad.db[key].mod end,
    function(v) Set("mod", v) end), c, 160, y)
  UI.Label(c, "+", 268, y, 22, "GameFontNormal")
  Place(UI.Choice(c, 130, BUTTON_OPTIONS, function() return Cad.db[key].button end,
    function(v) Set("button", v) end), c, 286, y)
end

AddPage("clicks", "Click actions", "Bars: click on a bar", function(s)
  local c = s.child
  local b = Cad.cfgBox(c, -10, 104, "Mouse actions")
  MakeBinding(b, "Whisper the player", -36, "clickWhisper", "clickRaid")
  MakeBinding(b, "Say in raid / party", -68, "clickRaid", "clickWhisper")

  b = Cad.cfgBox(c, -124, 104, "Messages")
  Place(UI.Help(b, "Words you can use in the messages", {
    "{player}: the name of the player whose bar you clicked.",
    "{spell}: the spell as a clickable link, like [Spell] (the same as shift+click on a spell).",
    "{status}: \"ready\", or \"CD 1:23\" / \"CD 45s\" while it is on cooldown.",
    "{when}: \"now!\" if the spell is ready, or \"in 1:23\" / \"in 45s\" while it is on cooldown.",
    "Example: {player}'s {spell} {when}",
  }), b, 90, -6)
  UI.Label(b, "Whisper text", 14, -42, 22)
  UI.Fit(UI.BoundEdit(b, 420, function() return Cad.db.msgWhisper end,
    function(t) if t ~= "" then Cad.db.msgWhisper = t end end, 120), b, 120, -42, 14, 160, 700)
  UI.Label(b, "Raid text", 14, -72, 22)
  UI.Fit(UI.BoundEdit(b, 420, function() return Cad.db.msgRaid end,
    function(t) if t ~= "" then Cad.db.msgRaid = t end end, 120), b, 120, -72, 14, 160, 700)
  s:SetContentHeight(244)
end, "bars")

---------------------------------------------------------------------
-- Custom cooldowns (add / edit / delete)
---------------------------------------------------------------------
-- Tab strip at the top of a page (the pages "Custom cooldowns" and "Profiles" use it).
-- tabs.NewPanel(h) -> a frame under the strip; tabs.Show(i); tabs.SetHeight(panel, h) when its content grows.
local function MakeTabs(s, labels)
  local page = s.child
  local T = { panels = {}, buttons = {}, active = 1 }
  local bar = CreateFrame("Frame", nil, page)
  bar:SetHeight(26)
  bar:SetPoint("TOPLEFT", page, "TOPLEFT", 10, -8)
  bar:SetPoint("TOPRIGHT", page, "TOPRIGHT", -10, -8)
  local line = bar:CreateTexture(nil, "ARTWORK")
  line:SetTexture(UI.FLAT)
  line:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.8)
  line:SetHeight(1)
  line:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, -1)
  line:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, -1)

  function T.NewPanel(h)
    local f = CreateFrame("Frame", nil, page)
    f:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -44)
    f:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -44)
    f:SetHeight(h)
    f.h = h
    f:Hide()
    T.panels[#T.panels + 1] = f
    return f
  end
  function T.Show(i)
    T.active = i
    for k, f in ipairs(T.panels) do
      if k == i then f:Show() else f:Hide() end
      T.buttons[k]:SetActive(k == i)
    end
    s:SetContentHeight(44 + T.panels[i].h + 10)
    s:ScrollTop()
  end
  function T.SetHeight(f, h)
    f.h = h
    f:SetHeight(h)
    if T.panels[T.active] == f then s:SetContentHeight(44 + h + 10) end
  end
  for i, label in ipairs(labels) do
    local b = UI.Button(bar, label, 120, 26, function() T.Show(i) end)
    b:SetPoint("TOPLEFT", bar, "TOPLEFT", (i - 1) * 124, 0)
    T.buttons[i] = b
  end
  return T
end

Cad.cfgMakeTabs = MakeTabs   -- the modules use it for their own tabs

AddPage("look", "Appearance", "Bars: appearance (default for all zones)", function(s)
  local tabs = MakeTabs(s, { "Layout", "Texture", "Effect bar", "Opacity" })
  local get = function(k) return Cad.db[k] end
  local set = function(k, v) Cad:SetDisplay(k, v) end
  for i, p in ipairs(DISPLAY_PARTS) do
    local panel = tabs.NewPanel(400)
    Place(Text(panel, "Default look of every zone (a zone can override it in its Display tab).",
      "GameFontHighlightSmall", C.dim), panel, 10, -4)
    local top = -24
    if p == "effect" then
      -- the switch of the effect bar for the whole profile (the "E" column of Cooldown tracking switches it per cooldown)
      local sb = Box(panel, top, 56, "Effect bar")
      Col(UI.Check(sb, "Show the effect bar",
        function() return Cad.db.effectBar ~= false end, function(v) Cad:SetEffectBar(v) end), sb, 1, 2, -30)
      local tb = UI.Check(sb, "Show the target during the cooldown",
        function() return Cad.db.showTarget ~= false end, function(v) Cad:SetShowTarget(v) end)
      Col(tb, sb, 2, 2, -30)
      UI.Tip(tb, "While a cooldown runs, the bar also shows who the spell was cast on, even without the effect bar.")
      top = top - 66
    end
    local bottom = Cad.cfgBuildDisplay(panel, top, get, set, p)
    tabs.SetHeight(panel, -bottom + 10)
  end
  tabs.Show(1)
end, "bars")


AddPage("custom", "Custom cooldowns", "Custom cooldowns", function(s)
  local tabs = MakeTabs(s, { "Add cooldown", "Edit spells", "Modules cooldowns" })
  local c = tabs.NewPanel(430)
  local _, playerClass = UnitClass("player")
  local form = { id = nil, class = playerClass or Cad.classOrder[1] }

  UI.Section(c, "Add your own cooldown", 10, -10)

  UI.Label(c, "Spell ID or link", 10, -40)
  local idEdit = UI.Edit(c, 260, 200)
  Place(idEdit, c, 160, -40)

  local icon = c:CreateTexture(nil, "ARTWORK")
  icon:SetWidth(22)
  icon:SetHeight(22)
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  Place(icon, c, 160, -68)
  UI.Label(c, "Spell", 10, -68)
  local nameFs = Text(c, "")
  nameFs:SetPoint("LEFT", icon, "RIGHT", 8, 0)
  local spellLink = SpellLink(c, 160, -94)   -- hover it to see the spell's tooltip

  UI.Label(c, "Class", 10, -120)
  local classOptions = {}
  for i, class in ipairs(Cad.classOrder) do classOptions[i] = { class, UI.ClassLabel(class) } end
  local classBtn = UI.Choice(c, 180, classOptions,
    function() return form.class end,
    function(v) form.class = v end)
  Place(classBtn, c, 160, -120)

  UI.Label(c, "Cooldown (sec)", 10, -154)
  local durEdit = UI.Edit(c, 80, 6)
  Place(durEdit, c, 160, -154)
  UI.Label(c, "e.g. 120", 248, -154, 22, "GameFontHighlightSmall", C.dim)

  UI.Label(c, "Buff duration (sec)", 10, -186)
  local buffEdit = UI.Edit(c, 80, 5)
  Place(buffEdit, c, 160, -186)
  UI.Label(c, "optional: shows the effect bar", 248, -186, 22, "GameFontHighlightSmall", C.dim)

  UI.Label(c, "Effect (ID or link)", 10, -218)
  local effectEdit = UI.Edit(c, 150, 200)
  Place(effectEdit, c, 160, -218)
  UI.Label(c, "optional: the aura it applies", 318, -218, 22, "GameFontHighlightSmall", C.dim)
  local effectLink = SpellLink(c, 160, -244)
  FollowEffect(effectEdit, effectLink)

  local Status = MakeStatus(c, -326)

  -- "show the effect bar" (profile setting for all zones; stored for the spell when it is added / updated)
  UI.Label(c, "Show effect bar", 10, -270)
  local goldCheck = UI.CheckBox(c, 16, function() end)
  Place(goldCheck, c, 160, -270)
  goldCheck:SetChecked(true)
  UI.Label(c, "untick to hide the effect bar of this cooldown", 188, -270, 22, "GameFontHighlightSmall", C.dim)

  local function Lookup()
    local id = Cad.ParseSpell(idEdit:GetText())
    form.id = nil
    if not id then
      Status("Write a spell ID or shift+click a spell link into the box.", false)
      return false
    end
    local name, _, tex = GetSpellInfo(id)
    spellLink:Set(id)
    if not name then
      icon:SetTexture(nil)
      nameFs:SetText("")
      Status(F("The game doesn't know the spell ID {1}.", id), false)
      return false
    end
    icon:SetTexture(tex)
    nameFs:SetText(F("{1}  |cff999999(ID {2})|r", name, id))
    if Cad.isBase[id] then
      Status("That spell is already a built-in cooldown (see Cooldown tracking).", false)
      return false
    end
    form.id = id
    local existing = Cad.db.customs[id]
    if existing then
      form.class = existing.class or form.class
      durEdit:SetText(tostring(existing.dur))
      buffEdit:SetText(existing.buff and tostring(existing.buff) or "")
      effectEdit:SetText(existing.effect and tostring(existing.effect) or "")
      goldCheck:SetChecked(Cad:BuffShown(id))
      Status("This is one of your custom cooldowns: edit it and press Add / Update.", true)
    else
      if IsSpellKnown and IsSpellKnown(id) and playerClass then form.class = playerClass end
      durEdit:SetText("")
      buffEdit:SetText("")
      effectEdit:SetText("")
      goldCheck:SetChecked(Cad:BuffShown(id))
      Status("Pick the class and set the cooldown (the game can't tell it from the spell), then press Add.", true)
    end
    classBtn:SetLabel(UI.ClassLabel(form.class))
    return true
  end

  Place(UI.Button(c, "Load", 70, 22, function() idEdit:ClearFocus(); Lookup() end), c, 430, -40)
  idEdit:SetScript("OnEnterPressed", function(self) self:ClearFocus(); Lookup() end)

  -- Shift+click on a spell while a box is focused inserts its link there
  if hooksecurefunc and ChatEdit_InsertLink then
    hooksecurefunc("ChatEdit_InsertLink", function(text)
      if not text then return end
      if idEdit:IsVisible() and idEdit:HasFocus() then
        idEdit:SetText(text)
        idEdit:ClearFocus()
        Lookup()
      elseif effectEdit:IsVisible() and effectEdit:HasFocus() then
        effectEdit:SetText(text)
        effectEdit:ClearFocus()
      end
    end)
  end

  Place(UI.Button(c, "Add / Update", 120, 24, function()
    if not form.id then Lookup() end
    if not form.id then return end
    local dur = tonumber(durEdit:GetText())
    local buffText = strtrim(buffEdit:GetText() or "")
    local buff = tonumber(buffText)
    if buffText ~= "" and not buff then Status("The buff duration must be a number.", false) return end
    local okEffect, effect = ReadEffect(effectEdit:GetText(), Status)
    if not okEffect then return end
    local ok, res = Cad:AddCustom(form.id, form.class, dur, buff, effect)
    if ok then
      Cad:SetBuffShown(form.id, goldCheck.checked)
      Status(F("Cooldown {1}. Tick it in Cooldown tracking to show it.", L(res)), true)
    else
      Status(res, false)
    end
  end), c, 160, -296)

  Place(UI.Button(c, "Clear", 80, 24, function()
    form.id, form.class = nil, playerClass or Cad.classOrder[1]
    idEdit:SetText("")
    durEdit:SetText("")
    buffEdit:SetText("")
    effectEdit:SetText("")
    goldCheck:SetChecked(true)
    icon:SetTexture(nil)
    nameFs:SetText("")
    spellLink:Set(nil)
    classBtn:SetLabel(UI.ClassLabel(form.class))
    Status("")
  end), c, 288, -296)

  -- List of the custom cooldowns of this profile
  local LIST_Y = 376
  UI.Section(c, "Your custom cooldowns", 10, -(LIST_Y - 28))
  local empty = Text(c, "None yet. Use the form above or /cad add <spell link or ID> <cooldown> <class>.",
    "GameFontHighlightSmall", C.dim)
  Place(empty, c, 10, -LIST_Y)

  local listRows = {}
  local function GetListRow(i)
    local row = listRows[i]
    if row then return row end
    row = CreateFrame("Frame", nil, c)
    row:SetHeight(26)
    row:SetPoint("TOPLEFT", c, "TOPLEFT", 10, -(LIST_Y + (i - 1) * 28))
    row:SetPoint("TOPRIGHT", c, "TOPRIGHT", -10, -(LIST_Y + (i - 1) * 28))
    UI.Flat(row, C.panel, C.border)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetWidth(20)
    row.icon:SetHeight(20)
    row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.tip = UI.IconTip(row, row.icon)

    row.text = Text(row, "", "GameFontHighlightSmall")
    row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.text:SetWidth(340)

    row.del = UI.Button(row, "Delete", 56, 20, function()
      local ok, res = Cad:RemoveCustom(row.id)
      if ok then
        if form.id == row.id then form.id = nil end
        Status("Custom cooldown removed.", true)
      else
        Status(res, false)
      end
    end)
    row.del:SetPoint("RIGHT", row, "RIGHT", -4, 0)

    row.edit = UI.Button(row, "Edit", 46, 20, function()
      idEdit:SetText(tostring(row.id))
      Lookup()
    end)
    row.edit:SetPoint("RIGHT", row.del, "LEFT", -4, 0)

    listRows[i] = row
    return row
  end

  local function RefreshList()
    local ids = {}
    for id in pairs(Cad.db.customs) do ids[#ids + 1] = id end
    table.sort(ids)
    for i, id in ipairs(ids) do
      local cd = Cad.db.customs[id]
      local row = GetListRow(i)
      row.id = id
      row.tip.spellID = id
      local _, _, tex = GetSpellInfo(id)
      row.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
      local extra = ""
      if cd.buff then extra = " - " .. F("buff {1}", UI.FormatDur(cd.buff)) end
      if cd.effect then extra = extra .. " (" .. F("effect {1}", GetSpellInfo(cd.effect) or cd.effect) .. ")" end
      row.text:SetText(format("%s  |cff999999%s - %s%s|r", cd.name or F("Spell {1}", id),
        UI.ClassLabel(cd.class), UI.FormatDur(cd.dur), extra))
      row:Show()
    end
    for i = #ids + 1, #listRows do listRows[i]:Hide() end
    if #ids == 0 then empty:Show() else empty:Hide() end
    tabs.SetHeight(c, LIST_Y + #ids * 28 + 20)
  end

  UI.OnRefresh(function()
    classBtn:SetLabel(UI.ClassLabel(form.class))
    RefreshList()
  end)

  -- Used by /cad add when the cooldown or the class weren't given
  Cad.cfgForm = {
    fill = function(id, class, dur, buff, effect)
      tabs.Show(1)
      idEdit:SetText(tostring(id))
      Lookup()
      if form.id then
        if class then form.class = class; classBtn:SetLabel(UI.ClassLabel(class)) end
        if dur then durEdit:SetText(tostring(dur)) end
        if buff then buffEdit:SetText(tostring(buff)) end
        if effect then effectEdit:SetText(tostring(effect)) end
      end
    end,
  }

  ---------------- tab 2: edit any spell (built-in ones: cooldown and buff; your custom ones: everything)
  local e = tabs.NewPanel(450)
  local ed = { class = playerClass or Cad.classOrder[1], id = nil }

  UI.Fit(Text(e, "Built-in spells: cooldown, buff duration and talents (blank = default; talents: blank = none). Your custom spells: everything.", "GameFontHighlightSmall", C.dim), e, 10, -10, 10, 200, 900)

  UI.Label(e, "Class", 10, -54)
  Place(UI.Choice(e, 180, classOptions,
    function() return ed.class end,
    function(v) ed.class = v; ed.id = nil; UI.RefreshAll() end), e, 160, -54)

  -- spells of the class, by the label shown in the list
  local spellLabels, spellByLabel = {}, {}
  local function LabelOf(sp)
    local name = sp.label and L(sp.label) or GetSpellInfo(sp.id) or sp.name or F("Spell {1}", sp.id)
    if sp.custom then name = name .. "  " .. L("[extra]") end
    if sp.changedBy then name = name .. "  " .. F("[{1}: edited]", (sp.changedBy:gsub("^%l", string.upper))) end
    if sp.edited then name = name .. "  " .. L("[edited]") end
    return name
  end
  local function BuildLabels()
    wipe(spellLabels)
    wipe(spellByLabel)
    for _, sp in ipairs(Cad.classSpells[ed.class] or {}) do
      local label = LabelOf(sp)
      spellLabels[#spellLabels + 1] = label
      spellByLabel[label] = sp.id
    end
    return spellLabels
  end

  local Status = MakeStatus(e, -392)

  UI.Label(e, "Spell", 10, -88)
  local pickedIcon = e:CreateTexture(nil, "ARTWORK")   -- icon of the chosen spell, next to the list
  pickedIcon:SetWidth(20)
  pickedIcon:SetHeight(20)
  pickedIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  Place(pickedIcon, e, 134, -89)
  local durEdit2, buffEdit2, effectEdit2, goldCheck2, talentEdit, talentInfo
  local info
  local function CurrentSpell() return ed.id and Cad.spells[ed.id] end

  local function ShowTalents(list)
    if list and #list > 0 then
      talentInfo:SetText(F("Needs one of: {1}", Cad.TalentLinks(list)))
    else
      talentInfo:SetText(L("No talent condition: the spell is always tracked."))
    end
  end

  -- are the typed values the ones already saved? (c = the saved custom cooldown / override; base = default talents)
  local function SameValues(c, dur, buff, effect, talents, baseTalents)
    if (c.dur or nil) ~= dur or (c.buff or nil) ~= buff or (c.effect or nil) ~= effect then return false end
    local cur = c.talents or baseTalents or {}
    if #cur ~= #talents then return false end
    local set = {}
    for _, id in ipairs(cur) do set[id] = true end
    for _, id in ipairs(talents) do if not set[id] then return false end end
    return true
  end

  -- what the status line says after saving: the talents as links
  local function TalentSummary(list)
    if list and #list > 0 then return F("Talents: {1}", Cad.TalentLinks(list)) end
    return L("No talent condition.")
  end

  local function LoadFields()
    local sp = CurrentSpell()
    if not sp then
      durEdit2:SetText(""); buffEdit2:SetText(""); effectEdit2:SetText("")
      talentEdit:SetText(""); talentInfo:SetText("")
      goldCheck2:SetChecked(true)
      info:SetText("")
      return
    end
    goldCheck2:SetChecked(Cad:BuffShown(sp.id))
    talentEdit:SetText(Cad.TalentIDs(sp.talents))
    ShowTalents(sp.talents)
    if sp.custom then
      local c2 = Cad.db.customs[sp.id]
      durEdit2:SetText(tostring(c2.dur))
      buffEdit2:SetText(c2.buff and tostring(c2.buff) or "")
      effectEdit2:SetText(c2.effect and tostring(c2.effect) or "")
      info:SetText(L("Custom spell."))
    else
      local o = Cad.db.overrides[sp.id]
      durEdit2:SetText((o and o.dur) and tostring(o.dur) or "")
      buffEdit2:SetText((o and o.buff) and tostring(o.buff) or "")
      effectEdit2:SetText("")
      local base = Cad.BASE_BUFF_DUR[sp.id]
      info:SetText(F("Default: cooldown {1}, buff {2}.{3}", UI.FormatDur(sp.baseDur),
        base and UI.FormatDur(base) or L("none"), sp.minus and (" " .. L("(the default cooldown is shortened by talents)")) or ""))
    end
  end

  Place(UI.Picker(e, 260, BuildLabels,
    function()
      local sp = CurrentSpell()
      return sp and LabelOf(sp) or "(choose a spell)"
    end,
    function(label)
      ed.id = spellByLabel[label]
      LoadFields()
      Status("")
      UI.RefreshAll()
    end,
    function(row, label)      -- every row of the list shows the spell's icon
      local id = spellByLabel[label]
      row.iconPath = id and select(3, GetSpellInfo(id)) or nil
    end), e, 160, -88)

  info = Text(e, "", "GameFontHighlightSmall", C.dim)
  UI.Fit(info, e, 10, -124, 10, 200, 900)

  UI.Label(e, "Cooldown (sec)", 10, -154)
  durEdit2 = UI.Edit(e, 80, 6)
  Place(durEdit2, e, 160, -154)
  UI.Label(e, "replaces the default value", 248, -154, 22, "GameFontHighlightSmall", C.dim)

  UI.Label(e, "Buff duration (sec)", 10, -186)
  buffEdit2 = UI.Edit(e, 80, 5)
  Place(buffEdit2, e, 160, -186)
  UI.Label(e, "the effect bar", 248, -186, 22, "GameFontHighlightSmall", C.dim)

  local effectLabel = UI.Label(e, "Effect (ID or link)", 10, -218)
  effectEdit2 = UI.Edit(e, 150, 200)
  Place(effectEdit2, e, 160, -218)
  local effectLink2 = SpellLink(e, 160, -243)
  FollowEffect(effectEdit2, effectLink2)

  -- effect bar on / off: saved at once (it is a profile setting for all zones)
  UI.Label(e, "Show effect bar", 10, -264)
  goldCheck2 = UI.CheckBox(e, 16, function(v)
    local sp = CurrentSpell()
    if sp then Cad:SetBuffShown(sp.id, v) end
  end)
  Place(goldCheck2, e, 160, -264)
  UI.Label(e, "untick to hide the effect bar of this cooldown", 188, -264, 22, "GameFontHighlightSmall", C.dim)

  -- talent conditions: the spell is tracked only for players with points in one of these talents (IDs or links, separated by commas)
  UI.Label(e, "Talents (IDs)", 10, -296)
  talentEdit = UI.Edit(e, 250, 120)
  Place(talentEdit, e, 160, -296)
  UI.Label(e, "blank = always tracked", 418, -296, 22, "GameFontHighlightSmall", C.dim)
  talentInfo = Text(e, "", "GameFontHighlightSmall")
  UI.Fit(talentInfo, e, 10, -324, 10, 200, 900)

  local applyBtn = UI.Button(e, "Apply", 100, 24, function()
    local sp = CurrentSpell()
    if not sp then Status("Choose a spell first.", false) return end
    local talents, terr = Cad.ParseTalents(talentEdit:GetText())
    if not talents then Status(terr, false) return end
    local durText, buffText = strtrim(durEdit2:GetText() or ""), strtrim(buffEdit2:GetText() or "")
    local dur, buff = tonumber(durText), tonumber(buffText)
    if durText ~= "" and not dur then Status("The cooldown must be a number.", false) return end
    if buffText ~= "" and not buff then Status("The buff duration must be a number.", false) return end
    if sp.custom then
      local okEffect, effect = ReadEffect(effectEdit2:GetText(), Status)
      if not okEffect then return end
      local c2 = Cad.db.customs[sp.id]
      if SameValues(c2, dur, buff, effect, talents) then Status("No changes.", true) return end
      local ok, res = Cad:AddCustom(sp.id, c2.class, dur, buff, effect, talents)
      Status(ok and (L("Custom cooldown updated.") .. " " .. TalentSummary(talents)) or res, ok)
      if ok then LoadFields() end
    else
      local o = Cad.db.overrides[sp.id]
      local newDur, newBuff = dur, buff
      if newDur == sp.baseDur then newDur = nil end
      if newBuff == Cad.BASE_BUFF_DUR[sp.id] then newBuff = nil end
      if SameValues(o or {}, newDur, newBuff, nil, talents, sp.baseTalents) then Status("No changes.", true) return end
      local ok, res = Cad:SetSpellEdit(sp.id, dur, buff, talents)
      Status(ok and (L("Saved. The spell is marked [edited] in Cooldown tracking.") .. " " .. TalentSummary(talents)) or res, ok)
      LoadFields()
    end
  end)
  Place(applyBtn, e, 160, -354)

  local restoreBtn = UI.Button(e, "Restore default", 130, 24, function()
    local sp = CurrentSpell()
    if not sp or sp.custom then return end
    Cad:ClearSpellEdit(sp.id)
    LoadFields()
    Status("Back to the default values.", true)
  end)
  Place(restoreBtn, e, 268, -354)

  local deleteBtn = UI.Button(e, "Delete spell", 110, 24, function()
    local sp = CurrentSpell()
    if not sp or not sp.custom then return end
    local ok, res = Cad:RemoveCustom(sp.id)
    ed.id = nil
    LoadFields()
    Status(ok and "Custom cooldown removed." or res, ok)
  end)
  Place(deleteBtn, e, 268, -354)

  UI.OnRefresh(function()
    if ed.id and not Cad.spells[ed.id] then ed.id = nil; LoadFields() end   -- profile switched / spell removed
    local sp = CurrentSpell()
    local custom = sp and sp.custom
    pickedIcon:SetTexture(sp and select(3, GetSpellInfo(sp.id)) or nil)
    if custom then effectLabel:Show(); effectEdit2:Show(); effectLink2:Show(); restoreBtn:Hide(); deleteBtn:Show()
    else
      effectLabel:Hide(); effectEdit2:Hide(); effectLink2:Hide(); deleteBtn:Hide()
      if sp then restoreBtn:Show() else restoreBtn:Hide() end   -- (SetShown doesn't exist in 3.3.5)
    end
  end)

  ---------------- tab 3: cooldowns brought by modules (switch each on / off)
  local mp = tabs.NewPanel(120)
  UI.Section(mp, "Modules cooldowns and changes", 10, -10)
  local mEmpty = Text(mp, "No module brings cooldowns or spell changes (a module that does adds them here, to switch each one on or off).", "GameFontHighlightSmall", C.dim)
  Place(mEmpty, mp, 10, -40)
  local mRows = {}
  local function ModuleRow(i)
    local row = mRows[i]
    if row then return row end
    row = CreateFrame("Frame", nil, mp)
    row:SetHeight(26)
    row:SetPoint("TOPLEFT", mp, "TOPLEFT", 10, -(40 + (i - 1) * 28))
    row:SetPoint("TOPRIGHT", mp, "TOPRIGHT", -10, -(40 + (i - 1) * 28))
    UI.Flat(row, C.panel, C.border)
    row.check = UI.CheckBox(row, 16, function(v)
      if row.chg then Cad:SetModuleChange(row.chg, v); UI.RefreshAll()
      elseif row.id then Cad:SetModuleSpell(row.id, v); UI.RefreshAll() end
    end)
    row.check:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetWidth(20)
    row.icon:SetHeight(20)
    row.icon:SetPoint("LEFT", row.check, "RIGHT", 8, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.tip = UI.IconTip(row, row.icon)
    row.text = Text(row, "", "GameFontHighlightSmall")
    row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.text:SetWidth(440)
    mRows[i] = row
    return row
  end
  UI.OnRefresh(function()
    local ids = {}
    for id in pairs(Cad.moduleSpells) do ids[#ids + 1] = id end
    -- by class (the order of the class lists), then by name
    local classPos = {}
    for k, cl in ipairs(Cad.classOrder) do classPos[cl] = k end
    table.sort(ids, function(a, b)
      local ma, mb = Cad.moduleSpells[a], Cad.moduleSpells[b]
      local ca, cb = classPos[ma.class] or 99, classPos[mb.class] or 99
      if ca ~= cb then return ca < cb end
      local na, nb = GetSpellInfo(a) or ma.name or "", GetSpellInfo(b) or mb.name or ""
      if na ~= nb then return na < nb end
      return a < b
    end)
    for i, id in ipairs(ids) do
      local m = Cad.moduleSpells[id]
      local row = ModuleRow(i)
      row.chg = nil
      row.id = id
      row.tip.spellID = id
      local name, _, tex = GetSpellInfo(id)
      row.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
      row.text:SetText(format("%s  |cff999999%s - %s - %s|r", name or m.name or F("Spell {1}", id),
        UI.ClassLabel(m.class), UI.FormatDur(m.dur), m.module or "?"))
      row.check:SetChecked(Cad:ModuleSpellOn(id))
      row:Show()
    end
    -- changes a module brings for spells that already exist (cooldown / effect / talent reductions)
    local nRows = #ids
    local function Describe(ch)
      local parts = {}
      if ch.dur then parts[#parts + 1] = F("cooldown {1}", UI.FormatDur(ch.dur)) end
      if ch.buff then parts[#parts + 1] = F("effect {1}", UI.FormatDur(ch.buff)) end
      for _, m in ipairs(ch.minus or {}) do
        local v = m.sec or m.pct
        local txt = {}
        if type(v) == "table" then
          local sum = 0
          for j = 1, #v do sum = sum + v[j]; txt[#txt + 1] = tostring(sum) end
        else
          txt[1] = tostring(v)
        end
        parts[#parts + 1] = F("talent {1}: -{2}{3}", GetSpellInfo(m.talent) or tostring(m.talent), table.concat(txt, "/"), m.pct and "%" or " s")
      end
      return table.concat(parts, ", ")
    end
    for _, mc in ipairs(Cad.moduleChanges) do
      local cids = {}
      for id in pairs(mc.changes) do cids[#cids + 1] = id end
      table.sort(cids)
      local def
      for _, d in ipairs(Cad.resetModules) do if d.id == mc.module then def = d end end
      for _, id in ipairs(cids) do
        nRows = nRows + 1
        local row = ModuleRow(nRows)
        row.id = nil
        row.chg = mc.module .. ":" .. id
        row.tip.spellID = id
        local name, _, tex = GetSpellInfo(id)
        row.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.text:SetText(format("%s  |cff999999%s - %s%s|r", name or F("Spell {1}", id), Describe(mc.changes[id]),
          (def and def.label) or mc.module, Cad:ModOpt(mc.module, mc.default) and "" or " - " .. L("module off")))
        row.check:SetChecked(Cad:ModuleChangeOn(row.chg))
        row:Show()
      end
    end
    for i = nRows + 1, #mRows do mRows[i]:Hide() end
    if nRows == 0 then mEmpty:Show() else mEmpty:Hide() end
    tabs.SetHeight(mp, 50 + nRows * 28 + 20)
  end)

  tabs.Show(1)
end, "spells")

---------------------------------------------------------------------
-- Profiles
---------------------------------------------------------------------
-- A tree of tick boxes (to choose what to export / import).
-- nodes = { { key, label, children = { ... } }, ... }; the leaves (no children) are the things to tick.
local function BuildCheckTree(parent, height)
  local t = { sel = {}, expanded = {}, nodes = {}, rows = {} }
  local box = CreateFrame("Frame", nil, parent)
  box:SetHeight(height)
  UI.Flat(box, C.field, C.border)
  local holder = CreateFrame("Frame", nil, box)
  holder:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -3)
  holder:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
  local sc = UI.Scroll(holder)
  t.box = box

  -- the leaves that can be ticked (a `disabled` leaf is shown in grey and never ticked)
  local function Leaves(node, out)
    if node.children then
      for _, ch in ipairs(node.children) do Leaves(ch, out) end
    elseif not node.disabled then
      out[#out + 1] = node.key
    end
    return out
  end

  local function Count(node)
    local keys = Leaves(node, {})
    local on = 0
    for _, k in ipairs(keys) do
      if t.sel[k] then on = on + 1 end
    end
    return on, #keys
  end

  local visible = {}
  local function Flatten(list, depth)
    for _, node in ipairs(list) do
      local entry = { node = node, depth = depth }
      visible[#visible + 1] = entry
      if node.children then
        local open = t.expanded[node.key]
        if open == nil then open = depth < 2 end
        entry.open = open
        if open then Flatten(node.children, depth + 1) end
      end
    end
  end

  local function GetRow(i)
    local r = t.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, sc.child)
    r:SetHeight(22)
    r:SetHighlightTexture(UI.FLAT)
    r:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.06)
    r.mark = Text(r, "", "GameFontNormal", C.gold)
    r.check = UI.CheckBox(r, 16, function(v)
      if not r.node then return end
      for _, k in ipairs(Leaves(r.node, {})) do t.sel[k] = v end
      t:Refresh()
    end)
    r.label = Text(r, "")
    r.label:SetPoint("LEFT", r.check, "RIGHT", 6, 0)
    r.labelColor = { r.label:GetTextColor() }
    r.count = Text(r, "", "GameFontHighlightSmall", C.dim)
    r.count:SetPoint("LEFT", r.label, "RIGHT", 8, 0)
    r:SetScript("OnClick", function(self)
      if self.node and self.node.children then
        t.expanded[self.node.key] = not self.open
        t:Refresh()
      end
    end)
    t.rows[i] = r
    return r
  end

  function t:Refresh()
    wipe(visible)
    Flatten(t.nodes, 0)
    for i, v in ipairs(visible) do
      local r = GetRow(i)
      r.node, r.open = v.node, v.open
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", sc.child, "TOPLEFT", 0, -(i - 1) * 22)
      r:SetPoint("TOPRIGHT", sc.child, "TOPRIGHT", 0, -(i - 1) * 22)
      local x = v.depth * 18
      r.mark:ClearAllPoints()
      r.mark:SetPoint("LEFT", r, "LEFT", x + 4, 0)
      r.mark:SetText(v.node.children and (v.open and "-" or "+") or "")
      r.check:ClearAllPoints()
      r.check:SetPoint("LEFT", r, "LEFT", x + 20, 0)
      local on, total = Count(v.node)
      r.check:SetChecked(total > 0 and on == total)
      r.label:SetText(L(v.node.label))
      local grey = v.node.disabled or (v.node.children and total == 0)
      if grey then r.label:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
      else r.label:SetTextColor(r.labelColor[1], r.labelColor[2], r.labelColor[3]) end
      if v.node.children then r.count:SetText(total > 0 and format("(%d/%d)", on, total) or "")
      else r.count:SetText(v.node.note and L(v.node.note) or "") end
      r:Show()
    end
    for i = #visible + 1, #t.rows do t.rows[i]:Hide() end
    sc:SetContentHeight(#visible * 22 + 4)
  end

  -- keeps the ticks of the keys that still exist; new keys start as defaultOn
  function t:SetNodes(nodes, defaultOn)
    t.nodes = nodes
    local present = {}
    local function Walk(node)
      if node.children then
        for _, ch in ipairs(node.children) do Walk(ch) end
      elseif not node.disabled then
        present[node.key] = true
        if t.sel[node.key] == nil then t.sel[node.key] = defaultOn and not node.defOff end   -- defOff: starts unticked (positions)
      end
    end
    for _, n in ipairs(nodes) do Walk(n) end
    for k in pairs(t.sel) do
      if not present[k] then t.sel[k] = nil end
    end
    t:Refresh()
  end

  function t:Reset() wipe(t.sel) end
  function t:SetAll(v)
    for k in pairs(t.sel) do t.sel[k] = v end
    t:Refresh()
  end
  function t:Selected()
    local o, any = {}, false
    for k, v in pairs(t.sel) do
      if v then o[k] = true; any = true end
    end
    return o, any
  end
  return t
end

-- multi-line text box in a scroll (to copy / paste the export text); returns the EditBox
local function BuildTextBox(parent, y, height)
  local box = CreateFrame("Frame", nil, parent)
  box:SetHeight(height)
  box:SetPoint("TOPLEFT", parent, "TOPLEFT", 10, y)
  box:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -10, y)
  UI.Flat(box, C.field, C.border)
  local holder = CreateFrame("Frame", nil, box)
  holder:SetPoint("TOPLEFT", box, "TOPLEFT", 4, -4)
  holder:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -4, 4)
  local sc = UI.Scroll(holder)
  local eb = CreateFrame("EditBox", nil, sc.child)
  eb:SetMultiLine(true)
  eb:SetFontObject(UI.FontObject("GameFontHighlightSmall"))
  eb:SetPoint("TOPLEFT", sc.child, "TOPLEFT", 0, 0)
  eb:SetPoint("TOPRIGHT", sc.child, "TOPRIGHT", 0, 0)
  eb:SetHeight(600)
  eb:SetHitRectInsets(0, 0, 0, 600 - (height - 8))   -- the tall edit box must not catch clicks meant for what is below
  eb:SetAutoFocus(false)
  eb:SetMaxLetters(0)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  sc:SetContentHeight(600)
  sc.sf:EnableMouse(true)
  sc.sf:SetScript("OnMouseDown", function() eb:SetFocus() end)
  return eb
end

local function SpellLabel(id, c)
  local name = GetSpellInfo(id)
  return (name or (c and c.name) or F("Spell {1}", id)) .. "  |cff999999(" .. id .. ")|r"
end

-- Group node "key" with one child per id of `set` (sorted); withData: the set's value is passed to SpellLabel.
-- known(id) (optional) false = the game does not know that spell (its module is not installed): grey leaf, not tickable
local function IdGroup(children, key, label, set, withData, known)
  local ids = {}
  for id in pairs(set) do ids[#ids + 1] = id end
  if #ids == 0 then return end
  table.sort(ids)
  local g = { key = key, label = label, children = {} }
  for _, id in ipairs(ids) do
    local leaf = { key = key .. ":" .. id, label = SpellLabel(id, withData and set[id] or nil) }
    if known and not known(id) then leaf.disabled = true; leaf.note = "spell not available (module not installed)" end
    g.children[#g.children + 1] = leaf
  end
  children[#children + 1] = g
end

-- The export / import tree follows the config window: Spells, Bars, Cooldown reset, Communication, Icons, then the zones.
-- Positions on screen are separate leaves and start unticked (`defOff`).
local LBL_LOOK = "Look (size, layout, growth, texture, font, opacity)"
local LBL_RESET = "Cooldown reset rules (enable, sources, spells not reset)"

-- Groups of the modules (Communication, Icons ...). `packMods` = nil when exporting (every registered part exists);
-- when importing, a registered module shows the parts the text holds and a module that is not installed shows them in grey.
local function ModuleNodes(ch, packMods)
  local shown = {}
  local function Add(id, label, kids)
    if #kids > 0 then ch[#ch + 1] = { key = "mod:" .. id, label = label, children = kids } end
  end
  for _, def in ipairs(Cad:ExportModuleList()) do
    shown[def.id] = true
    local m = packMods and packMods[def.id]
    local kids = {}
    if not packMods or (m and not m._missing) then
      for _, part in ipairs(def.parts) do
        if not packMods or m[part.key] then
          kids[#kids + 1] = { key = "mod:" .. def.id .. ":" .. part.key, label = part.label, defOff = part.defOff }
        end
      end
    end
    Add(def.id, def.label, kids)
  end
  if packMods then
    local ids = {}
    for id in pairs(packMods) do if not shown[id] then ids[#ids + 1] = id end end
    table.sort(ids)
    for _, id in ipairs(ids) do
      local m, kids = packMods[id], {}
      local keys = {}
      for key in pairs(m._labels or {}) do keys[#keys + 1] = key end
      table.sort(keys)
      for _, key in ipairs(keys) do
        kids[#kids + 1] = { key = "mod:" .. id .. ":" .. key, label = m._labels[key], disabled = true, note = "module not installed" }
      end
      Add(id, m._label or id, kids)
    end
  end
end

-- Adds the common groups; `has(key)` says which leaves exist, `customs` / `edits` are the custom / edited spell sets
local function CommonNodes(ch, has, customs, edits, packMods)
  local spells = { key = "spells", label = "Spells", children = {} }
  local sk = spells.children
  if has("tracking") then sk[#sk + 1] = { key = "tracking", label = "Cooldown tracking: effect bar of each spell" } end
  if has("modoff") then sk[#sk + 1] = { key = "modoff", label = "Module cooldowns (on / off)" } end
  if has("roles") then sk[#sk + 1] = { key = "roles", label = "Role filter (and unknown role)" } end
  IdGroup(sk, "customs", "Custom cooldowns", customs, true)
  IdGroup(sk, "edits", "Edited default spells", edits, false, packMods and function(id) return Cad.spells[id] ~= nil end or nil)
  if #sk > 0 then ch[#ch + 1] = spells end
  local bars = { key = "appearance", label = "Bars", children = {} }
  local bk = bars.children
  if has("look") then bk[#bk + 1] = { key = "look", label = "Look (default for all zones, effect bar)" } end
  if has("players") then bk[#bk + 1] = { key = "players", label = "Players (offline delay, dim range)" } end
  if has("clicks") then bk[#bk + 1] = { key = "clicks", label = "Click actions and messages" } end
  if #bk > 0 then ch[#ch + 1] = bars end
  if has("reset") then ch[#ch + 1] = { key = "reset", label = LBL_RESET } end
  ModuleNodes(ch, packMods)
end

local function ZoneLeaves(i, has)
  local kids = {}
  if has.on then kids[#kids + 1] = { key = "zone:" .. i .. ":on", label = "On / Off" } end
  if has.cds then kids[#kids + 1] = { key = "zone:" .. i .. ":cds", label = "Tracked cooldowns" } end
  if has.look then kids[#kids + 1] = { key = "zone:" .. i .. ":look", label = LBL_LOOK } end
  if has.pos then kids[#kids + 1] = { key = "zone:" .. i .. ":pos", label = "Position on screen", defOff = true } end
  return kids
end

-- what the active profile has, as a tree to export
local function ExportNodes()
  local p = Cad.db
  local root = { key = "root", label = F("Profile: {1}", Cad.profileName or "?"), children = {} }
  CommonNodes(root.children, function() return true end, p.customs, p.overrides, nil)
  local zg = { key = "zones", label = "Zones", children = {} }
  for i, z in ipairs(p.zones) do
    zg.children[#zg.children + 1] = { key = "zone:" .. i, label = Cad.ZoneName(z, i),
      children = ZoneLeaves(i, { on = true, cds = true, look = true, pos = true }) }
  end
  root.children[#root.children + 1] = zg
  return { root }
end

-- what an export text holds, as a tree to import
local function ImportNodes(pack, rootLabel)
  local root = { key = "root", label = rootLabel or "Imported text", children = {} }
  local ch = root.children
  CommonNodes(ch, function(k) return pack[k] ~= nil end, pack.customs, pack.edits, pack.mods or {})
  if #pack.zones > 0 then
    local zg = { key = "zones", label = "Zones (added as new zones)", children = {} }
    for i, z in ipairs(pack.zones) do
      local kids = ZoneLeaves(i, { on = z.on ~= nil, cds = z.tracked ~= nil, look = z.aspect ~= nil, pos = z.pos ~= nil })
      if #kids > 0 then
        zg.children[#zg.children + 1] = { key = "zone:" .. i, label = Cad.ZoneName(z, i), children = kids }
      end
    end
    if #zg.children > 0 then ch[#ch + 1] = zg end
  end
  if #ch == 0 then return {} end
  return { root }
end

-- asks before overwriting the active profile; fn runs if the user accepts
local function ConfirmApply(fn)
  UI.Confirm(F("This will OVERWRITE settings of the profile \"{1}\" with the parts you ticked (zones are added as new zones). Continue?",
    Cad.profileName or "?"), "Overwrite", fn, true)
end

local function ReportApply(done, skipped, zones, missing)
  local msg = format("imported %d item%s into \"%s\"", done, done == 1 and "" or "s", Cad.profileName)
  if zones > 0 then msg = msg .. format(" (%d new zone%s)", zones, zones == 1 and "" or "s") end
  if skipped > 0 then msg = msg .. format("; %d skipped (already there or too many zones)", skipped) end
  Cad.Print(msg .. ".")
  if (missing or 0) > 0 then
    Cad.Print(F("{1} spell(s) of the text were left out: this game does not know them (the module that brings them is not installed).", missing))
  end
end

-- Window to copy PARTS of another profile into the active one: the same tree as importing
local copyDialog

local function ShowCopyDialog(src)
  local pack, err = Cad:PackOfProfile(src)
  if not pack then Cad.Print(L(err)) return end
  if not copyDialog then
    local d = UI.Window("CadenceCopy", 400, 480, "FULLSCREEN_DIALOG")
    d:Hide()
    d.sub = Text(d, "", "GameFontHighlightSmall", C.dim)
    d.sub:SetWidth(370)
    Place(d.sub, d, 14, -40)
    d.tree = BuildCheckTree(d, 300)
    d.tree.box:SetPoint("TOPLEFT", d, "TOPLEFT", 12, -78)
    d.tree.box:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -12, 90)
    local function Btn(label, w, x, y, onClick)
      local b = UI.Button(d, label, w, 24, onClick)
      b:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", x, y)
    end
    Btn("Select all", 90, 14, 54, function() d.tree:SetAll(true) end)
    Btn("Select none", 90, 110, 54, function() d.tree:SetAll(false) end)
    Btn("Copy selected", 130, 14, 16, function()
      local sel, any = d.tree:Selected()
      if not any then Cad.Print("tick at least one thing to copy.") return end
      ConfirmApply(function()
        local ok, done, skipped, zones, missing = Cad:ApplyImport(d.pack, sel)
        if ok then
          ReportApply(done, skipped, zones, missing)
          d:Hide()
          UI.RefreshAll()
        end
      end)
    end)
    Btn("Cancel", 110, 150, 16, function() d:Hide() end)
    tinsert(UISpecialFrames, "CadenceCopy")
    copyDialog = d
  end
  local d = copyDialog
  d.pack = pack
  d.title:SetText(F("Copy from \"{1}\"", src))
  d.sub:SetText(F("Tick what you want to copy into the active profile \"{1}\". Zones are added as new zones. Positions on screen start unticked.", Cad.profileName or "?"))
  d.tree:Reset()
  d.tree:SetNodes(ImportNodes(pack, F("Profile: {1}", src)), true)
  d:Show()
end

function Cad.cfgHideCopy()
  if copyDialog then copyDialog:Hide() end
end

AddPage("profiles", "Profiles", "Profiles", function(s)
  local tabs = MakeTabs(s, { "Select profile", "Export", "Import" })

  ---------------- tab 1: select / manage the profile
  local c = tabs.NewPanel(350)
  local title = UI.Section(c, "", 10, -10)

  -- Profile list (click one to use it)
  local listBox = CreateFrame("Frame", nil, c)
  listBox:SetHeight(120)
  listBox:SetPoint("TOPLEFT", c, "TOPLEFT", 10, -34)
  listBox:SetPoint("TOPRIGHT", c, "TOPRIGHT", -10, -34)
  UI.Flat(listBox, C.field, C.border)
  local holder = CreateFrame("Frame", nil, listBox)
  holder:SetPoint("TOPLEFT", listBox, "TOPLEFT", 3, -3)
  holder:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -3, 3)
  local list = UI.Scroll(holder)

  local buttons = {}
  local function GetProfileButton(i)
    local b = buttons[i]
    if b then return b end
    b = CreateFrame("Button", nil, list.child)
    b:SetHeight(22)
    b:SetPoint("TOPLEFT", list.child, "TOPLEFT", 0, -(i - 1) * 22)
    b:SetPoint("TOPRIGHT", list.child, "TOPRIGHT", 0, -(i - 1) * 22)
    b:SetHighlightTexture(UI.FLAT)
    b:GetHighlightTexture():SetVertexColor(1, 0.82, 0, 0.15)
    b.text = Text(b, "")
    b.text:SetPoint("LEFT", b, "LEFT", 8, 0)
    b:SetScript("OnClick", function(self) Cad:SwitchProfile(self.profile) end)
    buttons[i] = b
    return b
  end

  UI.Label(c, "Name", 10, -166)
  local nameEdit = UI.Edit(c, 170, 24)
  UI.Fit(nameEdit, c, 60, -166, 10, 120, 300)

  local function Result(ok, res)
    if not ok then Cad.Print(L(res)) end
    return ok
  end

  -- row of actions: create / duplicate / rename on the left, the destructive ones (red) on the right
  Place(UI.Button(c, "New", 70, 22, function()
    if Result(Cad:CreateProfile(nameEdit:GetText(), false)) then nameEdit:SetText("") end
  end), c, 10, -196)
  Place(UI.Button(c, "Copy", 70, 22, function()
    if Result(Cad:CreateProfile(nameEdit:GetText(), true)) then nameEdit:SetText("") end
  end), c, 86, -196)
  Place(UI.Button(c, "Rename", 80, 22, function()
    if Result(Cad:RenameProfile(Cad.profileName, nameEdit:GetText())) then nameEdit:SetText("") end
  end), c, 162, -196)
  local delBtn = UI.Button(c, "Delete", 70, 22, function()
    local name = Cad.profileName
    UI.Confirm(F("Delete the profile \"{1}\"?", name or "?"), "Delete", function()
      local ok, res = Cad:DeleteProfile(name)
      if not ok then Cad.Print(L(res)) end
    end, true)
  end)
  delBtn.text:SetTextColor(C.bad[1], C.bad[2], C.bad[3])
  Place(delBtn, c, 254, -196)
  local resetBtn = UI.Button(c, "Reset", 70, 22, function()
    UI.Confirm(F("Reset the profile \"{1}\" to the default settings? Its custom cooldowns will be removed too.",
      Cad.profileName or "?"), "Reset", function() Cad:ResetProfile() end, true)
  end)
  resetBtn.text:SetTextColor(C.bad[1], C.bad[2], C.bad[3])
  Place(resetBtn, c, 330, -196)

  Place(UI.Button(c, "Copy settings from...", 180, 22, function(self)
    local others = {}
    for _, n in ipairs(Cad:GetProfileNames()) do
      if n ~= Cad.profileName then others[#others + 1] = n end
    end
    if #others == 0 then Cad.Print("there is no other profile to copy from.") return end
    UI.OpenList(self, others, nil, function(name) ShowCopyDialog(name) end)
  end), c, 10, -226)

  local hint = Text(c, "New = default settings, Copy = duplicate the active profile, Rename = give the active profile the name written above, Copy settings from... = copy the parts you tick (zones, custom cooldowns, look...) from another profile. Delete and Reset act on the active profile.",
    "GameFontHighlightSmall", C.dim)
  UI.Fit(hint, c, 10, -262, 10, 200, 900)

  UI.OnRefresh(function()
    title:SetText(F("Active profile: |cff33ff33{1}|r", Cad.profileName or "?"))
    local names = Cad:GetProfileNames()
    for i, name in ipairs(names) do
      local b = GetProfileButton(i)
      b.profile = name
      if name == Cad.profileName then
        b.text:SetText(name .. "  |cff33ff33" .. L("(active)") .. "|r")
      else
        b.text:SetText(name)
      end
      b:Show()
    end
    for i = #names + 1, #buttons do buttons[i]:Hide() end
    list:SetContentHeight(#names * 22)
  end)

  ---------------- tab 2: export (tree of what to export)
  local ex = tabs.NewPanel(480)
  Place(Text(ex, "Tick what you want to export. The root ticks everything; positions on screen start unticked (tick them if you want them). A zone is exported with its name.", "GameFontHighlightSmall", C.dim), ex, 10, -10)
  local exTree = BuildCheckTree(ex, 250)
  exTree.box:SetPoint("TOPLEFT", ex, "TOPLEFT", 10, -32)
  exTree.box:SetPoint("TOPRIGHT", ex, "TOPRIGHT", -10, -32)
  Place(UI.Button(ex, "Select all", 90, 22, function() exTree:SetAll(true) end), ex, 10, -290)
  Place(UI.Button(ex, "Select none", 90, 22, function() exTree:SetAll(false) end), ex, 106, -290)
  local exBox = BuildTextBox(ex, -352, 90)
  local function DoExport()
    local sel = exTree:Selected()
    local text, err = Cad:BuildExport(sel)
    if not text then Cad.Print(L(err)) return end
    exBox:SetText(text)
    exBox:SetFocus()
    exBox:HighlightText()
    Cad.Print("exported: press Ctrl+C to copy the text.")
  end
  Place(UI.Button(ex, "Export", 90, 22, DoExport), ex, 202, -290)
  -- right click > Export on a zone of the tree: only that zone ticked, text ready to copy
  Cad.cfgExportZone = function(zi)
    tabs.Show(2)
    exTree:SetAll(false)
    exTree.sel["zone:" .. zi .. ":look"] = true
    exTree.sel["zone:" .. zi .. ":pos"] = true
    exTree.sel["zone:" .. zi .. ":cds"] = true
    exTree:Refresh()
    DoExport()
  end
  UI.Section(ex, "Text to copy", 10, -328)
  local lastZones
  UI.OnRefresh(function()
    if lastZones ~= #Cad.db.zones then exTree:Reset(); lastZones = #Cad.db.zones end   -- zone numbers moved
    exTree:SetNodes(ExportNodes(), true)
  end)

  ---------------- tab 3: import (paste, read, tick what to take)
  local im = tabs.NewPanel(570)
  Place(Text(im, "Paste an export text (CAD2:), press Read, tick what you want and press Import.", "GameFontHighlightSmall", C.dim), im, 10, -10)
  local imBox = BuildTextBox(im, -32, 90)
  local imTree = BuildCheckTree(im, 220)
  imTree.box:SetPoint("TOPLEFT", im, "TOPLEFT", 10, -164)
  imTree.box:SetPoint("TOPRIGHT", im, "TOPRIGHT", -10, -164)
  local imStatus = Text(im, "", "GameFontHighlightSmall", C.dim)
  UI.Fit(imStatus, im, 108, -137, 10, 100, 700)
  local pack, readText
  Place(UI.Button(im, "Read text", 90, 22, function()
    local text = imBox:GetText() or ""
    local res, err = Cad:ParseImport(text)
    if not res then
      pack, readText = nil, nil
      imTree:SetNodes({}, true)
      imStatus:SetText("|cffff8080" .. L(err) .. "|r")
      Cad.Print(L(err))
      return
    end
    pack, readText = res, text
    imTree:Reset()
    imTree:SetNodes(ImportNodes(res), true)
    imStatus:SetText(L("Text read. Tick what to import."))
  end), im, 10, -132)
  local newCheck = UI.Check(im, "Import into a NEW profile called:",
    function() return im.asNew end, function(v) im.asNew = v end)
  Place(newCheck, im, 10, -394)
  local newName = UI.Edit(im, 170, 24)
  newName:SetPoint("LEFT", newCheck.label, "RIGHT", 12, 0)
  Place(UI.Button(im, "Select all", 90, 22, function() imTree:SetAll(true) end), im, 10, -426)
  Place(UI.Button(im, "Select none", 90, 22, function() imTree:SetAll(false) end), im, 106, -426)
  Place(UI.Button(im, "Import selected", 130, 22, function()
    if not pack then Cad.Print("paste a text and press Read first.") return end
    if (imBox:GetText() or "") ~= readText then Cad.Print("the text changed: press Read again.") return end
    local sel, any = imTree:Selected()
    if not any then Cad.Print("tick at least one thing to import.") return end
    local function Done(done, skipped, zones, missing)
      ReportApply(done, skipped, zones, missing)
      imStatus:SetText(L("Done."))
      UI.RefreshAll()
    end
    if im.asNew then
      local name = strtrim(newName:GetText() or "")
      if name == "" then name = "Imported" end
      local ok, res = Cad:CreateProfile(name, false)   -- creates it and makes it the active one
      if not ok then Cad.Print(L(res)) return end
      newName:SetText("")
      local ok2, done, skipped, zones, missing = Cad:ApplyImport(pack, sel, true)
      if ok2 then Done(done, skipped, zones, missing) end
    else
      ConfirmApply(function()
        local ok2, done, skipped, zones, missing = Cad:ApplyImport(pack, sel)
        if ok2 then Done(done, skipped, zones, missing) end
      end)
    end
  end), im, 202, -426)
  UI.Fit(Text(im, "Without the NEW profile option, the ticked parts go into the active profile: what you tick (role filter, reset rules, click actions, bar look, Communication, Icons ...) replaces its own (you are asked first), zones are added as new zones at the end, and a custom cooldown it already has is not replaced. Grey items cannot be imported (their module is not installed). With the NEW profile option, a new profile is created, made active, and the zones of the text replace its empty default zone.", "GameFontHighlightSmall", C.dim), im, 10, -458, 10, 200, 900)

  tabs.Show(1)
end, "general")
