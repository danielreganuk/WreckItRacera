class_name OilSlick
extends Node3D

# A puddle of oil dropped by a car's OIL SPILL power-up. It splashes out onto the road, glossy and
# black with a rainbow sheen, and lies in wait for as long as it takes. The first car to drive into
# it (the one that dropped it included, once it has had a moment to get clear) spins out, and that
# uses the oil up: it smears away and is gone.
#
# Add it to the scene, then call spill() with the car that dropped it and the point on the ground.

const RADIUS: float = 1.7        # how close to the middle a car has to be to slip
const SIZE: float = 4.2          # decal width; the blob fills a little under this
const SMEAR_TIME: float = 0.8    # how long it takes to fade once a car has spun on it
const ARM_TIME: float = 0.8      # the car that dropped it is safe for this long

var dropper: Vehicle
var age: float = 0.0
var inside: Dictionary = {}      # cars that are in the puddle now, so each entry counts once
var spent: bool = false
var decal: Decal
var scale_jitter: float = randf_range(0.9, 1.1)

static var _textures: Dictionary = {}

func spill(by: Vehicle, point: Vector3) -> void:
	dropper = by
	global_position = point
	var textures := make_textures()
	decal = Decal.new()
	decal.texture_albedo = textures["albedo"]
	decal.texture_orm = textures["orm"]
	decal.cull_mask = SkyBomb.NOT_CARS
	decal.upper_fade = 0.3
	decal.lower_fade = 0.3
	decal.rotation.y = randf() * TAU
	decal.size = Vector3(0.4, 2.0, 0.4)
	add_child(decal)

	var splat := AudioStreamPlayer3D.new()
	splat.stream = Synth.splat()
	splat.volume_db = -2.0
	splat.unit_size = 8.0
	splat.pitch_scale = randf_range(0.9, 1.1)
	add_child(splat)
	splat.play()

func _physics_process(delta: float) -> void:
	if decal == null or spent:
		return
	age += delta
	# Splashes out quickly, then sits there until someone drives into it
	var spread: float = 1.0 - pow(1.0 - clampf(age / 0.35, 0.0, 1.0), 3.0)
	var width: float = lerpf(0.4, SIZE * scale_jitter, spread)
	decal.size = Vector3(width, 2.0, width)

	var reach: float = RADIUS * scale_jitter * spread
	for node in get_tree().get_nodes_in_group("vehicles"):
		var car := node as Vehicle
		if car == null:
			continue
		var offset: Vector3 = car.sphere.global_position - global_position
		var touching: bool = Vector2(offset.x, offset.z).length() < reach and absf(offset.y) < 1.6 and car.raycast.is_colliding()
		if touching and not inside.has(car):
			if not (car == dropper and age < ARM_TIME) and car.hit_oil(dropper):
				use_up()
				return
		if touching:
			inside[car] = true
		else:
			inside.erase(car)

# A car has spun on it: the oil smears out under the tyres and fades away
func use_up() -> void:
	spent = true
	var tween := create_tween().set_parallel()
	tween.tween_property(decal, "size", decal.size * Vector3(1.35, 1.0, 1.35), SMEAR_TIME).set_ease(Tween.EASE_OUT)
	tween.tween_property(decal, "modulate:a", 0.0, SMEAR_TIME).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(queue_free)

# A splashy blob with a ragged edge and a few droplets round it: near black with oily rainbow
# swirls, and a glossy roughness map so it catches the light. Made once and shared.
static func make_textures() -> Dictionary:
	if not _textures.is_empty():
		return _textures
	const N: int = 128
	var edge_noise := FastNoiseLite.new()
	edge_noise.seed = 7
	edge_noise.frequency = 0.9
	var sheen_noise := FastNoiseLite.new()
	sheen_noise.seed = 21
	sheen_noise.frequency = 0.035
	sheen_noise.fractal_octaves = 2
	var drops: Array[Vector3] = []   # x, y, radius in -1..1 space
	for i in 7:
		var angle: float = i * 0.9 + randf() * 0.5
		var distance: float = randf_range(0.78, 0.92)
		drops.append(Vector3(cos(angle) * distance, sin(angle) * distance, randf_range(0.04, 0.08)))

	var albedo := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var orm := Image.create(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var p := Vector2(x, y) / ((N - 1) / 2.0) - Vector2.ONE
			var r: float = p.length()
			var angle: float = p.angle()
			# Sampling the noise round a circle keeps the edge seamless
			var edge: float = 0.62 + 0.13 * edge_noise.get_noise_2d(cos(angle) * 1.5, sin(angle) * 1.5)
			var cover: float = clampf((edge - r) / 0.03, 0.0, 1.0)
			for d in drops:
				var dr: float = p.distance_to(Vector2(d.x, d.y))
				cover = maxf(cover, clampf((d.z - dr) / 0.02, 0.0, 1.0))
			var swirl: float = sheen_noise.get_noise_2d(x, y)
			var band: float = clampf(1.0 - absf(swirl - 0.12) / 0.09, 0.0, 1.0)
			var rainbow := Color.from_hsv(fposmod(swirl * 2.2 + 0.55, 1.0), 0.65, 0.5)
			var colour := Color(0.02, 0.018, 0.026).lerp(rainbow, band * 0.55)
			colour.a = cover * 0.95
			albedo.set_pixel(x, y, colour)
			# Occlusion, roughness, metallic: very smooth and a little metallic, like wet oil
			orm.set_pixel(x, y, Color(1.0, 0.06, 0.25, cover))
	_textures["albedo"] = ImageTexture.create_from_image(albedo)
	_textures["orm"] = ImageTexture.create_from_image(orm)
	return _textures
