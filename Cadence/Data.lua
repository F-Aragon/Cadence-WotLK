-- Data.lua
-- Tracked cooldowns (spellData).
-- Fields:
--   id, name, class, dur   spell, fallback name (used if the client doesn't know the spell), class token, base cooldown (seconds)
--   label             name shown in the lists instead of the spell's name (a bar that stands for several spells)
--   buffPlus          talent that makes the effect (effect bar) last longer: { talent = talentSpellID, sec = seconds per rank | {r1, r2} }
--   minus            cooldown reductions by talent: { talent = talentSpellID, sec = n } or { talent = talentSpellID, pct = n } (any rank's
--                    spell ID; the name is read with GetSpellInfo, so it works in any client language). n = reduction per rank (seconds,
--                    or % of the base cooldown), or a table {r1, r2, r3} with what each rank adds.
--   byName           spell only exists for players who have a talent with the same name as the spell (looked up with GetSpellInfo(id), so it
--                    works in any client language); optional talentOnly = true (a base spell tracked only for its talent: hidden while the talents are unknown), optional talentID = spell ID of the talent when its name is different from the spell's
--   faction          spell only exists for that faction (Bloodlust / Heroism)
--   default          tracked by default the first time (the user changes it in /cad)
-- List order = display order (class order, then spell order).
local _, Cad = ...

Cad.MAX_ZONES = 30   -- most zones a profile can have (the user adds and deletes them)

local list = {
  -- WARRIOR
  { id = 55694, name = "Enraged Regeneration", class = "WARRIOR", dur = 180 },  -- Enraged Regeneration
  { id = 12975, name = "Last Stand", class = "WARRIOR", dur = 180, byName = true, default = true },  -- Last Stand
  { id = 2565, name = "Shield Block", class = "WARRIOR", dur = 60, minus = { { talent = 29598, sec = 10 } }, default = true },  -- Shield Block
  { id = 871, name = "Shield Wall", class = "WARRIOR", dur = 300, minus = { { talent = 12312, sec = 30 } }, default = true },  -- Shield Wall
  { id = 23920, name = "Spell Reflection", class = "WARRIOR", dur = 10 },  -- Spell Reflection
  { id = 3411, name = "Intervene", class = "WARRIOR", dur = 30 },  -- Intervene
  { id = 1161, name = "Challenging Shout", class = "WARRIOR", dur = 180 },  -- Challenging Shout
  { id = 1719, name = "Recklessness", class = "WARRIOR", dur = 300, minus = { { talent = 12312, sec = 30 } } },  -- Recklessness
  { id = 46968, name = "Shockwave", class = "WARRIOR", dur = 20, byName = true },  -- Shockwave
  { id = 64382, name = "Shattering Throw", class = "WARRIOR", dur = 300, default = true },  -- Shattering Throw
  { id = 6552, name = "Pummel", class = "WARRIOR", dur = 10 },  -- Pummel
  { id = 676, name = "Disarm", class = "WARRIOR", dur = 40, minus = { { talent = 12313, sec = 10 } } },  -- Disarm (Improved Disarm)
  { id = 72, name = "Shield Bash", class = "WARRIOR", dur = 12 },  -- Shield Bash
  { id = 20230, name = "Retaliation", class = "WARRIOR", dur = 300, minus = { { talent = 12312, sec = 30 } } },  -- Retaliation (Improved Disciplines)
  -- PALADIN
  { id = 31821, name = "Aura Mastery", class = "PALADIN", dur = 120, byName = true, default = true },  -- Aura Mastery
  { id = 498, name = "Divine Protection", class = "PALADIN", dur = 180, minus = { { talent = 31848, sec = 30 } }, default = true },  -- Divine Protection
  { id = 64205, name = "Divine Sacrifice", class = "PALADIN", dur = 120, byName = true, default = true },  -- Divine Sacrifice
  { id = 642, name = "Divine Shield", class = "PALADIN", dur = 300, minus = { { talent = 31848, sec = 30 } } },  -- Divine Shield
  { id = 48788, name = "Lay on Hands", class = "PALADIN", dur = 900, byName = true, talentOnly = true, talentID = 20234, minus = { { talent = 20234, sec = 120 } }, default = true },  -- Lay on Hands
  { id = 1044, name = "Hand of Freedom", class = "PALADIN", dur = 25 },  -- Hand of Freedom
  { id = 10278, name = "Hand of Protection", class = "PALADIN", dur = 300, minus = { { talent = 20174, sec = 60 } } },  -- Hand of Protection
  { id = 6940, name = "Hand of Sacrifice", class = "PALADIN", dur = 120, default = true },  -- Hand of Sacrifice
  { id = 1038, name = "Hand of Salvation", class = "PALADIN", dur = 120, default = true },  -- Hand of Salvation
  { id = 10308, name = "Hammer of Justice", class = "PALADIN", dur = 60, minus = { { talent = 20487, sec = 10 }, { talent = 53695, sec = 5 } } },  -- Hammer of Justice
  { id = 48817, name = "Holy Wrath", class = "PALADIN", dur = 30 },  -- Holy Wrath
  { id = 54428, name = "Divine Plea", class = "PALADIN", dur = 60 },  -- Divine Plea
  { id = 66233, name = "Ardent Defender", class = "PALADIN", dur = 120, byName = true, default = true },  -- Ardent Defender
  { id = 31884, name = "Avenging Wrath", class = "PALADIN", dur = 180, minus = { { talent = 53375, sec = 30 } } },  -- Avenging Wrath
  { id = 19752, name = "Divine Intervention", class = "PALADIN", dur = 600 },  -- Divine Intervention
  { id = 31789, name = "Righteous Defense", class = "PALADIN", dur = 8 },  -- Righteous Defense
  { id = 62124, name = "Hand of Reckoning", class = "PALADIN", dur = 8 },  -- Hand of Reckoning
  -- HUNTER
  { id = 19263, name = "Deterrence", class = "HUNTER", dur = 90 },  -- Deterrence
  { id = 34477, name = "Misdirection", class = "HUNTER", dur = 30, default = true },  -- Misdirection
  { id = 53271, name = "Master's Call", class = "HUNTER", dur = 60, buffPlus = { talent = 34453, sec = 3 } },  -- Master's Call
  { id = 23989, name = "Readiness", class = "HUNTER", dur = 180, byName = true },  -- Readiness
  { id = 3045, name = "Rapid Fire", class = "HUNTER", dur = 300, minus = { { talent = 34948, sec = 60 } } },  -- Rapid Fire
  { id = 13809, name = "Frost Trap", label = "Frost Traps", class = "HUNTER", dur = 30, minus = { { talent = 34491, sec = 2 } } },  -- Frost Trap
  { id = 49067, name = "Explosive Trap", label = "Fire Traps", class = "HUNTER", dur = 30, minus = { { talent = 34491, sec = 2 } } },  -- Explosive Trap
  { id = 20736, name = "Distracting Shot", class = "HUNTER", dur = 8 },  -- Distracting Shot
  { id = 34600, name = "Snake Trap", class = "HUNTER", dur = 30, minus = { { talent = 34491, sec = 2 } } },  -- Snake Trap
  { id = 781, name = "Disengage", class = "HUNTER", dur = 25, minus = { { talent = 19286, sec = 2 } } },  -- Disengage
  { id = 49012, name = "Wyvern Sting", class = "HUNTER", dur = 60, byName = true },  -- Wyvern Sting
  { id = 19801, name = "Tranquilizing Shot", class = "HUNTER", dur = 8 },  -- Tranquilizing Shot
  { id = 19574, name = "Bestial Wrath", class = "HUNTER", dur = 120, byName = true, minus = { { talent = 53262, pct = 10 } } },  -- Bestial Wrath
  { id = 19577, name = "Intimidation", class = "HUNTER", dur = 60, byName = true, minus = { { talent = 53262, pct = 10 } } },  -- Intimidation
  -- ROGUE
  { id = 31224, name = "Cloak of Shadows", class = "ROGUE", dur = 90, minus = { { talent = 14066, sec = 15 } } },  -- Cloak of Shadows
  { id = 26669, name = "Evasion", class = "ROGUE", dur = 180, minus = { { talent = 13742, sec = 30 } } },  -- Evasion
  { id = 57934, name = "Tricks of the Trade", class = "ROGUE", dur = 30, minus = { { talent = 58414, sec = 5 } }, default = true },  -- Tricks of the Trade
  { id = 26889, name = "Vanish", class = "ROGUE", dur = 180, minus = { { talent = 14066, sec = 30 } } },  -- Vanish
  { id = 14185, name = "Preparation", class = "ROGUE", dur = 480, byName = true, minus = { { talent = 58414, sec = 90 } } },  -- Preparation (Subtlety talent, found by name)
  { id = 36554, name = "Shadowstep", class = "ROGUE", dur = 30, byName = true, minus = { { talent = 58414, sec = 5 } } },  -- Shadowstep
  { id = 2094, name = "Blind", class = "ROGUE", dur = 180, minus = { { talent = 14066, sec = 30 } } },  -- Blind
  { id = 51722, name = "Dismantle", class = "ROGUE", dur = 60 },  -- Dismantle
  { id = 1766, name = "Kick", class = "ROGUE", dur = 10 },  -- Kick
  { id = 51713, name = "Shadow Dance", class = "ROGUE", dur = 60, byName = true },  -- Shadow Dance
  { id = 13877, name = "Blade Flurry", class = "ROGUE", dur = 120, byName = true },  -- Blade Flurry
  { id = 13750, name = "Adrenaline Rush", class = "ROGUE", dur = 180, byName = true },  -- Adrenaline Rush
  { id = 51690, name = "Killing Spree", class = "ROGUE", dur = 75, byName = true },  -- Killing Spree
  { id = 31230, name = "Cheat Death", class = "ROGUE", dur = 60, byName = true },  -- Cheat Death
  -- PRIEST
  { id = 64843, name = "Divine Hymn", class = "PRIEST", dur = 480, default = true },  -- Divine Hymn
  { id = 6346, name = "Fear Ward", class = "PRIEST", dur = 180 },  -- Fear Ward
  { id = 47788, name = "Guardian Spirit", class = "PRIEST", dur = 180, byName = true, default = true },  -- Guardian Spirit
  { id = 64901, name = "Hymn of Hope", class = "PRIEST", dur = 360, default = true },  -- Hymn of Hope
  { id = 33206, name = "Pain Suppression", class = "PRIEST", dur = 180, byName = true, minus = { { talent = 47507, sec = 18 } }, default = true },  -- Pain Suppression
  { id = 10060, name = "Power Infusion", class = "PRIEST", dur = 120, byName = true, minus = { { talent = 47507, sec = 12 } }, default = true },  -- Power Infusion
  { id = 14751, name = "Inner Focus", class = "PRIEST", dur = 180, byName = true, minus = { { talent = 47507, pct = 10 } } },  -- Inner Focus
  { id = 10890, name = "Psychic Scream", class = "PRIEST", dur = 30, minus = { { talent = 15392, sec = 2 } } },  -- Psychic Scream
  { id = 48087, name = "Lightwell", class = "PRIEST", dur = 180, byName = true },  -- Lightwell
  { id = 64044, name = "Psychic Horror", class = "PRIEST", dur = 120, byName = true },  -- Psychic Horror
  { id = 47585, name = "Dispersion", class = "PRIEST", dur = 120, byName = true },  -- Dispersion
  { id = 15487, name = "Silence", class = "PRIEST", dur = 45, byName = true },  -- Silence
  { id = 34433, name = "Shadowfiend", class = "PRIEST", dur = 300, minus = { { talent = 15311, sec = 60 } } },  -- Shadowfiend
  { id = 586, name = "Fade", class = "PRIEST", dur = 30, minus = { { talent = 15311, sec = 3 } } },  -- Fade (Veiled Shadows -3 s/rank)
  { id = 48113, name = "Prayer of Mending", class = "PRIEST", dur = 10 },  -- Prayer of Mending
  { id = 53007, name = "Penance", class = "PRIEST", dur = 12, byName = true, minus = { { talent = 47507, pct = 10 } } },  -- Penance
  -- DEATHKNIGHT
  { id = 48707, name = "Anti-Magic Shell", class = "DEATHKNIGHT", dur = 45, default = true },  -- Anti-Magic Shell
  { id = 51052, name = "Anti-Magic Zone", class = "DEATHKNIGHT", dur = 120, byName = true },  -- Anti-Magic Zone
  { id = 49016, name = "Hysteria", class = "DEATHKNIGHT", dur = 180, byName = true, default = true },  -- Hysteria
  { id = 48792, name = "Icebound Fortitude", class = "DEATHKNIGHT", dur = 120, default = true },  -- Icebound Fortitude
  { id = 49005, name = "Mark of Blood", class = "DEATHKNIGHT", dur = 180, byName = true },  -- Mark of Blood
  { id = 48982, name = "Rune Tap", class = "DEATHKNIGHT", dur = 60, byName = true, minus = { { talent = 48985, sec = 10 } } },  -- Rune Tap
  { id = 55233, name = "Vampiric Blood", class = "DEATHKNIGHT", dur = 60, byName = true, default = true },  -- Vampiric Blood
  { id = 42650, name = "Army of the Dead", class = "DEATHKNIGHT", dur = 600, minus = { { talent = 55620, sec = 120 } } },  -- Army of the Dead
  { id = 45529, name = "Blood Tap", class = "DEATHKNIGHT", dur = 60 },  -- Blood Tap
  { id = 49576, name = "Death Grip", class = "DEATHKNIGHT", dur = 35, minus = { { talent = 49588, sec = 10 } } },  -- Death Grip
  { id = 56222, name = "Dark Command", class = "DEATHKNIGHT", dur = 8 },  -- Dark Command
  { id = 51271, name = "Unbreakable Armor", class = "DEATHKNIGHT", dur = 60, byName = true },  -- Unbreakable Armor
  { id = 49028, name = "Dancing Rune Weapon", class = "DEATHKNIGHT", dur = 90, byName = true },  -- Dancing Rune Weapon
  { id = 49039, name = "Lichborne", class = "DEATHKNIGHT", dur = 120, byName = true },  -- Lichborne
  { id = 49206, name = "Summon Gargoyle", class = "DEATHKNIGHT", dur = 180, byName = true },  -- Summon Gargoyle
  { id = 48743, name = "Death Pact", class = "DEATHKNIGHT", dur = 120 },  -- Death Pact
  { id = 47528, name = "Mind Freeze", class = "DEATHKNIGHT", dur = 10 },  -- Mind Freeze
  { id = 47568, name = "Empower Rune Weapon", class = "DEATHKNIGHT", dur = 300 },  -- Empower Rune Weapon
  { id = 47476, name = "Strangulate", class = "DEATHKNIGHT", dur = 120 },  -- Strangulate
  -- SHAMAN
  { id = 2825, name = "Bloodlust (Horde)", class = "SHAMAN", dur = 300, faction = "Horde" },  -- Bloodlust (Horde)
  { id = 32182, name = "Heroism (Alliance)", class = "SHAMAN", dur = 300, faction = "Alliance" },  -- Heroism (Alliance)
  { id = 16190, name = "Mana Tide Totem", class = "SHAMAN", dur = 300, byName = true, default = true },  -- Mana Tide Totem
  { id = 21169, name = "Reincarnation", class = "SHAMAN", dur = 1800, minus = { { talent = 16184, sec = { 420, 480 } } } },  -- Reincarnation
  { id = 30823, name = "Shamanistic Rage", class = "SHAMAN", dur = 60, byName = true },  -- Shamanistic Rage
  { id = 16188, name = "Nature's Swiftness", class = "SHAMAN", dur = 120, byName = true },  -- Nature's Swiftness
  { id = 55198, name = "Tidal Force", class = "SHAMAN", dur = 180, byName = true },  -- Tidal Force
  { id = 51514, name = "Hex", class = "SHAMAN", dur = 45 },  -- Hex
  { id = 16166, name = "Elemental Mastery", class = "SHAMAN", dur = 150, byName = true },  -- Elemental Mastery
  { id = 51490, name = "Thunderstorm", class = "SHAMAN", dur = 45, byName = true },  -- Thunderstorm
  { id = 51533, name = "Feral Spirit", class = "SHAMAN", dur = 180, byName = true },  -- Feral Spirit (51533)
  { id = 2062, name = "Earth Elemental Totem", class = "SHAMAN", dur = 600 },  -- Earth Elemental Totem
  { id = 2894, name = "Fire Elemental Totem", class = "SHAMAN", dur = 600 },  -- Fire Elemental Totem
  { id = 8177, name = "Grounding Totem", class = "SHAMAN", dur = 15 },  -- Grounding Totem
  { id = 57994, name = "Wind Shear", class = "SHAMAN", dur = 6 },  -- Wind Shear
  -- MAGE
  { id = 45438, name = "Ice Block", class = "MAGE", dur = 300, minus = { { talent = 31670, pct = {7, 7, 6} } } },  -- Ice Block
  { id = 66, name = "Invisibility", class = "MAGE", dur = 180 },  -- Invisibility
  { id = 1953, name = "Blink", class = "MAGE", dur = 15 },  -- Blink
  { id = 12051, name = "Evocation", class = "MAGE", dur = 240, minus = { { talent = 44378, sec = 60 } } },  -- Evocation
  { id = 55342, name = "Mirror Image", class = "MAGE", dur = 180 },  -- Mirror Image
  { id = 12042, name = "Arcane Power", class = "MAGE", dur = 120, byName = true, minus = { { talent = 44378, pct = 15 } } },  -- Arcane Power
  { id = 12043, name = "Presence of Mind", class = "MAGE", dur = 120, byName = true, minus = { { talent = 44378, pct = 15 } } },  -- Presence of Mind
  { id = 12472, name = "Icy Veins", class = "MAGE", dur = 180, byName = true, minus = { { talent = 31670, pct = {7, 7, 6} } } },  -- Icy Veins
  { id = 11958, name = "Cold Snap", class = "MAGE", dur = 480, byName = true, minus = { { talent = 55091, sec = 48 } } },  -- Cold Snap
  { id = 43039, name = "Ice Barrier", class = "MAGE", dur = 30, byName = true, minus = { { talent = 55091, sec = 3 } } },  -- Ice Barrier
  { id = 44572, name = "Deep Freeze", class = "MAGE", dur = 30, byName = true },  -- Deep Freeze
  { id = 31687, name = "Summon Water Elemental", class = "MAGE", dur = 180, byName = true, minus = { { talent = 55091, sec = 18 } } },  -- Summon Water Elemental
  { id = 42917, name = "Frost Nova", class = "MAGE", dur = 25, minus = { { talent = 31670, pct = {7, 7, 6} } } },  -- Frost Nova
  { id = 2139, name = "Counterspell", class = "MAGE", dur = 24 },  -- Counterspell
  { id = 42950, name = "Dragon's Breath", class = "MAGE", dur = 20, byName = true },  -- Dragon's Breath (Fire talent)
  { id = 42945, name = "Blast Wave", class = "MAGE", dur = 30, byName = true },  -- Blast Wave (Fire talent)
  -- WARLOCK
  { id = 47883, name = "Soulstone Resurrection", class = "WARLOCK", dur = 900, default = true },  -- Soulstone Resurrection
  { id = 29858, name = "Soulshatter", class = "WARLOCK", dur = 180 },  -- Soulshatter
  { id = 47891, name = "Shadow Ward", class = "WARLOCK", dur = 30 },  -- Shadow Ward
  { id = 17928, name = "Howl of Terror", class = "WARLOCK", dur = 40 },  -- Howl of Terror
  { id = 48020, name = "Demonic Circle: Teleport", class = "WARLOCK", dur = 30 },  -- Demonic Circle: Teleport
  { id = 47241, name = "Metamorphosis", class = "WARLOCK", dur = 180, byName = true, minus = { { talent = 63117, pct = 10 } } },  -- Metamorphosis
  { id = 47193, name = "Demonic Empowerment", class = "WARLOCK", dur = 60, byName = true, minus = { { talent = 63117, pct = 10 } } },  -- Demonic Empowerment
  { id = 47860, name = "Death Coil", class = "WARLOCK", dur = 120 },  -- Death Coil
  { id = 47847, name = "Shadowfury", class = "WARLOCK", dur = 20, byName = true },  -- Shadowfury
  -- DRUID
  { id = 29166, name = "Innervate", class = "DRUID", dur = 180, default = true },  -- Innervate
  { id = 48477, name = "Rebirth", class = "DRUID", dur = 600, default = true },  -- Rebirth
  { id = 48447, name = "Tranquility", class = "DRUID", dur = 480, minus = { { talent = 17123, pct = 30 } } },  -- Tranquility
  { id = 22812, name = "Barkskin", class = "DRUID", dur = 60, default = true },  -- Barkskin
  { id = 61336, name = "Survival Instincts", class = "DRUID", dur = 180, byName = true, default = true },  -- Survival Instincts
  { id = 22842, name = "Frenzied Regeneration", class = "DRUID", dur = 180, default = true },  -- Frenzied Regeneration
  { id = 61384, name = "Typhoon", class = "DRUID", dur = 20, byName = true },  -- Typhoon
  { id = 33831, name = "Force of Nature", class = "DRUID", dur = 180, byName = true },  -- Force of Nature
  { id = 53201, name = "Starfall", class = "DRUID", dur = 60, byName = true },  -- Starfall
  { id = 53312, name = "Nature's Grasp", class = "DRUID", dur = 60 },  -- Nature's Grasp
  { id = 8983, name = "Bash", class = "DRUID", dur = 60, minus = { { talent = 16940, sec = 15 } } },  -- Bash
  { id = 50334, name = "Berserk", class = "DRUID", dur = 180, byName = true },  -- Berserk
  { id = 17116, name = "Nature's Swiftness", class = "DRUID", dur = 180, byName = true },  -- Nature's Swiftness
  { id = 18562, name = "Swiftmend", class = "DRUID", dur = 15, byName = true },  -- Swiftmend
  { id = 5209, name = "Challenging Roar", class = "DRUID", dur = 180 },  -- Challenging Roar
  { id = 6795, name = "Growl", class = "DRUID", dur = 8 },  -- Growl
}

Cad.spellList = list

-- Roles a class can play (D = DPS, T = Tank, H = Heal). Roles a class can't play are greyed out in the role filter.
Cad.CLASS_ROLES = { WARRIOR = "DT", PALADIN = "DTH", HUNTER = "D", ROGUE = "D", PRIEST = "DH",
                   DEATHKNIGHT = "DT", SHAMAN = "DH", MAGE = "D", WARLOCK = "D", DRUID = "DTH" }

-- Default role filter: roles for which the cooldown is SHOWN. Spells that are not listed use CLASS_ROLE_DEFAULT
-- (or every role of the class). Marked in game by the user (22/11) for the spells listed below.
Cad.CLASS_ROLE_DEFAULT = { DEATHKNIGHT = "T" }
Cad.ROLE_DEFAULTS = {
  -- WARRIOR
  [55694] = "T", [12975] = "T", [2565] = "T", [871] = "T", [23920] = "T", [3411] = "T",
  [1161] = "T", [1719] = "D", [46968] = "T", [6552] = "D", [72] = "T", [20230] = "T",
  -- PALADIN
  [31821] = "DTH", [498] = "T", [64205] = "DTH", [642] = "H", [48788] = "DTH", [1044] = "DTH",
  [10278] = "DTH", [6940] = "DTH", [1038] = "DTH", [10308] = "DTH", [48817] = "DTH", [54428] = "H",
  [66233] = "T", [31884] = "D", [31789] = "T", [62124] = "T",
  -- PRIEST
  [64843] = "DH", [6346] = "DH", [47788] = "H", [64901] = "DH", [33206] = "H", [10060] = "H",
  [14751] = "H", [10890] = "DH", [48087] = "H", [64044] = "D", [47585] = "D", [15487] = "D",
  [34433] = "H", [586] = "D", [48113] = "H", [53007] = "H",
  -- DEATH KNIGHT  (everything Tank by CLASS_ROLE_DEFAULT unless listed)
  [51052] = "DT", [49016] = "DT", [42650] = "DT", [49576] = "DT", [51271] = "D", [49028] = "D",
  [49039] = "D", [49206] = "D", [47528] = "DT", [47568] = "DT", [47476] = "DT",
  -- SHAMAN
  [2825] = "DH", [32182] = "DH", [16190] = "H", [21169] = "DH", [30823] = "D", [16188] = "H",
  [55198] = "H", [51514] = "DH", [16166] = "D", [51490] = "D", [51533] = "D", [2062] = "D",
  [2894] = "D", [57994] = "D",
  -- DRUID
  [29166] = "DTH", [48477] = "DTH", [48447] = "DTH", [22812] = "T", [61336] = "T", [22842] = "T",
  [61384] = "D", [33831] = "D", [53201] = "D", [53312] = "DTH", [8983] = "DT", [50334] = "D",
  [17116] = "H", [18562] = "H", [5209] = "T", [6795] = "T",
}
Cad.spells = {}        -- [spellID] = entry
Cad.classSpells = {}   -- [CLASS] = { entries in display order }
-- Faction of each race (key = the second value of UnitRace: the same in every client language)
Cad.RACE_FACTION = {
  Orc = "Horde", Troll = "Horde", Tauren = "Horde", BloodElf = "Horde", Scourge = "Horde",
  Human = "Alliance", Dwarf = "Alliance", NightElf = "Alliance", Gnome = "Alliance", Draenei = "Alliance",
}
Cad.classOrder = { "PALADIN", "PRIEST", "DRUID", "SHAMAN", "DEATHKNIGHT", "WARRIOR", "WARLOCK", "HUNTER", "ROGUE", "MAGE" }
Cad.baseCount = #list   -- number of base (built-in) cooldowns; user cooldowns come after them

Cad.isBase = {}        -- [spellID] = true for built-in cooldowns

for i, s in ipairs(list) do
  s.index = i
  s.baseDur = s.dur       -- the user can edit the cooldown of a built-in spell (profile.overrides)
  s.baseTalents = s.byName and { s.talentID or s.id } or {}   -- talents that condition the spell (the user can change them)
  s.talents = s.baseTalents
  Cad.isBase[s.id] = true
  Cad.spells[s.id] = s
  Cad.classSpells[s.class] = Cad.classSpells[s.class] or {}
  table.insert(Cad.classSpells[s.class], s)
end

-- Channeled cooldowns: the effect bar follows the channel itself (and stops if it is interrupted).
Cad.CHANNELED = { [64843] = true, [64901] = true, [42650] = true, [48447] = true }  -- Divine Hymn, Hymn of Hope, Army of the Dead, Tranquility

-- (Re)builds the user-made cooldowns of the active profile: profile.customs[spellID] =
-- { name, class, dur, buff, effect }. Every custom cooldown belongs to a class and is marked
-- `custom = true` ("extra" spell). `effect` = ID of the aura the spell applies: while that aura is
-- active the effect bar of the spell is shown (Cad.EFFECT_OF[effectID] = spellID).
function Cad:RebuildCustoms(customs)
  -- remove the previous ones
  for i = #list, Cad.baseCount + 1, -1 do
    local s = list[i]
    Cad.spells[s.id] = nil
    Cad.BUFF_DUR[s.id] = nil
    list[i] = nil
  end
  for _, arr in pairs(Cad.classSpells) do
    for i = #arr, 1, -1 do
      if arr[i].custom then table.remove(arr, i) end
    end
  end
  Cad.EFFECT_OF = {}

  -- add the current ones (sorted by id so the order is stable)
  local ids = {}
  for id in pairs(customs or {}) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local c = customs[id]
    local class = c.class
    if not Cad.spells[id] and class and Cad.classSpells[class] then   -- never override a base cooldown
      local s = { id = id, name = c.name, class = class, dur = c.dur, custom = true, talents = c.talents or {}, userTalents = c.talents and true or nil }
      list[#list + 1] = s
      Cad.spells[id] = s
      table.insert(Cad.classSpells[class], s)
      if c.buff then Cad.BUFF_DUR[id] = c.buff end
      if c.effect and c.buff then Cad.EFFECT_OF[c.effect] = id end
    end
  end

  Cad:ApplyOverrides()

  -- bar order: by class, then by position inside the class (extra spells go last in their class)
  local n = 0
  for _, class in ipairs(Cad.classOrder) do
    for _, s in ipairs(Cad.classSpells[class] or {}) do
      n = n + 1
      s.index = n
    end
  end
end

-- A module (another addon) can bring cooldowns that only exist on its server: specs = { { id, name, class, dur, buff, roles }, ... } (roles = optional "D"/"T"/"H" letters, e.g. "DT": the default roles that see it; talent = optional talent spell ID, or talents = { IDs }: the spell exists only for players with points in one of them).
-- They are built-in cooldowns from then on (spell lists, tracking, overrides), so they are installed before the user ones.
Cad.moduleSpells = {}   -- [spellID] = { id, name, class, dur, buff, module }: the cooldowns brought by modules
function Cad:RegisterModuleSpells(specs, moduleName)
  local added
  for _, sp in ipairs(specs or {}) do
    if sp.id and sp.class and not Cad.spells[sp.id] and Cad.classSpells[sp.class] then
      if not added then Cad:RebuildCustoms({}); added = true end   -- take the user cooldowns out: they go after the base ones
      local s = { id = sp.id, name = sp.name, class = sp.class, dur = sp.dur }
      s.baseDur, s.baseTalents = s.dur, {}
      -- optional talent condition (spell IDs of talents): the spell only exists for players who have points in one of them
      local tl = sp.talents or (sp.talent and { sp.talent })
      if type(tl) == "table" then
        for _, tid in ipairs(tl) do
          if type(tid) == "number" and #s.baseTalents < 6 then s.baseTalents[#s.baseTalents + 1] = tid end
        end
      end
      s.talents = s.baseTalents
      s.module = moduleName or true   -- brought by a module (the spell lists mark it)
      list[#list + 1] = s
      Cad.baseCount = #list
      Cad.isBase[s.id] = true
      Cad.moduleSpells[s.id] = { id = s.id, name = s.name, class = s.class, dur = s.dur, buff = sp.buff, roles = sp.roles, module = moduleName }
      Cad.spells[s.id] = s
      if type(sp.roles) == "string" and sp.roles ~= "" then Cad.ROLE_DEFAULTS[s.id] = sp.roles:upper() end
      table.insert(Cad.classSpells[s.class], s)
      if sp.buff then Cad.BUFF_DUR[s.id] = sp.buff; Cad.BASE_BUFF_DUR[s.id] = sp.buff end
    end
  end
  if added then
    Cad:RebuildCustoms(Cad.db and Cad.db.customs or {})
    if Cad.SyncRoster and Cad.db then Cad:SyncRoster() end
  end
end

-- Special cooldown rules (from the WeakAura backend)
Cad.SPELLS_RESET = {
  [23989] = { 34477 },                                    -- Readiness -> Misdirection
  [11958] = { 45438, 12472, 11958, 43039, 44572, 31687, 42917 }, -- Cold Snap (Ice Block, Icy Veins, Cold Snap, Ice Barrier, Deep Freeze, Water Elemental, Frost Nova)
  -- Preparation -> Evasion, Sprint, Vanish, Cold Blood, Shadowstep (the ones that are not tracked are ignored)
  [14185] = { 26669, 11305, 26889, 14177, 36554 },
}
-- (the frost traps and the fire traps share one bar each through SPELL_ALIAS)
Cad.SHARE_COOLDOWN = {}
-- Cooldown starts when the aura is lost, not on cast
Cad.AURA_REMOVED_CDS = { [14751] = true, [17116] = true, [16188] = true, [16166] = true, [12043] = true }
-- Soulstone ranks (all share spell 47883's cooldown)
-- Spells whose real cooldown is the cooldown of an ITEM (read with GetItemCooldown, only while the
-- item is in the bags). The soulstone spell (47883) is just the buff: the cooldown lives on the stone.
Cad.COOLDOWN_ITEM = { [47883] = 36895 }   -- Soulstone Resurrection -> Master Soulstone item
Cad.SOULSTONES = { [20707] = true, [20762] = true, [20763] = true, [20764] = true, [20765] = true, [27239] = true, [47883] = true }
-- Cooldown starts on aura applied (passive)
-- Spells whose effect starts at the cast (no aura of their own on the caster): the effect bar comes from Cad.BUFF_DUR
Cad.CAST_BUFF = { [16190] = true }
Cad.AURA_APPLIED_CDS = { [66233] = true, [31230] = true, [64382] = true }  -- Ardent Defender, Cheat Death (the rogue gets the aura when it saves him), Shattering Throw (the server sends no cast-success event for it)
-- Cast event spellID -> tracked spellID
Cad.SPELL_ALIAS = {
  [55166] = 55198,                       -- Tidal Force (the effect has its own ID)
  [19753] = 19752,
  [53227] = 61384,                       -- Typhoon
  [6229] = 47891, [11739] = 47891, [11740] = 47891, [28610] = 47891, [47890] = 47891,   -- Shadow Ward (lower ranks)
  [20233] = 48788, [20236] = 48788,      -- Improved Lay on Hands (damage reduction buff) -> Lay on Hands
  [45182] = 31230, [31231] = 31230,      -- Cheat Death (saving aura / cooldown aura) -> Cheat Death
  -- Other ranks of a tracked spell -> the tracked spell
  [633] = 48788, [2800] = 48788, [10310] = 48788, [27154] = 48788,   -- Lay on Hands
  [1022] = 10278, [5599] = 10278,   -- Hand of Protection
  [853] = 10308, [5588] = 10308, [5589] = 10308,   -- Hammer of Justice
  [2812] = 48817, [10318] = 48817, [27139] = 48817, [48816] = 48817,   -- Holy Wrath
  [14311] = 13809, [1499] = 13809, [14310] = 13809,   -- Freezing Trap (frost traps share one bar: Frost Trap)
  [60192] = 13809, [60202] = 13809,   -- Freezing Arrow (counts as a frost trap)
  [13795] = 49067, [14302] = 49067, [14303] = 49067, [14304] = 49067, [14305] = 49067, [27023] = 49067, [49055] = 49067, [49056] = 49067,   -- Immolation Trap (fire traps share one bar: Explosive Trap)
  [13813] = 49067, [14316] = 49067, [14317] = 49067, [27025] = 49067, [49066] = 49067,   -- Explosive Trap
  [5277] = 26669,   -- Evasion
  [1856] = 26889, [1857] = 26889,   -- Vanish
  [8122] = 10890, [8124] = 10890, [10888] = 10890,   -- Psychic Scream
  [724] = 48087, [27870] = 48087, [27871] = 48087, [28275] = 48087, [48086] = 48087,   -- Lightwell
  [33076] = 48113, [48112] = 48113,   -- Prayer of Mending
  [47540] = 53007, [53005] = 53007, [53006] = 53007,   -- Penance
  [59156] = 51490, [59158] = 51490, [59159] = 51490,   -- Thunderstorm
  [11426] = 43039, [13031] = 43039, [13032] = 43039, [13033] = 43039, [27134] = 43039, [33405] = 43039, [43038] = 43039,   -- Ice Barrier
  [122] = 42917, [865] = 42917, [6131] = 42917, [10230] = 42917, [27088] = 42917,   -- Frost Nova
  [31661] = 42950, [33041] = 42950, [33042] = 42950, [33043] = 42950, [42949] = 42950,   -- Dragon's Breath
  [11113] = 42945, [13018] = 42945, [13019] = 42945, [13020] = 42945, [13021] = 42945, [27133] = 42945, [33933] = 42945, [42944] = 42945,   -- Blast Wave
  [5484] = 17928,   -- Howl of Terror
  [30283] = 47847, [30413] = 47847, [30414] = 47847, [47846] = 47847,   -- Shadowfury
  [19386] = 49012, [24132] = 49012, [24133] = 49012, [27068] = 49012, [49011] = 49012,   -- Wyvern Sting
  [3674] = 49067, [63668] = 49067, [63669] = 49067, [63670] = 49067, [63671] = 49067, [63672] = 49067,   -- Black Arrow (shares the Fire Traps cooldown)
  [6789] = 47860, [17925] = 47860, [17926] = 47860, [27223] = 47860, [47859] = 47860,   -- Death Coil
  [20484] = 48477, [20739] = 48477, [20742] = 48477, [20747] = 48477, [20748] = 48477, [26994] = 48477,   -- Rebirth
  [740] = 48447, [8918] = 48447, [9862] = 48447, [9863] = 48447, [26983] = 48447, [48446] = 48447,   -- Tranquility
  [50516] = 61384, [53223] = 61384, [53225] = 61384, [53226] = 61384,   -- Typhoon
  [48505] = 53201, [53199] = 53201, [53200] = 53201,   -- Starfall
  [16689] = 53312, [16810] = 53312, [16811] = 53312, [16812] = 53312, [16813] = 53312, [17329] = 53312, [27009] = 53312,   -- Nature's Grasp
  [5211] = 8983, [6798] = 8983,   -- Bash
  [59725] = 23920,   -- Spell Reflection (the buff)
  [12976] = 12975,   -- Last Stand (the buff)
  [54216] = 53271,   -- Master's Call (the buff)
}
-- Spells the WeakAura also detects by name via UNIT_SPELLCAST_SUCCEEDED
Cad.CAST_BY_NAME = { 53007, 48477, 61384, 17928, 51514, 48087 }
-- Misdirection / Tricks of the Trade: 30s threat window, cooldown restarts when it ends
Cad.THREAT_BUFF = { [34477] = true, [57934] = true }
-- The EFFECT of Misdirection / Tricks starts when the hunter / rogue gets the effect aura (the first attack after the cast):
-- that aura gives the effect bar its start and its real duration (spell = the cooldown it belongs to, dur = fallback in seconds).
Cad.THREAT_EFFECT = { [35079] = { spell = 34477, dur = 4 }, [59628] = { spell = 57934, dur = 6 } }
Cad.THREAT_EFFECT_DUR = { [34477] = 4, [57934] = 6 }

-- Duration (seconds) of the effect each cooldown gives while it is active.
-- Shown as a bar on top of the caster's cooldown bar ("Caster >> Target").
Cad.BUFF_DUR = {
  -- Warrior
  [55694] = 10, [12975] = 20, [2565] = 10, [871] = 12, [1719] = 12, [20230] = 12, [23920] = 5,
  -- Paladin
  [31821] = 6, [498] = 12, [64205] = 10, [642] = 12, [1044] = 6, [10278] = 10,
  [6940] = 12, [1038] = 10, [48788] = 15, [54428] = 15, [66233] = 10, [31884] = 20, [19752] = 180,
  -- Hunter
  [19263] = 5, [3045] = 15, [53271] = 4,
  -- Rogue
  [31224] = 5, [26669] = 15, [51713] = 6, [13877] = 15, [13750] = 15,
  -- Priest
  [64843] = 8, [47788] = 10, [64901] = 8, [33206] = 8, [10060] = 15, [47585] = 6, [586] = 10,
  -- Death Knight
  [48707] = 5, [51052] = 10, [49016] = 30, [48792] = 12, [49005] = 20, [55233] = 10, [49039] = 10, [51271] = 20,
  -- Shaman
  [2825] = 40, [32182] = 40, [16190] = 12, [30823] = 15, [55198] = 20,
  -- Mage
  [45438] = 10, [66] = 20, [12051] = 8, [12042] = 15, [12472] = 20,
  -- Warlock (the absorb aura has the same ID as the spell)
  [47891] = 30, [47241] = 30,
  -- Druid
  [29166] = 10, [48447] = 8, [22812] = 12, [61336] = 20, [22842] = 10, [33831] = 30, [50334] = 15, [53201] = 10,
}

-- Built-in spells whose cooldown / buff duration the user edited (profile.overrides[id] = { dur, buff }).
-- A cooldown set here is the final value: the talent reductions are not applied on top of it.
Cad.BASE_BUFF_DUR = {}
for id, v in pairs(Cad.BUFF_DUR) do Cad.BASE_BUFF_DUR[id] = v end

-- Changes a module brings for spells that already exist (rules of its server):
-- { module = id, default = bool, changes = { [spellID] = { dur, buff, minus } } }.
--   dur   = new base cooldown (seconds); the talent reductions still apply on top of it
--   buff  = new duration of the effect (seconds)
--   minus = new list of talent reductions ({ { talent = ID, sec = n | {..} | pct = n | {..} }, ... }); replaces the one of the spell
-- They replace the base values while the module is ticked and the change itself is ticked; what the user edits goes on top.
Cad.moduleChanges = {}
local function ApplyModuleChanges()
  for _, mc in ipairs(Cad.moduleChanges) do
    if Cad.ModOpt and Cad:ModOpt(mc.module, mc.default) then
      for id, ch in pairs(mc.changes) do
        local s = Cad.isBase[id] and Cad.spells[id]
        if s and not (Cad.db and Cad.db.chgOff and Cad.db.chgOff[mc.module .. ":" .. id]) then
          s.changedBy = mc.module     -- the spell lists mark it as [edited]
          if ch.dur then s.dur = ch.dur end
          if ch.buff then Cad.BUFF_DUR[id] = ch.buff end
          if ch.minus then s.minus = ch.minus end
        end
      end
    end
  end
end

function Cad:ApplyOverrides()
  local ov = (Cad.db and Cad.db.overrides) or {}
  for i = 1, Cad.baseCount do
    local s = list[i]
    if s.baseMinus == nil then s.baseMinus = s.minus or false end
    s.minus = s.baseMinus or nil
    s.changedBy = nil
    s.dur, s.fixedDur, s.edited = s.baseDur, nil, nil
    s.talents, s.userTalents = s.baseTalents, nil
    Cad.BUFF_DUR[s.id] = Cad.BASE_BUFF_DUR[s.id]
  end
  ApplyModuleChanges()
  for id, o in pairs(ov) do
    local s = Cad.isBase[id] and Cad.spells[id]
    if s then
      if o.dur then s.dur, s.fixedDur = o.dur, true end
      if o.buff then Cad.BUFF_DUR[id] = o.buff end
      if o.talents then s.talents, s.userTalents = o.talents, true end
      s.edited = true
    end
  end
end
