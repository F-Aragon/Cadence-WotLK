-- Part of Cadence (communication): the button "Export WeakAura" (page Communication > WeakAura alert).
-- Shows the import text of the WeakAura that displays Cadence alerts for players who do not have Cadence.
-- The text itself lives in WeakAura_String.lua (data only); this file only has the window.
local Cad = CadenceAPI
if not Cad or not Cad.Comms then return end
local C = Cad.Comms
local UI = Cad.UI
local L, F = Cad.L, Cad.F

local dialog

local function Build()
  local d = UI.Window("CadenceWAExport", 440, 190, "FULLSCREEN_DIALOG")
  d:Hide()
  d.title:SetText(L("Export WeakAura"))
  d.info = UI.Text(d, "", "GameFontHighlightSmall", UI.C.text)
  d.info:SetWidth(410)
  d.info:SetPoint("TOPLEFT", d, "TOPLEFT", 14, -40)
  d.info:SetJustifyH("LEFT")

  local box = CreateFrame("Frame", nil, d)
  box:SetHeight(26)
  box:SetPoint("TOPLEFT", d, "TOPLEFT", 14, -100)
  box:SetPoint("TOPRIGHT", d, "TOPRIGHT", -14, -100)
  UI.Flat(box, UI.C.field, UI.C.border)
  local eb = CreateFrame("EditBox", nil, box)
  eb:SetPoint("TOPLEFT", box, "TOPLEFT", 6, -4)
  eb:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -6, 4)
  eb:SetFontObject(UI.FontObject("GameFontHighlightSmall"))
  eb:SetAutoFocus(false)
  eb:SetMaxLetters(0)
  eb:SetScript("OnEscapePressed", function() d:Hide() end)
  -- read only: whatever is typed, the text comes back (only copying matters)
  eb:SetScript("OnTextChanged", function(self, user)
    if user and d.text and self:GetText() ~= d.text then
      self:SetText(d.text)
      self:HighlightText()
    end
  end)
  eb:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  d.box = eb

  -- one click selects the whole text (no need to know Ctrl+A)
  local all = UI.Button(d, "Select all", 100, 24, function()
    eb:SetFocus()
    eb:HighlightText()
  end)
  all:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", 14, 14)

  local close = UI.Button(d, "Close", 90, 24, function() d:Hide() end)
  close:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -14, 14)
  tinsert(UISpecialFrames, "CadenceWAExport")
  dialog = d
end

function C.OpenWeakAuraExport()
  local W = Cad.WeakAuraExport
  if not W or not W.text or W.text == "" then
    Cad.Print("the WeakAura text is not available.")
    return
  end
  if not dialog then Build() end
  local d = dialog
  d.text = W.text
  d.info:SetText(F("WeakAura \"{1}\": it shows Cadence alerts to players who do not have Cadence.\nPress Select all, then Ctrl+C to copy. In WeakAuras press Import and paste it.", W.name or ""))
  d.box:SetText(W.text)
  d.box:SetCursorPosition(0)
  d:Show()
  d.box:SetFocus()
  d.box:HighlightText()
end
