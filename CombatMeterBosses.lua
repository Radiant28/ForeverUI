local _, ui = ...

-- Raid bosses by NPC ID, copied from Details (functions/raidinfo.lua, boss_ids): the value names the encounter
-- ("map:index"), so the NPCs of one encounter (council, twins, arms) share it. Used to clear "Overall" when the raid
-- moves on to a new boss, as Details' overall_clear_newboss.
ui.CombatMeterBosses = {
    -- Zul'Aman
    [23574] = "867:1", -- Akil'zon
    [23576] = "867:2", -- Nalorakk
    [23578] = "867:3", -- Jan'alai
    [23577] = "867:4", -- Halazzi
    [24239] = "867:5", -- Malacrass
    [23863] = "867:6", -- Zul'jin
    -- Serpentshrine Cavern
    [21216] = "863:1", -- Hydross the Unstable
    [21217] = "863:2", -- The Lurker Below
    [21215] = "863:3", -- Leotheras the Blind
    [21214] = "863:4", -- Fathom-Lord Karathress
    [21213] = "863:5", -- Morogrim Tidewalker
    [21212] = "863:6", -- Lady Vashj
    -- Magtheridon's Lair
    [17257] = "866:1", -- Magtheridon
    -- Gruul's Lair
    [18831] = "865:1", -- High King Maulgar
    [19044] = "865:2", -- Gruul the Dragonkiller
    -- Karazhan
    [16152] = "868:1", -- Attumen the Huntsman
    [16151] = "868:1", -- Midnight
    [15687] = "868:2", -- Moroes
    [16457] = "868:3", -- Maiden of Virtue
    [17535] = "868:4", -- Dorothee
    [17546] = "868:4", -- Roar
    [17543] = "868:4", -- Strawman
    [17547] = "868:4", -- Tinhead
    [17548] = "868:4", -- Tito
    [18168] = "868:4", -- The Crone
    [17521] = "868:4", -- The Big Bad Wolf
    [17533] = "868:4", -- Romulo
    [17534] = "868:4", -- Julianne
    [34437] = "868:5", -- The Curator
    [15688] = "868:6", -- Terestian Illhoof
    [16524] = "868:7", -- Shade of Aran
    [15689] = "868:8", -- Netherspite
    [17225] = "868:9", -- Nightbane
    [15690] = "868:10", -- Prince Malchezaar
    -- The Eye
    [19514] = "862:1", -- Al'ar
    [19516] = "862:2", -- Void Reaver
    [18805] = "862:3", -- High Astromancer Solarian
    [19622] = "862:4", -- Kael'thas Sunstrider
    -- Onyxia's Lair
    [10184] = "14:1", -- Onyxia
    -- The Ruby Sanctum
    [39863] = "610:1", -- Halion
    -- Icecrown Citadel
    [36612] = "605:1", -- Lord Marrowgar
    [36855] = "605:2", -- Lady Deathwhisper
    [37540] = "605:3", -- Icecrown Gunship Battle
    [37215] = "605:3", -- Icecrown Gunship Battle
    [37813] = "605:4", -- Deathbringer Saurfang
    [36626] = "605:5", -- Festergut
    [36627] = "605:6", -- Rotface
    [36678] = "605:7", -- Professor Putricide
    [37970] = "605:8", -- Blood Prince Council
    [37955] = "605:9", -- Blood-Queen Lana'thel
    [36789] = "605:10", -- Valithria Dreamwalker
    [36853] = "605:11", -- Sindragosa
    [36597] = "605:12", -- The Lich King
    -- Trial of the Crusader
    [34796] = "544:1", -- Gormok the Impaler
    [34799] = "544:1", -- Dreadscale
    [34797] = "544:1", -- Icehowl
    [35144] = "544:1", -- Acidmaw
    [34780] = "544:2", -- Lord Jaraxxus
    [34461] = "544:3", -- Tyrius Duskblade <Death Knight>
    [34460] = "544:3", -- Kavina Grovesong <Druid>
    [34469] = "544:3", -- Melador Valestrider <Druid>
    [34467] = "544:3", -- Alyssia Moonstalker <Hunter>
    [34468] = "544:3", -- Noozle Whizzlestick <Mage>
    [34465] = "544:3", -- Velanaa <Paladin>
    [34471] = "544:3", -- Baelnor Lightbearer <Paladin>
    [34466] = "544:3", -- Anthar Forgemender <Priest>
    [34473] = "544:3", -- Brienna Nightfell <Priest>
    [34472] = "544:3", -- Irieth Shadowstep <Rogue>
    [34470] = "544:3", -- Saamul <Shaman>
    [34463] = "544:3", -- Shaabad <Shaman>
    [34474] = "544:3", -- Serissa Grimdabbler <Warlock>
    [34475] = "544:3", -- Shocuul <Warrior>
    [34458] = "544:3", -- Gorgrim Shadowcleave <Death Knight>
    [34451] = "544:3", -- Birana Stormhoof <Druid>
    [34459] = "544:3", -- Erin Misthoof <Druid>
    [34448] = "544:3", -- Ruj'kah <Hunter>
    [34449] = "544:3", -- Ginselle Blightslinger <Mage>
    [34445] = "544:3", -- Liandra Suncaller <Paladin>
    [34456] = "544:3", -- Malithas Brightblade <Paladin>
    [34447] = "544:3", -- Caiphus the Stern <Priest>
    [34441] = "544:3", -- Vivienne Blackwhisper <Priest>
    [34454] = "544:3", -- Maz'dinah <Rogue>
    [34444] = "544:3", -- Thrakgar <Shaman>
    [34455] = "544:3", -- Broln Stouthorn <Shaman>
    [34450] = "544:3", -- Harkzog <Warlock>
    [34453] = "544:3", -- Narrhok Steelbreaker <Warrior>
    [34497] = "544:4", -- Fjola Lightbane
    [34496] = "544:4", -- Eydis Darkbane
    [34564] = "544:5", -- Anub'arak
    -- Naxxramas
    [15956] = "536:1", -- Anub'Rekhan
    [15953] = "536:2", -- Grand Widow Faerlina
    [15952] = "536:3", -- Maexxna
    [15954] = "536:4", -- Noth the Plaguebringer
    [15936] = "536:5", -- Heigan the Unclean
    [16011] = "536:6", -- Loatheb
    [16061] = "536:7", -- Instructor Razuvious
    [16060] = "536:8", -- Gothik the Harvester
    [30549] = "536:9", -- Baron Rivendare
    [16065] = "536:9", -- Lady Blaumeux
    [16064] = "536:9", -- Thane Korth'azz
    [16062] = "536:9", -- Highlord Mograine
    [16063] = "536:9", -- Sir Zeliek
    [16028] = "536:10", -- Patchwerk
    [15931] = "536:11", -- Grobbulus
    [15932] = "536:12", -- Gluth
    [15928] = "536:13", -- Thaddius
    [15989] = "536:14", -- Sapphiron
    [15990] = "536:15", -- Kel'Thuzad
    -- Vault of Archavon
    [31125] = "533:1", -- Archavon the Stone Watcher
    [33993] = "533:2", -- Emalon the Storm Watcher
    [35013] = "533:3", -- Koralon the Flame Watcher
    [38433] = "533:4", -- Toravon the Ice Watcher
    -- The Obsidian Sanctum
    [28860] = "532:1", -- Sartharion
    -- The Eye of Eternity
    [28859] = "528:1", -- Malygos
    -- Ulduar
    [33113] = "530:1", -- Flame Leviathan
    [33118] = "530:2", -- Ignis the Furnace Master
    [33186] = "530:3", -- Razorscale
    [33293] = "530:4", -- XT-002 Deconstructor
    [32867] = "530:5", -- Steelbreaker
    [32927] = "530:5", -- Runemaster Molgeim
    [32857] = "530:5", -- Stormcaller Brundir
    [32930] = "530:6", -- Kologarn
    [32933] = "530:6", -- Left Arm
    [32934] = "530:6", -- Right Arm
    [33515] = "530:7", -- Auriaya
    [32845] = "530:8", -- Hodir
    [32865] = "530:9", -- Thorim
    [32882] = "530:9", -- Jormungar Behemoth
    [32906] = "530:10", -- Freya
    [33350] = "530:11", -- Mimiron
    [33271] = "530:12", -- General Vezax
    [33136] = "530:13", -- Guardian of Yogg-Saron
    [33288] = "530:13", -- Yogg-Saron
    [32871] = "530:14", -- Algalon the Observer
}
