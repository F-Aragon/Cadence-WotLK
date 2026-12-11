-- Custom.lua
-- Cooldowns added by the user inside the game (stored in the active profile: db.customs).
--   /cad add <spell link or ID> [cooldown] [class] [buff] [effect=ID]
-- Every custom cooldown belongs to a class. Optional: an "effect" (aura ID) whose time drives the effect bar.
local _, Cad = ...

local floor, format = math.floor, string.format

-- "[Spell] 120 mage 15"  ->  spellID, "120 mage 15"   (a link or a plain ID)
function Cad.ParseSpell(text)
  text = strtrim(text or "")
  local id, tail = text:match("^|c%x+|Hspell:(%d+)[^|]*|h%[.-%]|h|r%s*(.*)$")
  if not id then id, tail = text:match("^(%d+)%s*(.*)$") end
  return tonumber(id), tail or ""
end

local function ClassFromToken(tok)
  local low = strlower(tok)
  for _, class in ipairs(Cad.classOrder) do
    local localized = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]
    if strlower(class) == low or (localized and strlower(localized) == low) then return class end
  end
end

-- Talent conditions of a spell: spell IDs (or links) separated by commas. Returns a list of IDs, or nil + reason.
local MAX_TALENTS = 6
function Cad.ParseTalents(text)
  text = text or ""
  local ids, seen = {}, {}
  local function Add(n)
    n = tonumber(n)
    if n and not seen[n] then seen[n] = true; ids[#ids + 1] = n end
  end
  -- links first ([Name] can hold spaces and commas), then the plain numbers
  text = text:gsub("|c%x+|H%a+:(%d+)[^|]*|h%[.-%]|h|r", function(n) Add(n); return " " end)
  for n in text:gmatch("%d+") do Add(n) end
  if #ids > MAX_TALENTS then return nil, Cad.F("at most {1} talents", MAX_TALENTS) end
  for _, id in ipairs(ids) do
    if id < 1 or id ~= floor(id) or not GetSpellInfo(id) then return nil, Cad.F("the game doesn't know the spell ID {1}", id) end
  end
  return ids
end

-- "[Link], [Link]" of a list of talent IDs (plain names if the game gives no link)
function Cad.TalentLinks(list)
  local out = {}
  for _, id in ipairs(list or {}) do
    local link = GetSpellLink and GetSpellLink(id)
    out[#out + 1] = link or GetSpellInfo(id) or tostring(id)
  end
  return table.concat(out, ", ")
end

function Cad.TalentIDs(list)
  local out = {}
  for _, id in ipairs(list or {}) do out[#out + 1] = tostring(id) end
  return table.concat(out, ", ")
end

local function SameTalents(a, b)
  if #a ~= #b then return false end
  local set = {}
  for _, id in ipairs(a) do set[id] = true end
  for _, id in ipairs(b) do if not set[id] then return false end end
  return true
end

function Cad:AddCustom(id, class, dur, buff, effect, talents)
  if type(id) ~= "number" or id < 1 or id ~= floor(id) then return false, "invalid spell ID" end
  if Cad.isBase[id] then return false, "that spell is already a built-in cooldown" end
  local name = GetSpellInfo(id)
  if not name then return false, Cad.F("the game doesn't know the spell ID {1}", id) end
  if type(dur) ~= "number" or dur <= 0 or dur > 86400 then return false, "the cooldown must be a number of seconds (1 to 86400)" end
  if buff ~= nil and (type(buff) ~= "number" or buff <= 0 or buff > 3600) then
    return false, "the buff duration must be a number of seconds (1 to 3600)"
  end

  local valid
  for _, c in ipairs(Cad.classOrder) do if c == class then valid = true end end
  if not valid then return false, "choose a class for the spell" end

  -- effect: the aura this spell applies; its time drives the effect bar
  if effect == id then effect = nil end
  if effect ~= nil then
    if type(effect) ~= "number" or effect < 1 or effect ~= floor(effect) then return false, "invalid effect ID" end
    if not GetSpellInfo(effect) then return false, Cad.F("the game doesn't know the effect ID {1}", effect) end
    if Cad.isBase[effect] or Cad.SPELL_ALIAS[effect] then return false, "that effect is a built-in spell" end
    if Cad.spells[effect] and effect ~= id then return false, "that effect is already a tracked cooldown" end
    for other, c in pairs(Cad.db.customs) do
      if other ~= id and c.effect == effect then return false, "that effect is already linked to another cooldown" end
    end
    if not buff then return false, "set the buff duration: it is how long the effect lasts" end
  end

  local existed = Cad.db.customs[id] ~= nil
  if talents == nil and existed then talents = Cad.db.customs[id].talents end   -- not given: keep the ones it had
  if talents and #talents == 0 then talents = nil end   -- (a custom spell has no talent condition by default)
  Cad.db.customs[id] = { name = name, class = class, dur = dur, buff = buff, effect = effect, talents = talents }
  self:RebuildCustoms(Cad.db.customs)
  self:SyncRoster()
  if self.RefreshConfig then self:RefreshConfig() end
  return true, existed and "updated" or "added"
end

function Cad:RemoveCustom(id)
  if not Cad.db.customs[id] then return false, "that spell is not one of your custom cooldowns" end
  Cad.db.customs[id] = nil
  for zi = 1, #Cad.db.zones do Cad.db.zones[zi].tracked[id] = nil end
  Cad.db.roles[id] = nil

  -- forget running cooldowns / buffs of that spell
  local suffix = ":" .. id
  for key in pairs(self.cdExp) do
    if key:sub(-#suffix) == suffix then self:ClearCD(key) end
  end
  for key in pairs(self.buff) do
    if key:sub(-#suffix) == suffix then self.buff[key] = nil; self:Notify(key) end
  end

  self:RebuildCustoms(Cad.db.customs)
  self:SyncRoster()
  if self.RefreshConfig then self:RefreshConfig() end
  return true
end

function Cad:SlashAdd(rest)
  local id, tail = Cad.ParseSpell(rest)
  if not id then
    Cad.Print("usage: /cad add <spell link or ID> <cooldown seconds> <class> [buff seconds] [effect=ID]")
    Cad.Print("example: /cad add 12345 120 mage 15 effect=67890   (shift+click a spell to insert its link)")
    return
  end

  local class, dur, buff, effect
  for tok in tail:gmatch("%S+") do
    local n = tonumber(tok)
    local e = tok:match("^[Ee]ffect=(%d+)$")
    if e then
      effect = tonumber(e)
    elseif n then
      if not dur then dur = n elseif not buff then buff = n end
    else
      local c = ClassFromToken(tok)
      if not c then Cad.Print("unknown class: " .. tok); return end
      class = c
    end
  end

  -- no class given: use yours if the spell is in your spellbook
  if not class and IsSpellKnown and IsSpellKnown(id) then
    local _, pc = UnitClass("player")
    class = pc
  end

  if not dur or not class then
    -- not enough data: open the form with what we have
    self:OpenCustomForm(id, class, dur, buff, effect)
    Cad.Print("fill in the cooldown and the class, then press \"Add / Update\" in the Custom cooldowns page of /cad.")
    return
  end

  local ok, res = self:AddCustom(id, class, dur, buff, effect)
  if ok then
    local link = (GetSpellLink and GetSpellLink(id)) or tostring(id)
    Cad.Print(format("%s %s. Tick it in /cad > Cooldown tracking to show it.", link, res))
  else
    Cad.Print(res)
  end
end

-- Edit a built-in spell (dur / buff nil = keep the default). Returns true, or false + reason.
function Cad:SetSpellEdit(id, dur, buff, talents)
  local sp = Cad.isBase[id] and Cad.spells[id]
  if not sp then return false, "that is not a built-in cooldown" end
  if dur ~= nil and (type(dur) ~= "number" or dur < 1 or dur > 86400) then
    return false, "the cooldown must be a number of seconds (1 to 86400)"
  end
  if buff ~= nil and (type(buff) ~= "number" or buff < 1 or buff > 3600) then
    return false, "the buff duration must be a number of seconds (1 to 3600)"
  end
  if dur == sp.baseDur then dur = nil end
  if buff == Cad.BASE_BUFF_DUR[id] then buff = nil end
  if talents and SameTalents(talents, sp.baseTalents or {}) then talents = nil end   -- same as the default: no edit
  if dur == nil and buff == nil and talents == nil then
    Cad.db.overrides[id] = nil
  else
    Cad.db.overrides[id] = { dur = dur, buff = buff, talents = talents }
  end
  self:ApplyOverrides()
  self:SyncRoster()
  if self.RefreshConfig then self:RefreshConfig() end
  return true
end

function Cad:ClearSpellEdit(id)
  Cad.db.overrides[id] = nil
  self:ApplyOverrides()
  self:SyncRoster()
  if self.RefreshConfig then self:RefreshConfig() end
end
