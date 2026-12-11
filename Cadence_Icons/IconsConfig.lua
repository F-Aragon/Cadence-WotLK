-- Cadence_Icons: configuration pages (the "Icons" group of the Cadence window).
-- The tracking and role tables are the ones of Cadence (Cad.cfgBuildTable) over the data of this module.
local Cad = CadenceAPI
if not Cad or not Cad.Icons or not Cad.cfgPages then return end
local M = Cad.Icons
local UI = Cad.UI
-- The settings are in the profile and the table changes when the profile changes: always go through M.db
local db = setmetatable({}, { __index = function(_, k) return M.db[k] end, __newindex = function(_, k, v) M.db[k] = v end })

M.HeadControls = function(parent) return nil end   -- replaced below, after the functions it needs exist
local function Page(key, label, title, build)
  Cad.cfgPages[#Cad.cfgPages + 1] = { key = key, label = label, title = title, group = "icons", noZones = true, build = build,
    headControls = function(parent) return M.HeadControls(parent) end }
end

-- check box of an option, as a row of a box
local function CheckRow(b, label, key, full)
  return b:Ctrl(UI.Check(b, label, function() return db[key] end,
    function(v) db[key] = v; M.Dirty(full) end), 14, 26)
end

-- row "label [drop-down]"
local function ChoiceRow(b, label, key, options)
  local f = CreateFrame("Frame", nil, b)
  f:SetWidth(420); f:SetHeight(24)
  UI.Label(f, label, 0, 0, 24)
  local w = UI.Choice(f, 200, options, function() return db[key] end, function(v) db[key] = v; M.Dirty(true) end)
  UI.Place(w, f, 200, 0)
  b:Ctrl(f, 14, 30)
  return f
end

-- grey out a row (and block the mouse over it) while cond() is false
local function DimUnless(row, cond)
  local cover = CreateFrame("Frame", nil, row)
  cover:SetAllPoints(row)
  cover:SetFrameLevel(row:GetFrameLevel() + 20)
  cover:EnableMouse(true)
  UI.OnRefresh(function()
    if cond() then row:SetAlpha(1); cover:Hide() else row:SetAlpha(0.35); cover:Show() end
  end)
end

local function SliderRow(b, label, key, minV, maxV, step)
  local s = UI.Slider(b, label, function() return db[key] end, function(v) db[key] = v; M.Dirty() end, minV, maxV, step, 260)
  return b:Ctrl(s, 14, 42)
end

-- row "label [control made by make(f)]"
local function LabelRow(b, label, make)
  local f = CreateFrame("Frame", nil, b)
  f:SetWidth(420); f:SetHeight(24)
  UI.Label(f, label, 0, 0, 24)
  UI.Place(make(f), f, 200, 0)
  return b:Ctrl(f, 14, 30)
end

-- two controls side by side in one row of a box (less stacking): Pair(b) -> row; then SliderCell / CheckCell
local function Pair(b, h)
  local f = CreateFrame("Frame", nil, b)
  f:SetWidth(420); f:SetHeight(h or 42)
  b:Ctrl(f, 14, (h or 42) + 4)
  return f
end
local function SliderCell(row, col, label, key, minV, maxV, step)
  local w = UI.Slider(row, label, function() return db[key] end, function(v) db[key] = v; M.Dirty() end, minV, maxV, step, 200)
  return Cad.cfgCol(w, row, col, 2, 0, true, 0, 0)
end
local function CheckCell(row, col, label, key, full)
  local w = UI.Check(row, label, function() return db[key] end, function(v) db[key] = v; M.Dirty(full) end)
  return Cad.cfgCol(w, row, col, 2, -10, nil, 0, 0)
end

local FLAT = "Interface\\Buttons\\WHITE8X8"
-- color of the effect: square that opens the color picker (with opacity) + hex field
local function ColorRow(b, label, key, alphaKey)
  local f = CreateFrame("Frame", nil, b)
  f:SetWidth(420); f:SetHeight(24)
  UI.Label(f, label, 0, 0, 24)
  local sw = CreateFrame("Button", nil, f)
  sw:SetWidth(22); sw:SetHeight(22)
  UI.Place(sw, f, 200, -1)
  UI.Flat(sw, UI.C.field, UI.C.border)
  local tex = sw:CreateTexture(nil, "ARTWORK")
  tex:SetPoint("TOPLEFT", sw, "TOPLEFT", 2, -2)
  tex:SetPoint("BOTTOMRIGHT", sw, "BOTTOMRIGHT", -2, 2)
  tex:SetTexture(FLAT)
  local function Paint() tex:SetVertexColor(UI.HexToRGB(db[key]) ) end
  sw:SetScript("OnClick", function()
    UI.PickColor(db[key], db[alphaKey], function(hex, a)
      db[key] = hex
      if a then db[alphaKey] = a end
      Paint(); M.Dirty()
    end, UI.RefreshAll)
  end)
  UI.Tip(sw, "Pick color and opacity")
  local edit = UI.BoundEdit(f, 80, function() return db[key] end, function(t)
    t = tostring(t or ""):gsub("#", ""):upper()
    if UI.HexToRGB(t) then db[key] = t; M.Dirty() end
    Paint()
  end, 7)
  UI.Place(edit, f, 230, 0)
  UI.OnRefresh(Paint)
  Paint()
  return b:Ctrl(f, 14, 30)
end

---------------------------------------------------------------------
-- Display
---------------------------------------------------------------------
-- general title of a part of the page (gold, with a line); the boxes of that part go under it
local function Heading(st, text)
  local f = CreateFrame("Frame", nil, st.s.child)
  f:SetHeight(24)
  UI.Section(f, text, 2, -2)
  st:Attach(f)
end

local OUTLINES = { { "NONE", "None" }, { "OUTLINE", "Outline" }, { "THICKOUTLINE", "Thick outline" } }

local function FontRow(b, key)
  return LabelRow(b, "Font", function(f)
    return UI.Picker(f, 220, function() return Cad.LSM and Cad.LSM:List("font") or { "Friz Quadrata TT" } end,
      function() return db[key] end, function(v) db[key] = v; M.Dirty() end)
  end)
end

-- the two test buttons, at the right of the title of the window: they are on every page of the module
local function HeadControls(parent)
  local fr = CreateFrame("Frame", nil, parent)
  fr:SetWidth(212); fr:SetHeight(24)
  local sb = UI.Button(fr, "Static test", 100, 22, function() M.SetTest("static", not M.IsTest("static")); UI.RefreshAll() end)
  sb:SetPoint("TOPRIGHT", fr, "TOPRIGHT", 0, 0)
  local tb = UI.Button(fr, "Test icons", 100, 22, function() M.SetTest("anim", not M.IsTest("anim")); UI.RefreshAll() end)
  tb:SetPoint("RIGHT", sb, "LEFT", -6, 0)
  UI.Tip(tb, "Animated fake players that use their cooldowns (to see the icons and place them)")
  UI.Tip(sb, "One icon set per class, no animation (to adjust the look)")
  local function Paint() tb:SetActive(M.IsTest("anim")); sb:SetActive(M.IsTest("static")) end
  UI.OnRefresh(Paint)
  Paint()
  return fr
end

M.HeadControls = HeadControls

Page("iconsDisplay", "Icon display", "Icons: display", function(s)
  -- two tabs, each with its own stack of boxes: General (when and where) and Appearance (how the icons look)
  local tabs = Cad.cfgMakeTabs(s, { "General", "Appearance" })
  local function NewStack(panel)
    local fake = { child = panel, SetContentHeight = function(_, h) tabs.SetHeight(panel, h) end }
    local k = Cad.cfgStack(fake, -10)
    k.s = fake
    return k
  end
  local st1 = NewStack(tabs.NewPanel(400))
  local st2 = NewStack(tabs.NewPanel(400))
  local st = st1

  local b = st:Box("General")
  b:Note("Shows the cooldowns of the group as icons: gray while the cooldown runs, in color when ready. Only in a party (a raid of up to 5 players counts as one). By default it follows the tracking and roles of the bars of Cadence; each of those pages has a box to use your own.", 14)
  local r
  CheckRow(b, "Show the icons", "on", true)
  CheckRow(b, "Keep the icons in a raid of 5 players or fewer", "smallRaid", true)
  CheckRow(b, "Hide the bars of Cadence while the icons show", "hideBars")
  b:Note("In a raid of more than 5 players the icons disappear, and the bars come back if you hid them.", 14)
  local tr = CreateFrame("Frame", nil, b)
  tr:SetWidth(420); tr:SetHeight(24)
  local rb = UI.Button(tr, "Reset position", 120, 22, function() M.ResetPosition() end)
  rb:SetPoint("TOPLEFT", tr, "TOPLEFT", 0, 0)
  b:Ctrl(tr, 14, 30)
  b:Note("While the position is unlocked, drag the green label to move the icons. In anchored mode the label only moves the rows that have no group frame.", 14)
  b:Done()

  ---------------------------------------------------------------- Appearance tab
  st = st2
  Heading(st, "Icon")
  b = st:Box("Size and look")
  r = Pair(b); SliderCell(r, 1, "Icon width", "width", 12, 80, 1); SliderCell(r, 2, "Icon height", "height", 12, 80, 1)
  r = Pair(b); SliderCell(r, 1, "Icon zoom (%)", "zoom", 0, 50, 1)
  r = Pair(b, 24); CheckCell(r, 1, "Show the remaining time", "showTime"); CheckCell(r, 2, "Hide the icons that are ready", "hideReady", true)
  r = Pair(b, 24); CheckCell(r, 1, "Spell tooltip when pointing at it", "tooltip", true); CheckCell(r, 2, "Click actions (the ones of Cadence)", "clicks", true)
  b:Note("The tooltip and the clicks need the icon to catch the mouse: turn both off if the icons sit over something you click. The clicks do what you set in Cadence > Bars > Click actions (whisper the player, say in raid); Ctrl + Alt + click locks / unlocks the position.", 14)
  b:Done()

  b = st:Box("Icon on cooldown")
  b:Note("What happens to the image of the icon while the spell is on cooldown and the effect bar is not up.", 14)
  CheckRow(b, "Gray icon while on cooldown", "cdGray", true)
  r = Pair(b); SliderCell(r, 1, "Darken the icon on cooldown (%)", "cdDark", 0, 90, 5)
  b:Done()

  b = st:Box("Cooldown number")
  b:Note("The number with the time left of the cooldown that shows on the icon (it is hidden while the effect bar shows).", 14)
  FontRow(b, "iconFont")
  ChoiceRow(b, "Outline", "iconOutline", OUTLINES)
  r = Pair(b); SliderCell(r, 1, "Font size", "iconFontSize", 6, 40, 1)
  b:Done()

  ---------------------------------------------------------------- Effect bar
  Heading(st, "Effect bar")

  b = st:Box("Effect bar")
  b:Note("While the effect of a spell lasts (Bloodlust, Pain Suppression, the window of Misdirection...), a bar shows its progress.", 14)
  ChoiceRow(b, "Show the effect with", "effect", { { "OFF", "Nothing" }, { "BAR", "A bar below the icon" }, { "OVERLAY", "A bar over the icon" } })
  ColorRow(b, "Color", "effColor", "effAlpha")
  r = Pair(b); SliderCell(r, 1, "Opacity (%)", "effAlpha", 5, 100, 5); SliderCell(r, 2, "Bright border (0 = none)", "effBorder", 0, 4, 1)
  r = Pair(b); SliderCell(r, 1, "Bar width (0 = the icon width)", "effBarW", 0, 120, 1); SliderCell(r, 2, "Bar height", "effBarH", 2, 30, 1)
  ColorRow(b, "Border color", "effBorderColor")
  CheckRow(b, "Bright fill (adds light) on the bar over the icon", "effAdd")
  b:Note("Width and height are for the bar below the icon; the bar over the icon covers the whole icon (use the opacity to see the icon beneath).", 14)
  b:Done()

  b = st:Box("Effect bar text")
  CheckRow(b, "Show the time on the bar", "effTime")
  ColorRow(b, "Time color", "effTextColor")
  FontRow(b, "effFont")
  ChoiceRow(b, "Outline", "effOutline", OUTLINES)
  r = Pair(b); SliderCell(r, 1, "Font size", "effFontSize", 6, 40, 1)
  b:Done()

  b = st:Box("Icon while the effect bar is up")
  b:Note("What happens to the image of the icon while the effect bar is up (with light icons, darkening it makes the bar easier to see).", 14)
  CheckRow(b, "Gray icon while the effect bar is up", "effGray", true)
  r = Pair(b); SliderCell(r, 1, "Darken the icon while the effect bar is up (%)", "effDark", 0, 90, 5)
  b:Done()

  ---------------------------------------------------------------- Position
  ---------------------------------------------------------------- General tab, part 2
  st = st1
  Heading(st, "Position")

  b = st:Box("Layout")
  ChoiceRow(b, "Icons of a group", "orient", { { "ROW", "In a row" }, { "COL", "In a column" } })
  ChoiceRow(b, "Horizontal growth", "growth", { { "RIGHT", "Right" }, { "LEFT", "Left" } })
  ChoiceRow(b, "Vertical growth", "stack", { { "DOWN", "Down" }, { "UP", "Up" } })
  r = Pair(b); SliderCell(r, 1, "Icons per line (0 = no limit)", "maxPerLine", 0, 20, 1); SliderCell(r, 2, "Spacing", "spacing", 0, 12, 1)
  r = Pair(b); SliderCell(r, 1, "Scale (%)", "scale", 50, 200, 5)
  b:Done()

  b = st:Box("Anchoring")
  b:Note("Free: all the icons are in one place that you move. Anchored: each player's row goes beside their group frame (one row per player). A player whose frame is not found is shown in the free place.", 14)
  -- Mode, and at its right the lock of the position: it only means something in the free mode (grey otherwise)
  do
    local f = CreateFrame("Frame", nil, b)
    f:SetWidth(420); f:SetHeight(24)
    UI.Label(f, "Mode", 0, 0, 24)
    local w = UI.Choice(f, 190, { { "FREE", "Free" }, { "ANCHOR", "Anchored to the group frames" } },
      function() return db.mode end, function(v) db.mode = v; M.Dirty(true); UI.RefreshAll() end)
    UI.Place(w, f, 60, 0)
    local lock = UI.Check(f, "Lock the position", function() return db.locked end,
      function(v) db.locked = v; M.Dirty() end)
    UI.Place(lock, f, 262, -4)
    UI.OnRefresh(function()
      if db.mode == "FREE" then lock:Enable(); lock:SetAlpha(1); lock.label:SetAlpha(1)
      else lock:Disable(); lock:SetAlpha(0.35); lock.label:SetAlpha(0.35) end
    end)
    b:Ctrl(f, 14, 30)
  end
  -- one anchor for each player (free mode only)
  do
    local sp = UI.Check(b, "A separate anchor for each player (1, 2, 3 ...)", function() return db.split end,
      function(v) db.split = v; M.Dirty() end)
    b:Ctrl(sp, 14, 26)
    UI.OnRefresh(function()
      if db.mode == "FREE" then sp:Enable(); sp:SetAlpha(1); sp.label:SetAlpha(1)
      else sp:Disable(); sp:SetAlpha(0.35); sp.label:SetAlpha(0.35) end
    end)
  end
  local anch = function() return db.mode == "ANCHOR" end   -- these only matter when anchored to the group frames
  DimUnless(ChoiceRow(b, "Group frames", "frames", { { "AUTO", "Automatic" }, { "BLIZZARD", "Blizzard" }, { "ELVUI", "ElvUI" } }), anch)
  DimUnless(ChoiceRow(b, "Side of the frame", "side", { { "RIGHT", "Right" }, { "LEFT", "Left" }, { "TOP", "Top" }, { "BOTTOM", "Bottom" } }), anch)
  r = Pair(b); SliderCell(r, 1, "Horizontal offset", "offX", -60, 60, 1); SliderCell(r, 2, "Vertical offset", "offY", -60, 60, 1)
  DimUnless(r, anch)
  b:Note("Blizzard: the party frames and the raid pullouts. ElvUI: its party and raid frames. Other group frames are not supported.", 14)
  b:Done()
  tabs.Show(1)
end)

---------------------------------------------------------------------
-- Tracking and roles (tables of Cadence over our own data)
---------------------------------------------------------------------
Page("iconsTrack", "Icon tracking", "Icons: cooldown tracking", function(s)
  Cad.cfgBuildTable(s, nil, {
    keys = { "show" },
    labels = { show = "Show" },
    tips = { show = "Show this spell as an icon" },
    colWidth = 52,
    isOn = function(_, id) return M.IsTracked(id) end,
    setOn = function(_, id, v) M.SetTracked(id, v) end,
    applicable = function() return db.ownTrack and true or false end,
    check = { label = "Use a different list than the bars of Cadence",
      get = function() return db.ownTrack end,
      set = function(v) M.SetOwnTrack(v); UI.RefreshAll() end },
    hint = "By default the icons show what the bars of Cadence track (the spells ticked in any active zone). Tick the box to pick a list of your own for the icons; it starts as a copy of what the bars track now.",
    reset = function() M.ResetTracking() end,
    resetText = "Reset the tracking of the icons to the default?",
  })
end)

Page("iconsRoles", "Icon roles", "Icons: role filter (who casts it)", function(s)
  Cad.cfgBuildTable(s, nil, {
    keys = { "dps", "tank", "heal" },
    labels = Cad.ROLE_NAME,
    tips = { dps = "DPS", tank = "Tank", heal = "Heal" },
    colWidth = 48,
    isOn = function(key, id) return M.RoleValue(id, key) end,
    setOn = function(key, id, v) M.SetRole(id, key, v) end,
    applicable = function(key, id)
      if not db.ownRoles then return false end
      local sp = Cad.spells[id]
      return sp and Cad.RolePossible(sp.class, key) or false
    end,
    check = { label = "Use a different role filter than the bars of Cadence",
      get = function() return db.ownRoles end,
      set = function(v) M.SetOwnRoles(v); UI.RefreshAll() end },
    hint = "By default the icons use the role filter of the bars of Cadence. Tick the box to pick roles of your own for the icons; it starts as a copy of the role filter of the bars now.",
    reset = function() M.ResetRoles() end,
    resetText = "Reset the roles of the icons to the default?",
  })
end)
