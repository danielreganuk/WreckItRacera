class_name RaceSettings
extends RefCounted

# Chosen in the menu and kept across scene changes

enum Difficulty { EASY, MEDIUM, HARD }

static var difficulty: Difficulty = Difficulty.MEDIUM

const LAP_CHOICES: Array[int] = [1, 3, 5, 10]
static var laps: int = 3

const TRACKS: Array[Dictionary] = [
	{"name": "TIMBERLINE", "scene": "res://scenes/timberline.tscn",
		"blurb": "Long lap: tarmac, then a gravel forest stage with a jump."},
	{"name": "SPRINT", "scene": "res://scenes/main.tscn",
		"blurb": "Short tarmac circuit. Quick, close laps."},
]
static var track: int = 0

# The player's car. The rival always drives the rally car.
const CARS: Array[Dictionary] = [
	{"name": "RALLY"},
	{"name": "CLASSIC"},   # the boxy eighties coupé (coupe-model.gd)
]
static var car: int = 0

static func track_scene() -> String:
	return TRACKS[track]["scene"]

# Fastest lap driven this session on each track, in seconds, by scene path
static var best_laps: Dictionary = {}

static func best_lap_for(scene: String) -> float:
	return best_laps.get(scene, 0.0)

static func format_time(seconds: float) -> String:
	var total_ms: int = int(round(seconds * 1000.0))
	return "%d:%02d.%03d" % [total_ms / 60000, (total_ms / 1000) % 60, total_ms % 1000]

# How well the AI drives for the current difficulty
#   max_throttle:   top throttle (lower is slower on straights)
#   steer_gain:     how quickly it turns towards its target (lower is sloppier)
#   corner_caution: how much it lifts off the throttle in turns (higher is more cautious)
#   aim_error:      how far, in world units, its line wanders from the road centre

static func ai_settings() -> Dictionary:
	match difficulty:
		Difficulty.EASY:
			return {"max_throttle": 0.6, "steer_gain": 1.4, "corner_caution": 0.6, "aim_error": 2.5}
		Difficulty.HARD:
			return {"max_throttle": 0.95, "steer_gain": 2.6, "corner_caution": 0.25, "aim_error": 0.3}
	return {"max_throttle": 0.8, "steer_gain": 2.0, "corner_caution": 0.45, "aim_error": 1.0}
