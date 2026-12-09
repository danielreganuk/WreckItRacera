extends Node3D

# Runs a race: applies the AI difficulty, puts up the power-up slot machine (slot-machine.gd) and
# hands the player what it lands on, holds the cars on the grid until the F1-style start lights
# go out, counts laps against the lap limit chosen in the menu, times the player's laps, tracks
# race positions and shows the results when the player finishes. From lights out, a random event
# (race-events.gd) is drawn every so often.
# The menu's rules decide which of these happen: power-ups (the slot machine) on or off, how often
# events come up (or never), and whether cars burn fuel. With fuel on, a track with a pit lane gets
# pit stops (pit-stop.gd); any other track gets fuel cans to drive through (fuel-can.gd).
# On a straight sprint strip (strip-builder.gd) there is no loop: progress is how far down the strip a
# car is, and the race is always one lap, start line to finish line.
# Press Escape during a race to go back to the menu (or to the track builder, when racing from it).

const LIGHT_INTERVAL: float = 0.9          # a new pair of lights every this many seconds
const MUSIC_RACE_DB: float = -5.0
const MUSIC_RESULTS_DB: float = -13.0
const LIGHTS_OUT_DELAY := Vector2(0.5, 1.6) # random hold with all five lit, like F1
@export var finish_line := Vector3(3.746, 0, 3.746)   # under the start arch
@export var music_theme: AudioStream

const VEHICLE_SCENE := preload("res://scenes/vehicle.tscn")
const AI_GARAGE_ORDER: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7]
const RALLY_RIVAL_PAINTS: Array[Color] = [
	Color(0.70, 0.82, 1.0),
	Color(0.92, 0.24, 0.22),
	Color(0.24, 0.82, 0.44),
	Color(0.98, 0.72, 0.14),
	Color(0.78, 0.34, 0.94),
	Color(0.18, 0.84, 0.86),
]

@onready var ai_vehicle: Vehicle = $AIVehicle
@onready var player: Vehicle = $Vehicle

var hud
var beep_player: AudioStreamPlayer
var beep_light: AudioStreamWAV
var beep_go: AudioStreamWAV
var music_player: AudioStreamPlayer
var music_fade: Tween

var start_time: float = 0.0
var lights_lit: int = 0
var lights_out_at: float = 0.0
var racing: bool = false
var slots_done: bool = false     # the start lights wait for the slot machine

# Race progress along the AI's waypoint loop, in segments from the finish line.
# A lap is the waypoint count, so a car has finished lap k once its progress reaches k * count.
var track: PackedVector3Array
var finish_s: float = 0.0
var progress: Dictionary = {}    # Vehicle -> segments travelled
var last_s: Dictionary = {}
var laps_done: Dictionary = {}   # Vehicle -> completed laps

# Player timing, from lights out
var lap_limit: int = 3
var race_time: float = 0.0
var lap_start: float = 0.0
var best_lap: float = 0.0
var last_lap: float = 0.0
var finish_order: Array[Vehicle] = []
var player_finished: bool = false

var sprint: StripBuilder = null  # set on a straight, one-lap track
var events: RaceEvents
var pit_stop: PitStop
var wrong_way_for: float = 0.0   # how long the player has been facing back down the track
var _cached_vehicles: Array[Vehicle] = []

func _ready() -> void:
	sprint = get_tree().get_first_node_in_group("sprint_track") as StripBuilder
	var circuit := get_node_or_null("Track") as CircuitBuilder
	if not (circuit is ThemedCircuit):
		GraphicsSettings.apply_to_scene(self)
		AmbientWeather.attach_to(self, "")
	lap_limit = 1 if sprint != null else RaceSettings.laps

	# Capture track waypoints, driving line, and default scene slots before adjusting the AI grid
	track = ai_vehicle.waypoints.duplicate()
	var base_centres: PackedVector3Array = ai_vehicle._ai_centres.duplicate()
	var base_fast_line: PackedVector3Array = ai_vehicle._ai_fast_line.duplicate()
	var slot0_pos: Vector3 = ai_vehicle.global_position
	var slot0_yaw: float = ai_vehicle.get_node("Container").rotation.y
	var slot1_pos: Vector3 = player.global_position
	var slot1_yaw: float = player.get_node("Container").rotation.y

	player.use_car(RaceSettings.car, RaceSettings.formula_livery)
	setup_ai_grid(circuit, base_centres, base_fast_line, slot0_pos, slot0_yaw, slot1_pos, slot1_yaw)
	_refresh_vehicle_cache()

	hud = preload("res://scripts/race-hud.gd").new()
	add_child(hud)
	hud.restart_pressed.connect(func(): get_tree().reload_current_scene())
	hud.menu_pressed.connect(func(): get_tree().change_scene_to_file(RaceSettings.back_scene))

	beep_player = AudioStreamPlayer.new()
	add_child(beep_player)
	beep_light = make_beep(620.0, 0.18)
	beep_go = make_beep(1240.0, 0.45)
	if music_theme != null:
		music_player = AudioStreamPlayer.new()
		music_player.name = "RaceMusic"
		music_player.stream = music_theme
		music_player.volume_db = -52.0
		add_child(music_player)

	events = RaceEvents.new()
	add_child(events)
	events.setup(self, hud, player)
	events.interval = RaceSettings.active_event_interval()

	hud.show_gantry(false)
	if RaceSettings.power_ups_enabled():
		hud.show_slot_machine().finished.connect(on_slots_finished)
	else:
		hud.hide_items()
		on_slots_finished([])

	setup_minimap()
	finish_s = path_param(finish_line)
	for car in vehicles():
		car.controls_locked = true
		var s := path_param(car.sphere.global_position)
		last_s[car] = s
		progress[car] = wrapf(s - finish_s, -track.size() / 2.0, track.size() / 2.0)
		if sprint != null:
			progress[car] = sprint.progress_at(car.sphere.global_position) * track.size()
		laps_done[car] = 0
		car.burned.connect(func(attacker: Vehicle): on_burned(car, attacker))
		car.slipped.connect(func(dropper: Vehicle): on_slipped(car, dropper))

	setup_fuel()

	lights_out_at = LIGHT_INTERVAL * 5 + randf_range(LIGHTS_OUT_DELAY.x, LIGHTS_OUT_DELAY.y)
	update_hud()

func setup_ai_grid(circuit: CircuitBuilder, base_centres: PackedVector3Array, base_fast_line: PackedVector3Array,
		slot0_pos: Vector3, slot0_yaw: float, slot1_pos: Vector3, slot1_yaw: float) -> void:
	var target_ai: int = clampi(RaceSettings.ai_count, RaceSettings.MIN_AI, RaceSettings.MAX_AI)
	var settings := RaceSettings.ai_settings()
	var f1_grid: bool = RaceSettings.is_f1_track() or RaceSettings.car == RaceSettings.FORMULA_CAR_INDEX

	if target_ai == 0:
		if ai_vehicle != null:
			ai_vehicle.remove_from_group("vehicles")
			remove_child(ai_vehicle)
			ai_vehicle.queue_free()
			ai_vehicle = null
		var pole_slot: Transform3D = grid_slot_transform(0, target_ai, circuit, slot0_pos, slot0_yaw, slot1_pos, slot1_yaw)
		place_car_at_slot(player, pole_slot)
	else:
		var ai_cars: Array[Vehicle] = [ai_vehicle]
		for extra in range(1, target_ai):
			var car := VEHICLE_SCENE.instantiate() as Vehicle
			car.name = "AIVehicle_%d" % (extra + 1)
			car.ai_controlled = true
			car.car_number = str(extra + 2)
			car.paint_color = RALLY_RIVAL_PAINTS[extra % RALLY_RIVAL_PAINTS.size()]
			add_child(car)
			car.owner = self
			ai_cars.append(car)

		# Build ordered F1 liveries skipping the player's livery first so rivals wear distinct team colours
		var livery_pool: Array[int] = []
		var total_liveries: int = RaceSettings.FORMULA_LIVERIES.size()
		for i in total_liveries:
			if i != RaceSettings.formula_livery:
				livery_pool.append(i)
		livery_pool.append(RaceSettings.formula_livery)

		for idx in ai_cars.size():
			var car: Vehicle = ai_cars[idx]
			car.car_number = str(idx + 2)
			if f1_grid:
				car.use_car(RaceSettings.FORMULA_CAR_INDEX, livery_pool[idx % livery_pool.size()])
			elif target_ai > 1 and idx > 0:
				var car_pick: int = AI_GARAGE_ORDER[idx % AI_GARAGE_ORDER.size()]
				if car_pick == RaceSettings.FORMULA_CAR_INDEX:
					car.use_car(car_pick, livery_pool[idx % livery_pool.size()])
				else:
					car.use_car(car_pick)

			var spread: float = 0.0
			if target_ai > 1:
				spread = remap(float(idx) / float(target_ai - 1), 0.0, 1.0, 0.02, -0.05)
			car.ai_max_throttle = clampf(float(settings["max_throttle"]) + spread, 0.45, 1.0)
			car.ai_steer_gain = float(settings["steer_gain"])
			car.ai_corner_caution = float(settings["corner_caution"])
			var base_aim: float = float(settings["aim_error"])
			car.ai_aim_error = base_aim if target_ai == 1 else maxf(0.0, base_aim + (0.08 if idx % 2 == 1 else -0.05))
			car.ai_line_strength = clampf(float(settings["line_strength"]) + spread * 0.8, 0.35, 1.0)

			# Keep audio balanced when racing large multi-car grids
			if target_ai >= 3:
				var db_cap: float = lerpf(-4.0, -11.0, clampf(float(target_ai - 2) / 9.0, 0.0, 1.0))
				for sound_name in ["EngineSound", "ScreechSound"]:
					var player3d := car.get_node_or_null("Container/" + sound_name) as AudioStreamPlayer3D
					if player3d != null:
						player3d.max_db = db_cap

			var slot: Transform3D = grid_slot_transform(idx, target_ai, circuit, slot0_pos, slot0_yaw, slot1_pos, slot1_yaw)
			place_car_at_slot(car, slot)
			if sprint != null:
				var local_pos: Vector3 = sprint.to_local(slot.origin)
				car.waypoints = sprint.route_from(local_pos.x, -local_pos.z)
				car.set_ai_line(car.waypoints, PackedVector3Array(), false)
			else:
				car.waypoints = track
				if circuit != null:
					circuit.assign_ai_line(car)
				else:
					car.set_ai_line(base_centres, base_fast_line, true)

		var player_slot: Transform3D = grid_slot_transform(target_ai, target_ai, circuit, slot0_pos, slot0_yaw, slot1_pos, slot1_yaw)
		place_car_at_slot(player, player_slot)

	var view := get_node_or_null("View") as Node3D
	if view != null and player != null:
		view.global_position = player.global_position

func place_car_at_slot(car: Vehicle, slot: Transform3D) -> void:
	car.global_position = slot.origin
	car.sphere.position = Vector3.ZERO
	car.sphere.linear_velocity = Vector3.ZERO
	car.sphere.angular_velocity = Vector3.ZERO
	car.vehicle_model.position = Vector3(0, -0.65, 0)
	var forward: Vector3 = slot.basis.z
	car.vehicle_model.rotation = Vector3(0.0, atan2(forward.x, forward.z), 0.0)
	car.prev_position = car.vehicle_model.position
	car.raycast.position = Vector3.ZERO

func grid_slot_transform(k: int, target_ai: int, circuit: CircuitBuilder, slot0_pos: Vector3, slot0_yaw: float, slot1_pos: Vector3, slot1_yaw: float) -> Transform3D:
	if circuit != null:
		return circuit.grid_transform(k)
	if sprint != null:
		return sprint.grid_transform(k)
	if target_ai <= 1:
		if k == 0:
			return Transform3D(Basis(Vector3.UP, slot0_yaw), slot0_pos)
		return Transform3D(Basis(Vector3.UP, slot1_yaw), slot1_pos)
	# GridMap / StageBuilder tracks: walk backwards along the waypoint loop in staggered 2-wide rows
	if track.size() < 2:
		var fallback_b := Basis(Vector3.UP, slot0_yaw)
		return Transform3D(fallback_b, slot0_pos - fallback_b.z * (3.6 * k))
	var s0: float = path_param(slot0_pos)
	var back_dist: float = 3.6 * float(k)
	var sampled: Dictionary = sample_track_backwards(s0, back_dist)
	var pos: Vector3 = sampled["pos"]
	var fwd: Vector3 = sampled["fwd"]
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	var side: float = 1.15 if k % 2 == 0 else -1.15
	return Transform3D(Basis.looking_at(-fwd, Vector3.UP), Vector3(pos.x, slot0_pos.y, pos.z) + right * side)

func sample_track_backwards(start_s: float, dist: float) -> Dictionary:
	var n: int = track.size()
	var idx: int = posmod(int(floor(start_s)), n)
	var frac: float = start_s - floor(start_s)
	var a: Vector3 = track[idx]
	var b: Vector3 = track[(idx + 1) % n]
	var cur: Vector3 = a.lerp(b, frac)
	var remaining: float = dist
	var seg_dir: Vector3 = (b - a)
	seg_dir.y = 0.0
	if seg_dir.length() < 0.01:
		seg_dir = Vector3.FORWARD
	else:
		seg_dir = seg_dir.normalized()
	var steps: int = 0
	while remaining > 0.001 and steps < n * 2:
		var seg_start: Vector3 = track[idx]
		var back_vec: Vector3 = seg_start - cur
		back_vec.y = 0.0
		var seg_len: float = back_vec.length()
		if seg_len >= remaining and seg_len > 0.001:
			cur = cur.lerp(seg_start, remaining / seg_len)
			var nxt: Vector3 = track[(idx + 1) % n]
			seg_dir = nxt - seg_start
			seg_dir.y = 0.0
			seg_dir = seg_dir.normalized() if seg_dir.length() > 0.01 else Vector3.FORWARD
			break
		remaining -= seg_len
		cur = seg_start
		idx = posmod(idx - 1, n)
		var nxt2: Vector3 = track[(idx + 1) % n]
		seg_dir = nxt2 - track[idx]
		seg_dir.y = 0.0
		seg_dir = seg_dir.normalized() if seg_dir.length() > 0.01 else Vector3.FORWARD
		steps += 1
	return {"pos": cur, "fwd": seg_dir}

# Fuel on: every car burns it; refill in the pits, or from cans where there are none
func setup_fuel() -> void:
	if not RaceSettings.fuel:
		return
	var pit_track := get_tree().get_first_node_in_group("pit_lane") as CircuitBuilder
	for car in vehicles():
		car.fuel_enabled = true
	hud.show_fuel(pit_track != null)
	player.ran_dry.connect(func():
		hud.show_toast("OUT OF FUEL!", "Limp to the pits" if pit_track != null else "Find a fuel can", UIStyle.RED))
	if pit_track != null:
		pit_stop = PitStop.new()
		add_child(pit_stop)
		pit_stop.setup(self, hud, pit_track, player)
	else:
		for can in FuelCan.scatter(self, track):
			can.collected.connect(func(car: Vehicle):
				if car == player:
					hud.show_toast("+FUEL", "", Color(1.0, 0.4, 0.25)))

func _refresh_vehicle_cache() -> void:
	_cached_vehicles.clear()
	for node in get_tree().get_nodes_in_group("vehicles"):
		if node is Vehicle and is_instance_valid(node):
			_cached_vehicles.append(node as Vehicle)

func vehicles() -> Array[Vehicle]:
	if _cached_vehicles.is_empty():
		_refresh_vehicle_cache()
	return _cached_vehicles

func _process(delta: float) -> void:
	if not racing:
		if slots_done:
			run_start_lights(delta)
	elif not player_finished:
		race_time += delta
	update_progress()
	update_wrong_way(delta)
	update_hud()

# The slot machine has paid out: the player takes the power-ups into the race and the lights begin
func on_slots_finished(loadout: Array) -> void:
	player.set_items(loadout)
	slots_done = true
	hud.show_gantry(true)

# Pop-ups for power-ups landing on the player or thrown by them
func on_burned(car: Vehicle, attacker: Vehicle) -> void:
	if car == player:
		hud.show_toast("BURNT!", "Back to your last safe spot", PowerUps.color(PowerUps.Kind.FIREBALL))
	elif attacker == player:
		hud.show_toast("TOASTED!", "", PowerUps.color(PowerUps.Kind.FIREBALL))

func on_slipped(car: Vehicle, dropper: Vehicle) -> void:
	if car != player and dropper == player:
		hud.show_toast("SLICK!", "", PowerUps.color(PowerUps.Kind.OIL))

# Start lights: one pair every LIGHT_INTERVAL, then all go out after a random hold and the race starts

func run_start_lights(delta: float) -> void:
	start_time += delta
	var lit: int = clampi(int(start_time / LIGHT_INTERVAL), 0, 5)
	if lit != lights_lit:
		lights_lit = lit
		hud.set_lights(lit)
		play_beep(beep_light)
	if start_time >= lights_out_at:
		racing = true
		hud.set_lights(0)
		hud.hide_gantry()
		play_beep(beep_go)
		if music_player != null:
			music_player.play()
			fade_music(MUSIC_RACE_DB, 1.4)
		for car in vehicles():
			car.controls_locked = false
		if events.interval > 0.0:
			events.start()

# Positions and laps

# Nearest point on the closed waypoint loop, as segment index plus fraction along it.
# Uses 3D distance (with vertical separation weighted strongly) so tracks with bridges over
# other parts of the track never confuse upper and lower levels.
func path_param(pos: Vector3, hint_s: float = -1.0) -> float:
	var best_score: float = INF
	var best_s: float = 0.0
	var n: int = track.size()
	for i in n:
		var a: Vector3 = track[i]
		var ab: Vector3 = track[(i + 1) % n] - a
		var ap: Vector3 = pos - a
		var ab2 := Vector2(ab.x, ab.z)
		var ap2 := Vector2(ap.x, ap.z)
		var len_sq: float = maxf(ab2.length_squared(), 0.0001)
		var t: float = clampf(ap2.dot(ab2) / len_sq, 0.0, 1.0)
		var closest: Vector3 = a + ab * t
		var dx: float = pos.x - closest.x
		var dz: float = pos.z - closest.z
		var dy: float = (pos.y - 0.5) - closest.y
		var score: float = dx * dx + dz * dz + (dy * 3.5) * (dy * 3.5)
		if hint_s >= 0.0:
			var ds: float = absf(wrapf((i + t) - hint_s, -n / 2.0, n / 2.0))
			if ds > 8.0:
				score += (ds - 8.0) * 6.0
		if score < best_score:
			best_score = score
			best_s = i + t
	return best_s

func update_progress() -> void:
	if track.size() < 2:
		return
	var n: int = track.size()
	for car in vehicles():
		if sprint != null:
			# Down the strip, scaled so the finish line is one lap
			progress[car] = sprint.progress_at(car.sphere.global_position) * n
		else:
			var s := path_param(car.sphere.global_position, last_s[car])
			progress[car] += wrapf(s - last_s[car], -n / 2.0, n / 2.0)
			last_s[car] = s
		# A lap counts once, the first time the car gets past the line going forwards
		var done: int = int(floor(progress[car] / n))
		if racing and done > laps_done[car]:
			laps_done[car] = done
			on_lap_completed(car, done)

func on_lap_completed(car: Vehicle, done: int) -> void:
	if done >= lap_limit and not finish_order.has(car):
		finish_order.append(car)
	if car != player or player_finished:
		return

	var lap_time: float = race_time - lap_start
	lap_start = race_time
	last_lap = lap_time
	var is_best: bool = best_lap == 0.0 or lap_time < best_lap
	if is_best:
		best_lap = lap_time

	if done >= lap_limit:
		finish_race()
	elif done == lap_limit - 1:
		hud.show_toast("FINAL LAP", RaceSettings.format_time(lap_time))
	else:
		hud.show_toast("LAP %d" % (done + 1), RaceSettings.format_time(lap_time) + ("  BEST" if is_best and done > 1 else ""))

func finish_race() -> void:
	player_finished = true
	player.controls_locked = true
	events.stop()
	if music_player != null:
		fade_music(MUSIC_RESULTS_DB, 1.1)
	var previous: float = RaceSettings.best_lap_for(scene_file_path)
	var new_record: bool = previous == 0.0 or best_lap < previous
	if new_record:
		RaceSettings.best_laps[RaceSettings.lap_key(scene_file_path)] = best_lap
	var place: int = finish_order.find(player) + 1
	hud.show_toast("FINISH", "")
	get_tree().create_timer(1.2).timeout.connect(func():
		hud.show_results(place, progress.size(), race_time, best_lap, new_record))

func fade_music(target_db: float, duration: float) -> void:
	if music_fade != null:
		music_fade.kill()
	music_fade = create_tween()
	music_fade.tween_property(music_player, "volume_db", target_db, duration).set_trans(Tween.TRANS_SINE)

func place_of(car: Vehicle) -> int:
	if finish_order.has(car):
		return finish_order.find(car) + 1
	var place: int = 1 + finish_order.size()
	for other in progress.keys():
		if other != car and not finish_order.has(other) and progress[other] > progress[car]:
			place += 1
	return place

func setup_minimap() -> void:
	var track_name: String = str(RaceSettings.TRACKS[RaceSettings.track].get("name", "TRACK"))
	var pts := PackedVector2Array()
	var bridges: Array = []
	var closed: bool = sprint == null
	var accent: Color = UIStyle.YELLOW
	var track_node := get_node_or_null("Track")
	if track_node is CircuitBuilder:
		var cb := track_node as CircuitBuilder
		if cb.path.size() >= 2:
			var step: int = maxi(1, int(floor(float(cb.path.size()) / 180.0)))
			for i in range(0, cb.path.size(), step):
				pts.append(Vector2(cb.path[i].x, cb.path[i].z))
			bridges = cb.bridge_spans
			var cfg: Dictionary = TrackCatalog.get_config(cb.theme_id)
			accent = cfg.get("accent", cb.bridge_style.get("accent", UIStyle.YELLOW))
	if pts.size() < 2 and track.size() >= 2:
		for p in track:
			pts.append(Vector2(p.x, p.z))
	hud.setup_minimap(track_name, pts, closed, bridges, finish_line, accent)

func update_hud() -> void:
	hud.set_place(place_of(player), progress.size())
	hud.set_lap(clampi(laps_done[player] + 1, 1, lap_limit), lap_limit)
	var current: float = race_time - lap_start if racing and not player_finished else (last_lap if player_finished else 0.0)
	hud.set_times(current, best_lap, last_lap)
	hud.set_items(player.items, player.item_index, player.can_use_item())
	hud.set_wrong_way(wrong_way_for > 0.6)
	hud.set_telemetry(
		player.get_speed_kmh(),
		player.get_gear(),
		player.get_rpm_ratio(),
		player.get_boost_ratio(),
		player.is_boosting(),
		player.nitro_time > 0.0 or player.pad_time > 0.0
	)
	if RaceSettings.fuel:
		hud.set_limiter(player.pit_limiter)
		hud.set_fuel(player.fuel)
	var markers: Array = []
	for car in vehicles():
		var pos3: Vector3 = car.get_vehicle_position()
		var fwd3: Vector3 = car.car_axes()[0]
		markers.append({
			"pos": Vector2(pos3.x, pos3.z),
			"dir": Vector2(fwd3.x, fwd3.z),
			"is_player": car == player,
			"color": car.paint_color,
			"on_bridge": pos3.y > 2.2,
		})
	hud.set_minimap_cars(markers)

# The player is going the wrong way when the car points back down the track
func update_wrong_way(delta: float) -> void:
	if not racing or player_finished or track.size() < 2:
		wrong_way_for = 0.0
		return
	var along: Vector3
	if sprint != null:
		along = sprint.forward()
	else:
		var n: int = track.size()
		var i: int = int(last_s[player]) % n
		along = track[(i + 1) % n] - track[i]
	along.y = 0.0
	var facing: float = player.car_axes()[0].dot(along.normalized())
	wrong_way_for = wrong_way_for + delta if facing < -0.4 else 0.0

# A short sine beep with a soft attack and release

func make_beep(freq: float, length: float) -> AudioStreamWAV:
	var rate: int = 44100
	var count: int = int(rate * length)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t: float = float(i) / rate
		var envelope: float = minf(1.0, minf(t / 0.005, (length - t) / 0.04))
		data.encode_s16(i * 2, int(sin(TAU * freq * t) * envelope * 0.3 * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav

func play_beep(stream: AudioStreamWAV) -> void:
	beep_player.stream = stream
	beep_player.play()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().change_scene_to_file(RaceSettings.back_scene)
