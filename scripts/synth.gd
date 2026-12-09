class_name Synth
extends RefCounted

# Sound effects made in code, so no extra audio files ship with the game. Each one is built the
# first time it is asked for and then reused.

const RATE: int = 22050

static var _cache: Dictionary = {}

static func to_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var peak: float = 0.001
	for v in samples:
		peak = maxf(peak, absf(v))
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(samples[i] / peak * 0.95 * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = samples.size()
	return wav

# An explosion: a noise burst that darkens as it dies away, over a low thump
static func boom() -> AudioStreamWAV:
	if not _cache.has("boom"):
		var n: int = int(RATE * 1.5)
		var s := PackedFloat32Array()
		s.resize(n)
		var a: float = 0.0
		var b: float = 0.0
		var phase: float = 0.0
		for i in n:
			var t: float = float(i) / RATE
			var k: float = lerpf(0.55, 0.035, minf(t / 0.7, 1.0))
			a += (randf_range(-1.0, 1.0) - a) * k
			b += (a - b) * k
			phase += TAU * (62.0 - 30.0 * minf(t, 1.0)) / RATE
			var thump: float = sin(phase) * exp(-t * 5.0)
			var envelope: float = minf(t / 0.003, 1.0) * exp(-t * 2.8)
			s[i] = (b * 3.0 + thump * 0.9) * envelope
		_cache["boom"] = to_wav(s)
	return _cache["boom"]

# A falling bomb: a falling tone that gets louder as it comes down
static func whistle(duration: float) -> AudioStreamWAV:
	var key: String = "whistle%.2f" % duration
	if not _cache.has(key):
		var n: int = int(RATE * duration)
		var s := PackedFloat32Array()
		s.resize(n)
		var phase: float = 0.0
		for i in n:
			var t: float = float(i) / RATE
			var u: float = t / duration
			phase += TAU * 1700.0 * pow(0.35, u) / RATE
			var envelope: float = (0.25 + 0.75 * u) * minf((duration - t) / 0.03, 1.0) * minf(t / 0.05, 1.0)
			s[i] = (sin(phase) + sin(phase * 2.01) * 0.15) * envelope
		_cache[key] = to_wav(s)
	return _cache[key]

# A low, rolling rumble that loops without a click
static func rumble() -> AudioStreamWAV:
	if not _cache.has("rumble"):
		var n: int = int(RATE * 2.0)
		var fade: int = int(RATE * 0.15)
		var raw := PackedFloat32Array()
		raw.resize(n + fade)
		var a: float = 0.0
		var b: float = 0.0
		for i in raw.size():
			var t: float = float(i) / RATE
			a += (randf_range(-1.0, 1.0) - a) * 0.06
			b += (a - b) * 0.06
			var wobble: float = 0.6 + 0.4 * sin(TAU * 3.1 * t) * sin(TAU * 1.3 * t)
			raw[i] = b * wobble
		# Blend the extra tail into the start so the loop point is seamless
		var s := PackedFloat32Array()
		s.resize(n)
		for i in n:
			s[i] = raw[i]
			if i < fade:
				var w: float = float(i) / fade
				s[i] = raw[i] * w + raw[n + i] * (1.0 - w)
		_cache["rumble"] = to_wav(s, true)
	return _cache["rumble"]

# A slot-machine reel clicking past one symbol: a short bright click
static func tick() -> AudioStreamWAV:
	if not _cache.has("tick"):
		var n: int = int(RATE * 0.03)
		var s := PackedFloat32Array()
		s.resize(n)
		var last: float = 0.0
		for i in n:
			var t: float = float(i) / RATE
			var noise: float = randf_range(-1.0, 1.0)
			var bright: float = noise - last   # a crude high-pass, so it clicks rather than hisses
			last = noise
			s[i] = (bright * 0.5 + sin(TAU * 2400.0 * t) * 0.6) * exp(-t * 160.0)
		_cache["tick"] = to_wav(s)
	return _cache["tick"]

# A reel landing: a two-note bell
static func ding() -> AudioStreamWAV:
	if not _cache.has("ding"):
		var n: int = int(RATE * 0.9)
		var s := PackedFloat32Array()
		s.resize(n)
		for i in n:
			var t: float = float(i) / RATE
			var note: float = 1318.5 if t < 0.09 else 1760.0
			var since: float = t if t < 0.09 else t - 0.09
			var bell: float = sin(TAU * note * t) + sin(TAU * note * 2.0 * t) * 0.35 + sin(TAU * note * 3.01 * t) * 0.15
			s[i] = bell * exp(-since * 5.0) * minf(since / 0.004, 1.0)
		_cache["ding"] = to_wav(s)
	return _cache["ding"]

# Nitro: a rush of air that sweeps up, over a low roar
static func whoosh() -> AudioStreamWAV:
	if not _cache.has("whoosh"):
		var duration: float = 1.1
		var n: int = int(RATE * duration)
		var s := PackedFloat32Array()
		s.resize(n)
		var a: float = 0.0
		var b: float = 0.0
		var phase: float = 0.0
		for i in n:
			var t: float = float(i) / RATE
			var u: float = t / duration
			var k: float = lerpf(0.05, 0.5, minf(u * 2.5, 1.0))
			a += (randf_range(-1.0, 1.0) - a) * k
			b += (a - b) * k
			phase += TAU * lerpf(70.0, 140.0, u) / RATE
			var envelope: float = minf(t / 0.05, 1.0) * pow(1.0 - u, 1.5)
			s[i] = (b * 2.0 + sin(phase) * 0.5 + sin(phase * 2.0) * 0.2) * envelope
		_cache["whoosh"] = to_wav(s)
	return _cache["whoosh"]

# Oil hitting the road: a wet, falling blorp
static func splat() -> AudioStreamWAV:
	if not _cache.has("splat"):
		var duration: float = 0.4
		var n: int = int(RATE * duration)
		var s := PackedFloat32Array()
		s.resize(n)
		var a: float = 0.0
		var phase: float = 0.0
		for i in n:
			var t: float = float(i) / RATE
			a += (randf_range(-1.0, 1.0) - a) * 0.25
			phase += TAU * lerpf(320.0, 70.0, minf(t / 0.25, 1.0)) / RATE
			s[i] = (sin(phase) * 0.9 + a * 0.6) * minf(t / 0.004, 1.0) * exp(-t * 9.0)
		_cache["splat"] = to_wav(s)
	return _cache["splat"]

# A fireball launching: a quick roaring rush of flame
static func fwoosh() -> AudioStreamWAV:
	if not _cache.has("fwoosh"):
		var duration: float = 0.7
		var n: int = int(RATE * duration)
		var s := PackedFloat32Array()
		s.resize(n)
		var a: float = 0.0
		var b: float = 0.0
		for i in n:
			var t: float = float(i) / RATE
			var k: float = lerpf(0.6, 0.08, minf(t / duration, 1.0))
			a += (randf_range(-1.0, 1.0) - a) * k
			b += (a - b) * k
			var crackle: float = randf_range(-1.0, 1.0) if randf() < 0.02 else 0.0
			s[i] = (b * 2.5 + crackle * 0.6) * minf(t / 0.02, 1.0) * exp(-t * 4.5)
		_cache["fwoosh"] = to_wav(s)
	return _cache["fwoosh"]

# A pit crew's wheel gun: a hard, rattling burst of hammer blows
static func wrench() -> AudioStreamWAV:
	if not _cache.has("wrench"):
		var duration: float = 0.38
		var n: int = int(RATE * duration)
		var s := PackedFloat32Array()
		s.resize(n)
		var last: float = 0.0
		for i in n:
			var t: float = float(i) / RATE
			var hammer: float = fposmod(t * 38.0, 1.0)   # 38 blows a second
			var noise: float = randf_range(-1.0, 1.0)
			var bright: float = noise - last
			last = noise
			var blow: float = exp(-hammer * 14.0)
			var whine: float = sin(TAU * lerpf(900.0, 1300.0, t / duration) * t) * 0.25
			s[i] = (bright * 0.8 * blow + whine) * minf(t / 0.01, 1.0) * minf((duration - t) / 0.06, 1.0)
		_cache["wrench"] = to_wav(s)
	return _cache["wrench"]

# A fumble: a dull clank of dropped metal
static func clank() -> AudioStreamWAV:
	if not _cache.has("clank"):
		var duration: float = 0.45
		var n: int = int(RATE * duration)
		var s := PackedFloat32Array()
		s.resize(n)
		for i in n:
			var t: float = float(i) / RATE
			var ring: float = sin(TAU * 410.0 * t) + sin(TAU * 637.0 * t) * 0.7 + sin(TAU * 1123.0 * t) * 0.4
			s[i] = (ring * exp(-t * 11.0) + randf_range(-1.0, 1.0) * exp(-t * 60.0)) * minf(t / 0.002, 1.0)
		_cache["clank"] = to_wav(s)
	return _cache["clank"]

# Subtle, crisp motorsport UI sound effects
static func ui_hover() -> AudioStreamWAV:
	if not _cache.has("ui_hover"):
		var n: int = int(RATE * 0.028)
		var s := PackedFloat32Array()
		s.resize(n)
		for i in n:
			var t: float = float(i) / RATE
			var env: float = minf(t / 0.002, 1.0) * exp(-t * 155.0)
			s[i] = (sin(TAU * 1480.0 * t) * 0.65 + sin(TAU * 2220.0 * t) * 0.35) * env
		_cache["ui_hover"] = to_wav(s)
	return _cache["ui_hover"]

static func ui_click() -> AudioStreamWAV:
	if not _cache.has("ui_click"):
		var n: int = int(RATE * 0.045)
		var s := PackedFloat32Array()
		s.resize(n)
		for i in n:
			var t: float = float(i) / RATE
			var env: float = minf(t / 0.0015, 1.0) * exp(-t * 95.0)
			var f: float = lerpf(980.0, 1340.0, minf(t / 0.02, 1.0))
			s[i] = (sin(TAU * f * t) * 0.75 + sin(TAU * f * 2.0 * t) * 0.25) * env
		_cache["ui_click"] = to_wav(s)
	return _cache["ui_click"]

static func ui_confirm() -> AudioStreamWAV:
	if not _cache.has("ui_confirm"):
		var n: int = int(RATE * 0.14)
		var s := PackedFloat32Array()
		s.resize(n)
		for i in n:
			var t: float = float(i) / RATE
			var note: float = 880.0 if t < 0.045 else 1318.5
			var dt: float = t if t < 0.045 else t - 0.045
			var env: float = minf(dt / 0.003, 1.0) * exp(-dt * 28.0)
			s[i] = (sin(TAU * note * t) * 0.8 + sin(TAU * note * 1.5 * t) * 0.25) * env
		_cache["ui_confirm"] = to_wav(s)
	return _cache["ui_confirm"]

static func ui_back() -> AudioStreamWAV:
	if not _cache.has("ui_back"):
		var n: int = int(RATE * 0.08)
		var s := PackedFloat32Array()
		s.resize(n)
		for i in n:
			var t: float = float(i) / RATE
			var f: float = lerpf(780.0, 520.0, minf(t / 0.06, 1.0))
			var env: float = minf(t / 0.002, 1.0) * exp(-t * 48.0)
			s[i] = sin(TAU * f * t) * env
		_cache["ui_back"] = to_wav(s)
	return _cache["ui_back"]
