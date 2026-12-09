class_name CarEngineAudio
extends AudioStreamPlayer3D

# The engine orders are harmonics of one four-stroke cycle. Each bank also contributes
# lower orders, most noticeably in the uneven exhaust pulses of the cross-plane V8s.
# The clutch value controls how quickly the engine settles at the next gear's RPM.
const PROFILES := [
	# Rally turbo four, classic naturally aspirated four
	{"idle": 960.0, "redline": 7200.0, "orders": [0.21, 0.09, 0.04, 1.0, 0.04, 0.25, 0.05, 0.40], "clutch": 0.71},
	{"idle": 850.0, "redline": 6800.0, "orders": [0.17, 0.23, 0.05, 0.86, 0.02, 0.09, 0.08, 0.53], "clutch": 0.87},
	# AMG twin-turbo V8
	{"idle": 750.0, "redline": 7100.0, "orders": [0.15, 0.52, 0.13, 0.64, 0.03, 0.21, 0.16, 0.67], "clutch": 0.63},
	# GT3 flat-six, Huracán V10, Skyline turbo straight-six
	{"idle": 1050.0, "redline": 9000.0, "orders": [0.14, 0.08, 0.32, 0.02, 0.08, 0.85, 0.04, 0.16, 0.09, 0.04, 0.03, 0.38], "clutch": 0.64},
	{"idle": 930.0, "redline": 8500.0, "orders": [0.10, 0.08, 0.11, 0.13, 0.48, 0.12, 0.05, 0.06, 0.13, 0.74, 0.04, 0.13, 0.01, 0.06, 0.24], "clutch": 0.60},
	{"idle": 950.0, "redline": 8000.0, "orders": [0.12, 0.04, 0.23, 0.04, 0.03, 0.94, 0.02, 0.05, 0.09, 0.03, 0.04, 0.25], "clutch": 0.80},
	# Mustang cross-plane V8 and Formula V12
	{"idle": 650.0, "redline": 6250.0, "orders": [0.26, 0.72, 0.32, 0.55, 0.09, 0.33, 0.15, 0.51], "clutch": 0.90},
	{"idle": 930.0, "redline": 11800.0, "orders": [0.23, 0.30, 0.09, 0.18, 0.05, 0.66, 0.06, 0.12, 0.04, 0.09, 0.02, 0.91, 0.03, 0.04, 0.08, 0.05, 0.03, 0.28], "clutch": 0.57},
]

const REFERENCE_RPM := 3600.0
# RPM reference speeds for gears 1–6, in m/s. The first five are also upshift points.
const GEAR_SPEEDS := [3.4, 5.1, 6.75, 8.3, 9.95, 14.4]
# Give each gear an audible pull, even when arcade acceleration crosses several speeds quickly.
const GEAR_PULL_SECONDS := [0.85, 0.95, 1.05, 1.20, 1.40]
# Higher gears are closer together, so they need a smaller drop in revs.
const GEAR_ENTRY_RPM := [0.55, 0.58, 0.63, 0.67, 0.71]
const SHIFT_TIME := 0.21

static var _sounds: Dictionary = {}

var _car_index: int
var _profile: Dictionary
var _intake: AudioStreamPlayer3D
var _gear: int = 0
var _gear_pull: float
var _rpm: float
var _shift_left: float
var _shift_start_rpm: float
var _upshifting: bool
var _sputter_phase: float

func get_gear() -> int:
	return _gear + 1

func get_rpm() -> float:
	return _rpm

func get_redline() -> float:
	return float(_profile.get("redline", 7200.0))

func get_rpm_ratio() -> float:
	var idle: float = float(_profile.get("idle", 900.0))
	var redline: float = float(_profile.get("redline", 7200.0))
	return clampf(inverse_lerp(idle, redline, _rpm), 0.0, 1.0)

func _ready() -> void:
	_intake = _make_player("IntakeSound")
	use_profile(0)

func _make_player(player_name: String) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = player_name
	player.attenuation_model = attenuation_model
	player.unit_size = unit_size
	player.max_distance = max_distance
	player.bus = bus
	add_child(player)
	return player

func use_profile(index: int) -> void:
	_car_index = index if index >= 0 and index < PROFILES.size() else 0
	_profile = PROFILES[_car_index]
	if not _sounds.has(_car_index):
		_sounds[_car_index] = [_make_loop(false), _make_loop(true)]
	var sounds: Array = _sounds[_car_index]
	stream = sounds[0]
	_intake.stream = sounds[1]
	_gear = 0
	_gear_pull = 0.0
	_shift_left = 0.0
	_rpm = _profile["idle"]
	pitch_scale = _rpm / REFERENCE_RPM
	_intake.pitch_scale = pitch_scale
	volume_db = -19.0
	_intake.volume_db = -55.0
	play()
	_intake.play()

func update_engine(delta: float, forward_speed: float, throttle: float, quiet: bool, shifting: bool, starved: bool) -> void:
	var load_amount := clampf(throttle, 0.0, 1.0)
	var pulling := load_amount > 0.18 and not starved
	var speed := maxf(forward_speed, 0.0)
	var previous_gear := _gear
	_shift_left = maxf(_shift_left - delta, 0.0)
	_intake.max_db = max_db
	if speed < 1.1:
		_gear = 0
		_gear_pull = 0.0
		_shift_left = 0.0
	elif _shift_left == 0.0 and shifting:
		if _gear > 0 and speed < GEAR_SPEEDS[_gear - 1] * 0.79:
			_gear -= 1
		elif _gear < GEAR_PULL_SECONDS.size():
			var pull_seconds: float = GEAR_PULL_SECONDS[_gear]
			if pulling:
				_gear_pull = minf(_gear_pull + delta * lerpf(0.65, 1.0, load_amount), pull_seconds)
				if _gear_pull >= pull_seconds and speed > GEAR_SPEEDS[_gear]:
					_gear += 1
			else:
				_gear_pull = move_toward(_gear_pull, 0.0, delta * 0.6)
		if _gear != previous_gear:
			_gear_pull = 0.0
			_shift_left = SHIFT_TIME
			_shift_start_rpm = _rpm
			_upshifting = _gear > previous_gear

	var idle: float = _profile["idle"]
	var redline: float = _profile["redline"]
	var drive_rpm: float = (redline * 0.92) * speed / GEAR_SPEEDS[_gear]
	if _gear < GEAR_PULL_SECONDS.size():
		var sweep := smoothstep(0.0, GEAR_PULL_SECONDS[_gear], _gear_pull)
		drive_rpm = minf(drive_rpm, redline * lerpf(GEAR_ENTRY_RPM[_gear], 0.94, sweep))
	var launch_rpm := idle + redline * load_amount * (0.22 if shifting else 0.37)
	var target_rpm := clampf(maxf(drive_rpm, launch_rpm), idle, redline)
	if forward_speed < -0.5:
		target_rpm = minf(redline * 0.55, idle + absf(forward_speed) * redline * 0.085)

	# Keep both loops playing through the shift. Changing RPM and load gives the
	# car its own transition between gears and a brief rev match on downshifts.
	var engine_load := load_amount
	var rpm_response := 14.0
	if _shift_left > 0.0:
		var progress := 1.0 - _shift_left / SHIFT_TIME
		var clutch: float = _profile["clutch"]
		var release := smoothstep(0.0, 0.25, progress) * (1.0 - smoothstep(clutch * 0.55, 1.0, progress))
		target_rpm = lerpf(_shift_start_rpm, target_rpm, smoothstep(0.06, clutch, progress))
		rpm_response = lerpf(rpm_response, 25.0, release)
		if _upshifting:
			engine_load *= 1.0 - release * 0.68
		else:
			var blip := release * (1.0 - load_amount)
			target_rpm += redline * 0.13 * blip
			engine_load += 0.30 * blip

	var sputter := 0.0
	if starved and load_amount > 0.1:
		_sputter_phase += delta * TAU * 7.0
		sputter = pow(0.5 + 0.5 * sin(_sputter_phase), 3.0)
		target_rpm *= 1.0 - sputter * 0.18
	_rpm = lerpf(_rpm, clampf(target_rpm, idle, redline), 1.0 - exp(-delta * rpm_response))
	pitch_scale = _rpm / REFERENCE_RPM
	_intake.pitch_scale = pitch_scale

	var revs := inverse_lerp(idle, redline, _rpm)
	var mix_offset := 6.0 if quiet else 0.0
	var exhaust_db := -19.0 + engine_load * 7.0 + revs * 4.0 - sputter * 7.0
	var intake_db := -32.0 + engine_load * 12.0 + revs * 10.0 - sputter * 12.0
	var blend := 1.0 - exp(-delta * 18.0)
	volume_db = lerpf(volume_db, exhaust_db - mix_offset, blend)
	_intake.volume_db = lerpf(_intake.volume_db, intake_db - mix_offset, blend)

func _make_loop(loaded: bool) -> AudioStreamWAV:
	var orders: Array = _profile["orders"]
	var cycle_count := 18
	var samples := PackedFloat32Array()
	samples.resize(int(Synth.RATE * cycle_count * 120.0 / REFERENCE_RPM))
	var rng := RandomNumberGenerator.new()
	rng.seed = 481 + _car_index * 37 + int(loaded)
	var phases := PackedFloat32Array()
	for _order in orders:
		phases.append(rng.randf_range(-0.7, 0.7))
	var low_noise := 0.0
	var noise_volume := 0.17 if loaded else 0.08
	for i in samples.size():
		var loop_phase := TAU * float(i) / samples.size()
		var cycle := loop_phase * cycle_count + 0.023 * sin(loop_phase * 3.0)
		var signal_value := 0.0
		for k in orders.size():
			var order := k + 1
			var tone := cycle * order + phases[k]
			var amplitude: float = orders[k]
			if loaded:
				signal_value += amplitude * (sin(tone) * 0.63 + sin(tone * 2.0) * 0.32 + sin(tone * 3.0) * 0.14) * (0.45 + order * 0.075)
			else:
				signal_value += amplitude * (sin(tone) + 0.19 * sin(tone * 2.0 - 0.5)) / (1.0 + order * 0.12)
		var noise := rng.randf_range(-1.0, 1.0)
		low_noise = lerpf(low_noise, noise, 0.10)
		# Fade the noise at the seam. The firing tones themselves stay phase-continuous.
		var edge := minf(1.0, minf(i, samples.size() - i) / 96.0)
		var air := (noise - low_noise) * 0.35 + low_noise
		samples[i] = tanh(signal_value * 0.95 + air * noise_volume * edge) * (0.94 + 0.06 * sin(loop_phase * 2.0))
	return Synth.to_wav(samples, true)
