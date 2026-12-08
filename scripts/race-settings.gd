class_name RaceSettings
extends RefCounted

# Chosen in the menu and kept across scene changes

enum Difficulty { EASY, MEDIUM, HARD }
enum Mode { ARCADE, RACE }

static var difficulty: Difficulty = Difficulty.MEDIUM
static var mode: Mode = Mode.ARCADE

const LAP_CHOICES: Array[int] = [1, 3, 5, 10]
static var laps: int = 3

const TRACKS: Array[Dictionary] = [
	{"id": "space", "name": "STARLIGHT ORBIT", "scene": "res://scenes/track-space.tscn",
		"blurb": "Floating orbital highway among ringed planets, with an Orbital Overpass bridge and Zero-G ice deck."},
	{"id": "tesco", "name": "TESCO CAR PARK", "scene": "res://scenes/track-tesco.tscn",
		"blurb": "Every Little Helps! Weave past trolleys, speed bumps, a Level 2 multi-storey bridge and Tesco Petrol pits."},
	{"id": "volcano", "name": "MAGMA CALDERA", "scene": "res://scenes/track-volcano.tscn",
		"blurb": "Glowing lava pools, basalt chicanes, volcanic jumps and a blazing Lava Bridge overpass."},
	{"id": "neon_tokyo", "name": "NEON TOKYO", "scene": "res://scenes/track-neon-tokyo.tscn",
		"blurb": "Midnight cyberpunk expressway with a twin-crossing Wangan Skyway viaduct and neon pits."},
	{"id": "egypt", "name": "PHARAOH'S DUNES", "scene": "res://scenes/track-egypt.tscn",
		"blurb": "Race past great pyramids and obelisks, across the Royal Aqueduct bridge and Nile oasis splash."},
	{"id": "candy", "name": "CANDY KINGDOM", "scene": "res://scenes/track-candy.tscn",
		"blurb": "Sugar-rush figure-8 with a Wafer Bridge over chocolate mud, frosting ice and gumdrop whoops."},
	{"id": "glacier", "name": "GLACIER PEAK", "scene": "res://scenes/track-glacier.tscn",
		"blurb": "Alpine ski resort with a towering Sky Bridge, ski jump, glacial splash and chalet pit lane."},
	{"id": "jungle", "name": "JURASSIC JUNGLE", "scene": "res://scenes/track-jungle.tscn",
		"blurb": "Prehistoric rainforest with Mayan ruins, dino rib-cages, swamp mud and an ancient Temple Bridge."},
	{"name": "TIMBERLINE", "scene": "res://scenes/timberline.tscn",
		"blurb": "Long lap: tarmac, then a gravel forest stage with a jump."},
	{"name": "SPRINT", "scene": "res://scenes/main.tscn",
		"blurb": "Short tarmac circuit. Quick, close laps."},
	{"name": "WILDLANDS", "scene": "res://scenes/wildlands.tscn",
		"blurb": "One-minute epic: desert jumps, ice, mud, water and a pit lane."},
	# "laps" fixes the lap count, whatever is picked in the menu
	{"name": "GAUNTLET", "scene": "res://scenes/gauntlet.tscn", "laps": 1,
		"blurb": "One-minute straight: weave through blocks, tyres and crates. One lap."},
	# Laid out in the TRACK BUILDER (custom_design())
	{"name": "CUSTOM", "scene": "res://scenes/custom-track.tscn", "custom": true, "blurb": ""},
]
static var track: int = 0

# Race rules, from the menu's RULES panel

static var power_ups: bool = true   # the slot machine and power-ups
static var fuel: bool = false       # cars burn fuel; refill in the pits, or from cans on tracks without them

# How often a random event is drawn, in seconds; 0 turns events off
const EVENT_RATES: Array[Dictionary] = [
	{"name": "OFF", "interval": 0.0},
	{"name": "RARE", "interval": 20.0},
	{"name": "NORMAL", "interval": 12.0},
	{"name": "OFTEN", "interval": 7.0},
	{"name": "CHAOS", "interval": 4.5},
]
static var event_rate: int = 2

static func event_interval() -> float:
	return EVENT_RATES[event_rate]["interval"]

static func is_arcade() -> bool:
	return mode == Mode.ARCADE

static func power_ups_enabled() -> bool:
	return is_arcade() and power_ups

static func active_event_interval() -> float:
	return event_interval() if is_arcade() else 0.0

# The player's car. The rival always drives the rally car.
const CARS: Array[Dictionary] = [
	{"name": "RALLY", "subtitle": "Group B Rally · All-Terrain Icon", "color": Color(0.95, 0.96, 0.98)},
	{"name": "CLASSIC", "subtitle": "80s Rally Coupé · Boxy Street Legend", "color": Color(0.86, 0.15, 0.19)},
	{"name": "AMG GT", "subtitle": "Mercedes-AMG GT · Black Series", "color": Color(0.58, 0.62, 0.68)},
	{"name": "911 GT3", "subtitle": "Porsche 911 GT3 RS · Weissach Track", "color": Color(0.24, 0.76, 0.14)},
	{"name": "HURACAN", "subtitle": "Lamborghini Huracán STO · V10 Aero", "color": Color(0.96, 0.74, 0.04)},
	{"name": "GTR R34", "subtitle": "Skyline GT-R R34 · JDM Turbo Icon", "color": Color(0.06, 0.42, 0.88)},
	{"name": "MUSTANG", "subtitle": "1969 Mustang Boss · V8 Fastback", "color": Color(0.92, 0.34, 0.04)},
	{"name": "FORMULA", "subtitle": "Open-Wheel Formula · Downforce Racer", "color": Color(0.06, 0.68, 0.66)},
]
static var car: int = 0

static func track_scene() -> String:
	return TRACKS[track]["scene"]

const MENU_SCENE := "res://scenes/menu.tscn"
const BUILDER_SCENE := "res://scenes/track-builder.tscn"

# Where Escape and the results' second button go: the menu, or the builder when racing from it
static var back_scene: String = MENU_SCENE

# The CUSTOM track: the design raced on it (TrackDesign), and the builder's work in progress, which may
# not be raceable yet
static var custom_track: Dictionary = {}
static var builder_draft: Dictionary = {}

static func custom_index() -> int:
	for i in TRACKS.size():
		if TRACKS[i].get("custom", false):
			return i
	return 0

static func is_custom(scene: String) -> bool:
	return scene == TRACKS[custom_index()]["scene"]

# The newest saved design, the first time it's asked for (or the starter track, if none is saved)
static func custom_design() -> Dictionary:
	if custom_track.is_empty():
		custom_track = TrackDesign.load_latest()
	return custom_track

# Fastest lap driven this session on each track, in seconds, by scene path (and by name, for the
# CUSTOM track)
static var best_laps: Dictionary = {}

static func lap_key(scene: String) -> String:
	return scene + "#" + custom_design()["name"] if is_custom(scene) else scene

static func best_lap_for(scene: String) -> float:
	return best_laps.get(lap_key(scene), 0.0)

static func format_time(seconds: float) -> String:
	var total_ms: int = int(round(seconds * 1000.0))
	return "%d:%02d.%03d" % [total_ms / 60000, (total_ms / 1000) % 60, total_ms % 1000]

# How well the AI drives for the current difficulty
#   max_throttle:   top throttle (lower is slower on straights)
#   steer_gain:     how quickly it turns towards its target (lower is sloppier)
#   corner_caution: how much it lifts off the throttle in turns (higher is more cautious)
#   aim_error:      how far, in world units, its aim wanders either side of its line
#   line_strength:  how much of the optimised line to use on a circuit

static func ai_settings() -> Dictionary:
	var cfg: Dictionary
	match difficulty:
		Difficulty.EASY:
			cfg = {"max_throttle": 0.76, "steer_gain": 1.14, "corner_caution": 0.52, "aim_error": 0.95, "line_strength": 0.50}
		Difficulty.HARD:
			cfg = {"max_throttle": 1.0, "steer_gain": 1.46, "corner_caution": 0.04, "aim_error": 0.0, "line_strength": 1.0}
		_:
			cfg = {"max_throttle": 0.91, "steer_gain": 1.30, "corner_caution": 0.28, "aim_error": 0.40, "line_strength": 0.78}
	if mode == Mode.RACE:
		# Serious race mode: tighter racing line and slightly sharper pace
		cfg["aim_error"] = float(cfg["aim_error"]) * 0.65
		cfg["max_throttle"] = minf(float(cfg["max_throttle"]) + 0.02, 1.0)
	return cfg
