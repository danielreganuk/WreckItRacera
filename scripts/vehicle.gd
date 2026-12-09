class_name Vehicle extends Node3D

# Nodes

@onready var sphere: RigidBody3D = $Sphere
@onready var raycast: RayCast3D = $Ground

# Vehicle elements

@onready var vehicle_model = $Container
@onready var vehicle_body = get_node_or_null("Container/Model/body")

# (Optional) wheels

@onready var wheel_fl = get_node_or_null("Container/Model/wheel-front-left")
@onready var wheel_fr = get_node_or_null("Container/Model/wheel-front-right")
@onready var wheel_bl = get_node_or_null("Container/Model/wheel-back-left")
@onready var wheel_br = get_node_or_null("Container/Model/wheel-back-right")

# Effects

@onready var trail_left = get_node_or_null("Container/TrailLeft")
@onready var trail_right = get_node_or_null("Container/TrailRight")

# Sounds

@onready var screech_sound: AudioStreamPlayer3D = $Container/ScreechSound
@onready var engine_sound: AudioStreamPlayer3D = $Container/EngineSound
@onready var impact_sound: AudioStreamPlayer3D = $Container/ImpactSound

var input: Vector3
var normal: Vector3

var acceleration: float
var angular_speed: float
var linear_speed: float

var colliding: bool

var linear_velocity: Vector3
var prev_position: Vector3

var calculated_lean: float
var body_travel: float = 1.0
var wheel_steer_angle: float = 1.0 / 1.5
var ramp_lift: float = 0.0
var ramp_probe := PhysicsRayQueryParameters3D.new()

# AI

@export_group("AI")
@export var ai_controlled: bool = false
@export_range(0.1, 1.0) var ai_max_throttle: float = 0.9
@export var ai_steer_gain: float = 1.28
@export_range(0.0, 1.0) var ai_corner_caution: float = 0.35
@export var ai_aim_error: float = 0.65
@export var waypoints: PackedVector3Array = PackedVector3Array()
var ai_line_strength: float = 0.78
var _ai_centres: PackedVector3Array
var _ai_fast_line: PackedVector3Array
var _ai_looped: bool = true
var _ai_line: DrivingLine
var _ai_segment: int = -1
var _ai_wander: float

# Livery

@export_group("Livery")
@export var paint_color: Color = Color(1.0, 0.45, 0.1, 1.0)
@export var car_number: String = "1"

# Spin-out state (radians per second, seconds left)

var spin_speed: float = 0.0
var spin_time: float = 0.0

# Grappling hook: a claw flies out, grabs the car ahead and flings it backwards. It is one of the
# power-ups (see below); a grab uses it up, a miss does not.

const HOOK_RANGE: float = 30.0
const HOOK_COOLDOWN: float = 4.0
const HOOK_MISS_COOLDOWN: float = 1.5
const HOOK_MISS_RANGE: float = 14.0
const CLAW_SPEED: float = 55.0
const CLAW_RETURN_SPEED: float = 45.0
const CLAW_CLOSE_TIME: float = 0.12
const YANK_TIME: float = 0.35
const FLING_BACK: float = 9.0     # how fast the flung car ends up going backwards, relative to us
const FLING_SIDE: float = 3.5     # and out of our lane
const FLING_UP: float = 3.5       # a hop, so the fling reads on screen
const GHOST_TIME: float = 1.2     # the flung car passes through us for this long instead of colliding

enum Hook { IDLE, FLYING, CLOSING, YANKING, RETURNING }

var hook_state: Hook = Hook.IDLE
var hook_target: Vehicle = null
var hook_timer: float = 0.0
var hook_cooldown: float = 0.0
var hook_side: float = 1.0
var hook_miss_point: Vector3

# Held true by the race until the start lights go out
var controls_locked: bool = false
var claw_position: Vector3        # where the claw tips are
var claw_open: float = 1.0        # 1 = prongs spread, 0 = clamped shut
var claw: Node3D
var claw_hinges: Array[Node3D] = []
var rope_mesh: MeshInstance3D
var ghost_with: Vehicle = null
var ghost_time: float = 0.0

# Off-road surfaces. The track says what the car is driving on (see update_surface): tarmac, or one of
# the loose surfaces below. Each has its own top speed and grip, and the wheels throw up its own muck.

enum Surface { TARMAC, GRAVEL, SAND, SNOW, MUD, WATER }

const SOIL_LIGHT := Color(0.84, 0.62, 0.44)
const SOIL_DARK := Color(0.42, 0.27, 0.17)
const DUST := Color(0.88, 0.76, 0.62, 0.6)

#   speed   top speed, as a share of tarmac top speed
#   steer   steering multiplier: more and the tail steps out more
#   damp    tyre bite (tarmac is DRIVE_DAMP); lower and the car keeps sliding the way it was going
#   dark, light, dust   the colours of the clods flicked up and of the cloud left hanging behind
const SURFACES := {
	Surface.GRAVEL: {"speed": 0.92, "steer": 1.12, "damp": 4.0, "dark": SOIL_DARK, "light": SOIL_LIGHT, "dust": DUST},
	Surface.SAND: {"speed": 0.86, "steer": 1.05, "damp": 3.0,
		"dark": Color(0.76, 0.56, 0.32), "light": Color(0.98, 0.86, 0.6), "dust": Color(0.96, 0.84, 0.62, 0.65)},
	Surface.SNOW: {"speed": 1.0, "steer": 1.3, "damp": 1.4,
		"dark": Color(0.74, 0.84, 0.96), "light": Color(1, 1, 1), "dust": Color(0.95, 0.97, 1.0, 0.7)},
	Surface.MUD: {"speed": 0.7, "steer": 0.95, "damp": 3.2,
		"dark": Color(0.18, 0.11, 0.05), "light": Color(0.38, 0.25, 0.13), "dust": Color(0.42, 0.31, 0.2, 0.45)},
	Surface.WATER: {"speed": 0.8, "steer": 1.0, "damp": 2.6,
		"dark": Color(0.5, 0.72, 0.95), "light": Color(0.92, 0.97, 1.0), "dust": Color(0.85, 0.93, 1.0, 0.6)},
}

var gravel_stage: Node = null      # the track's surface map (the "gravel_stage" group), if it has one
var gravel_checked: bool = false
var surface: int = Surface.TARMAC
var off_road: bool = false         # on any surface but tarmac
var air_time: float = 0.0
var clods: Array[GPUParticles3D] = []
var dust: GPUParticles3D
var landing_puff: GPUParticles3D
var clod_process: ParticleProcessMaterial
var dust_process: ParticleProcessMaterial
var puff_process: ParticleProcessMaterial
var shake_phase: float = randf() * 100.0

static var _muck_ramps: Dictionary = {}   # surface -> clod colour ramp, shared by all cars

# Fuel, when the race turns it on (RaceSettings.fuel). The tank drains with the throttle, faster on a
# boost, and lasts FUEL_TANK_TIME seconds flat out. Run it dry and the engine sputters: the car crawls
# along until it reaches the pits or a fuel can. Nitro has its own bottle and still works.

signal ran_dry

const FUEL_TANK_TIME: float = 135.0
const FUEL_IDLE: float = 0.2            # burn with the engine just ticking over, as a share of flat out
const OUT_OF_FUEL_SPEED: float = 0.3    # throttle limit with an empty tank

var fuel_enabled: bool = false
var fuel: float = 1.0

# Pit lane speed limiter, switched on by the pit lane (pit-stop.gd)
const PIT_LIMIT: float = 0.55
var pit_limiter: bool = false

# Boost pads on the track: a shove and a short burst past top speed
const PAD_TIME: float = 0.9
const PAD_BOOST: float = 1.75
const PAD_KICK: float = 4.0
var pad_time: float = 0.0

# Random race events (see race-events.gd): each one sets a timer here and the car does the rest

const CAR_LAYER: int = 2           # render layer for everything on the car, so bomb decals skip it
const BOOST: float = 1.7           # mega boost: top speed multiplier
const DRIVE_DAMP: float = 4.0      # the sphere's normal angular damping (matches vehicle.tscn)
const UTURN_TIME: float = 0.5      # how long the 180 takes
const WRONG_WAY_TIME: float = 0.9  # after the 180 the car carries on the wrong way on its own

# No grip: full speed, but the tail is loose. The car slides wider, the steering is twitchier, and
# holding a lot of lock at speed builds up spin risk until the car spins out. Easing off the
# steering, or the speed, lets the risk drain away again.
const LOOSE_DAMP: float = 1.8      # lower than DRIVE_DAMP, so the car keeps sliding the old way
const LOOSE_STEER: float = 1.5     # steering multiplier
const LOOSE_GRIP: float = 0.25     # lock x speed (0 to 1) above which spin risk builds
const LOOSE_RISK_RATE: float = 3.5 # how fast it builds past that
const LOOSE_RECOVER: float = 0.8   # how fast it drains when the car is back under control

var boost_time: float = 0.0
var loose_time: float = 0.0
var spin_risk: float = 0.0
var spin_limit: float = randf_range(0.7, 1.1)   # risk at which the car goes; a little different every time
var uturn_left: float = 0.0        # radians still to turn
var uturn_dir: float = 1.0
var wrong_way_time: float = 0.0
var flames: Array[GPUParticles3D] = []
var boost_flame_process: ParticleProcessMaterial
var nitro_flame_process: ParticleProcessMaterial
var headlights: Array[Light3D] = []

# Power-ups, won on the slot machine before the race (see power-ups.gd and slot-machine.gd).
# The player holds them in a list, uses the selected one with E and moves along the list with Q.

signal burned(attacker: Vehicle)   # hit by a fireball
signal slipped(dropper: Vehicle)   # spun out on an oil slick

const ITEM_COOLDOWN: float = 0.4
const NITRO_TIME: float = 2.2
const NITRO_BOOST: float = 2.0     # top speed multiplier while the nitro burns
const NITRO_KICK: float = 3.0      # an instant shove forwards, in metres per second
const BURN_TIME: float = 1.4       # how long a burnt car sits in flames before it respawns
const RESPAWN_GHOST: float = 1.5   # after respawning it blinks and can't be hit or bumped
const SPOT_EVERY: float = 0.25     # how often a safe spot is noted
const SPOT_COUNT: int = 24         # how many are kept
const SPOT_AGE: float = 1.5        # a burnt car goes back to a safe spot at least this old
const ROAD_REACH: float = 5.5      # a safe spot is no further than this from the racing line
const CHARRED := Color(0.07, 0.06, 0.055)

var items: Array[int] = []
var item_index: int = 0
var item_cooldown: float = 0.0
var use_was_pressed: bool = false
var cycle_was_pressed: bool = false
var nitro_time: float = 0.0
var burn_time: float = 0.0
var respawn_ghost: float = 0.0
var safe_spots: Array[Dictionary] = []   # {position, basis, time}, oldest first
var spot_timer: float = 0.0
var clock: float = 0.0
var paint_material: StandardMaterial3D
var item_sound: AudioStreamPlayer3D
var burn_fire: GPUParticles3D
var burn_smoke: GPUParticles3D

# Visual polish: underbody contact shadow, working brake lights, boost glow light, impact sparks
static var _contact_shadow_tex: ImageTexture = null
static var _spark_mesh: BoxMesh = null
var _contact_shadow: MeshInstance3D = null
var _contact_shadow_mat: StandardMaterial3D = null
var _brake_mat: StandardMaterial3D = null
var _brake_lamps: Array[MeshInstance3D] = []
var _f1_rain_light: MeshInstance3D = null
var _headlight_cones: Array[MeshInstance3D] = []
var _headlight_cone_mat: StandardMaterial3D = null
var _boost_light: OmniLight3D = null
var _sparks: GPUParticles3D = null
var _prev_gear: int = 1
var _backfire_timer: float = 0.0
var _has_ramps_checked: bool = false
var _has_ramps: bool = false
var _night_lights_floor: float = 0.0
var _headlights_amount: float = 0.0

# Telemetry helpers for HUD
func get_speed_kmh() -> float:
	var v2 := Vector2(sphere.linear_velocity.x, sphere.linear_velocity.z)
	return v2.length() * 22.0

func get_gear() -> int:
	var forward_speed: float = sphere.linear_velocity.dot(car_axes()[0])
	if forward_speed < -0.6:
		return -1
	var car_audio := engine_sound as CarEngineAudio
	if car_audio != null:
		return car_audio.get_gear()
	return clampi(int(absf(linear_speed) * 5.0) + 1, 1, 6)

func get_rpm_ratio() -> float:
	var car_audio := engine_sound as CarEngineAudio
	if car_audio != null:
		return car_audio.get_rpm_ratio()
	return clampf(absf(linear_speed), 0.1, 1.0)

func get_boost_ratio() -> float:
	if nitro_time > 0.0:
		return clampf(nitro_time / NITRO_TIME, 0.0, 1.0)
	if pad_time > 0.0:
		return clampf(pad_time / PAD_TIME, 0.0, 1.0)
	if boost_time > 0.0:
		return clampf(boost_time / 5.0, 0.0, 1.0)
	return 0.0

func is_braking() -> bool:
	if controls_locked:
		return false
	var forward_speed: float = sphere.linear_velocity.dot(car_axes()[0])
	return (input.z < -0.15 and forward_speed > 0.4) or (input.z < -0.25 and forward_speed < -0.2)

# Public Functions

func get_vehicle_position() -> Vector3: return vehicle_model.global_position

func _ready() -> void:
	add_to_group("vehicles")
	apply_livery()
	make_hook_visuals()
	make_gravel_effects()
	make_event_effects()
	make_item_effects()
	make_polish_effects()
	set_render_layer(vehicle_model)
	call_deferred("_check_dark_theme_lights")

func set_render_layer(node: Node) -> void:
	for child in node.get_children():
		if child is GeometryInstance3D:
			child.layers = CAR_LAYER
		set_render_layer(child)

# Paint the body and set the race number on both doors

func apply_livery() -> void:
	var model := vehicle_model.get_node_or_null("Model") as Node3D
	if car_index == RaceSettings.FORMULA_CAR_INDEX:
		if model != null:
			var livery_idx: int = formula_livery if formula_livery >= 0 else RaceSettings.formula_livery
			var livery: Dictionary = RaceSettings.formula_livery_info(livery_idx)
			paint_color = livery["primary"]
			paint_material = apply_formula_livery(model, livery_idx)
	elif vehicle_body != null:
		paint_material = apply_paint_to_body(vehicle_body, paint_color)
	if model != null:
		enhance_model_materials(model)
	for side in ["NumberLeft", "NumberRight"]:
		var label := get_node_or_null("Container/RallyKit/" + side) as Label3D
		if label != null:
			label.text = car_number

# Upgrades glass, chrome, rims, rubber & clearcoat ONCE on each shared car mesh (skipping livery-overridden surfaces)
static func enhance_model_materials(model: Node3D) -> void:
	for child in model.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.mesh != null:
				var is_wheel: bool = mi.name.begins_with("wheel")
				var is_body: bool = mi.name == "body"
				for s in mi.mesh.get_surface_count():
					if mi.get_surface_override_material(s) != null:
						continue
					var base := mi.mesh.surface_get_material(s) as StandardMaterial3D
					if base == null or base.has_meta("_enhanced"):
						continue
					var n := base.resource_name.to_lower()
					# Leave per-car livery surfaces untouched for apply_paint_to_body / apply_formula_livery
					if is_body and (s == 0 or n == "paint" or n == "accent" or n == "helmet"):
						continue
					if is_wheel and (n == "tyre_ring" or n == "rim"):
						continue
					var mat := base.duplicate() as StandardMaterial3D
					mat.set_meta("_enhanced", true)
					if n.contains("glass") or n.contains("window") or n.contains("windscreen") or n.contains("visor"):
						mat.albedo_color = mat.albedo_color.darkened(0.18)
						mat.roughness = 0.05
						mat.metallic = 0.28
						mat.metallic_specular = 0.92
						mat.clearcoat_enabled = true
						mat.clearcoat = 1.0
						mat.clearcoat_roughness = 0.02
					elif n.contains("chrome") or n.contains("rim") or n.contains("metal") or n.contains("exhaust") or n.contains("silver") or n.contains("alloy") or n.contains("gold"):
						mat.metallic = maxf(mat.metallic, 0.84)
						mat.roughness = minf(mat.roughness, 0.20)
						mat.metallic_specular = 0.85
					elif n.contains("tyre") or n.contains("tire") or n.contains("rubber") or (is_wheel and mat.albedo_color.get_luminance() < 0.16):
						mat.roughness = 0.88
						mat.metallic = 0.0
						mat.metallic_specular = 0.22
					elif n.contains("lamp") or n.contains("headlight") or n.contains("tail") or n.contains("light") or n.contains("brake"):
						mat.roughness = 0.14
						mat.clearcoat_enabled = true
						mat.clearcoat = 0.9
					elif not is_wheel and mat.albedo_color.get_luminance() > 0.08:
						mat.roughness = minf(mat.roughness, 0.36)
						mat.clearcoat_enabled = true
						mat.clearcoat = 0.65
						mat.clearcoat_roughness = 0.09
					mi.mesh.surface_set_material(s, mat)
		if child is Node3D:
			enhance_model_materials(child as Node3D)

static func apply_paint_to_body(body: MeshInstance3D, color: Color) -> StandardMaterial3D:
	var source := body.get_active_material(0) as StandardMaterial3D
	if source == null:
		return null
	var mat := source.duplicate() as StandardMaterial3D
	mat.albedo_color = color
	# Showroom automotive metallic clearcoat finish (reflects ProceduralSky IBL)
	mat.metallic = maxf(mat.metallic, 0.24)
	mat.roughness = 0.22
	mat.metallic_specular = 0.75
	mat.clearcoat_enabled = true
	mat.clearcoat = 1.0
	mat.clearcoat_roughness = 0.05
	body.set_surface_override_material(0, mat)
	return mat

static func apply_formula_livery(model: Node3D, livery_index: int = -1) -> StandardMaterial3D:
	var livery: Dictionary = RaceSettings.formula_livery_info(livery_index)
	var primary_color: Color = livery["primary"]
	var accent_color: Color = livery["accent"]
	var helmet_color: Color = livery["helmet"]
	var tyre_ring_color: Color = livery["tyre_ring"]
	var rim_color: Color = livery["rim"]
	var paint_metallic: float = float(livery.get("metallic", 0.34))
	var paint_roughness: float = float(livery.get("roughness", 0.25))
	var paint_mat: StandardMaterial3D = null

	var body := model.get_node_or_null("body") as MeshInstance3D
	if body != null and body.mesh != null:
		for s in body.mesh.get_surface_count():
			var base_mat := body.mesh.surface_get_material(s) as StandardMaterial3D
			var mat_name: String = base_mat.resource_name if base_mat != null else ""
			if mat_name == "paint" or (s == 0 and mat_name == ""):
				var mat := (base_mat.duplicate() if base_mat != null else StandardMaterial3D.new()) as StandardMaterial3D
				mat.albedo_color = primary_color
				mat.metallic = paint_metallic
				mat.roughness = paint_roughness
				mat.metallic_specular = 0.65
				mat.clearcoat_enabled = true
				mat.clearcoat = 1.0
				mat.clearcoat_roughness = 0.07
				body.set_surface_override_material(s, mat)
				paint_mat = mat
			elif mat_name == "accent":
				var mat := base_mat.duplicate() as StandardMaterial3D
				mat.albedo_color = accent_color
				mat.metallic = minf(paint_metallic + 0.06, 0.78)
				mat.roughness = clampf(paint_roughness, 0.18, 0.34)
				mat.clearcoat_enabled = true
				mat.clearcoat = 0.9
				mat.clearcoat_roughness = 0.09
				body.set_surface_override_material(s, mat)
			elif mat_name == "helmet":
				var mat := base_mat.duplicate() as StandardMaterial3D
				mat.albedo_color = helmet_color
				mat.metallic = 0.18
				mat.roughness = 0.18
				mat.clearcoat_enabled = true
				mat.clearcoat = 1.0
				mat.clearcoat_roughness = 0.06
				body.set_surface_override_material(s, mat)

	for wheel_name in ["wheel-front-left", "wheel-front-right", "wheel-back-left", "wheel-back-right"]:
		var wheel := model.get_node_or_null(wheel_name) as MeshInstance3D
		if wheel == null or wheel.mesh == null:
			continue
		for s in wheel.mesh.get_surface_count():
			var base_mat := wheel.mesh.surface_get_material(s) as StandardMaterial3D
			if base_mat == null:
				continue
			if base_mat.resource_name == "tyre_ring":
				var mat := base_mat.duplicate() as StandardMaterial3D
				mat.albedo_color = tyre_ring_color
				wheel.set_surface_override_material(s, mat)
			elif base_mat.resource_name == "rim":
				var mat := base_mat.duplicate() as StandardMaterial3D
				mat.albedo_color = rim_color
				wheel.set_surface_override_material(s, mat)

	return paint_mat

# Car choice: swap the model for another car's. 0 is the rally car the scene was built with,
# 1 is the classic coupé (coupe-model.gd), and 2..7 are glTF car models with their own hero paint.

const RALLY_PAINT := Color(1.0, 1.0, 1.0)
const RALLY_NUMBER_POSITION := Vector3(0.753, 0.502, 0.08)
const AMG_GT_PAINT := Color(0.58, 0.62, 0.68)
const AMG_GT_NUMBER_POSITION := Vector3(0.812, 0.495, -0.02)
const GT3_PAINT := Color(0.24, 0.76, 0.14)
const GT3_NUMBER_POSITION := Vector3(0.810, 0.495, 0.14)
const HURACAN_PAINT := Color(0.96, 0.74, 0.04)
const HURACAN_NUMBER_POSITION := Vector3(0.827, 0.465, 0.16)
const GTR_PAINT := Color(0.06, 0.42, 0.88)
const GTR_NUMBER_POSITION := Vector3(0.799, 0.515, 0.04)
const MUSTANG_PAINT := Color(0.92, 0.34, 0.04)
const MUSTANG_NUMBER_POSITION := Vector3(0.809, 0.525, 0.02)
const FORMULA_PAINT := Color(0.06, 0.68, 0.66)
const FORMULA_NUMBER_POSITION := Vector3(0.624, 0.375, -0.04)
var car_index: int = 0
var formula_livery: int = -1
var scene_paint_color: Color

static func create_car_spec(index: int, rally_paint: Color = RALLY_PAINT) -> Dictionary:
	match index:
		1:
			return {"model": CoupeModel.build(), "paint": CoupeModel.PAINT, "number_position": CoupeModel.NUMBER_POSITION}
		2:
			return {"model": preload("res://models/vehicle-amg-gt.glb").instantiate(), "paint": AMG_GT_PAINT, "number_position": AMG_GT_NUMBER_POSITION}
		3:
			return {"model": preload("res://models/vehicle-911-gt3.glb").instantiate(), "paint": GT3_PAINT, "number_position": GT3_NUMBER_POSITION}
		4:
			# The low bonnet and close-fitting front arches leave little suspension travel.
			return {"model": preload("res://models/vehicle-huracan.glb").instantiate(), "paint": HURACAN_PAINT,
				"number_position": HURACAN_NUMBER_POSITION, "body_travel": 0.10, "wheel_steer_angle": 0.34}
		5:
			return {"model": preload("res://models/vehicle-gtr-r34.glb").instantiate(), "paint": GTR_PAINT, "number_position": GTR_NUMBER_POSITION}
		6:
			return {"model": preload("res://models/vehicle-mustang.glb").instantiate(), "paint": MUSTANG_PAINT, "number_position": MUSTANG_NUMBER_POSITION}
		7:
			return {"model": preload("res://models/vehicle-formula.glb").instantiate(), "paint": FORMULA_PAINT, "number_position": FORMULA_NUMBER_POSITION}
		_:
			return {"model": preload("res://models/vehicle-rally.glb").instantiate(), "paint": rally_paint, "number_position": RALLY_NUMBER_POSITION}

# Standalone visual copy of a car (model + painted livery + door numbers), used by the showroom
static func build_showcase_car(index: int, number_text: String = "1", livery_index: int = -1) -> Node3D:
	var root := Node3D.new()
	var spec: Dictionary = create_car_spec(index, RALLY_PAINT)
	var model: Node3D = spec["model"]
	model.name = "Model"
	model.scale = Vector3.ONE * 0.72
	root.add_child(model)
	if index == RaceSettings.FORMULA_CAR_INDEX:
		apply_formula_livery(model, livery_index)
	else:
		var body := model.get_node_or_null("body") as MeshInstance3D
		if body != null:
			apply_paint_to_body(body, spec["paint"])
	enhance_model_materials(model)
	var kit := preload("res://scenes/rally-kit.tscn").instantiate() as Node3D
	kit.name = "RallyKit"
	kit.scale = Vector3.ONE * 0.72
	root.add_child(kit)
	var number_position: Vector3 = spec["number_position"]
	for side in ["NumberLeft", "NumberRight"]:
		var label := kit.get_node_or_null(side) as Label3D
		if label != null:
			label.text = number_text
			label.position = Vector3(signf(label.position.x) * number_position.x, number_position.y, number_position.z)
	return root

func use_car(index: int, livery_index: int = -1) -> void:
	var resolved_livery: int = livery_index if livery_index >= 0 else RaceSettings.formula_livery
	if index == car_index:
		if index == RaceSettings.FORMULA_CAR_INDEX and formula_livery != resolved_livery:
			set_formula_livery(resolved_livery)
		return
	if car_index == 0:
		scene_paint_color = paint_color
	car_index = index
	formula_livery = resolved_livery if index == RaceSettings.FORMULA_CAR_INDEX else -1
	ramp_lift = 0.0
	var car_audio := engine_sound as CarEngineAudio
	if car_audio != null:
		car_audio.use_profile(index)
	var old_model := vehicle_model.get_node("Model")
	vehicle_model.remove_child(old_model)
	old_model.queue_free()
	var spec: Dictionary = create_car_spec(index, scene_paint_color)
	var model: Node3D = spec["model"]
	paint_color = spec["paint"]
	body_travel = spec.get("body_travel", 1.0)
	wheel_steer_angle = spec.get("wheel_steer_angle", 1.0 / 1.5)
	var number_position: Vector3 = spec["number_position"]
	model.name = "Model"
	model.scale = Vector3.ONE * 0.72
	vehicle_model.add_child(model)
	vehicle_model.move_child(model, 0)
	vehicle_body = model.get_node_or_null("body")
	wheel_fl = model.get_node_or_null("wheel-front-left")
	wheel_fr = model.get_node_or_null("wheel-front-right")
	wheel_bl = model.get_node_or_null("wheel-back-left")
	wheel_br = model.get_node_or_null("wheel-back-right")
	for side in ["NumberLeft", "NumberRight"]:
		var label := get_node_or_null("Container/RallyKit/" + side) as Label3D
		if label != null:
			label.position = Vector3(signf(label.position.x) * number_position.x, number_position.y, number_position.z)
	apply_livery()
	set_render_layer(model)
	_sync_brake_lamp_layout()

func set_formula_livery(livery_index: int) -> void:
	formula_livery = posmod(livery_index, RaceSettings.FORMULA_LIVERIES.size())
	if car_index == RaceSettings.FORMULA_CAR_INDEX:
		apply_livery()

# Functions

func _physics_process(delta):

	check_car_contacts()
	raycast.position = sphere.position
	raycast.force_raycast_update()

	update_surface()

	handle_input(delta)

	update_hook(delta)

	update_items(delta)

	update_burn(delta)

	# Spin-out: the nose is turned by the hit and the car gets no throttle until it settles
	if spin_time > 0.0:
		spin_time -= delta
		input.z = 0.0
		vehicle_model.rotate_y(spin_speed * delta)
		spin_speed = lerpf(spin_speed, 0.0, delta * 2.0)

	update_events(delta)

	update_fuel(delta)

	var direction = sign(linear_speed)
	if direction == 0: direction = sign(input.z) if abs(input.z) > 0.1 else 1

	var steering_grip = clamp(abs(linear_speed), 0.2, 1.0)

	var target_angular = -input.x * steering_grip * 4 * direction
	if off_road: target_angular *= SURFACES[surface]["steer"]
	if loose_time > 0.0: target_angular *= LOOSE_STEER
	angular_speed = lerp(angular_speed, target_angular, delta * 4)

	vehicle_model.rotate_y(angular_speed * delta)

	# Ground alignment

	if raycast.is_colliding():
		if !colliding:
			if vehicle_body != null: vehicle_body.position = Vector3(0, 0.2 - 0.1 * body_travel, 0) # Bounce
			input.z = 0

		normal = raycast.get_collision_normal()

		# Orient model to colliding normal

		if normal.dot(vehicle_model.global_basis.y) > 0.5:
			var xform = align_with_y(vehicle_model.global_transform, normal)
			vehicle_model.global_transform = vehicle_model.global_transform.interpolate_with(xform, 0.2).orthonormalized()

	colliding = raycast.is_colliding()

	var target_speed = input.z

	if (target_speed < 0 and linear_speed > 0.01):
		linear_speed = lerp(linear_speed, 0.0, delta * 8)
	else:
		if (target_speed < 0):
			linear_speed = lerp(linear_speed, target_speed / 2, delta * 2)
		else:
			linear_speed = lerp(linear_speed, target_speed, delta * 6)

	acceleration = lerpf(acceleration, linear_speed + (abs(sphere.angular_velocity.length() * linear_speed) / 100), delta * 1)

	# Match vehicle model to physics sphere

	vehicle_model.position = sphere.position - Vector3(0, 0.65, 0)

	# Calculate vehicle model linear velocity

	linear_velocity = (vehicle_model.position - prev_position) / delta
	prev_position = vehicle_model.position
	fit_model_over_ramp(delta)

	# Visual and audio effects

	effect_engine(delta)
	effect_body(delta)
	effect_wheels(delta)
	effect_trails()
	effect_gravel(delta)
	effect_polish(delta)

func fit_model_over_ramp(delta: float) -> void:
	if not _has_ramps_checked:
		_has_ramps_checked = true
		_has_ramps = not get_tree().get_nodes_in_group("ramp_surface").is_empty()
	if not _has_ramps:
		return
	# The tyres and bumpers reach a ramp before the central rolling sphere does.
	# Lift the model for clearance while the sphere still controls driving and jumps.
	var state := get_world_3d().direct_space_state
	ramp_probe.collision_mask = raycast.collision_mask
	var lift := 0.0
	for wheel in [wheel_fl, wheel_fr, wheel_bl, wheel_br]:
		var tyre := wheel as MeshInstance3D
		if tyre != null:
			var radius := tyre.get_aabb().size.y * tyre.global_basis.y.length() * 0.5
			var bottom := tyre.global_position - Vector3.UP * radius
			lift = maxf(lift, ramp_clearance_at(state, bottom))
	var half_length := footprint_half_sizes().y
	for z in [-half_length, half_length]:
		var bumper: Vector3 = vehicle_model.to_global(Vector3(0, 0.10, z))
		lift = maxf(lift, ramp_clearance_at(state, bumper))
	ramp_lift = maxf(lift, move_toward(ramp_lift, 0.0, delta * 4.0))
	vehicle_model.global_position += Vector3.UP * ramp_lift

func ramp_clearance_at(state: PhysicsDirectSpaceState3D, point: Vector3) -> float:
	# Cast only near the model, so a bridge above an underpass can't lift the car below it.
	ramp_probe.from = point + Vector3.UP * 0.78
	ramp_probe.to = point + Vector3.UP * 0.135
	var hit := state.intersect_ray(ramp_probe)
	if hit.is_empty() or hit.normal.y < 0.4 or not hit.collider.is_in_group("ramp_surface"):
		return 0.0
	# The collision mesh sits 0.115 m above the visible ramp, with a little tyre inset.
	return hit.position.y - ramp_probe.to.y

# Handle input when vehicle is colliding with ground

func handle_input(delta):

	if controls_locked or burn_time > 0.0:
		input = Vector3.ZERO
	elif raycast.is_colliding():
		if ai_controlled:
			ai_steer(delta)
		else:
			input.x = Input.get_axis("left", "right")
			input.z = Input.get_axis("back", "forward")
		if off_road:
			input.z *= SURFACES[surface]["speed"]
		if boost_time > 0.0 and input.z > 0.0:
			input.z *= BOOST
		if fuel_enabled and fuel <= 0.0:
			input.z = clampf(input.z, -OUT_OF_FUEL_SPEED, OUT_OF_FUEL_SPEED)
		if pad_time > 0.0 and input.z > -0.1:
			input.z = maxf(input.z, PAD_BOOST)
		if nitro_time > 0.0:
			input.z = NITRO_BOOST
		if pit_limiter:
			input.z = clampf(input.z, -PIT_LIMIT, PIT_LIMIT)
	# During and just after a U-turn the car drives itself, the wrong way
	if (uturn_left > 0.0 or wrong_way_time > 0.0) and not controls_locked:
		input = Vector3(0.0, 0.0, 0.8)

	# With no grip (and on ice) the sphere keeps rolling the old way for longer. The drive is scaled
	# with the damping so top speed stays the same and only the grip changes.
	var damp: float = DRIVE_DAMP
	if off_road:
		damp = SURFACES[surface]["damp"]
	if loose_time > 0.0:
		damp = minf(damp, LOOSE_DAMP)
	sphere.angular_damp = damp
	sphere.angular_velocity += vehicle_model.get_global_transform().basis.x * (linear_speed * 100 * damp / DRIVE_DAMP) * delta

func set_ai_line(centres: PackedVector3Array, fast_line: PackedVector3Array = PackedVector3Array(), looped: bool = true) -> void:
	_ai_centres = centres
	_ai_fast_line = fast_line
	_ai_looped = looped
	_ai_line = null
	_ai_segment = -1

func ai_steer(delta: float) -> void:
	if _ai_line == null:
		var route := _ai_centres.duplicate()
		if route.is_empty():
			route = DrivingLine.round_tile_corners(waypoints)
		elif _ai_fast_line.size() == route.size():
			for i in route.size():
				route[i] = route[i].lerp(_ai_fast_line[i], ai_line_strength)
		_ai_line = DrivingLine.new(route, _ai_looped)
	if _ai_line.points.size() < 2:
		input = Vector3.ZERO
		return

	var heading: Vector3 = car_axes()[0]
	var pos := sphere.global_position - Vector3.UP * 0.5
	var speed := Vector2(sphere.linear_velocity.x, sphere.linear_velocity.z).length()
	var location := _ai_line.project(pos, heading, _ai_segment)
	_ai_segment = int(location.x)
	var distance := location.y
	var look_ahead := 2.6 + minf(speed, 18.0) * 0.34
	var target := _ai_line.point_at(distance + look_ahead)
	var tangent := _ai_line.point_at(distance + look_ahead + 1.0) - _ai_line.point_at(distance + look_ahead - 1.0)
	_ai_wander = fposmod(_ai_wander + delta * 1.65, TAU)
	var wander := (ai_aim_error if _ai_looped else minf(ai_aim_error, 0.18)) * sin(_ai_wander)
	target += tangent.cross(Vector3.UP).normalized() * wander
	var to_target := target - pos
	to_target.y = 0.0
	var error := atan2(to_target.dot(heading.cross(Vector3.UP)), to_target.dot(heading))
	var grip := clampf(absf(linear_speed), 0.2, 1.0)
	var curvature := 2.0 * sin(clampf(error, -PI * 0.5, PI * 0.5)) / maxf(to_target.length(), 2.0)
	var steer_rate := curvature * maxf(speed, 3.2) * ai_steer_gain
	if absf(error) < 1.15:
		var line_rate := ai_line_steering(distance, pos, heading, speed, wander)
		var precision := ai_line_strength if _ai_looped else 1.0
		steer_rate = lerpf(steer_rate, line_rate, precision)
	input.x = clampf(steer_rate / (4.0 * grip), -1.0, 1.0)
	input.z = ai_target_throttle(distance, speed, error)

# Look along the upcoming tangent and correct sideways drift on the current section.
func ai_line_steering(distance: float, pos: Vector3, heading: Vector3, speed: float, wander: float) -> float:
	var local_tangent := _ai_line.point_at(distance + 1.0) - _ai_line.point_at(distance - 1.0)
	var side := local_tangent.cross(Vector3.UP).normalized()
	var error := (_ai_line.point_at(distance) - pos).dot(side) + wander
	var drift := sphere.linear_velocity.dot(side)
	var preview := distance + speed * (0.42 if _ai_looped else 0.49)
	var ahead := _ai_line.point_at(preview + 1.5) - _ai_line.point_at(preview - 1.5)
	var heading_error := atan2(ahead.dot(heading.cross(Vector3.UP)), ahead.dot(heading))
	var correction := atan2(error - drift * 0.23, 2.1 + speed * 0.12)
	var desired_rate := (heading_error + correction) * ai_steer_gain * 2.8
	return desired_rate + (desired_rate + angular_speed) * 0.24

# Look far enough ahead to lift before a bend. Allow more speed on broader curves
# and during the exit once the tightest part is behind the car.
func ai_target_throttle(distance: float, speed: float, heading_error: float) -> float:
	const TARMAC_SPEED := 10.4
	var traction: float = minf(1.0, SURFACES[surface]["steer"]) if off_road else 1.0
	var cornering_limit := 25.0 if _ai_looped else 17.0
	var lateral_acceleration := lerpf(cornering_limit, 11.0, ai_corner_caution) * traction
	var limit_squared := pow(TARMAC_SPEED * ai_max_throttle, 2.0)
	for step in 7:
		var ahead := float(step) * 2.5
		var curvature := maxf(_ai_line.curvature_at(distance + ahead), 0.015)
		var braking_room := maxf(ahead - speed * 0.28, 0.0)
		limit_squared = minf(limit_squared, lateral_acceleration / curvature + braking_room * 10.0)
	var pace := maxf(0.28, sqrt(limit_squared) / TARMAC_SPEED)
	var recovery := smoothstep(0.35, 1.4, absf(heading_error))
	return lerpf(pace, 0.32, recovery)

func effect_body(delta):

	calculated_lean = lerp_angle(calculated_lean, -input.x / 5 * linear_speed, delta * 5)

	# Slightly tilt (and move) body based on acceleration and steering

	if vehicle_body != null:

		vehicle_body.rotation.x = lerp_angle(vehicle_body.rotation.x, (acceleration - linear_speed) * body_travel / 6, delta * 10)
		vehicle_body.rotation.z = calculated_lean * body_travel

		vehicle_body.position = vehicle_body.position.lerp(Vector3(0, 0.2, 0), delta * 5)

		# Loose ground rattles the body, more the faster the car goes
		if off_road and raycast.is_colliding():
			var t: float = Time.get_ticks_msec() * 0.001 + shake_phase
			var k: float = clampf(absf(linear_speed), 0.0, 1.0) * body_travel
			vehicle_body.rotation.x += (sin(t * 31.0) * 0.6 + sin(t * 53.0) * 0.4) * 0.012 * k
			vehicle_body.rotation.z += (sin(t * 27.0) * 0.6 + sin(t * 47.0) * 0.4) * 0.016 * k
			vehicle_body.position.y += absf(sin(t * 39.0)) * 0.025 * k

func effect_wheels(delta):

	# Rotate wheels based on acceleration

	for wheel in [wheel_fl, wheel_fr, wheel_bl, wheel_br]:
		if wheel != null:
			wheel.rotation.x += acceleration

	# Rotate front wheels based on steering direction

	if wheel_fl != null: wheel_fl.rotation.y = lerp_angle(wheel_fl.rotation.y, -input.x * wheel_steer_angle, delta * 10)
	if wheel_fr != null: wheel_fr.rotation.y = lerp_angle(wheel_fr.rotation.y, -input.x * wheel_steer_angle, delta * 10)

# Car-to-car contact
#
# The driving body is a sphere (so the car rolls on the road), but the sphere is much smaller than
# the car model. Cars therefore check each other's real footprint here, a rectangle the size of the
# model, so cars stop where their bodies meet. Each pair is handled once, by the car with the lower id.

# Half width and half length of the footprint, following the model's scale
func footprint_half_sizes() -> Vector2:
	var s: float = vehicle_model.get_node("Model").scale.x
	return Vector2(0.86 * s, 1.44 * s)

# Forward and right directions on the road
func car_axes() -> Array:
	var forward: Vector3 = vehicle_model.global_basis.x.cross(Vector3.UP)
	forward.y = 0.0
	forward = forward.normalized()
	var right: Vector3 = forward.cross(Vector3.UP).normalized()
	return [forward, right]

# Separating-axis test between two rectangles on the road.
# Returns {normal, depth} when they overlap, with normal pointing from this car to the other.
func footprint_overlap(other: Vehicle) -> Dictionary:
	if absf(sphere.global_position.y - other.sphere.global_position.y) > 2.2:
		return {}
	var half: Vector2 = footprint_half_sizes()
	var a_axes: Array = car_axes()
	var b_axes: Array = other.car_axes()
	var a_centre: Vector3 = sphere.global_position
	var b_centre: Vector3 = other.sphere.global_position
	a_centre.y = 0.0
	b_centre.y = 0.0
	var offset: Vector3 = b_centre - a_centre

	var best_depth: float = INF
	var best_normal: Vector3 = Vector3.ZERO
	for axis in [a_axes[0], a_axes[1], b_axes[0], b_axes[1]]:
		var ra: float = half.y * absf(axis.dot(a_axes[0])) + half.x * absf(axis.dot(a_axes[1]))
		var rb: float = half.y * absf(axis.dot(b_axes[0])) + half.x * absf(axis.dot(b_axes[1]))
		var d: float = offset.dot(axis)
		var overlap: float = ra + rb - absf(d)
		if overlap <= 0.0:
			return {}
		if overlap < best_depth:
			best_depth = overlap
			best_normal = axis * (1.0 if d >= 0.0 else -1.0)
	return {"normal": best_normal, "depth": best_depth}

var touching: Dictionary = {}   # ids of the cars this car (as the lower id) was touching last frame

func check_car_contacts() -> void:
	var now: Dictionary = {}
	for node in get_tree().get_nodes_in_group("vehicles"):
		var other := node as Vehicle
		if other == null or other == self or other.get_instance_id() < get_instance_id():
			continue
		var hit: Dictionary = footprint_overlap(other)
		if hit.is_empty():
			continue
		var id: int = other.get_instance_id()
		now[id] = true
		# A car flung by the hook passes through the car that flung it, and a respawned car through everyone
		if (ghost_time > 0.0 and ghost_with == other) or (other.ghost_time > 0.0 and other.ghost_with == self):
			continue
		if respawn_ghost > 0.0 or other.respawn_ghost > 0.0:
			continue
		# The push-apart runs every frame, but the impulse and spin only on the first frame of a contact
		resolve_car_contact(other, hit["normal"], hit["depth"], not touching.has(id))
	touching = now

func resolve_car_contact(other: Vehicle, n: Vector3, depth: float, first_frame: bool) -> void:
	# How hard each car is driving into the other
	var my_in: float = maxf(sphere.linear_velocity.dot(n), 0.0)
	var their_in: float = maxf(-other.sphere.linear_velocity.dot(n), 0.0)
	var total: float = my_in + their_in

	# The rammer is treated as much heavier: it keeps its line and most of its speed, and the car it
	# hits takes the impact. When neither is clearly the rammer, it is shared evenly.
	var my_share: float = 0.5   # share of the impact this car takes
	if my_in > their_in * 1.3 + 0.2:
		my_share = 0.15
	elif their_in > my_in * 1.3 + 0.2:
		my_share = 0.85

	# Separate the footprints, moving the car that was hit further
	sphere.global_position -= n * depth * my_share
	other.sphere.global_position += n * depth * (1.0 - my_share)

	# Cancel the closing speed every frame, so a car pushing into another shoves it along instead of
	# stopping dead. The first frame adds a little bounce.
	var closing: float = (sphere.linear_velocity - other.sphere.linear_velocity).dot(n)
	if closing > 0.0:
		var dv: float = closing * (1.25 if first_frame else 1.0)
		sphere.apply_central_impulse(-n * dv * my_share * sphere.mass)
		other.sphere.apply_central_impulse(n * dv * (1.0 - my_share) * other.sphere.mass)

	if not first_frame or total < 0.8:
		return

	# Only the car that was hit spins, and only from a real knock. The rammer never loses control.
	# An even head-on needs a big hit to spin both, and spins them less.
	var my_hit: float = total * my_share
	var their_hit: float = total * (1.0 - my_share)
	if my_share > 0.5 and my_hit > 1.0:
		spin_from_hit(self, other, my_hit)
	elif my_share < 0.5 and their_hit > 1.0:
		spin_from_hit(other, self, their_hit)
	elif my_share == 0.5 and total > 4.0:
		spin_from_hit(self, other, my_hit * 0.5)
		spin_from_hit(other, self, their_hit * 0.5)
	_play_impact(total)
	other._play_impact(total)
	if total >= 1.2:
		var mid_pt: Vector3 = (sphere.global_position + other.sphere.global_position) * 0.5
		_emit_sparks(mid_pt)
		if not ai_controlled or not other.ai_controlled:
			var view := get_parent().get_node_or_null("View")
			if view != null and view.has_method("add_shake"):
				view.add_shake(clampf(total * 0.045, 0.06, 0.28))

# The victim spins away from the side that was hit. A hit on the front or back barely twists it.
# Bigger hits spin it faster and keep it off the throttle longer.
func spin_from_hit(victim: Vehicle, attacker: Vehicle, received: float) -> void:
	var right: Vector3 = victim.car_axes()[1]
	var half: Vector2 = victim.footprint_half_sizes()
	var lateral: float = (attacker.sphere.global_position - victim.sphere.global_position).dot(right)
	var side: float = clampf(lateral / half.x, -1.0, 1.0)
	var direction: float = 1.0 if side >= 0.0 else -1.0
	var amount: float = clampf(received * 1.5, 0.0, 4.5)
	# Other car on our right pushes the nose left, which is positive yaw
	victim.spin_out(direction * (0.3 + absf(side)) * amount, clampf(0.3 + received * 0.15, 0.3, 1.0))

func spin_out(speed: float, duration: float) -> void:
	spin_speed = speed
	spin_time = duration

func _play_impact(strength: float) -> void:
	if impact_sound.playing:
		return
	impact_sound.volume_db = clampf(remap(strength, 0.0, 6.0, -20.0, 0.0), -20.0, 0.0)
	impact_sound.play()

# Grappling hook
#
# With the grapple selected, press E with a car ahead of you in range. A claw flies out, clamps onto
# their rear wing and flings them backwards and out of your lane, spinning. Pressing E with no car in
# range fires the claw straight ahead and reels it back in (short cooldown) and keeps the grapple.

func make_hook_visuals() -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.05
	cylinder.bottom_radius = 0.05
	cylinder.height = 1.0
	cylinder.radial_segments = 6
	var rope_material := StandardMaterial3D.new()
	rope_material.albedo_color = Color(0.15, 0.15, 0.16, 1.0)
	rope_material.roughness = 0.6
	cylinder.material = rope_material
	rope_mesh = MeshInstance3D.new()
	rope_mesh.mesh = cylinder
	rope_mesh.top_level = true
	rope_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rope_mesh.visible = false
	add_child(rope_mesh)

	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.22, 0.23, 0.25, 1.0)
	metal.metallic = 0.7
	metal.roughness = 0.35
	var accent := StandardMaterial3D.new()
	accent.albedo_color = Color(1.0, 0.75, 0.1, 1.0)
	accent.roughness = 0.4
	accent.emission_enabled = true
	accent.emission = Color(1.0, 0.6, 0.05, 1.0)
	accent.emission_energy_multiplier = 0.4

	# The claw points along its -Z: a hub, a yellow cap at the back, three hinged prongs in front
	claw = Node3D.new()
	claw.top_level = true
	claw.visible = false
	add_child(claw)
	var body := Node3D.new()
	body.scale = Vector3.ONE * 1.5
	claw.add_child(body)

	var hub_mesh := CylinderMesh.new()
	hub_mesh.top_radius = 0.08
	hub_mesh.bottom_radius = 0.1
	hub_mesh.height = 0.16
	hub_mesh.material = metal
	var hub := MeshInstance3D.new()
	hub.mesh = hub_mesh
	hub.rotation.x = PI / 2.0
	body.add_child(hub)

	var cap_mesh := SphereMesh.new()
	cap_mesh.radius = 0.075
	cap_mesh.height = 0.15
	cap_mesh.material = accent
	var cap := MeshInstance3D.new()
	cap.mesh = cap_mesh
	cap.position = Vector3(0, 0, 0.08)
	body.add_child(cap)

	var prong_mesh := BoxMesh.new()
	prong_mesh.size = Vector3(0.05, 0.045, 0.26)
	prong_mesh.material = accent
	var tip_mesh := BoxMesh.new()
	tip_mesh.size = Vector3(0.05, 0.11, 0.05)
	tip_mesh.material = metal
	for i in 3:
		var pivot := Node3D.new()
		pivot.rotation.z = TAU * i / 3.0
		body.add_child(pivot)
		var hinge := Node3D.new()
		hinge.position = Vector3(0, 0.07, -0.06)
		pivot.add_child(hinge)
		var prong := MeshInstance3D.new()
		prong.mesh = prong_mesh
		prong.position = Vector3(0, 0, -0.13)
		hinge.add_child(prong)
		var tip := MeshInstance3D.new()
		tip.mesh = tip_mesh
		tip.position = Vector3(0, -0.04, -0.255)   # hooks inward at the end of the prong
		hinge.add_child(tip)
		claw_hinges.append(hinge)

# Where the rope leaves our car (front of the bonnet) and where the claw grabs a car (its rear wing)
func hook_origin() -> Vector3:
	return vehicle_model.to_global(Vector3(0, 0.48, 0.95))

func hook_grab_point() -> Vector3:
	return hook_target.vehicle_model.to_global(Vector3(0, 0.8, -0.62))

func update_hook(delta: float) -> void:
	hook_cooldown = maxf(hook_cooldown - delta, 0.0)
	ghost_time = maxf(ghost_time - delta, 0.0)

	if hook_state == Hook.IDLE:
		return
	if hook_target != null and not is_instance_valid(hook_target):
		hook_target = null
		hook_state = Hook.RETURNING

	match hook_state:
		Hook.FLYING:
			var dest: Vector3 = hook_grab_point() if hook_target != null else hook_miss_point
			claw_position = claw_position.move_toward(dest, CLAW_SPEED * delta)
			claw_open = move_toward(claw_open, 1.0, delta * 6.0)
			if claw_position.distance_to(dest) < 0.05:
				if hook_target != null:
					hook_state = Hook.CLOSING
					hook_timer = CLAW_CLOSE_TIME
				else:
					hook_state = Hook.RETURNING
			elif claw_position.distance_to(hook_origin()) > HOOK_RANGE * 1.5:
				hook_target = null
				hook_state = Hook.RETURNING
		Hook.CLOSING:
			claw_position = hook_grab_point()
			claw_open = move_toward(claw_open, 0.0, delta / CLAW_CLOSE_TIME)
			hook_timer -= delta
			if hook_timer <= 0.0:
				fling_target()
				hook_state = Hook.YANKING
				hook_timer = YANK_TIME
		Hook.YANKING:
			claw_position = hook_grab_point()
			hook_timer -= delta
			if hook_timer <= 0.0:
				hook_target = null
				hook_state = Hook.RETURNING
		Hook.RETURNING:
			claw_open = move_toward(claw_open, 0.4, delta * 4.0)
			claw_position = claw_position.move_toward(hook_origin(), CLAW_RETURN_SPEED * delta)
			if claw_position.distance_to(hook_origin()) < 0.1:
				hook_state = Hook.IDLE
				claw.visible = false
				rope_mesh.visible = false
				return

	draw_hook()

func can_fire_hook() -> bool:
	return hook_state == Hook.IDLE and hook_cooldown <= 0.0 and spin_time <= 0.0 and burn_time <= 0.0 and not controls_locked

func fire_hook(target: Vehicle) -> void:
	hook_target = target
	claw_position = hook_origin()
	claw_open = 0.3
	claw.visible = true
	hook_state = Hook.FLYING
	if target != null:
		hook_cooldown = HOOK_COOLDOWN
		var rel: Vector3 = target.sphere.global_position - sphere.global_position
		hook_side = 1.0 if car_axes()[1].dot(rel) >= 0.0 else -1.0
	else:
		hook_cooldown = HOOK_MISS_COOLDOWN
		hook_miss_point = hook_origin() + car_axes()[0] * HOOK_MISS_RANGE

# Throw the grabbed car backwards past us, out to the side it was on, with a hop and a spin
func fling_target() -> void:
	var forward: Vector3 = car_axes()[0]
	var right: Vector3 = car_axes()[1]
	var body: RigidBody3D = hook_target.sphere
	var wanted: Vector3 = sphere.linear_velocity - forward * FLING_BACK + right * hook_side * FLING_SIDE
	wanted.y = FLING_UP
	body.apply_central_impulse((wanted - body.linear_velocity) * body.mass)
	hook_target.linear_speed = 0.0
	hook_target.spin_out(hook_side * 7.0, 0.9)
	hook_target._play_impact(5.0)
	ghost_with = hook_target
	ghost_time = GHOST_TIME

func draw_hook() -> void:
	var origin: Vector3 = hook_origin()
	var dir: Vector3 = claw_position - origin
	dir.y = 0.0
	if dir.length() < 0.05:
		dir = car_axes()[0]
	dir = dir.normalized()
	# claw_position is where the tips are; the claw body sits behind them
	claw.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), claw_position - dir * 0.45)
	for hinge in claw_hinges:
		hinge.rotation.x = lerpf(-0.3, 0.8, claw_open)
	draw_rope(origin, claw_position - dir * 0.55)

# The best car to grab: anywhere in a wide arc ahead of us and within range. The claw homes in on
# it, so no real aiming is needed. Closer and more central cars are preferred.
const HOOK_ARC_DEG: float = 50.0

func find_hook_target() -> Vehicle:
	var forward: Vector3 = car_axes()[0]
	var min_dot: float = cos(deg_to_rad(HOOK_ARC_DEG))
	var best: Vehicle = null
	var best_score: float = INF
	for node in get_tree().get_nodes_in_group("vehicles"):
		var other := node as Vehicle
		if other == null or other == self or not other.can_be_hit():
			continue
		var rel: Vector3 = other.sphere.global_position - sphere.global_position
		if absf(rel.y) > 3.5:
			continue
		rel.y = 0.0
		var dist: float = rel.length()
		if dist < 1.0 or dist > HOOK_RANGE:
			continue
		var facing: float = rel.normalized().dot(forward)
		if facing < min_dot:
			continue
		var score: float = dist * (2.0 - facing)
		if score < best_score:
			best = other
			best_score = score
	return best

# Stretch the rope mesh between two world points
func draw_rope(start_point: Vector3, end_point: Vector3) -> void:
	var span: Vector3 = end_point - start_point
	var span_length: float = span.length()
	if span_length < 0.01:
		rope_mesh.visible = false
		return
	var dir: Vector3 = span / span_length
	var helper: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.FORWARD
	var x_axis: Vector3 = helper.cross(dir).normalized()
	var z_axis: Vector3 = x_axis.cross(dir).normalized()
	rope_mesh.global_transform = Transform3D(Basis(x_axis, dir * span_length, z_axis), (start_point + end_point) * 0.5)
	rope_mesh.visible = true

# Engine sounds

func effect_engine(delta: float) -> void:
	var car_audio := engine_sound as CarEngineAudio
	if car_audio != null:
		var forward_speed := sphere.linear_velocity.dot(vehicle_model.global_basis.z)
		var throttle := -input.z if forward_speed < -0.5 else input.z
		var shifting := colliding and not controls_locked and spin_time <= 0.0
		car_audio.update_engine(delta, forward_speed, throttle, ai_controlled, shifting, out_of_fuel())
		return

	var speed_factor = clamp(abs(linear_speed), 0.0, 1.0)
	var throttle_factor = clamp(abs(input.z), 0.0, 1.0)

	var target_volume = remap(speed_factor + (throttle_factor * 0.5), 0.0, 1.5, -15.0, -5.0)

	var target_pitch = remap(speed_factor, 0.0, 1.0, 0.5, 3)
	if throttle_factor > 0.1: target_pitch += 0.2

	# An empty tank coughs and splutters
	if out_of_fuel() and throttle_factor > 0.1:
		target_pitch *= 0.8
		if randf() < 0.25:
			target_volume -= randf_range(6.0, 14.0)

	engine_sound.volume_db = lerp(engine_sound.volume_db, target_volume, delta * 5.0)
	engine_sound.pitch_scale = lerp(engine_sound.pitch_scale, target_pitch, delta * 2.0)

# Show trails (and play skid sound)

func effect_trails():

	var drift_intensity = abs(linear_speed - acceleration) + (abs(calculated_lean) * 2.0)
	# With no grip, or while spinning round, smoke whenever the car is moving sideways to where it points
	if loose_time > 0.0 or uturn_left > 0.0 or spin_time > 0.0:
		var ground_velocity := Vector3(sphere.linear_velocity.x, 0.0, sphere.linear_velocity.z)
		if ground_velocity.length() > 2.0:
			drift_intensity += (1.0 - absf(ground_velocity.normalized().dot(car_axes()[0]))) * 2.0
	var should_emit = drift_intensity > 0.25

	# Off the tarmac the dust replaces the tyre smoke
	if trail_left != null: trail_left.emitting = should_emit and not off_road
	if trail_right != null: trail_right.emitting = should_emit and not off_road

	var target_volume = -80.0
	var target_pitch: float = clamp(abs(linear_speed), 1.0, 3.0)
	if off_road and raycast.is_colliding():
		# A low crunch that grows with speed and sliding
		var crunch: float = clampf(absf(linear_speed) + drift_intensity * 0.5, 0.0, 1.5)
		target_volume = remap(crunch, 0.0, 1.5, -30.0, -6.0)
		target_pitch = 0.5 + crunch * 0.25
	elif should_emit: target_volume = remap(clamp(drift_intensity, 0.25, 2.0), 0.25, 2.0, -10.0, 0.0)

	screech_sound.pitch_scale = lerp(screech_sound.pitch_scale, target_pitch, 0.1)
	screech_sound.volume_db = lerp(screech_sound.volume_db, target_volume, 10.0 * get_physics_process_delta_time())

# Off-road
#
# A track with loose surfaces has a node in the "gravel_stage" group that says where they are: a
# StageBuilder only knows gravel (is_gravel), a CircuitBuilder knows every kind (surface_at). Off the
# tarmac the rear wheels throw clods up behind the car, a cloud trails behind it, and landing a jump
# throws up a big puff, all in the colours of the ground.

func update_surface() -> void:
	if not gravel_checked:
		gravel_checked = true
		# The stage from this car's own track (the menu can briefly hold two tracks while swapping)
		for node in get_tree().get_nodes_in_group("gravel_stage"):
			if node.owner == owner:
				gravel_stage = node
	var now: int = Surface.TARMAC
	if is_instance_valid(gravel_stage):
		if gravel_stage.has_method("surface_at"):
			now = gravel_stage.surface_at(sphere.global_position)
		elif gravel_stage.is_gravel(sphere.global_position):
			now = Surface.GRAVEL
	if now != surface:
		surface = now
		off_road = surface != Surface.TARMAC
		if off_road:
			set_muck_colours(surface)

# Clods, dust and landing puffs in the colours of this surface
func set_muck_colours(kind: int) -> void:
	var info: Dictionary = SURFACES[kind]
	if not _muck_ramps.has(kind):
		var soil := Gradient.new()
		soil.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		soil.colors = PackedColorArray([info["dark"], info["dark"].lerp(info["light"], 0.5), info["light"]])
		var ramp := GradientTexture1D.new()
		ramp.gradient = soil
		_muck_ramps[kind] = ramp
	clod_process.color_initial_ramp = _muck_ramps[kind]
	dust_process.color = info["dust"]
	var puff: Color = info["dust"]
	puff.a = minf(puff.a + 0.2, 1.0)
	puff_process.color = puff

func make_gravel_effects() -> void:
	# Clods: little tumbling chunks of soil flicked up and back off each rear tyre
	var soil := Gradient.new()
	soil.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	soil.colors = PackedColorArray([SOIL_DARK, SOIL_DARK.lerp(SOIL_LIGHT, 0.5), SOIL_LIGHT])
	var soil_ramp := GradientTexture1D.new()
	soil_ramp.gradient = soil

	clod_process = ParticleProcessMaterial.new()
	clod_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	clod_process.emission_box_extents = Vector3(0.12, 0.02, 0.06)
	clod_process.direction = Vector3(0, 1.0, -1)
	clod_process.spread = 28.0
	clod_process.initial_velocity_min = 2.5
	clod_process.initial_velocity_max = 6.5
	clod_process.gravity = Vector3(0, -15, 0)
	clod_process.damping_min = 0.4
	clod_process.damping_max = 1.0
	clod_process.angular_velocity_min = -720.0
	clod_process.angular_velocity_max = 720.0
	clod_process.angle_min = -180.0
	clod_process.angle_max = 180.0
	clod_process.scale_min = 0.6
	clod_process.scale_max = 1.5
	clod_process.color_initial_ramp = soil_ramp

	var clod_material := StandardMaterial3D.new()
	clod_material.vertex_color_use_as_albedo = true
	clod_material.vertex_color_is_srgb = true
	clod_material.roughness = 1.0
	var clod_mesh := BoxMesh.new()
	clod_mesh.size = Vector3(0.11, 0.09, 0.12)
	clod_mesh.material = clod_material

	for x in [0.55, -0.55]:
		var emitter := GPUParticles3D.new()
		emitter.position = Vector3(x, 0.1, -0.66)
		emitter.amount = 64
		emitter.lifetime = 0.8
		emitter.randomness = 0.4
		emitter.fixed_fps = 60
		emitter.local_coords = false
		emitter.emitting = false
		emitter.process_material = clod_process
		emitter.draw_pass_1 = clod_mesh
		emitter.visibility_aabb = AABB(Vector3(-8, -3, -8), Vector3(16, 8, 16))
		vehicle_model.add_child(emitter)
		clods.append(emitter)

	# Dust: soft billboards that hang in the air behind the car and slowly spread out
	var dust_material := StandardMaterial3D.new()
	dust_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust_material.vertex_color_use_as_albedo = true
	dust_material.vertex_color_is_srgb = true
	dust_material.albedo_texture = preload("res://sprites/smoke.png")
	dust_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dust_material.billboard_keep_scale = true
	dust_material.disable_receive_shadows = true
	dust_material.proximity_fade_enabled = true
	dust_material.proximity_fade_distance = 0.4
	var dust_mesh := QuadMesh.new()
	dust_mesh.material = dust_material

	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.0))
	var grow_texture := CurveTexture.new()
	grow_texture.curve = grow
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 0.0))
	fade.add_point(Vector2(0.15, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	var fade_texture := CurveTexture.new()
	fade_texture.curve = fade

	dust_process = ParticleProcessMaterial.new()
	dust_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	dust_process.emission_box_extents = Vector3(0.6, 0.05, 0.1)
	dust_process.direction = Vector3(0, 0.6, -1)
	dust_process.spread = 35.0
	dust_process.initial_velocity_min = 0.6
	dust_process.initial_velocity_max = 2.0
	dust_process.gravity = Vector3(0, 0.5, 0)
	dust_process.damping_min = 1.2
	dust_process.damping_max = 2.0
	dust_process.angle_min = -180.0
	dust_process.angle_max = 180.0
	dust_process.scale_min = 1.1
	dust_process.scale_max = 2.3
	dust_process.scale_curve = grow_texture
	dust_process.alpha_curve = fade_texture
	dust_process.color = DUST

	dust = GPUParticles3D.new()
	dust.position = Vector3(0, 0.2, -0.8)
	dust.amount = 56
	dust.lifetime = 1.6
	dust.fixed_fps = 60
	dust.local_coords = false
	dust.emitting = false
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.process_material = dust_process
	dust.draw_pass_1 = dust_mesh
	dust.visibility_aabb = AABB(Vector3(-10, -3, -10), Vector3(20, 10, 20))
	vehicle_model.add_child(dust)

	# Landing a jump: one burst of dust and soil out to all sides
	puff_process = dust_process.duplicate() as ParticleProcessMaterial
	puff_process.emission_box_extents = Vector3(0.8, 0.05, 1.1)
	puff_process.direction = Vector3(0, 0.25, 0)
	puff_process.spread = 180.0
	puff_process.initial_velocity_min = 1.5
	puff_process.initial_velocity_max = 3.5
	puff_process.scale_min = 1.4
	puff_process.scale_max = 2.6
	puff_process.color = Color(DUST.r, DUST.g, DUST.b, 0.8)

	landing_puff = GPUParticles3D.new()
	landing_puff.position = Vector3(0, 0.15, 0)
	landing_puff.amount = 28
	landing_puff.lifetime = 1.3
	landing_puff.one_shot = true
	landing_puff.explosiveness = 0.95
	landing_puff.fixed_fps = 60
	landing_puff.local_coords = false
	landing_puff.emitting = false
	landing_puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	landing_puff.process_material = puff_process
	landing_puff.draw_pass_1 = dust_mesh
	landing_puff.visibility_aabb = AABB(Vector3(-10, -3, -10), Vector3(20, 10, 20))
	vehicle_model.add_child(landing_puff)

func effect_gravel(delta: float) -> void:
	var grounded: bool = raycast.is_colliding()
	if not grounded:
		air_time += delta
	else:
		if air_time > 0.25 and off_road:
			landing_puff.restart()
		air_time = 0.0

	var ground_speed: float = Vector2(sphere.linear_velocity.x, sphere.linear_velocity.z).length()
	var slide: float = absf(linear_speed - acceleration) + absf(calculated_lean) * 2.0
	var active: bool = off_road and grounded and ground_speed > 1.0
	# More soil when fast, when sliding, and when spinning the wheels away from a standstill
	var intensity: float = clampf(ground_speed / 10.0, 0.0, 1.0) * 0.65 + clampf(slide, 0.0, 1.0) * 0.45
	if input.z > 0.5 and ground_speed < 5.0:
		intensity += 0.3
	for emitter in clods:
		emitter.emitting = active
		emitter.amount_ratio = clampf(intensity, 0.2, 1.0)
	dust.emitting = active and ground_speed > 2.0
	dust.amount_ratio = clampf(intensity, 0.3, 1.0)

# Random race events
#
# race-events.gd picks the event; these are what it does to each car.

func make_event_effects() -> void:
	# Mega boost: flames out of the two exhausts. Additive, so they glow.
	var fire := Gradient.new()
	fire.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	fire.colors = PackedColorArray([Color(0.6, 0.7, 1.0, 0.55), Color(1.0, 0.55, 0.12, 0.45), Color(0.9, 0.2, 0.03, 0.3), Color(0.3, 0.05, 0.0, 0.0)])
	var fire_ramp := GradientTexture1D.new()
	fire_ramp.gradient = fire
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.25))
	var shrink_texture := CurveTexture.new()
	shrink_texture.curve = shrink

	var flame_process := ParticleProcessMaterial.new()
	flame_process.direction = Vector3(0, 0.15, -1)
	flame_process.spread = 7.0
	flame_process.initial_velocity_min = 5.0
	flame_process.initial_velocity_max = 8.0
	flame_process.gravity = Vector3(0, 1.0, 0)
	flame_process.damping_min = 4.0
	flame_process.damping_max = 6.0
	flame_process.scale_min = 0.22
	flame_process.scale_max = 0.38
	flame_process.scale_curve = shrink_texture
	flame_process.color_ramp = fire_ramp
	boost_flame_process = flame_process

	# Nitro burns hotter: longer, bluer jets
	nitro_flame_process = flame_process.duplicate() as ParticleProcessMaterial
	var blue := Gradient.new()
	blue.offsets = PackedFloat32Array([0.0, 0.3, 0.65, 1.0])
	blue.colors = PackedColorArray([Color(0.9, 0.97, 1.0, 0.75), Color(0.35, 0.65, 1.0, 0.6), Color(0.2, 0.3, 1.0, 0.3), Color(0.05, 0.05, 0.4, 0.0)])
	var blue_ramp := GradientTexture1D.new()
	blue_ramp.gradient = blue
	nitro_flame_process.color_ramp = blue_ramp
	nitro_flame_process.initial_velocity_min = 8.0
	nitro_flame_process.initial_velocity_max = 12.0
	nitro_flame_process.scale_min = 0.3
	nitro_flame_process.scale_max = 0.5

	var flame_material := StandardMaterial3D.new()
	flame_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flame_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_material.vertex_color_use_as_albedo = true
	flame_material.albedo_texture = preload("res://sprites/smoke.png")
	flame_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	flame_material.disable_receive_shadows = true
	var flame_mesh := QuadMesh.new()
	flame_mesh.material = flame_material

	for x in [0.28, -0.28]:
		var emitter := GPUParticles3D.new()
		emitter.position = Vector3(x, 0.24, -0.98)
		emitter.amount = 14
		emitter.lifetime = 0.2
		emitter.fixed_fps = 60
		emitter.local_coords = true   # a short jet that stays on the exhaust, not a trail
		emitter.emitting = false
		emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		emitter.process_material = flame_process
		emitter.draw_pass_1 = flame_mesh
		emitter.visibility_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, 6, 12))
		vehicle_model.add_child(emitter)
		flames.append(emitter)

	# Nightfall: two headlights and a red glow at the back, off until it gets dark
	for x in [0.42, -0.42]:
		var lamp := SpotLight3D.new()
		lamp.position = Vector3(x, 0.45, 0.9)
		lamp.rotation = Vector3(-0.12, PI, 0.0)   # spotlights shine down -z; the car faces +z
		lamp.light_color = Color(1.0, 0.95, 0.82)
		lamp.light_energy = 0.0
		lamp.spot_range = 24.0
		lamp.spot_angle = 26.0
		lamp.spot_attenuation = 0.6
		lamp.visible = false
		vehicle_model.add_child(lamp)
		headlights.append(lamp)
	var tail := OmniLight3D.new()
	tail.position = Vector3(0, 0.5, -1.1)
	tail.light_color = Color(1.0, 0.1, 0.05)
	tail.light_energy = 0.0
	tail.omni_range = 2.5
	tail.visible = false
	vehicle_model.add_child(tail)
	headlights.append(tail)

func update_events(delta: float) -> void:
	boost_time = maxf(boost_time - delta, 0.0)
	wrong_way_time = maxf(wrong_way_time - delta, 0.0)
	if loose_time > 0.0:
		loose_time -= delta
		update_spin_risk(delta)
	else:
		spin_risk = 0.0
	if uturn_left > 0.0:
		var step: float = minf(uturn_left, PI / UTURN_TIME * delta)
		vehicle_model.rotate_y(step * uturn_dir)
		uturn_left -= step
		if uturn_left <= 0.0:
			wrong_way_time = WRONG_WAY_TIME
	pad_time = maxf(pad_time - delta, 0.0)
	var nitro_on: bool = nitro_time > 0.0 or pad_time > 0.0
	var flaming: bool = nitro_on or (boost_time > 0.0 and input.z > 0.1)
	var process: ParticleProcessMaterial = nitro_flame_process if nitro_on else boost_flame_process
	for emitter in flames:
		emitter.emitting = flaming
		if emitter.process_material != process:
			emitter.process_material = process

# No grip: too much lock at speed for too long and the tail comes round
func update_spin_risk(delta: float) -> void:
	var hard: float = absf(input.x) * clampf(absf(linear_speed), 0.0, 1.0)
	if raycast.is_colliding() and spin_time <= 0.0 and uturn_left <= 0.0 and hard > LOOSE_GRIP:
		spin_risk += (hard - LOOSE_GRIP) * LOOSE_RISK_RATE * delta
	else:
		spin_risk = maxf(spin_risk - LOOSE_RECOVER * delta, 0.0)
	if spin_risk >= spin_limit:
		spin_risk = 0.0
		spin_limit = randf_range(0.7, 1.1)
		# The nose keeps going the way it was turning: anything from a half to most of a full spin
		spin_out(-signf(input.x) * randf_range(7.0, 14.0), 0.9)

# Spin the car round 180 degrees; it then drives the wrong way for a moment before control returns
func start_uturn() -> void:
	uturn_left = PI
	uturn_dir = 1.0 if randf() < 0.5 else -1.0
	angular_speed = 0.0

# Brightness 0 (day, lights off) to 1 (full night)
func set_headlights(amount: float) -> void:
	_headlights_amount = amount
	var effective: float = maxf(amount, _night_lights_floor)
	for lamp in headlights:
		lamp.visible = effective > 0.01
		lamp.light_energy = effective * (2.5 if lamp is OmniLight3D else 9.0)

func _check_dark_theme_lights() -> void:
	var track_node := get_parent().get_node_or_null("Track") if get_parent() != null else null
	if track_node != null and "theme_id" in track_node:
		var tid: String = str(track_node.get("theme_id"))
		if GraphicsSettings.is_dark_theme(tid):
			_night_lights_floor = 0.65 if tid == "neon_tokyo" or tid == "space" else 0.35
			set_headlights(_headlights_amount)

static func _get_contact_shadow_texture() -> ImageTexture:
	if _contact_shadow_tex != null:
		return _contact_shadow_tex
	var n: int = 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u: float = (float(x) + 0.5) / float(n) * 2.0 - 1.0
			var v: float = (float(y) + 0.5) / float(n) * 2.0 - 1.0
			# Soft rounded-rectangle shadow matching a car's footprint
			var qx: float = maxf(absf(u) - 0.32, 0.0)
			var qy: float = maxf(absf(v) - 0.44, 0.0)
			var d: float = sqrt(qx * qx + qy * qy) / 0.58
			var a: float = pow(clampf(1.0 - d, 0.0, 1.0), 1.8) * 0.68
			img.set_pixel(x, y, Color(0.0, 0.0, 0.0, a))
	_contact_shadow_tex = ImageTexture.create_from_image(img)
	return _contact_shadow_tex

func make_polish_effects() -> void:
	# 1. Underbody contact shadow quad: grounds the car visually on every quality tier
	_contact_shadow_mat = StandardMaterial3D.new()
	_contact_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_contact_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_contact_shadow_mat.albedo_texture = _get_contact_shadow_texture()
	_contact_shadow_mat.albedo_color = Color(1, 1, 1, 0.85)
	_contact_shadow_mat.no_depth_test = false
	var quad := PlaneMesh.new()
	quad.size = Vector2(1.85, 3.05)
	quad.material = _contact_shadow_mat
	_contact_shadow = MeshInstance3D.new()
	_contact_shadow.name = "ContactShadow"
	_contact_shadow.mesh = quad
	_contact_shadow.position = Vector3(0.0, 0.04, 0.02)
	_contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vehicle_model.add_child(_contact_shadow)

	# 2. Working emissive rear brake light strips (dual lamps on GT/Rally, central FIA rain/ERS light on Formula!)
	_brake_mat = StandardMaterial3D.new()
	_brake_mat.albedo_color = Color(0.42, 0.04, 0.04)
	_brake_mat.roughness = 0.2
	_brake_mat.emission_enabled = true
	_brake_mat.emission = Color(1.0, 0.08, 0.04)
	_brake_mat.emission_energy_multiplier = 0.25
	var lamp_mesh := BoxMesh.new()
	lamp_mesh.size = Vector3(0.24, 0.075, 0.05)
	lamp_mesh.material = _brake_mat
	_brake_lamps.clear()
	for sx in [-0.36, 0.36]:
		var brake_lamp := MeshInstance3D.new()
		brake_lamp.mesh = lamp_mesh
		brake_lamp.position = Vector3(sx, 0.40, -0.94)
		brake_lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vehicle_model.add_child(brake_lamp)
		_brake_lamps.append(brake_lamp)
	var f1_mesh := BoxMesh.new()
	f1_mesh.size = Vector3(0.08, 0.13, 0.05)
	f1_mesh.material = _brake_mat
	_f1_rain_light = MeshInstance3D.new()
	_f1_rain_light.mesh = f1_mesh
	_f1_rain_light.position = Vector3(0.0, 0.28, -1.04)
	_f1_rain_light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vehicle_model.add_child(_f1_rain_light)
	_sync_brake_lamp_layout()

	# 3. Soft volumetric headlight beams (visible on dark tracks / blackout event)
	_headlight_cone_mat = StandardMaterial3D.new()
	_headlight_cone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_headlight_cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_headlight_cone_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_headlight_cone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_headlight_cone_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_headlight_cone_mat.albedo_color = Color(1.0, 0.95, 0.80, 0.0)
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.10
	cone_mesh.bottom_radius = 1.05
	cone_mesh.height = 5.4
	cone_mesh.radial_segments = 16
	cone_mesh.cap_top = false
	cone_mesh.cap_bottom = false
	cone_mesh.material = _headlight_cone_mat
	_headlight_cones.clear()
	for sx in [-0.42, 0.42]:
		var beam := MeshInstance3D.new()
		beam.mesh = cone_mesh
		beam.position = Vector3(sx, 0.42, 3.65)
		beam.rotation_degrees = Vector3(95.0, 0.0, 0.0)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.visible = false
		vehicle_model.add_child(beam)
		_headlight_cones.append(beam)

	# 4. Dynamic exhaust glow light during Nitro / Boost Pad / Mega Boost / Gear-shift backfire
	_boost_light = OmniLight3D.new()
	_boost_light.position = Vector3(0.0, 0.35, -1.35)
	_boost_light.omni_range = 5.5
	_boost_light.light_energy = 0.0
	_boost_light.visible = false
	vehicle_model.add_child(_boost_light)

	# 4. Metallic collision impact sparks
	if _spark_mesh == null:
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.vertex_color_use_as_albedo = true
		smat.emission_enabled = true
		smat.emission = Color(1.0, 0.72, 0.22)
		smat.emission_energy_multiplier = 2.6
		_spark_mesh = BoxMesh.new()
		_spark_mesh.size = Vector3(0.045, 0.045, 0.22)
		_spark_mesh.material = smat
	var sp := ParticleProcessMaterial.new()
	sp.direction = Vector3(0.0, 0.65, 0.0)
	sp.spread = 140.0
	sp.initial_velocity_min = 4.5
	sp.initial_velocity_max = 10.5
	sp.gravity = Vector3(0.0, -18.0, 0.0)
	sp.scale_min = 0.6
	sp.scale_max = 1.25
	sp.particle_flag_align_y = true
	var sg := Gradient.new()
	sg.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	sg.colors = PackedColorArray([Color(1.0, 0.96, 0.75, 1.0), Color(1.0, 0.56, 0.12, 1.0), Color(0.85, 0.18, 0.02, 0.0)])
	var sgt := GradientTexture1D.new()
	sgt.gradient = sg
	sp.color_ramp = sgt
	_sparks = GPUParticles3D.new()
	_sparks.top_level = true
	_sparks.amount = 18
	_sparks.lifetime = 0.38
	_sparks.one_shot = true
	_sparks.explosiveness = 0.95
	_sparks.emitting = false
	_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sparks.process_material = sp
	_sparks.draw_pass_1 = _spark_mesh
	_sparks.visibility_aabb = AABB(Vector3(-8, -4, -8), Vector3(16, 10, 16))
	add_child(_sparks)

func _sync_brake_lamp_layout() -> void:
	var is_f1: bool = car_index == RaceSettings.FORMULA_CAR_INDEX
	for lamp in _brake_lamps:
		if is_instance_valid(lamp):
			lamp.visible = not is_f1
	if is_instance_valid(_f1_rain_light):
		_f1_rain_light.visible = is_f1

func _emit_sparks(world_pos: Vector3) -> void:
	if _sparks == null:
		return
	_sparks.global_position = world_pos + Vector3(0.0, 0.35, 0.0)
	_sparks.restart()

func effect_polish(delta: float) -> void:
	# Contact shadow fades smoothly when airborne
	if _contact_shadow_mat != null:
		var target_a: float = 0.85 if raycast.is_colliding() else clampf(0.85 - air_time * 1.4, 0.12, 0.85)
		_contact_shadow_mat.albedo_color.a = lerpf(_contact_shadow_mat.albedo_color.a, target_a, minf(delta * 14.0, 1.0))

	# Working brake lights: bright HDR red under braking, dim red glow at night
	if _brake_mat != null:
		var brake_e: float = 3.2 if is_braking() else (0.95 if _night_lights_floor > 0.1 or _headlights_amount > 0.1 else 0.15)
		_brake_mat.emission_energy_multiplier = lerpf(_brake_mat.emission_energy_multiplier, brake_e, minf(delta * 18.0, 1.0))

	# Volumetric headlight cones appear smoothly on dark tracks & darkness events
	var hl_level: float = maxf(_night_lights_floor, _headlights_amount)
	if _headlight_cone_mat != null:
		var beam_on: bool = hl_level > 0.05
		_headlight_cone_mat.albedo_color.a = hl_level * 0.075
		for beam in _headlight_cones:
			if is_instance_valid(beam):
				beam.visible = beam_on

	# Gear-shift exhaust backfire pop on high-throttle upshifts
	var cur_gear: int = get_gear()
	if cur_gear > _prev_gear and cur_gear >= 2 and input.z > 0.45 and not controls_locked:
		_backfire_timer = 0.11
	_prev_gear = cur_gear
	if _backfire_timer > 0.0:
		_backfire_timer = maxf(_backfire_timer - delta, 0.0)

	# Exhaust backfire / boost dynamic glow light
	if _boost_light != null:
		var nitro_on: bool = nitro_time > 0.0 or pad_time > 0.0
		var boost_on: bool = nitro_on or (boost_time > 0.0 and input.z > 0.1)
		var pop_on: bool = _backfire_timer > 0.0
		_boost_light.visible = boost_on or pop_on
		if boost_on:
			_boost_light.light_color = Color(0.28, 0.72, 1.0) if nitro_on else Color(1.0, 0.52, 0.12)
			var flicker: float = 0.85 + 0.30 * sin(Time.get_ticks_msec() * 0.045)
			_boost_light.light_energy = (3.4 if nitro_on else 2.2) * flicker
		elif pop_on:
			_boost_light.light_color = Color(1.0, 0.58, 0.18)
			_boost_light.light_energy = 2.6 * (_backfire_timer / 0.11)

# A bomb went off at `from`: throw the car away from it, up in the air and spinning
func blast(from: Vector3, strength: float) -> void:
	var away: Vector3 = sphere.global_position - from
	away.y = 0.0
	if away.length() < 0.3:
		away = -car_axes()[0]
	away = away.normalized()
	var wanted: Vector3 = sphere.linear_velocity * 0.25 + away * 9.0 * strength
	wanted.y = 6.5 * strength
	sphere.apply_central_impulse((wanted - sphere.linear_velocity) * sphere.mass)
	sphere.angular_velocity *= 0.2
	linear_speed = 0.0
	spin_out((1.0 if randf() < 0.5 else -1.0) * 8.0 * strength, 1.0)
	_play_impact(6.0)

# Earthquake: a random hop and shove while on the ground
func jolt(strength: float) -> void:
	if not raycast.is_colliding():
		return
	var shove := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * 1.6 * strength
	shove.y = randf_range(2.2, 3.6) * strength
	sphere.apply_central_impulse(shove * sphere.mass)
	angular_speed += randf_range(-1.5, 1.5) * strength
	landing_puff.restart()

# Power-ups
#
# GRAPPLE uses the hook above. NITRO, OIL SPILL and FIREBALL are here, along with what happens to a
# car on the wrong end of them: oil spins it out, and a fireball sets it alight and, a moment later,
# puts it back at the last safe spot it drove over.

func set_items(list: Array) -> void:
	items.clear()
	for kind in list:
		items.append(int(kind))
	item_index = 0

# The power-up E will use, or -1 with none left
func selected_item() -> int:
	return items[item_index] if not items.is_empty() else -1

func update_items(delta: float) -> void:
	item_cooldown = maxf(item_cooldown - delta, 0.0)
	nitro_time = maxf(nitro_time - delta, 0.0)
	if ai_controlled:
		return
	var cycle: bool = Input.is_action_pressed("cycle_item")
	if cycle and not cycle_was_pressed and items.size() > 1:
		item_index = (item_index + 1) % items.size()
	cycle_was_pressed = cycle
	var use: bool = Input.is_action_pressed("hook")
	if use and not use_was_pressed and can_use_item():
		use_item()
	use_was_pressed = use

func can_use_item() -> bool:
	if items.is_empty() or controls_locked or burn_time > 0.0 or spin_time > 0.0 or item_cooldown > 0.0:
		return false
	match selected_item():
		PowerUps.Kind.HOOK:
			return can_fire_hook()
		PowerUps.Kind.NITRO:
			return nitro_time <= 0.0
	return true

func use_item() -> void:
	item_cooldown = ITEM_COOLDOWN
	match selected_item():
		PowerUps.Kind.HOOK:
			var target: Vehicle = find_hook_target()
			fire_hook(target)
			if target != null:
				take_item()
		PowerUps.Kind.NITRO:
			start_nitro()
			take_item()
		PowerUps.Kind.OIL:
			drop_oil()
			take_item()
		PowerUps.Kind.FIREBALL:
			fire_fireball()
			take_item()

func take_item() -> void:
	items.remove_at(item_index)
	if item_index >= items.size():
		item_index = 0

func is_boosting() -> bool:
	return boost_time > 0.0 or nitro_time > 0.0 or pad_time > 0.0

# Drove onto a boost pad: a shove forwards and a moment flat out past top speed
func hit_boost_pad() -> void:
	if burn_time > 0.0 or controls_locked:
		return
	pad_time = PAD_TIME
	linear_speed = maxf(linear_speed, 1.0)
	sphere.apply_central_impulse(car_axes()[0] * PAD_KICK * sphere.mass)
	play_item_sound(Synth.whoosh(), -8.0)

# Fuel

func update_fuel(delta: float) -> void:
	if not fuel_enabled or controls_locked or burn_time > 0.0 or fuel <= 0.0:
		return
	var burn: float = FUEL_IDLE + (1.0 - FUEL_IDLE) * clampf(input.z, 0.0, 2.0)
	fuel = maxf(fuel - burn / FUEL_TANK_TIME * delta, 0.0)
	if fuel <= 0.0:
		ran_dry.emit()

func add_fuel(amount: float) -> void:
	fuel = minf(fuel + amount, 1.0)

func out_of_fuel() -> bool:
	return fuel_enabled and fuel <= 0.0

# Cars that are burning or have just respawned can't be hooked, oiled or burnt again
func can_be_hit() -> bool:
	return burn_time <= 0.0 and respawn_ghost <= 0.0

func play_item_sound(stream: AudioStream, volume: float = 0.0) -> void:
	item_sound.stream = stream
	item_sound.volume_db = volume
	item_sound.play()

func start_nitro() -> void:
	nitro_time = NITRO_TIME
	linear_speed = maxf(linear_speed, 1.0)
	sphere.apply_central_impulse(car_axes()[0] * NITRO_KICK * sphere.mass)
	play_item_sound(Synth.whoosh(), -2.0)

func drop_oil() -> void:
	var slick := OilSlick.new()
	get_parent().add_child(slick)
	slick.spill(self, ground_below(vehicle_model.to_global(Vector3(0, 0.5, -2.2))))

func fire_fireball() -> void:
	var forward: Vector3 = car_axes()[0]
	var fireball := FireBall.new()
	get_parent().add_child(fireball)
	fireball.launch(self, vehicle_model.to_global(Vector3(0, 0.6, 1.6)), forward, sphere.linear_velocity.dot(forward))
	play_item_sound(Synth.fwoosh(), -2.0)

# The road (or grass) straight under a point, or a little below it if there is nothing there
func ground_below(point: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3(0, 2, 0), point + Vector3(0, -6, 0), 1)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return hit["position"] if not hit.is_empty() else point - Vector3(0, 0.5, 0)

# Drove into an oil slick: the car spins round and loses most of its speed. False when the car can't
# be caught out right now (it has just respawned), so the oil stays where it is for the next one.
func hit_oil(dropper: Vehicle) -> bool:
	if not can_be_hit():
		return false
	spin_out((1.0 if randf() < 0.5 else -1.0) * randf_range(10.0, 13.0), 1.2)
	linear_speed *= 0.35
	slipped.emit(dropper)
	return true

# Hit by a fireball: a hop, the paint chars black and the car burns, then it respawns
func burn(attacker: Vehicle) -> void:
	if not can_be_hit():
		return
	burn_time = BURN_TIME
	nitro_time = 0.0
	linear_speed = 0.0
	var v: Vector3 = sphere.linear_velocity
	sphere.apply_central_impulse(Vector3(-v.x * 0.6, 4.5 - v.y, -v.z * 0.6) * sphere.mass)
	spin_out((1.0 if randf() < 0.5 else -1.0) * 6.0, 0.8)
	set_charred(true)
	_play_impact(5.0)
	burned.emit(attacker)

func update_burn(delta: float) -> void:
	clock += delta
	if burn_time > 0.0:
		burn_time -= delta
		if burn_time <= 0.0:
			respawn()
	elif respawn_ghost > 0.0:
		respawn_ghost -= delta
		set_body_visible(respawn_ghost <= 0.0 or fmod(respawn_ghost, 0.2) > 0.08)
	else:
		note_safe_spot(delta)
	burn_fire.emitting = burn_time > 0.0
	burn_smoke.emitting = burn_time > 0.0

# Every SPOT_EVERY seconds, remember where the car is if it is a good place to put it back: on the
# ground, upright, near the racing line and under control
func note_safe_spot(delta: float) -> void:
	spot_timer -= delta
	if spot_timer > 0.0:
		return
	spot_timer = SPOT_EVERY
	if not raycast.is_colliding() or normal.y < 0.85 or spin_time > 0.0 or uturn_left > 0.0 or wrong_way_time > 0.0:
		return
	if not near_racing_line(sphere.global_position):
		return
	safe_spots.append({"position": sphere.global_position, "basis": vehicle_model.global_basis, "time": clock})
	if safe_spots.size() > SPOT_COUNT:
		safe_spots.pop_front()

# The race keeps the racing line in `track`; with no race (the menu) every spot counts as on it
func near_racing_line(pos: Vector3) -> bool:
	var line = get_parent().get("track")
	if not (line is PackedVector3Array) or line.size() < 2:
		return true
	var flat := Vector3(pos.x, 0.0, pos.z)
	for i in line.size():
		var a: Vector3 = line[i] * Vector3(1, 0, 1)
		var ab: Vector3 = line[(i + 1) % line.size()] * Vector3(1, 0, 1) - a
		var t: float = clampf((flat - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		if (a + ab * t).distance_to(flat) < ROAD_REACH:
			return true
	return false

# The newest safe spot that is at least SPOT_AGE old, so the burn costs some ground
func pick_safe_spot() -> Dictionary:
	for i in range(safe_spots.size() - 1, -1, -1):
		if clock - safe_spots[i]["time"] >= SPOT_AGE:
			return safe_spots[i]
	if not safe_spots.is_empty():
		return safe_spots[0]
	var flat_basis := Basis.looking_at(-car_axes()[0], Vector3.UP)   # upright, facing the same way (the model faces +z)
	return {"position": sphere.global_position, "basis": flat_basis}

func respawn() -> void:
	var spot: Dictionary = pick_safe_spot()
	sphere.global_position = spot["position"] + Vector3(0, 0.3, 0)
	sphere.linear_velocity = Vector3.ZERO
	sphere.angular_velocity = Vector3.ZERO
	vehicle_model.global_basis = spot["basis"]
	vehicle_model.position = sphere.position - Vector3(0, 0.65, 0)
	prev_position = vehicle_model.position
	ramp_lift = 0.0
	_ai_segment = -1
	linear_speed = 0.0
	acceleration = 0.0
	angular_speed = 0.0
	spin_time = 0.0
	spin_speed = 0.0
	uturn_left = 0.0
	wrong_way_time = 0.0
	touching.clear()
	set_charred(false)
	respawn_ghost = RESPAWN_GHOST
	landing_puff.restart()

func set_charred(charred: bool) -> void:
	if paint_material == null:
		return
	paint_material.albedo_color = CHARRED if charred else paint_color
	if car_index == RaceSettings.FORMULA_CAR_INDEX:
		var livery: Dictionary = RaceSettings.formula_livery_info(formula_livery if formula_livery >= 0 else RaceSettings.formula_livery)
		paint_material.roughness = 0.95 if charred else float(livery.get("roughness", 0.25))
		paint_material.metallic = 0.0 if charred else float(livery.get("metallic", 0.34))
	else:
		paint_material.roughness = 0.95 if charred else 0.3
	paint_material.clearcoat = 0.0 if charred else 1.0

func set_body_visible(shown: bool) -> void:
	for path in ["Container/Model", "Container/RallyKit"]:
		var node := get_node_or_null(path) as Node3D
		if node != null:
			node.visible = shown

func make_item_effects() -> void:
	item_sound = AudioStreamPlayer3D.new()
	item_sound.unit_size = 10.0
	vehicle_model.add_child(item_sound)

	# Burning: flames licking up off the whole car, and a column of black smoke
	var smoke_texture: Texture2D = preload("res://sprites/smoke.png")
	var fire := ParticleProcessMaterial.new()
	fire.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fire.emission_box_extents = Vector3(0.6, 0.2, 1.0)
	fire.direction = Vector3(0, 1, 0)
	fire.spread = 20.0
	fire.initial_velocity_min = 1.5
	fire.initial_velocity_max = 3.5
	fire.gravity = Vector3(0, 3.0, 0)
	fire.angle_min = -180.0
	fire.angle_max = 180.0
	fire.scale_min = 0.6
	fire.scale_max = 1.2
	fire.scale_curve = SkyBomb.curve_texture([Vector2(0, 1.0), Vector2(1, 0.3)])
	fire.color_ramp = SkyBomb.gradient_texture([0.0, 0.3, 0.7, 1.0],
		[Color(1, 0.9, 0.6, 1), Color(1, 0.55, 0.12, 0.9), Color(0.85, 0.18, 0.03, 0.5), Color(0.2, 0.03, 0.0, 0)])
	burn_fire = make_burn_emitter(fire, SkyBomb.quad(SkyBomb.particle_material(smoke_texture, true)), 48, 0.55)

	var smoke := ParticleProcessMaterial.new()
	smoke.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	smoke.emission_box_extents = Vector3(0.5, 0.2, 0.8)
	smoke.direction = Vector3(0, 1, 0)
	smoke.spread = 15.0
	smoke.initial_velocity_min = 2.0
	smoke.initial_velocity_max = 3.5
	smoke.gravity = Vector3(0, 1.0, 0)
	smoke.damping_min = 0.5
	smoke.damping_max = 1.0
	smoke.angle_min = -180.0
	smoke.angle_max = 180.0
	smoke.scale_min = 1.0
	smoke.scale_max = 1.8
	smoke.scale_curve = SkyBomb.curve_texture([Vector2(0, 0.5), Vector2(1, 1.3)])
	smoke.alpha_curve = SkyBomb.curve_texture([Vector2(0, 0), Vector2(0.2, 1), Vector2(1, 0)])
	smoke.color = Color(0.1, 0.09, 0.09, 0.75)
	burn_smoke = make_burn_emitter(smoke, SkyBomb.quad(SkyBomb.particle_material(smoke_texture, false)), 30, 1.6)

func make_burn_emitter(process: ParticleProcessMaterial, mesh: Mesh, amount: int, lifetime: float) -> GPUParticles3D:
	var emitter := GPUParticles3D.new()
	emitter.position = Vector3(0, 0.5, 0)
	emitter.amount = amount
	emitter.lifetime = lifetime
	emitter.fixed_fps = 60
	emitter.local_coords = false
	emitter.emitting = false
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.process_material = process
	emitter.draw_pass_1 = mesh
	emitter.visibility_aabb = AABB(Vector3(-8, -2, -8), Vector3(16, 12, 16))
	vehicle_model.add_child(emitter)
	return emitter

# Align vehicle with normal

func align_with_y(xform, new_y):

	xform.basis.y = new_y
	xform.basis.x = -xform.basis.z.cross(new_y)
	xform.basis = xform.basis.orthonormalized()
	return xform

# Play the impact sound when the car hits the track edge or barrier

func _on_sphere_body_entered(_body: Node) -> void:

	if vehicle_body == null: return

	if not impact_sound.playing:
		var impact_velocity := absf(linear_velocity.dot(vehicle_body.global_basis.z))
		impact_sound.volume_db = clampf(remap(impact_velocity, 0.0, 6.0, -20.0, 0.0), -20.0, 0.0)
		impact_sound.play()
