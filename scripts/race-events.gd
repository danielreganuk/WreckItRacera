class_name RaceEvents
extends Node

# Random race events. From lights out, every `interval` seconds (chosen in the menu, see
# RaceSettings.EVENT_RATES) one is drawn at random, never the same as the last one, and it hits every
# car on the track at once. Sometimes nothing happens. The race doesn't start it at all with events off.
#
#   U-TURN      every car spins round 180 and drives the wrong way for a moment
#   MEGA BOOST  top speed x1.7, with exhaust flames and a wider camera
#   NO GRIP     full speed but a loose tail: lean on the steering too long and you spin out
#   AIR STRIKE  bombs fall around the cars; dodge the shadows or get blown back
#   NIGHTFALL   it goes dark and the headlights come on
#   EARTHQUAKE  the ground shakes and the cars bounce and skitter about
#
# The HUD shows the countdown to the next draw, shuffles the names just before it, then shows the
# event that came up and how long it has left.

var interval: float = 12.0
const ROLL_TIME: float = 1.2    # how long the names shuffle before the draw

enum Kind { NOTHING, UTURN, BOOST, NO_GRIP, AIR_STRIKE, NIGHTFALL, EARTHQUAKE }

const INFO: Dictionary = {
	Kind.NOTHING: {"name": "ALL CLEAR", "sub": "Nothing happens... this time.", "time": 1.8, "color": Color(0.70, 0.73, 0.80)},
	Kind.UTURN: {"name": "U-TURN!", "sub": "Everyone spins round. Turn back!", "time": 1.8, "color": Color(0.78, 0.45, 1.0)},
	Kind.BOOST: {"name": "MEGA BOOST", "sub": "Everyone's flying. Mind the walls!", "time": 5.0, "color": Color(1.0, 0.55, 0.12)},
	Kind.NO_GRIP: {"name": "NO GRIP", "sub": "Tail's loose. Steer too hard and you'll spin!", "time": 7.0, "color": Color(0.35, 0.95, 0.75)},
	Kind.AIR_STRIKE: {"name": "AIR STRIKE", "sub": "Watch for shadows. Dodge the bombs!", "time": 7.0, "color": Color(1.0, 0.22, 0.15)},
	Kind.NIGHTFALL: {"name": "NIGHTFALL", "sub": "Lights out. Headlights on.", "time": 9.0, "color": Color(0.5, 0.58, 1.0)},
	Kind.EARTHQUAKE: {"name": "EARTHQUAKE", "sub": "Hold on tight!", "time": 5.5, "color": Color(0.9, 0.7, 0.38)},
}

# Air strike
const BOMB_EVERY: float = 0.4      # one bomb this often, taking turns between the cars
const BOMB_SCATTER: float = 3.5    # how far from a car's predicted spot a bomb can land
# Nightfall
const NIGHT_IN: float = 1.0
const NIGHT_OUT: float = 1.2
const NIGHT_SKY := Color(0.015, 0.02, 0.06)
const MOON := Color(0.55, 0.65, 1.0)
# Earthquake
const QUAKE_SHAKE: float = 0.22

var race: Node3D
var hud
var player: Vehicle
var view: Node3D
var sun: DirectionalLight3D
var environment: Environment

var running: bool = false
var countdown: float = 12.0
var active: Kind = Kind.NOTHING
var active_left: float = 0.0
var active_total: float = 0.0
var last: Kind = Kind.NOTHING
var roll_timer: float = 0.0

var bomb_timer: float = 0.0
var bomb_turn: int = 0
var jolt_timers: Dictionary = {}
var rumble_player: AudioStreamPlayer

# Daylight, to come back to after nightfall
var day_sun_energy: float
var day_sun_color: Color
var day_background: Color
var day_ambient: float
var night: float = 0.0

func setup(race_node: Node3D, race_hud, player_car: Vehicle) -> void:
	race = race_node
	hud = race_hud
	player = player_car
	view = race.get_node_or_null("View")
	sun = race.get_node_or_null("Sun")
	var world_environment := race.get_node_or_null("Environment") as WorldEnvironment
	if world_environment != null:
		# Our own copy: the scene file's environment is shared and must stay as it is
		environment = world_environment.environment.duplicate()
		world_environment.environment = environment
		day_background = environment.background_color
		day_ambient = environment.ambient_light_energy
	if sun != null:
		day_sun_energy = sun.light_energy
		day_sun_color = sun.light_color

	rumble_player = AudioStreamPlayer.new()
	rumble_player.stream = Synth.rumble()
	rumble_player.volume_db = -80.0
	add_child(rumble_player)

# Called at lights out
func start() -> void:
	running = true
	countdown = interval
	hud.show_event_panel()

# Called when the player finishes: no more draws, and whatever is happening winds down
func stop() -> void:
	running = false
	hud.hide_event_panel()

func cars() -> Array[Vehicle]:
	return race.vehicles()

# Physics frames, because bombs look for the ground with a ray
func _physics_process(delta: float) -> void:
	if running:
		countdown -= delta
		if countdown <= ROLL_TIME and countdown > 0.0:
			roll_timer -= delta
			if roll_timer <= 0.0:
				roll_timer = 0.07
				var shown: Kind = randi_range(0, Kind.size() - 1) as Kind
				hud.show_event_roll(INFO[shown]["name"], INFO[shown]["color"])
		if countdown <= 0.0:
			countdown += interval
			begin(draw())
		hud.set_event_countdown(countdown, interval)

	if active_left > 0.0:
		active_left -= delta
		run_active(delta)
		if active_left <= 0.0:
			finish()
		else:
			hud.set_event_active(INFO[active]["name"], INFO[active]["color"], active_left / active_total)

	update_night(delta)

# A random event, never the same as the last one
func draw() -> Kind:
	var choices: Array = Kind.values()
	choices.erase(last)
	return choices.pick_random()

func begin(kind: Kind) -> void:
	if active_left > 0.0:
		finish()
	active = kind
	last = kind
	active_total = INFO[kind]["time"]
	active_left = active_total
	hud.show_event_drawn(INFO[kind]["name"], INFO[kind]["color"], INFO[kind]["sub"])

	match kind:
		Kind.UTURN:
			for car in cars():
				car.start_uturn()
		Kind.BOOST:
			for car in cars():
				car.boost_time = active_total
		Kind.NO_GRIP:
			for car in cars():
				car.loose_time = active_total
		Kind.AIR_STRIKE:
			bomb_timer = 0.3
			bomb_turn = 0
		Kind.EARTHQUAKE:
			jolt_timers.clear()
			rumble_player.volume_db = -30.0
			rumble_player.play()
			var tween := create_tween()
			tween.tween_property(rumble_player, "volume_db", -2.0, 0.6)

func run_active(delta: float) -> void:
	match active:
		Kind.AIR_STRIKE:
			# Stop dropping in time for the last bombs to land before the event ends
			if active_left > SkyBomb.FALL_TIME:
				bomb_timer -= delta
				if bomb_timer <= 0.0:
					bomb_timer = BOMB_EVERY
					var list := cars()
					if not list.is_empty():
						drop_bomb_near(list[bomb_turn % list.size()])
						bomb_turn += 1
		Kind.EARTHQUAKE:
			# Strength builds up and dies away at the ends
			var elapsed: float = active_total - active_left
			var strength: float = clampf(minf(elapsed / 0.6, active_left / 0.8), 0.0, 1.0)
			if view != null:
				view.add_shake(QUAKE_SHAKE * strength)
			for car in cars():
				var t: float = jolt_timers.get(car, randf_range(0.0, 0.3)) - delta
				if t <= 0.0:
					car.jolt(lerpf(0.4, 1.0, strength))
					t = randf_range(0.3, 0.6)
				jolt_timers[car] = t

func finish() -> void:
	match active:
		Kind.EARTHQUAKE:
			var tween := create_tween()
			tween.tween_property(rumble_player, "volume_db", -60.0, 0.5)
			tween.tween_callback(rumble_player.stop)
	active_left = 0.0
	hud.clear_event_active()

# Nightfall fades the light down over NIGHT_IN and back up over NIGHT_OUT
func update_night(_delta: float) -> void:
	var target: float = 0.0
	if active == Kind.NIGHTFALL and active_left > 0.0:
		var elapsed: float = active_total - active_left
		target = clampf(minf(elapsed / NIGHT_IN, active_left / NIGHT_OUT), 0.0, 1.0)
	if is_equal_approx(target, night) and target == 0.0:
		return
	night = target
	var eased: float = smoothstep(0.0, 1.0, night)
	if environment != null:
		environment.background_color = day_background.lerp(NIGHT_SKY, eased)
		environment.ambient_light_energy = lerpf(day_ambient, 0.1, eased)
	if sun != null:
		sun.light_energy = lerpf(day_sun_energy, 0.06, eased)
		sun.light_color = day_sun_color.lerp(MOON, eased)
	for car in cars():
		car.set_headlights(eased)

# Drop a bomb where the car will be about when it lands, give or take a few metres
func drop_bomb_near(car: Vehicle) -> void:
	var velocity: Vector3 = car.sphere.linear_velocity
	velocity.y = 0.0
	var spot: Vector3 = car.sphere.global_position + velocity * SkyBomb.FALL_TIME * randf_range(0.7, 1.15)
	var scatter := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * BOMB_SCATTER
	spot += Vector3(scatter.x, 0.0, scatter.y)
	spot = onto_road(spot, car.sphere.global_position.y)
	var ground = ground_at(spot, car.sphere.global_position.y)
	if ground == null:
		return
	var bomb := SkyBomb.new()
	race.add_child(bomb)
	bomb.drop(ground)
	bomb.exploded.connect(on_bomb_exploded)

func on_bomb_exploded(at: Vector3) -> void:
	if view == null or not is_instance_valid(player):
		return
	var distance: float = at.distance_to(player.sphere.global_position)
	view.add_shake(clampf(1.0 - distance / 18.0, 0.0, 1.0) * 0.5)

# Pull a point onto the road: no further from the racing line than ROAD_REACH
const ROAD_REACH: float = 2.8

func onto_road(spot: Vector3, ref_y: float = 0.0) -> Vector3:
	var line: PackedVector3Array = race.track
	if line.size() < 2:
		return spot
	var flat := Vector3(spot.x, 0.0, spot.z)
	var best: Vector3 = flat
	var best_d: float = INF
	for i in line.size():
		var a3: Vector3 = line[i]
		var b3: Vector3 = line[(i + 1) % line.size()]
		var a: Vector3 = a3 * Vector3(1, 0, 1)
		var b: Vector3 = b3 * Vector3(1, 0, 1)
		var ab: Vector3 = b - a
		var t: float = clampf((flat - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var p: Vector3 = a + ab * t
		var py: float = lerpf(a3.y, b3.y, t)
		var dy: float = (ref_y - 0.5) - py
		var d: float = p.distance_squared_to(flat) + (dy * 3.5) * (dy * 3.5)
		if d < best_d:
			best_d = d
			best = p
	var off: Vector3 = flat - best
	if off.length() > ROAD_REACH:
		off = off.normalized() * ROAD_REACH
	return best + off

# The ground (track, gravel or grass) straight below a point, or null if there is none
func ground_at(spot: Vector3, ref_y: float = 0.0):
	var space := race.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(spot.x, ref_y + 4.5, spot.z), Vector3(spot.x, ref_y - 6.0, spot.z), 1)
	var hit: Dictionary = space.intersect_ray(query)
	if not hit.is_empty():
		return hit["position"]
	var fallback := PhysicsRayQueryParameters3D.create(spot + Vector3(0, 30, 0), spot + Vector3(0, -10, 0), 1)
	hit = space.intersect_ray(fallback)
	if hit.is_empty():
		return null
	return hit["position"]
