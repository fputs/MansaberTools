local ns = MansaberTools

local Zones = {}
ns.Zones = Zones

-- Continents / major travel regions in WoW: Forever
local CONTINENT_EK = "Eastern Kingdoms"
local CONTINENT_KAL = "Kalimdor"
local CONTINENT_ZEPHRAS = "Zephras Isle"
local CONTINENT_BG = "Battleground"

-- Zone -> Continent mapping (Classic Azeroth + WoW: Forever zones + Battlegrounds)
local ZONE_CONTINENT = {
    -- Eastern Kingdoms
    ["elwynn forest"] = CONTINENT_EK,
    ["stormwind city"] = CONTINENT_EK,
    ["deeprun tram"] = CONTINENT_EK,
    ["westfall"] = CONTINENT_EK,
    ["redridge mountains"] = CONTINENT_EK,
    ["duskwood"] = CONTINENT_EK,
    ["stranglethorn vale"] = CONTINENT_EK,
    ["deadwind pass"] = CONTINENT_EK,
    ["swamp of sorrows"] = CONTINENT_EK,
    ["blasted lands"] = CONTINENT_EK,
    ["burning steppes"] = CONTINENT_EK,
    ["searing gorge"] = CONTINENT_EK,
    ["blackrock mountain"] = CONTINENT_EK,
    ["badlands"] = CONTINENT_EK,
    ["riverglades"] = CONTINENT_EK, -- WoW: Forever
    ["loch modan"] = CONTINENT_EK,
    ["dun morogh"] = CONTINENT_EK,
    ["ironforge"] = CONTINENT_EK,
    ["wetlands"] = CONTINENT_EK,
    ["arathi highlands"] = CONTINENT_EK,
    ["hillsbrad foothills"] = CONTINENT_EK,
    ["alterac mountains"] = CONTINENT_EK,
    ["silverpine forest"] = CONTINENT_EK,
    ["tirisfal glades"] = CONTINENT_EK,
    ["undercity"] = CONTINENT_EK,
    ["western plaguelands"] = CONTINENT_EK,
    ["eastern plaguelands"] = CONTINENT_EK,
    ["the hinterlands"] = CONTINENT_EK,

    -- Kalimdor
    ["teldrassil"] = CONTINENT_KAL,
    ["darnassus"] = CONTINENT_KAL,
    ["darkshore"] = CONTINENT_KAL,
    ["ashenvale"] = CONTINENT_KAL,
    ["felwood"] = CONTINENT_KAL,
    ["winterspring"] = CONTINENT_KAL,
    ["moonglade"] = CONTINENT_KAL,
    ["mount hyjal"] = CONTINENT_KAL, -- WoW: Forever
    ["azshara"] = CONTINENT_KAL,
    ["stonetalon mountains"] = CONTINENT_KAL,
    ["the barrens"] = CONTINENT_KAL,
    ["orgrimmar"] = CONTINENT_KAL,
    ["durotar"] = CONTINENT_KAL,
    ["mulgore"] = CONTINENT_KAL,
    ["thunder bluff"] = CONTINENT_KAL,
    ["shen'dralas"] = CONTINENT_KAL, -- WoW: Forever
    ["desolace"] = CONTINENT_KAL,
    ["dustwallow marsh"] = CONTINENT_KAL,
    ["thousand needles"] = CONTINENT_KAL,
    ["feralas"] = CONTINENT_KAL,
    ["tanaris"] = CONTINENT_KAL,
    ["un'goro crater"] = CONTINENT_KAL,
    ["silithus"] = CONTINENT_KAL,

    -- WoW: Forever skyborne starting island
    ["zephras isle"] = CONTINENT_ZEPHRAS,

    -- Battlegrounds (instanced PvP; players are off-continent until they leave)
    ["warsong gulch"] = CONTINENT_BG,
    ["arathi basin"] = CONTINENT_BG,
    ["alterac valley"] = CONTINENT_BG,
    ["battle for gilneas"] = CONTINENT_BG, -- WoW: Forever
    ["darkspear islands"] = CONTINENT_BG,  -- WoW: Forever
}

-- Short names and alternate spellings -> canonical zone
local NAMING_ALIASES = {
    ["barrens"] = "the barrens",
    ["hinterlands"] = "the hinterlands",
    ["stormwind"] = "stormwind city",
    ["hyjal"] = "mount hyjal",
    ["the riverglades"] = "riverglades",
    ["ungoro crater"] = "un'goro crater",
    ["shendralas"] = "shen'dralas",
    ["stv"] = "stranglethorn vale",
    ["wpl"] = "western plaguelands",
    ["epl"] = "eastern plaguelands",
    ["brm"] = "blackrock mountain",
}

-- Dungeons & raids grouped by canonical outdoor parent zone (Classic + WoW: Forever)
local DUNGEONS_BY_ZONE = {
    -- Eastern Kingdoms
    ["stormwind city"] = {
        "the stockade", "stockade", "stormwind stockade",
    },
    ["westfall"] = {
        "the deadmines", "deadmines",
    },
    ["dun morogh"] = {
        "gnomeregan", "hall of thanes", "the hall of thanes",
    },
    ["silverpine forest"] = {
        "shadowfang keep",
    },
    ["tirisfal glades"] = {
        "scarlet monastery", "scarlet library", "scarlet armory",
        "scarlet cathedral", "scarlet graveyard", "ruins of lordaeron",
    },
    ["wetlands"] = {
        "excavation site", "excavation site: wetlands",
    },
    ["alterac mountains"] = {
        "city of dalaran", "dalaran",
    },
    ["badlands"] = {
        "uldaman",
    },
    ["riverglades"] = {
        "krol'dok stronghold",
    },
    ["swamp of sorrows"] = {
        "the temple of atal'hakkar", "temple of atal'hakkar", "sunken temple",
    },
    ["blackrock mountain"] = {
        "blackrock depths", "blackrock spire",
        "lower blackrock spire", "upper blackrock spire",
        "molten core", "blackwing lair",
    },
    ["western plaguelands"] = {
        "scholomance",
    },
    ["eastern plaguelands"] = {
        "stratholme", "naxxramas",
    },
    ["stranglethorn vale"] = {
        "zul'gurub", "the drowned city", "drowned city",
    },
    ["deadwind pass"] = {
        "karazhan",
    },

    -- Kalimdor
    ["orgrimmar"] = {
        "ragefire chasm",
    },
    ["the barrens"] = {
        "wailing caverns", "razorfen kraul", "razorfen downs",
    },
    ["ashenvale"] = {
        "blackfathom deeps",
    },
    ["tanaris"] = {
        "zul'farrak",
    },
    ["desolace"] = {
        "maraudon",
    },
    ["feralas"] = {
        "dire maul",
    },
    ["dustwallow marsh"] = {
        "onyxia's lair", "alcaz prison", "alcaz island prison",
    },
    ["azshara"] = {
        "blackmaw hold",
    },
    ["un'goro crater"] = {
        "shaper's terrace",
    },
    ["mount hyjal"] = {
        "hyjal summit", "barrow deeps", "the barrow deeps",
    },
    ["silithus"] = {
        "ruins of ahn'qiraj", "temple of ahn'qiraj", "ahn'qiraj",
        "ahn'qiraj temple", "ahn'qiraj ruins",
    },
}

-- Outdoor subzones, towns, hubs, and city districts that /who area can report directly
local SUBZONES_BY_ZONE = {
    -- Eastern Kingdoms capitals
    ["stormwind city"] = {
        "trade district", "mage quarter", "cathedral square", "dwarven district",
        "old town", "the park", "stormwind keep", "stormwind harbor", "the canals",
        "valley of heroes", "wizard's sanctum", "cathedral of light", "champions' hall",
        "si:7",
    },
    ["ironforge"] = {
        "the commons", "the mystic ward", "the military ward", "the great forge",
        "hall of explorers", "tinker town", "hall of arms", "the high seat",
        "gates of ironforge", "ironforge gates",
    },
    ["undercity"] = {
        "trade quarter", "the apothecarium", "apothecarium", "magic quarter",
        "war quarter", "rogues' quarter", "royal quarter", "canals", "sewers",
    },

    -- Eastern Kingdoms outdoor zones
    ["elwynn forest"] = {
        "goldshire", "northshire", "northshire valley", "northshire abbey",
        "northshire vineyards", "echo ridge mine", "fargodeep mine", "jasperlode mine",
        "crystal lake", "mirror lake", "mirror lake orchard", "stonecairn lake",
        "eastvale logging camp", "westbrook garrison", "tower of azora",
        "brackwell pumpkin patch", "maclure vineyards", "stonefield farm",
        "jerod's landing", "ridgepoint tower", "forest's edge", "thunder falls",
    },
    ["westfall"] = {
        "sentinel hill", "moonbrook", "furlbrow's pumpkin farm", "saldean's farm",
        "jansen stead", "molsen farm", "alexston farmstead", "demont's place",
        "the dead acre", "the dust plains", "the dagger hills", "gold coast quarry",
        "jangolode mine", "westfall lighthouse", "the longshore", "stendel's pond",
    },
    ["redridge mountains"] = {
        "lakeshire", "lake everstill", "three corners", "alther's mill",
        "render's camp", "render's valley", "render's rock", "stonewatch",
        "stonewatch falls", "stonewatch keep", "stonewatch tower",
        "rethban caverns", "redridge canyons", "lakeridge highway", "galardell valley",
    },
    ["duskwood"] = {
        "darkshire", "raven hill", "raven hill cemetery", "addle's stead",
        "brightwood grove", "manor mistmantle", "the darkened bank",
        "the hushing pool", "the rotting orchard", "the tranquil gardens cemetery",
        "the yorgen farmstead", "vul'gol ogre mound", "twilight grove",
        "beggar's haunt", "roland's doom", "forlorn rowe",
    },
    ["stranglethorn vale"] = {
        "booty bay", "grom'gol base camp", "grom'gol", "nesingwary's expedition",
        "rebel camp", "kurzen's compound", "gurubashi arena", "bal'lal ruins",
        "balia'mah ruins", "kal'ai ruins", "mizjah ruins", "ruins of aboraz",
        "ruins of jubuwahl", "ruins of zul'kunda", "ruins of zul'mamwe",
        "tkashi ruins", "ziata'jai ruins", "zuuldaia ruins", "bloodsail compound",
        "crystalvein mine", "jaguero isle", "janeiro's point", "lake nazferiti",
        "mistvale valley", "mosh'ogg ogre mound", "nek'mani wellspring",
        "southern savage coast", "the savage coast", "the vile reef",
        "venture co. base camp", "venture co. operations center",
        "wild shore", "yojamba isle", "zanzil's landing",
    },
    ["deadwind pass"] = {
        "deadman's crossing", "the vice", "morgan's plot", "ariden's camp",
        "master's cellar",
    },
    ["swamp of sorrows"] = {
        "stonard", "pool of tears", "misty reed strand", "misty reed post",
        "misty valley", "fallow sanctuary", "itharius's cave",
        "splinterspear junction", "stagalbog", "stagalbog cave",
        "the shifting mire",
    },
    ["blasted lands"] = {
        "nethergarde keep", "the dark portal", "dark portal", "dreadmaul hold",
        "dreadmaul post", "garrison armory", "rise of the defiler",
        "serpent's coil", "the tainted scar",
    },
    ["burning steppes"] = {
        "morgan's vigil", "flame crest", "blackrock pass", "blackrock stronghold",
        "dreadmaul rock", "draco'dar", "pillar of ash", "ruins of thaurissan",
        "slither rock", "terror wing path",
    },
    ["searing gorge"] = {
        "thorium point", "the cauldron", "blackchar cave", "dustfire valley",
        "firewatch ridge", "grimesilt dig site", "tanner camp",
        "the sea of cinders", "stonewrought pass",
    },
    ["badlands"] = {
        "kargath", "agmond's end", "angor fortress", "apocryphan's rest",
        "camp boff", "camp cagg", "camp kosh", "dustbelch grotto",
        "hammertoe's digsite", "lethlor ravine", "mirage flats",
        "the dustbowl", "the maker's terrace", "valley of fangs",
    },
    ["riverglades"] = {
        "farholde keep", "rog'mar", "powderfuse port", "bolder'ok",
        "sunnyglade", "twilight's shroud", "north twilight's shroud",
        "twilight hollow", "windstead", "north windstead", "wheeler's grange",
        "ashwood's fall", "forlorn pit", "bristle hills", "eastwind shore",
        "elbrim's farm", "meadowsbrook", "southern watch", "terral's watch",
        "turner's logging camp",
    },
    ["loch modan"] = {
        "thelsamar", "valley of kings", "stonesplinter valley", "algaz station",
        "farstrider lodge", "grizzlepaw ridge", "ironband's excavation site",
        "mo'grosh stronghold", "north gate pass", "silver stream mine",
        "stonewrought dam", "the loch", "ironwing cavern",
    },
    ["dun morogh"] = {
        "kharanos", "coldridge valley", "coldridge pass", "anvilmar",
        "amberstill ranch", "brewnall village", "chill breeze valley",
        "frostmane hold", "gol'bolar quarry", "grik'nir's cavern",
        "helm's bed lake", "iceflow lake", "misty pine refuge",
        "north gate outpost", "shimmer ridge", "south gate outpost",
        "south gate pass", "steelgrill's depot", "tundrid hills",
        "the grizzled den",
    },
    ["wetlands"] = {
        "menethil harbor", "menethil bay", "angerfang encampment", "baradin bay",
        "black channel marsh", "bluegill marsh", "direforge hill", "dun algaz",
        "dun modr", "greenwarden's grove", "grim batol", "ironbeard's tomb",
        "mosshide fen", "raptor ridge", "saltspray glen", "sundown marsh",
        "thelgen rock", "whelgar's excavation site",
    },
    ["arathi highlands"] = {
        "refuge pointe", "hammerfall", "boulderfist hall", "boulder'gor",
        "circle of east binding", "circle of inner binding",
        "circle of outer binding", "circle of west binding",
        "dabyrie's farmstead", "faldir's cove", "go'shek farm",
        "northfold manor", "stromgarde keep", "thandol span", "witherbark village",
    },
    ["hillsbrad foothills"] = {
        "southshore", "tarren mill", "azurelode mine", "darrow hill",
        "dun garok", "durnholde keep", "eastern strand", "hillsbrad fields",
        "nethander stead", "purgation isle", "ravenholdt manor",
        "southpoint tower", "the headlands", "western strand",
    },
    ["alterac mountains"] = {
        "chillwind point", "corrahn's dagger", "crushridge hold",
        "dandred's fold", "gallows' corner", "gavin's naze", "growless cave",
        "misty shore", "ruins of alterac", "slaughter hollow", "sofera's naze",
        "strahnbrad", "the uplands",
    },
    ["silverpine forest"] = {
        "the sepulcher", "ambermill", "beren's peril", "deep elem mine",
        "fenris isle", "fenris keep", "greymane wall", "malden's orchard",
        "north tide's hollow", "north tide's run", "olsen's farthing",
        "pyrewood village", "the dead field", "the decrepit ferry",
        "the skittering dark", "valgan's field",
    },
    ["tirisfal glades"] = {
        "brill", "deathknell", "agamand mills", "balnir farmstead",
        "brightwater lake", "cold hearth manor", "crusader outpost",
        "garren's haunt", "gunther's retreat", "night web's hollow",
        "nightmare vale", "scarlet watch post", "solliden farmstead",
        "stillwater pond", "the bulwark", "venomweb vale", "whispering gardens",
    },
    ["western plaguelands"] = {
        "chillwind camp", "andorhal", "caer darrow", "dalson's tears",
        "felstone field", "gahrron's withering", "hearthglen",
        "mardenholde keep", "northridge lumber camp", "ruins of andorhal",
        "sorrow hill", "the writhing haunt", "uther's tomb",
    },
    ["eastern plaguelands"] = {
        "light's hope chapel", "blackwood lake", "browman mill",
        "corin's crossing", "crown guard tower", "darrowshire",
        "eastwall tower", "fungal vale", "lake mereldar", "northdale",
        "northpass tower", "pestilent scar", "plaguewood", "plaguewood tower",
        "quel'lithien lodge", "terrace of repose", "terrorweb tunnel",
        "the infectis scar", "the marris stead", "the noxious glade",
        "the undercroft", "tyr's hand", "zul'mashar",
    },
    ["the hinterlands"] = {
        "aerie peak", "revantusk village", "agol'watha", "bogen's ledge",
        "hiri'watha", "jintha'alor", "plaguemist ravine", "quel'danil lodge",
        "seradane", "shadra'alor", "shaol'watha", "shindigger's camp",
        "skulk rock", "the altar of zul", "the creeping ruin",
        "the overlook cliffs", "valorwind lake", "zun'watha",
    },

    -- Kalimdor capitals
    ["darnassus"] = {
        "craftsmen's terrace", "tradesmen's terrace", "warrior's terrace",
        "cenarion enclave", "the temple gardens", "temple of the moon",
    },
    ["orgrimmar"] = {
        "valley of strength", "valley of wisdom", "valley of spirits",
        "valley of honor", "the drag", "cleft of shadow", "grommash hold",
        "hall of legends",
    },
    ["thunder bluff"] = {
        "high rise", "middle rise", "lower rise", "elder rise",
        "hunter rise", "spirit rise", "pools of vision",
    },

    -- Kalimdor outdoor zones
    ["teldrassil"] = {
        "dolanaar", "shadowglen", "aldrassil", "rut'theran village",
        "ban'ethil barrow den", "ban'ethil hollow", "fel rock",
        "gnarlpine hold", "lake al'ameth", "oracle glade",
        "pools of arlithrien", "shadowthread cave", "starbreeze village",
        "the cleft", "wellspring lake", "wellspring river",
    },
    ["darkshore"] = {
        "auberdine", "ameth'aran", "bashal'aran", "blackwood camp",
        "blackwood den", "cliffspring falls", "cliffspring hollow",
        "cliffspring river", "grove of the ancients", "mist's edge",
        "remtravel's excavation", "ruins of mathystra", "the long wash",
        "the master's glaive", "tower of althalaxx", "twilight shore",
        "twilight vale", "wildbend river",
    },
    ["ashenvale"] = {
        "astranaar", "splintertree post", "zoram'gar outpost",
        "the zoram strand", "maestra's post", "raynewood retreat",
        "silverwind refuge", "forest song", "satyrnaar", "bathran's haunt",
        "bough shadow", "demon fall canyon", "demon fall ridge",
        "fallen sky lake", "felfire hill", "fire scar shrine",
        "greenpaw village", "iris lake", "lake falathim", "mystral lake",
        "night run", "ruins of ordil'aran", "ruins of stardust",
        "silverwing outpost", "the howling vale", "the shrine of aessina",
        "thistlefur village", "warsong lumber camp", "xavian",
    },
    ["felwood"] = {
        "emerald sanctuary", "bloodvenom falls", "bloodvenom post",
        "bloodvenom river", "deadwood village", "felpaw village",
        "irontree cavern", "irontree woods", "jadefire glen", "jadefire run",
        "jaedenar", "morlos'aran", "ruins of constellas", "shadowhold",
        "shatter scar vale", "talonbranch glade", "timbermaw hold",
    },
    ["winterspring"] = {
        "everlook", "darkwhisper gorge", "frostfire hot springs",
        "frostsaber rock", "frostwhisper gorge", "hidden grove",
        "ice thistle hills", "lake kel'theril", "mazthoril",
        "owl wing thicket", "ruins of kel'theril", "starfall village",
        "timbermaw post", "winterfall village",
    },
    ["moonglade"] = {
        "nighthaven", "lake elune'ara", "shrine of remulos",
        "stormrage barrow dens",
    },
    ["mount hyjal"] = {
        "cradle of tranquility", "dae'gun", "elderwild", "felblood scar",
        "malorne's retreat", "mourning's rest", "nordrassil",
        "shrine of aviana", "summit of eternity", "tainted foothills",
    },
    ["azshara"] = {
        "bay of storms", "bear's head", "bitter reaches", "forlorn ridge",
        "haldarr encampment", "jagged reef", "lake mennar", "legash encampment",
        "ravencrest monument", "ruins of arkkoran", "ruins of eldarath",
        "scalebeard's cave", "shadowsong shrine", "southridge beach",
        "talrendis point", "temple of arkkoran", "temple of zin-malor",
        "thalassian base camp", "the shattered strand", "timbermaw camp",
        "ursolan", "valormok",
    },
    ["stonetalon mountains"] = {
        "sun rock retreat", "stonetalon peak", "boulderslide cavern",
        "boulderslide ravine", "cragpool lake", "greatwood vale",
        "grimtotem post", "malaka'jin", "mirkfallon lake", "sishir canyon",
        "the charred vale", "the talon den", "webwinder path",
        "windshear crag", "windshear mine",
    },
    ["durotar"] = {
        "razor hill", "sen'jin village", "valley of trials",
        "burning blade coven", "deadeye shore", "drygulch ravine",
        "echo isles", "kolkar crag", "razorwind canyon", "rocktusk farm",
        "scuttle coast", "skull rock", "southfury river", "thunder ridge",
        "tiragarde keep", "tor'kren farm",
    },
    ["the barrens"] = {
        "ratchet", "the crossroads", "crossroads", "camp taurajo",
        "agama'gor", "bael modan", "bael'dun keep", "blackthorn ridge",
        "boulder lode mine", "brambleblade ravine", "dreadmist den",
        "dreadmist peak", "far watch post", "field of giants", "fray island",
        "gold road", "grol'dom farm", "honor's stand", "lushwater oasis",
        "mor'shan base camp", "northwatch hold", "raptor grounds",
        "razormane grounds", "southern barrens", "southern gold road",
        "the dry hills", "the forgotten pools", "the merchant coast",
        "the mor'shan rampart", "the sludge fen", "the stagnant oasis",
        "thorn hill", "tidus stair",
    },
    ["mulgore"] = {
        "bloodhoof village", "camp narache", "bael'dun digsite",
        "palemane rock", "ravaged caravan", "red cloud mesa", "red rocks",
        "stonebull lake", "the golden plains", "the rolling plains",
        "the venture co. mine", "thunderhorn water well",
        "wildmane water well", "windfury ridge", "winterhoof water well",
    },
    ["shen'dralas"] = {
        "bristleback retreat", "evenshade's overlook", "forlorn gardens",
        "magram front", "outcast hideaway",
    },
    ["desolace"] = {
        "nijel's point", "shadowprey village", "ethel rethor", "gelkis village",
        "ghost walker post", "kodo graveyard", "kolkar village", "kormek's hut",
        "magram village", "mannoroc coven", "ranazjar isle", "sargeron",
        "sar'theris strand", "scrabblescrew's camp", "shadowbreak ravine",
        "shok'thokar", "tethris aran", "thunder axe fortress",
        "valley of bones", "valley of spears",
    },
    ["dustwallow marsh"] = {
        "theramore isle", "theramore", "brackenwall village", "alcaz island",
        "beeble's wreck", "blackhoof village", "bloodfen burrow", "bluefen",
        "darkmist cavern", "dreadmurk shore", "lost point", "north point tower",
        "sentry point", "shady rest inn", "stonemaul ruins", "swamplight manor",
        "tabetha's farm", "the den of flame", "the quagmire", "the wyrmbog",
        "tidefury cove", "witch hill",
    },
    ["thousand needles"] = {
        "freewind post", "camp e'thok", "darkcloud pinnacle", "highperch",
        "mirage raceway", "rustmaul dig site", "splithoof crag",
        "splithoof hold", "tahonda ruins", "the great lift",
        "the screeching canyon", "the shimmering flats", "weazel's crater",
        "whitereach post", "windbreak canyon",
    },
    ["feralas"] = {
        "feathermoon stronghold", "camp mojache", "camp ataya", "dream bough",
        "eldre'thalas", "feral scar vale", "frayfeather highlands",
        "gordunni outpost", "grimtotem compound", "high wilderness",
        "isle of dread", "jademir lake", "lariss pavilion", "lower wilds",
        "oneiros", "rage scar hold", "ruins of isildien", "ruins of ravenwind",
        "sardor isle", "the forgotten coast", "the twin colossals",
        "the writhing deep", "verdantis river", "woodpaw hills", "woodpaw lair",
    },
    ["tanaris"] = {
        "gadgetzan", "steamwheedle port", "abyssal sands", "broken pillar",
        "caverns of time", "dunemaul compound", "eastmoon ruins",
        "land's end beach", "lost rigger cove", "noonshade ruins",
        "sandsorrow watch", "southbreak shore", "southmoon ruins",
        "the gaping chasm", "the noxious lair", "thistleshrub valley",
        "ulan's camp", "valley of the watchers", "waterspring field",
        "zalashji's den",
    },
    ["un'goro crater"] = {
        "marshal's refuge", "fire plume ridge", "fungal rock",
        "golakka hot springs", "ironstone plateau", "lakkari tar pits",
        "terror run", "the marshlands", "the slithering scar",
    },
    ["silithus"] = {
        "cenarion hold", "bronzebeard encampment", "hive'ashi", "hive'regal",
        "hive'zora", "ortell's hideout", "southwind village", "staghelm point",
        "the crystal vale", "the scarab dais", "the scarab wall",
        "twilight base camp", "twilight outpost", "twilight post",
        "valor's rest",
    },

    -- WoW: Forever: Zephras Isle
    ["zephras isle"] = {
        "valanaar", "valanaar skydocks", "zephras harbor", "falaath village",
        "shen'dar village", "thendal village", "bandit hideout",
        "east pylon watchtower", "west pylon watchtower", "fairweather stables",
        "gustberry lowlands", "nightclaw cavern", "overlook standing stones",
        "rise of spirits", "rohashi spires", "ruins of ban'aethal",
        "sanctum of storms", "shadowgale forest", "shen'dar highlands",
        "shriekling den", "shrine of akir", "skywall", "thendal cave",
        "thendal grove", "thendal standing stones", "windfield orchard",
        "windsong lake", "windsong standing stones",
    },
}

-- Cross-zone / ocean / ambiguous names that must not be auto-learned to a single zone
local IGNORED_SUBZONES = {
    ["the great sea"] = true,
    ["great sea"] = true,
    ["the veiled sea"] = true,
    ["veiled sea"] = true,
    ["the forbidding sea"] = true,
    ["forbidding sea"] = true,
    ["twisting nether"] = true,
    ["moonwell"] = true,
    ["the moonwell"] = true,
}

local function TrimLower(str)
    if ns.IsSecret(str) or not str or type(str) ~= "string" then
        return nil
    end
    -- Normalize smart/curly apostrophes to ASCII apostrophe and collapse whitespace
    local s = str:gsub("\226\128\153", "'"):gsub("\226\128\152", "'")
    s = s:match("^%s*(.-)%s*$")
    if not s or s == "" then
        return nil
    end
    s = s:gsub("%s+", " ")
    return string.lower(s)
end

-- Loose normalization key: strip leading "the " and apostrophes for tolerant matching
local function NormalizeLoose(key)
    local s = key:gsub("^the%s+", ""):gsub("'", "")
    return s
end

-- Flatten naming aliases, dungeons, and subzones into ZONE_ALIASES + NORMALIZED_INDEX
local ZONE_ALIASES = {}
local DUPLICATE_ALIASES = {}
local NORMALIZED_INDEX = {}

local function IndexLoose(rawKey, canonical)
    local loose = NormalizeLoose(rawKey)
    if loose == "" then
        return
    end
    local existing = NORMALIZED_INDEX[loose]
    if existing == nil then
        NORMALIZED_INDEX[loose] = canonical
    elseif existing ~= canonical then
        -- Ambiguous under loose normalization; do not guess
        NORMALIZED_INDEX[loose] = false
    end
end

local function RegisterAlias(aliasKey, canonical)
    local existing = ZONE_ALIASES[aliasKey]
    if existing ~= nil then
        if existing ~= canonical then
            table.insert(DUPLICATE_ALIASES, { alias = aliasKey, first = existing, second = canonical })
        end
        return
    end
    ZONE_ALIASES[aliasKey] = canonical
    IndexLoose(aliasKey, canonical)
end

for zone in pairs(ZONE_CONTINENT) do
    IndexLoose(zone, zone)
end

for alias, target in pairs(NAMING_ALIASES) do
    RegisterAlias(alias, target)
end

for parentZone, list in pairs(DUNGEONS_BY_ZONE) do
    for i = 1, #list do
        RegisterAlias(list[i], parentZone)
    end
end

for parentZone, list in pairs(SUBZONES_BY_ZONE) do
    for i = 1, #list do
        RegisterAlias(list[i], parentZone)
    end
end

-- Runtime-learned subzones (hydrated from MansaberToolsDB.lfg.learnedZones + live client events)
local LEARNED_ZONES = {}
local LEARNED_LOOSE = {}

-- Undirected adjacency edges (added symmetrically below)
local EDGES = {
    -- Eastern Kingdoms
    { "stormwind city", "elwynn forest" },
    { "stormwind city", "ironforge" }, -- Deeprun Tram (fast link)
    { "stormwind city", "deeprun tram" },
    { "ironforge", "deeprun tram" },
    { "elwynn forest", "westfall" },
    { "elwynn forest", "redridge mountains" },
    { "elwynn forest", "duskwood" },
    { "westfall", "duskwood" },
    { "duskwood", "redridge mountains" },
    { "duskwood", "stranglethorn vale" },
    { "duskwood", "deadwind pass" },
    { "deadwind pass", "swamp of sorrows" },
    { "swamp of sorrows", "blasted lands" },
    { "swamp of sorrows", "riverglades" },
    { "redridge mountains", "burning steppes" },
    { "redridge mountains", "swamp of sorrows" },
    { "redridge mountains", "riverglades" },
    { "burning steppes", "blackrock mountain" },
    { "burning steppes", "riverglades" },
    { "searing gorge", "blackrock mountain" },
    { "searing gorge", "badlands" },
    { "searing gorge", "loch modan" },
    { "badlands", "loch modan" },
    { "badlands", "riverglades" },
    { "loch modan", "dun morogh" },
    { "loch modan", "wetlands" },
    { "dun morogh", "ironforge" },
    { "dun morogh", "wetlands" },
    { "wetlands", "arathi highlands" },
    { "arathi highlands", "hillsbrad foothills" },
    { "arathi highlands", "the hinterlands" },
    { "hillsbrad foothills", "alterac mountains" },
    { "hillsbrad foothills", "silverpine forest" },
    { "hillsbrad foothills", "the hinterlands" },
    { "alterac mountains", "western plaguelands" },
    { "alterac mountains", "silverpine forest" },
    { "silverpine forest", "tirisfal glades" },
    { "tirisfal glades", "undercity" },
    { "tirisfal glades", "western plaguelands" },
    { "western plaguelands", "eastern plaguelands" },
    { "western plaguelands", "the hinterlands" },

    -- Kalimdor
    { "darnassus", "teldrassil" },
    { "teldrassil", "darkshore" },
    { "darkshore", "ashenvale" },
    { "darkshore", "felwood" },
    { "ashenvale", "felwood" },
    { "ashenvale", "azshara" },
    { "ashenvale", "stonetalon mountains" },
    { "ashenvale", "the barrens" },
    { "ashenvale", "mount hyjal" },
    { "felwood", "winterspring" },
    { "felwood", "moonglade" },
    { "felwood", "mount hyjal" },
    { "winterspring", "moonglade" },
    { "winterspring", "mount hyjal" },
    { "azshara", "orgrimmar" },
    { "azshara", "mount hyjal" },
    { "durotar", "orgrimmar" },
    { "durotar", "the barrens" },
    { "the barrens", "stonetalon mountains" },
    { "the barrens", "mulgore" },
    { "the barrens", "dustwallow marsh" },
    { "the barrens", "thousand needles" },
    { "mulgore", "thunder bluff" },
    { "mulgore", "shen'dralas" },
    { "stonetalon mountains", "desolace" },
    { "desolace", "shen'dralas" },
    { "desolace", "feralas" },
    { "shen'dralas", "feralas" },
    { "feralas", "thousand needles" },
    { "thousand needles", "tanaris" },
    { "tanaris", "un'goro crater" },
    { "un'goro crater", "silithus" },
}

local ADJ = {}
for i = 1, #EDGES do
    local a, b = EDGES[i][1], EDGES[i][2]
    if not ADJ[a] then ADJ[a] = {} end
    if not ADJ[b] then ADJ[b] = {} end
    table.insert(ADJ[a], b)
    table.insert(ADJ[b], a)
end

-- Curated quick-pick list of WoW: Forever & Classic dungeons + key zones
Zones.DUNGEONS = {
    -- Forever & Classic Dungeons (Eastern Kingdoms)
    "Hall of Thanes",
    "The Deadmines",
    "The Stockade",
    "Ruins of Lordaeron",
    "Shadowfang Keep",
    "Gnomeregan",
    "Excavation Site",
    "City of Dalaran",
    "Scarlet Monastery",
    "The Drowned City",
    "Uldaman",
    "Krol'dok Stronghold",
    "Sunken Temple",
    "Blackrock Depths",
    "Blackrock Spire",
    "Scholomance",
    "Stratholme",
    "Molten Core",
    "Blackwing Lair",
    "Zul'Gurub",
    "Naxxramas",
    -- Forever & Classic Dungeons (Kalimdor)
    "Ragefire Chasm",
    "Wailing Caverns",
    "Blackfathom Deeps",
    "Razorfen Kraul",
    "Razorfen Downs",
    "Zul'Farrak",
    "Maraudon",
    "Alcaz Prison",
    "Dire Maul",
    "Blackmaw Hold",
    "Shaper's Terrace",
    "Barrow Deeps",
    "Onyxia's Lair",
    "Hyjal Summit",
    "Temple of Ahn'Qiraj",
}

Zones.QUICK_PICKS = {}
for _, name in ipairs(Zones.DUNGEONS) do table.insert(Zones.QUICK_PICKS,name) end
-- Major hubs and outdoor zones
for _, name in ipairs({
    "Stormwind City",
    "Ironforge",
    "Orgrimmar",
    "Undercity",
    "Thunder Bluff",
    "Darnassus",
    "Riverglades",
    "Shen'dralas",
    "Mount Hyjal",
    "Blackrock Mountain",
    "Stranglethorn Vale",
    "Dustwallow Marsh",
    "Tanaris",
    "Eastern Plaguelands",
    "Silithus",
}) do table.insert(Zones.QUICK_PICKS,name) end

local function LookupKey(key)
    local cont = ZONE_CONTINENT[key]
    if cont then
        return key, cont
    end

    local alias = ZONE_ALIASES[key]
    if alias and ZONE_CONTINENT[alias] then
        return alias, ZONE_CONTINENT[alias]
    end

    if LEARNED_ZONES[key] == false then return nil, nil end
    local learned = LEARNED_ZONES[key]
    if learned and ZONE_CONTINENT[learned] then
        return learned, ZONE_CONTINENT[learned]
    end

    local loose = NormalizeLoose(key)
    local looseTarget = NORMALIZED_INDEX[loose]
    if type(looseTarget) == "string" and ZONE_CONTINENT[looseTarget] then
        return looseTarget, ZONE_CONTINENT[looseTarget]
    end

    local learnedLoose = LEARNED_LOOSE[loose]
    if type(learnedLoose) == "string" and ZONE_CONTINENT[learnedLoose] then
        return learnedLoose, ZONE_CONTINENT[learnedLoose]
    end

    return nil, nil
end

function Zones:ResolveZone(rawZone)
    local key = TrimLower(rawZone)
    if not key then
        return nil, nil
    end

    local canonical, continent = LookupKey(key)
    if continent then
        return canonical, continent
    end

    if LEARNED_ZONES[key] == false then return key, nil end

    -- Handle winged / parenthetical / colon-qualified names:
    -- e.g. "Scarlet Monastery - Library", "Dire Maul (East)", "Excavation Site: Wetlands"
    local prefix = key:match("^(.-)%s+%-%s+.+$")
        or key:match("^(.-)%s*:%s*.+$")
        or key:match("^(.-)%s*%(.-%)%s*$")
    if prefix then
        prefix = TrimLower(prefix)
        if prefix then
            canonical, continent = LookupKey(prefix)
            if continent then
                return canonical, continent
            end
        end
    end

    return ZONE_ALIASES[key] or key, nil
end

function Zones:LearnSubzone(rawSubzone, rawParentZone, persist)
    local subKey = TrimLower(rawSubzone)
    local parentKey = TrimLower(rawParentZone)
    if not subKey or not parentKey or subKey == parentKey then
        return false, nil
    end
    if IGNORED_SUBZONES[subKey] then
        return false, nil
    end
    -- Don't override curated static zones/aliases
    if ZONE_CONTINENT[subKey] or ZONE_ALIASES[subKey] then
        return false, ZONE_CONTINENT[subKey] and subKey or ZONE_ALIASES[subKey]
    end

    local curated = NORMALIZED_INDEX[NormalizeLoose(subKey)]
    if curated then return false, curated end
    local canonical, cont = self:ResolveZone(parentKey)
    if not canonical or not cont or cont == CONTINENT_BG then
        return false, nil
    end

    if LEARNED_ZONES[subKey] == canonical or LEARNED_ZONES[subKey] == false then
        -- A direct sighting can confirm an earlier transient map discovery.
        if persist ~= false and ns.lfg and type(ns.lfg.learnedZones) == "table" then
            ns.lfg.learnedZones[subKey] = LEARNED_ZONES[subKey]
        end
        return false, LEARNED_ZONES[subKey] or nil
    end
    if LEARNED_ZONES[subKey] then canonical = false end
    LEARNED_ZONES[subKey] = canonical
    local loose = NormalizeLoose(subKey)
    if loose ~= "" then
        if LEARNED_LOOSE[loose] == nil then
            LEARNED_LOOSE[loose] = canonical
        elseif LEARNED_LOOSE[loose] ~= canonical then
            LEARNED_LOOSE[loose] = false
        end
    end

    if (persist ~= false or canonical == false) and ns.lfg then
        if type(ns.lfg.learnedZones) ~= "table" then
            ns.lfg.learnedZones = {}
        end
        ns.lfg.learnedZones[subKey] = canonical
    end
    ns:Emit("ZONE_MAPPING_CHANGED")
    return true, canonical
end

function Zones:FindHops(zoneA, zoneB)
    if zoneA == zoneB then
        return 0
    end
    if not ADJ[zoneA] or not ADJ[zoneB] then
        return nil
    end

    local visited = { [zoneA] = 0 }
    local queue = { zoneA }
    local head = 1

    while head <= #queue do
        local curr = queue[head]
        head = head + 1
        local dist = visited[curr]
        local neighbors = ADJ[curr]
        if neighbors then
            for i = 1, #neighbors do
                local nxt = neighbors[i]
                if nxt == zoneB then
                    return dist + 1
                end
                if visited[nxt] == nil then
                    visited[nxt] = dist + 1
                    queue[#queue + 1] = nxt
                end
            end
        end
    end

    return nil
end

--[[
    Compare candidate's world zone against reference zone (usually your current zone).
    Returns:
      {
          status = "same" | "same_continent" | "different_continent" | "unknown",
          hops = number | nil,
          candidateZone = canonicalString | nil,
          myZone = canonicalString | nil,
          candidateContinent = string | nil,
          myContinent = string | nil,
      }
]]
function Zones:GetProximity(candidateRawZone, myRawZone)
    local candZone, candCont = self:ResolveZone(candidateRawZone)
    local myZone, myCont = self:ResolveZone(myRawZone)

    if not candZone or not myZone then
        return {
            status = "unknown",
            hops = nil,
            candidateZone = candZone,
            myZone = myZone,
            candidateContinent = candCont,
            myContinent = myCont,
        }
    end

    if candZone == myZone then
        return {
            status = "same",
            hops = 0,
            candidateZone = candZone,
            myZone = myZone,
            candidateContinent = candCont,
            myContinent = myCont,
        }
    end

    if not candCont or not myCont then
        return {
            status = "unknown",
            hops = nil,
            candidateZone = candZone,
            myZone = myZone,
            candidateContinent = candCont,
            myContinent = myCont,
        }
    end

    if candCont ~= myCont or candCont == CONTINENT_BG then
        return {
            status = "different_continent",
            hops = nil,
            candidateZone = candZone,
            myZone = myZone,
            candidateContinent = candCont,
            myContinent = myCont,
        }
    end

    local hops = self:FindHops(candZone, myZone)
    return {
        status = hops and "same_continent" or "unknown",
        hops = hops,
        candidateZone = candZone,
        myZone = myZone,
        candidateContinent = candCont,
        myContinent = myCont,
    }
end

-- Discover any additional child/micro/dungeon map names exposed by the live client's C_Map tree
local function DiscoverFromCMap()
    if not (C_Map and C_Map.GetMapInfo and C_Map.GetMapChildrenInfo) then
        return
    end
    local rootID = C_Map.GetFallbackWorldMapID and C_Map.GetFallbackWorldMapID()
    if ns.IsSecret(rootID) then return end
    rootID = rootID or 947
    local ok, children = pcall(C_Map.GetMapChildrenInfo, rootID, nil, true)
    if not ok or ns.IsSecret(children) or type(children) ~= "table" then
        return
    end

    local byID = {}
    for i = 1, #children do
        local info = children[i]
        if not ns.IsSecret(info) and info and not ns.IsSecret(info.mapID) and info.mapID then
            byID[info.mapID] = info
        end
    end

    for i = 1, #children do
        local info = children[i]
        local name = not ns.IsSecret(info) and info and ns.SafeString(info.name)
        if name and name ~= "" then
            local sub = TrimLower(name)
            if sub and not ZONE_CONTINENT[sub] and not ZONE_ALIASES[sub] then
                -- Walk parentMapID chain until we hit a known canonical zone
                local pid = info.parentMapID
                local depth = 0
                while not ns.IsSecret(pid) and pid and pid > 0 and depth < 8 do
                    depth = depth + 1
                    local pinfo = byID[pid]
                    if not pinfo then
                        local okP, fetched = pcall(C_Map.GetMapInfo, pid)
                        if okP and not ns.IsSecret(fetched) then pinfo = fetched end
                    end
                    if ns.IsSecret(pinfo) or not pinfo then
                        break
                    end
                    local pname = ns.SafeString(pinfo.name)
                    if pname and pname ~= "" then
                        local pCanonical, pCont = Zones:ResolveZone(pname)
                        if pCont and pCont ~= CONTINENT_BG then
                            Zones:LearnSubzone(name, pCanonical, false)
                            break
                        end
                    end
                    pid = pinfo.parentMapID
                end
            end
        end
    end
end

local function LearnCurrentPlayerSubzone()
    if not (GetSubZoneText and GetRealZoneText) then
        return
    end
    local sub = ns.SafeString(GetSubZoneText())
    local real = ns.SafeString(GetRealZoneText())
    if sub and real then
        Zones:LearnSubzone(sub, real, true)
    end
end

local frame = CreateFrame and CreateFrame("Frame") or nil
if frame then
    frame:RegisterEvent("ZONE_CHANGED")
    frame:RegisterEvent("ZONE_CHANGED_INDOORS")
    frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:SetScript("OnEvent", function()
        if ns.db and not ns.conflict and ns.Enabled("lfg") then
            LearnCurrentPlayerSubzone()
        end
    end)
end

if ns.On then
    ns:On("DB_READY", function()
        local saved = (ns.lfg and ns.lfg.learnedZones)
            or (ns.db and ns.db.lfg and ns.db.lfg.learnedZones)
        if type(saved) == "table" then
            for sub, parent in pairs(saved) do
                if parent == false then
                    LEARNED_ZONES[sub], LEARNED_LOOSE[NormalizeLoose(sub)] = false, false
                else
                    Zones:LearnSubzone(sub, parent, false)
                end
            end
        end
    end)
    ns:On("ADDON_READY", function()
        DiscoverFromCMap()
        LearnCurrentPlayerSubzone()
    end)
end

-- Exposed for unit tests and data-integrity checks
Zones._ZONE_CONTINENT = ZONE_CONTINENT
Zones._ZONE_ALIASES = ZONE_ALIASES
Zones._EDGES = EDGES
Zones._ADJ = ADJ
Zones._SUBZONES_BY_ZONE = SUBZONES_BY_ZONE
Zones._DUNGEONS_BY_ZONE = DUNGEONS_BY_ZONE
Zones._duplicateAliases = DUPLICATE_ALIASES
Zones._DiscoverFromCMap = DiscoverFromCMap
