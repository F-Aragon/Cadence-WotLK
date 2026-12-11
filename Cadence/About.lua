-- About window: author, links (to copy), inspirations and license. Opened by the About button of the bottom bar of /cad.
local Cad = CadenceAPI
local UI, C = Cad.UI, Cad.UI.C
local L, F = Cad.L, Cad.F
local max = math.max

local DISCORD = "https://discord.gg/9TyTnZZ8vZ"
local GITHUB = "https://github.com/F-Aragon/Cadence-WotLK"
local TEX = "Interface\\AddOns\\Cadence\\Media\\Textures\\"
local W, PAD = 470, 12

local dialog

-- read-only edit box: whatever is typed, the link comes back (only copying matters)
local function LinkRow(parent, icon, name, url, y)
  -- the icon is a texture of its own small frame, raised above the box
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetWidth(20)
  holder:SetHeight(20)
  holder:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)
  holder:SetFrameLevel(parent:GetFrameLevel() + 3)
  local ic = holder:CreateTexture(nil, "ARTWORK")
  ic:SetAllPoints(holder)
  ic:SetTexture(TEX .. icon)
  local nm = UI.Text(parent, name, "GameFontHighlight")
  nm:SetPoint("LEFT", holder, "RIGHT", 8, 0)
  nm:SetWidth(60)
  local eb = UI.Edit(parent, 100, 0)
  eb:SetPoint("LEFT", nm, "RIGHT", 4, 0)
  eb:SetPoint("RIGHT", parent, "RIGHT", -12, 0)
  eb:SetText(url)
  eb:SetCursorPosition(0)
  eb:SetScript("OnTextChanged", function(self, user)
    if user and self:GetText() ~= url then self:SetText(url); self:HighlightText() end
  end)
  eb:SetScript("OnEditFocusGained", function(self)
    self:SetBackdropBorderColor(unpack(C.gold))
    self:HighlightText()
  end)
  return eb
end

local function Build()
  local d = UI.Window("CadenceAbout", W, 400, "FULLSCREEN_DIALOG")
  d:Hide()
  d.title:SetText(L("About Cadence Cooldown Tracker"))
  tinsert(UISpecialFrames, "CadenceAbout")

  d.head = UI.Text(d, "", "GameFontNormal")
  d.head:SetPoint("TOPLEFT", d, "TOPLEFT", PAD + 2, -40)

  local function Box(top, h, title)
    local b = CreateFrame("Frame", nil, d)
    UI.Flat(b, C.panel, C.border)
    b:SetPoint("TOPLEFT", d, "TOPLEFT", PAD, top)
    b:SetPoint("TOPRIGHT", d, "TOPRIGHT", -PAD, top)
    b:SetHeight(h)
    local t = UI.Text(b, title, "GameFontNormal")
    t:SetPoint("TOPLEFT", b, "TOPLEFT", 12, -8)
    return b
  end
  local function Para(b, text, y)
    local t = UI.Text(b, text, "GameFontHighlight", C.text)
    t:SetPoint("TOPLEFT", b, "TOPLEFT", 12, y)
    t:SetWidth(W - 2 * PAD - 24)
    t:SetJustifyV("TOP")
    return t
  end

  -- links
  local b1 = Box(-64, 106, "Links")
  LinkRow(b1, "CadenceDiscord.tga", "Discord", DISCORD, -32)
  LinkRow(b1, "CadenceGithub.tga", "GitHub", GITHUB, -58)
  local hint = UI.Text(b1, "Click a link and press Ctrl+C to copy it.", "GameFontHighlightSmall", C.dim)
  hint:SetPoint("TOPLEFT", b1, "TOPLEFT", 12, -84)

  -- inspiration and license: the height follows the text
  local b2 = Box(-178, 60, "Inspiration")
  local p2 = Para(b2, "Cadence was inspired by the addons Method Raid Tools and BLT Raid Cooldowns, and by the Merfin Raid Cooldowns WeakAura. Thanks to their authors.", -28)
  local b3 = Box(-246, 60, "License")
  local p3 = Para(b3, "Free software under the GNU GPL v3. Visit the project on GitHub to learn more.", -28)

  local close = UI.Button(d, "Close", 90, 24, function() d:Hide() end)
  close:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -PAD, 12)

  function d:Layout()
    self.head:SetText(F("Beta v{1}  -  {2}", GetAddOnMetadata("Cadence", "Version") or "?", L("Made by Chupanki")))
    local h2 = 28 + max(p2:GetStringHeight() or 14, 14) + 12
    local h3 = 28 + max(p3:GetStringHeight() or 14, 14) + 12
    b2:SetHeight(h2)
    b3:ClearAllPoints()
    b3:SetPoint("TOPLEFT", b2, "BOTTOMLEFT", 0, -8)
    b3:SetPoint("TOPRIGHT", b2, "BOTTOMRIGHT", 0, -8)
    b3:SetHeight(h3)
    self:SetHeight(64 + 106 + 8 + h2 + 8 + h3 + 12 + 24 + 14)
  end
  dialog = d
end

function Cad.OpenAbout()
  if not dialog then Build() end
  if dialog:IsShown() then dialog:Hide() return end
  dialog:Layout()
  dialog:Show()
end

-- Links of the icons in the bottom bar: a small window with the link selected, ready to copy
Cad.LINKS = {
  discord = { name = "Discord", icon = "CadenceDiscord.tga", url = DISCORD },
  github = { name = "GitHub", icon = "CadenceGithub.tga", url = GITHUB },
}
local linkDialog
function Cad.OpenLink(which)
  local def = Cad.LINKS[which]
  if not def then return end
  if not linkDialog then
    local d = UI.Window("CadenceLink", 420, 110, "FULLSCREEN_DIALOG")
    d:Hide()
    d.hint = UI.Text(d, "Press Ctrl+C to copy the link.", "GameFontHighlightSmall", C.text)
    d.hint:SetPoint("TOPLEFT", d, "TOPLEFT", 14, -40)
    d.edit = UI.Edit(d, 100, 0)
    d.edit:SetPoint("TOPLEFT", d, "TOPLEFT", 14, -62)
    d.edit:SetPoint("TOPRIGHT", d, "TOPRIGHT", -14, -62)
    d.edit:SetScript("OnTextChanged", function(self, user)
      if user and d.url and self:GetText() ~= d.url then self:SetText(d.url); self:HighlightText() end
    end)
    d.edit:SetScript("OnEditFocusGained", function(self)
      self:SetBackdropBorderColor(unpack(C.gold))
      self:HighlightText()
    end)
    tinsert(UISpecialFrames, "CadenceLink")
    linkDialog = d
  end
  local d = linkDialog
  d.url = def.url
  d.title:SetText(def.name)
  d.edit:SetText(def.url)
  d.edit:SetCursorPosition(0)
  d:Show()
  d.edit:SetFocus()
  d.edit:HighlightText()
end
