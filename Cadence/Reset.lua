-- Reset.lua
-- Reset of the cooldown bars when the game / server resets the cooldowns of the players.
--   * Command / button: always resets (Cad:ResetAllCooldowns("command")).
--   * Built-in sources (each one is a check box, all need "Enable cooldown reset"):
--       - DBM callbacks DBM_Kill / DBM_Wipe
--       - Comparison: several of your own cooldowns become ready at once without using them
--   * Modules (other addons, other folders) call Cad:RegisterModule and Cad:RequestReset.
-- A module only says WHEN: it calls Cad:RequestReset(source, modId). WHAT gets reset (eligible players, excluded spells) is decided here.
-- The spells that are never reset are one list for every source (Cooldown reset > Reset rules).
local _, Cad = ...
_G.CadenceAPI = Cad   -- module addons get the table from here

local GetTime = GetTime
local L, F = Cad.L, Cad.F

---------------------------------------------------------------------
-- Modules
--   def = { id, label, title, description, default (bool),
--           changes = { [spellID] = { dur, buff, minus } } optional: new values for spells that exist (while the module is ticked),
--           onToggle(active) optional: called when the module turns on / off (register / unregister its events),
--           build(s, y)     optional: extra widgets of the module page (s.child, returns the next free y) }
---------------------------------------------------------------------
Cad.resetModules = {}
local modById = {}

function Cad:ModOpt(id, default)
  local v = self.db and self.db.resetMods[id]
  if v == nil then return default and true or false end
  return v
end

-- Only ONE reset source is active: ticking a source (DBM, Comparison or a module) unticks all the others.
-- key = "dbm" | "compare" | module id
function Cad:SetResetSource(key, on)
  if on then
    self.db.resetDBM, self.db.resetCompare = false, false
    for id in pairs(modById) do self.db.resetMods[id] = false end
  end
  if key == "dbm" then self.db.resetDBM = on
  elseif key == "compare" then self.db.resetCompare = on
  else self.db.resetMods[key] = on end
  self:UpdateModules()
  if Cad.UI and Cad.UI.RefreshAll then Cad.UI.RefreshAll() end
end

-- A module only works while its check box is ticked (and "Enable cooldown reset" is on).
-- def.onToggle(active) optional: the module starts / stops listening (register or unregister its events).
-- UpdateModules is cheap and idempotent: it is called whenever a setting or the profile can have changed.
local modState = {}
function Cad:UpdateModules()
  -- spells a module brings (def.noReset): they join the list of spells that are not reset when the module is ticked
  -- and leave it when it is unticked (only the ones it brought: a spell the user added by hand stays, and one the
  -- user removed while the module was on does not come back until the module is switched off and on again)
  local ex = self.db and self.db.resetExcl
  if ex then
    ex.seeded = ex.seeded or {}
    for _, def in ipairs(self.resetModules) do
      if def.noReset then
        local active = self:ModOpt(def.id, def.default) and true or false
        local tag = "mod:" .. def.id
        if active and not ex.seeded[def.id] then
          ex.seeded[def.id] = true
          ex.base = ex.base or {}
          ex[tag] = ex[tag] or {}
          for _, id in ipairs(def.noReset) do
            ex.base[id] = true
            ex[tag][id] = true       -- where it came from (for the "added by" text)
          end
        elseif not active and ex.seeded[def.id] then
          ex.seeded[def.id] = nil
          for id in pairs(ex[tag] or {}) do
            if ex.base then ex.base[id] = nil end
          end
          ex[tag] = nil
        end
      end
    end
  end
  -- spell changes of a module follow its check box only (not the reset switch)
  for _, mc in ipairs(self.moduleChanges) do
    local on = self:ModOpt(mc.module, mc.default) and true or false
    if self.changesState[mc.module] ~= on then
      self.changesState[mc.module] = on
      self:ApplyOverrides()
      if self.SyncRoster and self.db then self:SyncRoster() end
    end
  end
  for _, def in ipairs(self.resetModules) do
    local on = (self.db and self.db.resetEnabled and self:ModOpt(def.id, def.default)) and true or false
    if modState[def.id] ~= on then
      modState[def.id] = on
      self:Debug("reset", "module %s %s", def.id, on and "on" or "off")
      if def.onToggle then def.onToggle(on) end
    end
  end
end

function Cad:RegisterModule(def)
  if type(def) ~= "table" or not def.id or modById[def.id] then return end
  modById[def.id] = def
  self.resetModules[#self.resetModules + 1] = def
  -- def.changes: new values for spells that already exist (see Cad.moduleChanges in Data.lua)
  if type(def.changes) == "table" then
    self.moduleChanges[#self.moduleChanges + 1] = { module = def.id, default = def.default, changes = def.changes }
    self.changesState = self.changesState or {}
    self.changesState[def.id] = self:ModOpt(def.id, def.default) and true or false
    self:ApplyOverrides()
  end
  self:UpdateModules()
  -- its own page in the left tree
  self.cfgPages[#self.cfgPages + 1] = {
    key = "mod_" .. def.id, label = def.label, title = def.title or def.label, group = "reset",
    build = function(s) Cad.BuildModulePage(s, def) end,
  }
end

function Cad:RequestReset(source, modId)
  if not self.db then return end
  if not self.db.resetEnabled then self:Debug("reset", "%s asked for a reset: ignored (cooldown reset is off)", source) return end
  local def = modId and modById[modId]
  if def then
    if not self:ModOpt(def.id, def.default) then self:Debug("reset", "%s asked for a reset: ignored (module is off)", source) return end
  end
  -- several sources / the server message twice: one reset is enough
  local now = GetTime()
  if self.lastReset and now - self.lastReset < 2 then
    self:Debug("reset", "%s asked for a reset: ignored (another one %.1f s ago)", source, now - self.lastReset)
    return
  end
  self.lastReset = now
  self:ResetAllCooldowns(source)
end

-- Spell IDs a module says it never resets (def.noReset = { spellID, ... }), as "Name (Class)" texts
function Cad.ModuleNoResetNames(def)
  local out = {}
  for _, id in ipairs(def and def.noReset or {}) do
    local sp = Cad.spells[id]
    local name = GetSpellInfo(id) or (sp and sp.name) or F("Spell {1}", id)
    out[#out + 1] = sp and (name .. " (" .. Cad.UI.ClassLabel(sp.class) .. ")") or name
  end
  return out
end

-- Who gets the reset: players that are in the group, online and (in a raid) inside the same zone / instance.
-- Dead and out-of-range players DO get it. Someone who left, is offline or is outside keeps the cooldown.
function Cad:ResetEligible(name)
  local r = self.roster[name]
  local unit = r and r.unit
  if not unit then return false end
  if UnitIsUnit(unit, "player") then return true end
  if not UnitIsConnected(unit) then return false end
  if GetNumRaidMembers() > 0 then
    local idx = unit:match("^raid(%d+)$")
    if idx then
      local zone = select(7, GetRaidRosterInfo(tonumber(idx)))
      if zone and zone ~= "" and zone ~= GetRealZoneText() then return false end
    end
  end
  return true
end

-- Called for every bar by ResetAllCooldowns: true = leave it alone.
-- The command / button ("command") resets everything, with no rule at all.
function Cad:ResetExcluded(name, spellID, reason)
  if reason == "command" then return false end
  if not self:ResetEligible(name) then self.skipWhy = "not eligible" return true end
  local t = self.db.resetExcl.base          -- ONE list for every source (Cooldown reset > Reset rules)
  if t and t[spellID] then self.skipWhy = "excluded list" return true end
  return false
end

---------------------------------------------------------------------
-- Source: DBM
---------------------------------------------------------------------
local function HookDBM()
  if Cad.dbmHooked or not DBM or not DBM.RegisterCallback then return end
  Cad.dbmHooked = true
  DBM:RegisterCallback("DBM_Kill", function()
    Cad:Debug("src", "dbm: kill reported%s", (Cad.db and Cad.db.resetDBM) and "" or " (source is off)")
    if Cad.db and Cad.db.resetDBM then Cad:RequestReset("dbm kill") end
  end)
  DBM:RegisterCallback("DBM_Wipe", function()
    Cad:Debug("src", "dbm: wipe reported%s", (Cad.db and Cad.db.resetDBM) and "" or " (source is off)")
    if Cad.db and Cad.db.resetDBM then Cad:RequestReset("dbm wipe") end
  end)
end

---------------------------------------------------------------------
-- Source: comparison. SyncOwnCooldowns (every 0.5 s) compares your real cooldowns with the bars; when
-- 3 or more that had more than 5 s left are ready in the same pass, it is a reset (a single one is a
-- proc: Divine Storm, Cold Snap...). It only sees your own cooldowns.
---------------------------------------------------------------------
local COMPARE_MIN = 3
local SPELL_RESET_WINDOW = 3   -- seconds after using Cold Snap / Readiness / Preparation
function Cad:OnReadyEarly(n)
  if GetTime() - (self.lastResetSpell or -100) < SPELL_RESET_WINDOW then return end
  if n >= COMPARE_MIN and self.db and self.db.resetCompare then self:RequestReset("comparison") end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function() HookDBM() end)

---------------------------------------------------------------------
-- List widget: a drop-down to ADD things (spells, bosses...) and the list of what is stored, each with an [x].
-- cfg = { heading, store() -> table [key]=true, choices() -> { {key, label, icon}, ... }, describe(key) -> label, icon,
--         sortKey(key), pickerText, filter = { options, get, set } (optional second list, e.g. the class) }
-- Several widgets in a page stack one below the other (each one is anchored to the previous one).
---------------------------------------------------------------------
local function FitPage(s)
  if s.stack then s.stack:Update() end
end

function Cad.BuildPickList(s, y, cfg)
  local UI = Cad.UI
  local c = s.child

  -- framed block (title + controls + rows); it goes at the end of the page's stack of blocks
  local box = Cad.cfgBox(c, y, 100, cfg.heading)
  s.stack = s.stack or Cad.cfgStack(s, y)
  s.stack:Attach(box)

  local byLabel = {}
  local function Items()
    wipe(byLabel)
    local labels = {}
    for _, ch in ipairs(cfg.choices()) do
      labels[#labels + 1] = ch.label
      byLabel[ch.label] = ch
    end
    return labels
  end

  -- the class list and the "Add a spell" list, side by side
  local x = 14
  if cfg.filter then
    UI.Place(UI.Choice(box, 120, cfg.filter.options, cfg.filter.get,
      function(v) cfg.filter.set(v); UI.RefreshAll() end), box, 14, -32)
    x = 142
  end

  local rows = {}
  local Refresh
  UI.Fit(UI.Picker(box, 200, Items,
    function() return L(cfg.pickerText) end,
    function(label)
      local ch = byLabel[label]
      if ch then cfg.store()[ch.key] = true; if cfg.onChange then cfg.onChange(ch.key) end; Refresh() end
    end,
    function(row, label)
      local ch = byLabel[label]
      row.iconPath = ch and ch.icon or nil
    end), box, x, -32, 14, 140, 300)

  local empty = UI.Text(box, "(nothing excluded)", "GameFontHighlightSmall", UI.C.dim)
  UI.Place(empty, box, 14, -70)

  local function Row(i)
    local row = rows[i]
    if not row then
      row = CreateFrame("Frame", nil, box)
      row:SetHeight(22)
      row.icon = row:CreateTexture(nil, "ARTWORK")
      row.icon:SetWidth(18)
      row.icon:SetHeight(18)
      row.icon:SetPoint("LEFT", row, "LEFT", 0, 0)
      row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      row.del = UI.Button(row, "x", 22, 18, function()
        cfg.store()[row.key] = nil
        if cfg.onChange then cfg.onChange(row.key) end
        Refresh()
      end)
      row.del:SetPoint("RIGHT", row, "RIGHT", 0, 0)      -- always at the right edge of the block
      row.text = UI.Text(row, "", "GameFontHighlightSmall")
      row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
      row.text:SetPoint("RIGHT", row.del, "LEFT", -6, 0)  -- follows the width (cut if it does not fit)
      row.text:SetHeight(14)
      rows[i] = row
    end
    return row
  end

  Refresh = function()
    local keys = {}
    for k in pairs(cfg.store()) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
      local ka, kb = cfg.sortKey(a), cfg.sortKey(b)
      if ka ~= kb then return ka < kb end
      return tostring(a) < tostring(b)
    end)
    for i, k in ipairs(keys) do
      local row = Row(i)
      local label, icon = cfg.describe(k)
      row.key = k
      row.text:SetText(label)
      if icon then row.icon:SetTexture(icon); row.icon:Show() else row.icon:Hide() end
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", box, "TOPLEFT", 14, -66 - (i - 1) * 24)
      row:SetPoint("TOPRIGHT", box, "TOPRIGHT", -14, -66 - (i - 1) * 24)
      row:Show()
    end
    for i = #keys + 1, #rows do rows[i]:Hide() end
    if #keys == 0 then empty:Show() else empty:Hide() end
    box:SetHeight(74 + math.max(#keys, 1) * 24)
    FitPage(s)
  end
  UI.OnRefresh(Refresh)
  Refresh()
  return box
end

-- Spells that a source never resets: class + spell drop-downs (with icons) and the list. key = module id or "base".
function Cad.BuildSpellExclusion(s, y, key, heading)
  local UI = Cad.UI
  local st = { class = select(2, UnitClass("player")) or Cad.classOrder[1] }
  local options = {}
  for i, class in ipairs(Cad.classOrder) do options[i] = { class, UI.ClassLabel(class) } end
  local function NameOf(id)
    local sp = Cad.spells[id]
    return GetSpellInfo(id) or (sp and sp.name) or F("Spell {1}", id)
  end
  return Cad.BuildPickList(s, y, {
    heading = heading or "Spells that are NOT reset (every source)",
    -- removing or adding a spell by hand: it no longer counts as brought by a module
    onChange = function(id)
      for k, t in pairs(Cad.db.resetExcl) do
        if type(k) == "string" and k:sub(1, 4) == "mod:" then t[id] = nil end
      end
    end,
    pickerText = "Add a spell...",
    store = function()
      local t = Cad.db.resetExcl[key]
      if not t then t = {}; Cad.db.resetExcl[key] = t end
      return t
    end,
    filter = { options = options, get = function() return st.class end, set = function(v) st.class = v end },
    choices = function()
      local list, have = {}, Cad.db.resetExcl[key] or {}
      for _, sp in ipairs(Cad.classSpells[st.class] or {}) do
        if not have[sp.id] then
          list[#list + 1] = { key = sp.id, label = NameOf(sp.id), icon = select(3, GetSpellInfo(sp.id)) }
        end
      end
      return list
    end,
    describe = function(id)
      local sp = Cad.spells[id]
      local cl = sp and UI.ClassLabel(sp.class) or ""
      local from = ""
      if key == "base" then   -- which module brought it (it is added when the module is installed; the user can remove it)
        for _, m in ipairs(Cad.resetModules or {}) do
          local own = Cad.db.resetExcl["mod:" .. m.id]
          if own and own[id] then from = F("  |cff999999- added by {1}|r", L(m.shortLabel or m.title or m.label or m.id)) end
        end
      end
      return NameOf(id) .. "  (" .. cl .. ")" .. from, select(3, GetSpellInfo(id))
    end,
    sortKey = function(id) local sp = Cad.spells[id]; return sp and sp.index or 9999 end,
  })
end

---------------------------------------------------------------------
-- Page of a module (left tree): enable, description, the module's own widgets, and the spells it never resets
---------------------------------------------------------------------
function Cad.BuildModulePage(s, def)
  local UI = Cad.UI
  local st = Cad.cfgStack(s, -10)
  s.stack = st

  local b = st:Box(def.title or def.label)
  b:Ctrl(UI.Check(b, "Enable this module",
    function() return Cad:ModOpt(def.id, def.default) end,
    function(v) Cad:SetResetSource(def.id, v) end), 14, 28)
  b:Note("Only one source is active: ticking this one unticks the others. It needs \"Enable cooldown reset\" (Cooldown reset > Reset rules).", 14)
  b:Done()

  if def.description then
    local d = st:Box("What it does")
    d:Note(def.description, 14)
    d:Done()
  end

  -- the spells this module brings: ticked = they are in Cooldown reset > Reset rules (the list of spells that are not reset)
  if def.noReset and #def.noReset > 0 then
    local sb = st:Box("Spells it does not reset")
    sb:Note("Ticked = the spell is in the list of Cooldown reset > Reset rules. It joins the list when you enable the module and leaves it when you disable it.", 14)
    local names = Cad.ModuleNoResetNames(def)
    local tag = "mod:" .. def.id
    for i, id in ipairs(def.noReset) do
      local chk = UI.Check(sb, names[i],
        function() local ex = Cad.db.resetExcl.base; return ex and ex[id] and true or false end,
        function(v)
          local ex = Cad.db.resetExcl
          ex.base = ex.base or {}
          ex[tag] = ex[tag] or {}
          if v then ex.base[id] = true; ex[tag][id] = true       -- brought by the module again
          else ex.base[id] = nil; ex[tag][id] = nil end
          UI.RefreshAll()
        end)
      -- the spell icon between the box and the name
      local icon = sb:CreateTexture(nil, "ARTWORK")
      icon:SetWidth(18)
      icon:SetHeight(18)
      icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      icon:SetTexture(select(3, GetSpellInfo(id)))
      icon:SetPoint("LEFT", chk, "RIGHT", 6, 0)
      chk.label:ClearAllPoints()
      chk.label:SetPoint("LEFT", icon, "RIGHT", 6, 0)
      sb:Ctrl(chk, 14, 26)
    end
    sb:Done()
  end
  if def.build then def.build(s, -(st.height or 200)) end   -- the module's own options go under the blocks
end
