-- Locales.lua
-- Language of the configuration window (the rest of the addon stays in English).
--   L("English text")        returns the text in the chosen language, or the English text itself when there is no translation.
--   F("English {1} text", a) the same, then replaces {1}, {2}... with the arguments (the order can change per language).
--   Cad:AddLocale("es", { ["English text"] = "Texto en español" })   (Locales_es.lua, and every module brings its own)
-- The chosen language is independent from the language of the game: names that come from the game by ID (spells, classes)
-- keep the language of the client, and zone names are the ones the user writes; only the texts of the addon are translated.
-- Cad.root.lang = nil / "auto" (the language of the game client, default; not offered in the selector) | "en" | "es" | "xx" (test language, only offered while debug is on).
local _, Cad = ...

Cad.locales = {}
Cad.LANGUAGES = {
  { "en", "English" },
  { "es", "Español" },
}

local active, activeLang, resolved

local function Resolve()
  local root = Cad.root
  if not root then return false end      -- the saved variables are not read yet: use English for now
  local pick = root.lang or "auto"
  if pick == "auto" then
    local loc = GetLocale and GetLocale() or "enUS"
    pick = (loc == "esES" or loc == "esMX") and "es" or "en"
  end
  activeLang = pick
  active = Cad.locales[pick]
  resolved = true
  return true
end

function Cad:AddLocale(lang, t)
  local dst = self.locales[lang]
  if not dst then dst = {}; self.locales[lang] = dst end
  for k, v in pairs(t) do dst[k] = v end
end

-- language in use ("en", "es", "xx")
function Cad.Lang()
  if not resolved then Resolve() end
  return activeLang or "en"
end

local function L(text)
  if type(text) ~= "string" or text == "" then return text end
  if not resolved and not Resolve() then return text end
  if activeLang == "xx" then
    -- test language: every translated text gets longer (+40 %) and goes between [ ]; what shows without them is not translated yet
    return "[" .. text .. string.rep("~", math.ceil(#text * 0.4)) .. "]"
  end
  local tr = active and active[text]
  return tr or text
end
Cad.L = L

-- template with {1} {2}...: the translation decides the order
function Cad.F(text, ...)
  local s = L(text)
  local n = select("#", ...)
  if n == 0 then return s end
  local args = { ... }
  return (s:gsub("{(%d)}", function(i)
    local v = args[tonumber(i)]
    if v == nil then return "" end
    return tostring(v)
  end))
end
