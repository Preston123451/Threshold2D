extends Node
## Game data (levels, items, entities, tapes, ranks), the career save, settings, and the
## current deployment ("run").

const VERSION := "1.2.0"
const SAVE_PATH := "user://threshold_save.json"
const BACKUP_PATH := "user://threshold_save.bak.json"
const TEST_SAVE := "user://TEST_ONLY_save.json"
const TEST_BACKUP := "user://TEST_ONLY_save.bak.json"
const SETTINGS_PATH := "user://settings.json"
const T := 16

# tile types
const FLOOR := 0
const WALL := 1
const LOW := 2      # desks, cars, partitions: block walking, not light
const HIGH := 3     # shelving, server racks: block walking and light
const WATER := 4    # slows you down, splashes (Hounds hear it)
const HOLE := 5     # fall through to the next level
const VOID := 6     # the sea / nothing: blocks walking, not light
const GLASS := 7    # blocks walking, not light
const DEEP := 8     # deep pool water: very slow

# ------------------------------------------------------------------ levels
## Levels go in this order. "secret" levels are reached another way.
const LEVELS := [
	{"key": "l0", "num": "0", "name": "The Yellow Rooms", "gen": "rooms", "w": 84, "h": 84, "pay": 40,
		"amb": 0.07, "fix": 0.95, "dark": Color(0.05, 0.045, 0.01), "tint": Color(1.0, 0.95, 0.6),
		"ents": {"stalker": 2, "smiler": 1, "faceling": 1, "crawler": 1, "watcher": 1, "wanderer": 1},
		"blurb": "The endless maze. Mono-yellow wallpaper, moist carpet, the hum.", "sound": "hum", "phone": true},
	{"key": "l1", "num": "1", "name": "The Warehouse", "gen": "warehouse", "w": 90, "h": 80, "pay": 60,
		"amb": 0.05, "fix": 0.85, "dark": Color(0.02, 0.03, 0.04), "tint": Color(0.8, 0.9, 1.0),
		"ents": {"hound": 2, "stalker": 1, "smiler": 1, "lurker": 1, "crate_mimic": 2, "wanderer": 1},
		"blurb": "Cold concrete. Storage aisles, container yards, puddles.", "sound": "drip", "phone": true},
	{"key": "l2", "num": "2", "name": "Pipe Tunnels", "gen": "tunnels", "w": 80, "h": 80, "pay": 80,
		"amb": 0.03, "fix": 0.7, "dark": Color(0.05, 0.02, 0.01), "tint": Color(1.0, 0.7, 0.45),
		"ents": {"hound": 2, "flicker": 1, "smiler": 2, "crawler": 1, "watcher": 1},
		"blurb": "Cramped and hot. Steam vents. Holes in the floor go down.", "sound": "pipes", "phone": true},
	{"key": "l3", "num": "3", "name": "Parking Deep", "gen": "garage", "w": 96, "h": 84, "pay": 100,
		"amb": 0.04, "fix": 0.8, "dark": Color(0.04, 0.03, 0.0), "tint": Color(1.0, 0.75, 0.35),
		"ents": {"hound": 3, "stalker": 1, "player_mimic": 1, "lurker": 1, "flicker": 1, "wanderer": 1},
		"blurb": "An endless garage. Sodium lights, abandoned cars. Don't set off an alarm.", "sound": "garage", "phone": true},
	{"key": "l4", "num": "4", "name": "Hotel Vacancy", "gen": "hotel", "w": 88, "h": 88, "pay": 125,
		"amb": 0.04, "fix": 0.75, "dark": Color(0.05, 0.0, 0.01), "tint": Color(1.0, 0.65, 0.5),
		"ents": {"party": 2, "stalker": 1, "smiler": 1, "faceling": 2, "watcher": 1, "wanderer_mimic": 1},
		"blurb": "Red-and-gold corridors, dark rooms, a grand lobby. Not every door leads to a room.", "sound": "hotel", "phone": true},
	{"key": "l5", "num": "5", "name": "Static Office", "gen": "office", "w": 90, "h": 80, "pay": 150,
		"amb": 0.05, "fix": 0.9, "dark": Color(0.02, 0.04, 0.03), "tint": Color(0.85, 1.0, 0.9),
		"ents": {"camera_man": 1, "stalker": 2, "lurker": 1, "player_mimic": 1, "flicker": 1, "crawler": 1, "wanderer": 1},
		"blurb": "An endless open-plan office. CRT monitors hum. Hide under the desks.", "sound": "office", "phone": true},
	{"key": "l6", "num": "6", "name": "Closing Time", "gen": "mall", "w": 100, "h": 80, "pay": 180,
		"amb": 0.05, "fix": 0.85, "dark": Color(0.03, 0.02, 0.05), "tint": Color(0.95, 0.85, 1.0),
		"ents": {"mannequin": 5, "party": 1, "smiler": 1, "hound": 2, "wanderer_mimic": 1, "wanderer": 1},
		"blurb": "A dead two-storey mall. Muzak, fountains, mannequins in every window.", "sound": "muzak", "phone": true},
	{"key": "l7", "num": "7", "name": "Blue Hour", "gen": "school", "w": 92, "h": 84, "pay": 210,
		"amb": 0.09, "fix": 0.75, "dark": Color(0.0, 0.03, 0.09), "tint": Color(0.6, 0.75, 1.0),
		"ents": {"monitor": 2, "faceling": 2, "stalker": 1, "camera_man": 1, "watcher": 1},
		"blurb": "A school at dusk. Lockers, chalkboards. The Hall Monitor is always on duty.", "sound": "school", "phone": true},
	{"key": "l8", "num": "8", "name": "Research Facility", "gen": "facility", "w": 92, "h": 88, "pay": 250,
		"amb": 0.03, "fix": 0.85, "dark": Color(0.0, 0.04, 0.04), "tint": Color(0.75, 1.0, 1.0),
		"ents": {"specimen": 3, "flicker": 1, "lurker": 1, "camera_man": 1, "player_mimic": 1, "hound": 1},
		"blurb": "TRC's own abandoned site. The containment cells aren't all empty.", "sound": "lab", "phone": true},
	{"key": "l9", "num": "9", "name": "The Poolrooms", "gen": "pool", "w": 90, "h": 90, "pay": 280,
		"amb": 0.62, "fix": 0.6, "dark": Color(0.04, 0.08, 0.1), "tint": Color(0.8, 1.0, 1.0),
		"ents": {},
		"blurb": "White tile, warm water, skylights. Nothing hunts you here.", "sound": "pool", "phone": true},
	{"key": "run", "num": "!", "name": "Run", "gen": "run", "w": 320, "h": 13, "pay": 400,
		"amb": 0.02, "fix": 0.8, "dark": Color(0.08, 0.0, 0.0), "tint": Color(1.0, 0.25, 0.2),
		"ents": {"hollow": 1},
		"blurb": "One long red corridor. Something is chasing you. RUN.", "sound": "run", "phone": false},
	{"key": "end", "num": "∞", "name": "THE THRESHOLD", "gen": "threshold", "w": 44, "h": 150, "pay": 600,
		"amb": 0.95, "fix": 0.0, "dark": Color(0.2, 0.05, 0.08), "tint": Color(1.0, 0.75, 0.55),
		"ents": {},
		"blurb": "A causeway across a sunset sea. At the end, the Door.", "sound": "end", "phone": false},
	# ---- secret / special (not in the normal order)
	{"key": "drained", "num": "?", "name": "Drained", "gen": "drained", "w": 60, "h": 56, "pay": 500,
		"amb": 0.04, "fix": 0.6, "dark": Color(0.02, 0.05, 0.06), "tint": Color(0.7, 0.95, 1.0),
		"ents": {},
		"blurb": "Under the Grand Natatorium. The deep end is not empty.", "sound": "drained", "phone": false},
	{"key": "home", "num": "", "name": "Your Apartment", "gen": "home", "w": 34, "h": 24, "pay": 0,
		"amb": 0.03, "fix": 0.5, "dark": Color(0.01, 0.01, 0.04), "tint": Color(0.7, 0.75, 1.0),
		"ents": {"nightmare": 1},
		"blurb": "3:12 AM. Something followed you home.", "sound": "home", "phone": false},
	{"key": "dark", "num": "6", "name": "Lights Out", "gen": "lightsout", "w": 78, "h": 78, "pay": 160,
		"amb": 0.0, "fix": 0.0, "dark": Color(0.0, 0.0, 0.0), "tint": Color(1, 1, 1),
		"ents": {"smiler": 4, "specimen": 2, "flicker": 1, "crawler": 1},
		"blurb": "There are no lights here. There never were. Watch your battery.", "sound": "wind", "phone": true},
	{"key": "kitty", "num": "974", "name": "Kitty", "gen": "kitty", "w": 60, "h": 50, "pay": 60,
		"amb": 0.75, "fix": 0.6, "dark": Color(0.2, 0.08, 0.15), "tint": Color(1.0, 0.85, 0.95),
		"ents": {"kitten": 8},
		"blurb": "Pastel walls. Soft carpet. Cats. You're safe here. Probably.", "sound": "end", "phone": true},
]
const ORDER := 12          # LEVELS[0..11] are the normal descent
const L_POOL := 9
const L_RUN := 10
const L_END := 11
const L_DRAINED := 12
const L_HOME := 13
const L_DARK := 14
const L_KITTY := 15

# ------------------------------------------------------------------ entities
const ENTS := {
	"stalker": {"name": "Stalker", "pay": 40, "col": Color("2a2620"),
		"info": "A tall, thin silhouette. It only moves while nobody can see it.", "tip": "Keep it in your light. Back away slowly."},
	"smiler": {"name": "Smiler", "pay": 50, "col": Color("f4f0c8"),
		"info": "A grin in the dark that drifts through walls.", "tip": "Shine your flashlight on it and it backs off. Never let your battery die near one."},
	"hound": {"name": "Hound", "pay": 45, "col": Color("3a3026"),
		"info": "Blind. Hunts by sound, often in packs.", "tip": "Don't sprint, don't splash. Crouch-walk past. Noise Makers lure them away."},
	"lurker": {"name": "Lurker", "pay": 55, "col": Color("15151a"),
		"info": "Stands at the end of the hall. It attacks your mind, not your body.", "tip": "Don't stare. It creeps closer when you look away, so leave the area."},
	"party": {"name": "Party Guest", "pay": 60, "col": Color("e8c860"),
		"info": "So happy to see you! It wants you to stay for the party.", "tip": "Don't let it get close for long. Shove it away (SPACE)."},
	"hollow": {"name": "Hollow", "pay": 150, "col": Color("100808"),
		"info": "The thing in Level !. It never stops.", "tip": "Run. Don't stop. Alcoves won't save you for long."},
	"wanderer": {"name": "Wanderer", "pay": 30, "col": Color("7a6a50"),
		"info": "A friendly survivor with a lantern. Trades supplies for chits.", "tip": "A real Wanderer's lantern lights the room. Its eyes blink."},
	"wanderer_mimic": {"name": "Wanderer Mimic", "pay": 90, "col": Color("7a6a50"),
		"info": "Looks like a Wanderer. Its lantern doesn't light anything, and it never blinks.", "tip": "Check the lantern before you trade."},
	"player_mimic": {"name": "Contractor Mimic", "pay": 90, "col": Color("c8a040"),
		"info": "Wears a TRC jacket. Walks a little too stiffly. No flashlight.", "tip": "Real contractors carry a light and their tag is white. Keep your distance."},
	"crate_mimic": {"name": "Crate Mimic", "pay": 50, "col": Color("8a6a3a"),
		"info": "A supply crate that breathes.", "tip": "Watch a crate for a second before you open it."},
	"door_mimic": {"name": "Door Mimic", "pay": 80, "col": Color("5a4028"),
		"info": "An Exit Door that bites and throws you back a level.", "tip": "Its EXIT sign pulses like a heartbeat. Real signs hold steady."},
	"watcher": {"name": "Ceiling Watcher", "pay": 60, "col": Color("201818"),
		"info": "Hangs in a missing ceiling tile.", "tip": "Look for dark gaps in the ceiling. Don't stand still under them."},
	"camera_man": {"name": "Camera Man", "pay": 120, "col": Color("d0d0d0"),
		"info": "Only shows up through your camcorder. It's filming you too.", "tip": "Raise your camera (RIGHT-CLICK / Q) now and then. It drains your sanity while it's near."},
	"faceling": {"name": "Faceling", "pay": 35, "col": Color("c8b8a8"),
		"info": "A faceless drifter. Harmless.", "tip": "Unless you shine a light in its face for too long."},
	"crawler": {"name": "Carpet Crawler", "pay": 55, "col": Color("8a7a30"),
		"info": "A lump that moves under the floor.", "tip": "Keep moving. It bursts out if you stand still near it."},
	"flicker": {"name": "Flicker", "pay": 75, "col": Color("101010"),
		"info": "The lights die as it gets closer. It only hurts you in the dark.", "tip": "Pin it in your flashlight beam to freeze it."},
	"mannequin": {"name": "Mannequin", "pay": 50, "col": Color("e0d0c0"),
		"info": "Mall mannequins. They move when the lights flicker.", "tip": "Watch the lights. When they stutter, get away from the windows."},
	"monitor": {"name": "Hall Monitor", "pay": 85, "col": Color("3048a0"),
		"info": "Patrols Blue Hour with a flashlight of its own. If it sees you, the bell rings.", "tip": "Stay out of its beam. Hide in a locker (E) if it spots you."},
	"specimen": {"name": "Specimen", "pay": 90, "col": Color("b8c8b0"),
		"info": "Escaped from containment. It's drawn to light.", "tip": "Turn your flashlight OFF (F) when you hear it skittering."},
	"nightmare": {"name": "Nightmare", "pay": 0, "col": Color("080810"),
		"info": "What followed you home.", "tip": "Survive until dawn, or shove it until it breaks. A Dreamcatcher keeps it away."},
	"deep_end": {"name": "The Deep End", "pay": 400, "col": Color("102830"),
		"info": "Something enormous at the bottom of the drained pool.", "tip": "Stun it with your flashlight, then turn on the pumps to refill the pool."},
	"kitten": {"name": "Kitten", "pay": 20, "col": Color("f0c8a0"),
		"info": "A cat. In the Backrooms. It seems happy to see you.", "tip": "Pet it (E). It calms you down."},
	"contractor": {"name": "Lost Contractor", "pay": 0, "col": Color("e0a030"),
		"info": "A TRC contractor who never made it back.", "tip": "Find them, then bring them to an Exit Door or an extraction phone."},
}

# ------------------------------------------------------------------ items
## stack = how many fit in one pack slot
const ITEMS := {
	"almond": {"name": "Almond Water", "price": 15, "rank": 0, "stack": 3, "desc": "+35 sanity, +10 health."},
	"battery": {"name": "Battery", "price": 12, "rank": 0, "stack": 4, "desc": "Refills half your flashlight/camera battery."},
	"medkit": {"name": "Med Kit", "price": 30, "rank": 0, "stack": 2, "desc": "+50 health."},
	"flare": {"name": "Flare", "price": 20, "rank": 0, "stack": 3, "desc": "Lights an area for 30s. Smilers and Flickers hate it."},
	"glowstick": {"name": "Glowstick", "price": 8, "rank": 0, "stack": 5, "desc": "Drop it to mark your way. Glows green until you leave the level."},
	"flashbulb": {"name": "Flashbulb", "price": 35, "rank": 1, "stack": 2, "desc": "A blinding camera flash. Stuns most things in front of you for a few seconds."},
	"pills": {"name": "Calm Pills", "price": 25, "rank": 1, "stack": 2, "desc": "Your sanity can't drop for 45 seconds."},
	"noise": {"name": "Noise Maker", "price": 25, "rank": 1, "stack": 3, "desc": "Thrown ahead of you. Hounds and the Hall Monitor go check it out."},
	"locator": {"name": "TRC Locator", "price": 45, "rank": 2, "stack": 2, "desc": "Points to the nearest Exit Door for 25s. It can't tell a Door Mimic from a door."},
	"beacon": {"name": "Extraction Beacon", "price": 150, "rank": 2, "stack": 1, "desc": "Call TRC from anywhere. Survive 8 seconds and you're out, with full pay."},
	"noclip": {"name": "Noclip Charge", "price": 110, "rank": 3, "stack": 1, "desc": "Phase through the floor to the next level, right now."},
	"golden": {"name": "Golden Almond Water", "price": 220, "rank": 4, "stack": 1, "desc": "Full health and sanity. If you'd die while carrying it, it saves you."},
	"dreamcatcher": {"name": "Dreamcatcher", "price": 70, "rank": 1, "stack": 1, "desc": "Hang it at home (it works from storage): the next Nightmare can't find you."},
}
const SHOP_ORDER := ["almond", "battery", "medkit", "glowstick", "flare", "flashbulb", "pills", "noise", "dreamcatcher", "locator", "beacon", "noclip", "golden"]

## Permanent gear. cost[i] = price of tier i+1; rank[i] = rank needed.
const GEAR := {
	"flash": {"name": "Flashlight", "tiers": ["Standard", "Pro Flashlight", "Floodlight", "Searchlight"], "cost": [120, 320, 700], "rank": [1, 2, 4],
		"desc": "Longer, wider beam."},
	"cell": {"name": "Battery Pack", "tiers": ["Stock", "Extended", "Heavy Duty", "Industrial"], "cost": [90, 220, 480], "rank": [0, 1, 3],
		"desc": "+30% battery life per tier."},
	"lens": {"name": "Camcorder Lens", "tiers": ["Stock", "Zoom", "Wide Zoom", "Night Vision"], "cost": [100, 260, 560], "rank": [0, 2, 3],
		"desc": "Film from farther away, and faster. Night Vision films in the dark."},
	"shoes": {"name": "Running Shoes", "tiers": ["Work Boots", "Sneakers", "Trail Runners", "Racing Flats"], "cost": [80, 200, 450], "rank": [0, 1, 3],
		"desc": "More stamina, faster recovery."},
	"vest": {"name": "Padded Vest", "tiers": ["None", "Padded", "Kevlar", "Riot Gear"], "cost": [100, 260, 600], "rank": [0, 2, 4],
		"desc": "+20 max health per tier."},
	"pack": {"name": "Backpack", "tiers": ["Daypack (5)", "Hiker (6)", "Expedition (7)", "Mule (8)"], "cost": [150, 350, 750], "rank": [1, 2, 4],
		"desc": "One more inventory slot per tier."},
	"nerve": {"name": "Steady Nerves", "tiers": ["Rookie", "Calm", "Cold", "Unshakable"], "cost": [120, 300, 650], "rank": [1, 2, 3],
		"desc": "Training: -12% sanity drain per tier."},
}
const GEAR_ORDER := ["flash", "cell", "lens", "shoes", "vest", "pack", "nerve"]

const RANKS := [
	{"name": "Trainee", "xp": 0},
	{"name": "Field Tech", "xp": 150},
	{"name": "Recovery Specialist", "xp": 500},
	{"name": "Senior Specialist", "xp": 1200},
	{"name": "Site Lead", "xp": 2500},
	{"name": "Director", "xp": 999999},   # only by walking through the Door
]

# ------------------------------------------------------------------ tapes (lore)
const TAPES := [
	["ORIENTATION", "Welcome to Threshold Recovery Corp.! You've been selected for a rewarding career in Recovery. Your bodycam is your best friend. If it isn't on tape, it didn't happen, and if it didn't happen, we can't pay you. Smile! ...Not like that."],
	["CONTRACTOR 0019", "Day three. The hum gets louder when I'm alone. I tested it. Walked away from Dale, and it got louder. Walked back, quieter. It's listening for how many of us there are. Dale's been gone an hour now. It's very loud."],
	["INVENTORY 1-A", "Recovered items, aisle 40. A wallet, a wedding ring, a child's shoe. All tagged with TRC recovery labels. The labels are dated 1987. TRC was founded in 1996. Who was tagging things before we existed?"],
	["MAINTENANCE", "The pipes aren't carrying steam. I cut one open. It's Almond Water, flowing UP. Something down here is feeding the levels above. Keeping them alive. Or keeping us alive in them, so we keep walking."],
	["PERMIT", "Found a car down here with a TRC parking permit on the dash. Valid until 2031. It's 2009. The seat was still warm. The radio was playing my voice, saying this exact sentence."],
	["GUEST LEDGER", "Every contractor TRC ever hired is in the hotel ledger. Checked in, never out. I found my own name. Room zero. The front desk bell rang by itself when I read it. I didn't go to the room."],
	["MEMO: FOOTAGE", "INTERNAL. Footage licensing revenue up 340% this quarter. Keep them filming. Bonus structure stays tied to entity footage. Under no circumstances are contractors to be told that the Door is real."],
	["DIRECTOR KADE 1", "Kade here. The Backrooms respond to being watched. Every hour of tape we bring back, it builds another hour of hallway. We aren't mapping this place, people. We're feeding it."],
	["CLASS ROSTER", "Blue Hour, Room 7. Today's lesson: How To Hold A Door Open. Every desk has a TRC lanyard on it. The chalkboard says: THE LONGER YOU FILM, THE LONGER IT STAYS OPEN. Somebody underlined LONGER until the chalk broke."],
	["CONTAINMENT LOG", "Cell 4 was empty until we pointed a camera at it for a week. Now it isn't. The entities aren't from here. They're from the footage. The Camera Man is ours. He was the first contractor. He never stopped filming."],
	["DIRECTOR KADE 2", "I found it. The Door. It's at the end of a causeway, and the sun never finishes setting. Going through ends your contract. TRC can't bill a contractor who leaves. That's why nobody is ever told. I'm going through. Stop filming."],
	["LAST TAPE", "If you're watching this, you got further than me. Don't point the camera at the Door. Don't bring it back for them. Just walk through. It's warm on the other side. It's always been warm. Turn the camera off."],
]

# ------------------------------------------------------------------ contracts
const CONTRACT_KINDS := ["film", "reach", "recover", "survey", "rescue", "tape", "film_many", "salvage"]

# ------------------------------------------------------------------ achievements ("commendations")
const ACH := {
	"first_deploy": ["First Day", "Get deployed into the Backrooms."],
	"first_pay": ["Paycheck", "Extract alive and get paid."],
	"level_5": ["Deep Diver", "Reach Level 5."],
	"poolrooms": ["Calm Waters", "Reach the Poolrooms."],
	"run": ["RUN", "Survive Level !"],
	"threshold": ["Sunset", "Reach THE THRESHOLD."],
	"escape": ["Clock Out", "Walk through the Door."],
	"filmed_door": ["Company Player", "Film the Door for TRC."],
	"drained": ["Below the Natatorium", "Find the secret level."],
	"deep_end": ["Pool Party", "Defeat The Deep End."],
	"film_10": ["Documentarian", "Film 10 different entities."],
	"film_all": ["Complete Archive", "Film every entity."],
	"tapes_all": ["The Whole Story", "Find all 12 VHS tapes."],
	"mimic": ["Not Fooled", "Film a mimic."],
	"rescue": ["No One Left Behind", "Rescue a lost contractor."],
	"nightmare": ["Sleep Is For The Weak", "Survive a Nightmare."],
	"rich": ["Hazard Pay", "Have 2,000 chits at once."],
	"site_lead": ["Site Lead", "Reach the rank of Site Lead."],
	"no_light": ["Dark Adapted", "Finish a level without turning your flashlight on."],
	"lights_out": ["Lights Out", "Noclip into the level with no lights."],
	"kitty": ["Good Kitty", "Find Level 974."],
	"photo": ["Say Cheese", "Take a bodycam photo (F12 / P)."],
	"noclip": ["Clipping", "Noclip through a wall."],
	"night_shift": ["Graveyard Shift", "Reach depth 15 in Night Shift."],
	"hide": ["Hide And Seek", "Lose a chaser by hiding."],
}

# ------------------------------------------------------------------ state
var test_mode := false
var main: Node
var play: Node
var ui: Node
var mode := "title"        # title, hq, play, ...

var settings := {"master": 0.8, "music": 0.6, "sfx": 0.8, "fullscreen": false, "bodycam": true, "filter": true,
	"static": true, "shake": 1.0, "jumpscares": true, "minimap": true, "touch": 0, "mobile": 0, "difficulty": 1, "aim": 0}
var data := {}
var run := {}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--autotest"):
		test_mode = true
	_inputs()
	new_data()


func _inputs() -> void:
	var keys := {
		"sprint": [KEY_SHIFT], "crouch": [KEY_CTRL, KEY_C], "interact": [KEY_E], "light": [KEY_F],
		"film": [KEY_Q], "shove": [KEY_SPACE], "map": [KEY_TAB, KEY_M], "pause": [KEY_ESCAPE, KEY_P],
		"accept": [KEY_ENTER, KEY_KP_ENTER, KEY_E, KEY_SPACE, KEY_Z], "back": [KEY_ESCAPE, KEY_BACKSPACE, KEY_X],
		"fire": [], "photo": [KEY_F12],
	}
	for i in 8:
		keys["item%d" % (i + 1)] = [KEY_1 + i]
	for a in keys:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		for k in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
	var m := InputEventMouseButton.new()
	m.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("film", m)
	# gamepad
	var pads := {"interact": JOY_BUTTON_A, "shove": JOY_BUTTON_B, "light": JOY_BUTTON_Y, "film": JOY_BUTTON_X,
		"sprint": JOY_BUTTON_LEFT_SHOULDER, "crouch": JOY_BUTTON_RIGHT_SHOULDER, "pause": JOY_BUTTON_START, "map": JOY_BUTTON_BACK,
		"accept": JOY_BUTTON_A, "back": JOY_BUTTON_B, "up": JOY_BUTTON_DPAD_UP, "down": JOY_BUTTON_DPAD_DOWN,
		"left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT}
	for a in pads:
		var j := InputEventJoypadButton.new()
		j.button_index = pads[a]
		InputMap.action_add_event(a, j)
	for pair in [["left", JOY_AXIS_LEFT_X, -1.0], ["right", JOY_AXIS_LEFT_X, 1.0], ["up", JOY_AXIS_LEFT_Y, -1.0], ["down", JOY_AXIS_LEFT_Y, 1.0]]:
		var ax := InputEventJoypadMotion.new()
		ax.axis = pair[1]
		ax.axis_value = pair[2]
		InputMap.action_add_event(pair[0], ax)


func new_data() -> void:
	data = {
		"ver": VERSION, "chits": 60, "xp": 0, "director": false,
		"gear": {}, "store": {"almond": 2, "battery": 2},
		"loadout": [],
		"tapes": [], "filmed": {}, "seen_levels": [],
		"stats": {"deploys": 0, "deaths": 0, "extractions": 0, "deepest": 0, "escapes": 0, "door_films": 0,
			"earned": 0, "time": 0.0, "nightmares": 0, "rescues": 0, "night_best": 0},
		"ach": {}, "contract": {}, "offers": [], "run": {}, "intro": false,
		"haunted": false, "dreamcatcher": false, "hints": {}, "daily": {"date": "", "best": 0}, "bulletin_day": "",
	}
	for k in GEAR:
		data.gear[k] = 0


# ------------------------------------------------------------------ helpers
func lv(i: int) -> Dictionary:
	return LEVELS[clampi(i, 0, LEVELS.size() - 1)]


func rank() -> int:
	if data.get("director", false):
		return 5
	var r := 0
	for i in 5:
		if int(data.xp) >= int(RANKS[i].xp):
			r = i
	return r


func rank_name(r: int = -1) -> String:
	return RANKS[rank() if r < 0 else r].name


func next_rank_xp() -> int:
	var r := rank()
	return int(RANKS[r + 1].xp) if r < 4 else -1


func gear(k: String) -> int:
	return int(data.gear.get(k, 0))


func pack_slots() -> int:
	return 5 + gear("pack")


func max_hp() -> float:
	return 100.0 + 20.0 * gear("vest")


func diff() -> int:
	return int(settings.get("difficulty", 1))


func drain_mult() -> float:
	return [0.6, 1.0, 1.5][diff()] * (1.0 - 0.12 * gear("nerve"))


func mobile() -> bool:
	var s := int(settings.get("mobile", 0))
	return s == 1 or (s == 0 and is_mobile_device())


func is_mobile_device() -> bool:
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	if OS.has_feature("web"):
		var r = JavaScriptBridge.eval("matchMedia('(pointer:coarse)').matches", true)
		return r == true
	return false


func store_count(id: String) -> int:
	return int(data.store.get(id, 0))


func add_store(id: String, n: int) -> void:
	data.store[id] = maxi(0, store_count(id) + n)
	if int(data.store[id]) == 0:
		data.store.erase(id)


func filmed_kinds() -> int:
	var n := 0
	for k in data.filmed:
		if int(data.filmed[k]) > 0:
			n += 1
	return n


func filmable_count() -> int:
	var n := 0
	for k in ENTS:
		if k != "contractor" and k != "nightmare":
			n += 1
	return n


func tapes_found() -> int:
	return (data.tapes as Array).size()


## One-time tips for new players.
func hint(id: String, text: String) -> void:
	if (data.hints as Dictionary).has(id) or test_mode and not ui:
		return
	data.hints[id] = true
	if ui:
		if ui.touch_on():
			for pair in [["RIGHT-CLICK (or Q / CAM)", "CAM"], ["(E)", "(USE)"], ["(CTRL)", "(SNEAK)"], ["(F)", "(LIGHT)"], ["(number keys)", "(tap it)"]]:
				text = text.replace(pair[0], pair[1])
		ui.toast(text, Color("a0e0ff"))
		ui.toasts.back().t = 7.0


func award(id: String) -> void:
	if not ACH.has(id) or data.ach.has(id):
		return
	data.ach[id] = true
	if ui:
		ui.toast("COMMENDATION: " + ACH[id][0], Color("ffd860"))
	Sfx.play("ach")


func add_chits(n: int) -> void:
	data.chits = int(data.chits) + n
	if n > 0:
		data.stats.earned = int(data.stats.earned) + n
	if int(data.chits) >= 2000:
		award("rich")


func add_xp(n: int) -> void:
	var before := rank()
	data.xp = int(data.xp) + n
	if rank() > before and ui:
		ui.toast("PROMOTED: " + rank_name(), Color("8ef0a0"))
		Sfx.play("fanfare")
	if rank() >= 4:
		award("site_lead")


func today() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [d.year, d.month, d.day]


func day_seed() -> int:
	return absi(hash("threshold-daily-" + today()))


# ------------------------------------------------------------------ contracts
## Three contract offers per visit to HQ. Each is {kind, text, level, target, n, chits, xp}.
func make_offers() -> void:
	var r := RandomNumberGenerator.new()
	r.randomize()
	var offers := []
	var deep := clampi(int(data.stats.deepest), 0, 9)
	var used := {}
	var tries := 0
	while offers.size() < 3 and tries < 50:
		tries += 1
		var k: String = CONTRACT_KINDS[r.randi() % CONTRACT_KINDS.size()]
		if used.has(k):
			continue
		var c := _contract(k, r, deep)
		if c.is_empty():
			continue
		used[k] = true
		offers.append(c)
	data.offers = offers


func _contract(k: String, r: RandomNumberGenerator, deep: int) -> Dictionary:
	var lvl := clampi(r.randi_range(maxi(0, deep - 2), mini(9, deep + 2)), 0, 9)
	var c := {"kind": k, "level": lvl, "target": "", "n": 1}
	match k:
		"film":
			var pool := []
			for i in range(0, mini(9, deep + 3)):
				for e in LEVELS[i].ents:
					if not pool.has(e) and e != "wanderer":
						pool.append(e)
			if pool.is_empty():
				pool = ["stalker"]
			c.target = pool[r.randi() % pool.size()]
			c.text = "Film a %s." % ENTS[c.target].name
			c.chits = 60 + int(ENTS[c.target].pay)
		"film_many":
			c.n = r.randi_range(3, 5)
			c.text = "Film %d different entities in one deployment." % c.n
			c.chits = 50 * c.n
		"reach":
			lvl = clampi(deep + r.randi_range(1, 2), 1, 9)
			c.level = lvl
			c.text = "Reach Level %s (%s)." % [LEVELS[lvl].num, LEVELS[lvl].name]
			c.chits = 70 + 45 * lvl
		"recover":
			c.text = "Recover the black box on Level %s." % LEVELS[lvl].num
			c.chits = 110 + 30 * lvl
		"survey":
			c.text = "Survey 55%% of Level %s (the map shows how much)." % LEVELS[lvl].num
			c.chits = 90 + 25 * lvl
		"rescue":
			lvl = clampi(lvl, 0, 8)
			c.level = lvl
			c.text = "Find the lost contractor on Level %s and get them out." % LEVELS[lvl].num
			c.chits = 160 + 35 * lvl
		"tape":
			if tapes_found() >= TAPES.size():
				return {}
			c.text = "Find a VHS tape you don't have yet."
			c.chits = 120
		"salvage":
			c.n = r.randi_range(4, 8)
			c.text = "Bring back %d pieces of salvage." % c.n
			c.chits = 25 * c.n
	c.xp = int(c.chits / 2)
	return c


## Today's TRC bulletin: a bonus contract that pays double, one per day.
func bulletin() -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = day_seed()
	var kinds := ["film", "reach", "recover", "survey", "rescue"]
	var c := _contract(kinds[r.randi() % kinds.size()], r, clampi(int(data.stats.deepest), 2, 9))
	c.chits = int(c.chits) * 2
	c.xp = int(c.xp) * 2
	c.daily = true
	return c


# ------------------------------------------------------------------ deployments
func new_run(mode_name: String = "career") -> void:
	var inv := []
	for e in data.loadout:
		inv.append({"id": e.id, "n": int(e.n)})
	data.loadout = []
	run = {
		"mode": mode_name, "level": 0, "seed": randi(), "depth": 0,
		"hp": max_hp(), "sanity": 100.0, "battery": 100.0,
		"inv": inv, "time": 0.0, "lvl_time": 0.0,
		"levels": [], "filmed": {}, "salvage": 0, "tapes": [], "contract": data.get("contract", {}).duplicate(true),
		"contract_done": false, "rescued": false, "recovered": false, "flash_used": false, "golden_used": false,
		"came_from": -1,
	}
	data.contract = {}
	if mode_name == "daily":
		run.seed = day_seed()
	data.stats.deploys = int(data.stats.deploys) + 1
	award("first_deploy")


## Chits this run would pay right now if you extracted.
func run_pay() -> Dictionary:
	var lines := []
	var total := 0
	for l in run.get("levels", []):
		var p := int(lv(int(l)).pay)
		if run.mode == "night":
			p = 30 + 15 * (run.levels as Array).find(l)
		lines.append(["Surveyed %s" % lv(int(l)).name, p])
		total += p
	for k in run.get("filmed", {}):
		var p := int(ENTS[k].pay)
		var first: bool = int(data.filmed.get(k, 0)) <= 1 and bool(run.filmed[k])
		if first:
			p *= 2
		lines.append(["Footage: %s%s" % [ENTS[k].name, "  (FIRST!)" if first else ""], p])
		total += p
	if int(run.get("salvage", 0)) > 0:
		lines.append(["Salvage x%d" % int(run.salvage), 15 * int(run.salvage)])
		total += 15 * int(run.salvage)
	for t in run.get("tapes", []):
		lines.append(["VHS bounty: %s" % TAPES[int(t)][0], 100])
		total += 100
	if run.get("contract_done", false) and not run.contract.is_empty():
		lines.append(["CONTRACT COMPLETE", int(run.contract.chits)])
		total += int(run.contract.chits)
	return {"lines": lines, "total": total}


func contract_progress() -> String:
	var c: Dictionary = run.get("contract", {})
	if c.is_empty():
		return ""
	if run.get("contract_done", false):
		return "DONE - extract to get paid"
	match str(c.kind):
		"film_many":
			return "%d/%d filmed" % [(run.filmed as Dictionary).size(), int(c.n)]
		"salvage":
			return "%d/%d salvage" % [int(run.salvage), int(c.n)]
	return ""


func check_contract() -> void:
	var c: Dictionary = run.get("contract", {})
	if c.is_empty() or run.get("contract_done", false):
		return
	var ok := false
	match str(c.kind):
		"film":
			ok = (run.filmed as Dictionary).has(c.target)
		"film_many":
			ok = (run.filmed as Dictionary).size() >= int(c.n)
		"reach":
			ok = (run.levels as Array).has(int(c.level))
		"recover":
			ok = bool(run.recovered)
		"rescue":
			ok = bool(run.rescued)
		"tape":
			ok = not (run.tapes as Array).is_empty()
		"salvage":
			ok = int(run.salvage) >= int(c.n)
		"survey":
			ok = bool(run.get("surveyed", false))
	if ok:
		run.contract_done = true
		if ui:
			ui.toast("CONTRACT COMPLETE! Extract to get paid.", Color("8ef0a0"))
		Sfx.play("fanfare")


## Cash out a run. how = "extract", "escape", "door_film", "dead"
func finish_run(how: String) -> Dictionary:
	var pay := run_pay()
	var total := int(pay.total)
	var xp := 0
	var mult := 1.0
	if how == "dead":
		mult = 0.3
	elif how == "escape":
		total += 1000
		pay.lines.append(["Clocked out through the Door", 1000])
	elif how == "door_film":
		total += 2500
		pay.lines.append(["FOOTAGE: THE DOOR", 2500])
	total = int(total * mult)
	xp = int(total / 3) + 10 * (run.levels as Array).size()
	if run.get("contract_done", false) and not run.contract.is_empty() and how != "dead":
		xp += int(run.contract.xp)
	if how != "dead":
		data.stats.extractions = int(data.stats.extractions) + 1
		award("first_pay")
	else:
		data.stats.deaths = int(data.stats.deaths) + 1
		# what was in your pack is lost; the store is safe at HQ
	if how == "extract" or how == "escape" or how == "door_film":
		for e in run.inv:
			add_store(str(e.id), int(e.n))
	if run.mode == "night":
		data.stats.night_best = maxi(int(data.stats.night_best), int(run.depth))
	if run.mode == "daily":
		data.daily = {"date": today(), "best": maxi(int(run.depth), int(data.daily.get("best", 0)) if str(data.daily.get("date", "")) == today() else 0)}
	add_chits(total)
	add_xp(xp)
	if how == "escape":
		data.director = true
		data.haunted = false
		data.stats.escapes = int(data.stats.escapes) + 1
		award("escape")
	if how == "door_film":
		data.stats.door_films = int(data.stats.door_films) + 1
		award("filmed_door")
		data.haunted = true
	if how == "extract" and int(data.stats.escapes) == 0:
		data.haunted = true
	if run.get("rescued", false) and how != "dead":
		data.stats.rescues = int(data.stats.rescues) + 1
		award("rescue")
	var res := {"how": how, "lines": pay.lines, "total": total, "xp": xp, "mult": mult, "mode": run.mode, "depth": run.depth}
	run = {}
	data.run = {}
	save_game()
	return res


## Chance the next night at home brings a Nightmare.
func nightmare_chance() -> float:
	if not data.get("haunted", false):
		return 0.0
	return clampf(0.15 + 0.04 * float(data.stats.extractions), 0.15, 0.35)


# ------------------------------------------------------------------ save / load
func save_path() -> String:
	return TEST_SAVE if test_mode else SAVE_PATH


func backup_path() -> String:
	return TEST_BACKUP if test_mode else BACKUP_PATH


func save_game() -> void:
	data.ver = VERSION
	if not run.is_empty():
		data.run = run.duplicate(true)
	var s := JSON.stringify(data)
	if FileAccess.file_exists(save_path()):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(save_path()), ProjectSettings.globalize_path(backup_path()))
	var f := FileAccess.open(save_path(), FileAccess.WRITE)
	if f:
		f.store_string(s)
		f.close()


func has_save() -> bool:
	return FileAccess.file_exists(save_path())


func load_game() -> bool:
	for p in [save_path(), backup_path()]:
		if not FileAccess.file_exists(p):
			continue
		var d = JSON.parse_string(FileAccess.get_file_as_string(p))
		if typeof(d) != TYPE_DICTIONARY:
			continue
		new_data()
		for k in d:
			if typeof(data.get(k)) == TYPE_DICTIONARY and typeof(d[k]) == TYPE_DICTIONARY:
				for k2 in d[k]:
					data[k][k2] = d[k][k2]
			else:
				data[k] = d[k]
		# JSON turns ints into floats: put them back so Array.has() works
		data.tapes = _ints(data.tapes)
		data.seen_levels = _ints(data.seen_levels)
		run = (data.run as Dictionary).duplicate(true) if typeof(data.run) == TYPE_DICTIONARY else {}
		if not run.is_empty():
			run.levels = _ints(run.get("levels", []))
			run.tapes = _ints(run.get("tapes", []))
			run.level = int(run.get("level", 0))
			run.depth = int(run.get("depth", 0))
			run.seed = int(run.get("seed", 0))
			if typeof(run.get("contract")) == TYPE_DICTIONARY and not run.contract.is_empty():
				run.contract.level = int(run.contract.get("level", 0))
		if typeof(data.contract) == TYPE_DICTIONARY and not data.contract.is_empty():
			data.contract.level = int(data.contract.get("level", 0))
		for c in data.offers:
			c.level = int(c.get("level", 0))
		return true
	return false


func _ints(a) -> Array:
	var out := []
	if typeof(a) == TYPE_ARRAY:
		for v in a:
			out.append(int(v))
	return out


## Only ever deletes the TEST_ONLY save (tests call this). Real saves are never deleted by code.
func delete_test_save() -> void:
	for p in [TEST_SAVE, TEST_BACKUP]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func load_settings() -> void:
	if FileAccess.file_exists(SETTINGS_PATH) and not test_mode:
		var d = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
		if typeof(d) == TYPE_DICTIONARY:
			for k in d:
				settings[k] = d[k]
	apply_settings()


func save_settings() -> void:
	apply_settings()
	if test_mode:
		return
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(settings))
		f.close()


func apply_settings() -> void:
	var m: float = settings.master
	Sfx.set_volumes(float(settings.music) * m, float(settings.sfx) * m)
	if not OS.has_feature("web") and DisplayServer.get_name() != "headless":
		var fs: bool = settings.fullscreen
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fs else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != want and (fs or DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN):
			DisplayServer.window_set_mode(want)
