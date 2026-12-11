-- Bar textures that come with Cadence (Media/Textures folder, 256x32, 32 bit TGA, grey; the bar color multiplies them).
-- "Cadence Soft Light": gradient, lighter at the top and darker at the bottom. "Cadence Solid": one even grey over the whole bar.
-- Both are registered in LibSharedMedia. Bars > Appearance > Texture intensity changes how strongly any texture shows (100 = as the file is).
local LSM = LibStub and LibStub:GetLibrary("LibSharedMedia-3.0", true)
if not LSM then return end
LSM:Register("statusbar", "Cadence Soft Light", "Interface\\AddOns\\Cadence\\Media\\Textures\\CadenceSoftLight.tga")
LSM:Register("statusbar", "Cadence Solid", "Interface\\AddOns\\Cadence\\Media\\Textures\\CadenceSolid.tga")

-- Font that comes with Cadence (Media/Fonts, static TTF): "Cadence Condensed SemiBold", made from Inter (SIL Open Font License 1.1,
-- see LICENSE-CadenceCondensed.txt in the same folder).
LSM:Register("font", "Cadence Condensed SemiBold", "Interface\\AddOns\\Cadence\\Media\\Fonts\\Cadence-Condensed-SemiBold.ttf")
