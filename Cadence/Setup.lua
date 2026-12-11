-- Setup.lua
-- First-run window: asks whether the server resets the cooldowns, sets the reset source, and shows a short guide.
-- It opens by itself once on a new installation (Cad.root.setupDone), and again from Options > Tools (Run setup again).
local _, Cad = ...
local UI = Cad.UI
local C = UI.C
local L = Cad.L

local win

local W = 620
local PAD = 16
local GOLD = "|cffffd100"
local PLUS = 2   -- the texts of this window are 2 points bigger than the usual ones

local function Sources()
  local list = {}
  for _, m in ipairs(Cad.resetModules or {}) do
    list[#list + 1] = { m.id, m.label, m.description or "" }
  end
  if _G.DBM then
    list[#list + 1] = { "dbm", "DBM (boss kill / wipe)", "Resets the bars when DBM reports a boss kill or a wipe." }
  else
    list[#list + 1] = { "dbm", "DBM (not installed)", "Needs the DBM addon: without it nothing resets with this option." }
  end
  list[#list + 1] = { "compare", "Comparison (several cooldowns ready at once)",
    "Resets the bars when several of your cooldowns become ready at once (only yours)." }
  return list
end

local function CurrentSource()
  local db = Cad.db
  if not db or not db.resetEnabled then return nil end
  if db.resetDBM then return "dbm" end
  if db.resetCompare then return "compare" end
  for _, m in ipairs(Cad.resetModules or {}) do
    if Cad:ModOpt(m.id, m.default) then return m.id end
  end
  return nil
end

local TIP_TEXT = "Tip: " .. GOLD .. "Ctrl + Alt + click|r on a bar to move its zone (click again to lock it)."

local GUIDE = {
  "Click a bar to whisper the player or to send the message to the group / raid.",
  "Add multiple zones of bars, each with its own tracking.",
  "Includes a WeakAura for teammates who don't have the addon: Communication > WeakAura alert.",
  "You can add new spells, even custom ones if your server has them.",
  "",
  GOLD .. "/cad|r  opens and closes the configuration window.",
  GOLD .. "/cad help|r  lists every command.",
  "",
  "And many more options in " .. GOLD .. "/cad|r.",
}

local UNSURE_TEXT = "Nothing changes. You can set it later in " .. GOLD .. "/cad > Cooldown reset > Reset rules|r."

-- text with a game font object, +PLUS points
local function Txt(parent, text, fontName, color)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  local path, size, flags = UI.FontObject(fontName):GetFont()
  fs:SetFont(path, size + PLUS, flags)
  fs:SetJustifyH("LEFT")
  color = color or { 1, 1, 1 }
  fs:SetTextColor(color[1], color[2], color[3])
  if text then fs:SetText(L(text)) end
  return fs
end

local function Build()
  local f, bar = UI.Window("CadenceSetup", W, 400, "FULLSCREEN")
  f.title:SetText(L("Welcome to Cadence Cooldown Tracker"))
  f:SetClampedToScreen(true)
  f.st = { has = "unsure", src = nil }

  local function Para(parent, text, x, y, width, color)
    local t = Txt(parent, text, "GameFontHighlightSmall", color)
    t:SetWidth(width or (W - 2 * PAD))
    t:SetJustifyV("TOP")
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    return t
  end
  local function Sub(parent, text, x, y)
    local t = Txt(parent, text, "GameFontNormalSmall", { 1, 0.82, 0 })
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    return t
  end
  local function Lbl(parent, text, x, y)
    local t = Txt(parent, text, "GameFontHighlightSmall")
    t:SetPoint("LEFT", parent, "TOPLEFT", x, y - 11)
    return t
  end
  local function Section(parent, text, x, y)
    local fs = UI.Section(parent, text, x, y)
    local path, size, flags = UI.FontObject("GameFontNormal"):GetFont()
    fs:SetFont(path, size + PLUS, flags)
    return fs
  end

  local get = function(k) return Cad.db[k] end
  local set = function(k, v) Cad:SetDisplay(k, v) end
  local IN = 14   -- left margin inside a box

  -- language of the window: in the title bar, left of the close button (the change is used after reloading).
  -- It is a child of the title bar (above it), otherwise the bar takes the click.
  local lc = Cad.cfgLanguage(bar, 110)
  lc:ClearAllPoints()
  lc:SetPoint("RIGHT", bar, "RIGHT", -34, 0)
  lc:SetFrameLevel(bar:GetFrameLevel() + 3)
  lc.listW = 110   -- the list is as narrow as the button
  -- thin boxes, 4 px apart; Layout() stacks them
  local function NewBox(title, h)
    return Cad.cfgBox(f, -34, h, title)
  end

  ---------------------------------------------------------------- Cooldown reset
  local b1 = NewBox("Cooldown reset: Does your server reset all the cooldowns when a boss dies or on a wipe?", 60)
  UI.Place(UI.Radio(b1, { { "yes", "Yes" }, { "no", "No" }, { "unsure", "I don't know" } },
    function() return f.st.has end,
    function(v) f.st.has = v; f:Layout() end, 110), b1, IN, -26)

  -- only when the answer is "Yes"
  local yes = CreateFrame("Frame", nil, b1)
  yes:SetPoint("TOPLEFT", b1, "TOPLEFT", 0, -56)
  yes:SetWidth(W - 20)
  yes:SetHeight(40)
  Lbl(yes, "Detect it with", IN, 0)
  f.srcOptions = Sources()
  local opts = {}
  for i, so in ipairs(f.srcOptions) do opts[i] = { so[1], so[2] } end
  UI.Place(UI.Choice(yes, 340, opts,
    function() return f.st.src end,
    function(v) f.st.src = v; f:Layout() end), yes, 140, 0)
  f.srcNote = Para(yes, "", IN, -28, W - 2 * PAD - 8, C.dim)
  f.yes = yes

  -- only when the answer is "I don't know"
  f.unsure = Para(b1, UNSURE_TEXT, IN, -56, W - 2 * PAD - 8, C.dim)
  f.unsure:Hide()

  ---------------------------------------------------------------- Test
  local b2 = NewBox("Test modes", 76)
  local b2r = NewBox("Bars", 76)   -- right half of the same row
  -- both tests can run at the same time; each button is lit while its test is on
  f.testBtn = UI.Button(b2, "Test bars", 140, 22, function()
    if Cad:IsTesting() then
      Cad:StopTest(); f.testOn = false
    else
      Cad:StartTest(); f.testOn = true
    end
  end)
  UI.Place(f.testBtn, b2, IN, -24)
  f.staticBtn = UI.Button(b2, "Static test", 140, 22, function()
    if Cad:IsStaticTesting() then
      Cad:StopStaticTest(); f.staticOn = false
    else
      Cad:StartStaticTest(); f.staticOn = true
    end
  end)
  UI.Place(f.staticBtn, b2, IN, -48)
  UI.OnRefresh(function()
    f.testBtn:SetActive(Cad:IsTesting())
    f.staticBtn:SetActive(Cad:IsStaticTesting())
  end)
  -- right box: bars per column (general; 0 = no limit), growth direction and the border
  local RX = 12
  Lbl(b2r, "Bars per column", RX, -24)
  local bc = UI.BoundEdit(b2r, 44, function() return tostring(get("maxRows") or 0) end, function(t)
    local n = tonumber(t)
    if n then set("maxRows", math.max(0, math.min(40, math.floor(n)))) end
    UI.RefreshAll()
  end, 2)
  UI.Place(bc, b2r, RX + 122, -24)
  UI.Tip(bc, "Bars in a column before the next column starts (0 = no limit).")
  Lbl(b2r, "Grow", RX + 200, -24)
  UI.Place(UI.Choice(b2r, 150, Cad.GROWTH_OPTIONS,
    function() return get("growth") end,
    function(v) set("growth", v) end), b2r, RX + 238, -24)
  UI.Place(UI.Check(b2r, "Show a border around each bar",
    function() return get("border") end, function(v) set("border", v) end), b2r, RX, -48)

  ---------------------------------------------------------------- Bar look
  local b3 = NewBox("Bar look", 136)
  Lbl(b3, "Texture", IN, -26)
  UI.Place(UI.Picker(b3, 220, function() return Cad.cfgMediaList("statusbar") end,
    function() return get("texture") end, function(v) set("texture", v) end, Cad.cfgDecorateTexture), b3, 84, -26)
  local intensity = UI.Slider(b3, "Texture intensity", function() return get("texIntensity") end,
    function(v) set("texIntensity", v) end, 0, 200, 5, 250)
  UI.Place(intensity, b3, 320, -20)
  Cad.TexIntensityHelp(b3, intensity)
  local cw = 176
  UI.Place(UI.Slider(b3, "Bar width", function() return get("width") end,
    function(v) set("width", v) end, 60, 500, 5, cw), b3, IN, -68)
  UI.Place(UI.Slider(b3, "Bar height", function() return get("height") end,
    function(v) set("height", v) end, 10, 50, 1, cw), b3, IN + cw + 12, -68)
  UI.Place(UI.Slider(b3, "Spacing", function() return get("spacing") end,
    function(v) set("spacing", v) end, 0, 20, 1, cw), b3, IN + 2 * (cw + 12), -68)
  -- the effect bar (how long an effect lasts): on by default; off removes it from every bar, also in the tests
  local eb = UI.Check(b3, "Show the effect bar",
    function() return Cad.db.effectBar ~= false end, function(v) Cad:SetEffectBar(v) end)
  UI.Place(eb, b3, IN, -108)
  UI.Tip(eb, "The bar that shows how long the effect of a cooldown lasts.")
  local st = UI.Check(b3, "Show the target during the cooldown",
    function() return Cad.db.showTarget ~= false end, function(v) Cad:SetShowTarget(v) end)
  UI.Place(st, b3, IN + 200, -108)
  UI.Tip(st, "While a cooldown runs, the bar also shows who the spell was cast on, even without the effect bar.")

  ---------------------------------------------------------------- Font
  local b4 = NewBox("Font", 62)
  Lbl(b4, "Font", IN, -26)
  UI.Place(UI.Picker(b4, 220, function() return Cad.cfgMediaList("font") end,
    function() return get("font") end, function(v) set("font", v) end, Cad.cfgDecorateFont), b4, 84, -26)
  UI.Place(UI.Slider(b4, "Font size", function() return get("fontSize") end,
    function(v) set("fontSize", v) end, 6, 24, 1, 250), b4, 320, -20)
  f.boxes = { b1, b2, b3, b4 }
  -- the tip goes right under the cooldown reset box
  f.tip = Para(f, TIP_TEXT, PAD, 0, W - 2 * PAD, C.text)
  f.boxR = b2r

  ---------------------------------------------------------------- Quick guide
  f.guideBox = CreateFrame("Frame", nil, f)
  f.guideBox:SetWidth(W)
  Section(f.guideBox, "Quick guide", PAD, 0)
  local y = -26
  for _, text in ipairs(GUIDE) do
    if text == "" then
      y = y - 4
    else
      local t = Para(f.guideBox, text, PAD, y, W - 2 * PAD)
      y = y - (t:GetStringHeight() + 4)
    end
  end
  f.guideH = -y
  f.guideBox:SetHeight(f.guideH)

  -- Done: bottom right, on the level of the last line of the guide
  f.done = UI.Button(f, "Done", 100, 24, function()
    f:Apply()
    f:Hide()
  end)
  f.done:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, 8)

  function f:Layout()
    self.yes:Hide()
    self.unsure:Hide()
    local h1 = 62
    if self.st.has == "yes" then
      self.yes:Show()
      local note = ""
      for _, so in ipairs(self.srcOptions) do if so[1] == self.st.src then note = so[3] end end
      self.srcNote:SetText(L(note))
      local h = 30 + self.srcNote:GetStringHeight()
      self.yes:SetHeight(h)
      h1 = 56 + h + 4
    elseif self.st.has == "unsure" then
      self.unsure:Show()
      h1 = 56 + self.unsure:GetStringHeight() + 6
    end
    self.boxes[1]:SetHeight(h1)
    local heights = { h1, 76, 136, 62 }
    local top = -34
    for i, bx in ipairs(self.boxes) do
      bx:ClearAllPoints()
      bx:SetPoint("TOPLEFT", self, "TOPLEFT", 10, top)
      if i == 2 then
        -- Test modes (left half) and Bars (right half) on the same row
        bx:SetWidth(176)   -- just wide enough for its two buttons; the right box takes the rest
        self.boxR:ClearAllPoints()
        self.boxR:SetPoint("TOPLEFT", bx, "TOPRIGHT", 4, 0)
        self.boxR:SetPoint("TOPRIGHT", self, "TOPRIGHT", -10, top)
        self.boxR:SetHeight(heights[i])
      else
        bx:SetPoint("TOPRIGHT", self, "TOPRIGHT", -10, top)
      end
      bx:SetHeight(heights[i])
      top = top - heights[i] - 4
      if i == 1 then
        self.tip:ClearAllPoints()
        self.tip:SetPoint("TOPLEFT", self, "TOPLEFT", PAD, top - 2)
        top = top - self.tip:GetStringHeight() - 10
      end
    end
    local guideTop = top - 4
    self.guideBox:ClearAllPoints()
    self.guideBox:SetPoint("TOPLEFT", self, "TOPLEFT", 0, guideTop)
    self:SetHeight(-guideTop + self.guideH + 12)
    UI.RefreshAll()
  end

  function f:Apply()
    local db = Cad.db
    if self.st.has == "yes" and self.st.src then
      db.resetEnabled = true
      Cad:SetResetSource(self.st.src, true)
      Cad.Print("cooldown reset is on.")
    elseif self.st.has == "no" then
      db.resetEnabled = false
      Cad:UpdateModules()
      Cad.Print("cooldown reset is off.")
    end
    if Cad.RefreshConfig then Cad:RefreshConfig() end
  end

  -- closing the window by any way counts as seen; the test bars it started stop with it
  f:SetScript("OnHide", function()
    if Cad.root then Cad.root.setupDone = true end
    if f.testOn then
      f.testOn = false
      Cad:StopTest()
    end
    if f.staticOn then
      f.staticOn = false
      Cad:StopStaticTest()
    end
  end)

  -- centered on the screen: its top edge is fixed at half of the tallest state (the "Yes" one), so it does not jump
  f.st.has = "yes"
  f.st.src = f.srcOptions[1] and f.srcOptions[1][1]
  f:Layout()
  f:ClearAllPoints()
  f:SetPoint("TOP", UIParent, "CENTER", 0, f:GetHeight() / 2)
  f:Hide()
  return f
end

function Cad:OpenSetup()
  if not Cad.db then return end
  if not win then win = Build() end
  local cur = CurrentSource()
  local first = win.srcOptions[1] and win.srcOptions[1][1]
  win.st.has = cur and "yes" or "unsure"
  win.st.src = cur or first
  win:Layout()
  win:Show()
  win:Raise()
end

-- Opens by itself once on a new installation, as soon as the game is loaded (no delay)
local waiter = CreateFrame("Frame")
waiter:RegisterEvent("PLAYER_LOGIN")
waiter:SetScript("OnEvent", function(self)
  self:UnregisterEvent("PLAYER_LOGIN")
  if Cad.root and not Cad.root.setupDone then Cad:OpenSetup() end
end)
