class_name PitStop
extends Node

# Pit stops, on a track with a pit lane (CircuitBuilder), when fuel is on. The race adds it.
#
# Every car in the pit lane is held to the pit limiter, and a car that comes into the lane pulls into
# its own box and is refuelled:
#   - The player's crew works through four jobs. Each is done the moment the player presses the button
#     (Space, E, Enter, a click or the pad's A) while the needle sweeping across the gauge is in the
#     green: bang on the gold middle is PERFECT, anywhere else in the green is GOOD. Press outside it
#     and the crew fumbles: the needle stops dead for a moment. Leave it be and the crew gets there in
#     the end, slowly. Every job done fills the tank a quarter of the way, and a stop with all four
#     PERFECT earns a bonus power-up.
#   - The AI's crew takes a few seconds, quicker on the harder difficulties.
# Each lap, as a car comes down to the pit entry, it works out whether what is left in the tank will
# last the laps still to go, from how much the last lap used. The AI pits if not; the player is told
# to BOX THIS LAP.

const JOBS: Array[String] = ["JACK UP", "WHEEL GUNS", "FUEL IN", "DROP & GO"]
const SWEEP_SPEEDS: Array[float] = [1.25, 1.5, 1.8, 2.1]   # needle speed, in gauge widths a second
const GREEN_WIDTH: float = 0.2
const GOLD_WIDTH: float = 0.06
const FUMBLE_TIME: float = 0.7
const SLOW_JOB: float = 3.0       # the crew finishes a job themselves after this long
const RESULT_TIME: float = 0.35   # how long PERFECT or GOOD shows before the next job
const PARK_TIME: float = 0.45     # the car slides into its box over this long
const FUEL_MARGIN: float = 0.1     # spare fuel wanted at the flag, for boosts and the unexpected

enum Job { SWEEP, FUMBLE, RESULT }

var race        # race.gd
var hud
var track: CircuitBuilder
var player: Vehicle
var panel: PitPanel
var crew_base: Dictionary = {}    # crew member -> standing position
var sound: AudioStreamPlayer

# Per car
class CarState:
	var box: int = 0
	var wants_pit: bool = false     # the AI's call for this lap
	var pit_route: bool = false     # the AI is following the waypoints through the pit lane
	var stopped: bool = false       # stopped already on this pass down the pit lane
	var holding: bool = false
	var held_for: float = 0.0
	var stop_time: float = 0.0      # the AI's stop length
	var start_fuel: float = 1.0
	var park_from: Vector3
	var last_index: int = -1
	var crossed_before: bool = false
	var fuel_at_decision: float = 1.0
	var lap_usage: float = 0.5
	var refuelled: bool = false

var states: Dictionary = {}

# The player's stop
var job: int = 0
var job_state: Job = Job.SWEEP
var job_timer: float = 0.0
var job_elapsed: float = 0.0
var needle: float = 0.0
var needle_dir: float = 1.0
var zone: float = 0.5
var results: Array[String] = []

func setup(race_node: Node3D, race_hud, pit_track: CircuitBuilder, player_car: Vehicle) -> void:
	race = race_node
	hud = race_hud
	track = pit_track
	player = player_car
	var ai_box_count: int = maxi(track.box_indices.size() - 1, 1)
	var ai_idx: int = 0
	for car in race.vehicles():
		if not race.is_ancestor_of(car):
			continue
		var state := CarState.new()
		if car == player:
			state.box = 0
		else:
			state.box = 1 + (ai_idx % ai_box_count)
			ai_idx += 1
		state.last_index = track.track_index(car.sphere.global_position)
		states[car] = state
	crew_hops.clear()
	for _k in track.crews.size():
		crew_hops.append(0.0)
	for crew in track.crews:
		for member in crew:
			crew_base[member] = member.position
	sound = AudioStreamPlayer.new()
	sound.volume_db = -6.0
	add_child(sound)
	panel = PitPanel.new()
	panel.visible = false
	hud.add_child(panel)

func _physics_process(delta: float) -> void:
	for car in states:
		var state: CarState = states[car]
		var p: Vector3 = car.sphere.global_position
		var in_lane: bool = track.in_pit_lane(p)
		car.pit_limiter = in_lane and not state.holding
		check_decision(car, state, track.track_index(p))
		# An AI car knocked into the pit lane drives on through it, rather than at the pit wall
		if in_lane and car != player and not state.pit_route:
			use_route(car, state, true)
		if state.holding:
			hold(car, state, delta)
		elif not state.stopped and race.racing and not race.finish_order.has(car) and in_lane:
			if car == player:
				var box: Transform3D = track.box_transform(state.box)
				var along: float = (p - box.origin).dot(box.basis.z)
				if along > -4.0 and along < 2.0:
					begin_stop(car, state)
			elif state.wants_pit:
				var chosen_box: int = pick_ai_box(car, state, p)
				if chosen_box >= 0:
					state.box = chosen_box
					begin_stop(car, state)
	animate_crews(delta)

func box_busy(box_idx: int, ignore_car: Vehicle) -> bool:
	for other in states:
		if other != ignore_car and states[other].holding and states[other].box == box_idx:
			return true
	return false

func pick_ai_box(car: Vehicle, state: CarState, p: Vector3) -> int:
	var candidates: Array[int] = [state.box]
	for b in range(1, track.box_indices.size()):
		if b != state.box:
			candidates.append(b)
	for b in candidates:
		if b < 1 or b >= track.box_indices.size() or box_busy(b, car):
			continue
		var box: Transform3D = track.box_transform(b)
		var along: float = (p - box.origin).dot(box.basis.z)
		if along > -4.0 and along < 2.0:
			return b
	return -1

func update_ai_pit_note() -> void:
	var count: int = 0
	for car in states:
		if car != player and states[car].holding:
			count += 1
	if count <= 0:
		hud.set_pit_note("")
	elif count == 1:
		hud.set_pit_note("RIVAL IN THE PITS")
	else:
		hud.set_pit_note("%d RIVALS IN THE PITS" % count)

# Coming down to the pit entry: will the fuel last?
func check_decision(car: Vehicle, state: CarState, index: int) -> void:
	var before: int = posmod(track.decision_index - state.last_index, track.count)
	var after: int = posmod(index - track.decision_index, track.count)
	state.last_index = index
	if not (before > 0 and before < 25 and after < 25):
		return
	if not race.racing or race.finish_order.has(car):
		return
	var start: float = state.fuel_at_decision if state.crossed_before else 1.0
	if not state.refuelled:
		state.lap_usage = maxf(start - car.fuel, 0.05)
	state.crossed_before = true
	state.refuelled = false
	state.fuel_at_decision = car.fuel
	state.stopped = false
	var remaining: int = race.lap_limit - race.laps_done[car] - 1
	var short: bool = remaining > 0 and car.fuel < remaining * state.lap_usage + FUEL_MARGIN
	if car == player:
		hud.set_pit_call(short)
	else:
		state.wants_pit = short
		use_route(car, state, short)

func use_route(car: Vehicle, state: CarState, through_pits: bool) -> void:
	if through_pits == state.pit_route:
		return
	state.pit_route = through_pits
	track.assign_ai_line(car, through_pits)

func begin_stop(car: Vehicle, state: CarState) -> void:
	state.holding = true
	state.stopped = true
	state.held_for = 0.0
	state.start_fuel = car.fuel
	state.park_from = car.sphere.global_position
	car.controls_locked = true
	if car == player:
		hud.set_pit_call(false)
		start_minigame()
	else:
		var times := {RaceSettings.Difficulty.EASY: Vector2(5.5, 7.0), RaceSettings.Difficulty.MEDIUM: Vector2(4.0, 5.5),
			RaceSettings.Difficulty.HARD: Vector2(2.8, 3.8)}
		var range_for: Vector2 = times[RaceSettings.difficulty]
		state.stop_time = randf_range(range_for.x, range_for.y)
		update_ai_pit_note()

# Parked in the box: still, square to the lane, and refuelling
func hold(car: Vehicle, state: CarState, delta: float) -> void:
	state.held_for += delta
	var box: Transform3D = track.box_transform(state.box)
	var target := Vector3(box.origin.x, car.sphere.global_position.y, box.origin.z)
	var t: float = smoothstep(0.0, 1.0, clampf(state.held_for / PARK_TIME, 0.0, 1.0))
	var from := Vector3(state.park_from.x, target.y, state.park_from.z)
	car.sphere.global_position = from.lerp(target, t)
	car.sphere.linear_velocity = Vector3.ZERO
	car.sphere.angular_velocity = Vector3.ZERO
	car.linear_speed = 0.0
	car.angular_speed = 0.0
	car.uturn_left = 0.0
	car.wrong_way_time = 0.0
	car.spin_time = 0.0
	var turn: float = car.car_axes()[0].signed_angle_to(box.basis.z, Vector3.UP)
	car.vehicle_model.rotate_y(turn * minf(delta * 10.0, 1.0))
	if car != player:
		car.fuel = lerpf(state.start_fuel, 1.0, clampf(state.held_for / state.stop_time, 0.0, 1.0))
		if state.held_for >= state.stop_time:
			release(car, state)
	else:
		run_minigame(delta)

func release(car: Vehicle, state: CarState) -> void:
	state.holding = false
	state.refuelled = true
	car.fuel = 1.0
	if race.racing and not race.finish_order.has(car):
		car.controls_locked = false
	if car != player:
		state.wants_pit = false
		update_ai_pit_note()

# The player's stop: the needle sweeps to and fro across the gauge, the green zone somewhere on it

func start_minigame() -> void:
	job = 0
	results.clear()
	panel.stop_time = 0.0
	panel.results = results
	panel.visible = true
	panel.pop_in()
	next_job()

func next_job() -> void:
	job_state = Job.SWEEP
	job_elapsed = 0.0
	needle = 0.0
	needle_dir = 1.0
	zone = randf_range(0.3, 0.85)
	panel.job = job
	panel.zone = zone
	panel.message = ""

func run_minigame(delta: float) -> void:
	var state: CarState = states[player]
	panel.stop_time = state.held_for
	job_elapsed += delta
	match job_state:
		Job.SWEEP:
			needle += needle_dir * SWEEP_SPEEDS[job] * delta
			if needle > 1.0:
				needle = 2.0 - needle
				needle_dir = -1.0
			elif needle < 0.0:
				needle = -needle
				needle_dir = 1.0
			if job_elapsed >= SLOW_JOB:
				finish_job("SLOW")
		Job.FUMBLE:
			job_timer -= delta
			if job_timer <= 0.0:
				job_state = Job.SWEEP
				panel.message = ""
				if job_elapsed >= SLOW_JOB:
					finish_job("SLOW")
		Job.RESULT:
			job_timer -= delta
			if job_timer <= 0.0:
				job += 1
				if job >= JOBS.size():
					finish_minigame()
					return
				next_job()
	# The tank fills a quarter with every job done
	var target: float = lerpf(state.start_fuel, 1.0, float(results.size()) / JOBS.size())
	player.fuel = move_toward(player.fuel, target, delta * 1.5)
	panel.needle = needle
	panel.fumbling = job_state == Job.FUMBLE
	panel.queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if not panel.visible or not states.has(player) or not states[player].holding or event.is_echo():
		return
	var clicked: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if clicked or event.is_action_pressed("bounce") or event.is_action_pressed("hook") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		press()

func press() -> void:
	if job_state != Job.SWEEP:
		return
	var off: float = absf(needle - zone)
	if off <= GOLD_WIDTH / 2.0:
		finish_job("PERFECT")
	elif off <= GREEN_WIDTH / 2.0:
		finish_job("GOOD")
	else:
		job_state = Job.FUMBLE
		job_timer = FUMBLE_TIME
		panel.flash("FUMBLE!", UIStyle.RED)
		play(Synth.clank(), 0.9)

func finish_job(result: String) -> void:
	results.append(result)
	job_state = Job.RESULT
	job_timer = RESULT_TIME
	match result:
		"PERFECT":
			panel.flash("PERFECT!", UIStyle.YELLOW)
			play(Synth.wrench(), 1.15)
		"GOOD":
			panel.flash("GOOD", Color(0.35, 0.9, 0.45))
			play(Synth.wrench(), 1.0)
		_:
			panel.flash("TOO SLOW", UIStyle.MUTED)
			play(Synth.wrench(), 0.85)
	hop_crew(0)

func finish_minigame() -> void:
	var state: CarState = states[player]
	var perfect: bool = results.count("PERFECT") == JOBS.size()
	var sub: String = "%.2fs" % state.held_for
	if perfect and RaceSettings.power_ups_enabled():
		var bonus: int = PowerUps.random_kind()
		player.items.append(bonus)
		sub = "PERFECT STOP!  +" + PowerUps.item_name(bonus)
	elif perfect:
		sub = "PERFECT STOP!  %.2fs" % state.held_for
	hud.show_toast("GO GO GO!", sub, UIStyle.YELLOW if perfect else Color.WHITE)
	panel.pop_out()
	release(player, state)

func play(stream: AudioStream, pitch: float) -> void:
	sound.stream = stream
	sound.pitch_scale = pitch
	sound.play()

# The crew bounce about while their car is in, and jump when a job is done
var crew_hops: Array[float] = []
var crew_clock: float = 0.0

func hop_crew(box: int) -> void:
	if box >= 0 and box < crew_hops.size():
		crew_hops[box] = 1.0

func animate_crews(delta: float) -> void:
	crew_clock += delta
	for box in track.crews.size():
		var busy: bool = false
		for car in states:
			if states[car].box == box and states[car].holding:
				busy = true
		crew_hops[box] = move_toward(crew_hops[box], 0.0, delta * 4.0)
		var crew: Array = track.crews[box]
		for k in crew.size():
			var member: Node3D = crew[k]
			var base: Vector3 = crew_base[member]
			var lift: float = 0.0
			if busy:
				lift = absf(sin(crew_clock * 11.0 + k * 1.7)) * 0.12 + sin(crew_hops[box] * PI) * 0.45
			member.position = base + Vector3(0, lift, 0)

# The pit stop gauge, in the lower middle of the screen

class PitPanel extends Control:
	const SIZE := Vector2(560, 196)
	const GAUGE := Rect2(40, 92, 480, 34)
	var job: int = 0
	var zone: float = 0.5
	var needle: float = 0.0
	var fumbling: bool = false
	var stop_time: float = 0.0
	var results: Array[String] = []
	var message: String = ""
	var message_colour := Color.WHITE
	var message_time: float = 0.0

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		custom_minimum_size = SIZE
		size = SIZE
		offset_left = -SIZE.x / 2.0
		offset_right = SIZE.x / 2.0
		offset_top = -SIZE.y - 40.0
		offset_bottom = -40.0
		pivot_offset = SIZE / 2.0
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func pop_in() -> void:
		modulate.a = 0.0
		scale = Vector2(0.85, 0.85)
		var tween := create_tween().set_parallel()
		tween.tween_property(self, "modulate:a", 1.0, 0.2)
		tween.tween_property(self, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func pop_out() -> void:
		var tween := create_tween()
		tween.tween_interval(0.3)
		tween.tween_property(self, "modulate:a", 0.0, 0.25)
		tween.tween_callback(hide)

	func flash(text: String, colour: Color) -> void:
		message = text
		message_colour = colour
		message_time = 1.0

	func _process(delta: float) -> void:
		if message_time > 0.0:
			message_time = maxf(message_time - delta * 2.5, 0.0)
			queue_redraw()

	func _draw() -> void:
		var display: Font = UIStyle.display_font()
		var body: Font = UIStyle.body_font()
		draw_style_box(UIStyle.box(Color(0.04, 0.05, 0.08, 0.9), 16, 0, UIStyle.YELLOW, 3), Rect2(Vector2.ZERO, SIZE))

		# Title, the job, and the stop clock
		draw_string(display, Vector2(24, 40), "PIT STOP", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, UIStyle.YELLOW)
		var job_text: String = "%d/%d  %s" % [mini(job + 1, PitStop.JOBS.size()), PitStop.JOBS.size(), PitStop.JOBS[mini(job, PitStop.JOBS.size() - 1)]]
		draw_string(display, Vector2(24, 74), job_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
		draw_right(display, Vector2(SIZE.x - 24, 54), "%.1fs" % stop_time, 34, Color.WHITE)

		# The gauge: the green zone, the gold sweet spot in the middle of it, and the needle
		draw_style_box(UIStyle.box(Color(0.13, 0.14, 0.18), 8, 0, Color(1, 1, 1, 0.25), 2), GAUGE)
		var green := Rect2(GAUGE.position.x + (zone - PitStop.GREEN_WIDTH / 2.0) * GAUGE.size.x, GAUGE.position.y + 3,
			PitStop.GREEN_WIDTH * GAUGE.size.x, GAUGE.size.y - 6)
		draw_style_box(UIStyle.box(Color(0.2, 0.75, 0.35), 5, 0), green)
		var gold := Rect2(GAUGE.position.x + (zone - PitStop.GOLD_WIDTH / 2.0) * GAUGE.size.x, GAUGE.position.y + 3,
			PitStop.GOLD_WIDTH * GAUGE.size.x, GAUGE.size.y - 6)
		draw_style_box(UIStyle.box(UIStyle.YELLOW, 4, 0), gold)
		var x: float = GAUGE.position.x + needle * GAUGE.size.x
		var needle_colour: Color = UIStyle.RED if fumbling else Color.WHITE
		draw_line(Vector2(x, GAUGE.position.y - 8), Vector2(x, GAUGE.end.y + 8), Color(0, 0, 0, 0.6), 7.0)
		draw_line(Vector2(x, GAUGE.position.y - 6), Vector2(x, GAUGE.end.y + 6), needle_colour, 4.0)
		draw_colored_polygon(PackedVector2Array([Vector2(x - 9, GAUGE.position.y - 16), Vector2(x + 9, GAUGE.position.y - 16),
			Vector2(x, GAUGE.position.y - 5)]), needle_colour)

		# One light per job: gold for perfect, green for good, grey for slow
		for k in PitStop.JOBS.size():
			var c := Vector2(40 + 14 + k * 34, 160)
			var colour := Color(1, 1, 1, 0.12)
			if k < results.size():
				match results[k]:
					"PERFECT": colour = UIStyle.YELLOW
					"GOOD": colour = Color(0.35, 0.9, 0.45)
					_: colour = Color(0.5, 0.52, 0.56)
			draw_circle(c, 11.0, colour)
			if k == job and k >= results.size():
				draw_arc(c, 14.0, 0.0, TAU, 24, Color.WHITE, 2.0, true)
		draw_right(body, Vector2(SIZE.x - 24, 168), "SPACE / CLICK  -  HIT THE GREEN", 15, UIStyle.MUTED)

		# PERFECT! / GOOD / FUMBLE!, fading
		if message != "" and message_time > 0.0:
			var colour: Color = message_colour
			colour.a = minf(message_time * 2.0, 1.0)
			draw_right(display, Vector2(SIZE.x - 24, 82), message, 30, colour)

	func draw_right(font: Font, at: Vector2, text: String, font_size: int, colour: Color) -> void:
		var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, Vector2(at.x - width, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)
