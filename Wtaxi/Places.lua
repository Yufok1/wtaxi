-- Wtaxi. Copyright (C) 2026 Toasteedo. License: GNU GPL version 3, see LICENSE.
-- Every place a summon might go to: the name on the board, then what people call it in chat.
-- Names are at most 17 characters, the width of the board. Aliases are lower case, words only.
local _, ns = ...

ns.PLACES = {
	-- cities
	{ "Stormwind", "stormwind", "stormwind city", "sw" },
	{ "Ironforge", "ironforge" },
	{ "Darnassus", "darnassus", "darn" },
	{ "Orgrimmar", "orgrimmar", "org", "orgri" },
	{ "Undercity", "undercity", "uc" },
	{ "Thunder Bluff", "thunder bluff", "tb" },
	-- dungeons
	{ "Ragefire Chasm", "ragefire chasm", "ragefire", "rfc" },
	{ "Wailing Caverns", "wailing caverns", "wc" },
	{ "Deadmines", "deadmines", "the deadmines", "vc" },
	{ "Shadowfang Keep", "shadowfang keep", "shadowfang", "sfk" },
	{ "Blackfathom", "blackfathom deeps", "blackfathom", "bfd" },
	{ "The Stockade", "stockades", "stockade", "stocks" },
	{ "Gnomeregan", "gnomeregan", "gnomer" },
	{ "Razorfen Kraul", "razorfen kraul", "kraul", "rfk" },
	{ "Razorfen Downs", "razorfen downs", "rfd" },
	{ "Scarlet Monastery", "scarlet monastery", "sm" },
	{ "Uldaman", "uldaman", "ulda" },
	{ "Zul'Farrak", "zul farrak", "zulfarrak", "zf" },
	{ "Maraudon", "maraudon", "mara" },
	{ "Sunken Temple", "sunken temple", "st" },
	{ "Blackrock Depths", "blackrock depths", "brd" },
	{ "Lower Blackrock", "lower blackrock spire", "lbrs" },
	{ "Upper Blackrock", "upper blackrock spire", "ubrs" },
	{ "Blackrock Mtn", "blackrock mountain", "blackrock", "brm" },
	{ "Dire Maul", "dire maul", "dm north", "dm east", "dm west", "dmn", "dme", "dmw" },
	{ "Scholomance", "scholomance", "scholo" },
	{ "Stratholme", "stratholme", "strat" },
	-- raids
	{ "Molten Core", "molten core", "mc" },
	{ "Onyxia's Lair", "onyxias lair", "onyxia s lair", "onyxia", "ony" },
	{ "Blackwing Lair", "blackwing lair", "bwl" },
	{ "Zul'Gurub", "zul gurub", "zulgurub", "zg" },
	{ "Ahn'Qiraj", "ahn qiraj", "ahnqiraj", "aq", "aq20", "aq40" },
	{ "Naxxramas", "naxxramas", "naxx" },
	-- zones and towns
	{ "Alterac Mtns", "alterac mountains", "alterac" },
	{ "Arathi Highlands", "arathi highlands", "arathi" },
	{ "Ashenvale", "ashenvale" },
	{ "Azshara", "azshara" },
	{ "Badlands", "badlands", "kargath" },
	{ "Barrens", "the barrens", "barrens", "crossroads", "ratchet" },
	{ "Blasted Lands", "blasted lands" },
	{ "Burning Steppes", "burning steppes" },
	{ "Darkshore", "darkshore" },
	{ "Deadwind Pass", "deadwind pass", "deadwind", "karazhan", "kara" },
	{ "Desolace", "desolace" },
	{ "Duskwood", "duskwood", "darkshire" },
	{ "Dustwallow", "dustwallow marsh", "dustwallow", "theramore" },
	{ "Eastern Plagues", "eastern plaguelands", "epl", "lights hope", "light s hope" },
	{ "Dun Morogh", "dun morogh" },
	{ "Durotar", "durotar" },
	{ "Elwynn Forest", "elwynn forest", "elwynn", "goldshire" },
	{ "Felwood", "felwood" },
	{ "Feralas", "feralas" },
	{ "Hillsbrad", "hillsbrad foothills", "hillsbrad", "southshore", "tarren mill" },
	{ "Hinterlands", "the hinterlands", "hinterlands", "hinterland" },
	{ "Loch Modan", "loch modan" },
	{ "Moonglade", "moonglade" },
	{ "Mulgore", "mulgore" },
	{ "Redridge", "redridge mountains", "redridge", "lakeshire" },
	{ "Searing Gorge", "searing gorge" },
	{ "Silithus", "silithus", "cenarion hold" },
	{ "Silverpine", "silverpine forest", "silverpine" },
	{ "Stonetalon", "stonetalon mountains", "stonetalon" },
	{ "Stranglethorn", "stranglethorn vale", "stranglethorn", "stv", "booty bay", "bb", "gromgol", "grom gol" },
	{ "Swamp of Sorrows", "swamp of sorrows", "stonard" },
	{ "Tanaris", "tanaris", "gadgetzan", "gadget" },
	{ "Teldrassil", "teldrassil" },
	{ "Thousand Needles", "thousand needles", "1k needles" },
	{ "Tirisfal Glades", "tirisfal glades", "tirisfal" },
	{ "Un'Goro Crater", "un goro crater", "un goro", "ungoro" },
	{ "Western Plagues", "western plaguelands", "wpl" },
	{ "Westfall", "westfall" },
	{ "Wetlands", "wetlands", "menethil" },
	{ "Winterspring", "winterspring", "everlook" },
}

-- alias -> board name, and the longest alias in words, for the scan in Parse.lua
ns.ALIAS, ns.ALIAS_WORDS = {}, 1
for _, place in ipairs(ns.PLACES) do
	for i = 2, #place do
		ns.ALIAS[place[i]] = place[1]
		local _, spaces = place[i]:gsub(" ", "")
		ns.ALIAS_WORDS = math.max(ns.ALIAS_WORDS, spaces + 1)
	end
end

-- The zones each dungeon and raid door is in: a Warlock standing there can serve people going inside.
local ROCK = { "Blackrock Mtn", "Burning Steppes", "Searing Gorge" }
ns.DOORS = {
	["Ragefire Chasm"] = { "Orgrimmar" }, ["Wailing Caverns"] = { "Barrens" }, ["Deadmines"] = { "Westfall" },
	["Shadowfang Keep"] = { "Silverpine" }, ["Blackfathom"] = { "Ashenvale" }, ["The Stockade"] = { "Stormwind" },
	["Gnomeregan"] = { "Dun Morogh" }, ["Razorfen Kraul"] = { "Barrens" }, ["Razorfen Downs"] = { "Barrens" },
	["Scarlet Monastery"] = { "Tirisfal Glades" }, ["Uldaman"] = { "Badlands" }, ["Zul'Farrak"] = { "Tanaris" },
	["Maraudon"] = { "Desolace" }, ["Sunken Temple"] = { "Swamp of Sorrows" }, ["Dire Maul"] = { "Feralas" },
	["Scholomance"] = { "Western Plagues" }, ["Stratholme"] = { "Eastern Plagues" }, ["Zul'Gurub"] = { "Stranglethorn" },
	["Onyxia's Lair"] = { "Dustwallow" }, ["Ahn'Qiraj"] = { "Silithus" }, ["Naxxramas"] = { "Eastern Plagues" },
	["Blackrock Depths"] = ROCK, ["Lower Blackrock"] = ROCK, ["Upper Blackrock"] = ROCK, ["Molten Core"] = ROCK, ["Blackwing Lair"] = ROCK,
	["Blackrock Mtn"] = ROCK,
}

-- Towns and doors by the zone they are in: is a booking for one of them a booking for where I stand?
-- Lower case, words only, no "the" in front.
ns.TOWNS = {}
for zone, towns in pairs({
	["alterac mountains"] = "city of dalaran", ["arathi highlands"] = "hammerfall|refuge pointe",
	ashenvale = "astranaar|splintertree post|zoram gar outpost|blackfathom deeps",
	azshara = "talrendis point|valormok|blackmaw hold", badlands = "kargath|uldaman",
	barrens = "ratchet|crossroads|camp taurajo|wailing caverns|razorfen kraul|razorfen downs",
	["blasted lands"] = "nethergarde keep", ["burning steppes"] = "flame crest|morgan s vigil", darkshore = "auberdine",
	desolace = "nijel s point|shadowprey village|maraudon", duskwood = "darkshire",
	["dustwallow marsh"] = "theramore|brackenwall village|alcaz prison|onyxia s lair",
	["eastern plaguelands"] = "light s hope chapel|stratholme", felwood = "bloodvenom post|talonbranch glade",
	feralas = "camp mojache|feathermoon stronghold|thalanaar|dire maul", ["hillsbrad foothills"] = "southshore|tarren mill",
	ironforge = "hall of thanes", ["loch modan"] = "thelsamar", moonglade = "nighthaven",
	["mount hyjal"] = "summit of eternity|tainted foothills", ["redridge mountains"] = "lakeshire",
	["searing gorge"] = "thorium point", silithus = "cenarion hold|ahn qiraj", ["silverpine forest"] = "sepulcher|shadowfang keep",
	["stonetalon mountains"] = "stonetalon peak|sun rock retreat", ["stormwind city"] = "stormwind stockade",
	["stranglethorn vale"] = "booty bay|grom gol|drowned city|zul gurub", ["swamp of sorrows"] = "stonard|sunken temple",
	tanaris = "gadgetzan|zul farrak", teldrassil = "rut theran village", hinterlands = "aerie peak|revantusk village",
	riverglades = "krol dok stronghold|powderfuse port|rog mar", ["thousand needles"] = "freewind post",
	["un goro crater"] = "marshal s refuge|shaper s terrace", ["western plaguelands"] = "chillwind camp|scholomance",
	westfall = "sentinel hill|deadmines", wetlands = "menethil harbor|excavation site wetlands", winterspring = "everlook",
	["zephras isle"] = "valanaar",
}) do
	for town in towns:gmatch("[^|]+") do ns.TOWNS[town] = zone end
end

-- Where the towns are: map number, then the middle of town in percent of that map. The name of the spot you stand on
-- (an inn, a dock, the road outside) is often not the town's, so nearness decides.
local SPOTS = {
	{ "Ratchet", 1413, 62.7, 37.4 }, { "Crossroads", 1413, 51.9, 30.2 }, { "Camp Taurajo", 1413, 44.9, 59.1 },
	{ "Refuge Pointe", 1417, 45.8, 46.1 }, { "Hammerfall", 1417, 73.4, 33.4 }, { "Kargath", 1418, 3.9, 46.5 },
	{ "Nethergarde Keep", 1419, 65.5, 21 }, { "The Sepulcher", 1421, 44.6, 41.5 }, { "Chillwind Camp", 1422, 42.9, 84.4 },
	{ "Light's Hope Chapel", 1423, 81, 59.3 }, { "Tarren Mill", 1424, 61.6, 19.6 }, { "Southshore", 1424, 50.3, 57.4 },
	{ "Aerie Peak", 1425, 12.7, 46.3 }, { "Revantusk Village", 1425, 78, 80.6 }, { "Thorium Point", 1427, 37.7, 30.6 },
	{ "Flame Crest", 1428, 65.5, 24 }, { "Morgan's Vigil", 1428, 84.6, 68 }, { "Darkshire", 1431, 74.5, 45.7 },
	{ "Thelsamar", 1432, 35, 48 }, { "Lakeshire", 1433, 28, 46 }, { "Booty Bay", 1434, 27.1, 76.8 },
	{ "Grom'gol", 1434, 31.9, 28.8 }, { "Stonard", 1435, 45.7, 54.4 }, { "Sentinel Hill", 1436, 55.6, 50.5 },
	{ "Menethil Harbor", 1437, 9.7, 58.5 }, { "Auberdine", 1439, 37, 44.2 }, { "Astranaar", 1440, 35.8, 49.8 },
	{ "Splintertree Post", 1440, 73.4, 61.4 }, { "Freewind Post", 1441, 45.5, 50.4 }, { "Sun Rock Retreat", 1442, 47, 60.8 },
	{ "Shadowprey Village", 1443, 23.8, 71 }, { "Nijel's Point", 1443, 65.6, 9 }, { "Camp Mojache", 1444, 75.2, 43.6 },
	{ "Feathermoon Stronghold", 1444, 30.8, 43.4 }, { "Theramore", 1445, 66.8, 49.2 }, { "Brackenwall Village", 1445, 36, 31.3 },
	{ "Gadgetzan", 1446, 51.7, 28.3 }, { "Valormok", 1447, 21.9, 50.9 }, { "Talrendis Point", 1447, 11.9, 77.5 },
	{ "Bloodvenom Post", 1448, 34.5, 53 }, { "Marshal's Refuge", 1449, 44.4, 7.2 }, { "Nighthaven", 1450, 48.5, 38.5 },
	{ "Cenarion Hold", 1451, 50.6, 36.2 }, { "Everlook", 1452, 61.1, 38.2 },
}
local NAMES = {}
for _, spot in ipairs(SPOTS) do NAMES[(spot[1]:lower():gsub("^the ", ""))] = spot[1] end
local NEAR = 5 -- percent of the map's width: a few hundred yards, so the docks and the road in count

-- The town I'm in or right beside, or nil. Never one I've left: it is worked out afresh each time.
function ns.Town()
	local sub = GetSubZoneText and GetSubZoneText()
	local named = ns.Readable(sub) and NAMES[(sub:lower():gsub("^the ", ""))]
	if named then return named end
	if IsInInstance() or not (C_Map and C_Map.GetBestMapForUnit) then return end
	local map = C_Map.GetBestMapForUnit("player")
	local at = map and C_Map.GetPlayerMapPosition(map, "player")
	if not at then return end
	local x, y = at:GetXY()
	if type(x) ~= "number" or type(y) ~= "number" or issecretvalue and (issecretvalue(x) or issecretvalue(y)) then return end
	local best, nearest
	for _, spot in ipairs(SPOTS) do
		if spot[2] == map then
			-- maps are half again as wide as they are high
			local away = math.sqrt((x * 100 - spot[3]) ^ 2 + ((y * 100 - spot[4]) / 1.5) ^ 2)
			if away <= NEAR and (not nearest or away < nearest) then best, nearest = spot[1], away end
		end
	end
	return best
end

-- What to call where I am: the town, or the zone when I'm in none
function ns.Here()
	local zone = GetRealZoneText()
	return ns.Town() or ns.Readable(zone) and zone ~= "" and zone or nil
end
