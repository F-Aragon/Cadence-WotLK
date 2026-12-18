-- Config.lua
-- /cad window, WeakAuras-style:
--   Left tree:  sections Spells, Bars, Cooldown reset, Communication, Options and, if a module brings pages, its own section (Icons); then Profiles
--               (pages pick one with `group`), then the zones,
--               "Active zones" and "Disabled zones" (click a zone to edit it).
--   Right side: general pages, or for a zone two tabs: "Cooldowns" (what it tracks) and "Display" (bars).
-- Widgets: UI.lua. General pages: ConfigPages.lua.
local _, Cad = ...
local UI = Cad.UI
local C = UI.C
local MAX = Cad.MAX_ZONES
local Place, Text = UI.Place, UI.Text
local format = string.format

local frame, left, leftFrame, right
local headTitle, zoneControls, tabButtons, treeScroll, UpdateChrome
local headCtl = {}                   -- [page key] = frame of the controls a page puts in its header
local noZones                        -- message shown instead of the pages while the profile has no zones
local shownBlocked, shownKind        -- what ShowCurrent last showed
local Layout
local newZone
local state = { kind = "page", key = "tracking", zone = 1, tab = "cds" }
local pageHolders, zoneHolders = {}, {}
-- Sections of the left tree, in order; a page picks its section with `group` (pages without a valid one go to
-- "general"). "General" has a boxed header (like the zone sections) and holds everything up to the zones: its own
-- pages (Options, Profiles) last, after the other groups, which are plain rows with a +/- on the right, like the ElvUI
-- tree (third value = true).
local L, F = Cad.L, Cad.F

-- Name of a zone for the window: the name the user gave it, or "Zone N". Zone names are data: they are never translated.
local function ZoneName(z, zi)
  local n = z and z.name
  if not n or n == "" then return "Zone " .. zi end
  return n
end
Cad.ZoneName = ZoneName

local PAGE_GROUPS = {
  { "general", "General" },
  { "spells", "Spells", true }, { "bars", "Bars", true }, { "reset", "Cooldown reset", true },
  { "comms", "Communication", true }, { "options", "Options", true }, { "icons", "Icons", true },
}
-- order of the pages inside the tree (a page that is not here goes after these, in the order it registered)
local PAGE_ORDER = { "tracking", "roles", "custom", "look", "players", "clicks", "reset", "window", "tools", "profiles" }
local GROUP_KNOWN = {}
for _, g in ipairs(PAGE_GROUPS) do GROUP_KNOWN[g[1]] = true end
local expanded = { general = true, spells = true, bars = false, reset = false, comms = false, icons = false, options = false, active = true, disabled = true }
local pageRows, zoneRows, headers = {}, {}, {}

-- The selected zone. With no zones it returns a throw-away table so the widgets that were already
-- built can still read their values (the pages are hidden and blocked in that case, see ShowCurrent).
local dummyZone
local function Z()
  local zones = Cad.db.zones
  if #zones == 0 then
    dummyZone = dummyZone or Cad.ZoneDefaults(1)
    return dummyZone
  end
  if state.zone > #zones then state.zone = #zones end
  return zones[state.zone]
end

local function DeleteZoneDialog(zi)
  local z = Cad.db.zones[zi]
  if not z then return end
  UI.Confirm(F("Delete the zone \"{1}\"? Its settings are lost and the later zones move up one place.",
    ZoneName(z, zi)), "Delete zone", function()
      local ok, res = Cad:DeleteZone(zi)
      if not ok then Cad.Print(L(res)) end
    end, true)
end

-- Opacity of the config window (per account, default 90%)
function Cad.GetWindowAlpha()
  local ui = Cad.root and Cad.root.ui
  local a = ui and tonumber(ui.alpha)
  if not a then return 0.9 end
  return math.max(0.3, math.min(1, a))
end

function Cad.SetWindowAlpha(a)
  Cad.root.ui = Cad.root.ui or {}
  Cad.root.ui.alpha = math.max(0.3, math.min(1, a))
  if frame then frame:SetAlpha(Cad.root.ui.alpha) end
end

local function PageDef(key)
  for _, def in ipairs(Cad.cfgPages) do
    if def.key == key then return def end
  end
  return Cad.cfgPages[1]
end

---------------------------------------------------------------------
-- Cooldown tables: [class / spell] x [check boxes]
--   mode "matrix": page "Cooldown tracking", one column per ACTIVE zone
--   mode "single": tab "Cooldowns" of the selected zone, a single column
--   mode "roles":  page "Role filter", columns DPS / Tank / Healer (who casts it)
---------------------------------------------------------------------
local ROLE_KEYS = { "dps", "tank", "heal" }
local ROLE_LABEL = Cad.ROLE_NAME
local ROLE_TIP = {
  dps = "Show the cooldown when the caster is DPS (melee or caster)",
  tank = "Show the cooldown when the caster is a Tank",
  heal = "Show the cooldown when the caster is a Healer",
}

-- Window that summarises what "reset to default" will change and asks to confirm
local resetDialog

local function ConfirmRoleReset(class)
  local changes = Cad:RoleChanges(class)
  local scope = class and UI.ClassLabel(class) or L("ALL classes")
  if #changes == 0 then
    Cad.Print("the role filter of " .. scope .. " already has the default settings.")
    return
  end
  if not resetDialog then
    local d = UI.Window("CadenceRoleReset", 440, 360, "FULLSCREEN_DIALOG")
    d:Hide()
    d.title:SetText(L("Reset role filter"))
    d.head = Text(d, "")
    d.head:SetWidth(410)
    Place(d.head, d, 14, -40)
    local holder = CreateFrame("Frame", nil, d)
    holder:SetPoint("TOPLEFT", d, "TOPLEFT", 12, -84)
    holder:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -12, 50)
    UI.Flat(holder, C.field, C.border)
    local inner = CreateFrame("Frame", nil, holder)
    inner:SetPoint("TOPLEFT", holder, "TOPLEFT", 4, -4)
    inner:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -4, 4)
    d.scroll = UI.Scroll(inner)
    d.body = Text(d.scroll.child, "")
    d.body:SetPoint("TOPLEFT", d.scroll.child, "TOPLEFT", 4, -2)
    d.body:SetWidth(380)
    d.body:SetJustifyV("TOP")
    local ok = UI.Button(d, "Reset", 120, 24, function()
      Cad:ResetRoles(d.class)
      d:Hide()
      UI.RefreshAll()
    end)
    ok:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", 14, 14)
    local no = UI.Button(d, "Cancel", 120, 24, function() d:Hide() end)
    no:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -14, 14)
    tinsert(UISpecialFrames, "CadenceRoleReset")
    resetDialog = d
  end
  local d = resetDialog
  d.class = class
  d.head:SetText(F("Reset the role filter of {1} to the default? {2} will change:", scope,
    F(#changes == 1 and "{1} cooldown" or "{1} cooldowns", #changes)))
  local lines = {}
  for i, ch in ipairs(changes) do
    local cc = RAID_CLASS_COLORS[ch.class]
    local hex = cc and format("|cff%02x%02x%02x", cc.r * 255, cc.g * 255, cc.b * 255) or "|cffffffff"
    lines[i] = format("%s%s|r%s: |cffff8080%s|r  >  |cff80ff80%s|r", hex, ch.name,
      class and "" or ("  |cff999999(" .. UI.ClassLabel(ch.class) .. ")|r"), ch.from, ch.to)
  end
  d.body:SetText(table.concat(lines, "\n"))
  d.scroll:SetContentHeight(#lines * 14 + 12)
  d.scroll:ScrollTop()
  d:Show()
end

-- small "Reset" button in the row of a class (or of "All cooldowns" when class = nil)
local function MakeReset(frame, class)
  local b = UI.Button(frame, "Reset", 46, 18, function() ConfirmRoleReset(class) end)
  local tip = class and F("Reset role filter: {1}", UI.ClassLabel(class))
    or L("Reset role filter: all classes")
  b:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(tip, 1, 1, 1, 1, 1)
    GameTooltip:AddLine(L("Shows what changes first."), 0.7, 0.7, 0.7, 1)
    GameTooltip:Show()
  end)
  b:HookScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

local GOLD = "E"   -- key of the "effect bar" column of the Cooldown tracking table (not a zone)

-- mode: "matrix" (Cooldown tracking), "roles" (Role filter) or "single" (the tab of a zone).
-- A module can build the same table over its own data with `store` (mode is then ignored; see ModuleAPIGuide.txt):
--   store = { keys = { "a", "b" },               -- column keys, in order
--             labels = { a = "A" }, tips = { a = "text" },   -- header text and tooltip of each column (translatable)
--             colWidth = 34,                     -- optional
--             columns = function() return {...} end,   -- optional: the columns shown right now (default: all the keys)
--             isOn = function(key, spellID) end, setOn = function(key, spellID, value) end,
--             applicable = function(key, spellID) end,  -- optional: false greys the box out
--             hint = "text",                     -- explanation above the table
--             reset = function() end, resetText = "...",   -- optional: "Reset to default" button with its confirmation
--             check = { label = "...", get = function() end, set = function(v) end },  -- optional: one check box in the top row
--             check = { label = "...", get = function() end, set = function(v) end },  -- optional: one check box in the top row
--             after = function() end }           -- optional: runs after a click (redraw the module)
local function BuildTable(s, mode, store)
  local c = s.child
  local holder = s.sf:GetParent()
  local custom = store ~= nil
  local roles = (not custom) and (mode == "roles")
  local matrix = custom or (mode == "matrix")
  local zoneMatrix = matrix and not custom
  local COLW = custom and (store.colWidth or 34) or (roles and 48 or 34)
  local rows = {}       -- every row with check boxes: { frame, cells = {[col]=check}, ids, dur }
  local groups = {}     -- [CLASS] = { header, label, mark, cell, ids, rows, expanded, name }
  local spellRows = {}  -- [spellID] = { frame, icon, text, cell }: created once, reused
  local allIDs = {}
  local cols = {}       -- columns shown (zone numbers or role keys), in order
  local allKeys = {}    -- every possible column key
  local allFrame, allRow
  local filter = ""     -- search text (lower case); "" shows everything
  if custom then
    for _, k in ipairs(store.keys) do allKeys[#allKeys + 1] = k end
  elseif roles then
    for _, k in ipairs(ROLE_KEYS) do allKeys[#allKeys + 1] = k end
  else
    for zi = 1, MAX do allKeys[#allKeys + 1] = zi end
    if matrix then allKeys[#allKeys + 1] = GOLD end   -- last column: show the effect bar of the effect
  end

  -- fixed header strip above the scrolling list. It lives in its own scroll frame that follows the
  -- horizontal scroll of the list, so the column numbers always sit over their check boxes
  local hsf = CreateFrame("ScrollFrame", nil, holder)
  hsf:SetHeight(24)
  local head = CreateFrame("Frame", nil, hsf)
  head:SetWidth(10)
  head:SetHeight(24)
  hsf:SetScrollChild(head)
  UI.Flat(head, C.panel2, C.border)
  local headCap = holder:CreateTexture(nil, "BACKGROUND")   -- fills the strip over the vertical scroll bar
  headCap:SetTexture(UI.FLAT)
  headCap:SetVertexColor(C.panel2[1], C.panel2[2], C.panel2[3], 1)
  headCap:SetWidth(10)
  headCap:SetHeight(24)
  Place(Text(head, "Class / Cooldown", "GameFontNormalSmall"), head, 28, -6)
  local timeTitle = Text(head, "Time", "GameFontNormalSmall")
  timeTitle:SetJustifyH("RIGHT")
  local colHeaders = {}
  if matrix or roles then
    for _, key in ipairs(allKeys) do
      local hb = CreateFrame("Button", nil, head)
      hb:SetWidth(COLW)
      hb:SetHeight(20)
      local t = Text(hb, custom and (store.labels and store.labels[key] or tostring(key)) or (roles and ROLE_LABEL[key] or tostring(key)), "GameFontNormal")
      t:SetPoint("CENTER", hb, "CENTER", 0, 0)
      if key == GOLD then t:SetTextColor(1, 0.65, 0.05) end
      hb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if custom then
          GameTooltip:SetText(L((store.tips and store.tips[key]) or tostring(key)))
        elseif key == GOLD then
          GameTooltip:SetText(L("Effect bar"))
          GameTooltip:AddLine(L("Show the effect bar (all zones)."), 1, 1, 1, true)
        else
          local zz = Cad.db.zones[key]
          GameTooltip:SetText(roles and L(ROLE_TIP[key]) or ZoneName(zz, key))
        end
        GameTooltip:Show()
      end)
      hb:SetScript("OnLeave", function() GameTooltip:Hide() end)
      colHeaders[key] = hb
    end
  end

  local function Columns()
    wipe(cols)
    if custom then
      for _, k in ipairs(store.columns and store.columns() or store.keys) do cols[#cols + 1] = k end
    elseif roles then
      for _, k in ipairs(ROLE_KEYS) do cols[#cols + 1] = k end
    elseif matrix then
      for zi = 1, #Cad.db.zones do
        if Cad.db.zones[zi].enabled then cols[#cols + 1] = zi end
      end
      cols[#cols + 1] = GOLD
    elseif Cad.db.zones[state.zone] then
      cols[1] = state.zone
    end
  end

  local function IsOn(col, id)
    if custom then return store.isOn(col, id) and true or false end
    if col == GOLD then return not (Cad.db.hideBuff and Cad.db.hideBuff[id]) end
    if roles then return Cad:RoleValue(id, col) end
    return Cad:IsTracked(col, id)
  end

  -- does the column apply to this spell? (roles: the class must be able to play the role)
  local function Applicable(col, id)
    if custom then return (not store.applicable) or store.applicable(col, id) end
    if not roles then return true end
    local sp = Cad.spells[id]
    return sp and Cad.RolePossible(sp.class, col) or false
  end

  local function RefreshChecks()
    for _, r in ipairs(rows) do
      for _, col in ipairs(cols) do
        local cb = r.cells[col]
        if cb then
          local on, n = true, 0
          for _, id in ipairs(r.ids) do
            if Applicable(col, id) then
              n = n + 1
              if not IsOn(col, id) then on = false break end
            end
          end
          local shown = on and n > 0
          if custom and n == 0 and #r.ids > 0 then
            -- a module's table where nothing applies right now: show the values, greyed out
            shown = true
            for _, id in ipairs(r.ids) do if not IsOn(col, id) then shown = false break end end
          end
          cb:SetChecked(shown)
          if roles or custom then
            -- a role the class can't play (or a module that turned the column off): grey, not clickable
            if n == 0 then cb:Disable(); cb:SetAlpha(0.3) else cb:Enable(); cb:SetAlpha(1) end
          end
        end
      end
    end
    for _, g in pairs(groups) do
      if roles then
        g.label:SetText(format("%s  |cff999999(%d)|r", g.name, #g.ids))
      else
        local n = 0
        for _, id in ipairs(g.ids) do
          for _, col in ipairs(cols) do
            if col ~= GOLD and IsOn(col, id) then n = n + 1 break end
          end
        end
        g.label:SetText(format("%s  |cff999999(%d/%d)|r", g.name, n, #g.ids))
      end
    end
  end

  local function SetOn(col, ids, value)
    if custom then
      for _, id in ipairs(ids) do
        if Applicable(col, id) then store.setOn(col, id, value) end
      end
      RefreshChecks()
      if store.after then store.after() end
      return
    end
    if col == GOLD then
      Cad.db.hideBuff = Cad.db.hideBuff or {}
      for _, id in ipairs(ids) do Cad.db.hideBuff[id] = (not value) or nil end
      RefreshChecks()
      Cad:RefreshBuffVisibility()
      return
    end
    if roles then
      local all = Cad.db.roles
      for _, id in ipairs(ids) do
        if Applicable(col, id) then
          -- keep the other roles as they are now; store only what differs from the defaults
          local t, differs = {}, false
          for _, k in ipairs(ROLE_KEYS) do
            if k == col then t[k] = value else t[k] = Cad:RoleValue(id, k) end
            if t[k] ~= Cad:RoleDefault(id, k) then differs = true end
          end
          all[id] = differs and t or nil
        end
      end
    else
      local tracked = Cad.db.zones[col].tracked
      for _, id in ipairs(ids) do tracked[id] = value end
    end
    RefreshChecks()
    Cad:SyncRoster()
  end

  -- a row with check boxes (one per column, created when first needed); `ids` is read when clicking
  local function NewRow(frame, ids, class)
    local r = { frame = frame, cells = {}, ids = ids, class = class }
    rows[#rows + 1] = r
    return r
  end

  local function GetCell(r, col)
    local cb = r.cells[col]
    if not cb then
      cb = UI.CheckBox(r.frame, 16, function(v) SetOn(col, r.ids, v) end)
      r.cells[col] = cb
    end
    return cb
  end

  local hintText
  if custom then
    hintText = store.hint or ""
  elseif roles then
    hintText = "Untick a role to hide that cooldown for players with that role. Greyed roles can't be played by the class. If a player's role is unknown, the bar is shown. Reset (per class or in All cooldowns) goes back to the defaults."
  elseif matrix then
    hintText = "Tick a cooldown in the zone (column) where you want to see it. Point at a column number to see the zone name. Zones are enabled in the tree. The last column (E) shows or hides the effect bar, for all zones."
  else
    hintText = "Cooldowns shown in this zone. The same ticks are in the Cooldown tracking page, for all zones at once."
  end
  -- fixed area at the top (hint + buttons), then the header strip, then the scrolling list
  local hint = Text(holder, hintText, "GameFontHighlightSmall", C.dim)
  hint:SetJustifyH("LEFT")
  Place(hint, holder, 10, -6)
  local expandBtn = UI.Button(holder, "Expand all", 90, 20, function()
    for _, g in pairs(groups) do g.expanded = true end
    s.relayout()
  end)
  local collapseBtn = UI.Button(holder, "Collapse all", 90, 20, function()
    for _, g in pairs(groups) do g.expanded = false end
    s.relayout()
  end)
  -- search box: filters the spells by name or ID (the classes with a match open by themselves)
  local searchBox = UI.Edit(holder, 170, 30)
  local searchHint = Text(searchBox, "Search spell...", "GameFontHighlightSmall", C.dim)
  searchHint:SetPoint("LEFT", searchBox, "LEFT", 8, 0)
  local function SearchHint()
    if searchBox:GetText() == "" and not searchBox:HasFocus() then searchHint:Show() else searchHint:Hide() end
  end
  searchBox:SetScript("OnTextChanged", function(self)
    filter = strtrim(self:GetText() or ""):lower()
    SearchHint()
    if s.relayout then s.relayout() end
  end)
  searchBox:HookScript("OnEditFocusGained", SearchHint)
  searchBox:HookScript("OnEditFocusLost", SearchHint)
  searchBox:HookScript("OnEscapePressed", function(self) self:SetText("") end)
  SearchHint()
  -- back to the default settings of what this table edits (asks first)
  local noReset = custom and not store.reset
  local resetAll = UI.Button(holder, "Reset to default", 130, 20, function()
    if custom then
      if store.reset then UI.Confirm(store.resetText or "Reset to the default?", "Reset", function() store.reset(); UI.RefreshAll() end, true) end
    elseif roles then
      ConfirmRoleReset(nil)
    elseif matrix then
      UI.Confirm("Reset the tracked cooldowns of ALL zones to the default? Zone 1 goes back to the default spell list and the other zones are emptied.",
        "Reset", function() Cad:ResetTrackedAll(); UI.RefreshAll() end, true)
    else
      local zi = state.zone
      local z = Cad.db.zones[zi]
      if not z then return end
      UI.Confirm(F("Reset the tracked cooldowns of the zone \"{1}\" to the default spell list?", ZoneName(z, zi)),
        "Reset", function() Cad:ResetTracked(zi); UI.RefreshAll() end, true)
    end
  end)

  -- Role filter only: show the cooldowns of players whose role is unknown
  local unk
  if roles then
    unk = UI.Check(holder, "Show cooldowns of players with an unknown role",
      function() return Cad.db.showUnknownRole end,
      function(v) Cad.db.showUnknownRole = v; Cad:SyncRoster() end)
  end

  -- a module's table can have one check box in the top row (store.check = { label, get, set })
  if custom and store.check then
    unk = UI.Check(holder, store.check.label, store.check.get, store.check.set)
  end

  local noMatch = Text(c, "No spell matches the search.", "GameFontNormal", C.dim)
  noMatch:Hide()
  local empty = Text(c, "No active zones: enable one with the arrow button of its zone in the tree.", "GameFontNormal", C.gold)
  Place(empty, c, 10, -10)

  local function LayoutTop()
    local w = math.max(100, (holder:GetWidth() or 400) - 20)
    hint:SetWidth(w)
    local hh = hint:GetStringHeight() or 14
    local by = 6 + hh + 6
    -- the buttons go to a new line when they don't fit in the width
    local bx, brow = 10, 0
    local items = { expandBtn, collapseBtn, resetAll, searchBox }
    if noReset then resetAll:Hide(); table.remove(items, 3) end
    if unk then items[#items + 1] = unk end
    for _, b in ipairs(items) do
      local bw = (b == unk) and (22 + (unk.label:GetStringWidth() or 120) + 14) or (b:GetWidth() or 90)
      if bx > 10 and bx + bw > w + 10 then bx, brow = 10, brow + 1 end
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", holder, "TOPLEFT", bx, -(by + brow * 24))
      bx = bx + bw + 6
    end
    local hy = by + (brow + 1) * 24 + 2
    hsf:ClearAllPoints()
    hsf:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -hy)
    hsf:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -10, -hy)
    headCap:ClearAllPoints()
    headCap:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -hy)
    s.sf:ClearAllPoints()
    s.sf:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -(hy + 26))
    s.sf:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -10, 0)
    s.bar:ClearAllPoints()
    s.bar:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -(hy + 26))
    s.bar:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)
    s.Update()
  end
  holder:HookScript("OnSizeChanged", LayoutTop)
  -- the header strip is as wide as the list and shows the same horizontal part of it
  local Cull   -- defined below (the rows near the visible part of the list)
  s.afterUpdate = function()
    head:SetWidth(math.max(s.child:GetWidth() or 10, 10))
    hsf:SetHorizontalScroll(s.sf:GetHorizontalScroll() or 0)
    if Cull then Cull() end
  end

  -- "All cooldowns" row
  allFrame = CreateFrame("Frame", nil, c)
  allFrame:SetHeight(24)
  UI.Flat(allFrame, C.panel2, C.border)
  Place(Text(allFrame, "All cooldowns", "GameFontNormal"), allFrame, 10, -5)
  allRow = NewRow(allFrame, allIDs)
  if roles then allRow.reset = MakeReset(allFrame, nil) end

  -- one header per class
  for _, class in ipairs(Cad.classOrder) do
    local g = { rows = {}, ids = {}, expanded = false }
    groups[class] = g
    g.name = UI.ClassLabel(class)

    local header = CreateFrame("Button", nil, c)
    header:SetHeight(24)
    UI.Flat(header, C.panel, C.border)
    header:SetHighlightTexture(UI.FLAT)
    header:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.06)
    g.header = header

    g.mark = Text(header, "+", "GameFontNormal", C.gold)
    g.mark:SetPoint("LEFT", header, "LEFT", 8, 0)
    g.label = Text(header, "", "GameFontNormal")
    g.label:SetPoint("LEFT", header, "LEFT", 24, 0)
    local col = RAID_CLASS_COLORS[class]
    if col then g.label:SetTextColor(col.r, col.g, col.b) end

    g.cell = NewRow(header, g.ids, class)
    if roles then g.cell.reset = MakeReset(header, class) end
    header:SetScript("OnClick", function()
      g.expanded = not g.expanded
      s.relayout()
    end)
  end

  -- highlight of the row under the mouse: ONE driver for the whole table, 20 times a second
  -- (a per-row OnUpdate ran for every open row on every frame and dropped the fps with "Expand all")
  local hoverRows, hoverNext = {}, 0
  c:SetScript("OnUpdate", function(_, elapsed)
    hoverNext = hoverNext - elapsed
    if hoverNext > 0 then return end
    hoverNext = 0.05
    local over = MouseIsOver(s.sf)
    for i = 1, #hoverRows do
      local sr = hoverRows[i]
      if over and sr.frame:IsShown() and MouseIsOver(sr.frame) then sr.bg:Show() else sr.bg:Hide() end
    end
  end)

  -- only the rows near the visible part of the list stay shown: dragging the scroll bar with ~150 open rows
  -- (each with its check boxes) was slow. sr.want = the row is open; sr.y = its place in the list
  Cull = function()
    local top = s.sf:GetVerticalScroll() or 0
    local h = math.max(s.sf:GetHeight() or 0, 400)
    for i = 1, #hoverRows do
      local sr = hoverRows[i]
      local vis = false
      if sr.want then
        local yy = -(sr.y or 0)
        vis = (yy + 22 >= top - 80) and (yy <= top + h + 80)
      end
      if vis ~= sr.vis then
        sr.vis = vis
        if vis then sr.frame:Show() else sr.frame:Hide() end
      end
    end
  end
  s.onScroll = Cull

  -- one row per spell, created once and reused
  local function GetSpellRow(sp)
    local sr = spellRows[sp.id]
    if not sr then
      local row = CreateFrame("Frame", nil, c)
      row:SetHeight(22)
      row:Hide()
      local bg = row:CreateTexture(nil, "BACKGROUND")   -- highlight of the row under the mouse
      bg:SetAllPoints(row)
      bg:SetTexture(UI.FLAT)
      bg:SetVertexColor(1, 1, 1, 0.08)
      bg:Hide()
      local icon = row:CreateTexture(nil, "ARTWORK")
      icon:SetWidth(18)
      icon:SetHeight(18)
      icon:SetPoint("LEFT", row, "LEFT", 28, 0)
      icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      local ib = UI.IconTip(row, icon)
      local fs = Text(row, "")
      fs:SetPoint("LEFT", icon, "RIGHT", 8, 0)
      local cell = NewRow(row, { sp.id }, sp.class)
      cell.dur = Text(row, "", "GameFontHighlightSmall", C.dim)
      cell.dur:SetJustifyH("RIGHT")
      cell.dur:SetWidth(44)
      fs:SetHeight(14)
      fs:SetJustifyH("LEFT")
      -- mark of the spells that only exist for players with a talent; the tooltip says which one
      local tb = CreateFrame("Frame", nil, row)
      tb:SetWidth(14)
      tb:SetHeight(14)
      tb:SetPoint("RIGHT", cell.dur, "LEFT", -4, 0)
      tb:EnableMouse(true)
      local tt = tb:CreateTexture(nil, "ARTWORK")
      tt:SetAllPoints(tb)
      tt:SetTexture("Interface\\AddOns\\Cadence\\Media\\Textures\\CadenceTalent.tga")
      tt:SetVertexColor(0.62, 0.58, 0.45)   -- discreet: a dull gold, lit up when the mouse is over it
      tt:SetAlpha(0.55)
      tb:SetScript("OnEnter", function(self)
        local spell = self.spell
        if not spell then return end
        tt:SetVertexColor(1, 0.82, 0)
        tt:SetAlpha(1)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L("Needs talent"), C.gold[1], C.gold[2], C.gold[3])
        for _, tid in ipairs(spell.talents or {}) do GameTooltip:AddLine(GetSpellInfo(tid) or tostring(tid), 1, 1, 1) end
        GameTooltip:Show()
      end)
      tb:SetScript("OnLeave", function()
        tt:SetVertexColor(0.62, 0.58, 0.45)
        tt:SetAlpha(0.55)
        GameTooltip:Hide()
      end)
      tb:Hide()
      sr = { frame = row, icon = icon, text = fs, cell = cell, bg = bg, tb = tb, ib = ib }
      hoverRows[#hoverRows + 1] = sr
      spellRows[sp.id] = sr
    end
    local spellName, _, tex = GetSpellInfo(sp.id)
    sr.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
    sr.ib.spellID = sp.id
    local text = sp.label and L(sp.label) or spellName or sp.name or F("Spell {1}", sp.id)
    if sp.faction and spellName then text = text .. " (" .. L(sp.faction) .. ")" end
    if sp.custom then text = text .. "  |cff33ccff" .. L("[extra]") .. "|r" end
    if sp.module then text = text .. "  |cff66dd88" .. (type(sp.module) == "string" and ("[" .. sp.module .. "]") or L("[module]")) .. "|r" end
    if sp.changedBy then text = text .. "  |cffffd100" .. F("[{1}: edited]", (sp.changedBy:gsub("^%l", string.upper))) .. "|r" end
    if sp.edited then text = text .. "  |cffffd100" .. L("[edited]") .. "|r" end
    sr.text:SetText(text)
    local conditioned = sp.talents and #sp.talents > 0
    sr.tb.spell = conditioned and sp or nil
    if conditioned then sr.tb:Show() else sr.tb:Hide() end
    sr.text:ClearAllPoints()
    sr.text:SetPoint("LEFT", sr.icon, "RIGHT", 8, 0)
    sr.text:SetPoint("RIGHT", conditioned and sr.tb or sr.cell.dur, "LEFT", -4, 0)   -- the name is cut before the mark / the time
    sr.search = (((sp.label and (sp.label .. " ") or "") .. (spellName or sp.name or "")) .. " " .. sp.id):lower()
    sr.cell.dur:SetText(UI.FormatDur(sp.dur))
    return sr
  end

  -- rebuild the lists of every class from the current spells (base + the profile's customs)
  local function SyncRows()
    local current = {}
    wipe(allIDs)
    for _, sp in ipairs(Cad.spellList) do allIDs[#allIDs + 1] = sp.id end
    for _, class in ipairs(Cad.classOrder) do
      local g = groups[class]
      wipe(g.ids)
      wipe(g.rows)
      g.srs = g.srs or {}
      wipe(g.srs)
      for _, sp in ipairs(Cad.classSpells[class] or {}) do
        if Cad:ModuleSpellOn(sp.id) then   -- a module cooldown switched off is not listed
          local sr = GetSpellRow(sp)
          current[sp.id] = true
          g.ids[#g.ids + 1] = sp.id
          g.rows[#g.rows + 1] = sr.frame
          g.srs[#g.srs + 1] = sr
        end
      end
    end
    for id, sr in pairs(spellRows) do
      if not current[id] then sr.want = false; sr.vis = false; sr.frame:Hide() end
    end
  end

  -- check boxes of the columns, packed at the right of every row
  local function UpdateColumns()
    Columns()
    local n = #cols
    local inCol = {}
    for k, col in ipairs(cols) do inCol[col] = k end
    local durRight = 10 + math.max(n - 1, 0) * COLW + 16 + 10
    s.minWidth = 140 + 50 + math.max(n, 1) * COLW + 40   -- the check boxes stay visible down to a narrow window
    for _, r in ipairs(rows) do
      for _, col in ipairs(allKeys) do
        local k = inCol[col]
        if k then
          local cb = GetCell(r, col)
          cb:ClearAllPoints()
          cb:SetPoint("RIGHT", r.frame, "RIGHT", -(10 + (n - k) * COLW), 0)
          cb:Show()
        elseif r.cells[col] then
          r.cells[col]:Hide()
        end
      end
      if r.dur then
        r.dur:ClearAllPoints()
        r.dur:SetPoint("RIGHT", r.frame, "RIGHT", -durRight, 0)
      end
      if r.reset then
        r.reset:ClearAllPoints()
        r.reset:SetPoint("RIGHT", r.frame, "RIGHT", -durRight, 0)
      end
    end
    -- header strip: same width as the list (rows end 6 px before its right edge)
    timeTitle:ClearAllPoints()
    timeTitle:SetPoint("TOPRIGHT", head, "TOPRIGHT", -(6 + durRight), -6)
    for _, col in ipairs(allKeys) do
      local hb = colHeaders[col]
      if hb then
        local k = inCol[col]
        if k then
          hb:ClearAllPoints()
          hb:SetPoint("TOPRIGHT", head, "TOPRIGHT", -(24 - COLW / 2 + (n - k) * COLW), -2)
          hb:Show()
        else
          hb:Hide()
        end
      end
    end
    if zoneMatrix and n <= 1 then empty:Show() else empty:Hide() end
  end

  local function Put(frame, y)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", c, "TOPLEFT", 6, y)
    frame:SetPoint("TOPRIGHT", c, "TOPRIGHT", -6, y)
  end

  function s.relayout()
    local searching = filter ~= ""
    local y = (zoneMatrix and #cols <= 1) and -38 or -6
    if searching then allFrame:Hide() else Put(allFrame, y); allFrame:Show(); y = y - 28 end
    local shown = 0
    for _, class in ipairs(Cad.classOrder) do
      local g = groups[class]
      local open = searching or g.expanded
      local list = {}
      for _, sr in ipairs(g.srs or {}) do
        if not searching or sr.search:find(filter, 1, true) then list[#list + 1] = sr end
      end
      if searching and #list == 0 then
        g.header:Hide()
        for _, sr in ipairs(g.srs or {}) do sr.want = false end
      else
        shown = shown + 1
        Put(g.header, y)
        g.header:Show()
        g.mark:SetText(open and "-" or "+")
        y = y - 26
        local keep = {}
        for _, sr in ipairs(list) do
          keep[sr] = true
          if open then
            Put(sr.frame, y)
            sr.want, sr.y = true, y
            y = y - 22
          end
        end
        for _, sr in ipairs(g.srs or {}) do
          if not (open and keep[sr]) then sr.want = false end
        end
        y = y - 2
      end
    end
    if searching and shown == 0 then
      noMatch:ClearAllPoints()
      noMatch:SetPoint("TOPLEFT", c, "TOPLEFT", 10, y - 8)
      noMatch:Show()
      y = y - 34
    else
      noMatch:Hide()
    end
    s:SetContentHeight(-y + 10)
    Cull()
  end

  UI.OnRefresh(function()
    SyncRows()
    UpdateColumns()
    s.relayout()
    RefreshChecks()
    LayoutTop()
  end)
end

Cad.cfgBuildTable = BuildTable

---------------------------------------------------------------------
-- Zone page: Display (what the bars of this zone look like)
---------------------------------------------------------------------
local function BuildDisplay(s)
  local c = s.child
  local Box, Col = Cad.cfgBox, Cad.cfgCol

  -- the zone itself: name, how its bars grow, and its resets
  local zb = Box(c, -6, 152, "Zone")
  local nameLab = UI.Text(zb, "Name")
  Col(nameLab, zb, 1, 2, -32)
  local nameEdit = UI.BoundEdit(zb, 200, function() return Z().name end,
    function(text)
      text = strtrim(text or "")
      if text == "" then text = "Zone " .. state.zone end
      if Z().name ~= text then
        Z().name = text
        Cad:ApplyAnchor(state.zone)
        UI.RefreshAll()
      end
    end, 24)
  Col(nameEdit, zb, 1, 2, -50, true)
  Cad.cfgZoneNameEdit = nameEdit      -- "Rename" in the menu of a zone puts the cursor here
  local resetPos = UI.Button(zb, "Reset position", 130, 22, function() Cad:ResetZonePosition(state.zone) end)
  Col(resetPos, zb, 1, 1, -84)
  local resetLook = UI.Button(zb, "Reset to default", 150, 22, function()
    local zi = state.zone
    local z = Cad.db.zones[zi]
    if not z then return end
    UI.Confirm(F("Reset the look of the zone \"{1}\" (overwrite and its own display) to the default? Its name, position and cooldowns are kept.",
      ZoneName(z, zi)), "Reset", function() Cad:ResetZoneLook(zi); UI.RefreshAll() end, true)
  end)
  resetLook:SetPoint("LEFT", resetPos, "RIGHT", 10, 0)

  Cad.cfgNote(zb, "Ctrl + Alt + left click on one of its bars unlocks the zone to move it; click again to lock it.", 14, -116)

  -- own display for this zone
  local ob = Box(c, -166, 78, "Display of this zone")
  Col(UI.Check(ob, "Overwrite the general display for this zone",
    function() return Z().override end,
    function(v)
      Cad:SetOverride(state.zone, v)
      UI.RefreshAll()
    end), ob, 1, 1, -34)
  Cad.cfgNote(ob, "Off = follows Bars > Appearance (the values below are greyed out).", 36, -54)

  -- all the display options; greyed out and blocked until "Overwrite" is ticked
  local opts = CreateFrame("Frame", nil, c)
  opts:SetHeight(1000)
  opts:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -252)
  opts:SetPoint("TOPRIGHT", c, "TOPRIGHT", 0, -252)
  Cad.cfgBuildDisplay(opts, -4,
    function(k) return Z()[k] end,
    function(k, v) Cad:SetZoneDisplay(state.zone, k, v) end)
  local block = CreateFrame("Frame", nil, c)
  block:SetAllPoints(opts)
  block:SetFrameLevel(opts:GetFrameLevel() + 50)
  block:EnableMouse(true)

  UI.OnRefresh(function()
    local on = Z().override
    opts:SetAlpha(on and 1 or 0.35)
    if on then block:Hide() else block:Show() end
  end)
  s:SetContentHeight(1334)
end

---------------------------------------------------------------------
-- Showing the selected page
---------------------------------------------------------------------
local function EnsureHolder(map, key, build)
  local h = map[key]
  if h then return h end
  local holder = CreateFrame("Frame", nil, right)
  holder:Hide()
  local s = UI.Scroll(holder)
  s.minWidth = 470
  h = { holder = holder, scroll = s }
  map[key] = h
  build(s)
  return h
end

-- With no zones only the Profiles page works: the rest shows a message instead
local function IsBlocked()
  if #Cad.db.zones > 0 then return false end
  if state.kind ~= "page" then return true end
  local def = PageDef(state.key)
  return not (state.key == "profiles" or (def and (def.group == "reset" or def.group == "options" or def.noZones)))   -- these do not need zones (a module page can ask for it with noZones = true)
end

local function ShowCurrent()
  UI.CloseList()
  UI.CloseMenu()
  for _, h in pairs(pageHolders) do h.holder:Hide() end
  for _, h in pairs(zoneHolders) do h.holder:Hide() end
  if state.kind == "zone" and #Cad.db.zones == 0 then state.kind, state.key = "page", "tracking" end
  shownBlocked, shownKind = IsBlocked(), state.kind
  if shownBlocked then
    tabButtons:Hide()
    noZones:Show()
    UI.RefreshAll()
    return
  end
  noZones:Hide()

  local h, top
  if state.kind == "page" then
    local def = PageDef(state.key)
    h = EnsureHolder(pageHolders, def.key, def.build)
    top = 44
    tabButtons:Hide()
  else
    h = EnsureHolder(zoneHolders, state.tab, state.tab == "cds" and function(sc) BuildTable(sc, "single") end or BuildDisplay)
    top = 78
    tabButtons:Show()
  end
  h.holder:ClearAllPoints()
  h.holder:SetPoint("TOPLEFT", right, "TOPLEFT", 6, -top)
  h.holder:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -6, 36)
  h.holder:Show()
  h.scroll:Update()
  UI.RefreshAll()
end

local Select
Select = function(kind, key)
  state.kind = kind
  if kind == "zone" then state.zone = key else state.key = key end
  ShowCurrent()
end

-- "+ New zone" (tree button and the empty-profile page)
local function NewZone()
  local ok, res = Cad:AddZone()
  if not ok then Cad.Print(L(res)) return end
  expanded.active = true
  Select("zone", res)
  UI.RefreshAll()
end

---------------------------------------------------------------------
-- Left tree
---------------------------------------------------------------------
-- selected look of a tree row: tinted background + a gold bar on its left edge
local function MarkRow(r, on)
  if on then r.bg:Show(); r.accent:Show() else r.bg:Hide(); r.accent:Hide() end
end

local function MakeRow(onClick)
  local r = CreateFrame("Button", nil, left)
  r:SetHeight(22)
  r.bg = r:CreateTexture(nil, "BACKGROUND")
  r.bg:SetAllPoints(r)
  r.bg:SetTexture(UI.FLAT)
  r.bg:SetVertexColor(1, 0.82, 0, 0.22)
  r.bg:Hide()
  r.accent = r:CreateTexture(nil, "ARTWORK")
  r.accent:SetTexture(UI.FLAT)
  r.accent:SetVertexColor(1, 0.82, 0, 1)
  r.accent:SetWidth(2)
  r.accent:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
  r.accent:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
  r.accent:Hide()
  r:SetHighlightTexture(UI.FLAT)
  r:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.07)
  r.text = Text(r, "")
  r.text:SetPoint("LEFT", r, "LEFT", 10, 0)
  r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  r:SetScript("OnClick", onClick)
  return r
end

-- flat = a plain row (title in gold, +/- on the right); otherwise a boxed header (+/- on the left)
local function MakeHeader(key, flat)
  local h = CreateFrame("Button", nil, left)
  h.flat = flat
  h:SetHeight(flat and 22 or 24)
  if not flat then UI.Flat(h, C.panel2, C.border) end
  h:SetHighlightTexture(UI.FLAT)
  h:GetHighlightTexture():SetVertexColor(1, 1, 1, flat and 0.07 or 0.06)
  h.mark = Text(h, "-", "GameFontNormal", C.gold)
  h.text = Text(h, "", "GameFontNormal")
  if flat then
    h.mark:SetPoint("RIGHT", h, "RIGHT", -8, 0)
    h.text:SetPoint("LEFT", h, "LEFT", 10, 0)
  else
    h.mark:SetPoint("LEFT", h, "LEFT", 8, 0)
    h.text:SetPoint("LEFT", h, "LEFT", 24, 0)
  end
  h:SetScript("OnClick", function()
    expanded[key] = not expanded[key]
    Layout()
  end)
  headers[key] = h
  return h
end

local function BuildTree()
  for _, g in ipairs(PAGE_GROUPS) do MakeHeader(g[1], g[3]) end
  MakeHeader("active")
  MakeHeader("disabled")

  local sorted = {}
  for i, def in ipairs(Cad.cfgPages) do sorted[i] = def end
  local function Rank(def)
    for i, k in ipairs(PAGE_ORDER) do if k == def.key then return i end end
    return 100
  end
  local rank = {}
  for i, def in ipairs(sorted) do rank[def] = Rank(def) * 1000 + i end
  table.sort(sorted, function(a, b) return rank[a] < rank[b] end)
  for _, def in ipairs(sorted) do
    local key = def.key
    local r = MakeRow(function() Select("page", key) end)
    r.text:SetText(L(def.label))
    r.key = key
    r.group = GROUP_KNOWN[def.group] and def.group or "general"
    if r.group == "general" then r.text:SetFontObject(UI.FontObject("GameFontNormal")) end   -- same font as the group titles
    pageRows[#pageRows + 1] = r
  end

  newZone = UI.Button(left, "+ New zone", 100, 22, NewZone)
end

-- Export of one zone: opens Profiles > Export with only that zone ticked
local function ExportZone(zi)
  Select("page", "profiles")
  if Cad.cfgExportZone then Cad.cfgExportZone(zi) end
end

-- Rename: opens the page of the zone (Display tab, where its name is set) with the cursor in the Name field
local function RenameZone(zi)
  state.tab = "display"
  Select("zone", zi)
  local e = Cad.cfgZoneNameEdit
  if e then e:SetFocus(); e:HighlightText() end
end

-- Right click on a zone of the tree
local function ZoneMenu(zi)
  if not Cad.db.zones[zi] then return end
  UI.ContextMenu({
    { label = "Rename", fn = function() RenameZone(zi) end },
    { label = "Export", fn = function() ExportZone(zi) end },
    { label = "Delete zone", fn = function() DeleteZoneDialog(zi) end, danger = true },
  })
end

local function EnsureZoneRow(zi)
  if zoneRows[zi] then return zoneRows[zi] end
  local r = MakeRow(function(self, button)
    if button == "RightButton" then ZoneMenu(zi) else Select("zone", zi) end
  end)
  r.zone = zi
  r.toggle = UI.Button(r, "", 20, 16, function()
    local z = Cad.db.zones[zi]
    if not z then return end
    z.enabled = not z.enabled
    Cad:ZoneChanged(zi)
    UI.RefreshAll()
  end)
  r.toggle:SetPoint("RIGHT", r, "RIGHT", -3, 0)
  -- small button with an arrow: down = turn the zone off (it goes down to Disabled zones), up = turn it on (back up to Active zones)
  r.toggle.arrow = r.toggle:CreateTexture(nil, "OVERLAY")
  r.toggle.arrow:SetWidth(14)
  r.toggle.arrow:SetHeight(14)
  r.toggle.arrow:SetVertexColor(0.85, 0.85, 0.85)
  r.toggle.arrow:SetPoint("CENTER", r.toggle, "CENTER", 0, 0)
  function r.toggle:SetDirection(down)
    self.arrow:SetTexture("Interface\\AddOns\\Cadence\\Media\\Textures\\CadenceArrow.tga")   -- a plain white triangle pointing down
    if down then self.arrow:SetTexCoord(0, 1, 0, 1) else self.arrow:SetTexCoord(0, 1, 1, 0) end   -- flipped = pointing up
    self.tipText = down and "Disable this zone" or "Enable this zone"
  end
  r.toggle:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L(self.tipText or ""), 1, 1, 1, 1, 1)
    GameTooltip:Show()
  end)
  r.toggle:HookScript("OnLeave", function() GameTooltip:Hide() end)
  r.move = UI.Button(r, "Move", 40, 16, function()
    local z = Cad.db.zones[zi]
    if not z then return end
    z.locked = not z.locked
    Cad:ApplyAnchor(zi)
    UI.RefreshAll()
  end)
  r.move:SetPoint("RIGHT", r.toggle, "LEFT", -3, 0)
  UI.Tip(r.move, "Unlock to move")
  zoneRows[zi] = r
  return r
end

Layout = function()
  local y = -6
  local function Put(w, indent)
    w:ClearAllPoints()
    w:SetPoint("TOPLEFT", left, "TOPLEFT", 6 + (indent or 0), y)
    w:SetPoint("TOPRIGHT", left, "TOPRIGHT", -6, y)
  end
  -- narrow tree: shorter names, no "Move" button
  local lw = leftFrame:GetWidth() or 230
  local wide = lw >= 170
  local nameChars = math.max(4, math.floor((lw - (wide and 130 or 80)) / (6.5 * UI.GetFontSize() / 12)))

  -- left tree: one section per group of pages, then the zones at the bottom
  -- part: "head" = only the title, "rows" = only the pages, nil = both
  local function PageSection(key, label, group, flat, part)
    if part ~= "rows" then
      Put(headers[key])
      headers[key]:Show()
      headers[key].mark:SetText(expanded[key] and "-" or "+")
      headers[key].text:SetText(L(label))
      y = y - (flat and 22 or 28)
    end
    if part == "head" then return end
    for _, r in ipairs(pageRows) do
      if r.group == group then
        if expanded[key] then
          Put(r, 0)   -- the row (and its selection bar) always spans the full width; only its text is indented
          r.text:ClearAllPoints()
          r.text:SetPoint("LEFT", r, "LEFT", flat and 18 or 10, 0)   -- General's own pages: level of the group titles
          r:Show()
          y = y - 22
        else
          r:Hide()
        end
        MarkRow(r, state.kind == "page" and state.key == r.key)
        local needsZones = not (r.key == "profiles" or r.group == "reset")
        if #Cad.db.zones == 0 and needsZones then
          r.text:SetTextColor(0.5, 0.5, 0.52)   -- nothing to configure without zones
        else
          -- everything under General looks the same as the group titles (gold); pages inside a group are white
          if r.group == "general" then r.text:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
          else r.text:SetTextColor(0.92, 0.92, 0.92) end
        end
      end
    end
  end
  -- "General" folds everything up to the zones: the other groups first, its own pages (Options, Profiles) last
  PageSection("general", "General", "general", false, "head")
  for _, g in ipairs(PAGE_GROUPS) do
    if g[1] ~= "general" then
      local used = false
      for _, r in ipairs(pageRows) do if r.group == g[1] then used = true end end
      if used and expanded.general then
        PageSection(g[1], g[2], g[1], g[3])
      else
        headers[g[1]]:Hide()   -- e.g. Communication without its module installed
        for _, r in ipairs(pageRows) do if r.group == g[1] then r:Hide() end end
      end
    end
  end
  PageSection("general", "General", "general", false, "rows")
  y = y - 6

  for _, r in ipairs(zoneRows) do r:Hide() end
  local sections = { { "active", true, "Active zones" }, { "disabled", false, "Disabled zones" } }
  for _, sec in ipairs(sections) do
    local key, flag, label = sec[1], sec[2], sec[3]
    local n = 0
    for zi = 1, #Cad.db.zones do
      if (Cad.db.zones[zi].enabled and true or false) == flag then n = n + 1 end
    end
    Put(headers[key])
    headers[key].mark:SetText(expanded[key] and "-" or "+")
    headers[key].text:SetText(format("%s  |cff999999(%d)|r", L(label), n))
    y = y - 28
    for zi = 1, #Cad.db.zones do
      local z = Cad.db.zones[zi]
      local r = EnsureZoneRow(zi)
      if (z.enabled and true or false) == flag and expanded[key] then
        Put(r, 8)
        r:Show()
        y = y - 24
        r.text:SetText(UI.Cut(format("%d. %s", zi, ZoneName(z, zi)), nameChars))
        if flag then r.text:SetTextColor(0.92, 0.92, 0.92) else r.text:SetTextColor(0.5, 0.5, 0.52) end
        r.toggle:SetDirection(flag)
        if flag and wide then
          r.move:Show()
          r.move:SetActive(not z.locked)
        else
          r.move:Hide()
        end
        MarkRow(r, state.kind == "zone" and state.zone == zi)
      end
    end
    y = y - 6
  end
  Put(newZone)
  if #Cad.db.zones >= MAX then newZone:Hide() else newZone:Show() end
  y = y - 28
  treeScroll:SetContentHeight(-y + 4)
end

---------------------------------------------------------------------
-- Window
---------------------------------------------------------------------
local function BuildFrame()
  UI.ApplyFont()   -- saved font / size of the window texts
  local f = UI.Window("CadenceConfig", 900, 620, "DIALOG", 350, 200)
  -- remember the size (per account)
  local ui = Cad.root and Cad.root.ui
  if ui and tonumber(ui.w) and tonumber(ui.h) then
    f:SetWidth(math.max(350, math.min(ui.w, math.floor(UIParent:GetWidth()))))
    f:SetHeight(math.max(200, math.min(ui.h, math.floor(UIParent:GetHeight()))))
  end
  f.onResized = function(self)
    if Cad.root then
      Cad.root.ui = Cad.root.ui or {}
      Cad.root.ui.w = math.floor(self:GetWidth() + 0.5)
      Cad.root.ui.h = math.floor(self:GetHeight() + 0.5)
    end
  end
  f:SetAlpha(Cad.GetWindowAlpha())
  local title = f.title
  -- version: small grey text in the top-left corner of the title bar; the centred title keeps clear of it
  local verText = UI.Text(title:GetParent(), "", "GameFontNormalSmall")
  verText:SetPoint("TOPLEFT", f, "TOPLEFT", 9, -8)
  verText:SetTextColor(0.6, 0.6, 0.6)
  title:ClearAllPoints()
  title:SetPoint("LEFT", f, "TOPLEFT", 84, -15)
  title:SetPoint("RIGHT", f, "TOPRIGHT", -34, -15)

  leftFrame = CreateFrame("Frame", nil, f)
  leftFrame:SetWidth(200)
  leftFrame:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -38)
  leftFrame:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 8, 8)
  UI.Flat(leftFrame, C.panel, C.border)
  -- the tree scrolls (and clips) when the window is short
  local treeHolder = CreateFrame("Frame", nil, leftFrame)
  treeHolder:SetPoint("TOPLEFT", leftFrame, "TOPLEFT", 1, -1)
  treeHolder:SetPoint("BOTTOMRIGHT", leftFrame, "BOTTOMRIGHT", -1, 1)
  treeScroll = UI.Scroll(treeHolder)
  -- the scroll area uses the whole width (the 6 px bar floats over the 6 px margin of the rows), so there is no empty strip at the right of the tree
  treeScroll.sf:ClearAllPoints()
  treeScroll.sf:SetPoint("TOPLEFT", treeHolder, "TOPLEFT", 0, 0)
  treeScroll.sf:SetPoint("BOTTOMRIGHT", treeHolder, "BOTTOMRIGHT", 0, 0)
  left = treeScroll.child

  right = CreateFrame("Frame", nil, f)
  right:SetPoint("TOPLEFT", leftFrame, "TOPRIGHT", 6, 0)
  right:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 8)
  UI.Flat(right, C.panel, C.border)

  -- header band of the right side: title on the left (zone controls on the right), a line under it
  local headBg = right:CreateTexture(nil, "BACKGROUND")
  headBg:SetTexture(UI.FLAT)
  headBg:SetVertexColor(C.panel2[1], C.panel2[2], C.panel2[3], 1)
  headBg:SetHeight(39)
  headBg:SetPoint("TOPLEFT", right, "TOPLEFT", 1, -1)
  headBg:SetPoint("TOPRIGHT", right, "TOPRIGHT", -1, -1)
  local headLine = right:CreateTexture(nil, "ARTWORK")
  headLine:SetTexture(UI.FLAT)
  headLine:SetVertexColor(C.border[1], C.border[2], C.border[3], 1)
  headLine:SetHeight(1)
  headLine:SetPoint("TOPLEFT", right, "TOPLEFT", 1, -40)
  headLine:SetPoint("TOPRIGHT", right, "TOPRIGHT", -1, -40)
  headTitle = Text(right, "", "GameFontNormalLarge")
  headTitle:SetPoint("LEFT", right, "TOPLEFT", 14, -20)

  -- zone controls always visible while a zone is selected
  zoneControls = CreateFrame("Frame", nil, right)
  zoneControls:SetAllPoints(right)
  -- background of the controls: when the window is narrow they cover the end of the zone name
  local ctrlBg = zoneControls:CreateTexture(nil, "BACKGROUND")
  ctrlBg:SetTexture(UI.FLAT)
  ctrlBg:SetVertexColor(C.panel2[1], C.panel2[2], C.panel2[3], 1)
  local delBtn = UI.Button(zoneControls, "Delete zone", 96, 22, function() DeleteZoneDialog(state.zone) end)
  delBtn.text:SetTextColor(C.bad[1], C.bad[2], C.bad[3])
  delBtn:SetPoint("TOPRIGHT", right, "TOPRIGHT", -10, -9)
  local en = UI.Check(zoneControls, "Enabled",
    function() return Z().enabled end,
    function(v)
      Z().enabled = v
      Cad:ZoneChanged(state.zone)
      UI.RefreshAll()
    end)

  local mv = UI.Check(zoneControls, "Unlock to move",
    function() return not Z().locked end,
    function(v)
      Z().locked = not v
      Cad:ApplyAnchor(state.zone)
      UI.RefreshAll()
    end)
  -- from the right: [Delete zone]  [x] Unlock to move  [x] Enabled (each one anchored to the previous, so any font size fits)
  mv.label:ClearAllPoints()
  mv.label:SetPoint("RIGHT", delBtn, "LEFT", -16, 0)
  mv:SetPoint("RIGHT", mv.label, "LEFT", -6, 0)
  en.label:ClearAllPoints()
  en.label:SetPoint("RIGHT", mv, "LEFT", -18, 0)
  en:SetPoint("RIGHT", en.label, "LEFT", -6, 0)

  -- fixed bar at the bottom of every page: the two test modes (each one is lit while it is on)
  local testBar = CreateFrame("Frame", nil, right)
  testBar:SetHeight(30)
  testBar:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 1, 1)
  testBar:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -1, 1)
  UI.Flat(testBar, C.field, C.border)
  local tb = UI.Button(testBar, "Test bars", 80, 20, function()
    if Cad:IsTesting() then Cad:StopTest() else Cad:StartTest() end
  end)
  tb:SetPoint("LEFT", testBar, "LEFT", 8, 0)
  local sb = UI.Button(testBar, "Static test", 80, 20, function()
    if Cad:IsStaticTesting() then Cad:StopStaticTest() else Cad:StartStaticTest() end
  end)
  sb:SetPoint("LEFT", tb, "RIGHT", 6, 0)
  local th = UI.Help(testBar, "Test modes", {
    "Test bars: animated fake players that use their cooldowns.",
    "Static test: one ready bar of each class, no animation (to adjust the look of a class).",
    "Both can be on at the same time; the lit button is the one that is on.",
  })
  th:SetPoint("LEFT", sb, "RIGHT", 10, 0)

  -- right side: "About" with a link arrow (clear of the resize grip of the window); "Made by" in the middle, only if it fits
  local about = UI.Button(testBar, "About", 64, 20, function() Cad.OpenAbout() end)
  about:SetPoint("RIGHT", testBar, "RIGHT", -26, 0)
  about.text:ClearAllPoints()
  about.text:SetPoint("LEFT", about, "LEFT", 8, 0)
  -- as wide as its text plus the arrow
  about:SetWidth(math.max(64, math.ceil(about.text:GetStringWidth() or 30) + 8 + 6 + 11 + 8))
  local linkIcon = about:CreateTexture(nil, "OVERLAY")
  linkIcon:SetTexture("Interface\\AddOns\\Cadence\\Media\\Textures\\CadenceLink.tga")
  linkIcon:SetWidth(11)
  linkIcon:SetHeight(11)
  linkIcon:SetPoint("RIGHT", about, "RIGHT", -8, 0)
  linkIcon:SetVertexColor(0.75, 0.75, 0.75)
  -- Discord and GitHub icons to the left of About (click: a small window with the link to copy)
  local function LinkIcon(which, anchor, gap)
    local def = Cad.LINKS[which]
    local btn = CreateFrame("Button", nil, testBar)
    btn:SetWidth(18)
    btn:SetHeight(18)
    btn:SetPoint("RIGHT", anchor, "LEFT", -gap, 0)
    local tex = btn:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints(btn)
    tex:SetTexture("Interface\\AddOns\\Cadence\\Media\\Textures\\" .. def.icon)
    tex:SetAlpha(0.85)
    btn:SetScript("OnEnter", function(self)
      tex:SetAlpha(1)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(def.name, 1, 1, 1)
      GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() tex:SetAlpha(0.85); GameTooltip:Hide() end)
    btn:SetScript("OnClick", function() Cad.OpenLink(which) end)
    return btn
  end
  local ghIcon = LinkIcon("github", about, 8)
  local dcIcon = LinkIcon("discord", ghIcon, 6)
  -- "Made by" sits right next to the icons; it is hidden when the window is too narrow to show it clear of the test buttons
  local madeBy = UI.Text(testBar, "Made by Chupanki", "GameFontHighlightSmall", C.dim)
  madeBy:SetPoint("RIGHT", dcIcon, "LEFT", -10, 0)
  local ICONS_W = 8 + 18 + 6 + 18   -- both icons and their gaps
  local function FitMadeBy()
    local leftEnd = 8 + tb:GetWidth() + 6 + sb:GetWidth() + 10 + 16 + 12   -- test buttons and their "?"
    local iconsStart = testBar:GetWidth() - 26 - about:GetWidth() - ICONS_W
    local textStart = iconsStart - 10 - (madeBy:GetStringWidth() or 0)
    if iconsStart >= leftEnd then ghIcon:Show(); dcIcon:Show() else ghIcon:Hide(); dcIcon:Hide() end
    if textStart >= leftEnd then madeBy:Show() else madeBy:Hide() end
  end
  testBar:SetScript("OnSizeChanged", FitMadeBy)
  testBar:SetScript("OnShow", FitMadeBy)
  -- the window never gets narrower than what the bar needs: test buttons + About (the icons and "Made by" hide before that).
  -- The page area is about 73 % of the window minus 22 px (the tree takes the rest).
  do
    local barMin = 8 + tb:GetWidth() + 6 + sb:GetWidth() + 10 + 16 + 8 + about:GetWidth() + 26
    local minW = math.max(350, math.ceil((barMin + 22) / 0.73) + 4)
    f:SetMinResize(minW, 200)
    if f:GetWidth() < minW then f:SetWidth(minW) end
  end

  UI.OnRefresh(function()
    FitMadeBy()
    tb:SetActive(Cad:IsTesting())
    sb:SetActive(Cad:IsStaticTesting())
  end)

  -- shown instead of the pages while the profile has no zones
  noZones = CreateFrame("Frame", nil, right)
  noZones:SetPoint("TOPLEFT", right, "TOPLEFT", 6, -44)
  noZones:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -6, 36)
  noZones:Hide()
  Place(UI.Button(noZones, "+ New zone", 130, 26, NewZone), noZones, 20, -20)
  UI.Fit(Text(noZones, "This profile has no zones, so there is nothing to configure yet. Create a zone with the button above (or \"+ New zone\" in the tree), or pick another profile in General > Profiles.",
    "GameFontNormal", C.gold), noZones, 20, -62, 20, 150, 600)

  -- zone tabs
  tabButtons = CreateFrame("Frame", nil, right)
  tabButtons:SetHeight(26)
  tabButtons:SetPoint("TOPLEFT", right, "TOPLEFT", 10, -44)
  tabButtons:SetPoint("TOPRIGHT", right, "TOPRIGHT", -10, -44)
  local tabs = {}
  local tabDefs = { { "cds", "Cooldowns" }, { "display", "Display" } }
  for i, def in ipairs(tabDefs) do
    local b = UI.Button(tabButtons, def[2], 100, 26, function()
      state.tab = def[1]
      ShowCurrent()
    end)
    b:SetPoint("TOPLEFT", tabButtons, "TOPLEFT", (i - 1) * 104, 0)
    b.tab = def[1]
    tabs[i] = b
  end
  local line = tabButtons:CreateTexture(nil, "ARTWORK")
  line:SetTexture(UI.FLAT)
  line:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.8)
  line:SetHeight(1)
  line:SetPoint("BOTTOMLEFT", tabButtons, "BOTTOMLEFT", 0, -1)
  line:SetPoint("BOTTOMRIGHT", tabButtons, "BOTTOMRIGHT", 0, -1)

  BuildTree()

  -- width-dependent parts: tree width, title length, zone controls
  UpdateChrome = function()
    local fw = f:GetWidth() or 900
    leftFrame:SetWidth(math.max(110, math.min(200, math.floor(fw * 0.27))))
    local rw = fw - leftFrame:GetWidth() - 22
    local ctrlW = 0   -- width the zone controls take at the right of the header
    if state.kind == "zone" then
      -- they never disappear: 1 = full, 2 = short labels, 3 = only the Delete button
      local tier = (rw >= 410) and 1 or ((rw >= 280) and 2 or 3)
      zoneControls:Show()
      delBtn:SetWidth(tier == 1 and 96 or 62)
      delBtn:SetLabel(tier == 1 and "Delete zone" or "Delete")
      mv.label:SetText(L(tier == 1 and "Unlock to move" or "Move"))
      mv:SetHitRectInsets(0, -(mv.label:GetStringWidth() + 8), 0, 0)
      if tier == 3 then
        en:Hide(); en.label:Hide(); mv:Hide(); mv.label:Hide()
      else
        en:Show(); en.label:Show(); mv:Show(); mv.label:Show()
      end
      ctrlW = (tier == 1) and 340 or ((tier == 2) and 220 or 90)
      ctrlBg:ClearAllPoints()
      if tier == 3 then
        ctrlBg:SetPoint("TOPLEFT", delBtn, "TOPLEFT", -10, 8)
      else
        ctrlBg:SetPoint("TOPLEFT", en, "TOPLEFT", -10, 11)
      end
      ctrlBg:SetPoint("BOTTOMRIGHT", right, "TOPRIGHT", -1, -39)
    else
      zoneControls:Hide()
    end
    -- controls a page puts at the right of its header (def.headControls(parent) -> frame, built once)
    local def = (state.kind ~= "zone") and PageDef(state.key) or nil
    for k, fr in pairs(headCtl) do if not (def and k == def.key) then fr:Hide() end end
    if def and def.headControls then
      local fr = headCtl[def.key]
      if not fr then
        fr = def.headControls(right)
        fr:SetPoint("TOPRIGHT", right, "TOPRIGHT", -10, -9)
        headCtl[def.key] = fr
      end
      fr:Show()
      ctrlW = fr:GetWidth() + 10
    end
    return rw, ctrlW
  end
  f:SetScript("OnSizeChanged", function()
    UpdateChrome()
    Layout()
  end)

  UI.OnRefresh(function()
    verText:SetText("Beta v" .. (GetAddOnMetadata("Cadence", "Version") or "?"))
    title:SetText(F("Cadence Cooldown Tracker  |cff999999- profile: {1}|r", Cad.profileName or "?"))
    if state.kind == "zone" and #Cad.db.zones == 0 then state.kind, state.key = "page", "tracking" end
    if shownBlocked ~= IsBlocked() or shownKind ~= state.kind then
      ShowCurrent()   -- zones were deleted / added or a profile with other zones was selected
      return
    end
    local rw, ctrlW = UpdateChrome()
    if state.kind == "zone" then
      local z = Z()
      local room = rw - 30 - ctrlW   -- the zone controls take the right part of the header
      local t = UI.Cut(format("%d. %s", state.zone, ZoneName(z, state.zone)), math.max(6, math.floor(room / 8)))
      if not z.enabled then t = t .. "  |cff999999" .. L("(off)") .. "|r" end
      headTitle:SetText(t)
      for _, b in ipairs(tabs) do b:SetActive(b.tab == state.tab) end
    else
      headTitle:SetText(L(PageDef(state.key).title))
    end
    Layout()
  end)

  f:SetScript("OnHide", function()
    UI.CloseList()
    Cad.cfgHideCopy()
  end)
  f:SetScript("OnShow", ShowCurrent)

  tinsert(UISpecialFrames, "CadenceConfig")   -- close with Esc
  return f
end

-- Re-reads every widget (after a profile switch or a change of the custom cooldowns)
function Cad:RefreshConfig()
  if frame then UI.RefreshAll() end
end

-- /cad add without a cooldown: open the Custom cooldowns page with the spell filled in
function Cad:OpenCustomForm(id, class, dur, buff, effect)
  if not frame then
    Cad:ToggleConfig()
  elseif not frame:IsShown() then
    frame:Show()
  end
  Select("page", "custom")
  if Cad.cfgForm then Cad.cfgForm.fill(id, class, dur, buff, effect) end
end

function Cad:ToggleConfig()
  if not frame then
    -- First time: a new frame is already visible, so it must not be toggled off.
    frame = BuildFrame()
    frame:Hide()      -- reset so OnShow fires and refreshes the widgets
    frame:Show()
    return
  end
  if frame:IsShown() then frame:Hide() else frame:Show() end
end

-- /cad reset: the window can be dragged off the screen, this brings it back to the center
function Cad:ResetConfigWindow()
  if not frame then
    self:ToggleConfig()
  else
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    frame:Show()
  end
  Cad.Print("configuration window moved to the center of the screen.")
end
