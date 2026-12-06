class_name SkyBomb
extends Node3D

# One bomb from the air-strike event. Its shadow appears on the ground first, with a red ring that
# marks the blast radius. The shadow tightens and darkens as the bomb whistles down, and FALL_TIME
# later it goes off. Cars inside the ring are thrown away from it, spinning.
#
# Add it to the scene, then call drop() with the point on the ground where it will land.

signal exploded(at: Vector3)

const FALL_TIME: float = 1.5
const DROP_HEIGHT: float = 26.0
const BLAST_RADIUS: float = 2.7
const NOT_CARS: int = 0xFFFFF & ~Vehicle.CAR_LAYER   # decals mark the ground, not the cars driving over them

var ground: Vector3
var age: float = 0.0
var done: bool = false
var bomb: Node3D
var shadow: Decal
var ring: Decal
var whistle: AudioStreamPlayer3D

# Shared between all bombs, built on first use
static var _res: Dictionary = {}

func drop(point: Vector3) -> void:
	ground = point
	global_position = point
	build()

func _process(delta: float) -> void:
	if done:
		return
	age += delta
	var u: float = clampf(age / FALL_TIME, 0.0, 1.0)
	# Falls faster and faster, nose down, with a little wobble
	bomb.position = Vector3(0, DROP_HEIGHT * (1.0 - u * u) + 0.3, 0)
	bomb.rotation.z = sin(age * 9.0) * 0.08
	# The shadow starts wide and faint and ends small and dark; the ring pulses faster near the end
	var shadow_size: float = lerpf(4.2, 1.5, u)
	shadow.size = Vector3(shadow_size, 4.0, shadow_size)
	shadow.modulate.a = lerpf(0.35, 1.0, u)
	var pulse: float = 0.5 + 0.5 * sin(age * lerpf(8.0, 28.0, u))
	ring.modulate.a = lerpf(0.35, 1.0, u) * (0.55 + 0.45 * pulse)
	ring.emission_energy = 0.3 + pulse * 0.7
	if u >= 1.0:
		explode()

# Building blocks

func build() -> void:
	var res := resources()

	shadow = Decal.new()
	shadow.texture_albedo = res["shadow"]
	shadow.cull_mask = NOT_CARS
	shadow.size = Vector3(4.2, 4.0, 4.2)
	shadow.modulate = Color(0, 0, 0, 0.2)
	shadow.upper_fade = 0.2
	shadow.lower_fade = 0.2
	add_child(shadow)

	ring = Decal.new()
	ring.texture_albedo = res["ring"]
	ring.texture_emission = res["ring_glow"]
	ring.cull_mask = NOT_CARS
	ring.size = Vector3(BLAST_RADIUS * 2.0, 4.0, BLAST_RADIUS * 2.0)
	ring.upper_fade = 0.2
	ring.lower_fade = 0.2
	add_child(ring)

	bomb = Node3D.new()
	add_child(bomb)
	var body := MeshInstance3D.new()
	body.mesh = res["body"]
	body.scale = Vector3(1.0, 1.45, 1.0)
	bomb.add_child(body)
	var tail := MeshInstance3D.new()
	tail.mesh = res["tail"]
	tail.position.y = 0.55
	bomb.add_child(tail)
	for angle in [0.0, PI / 2.0]:
		var fin := MeshInstance3D.new()
		fin.mesh = res["fin"]
		fin.position.y = 0.72
		fin.rotation.y = angle
		bomb.add_child(fin)
	var band := MeshInstance3D.new()
	band.mesh = res["band"]
	band.position.y = 0.12
	bomb.add_child(band)

	whistle = AudioStreamPlayer3D.new()
	whistle.stream = Synth.whistle(FALL_TIME)
	whistle.volume_db = -14.0
	whistle.unit_size = 8.0
	whistle.max_db = -4.0
	add_child(whistle)
	whistle.play()

func explode() -> void:
	done = true
	bomb.queue_free()
	shadow.queue_free()
	ring.queue_free()

	var res := resources()
	for car in get_tree().get_nodes_in_group("vehicles"):
		var vehicle := car as Vehicle
		if vehicle == null:
			continue
		var offset: Vector3 = vehicle.sphere.global_position - ground
		var reach: float = Vector2(offset.x, offset.z).length()
		if reach < BLAST_RADIUS + 0.5 and absf(offset.y) < 3.5:
			vehicle.blast(ground, lerpf(1.0, 0.65, clampf(reach / BLAST_RADIUS, 0.0, 1.0)))

	# Fireball, smoke and flying dirt
	for key in ["fire", "smoke", "debris"]:
		var spec: Dictionary = res[key]
		var particles := GPUParticles3D.new()
		particles.amount = spec["amount"]
		particles.lifetime = spec["lifetime"]
		particles.one_shot = true
		particles.explosiveness = spec["explosiveness"]
		particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		particles.process_material = spec["process"]
		particles.draw_pass_1 = spec["mesh"]
		particles.visibility_aabb = AABB(Vector3(-12, -4, -12), Vector3(24, 16, 24))
		particles.position = Vector3(0, 0.3, 0)
		add_child(particles)
		particles.emitting = true

	# A flash of light and a ring of air rushing out along the ground
	var flash := OmniLight3D.new()
	flash.position = Vector3(0, 1.5, 0)
	flash.light_color = Color(1.0, 0.65, 0.25)
	flash.light_energy = 5.0
	flash.omni_range = 8.0
	add_child(flash)
	var wave := MeshInstance3D.new()
	wave.mesh = res["wave"]
	wave.position.y = 0.25
	wave.scale = Vector3.ONE * 0.4
	add_child(wave)

	# A scorch mark that fades away
	var scorch := Decal.new()
	scorch.texture_albedo = res["scorch"]
	scorch.cull_mask = NOT_CARS
	scorch.size = Vector3(3.6, 3.0, 3.6)
	scorch.modulate = Color(1, 1, 1, 0.85)
	scorch.rotation.y = randf() * TAU
	add_child(scorch)

	var boom := AudioStreamPlayer3D.new()
	boom.stream = Synth.boom()
	boom.volume_db = 2.0
	boom.unit_size = 14.0
	boom.pitch_scale = randf_range(0.85, 1.1)
	add_child(boom)
	boom.play()

	var tween := create_tween().set_parallel()
	tween.tween_property(flash, "light_energy", 0.0, 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(wave, "scale", Vector3.ONE * 7.0, 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(wave, "transparency", 1.0, 0.4).set_ease(Tween.EASE_IN)
	tween.tween_property(scorch, "modulate:a", 0.0, 2.5).set_delay(2.5)
	tween.chain().tween_callback(queue_free)

	exploded.emit(ground)

# Meshes, textures and particle systems, made once and shared by every bomb

static func resources() -> Dictionary:
	if not _res.is_empty():
		return _res

	_res["shadow"] = radial([0.0, 0.55, 1.0], [Color(0, 0, 0, 1), Color(0, 0, 0, 0.7), Color(0, 0, 0, 0)])
	_res["ring"] = radial([0.0, 0.78, 0.84, 0.93, 1.0],
		[Color(1, 0.1, 0.05, 0.1), Color(1, 0.1, 0.05, 0.16), Color(1, 0.15, 0.05, 1), Color(1, 0.15, 0.05, 1), Color(1, 0.1, 0.05, 0)])
	_res["ring_glow"] = radial([0.0, 0.78, 0.84, 0.93, 1.0],
		[Color(0, 0, 0, 1), Color(0, 0, 0, 1), Color(1, 0.15, 0.05, 1), Color(1, 0.15, 0.05, 1), Color(0, 0, 0, 1)])
	_res["scorch"] = radial([0.0, 0.45, 0.8, 1.0],
		[Color(0.02, 0.02, 0.02, 0.95), Color(0.05, 0.04, 0.03, 0.85), Color(0.1, 0.08, 0.06, 0.35), Color(0, 0, 0, 0)])

	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.11, 0.12, 0.14)
	metal.metallic = 0.7
	metal.roughness = 0.35
	var body := SphereMesh.new()
	body.radius = 0.32
	body.height = 0.64
	body.material = metal
	_res["body"] = body
	var tail := CylinderMesh.new()
	tail.top_radius = 0.08
	tail.bottom_radius = 0.2
	tail.height = 0.4
	tail.material = metal
	_res["tail"] = tail
	var fin := BoxMesh.new()
	fin.size = Vector3(0.62, 0.3, 0.04)
	fin.material = metal
	_res["fin"] = fin
	var stripe := StandardMaterial3D.new()
	stripe.albedo_color = Color(1.0, 0.78, 0.15)
	stripe.roughness = 0.5
	var band := CylinderMesh.new()
	band.top_radius = 0.33
	band.bottom_radius = 0.33
	band.height = 0.09
	band.material = stripe
	_res["band"] = band

	var wave_material := StandardMaterial3D.new()
	wave_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wave_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wave_material.albedo_color = Color(1.0, 0.9, 0.7, 0.55)
	var wave := TorusMesh.new()
	wave.inner_radius = 0.42
	wave.outer_radius = 0.5
	wave.rings = 32
	wave.ring_segments = 6
	wave.material = wave_material
	_res["wave"] = wave

	var smoke_texture: Texture2D = preload("res://sprites/smoke.png")

	# Fireball: bright additive puffs that burst out and burn down from white to deep orange
	var fire_ramp := gradient_texture([0.0, 0.2, 0.55, 1.0],
		[Color(1, 1, 0.85, 1), Color(1, 0.75, 0.25, 1), Color(0.95, 0.3, 0.05, 0.8), Color(0.2, 0.05, 0.0, 0)])
	var fire_process := ParticleProcessMaterial.new()
	fire_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	fire_process.emission_sphere_radius = 0.5
	fire_process.direction = Vector3(0, 1, 0)
	fire_process.spread = 180.0
	fire_process.initial_velocity_min = 2.0
	fire_process.initial_velocity_max = 6.0
	fire_process.gravity = Vector3(0, 2.5, 0)
	fire_process.damping_min = 4.0
	fire_process.damping_max = 6.0
	fire_process.angle_min = -180.0
	fire_process.angle_max = 180.0
	fire_process.scale_min = 1.4
	fire_process.scale_max = 2.6
	fire_process.scale_curve = curve_texture([Vector2(0, 0.5), Vector2(0.25, 1.0), Vector2(1, 0.7)])
	fire_process.color_ramp = fire_ramp
	_res["fire"] = burst(fire_process, quad(particle_material(smoke_texture, true)), 28, 0.7)

	# Smoke: dark grey puffs that rise and spread after the fire
	var smoke_process := ParticleProcessMaterial.new()
	smoke_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	smoke_process.emission_sphere_radius = 0.7
	smoke_process.direction = Vector3(0, 1, 0)
	smoke_process.spread = 60.0
	smoke_process.initial_velocity_min = 1.0
	smoke_process.initial_velocity_max = 3.0
	smoke_process.gravity = Vector3(0, 1.2, 0)
	smoke_process.damping_min = 1.5
	smoke_process.damping_max = 2.5
	smoke_process.angle_min = -180.0
	smoke_process.angle_max = 180.0
	smoke_process.scale_min = 1.6
	smoke_process.scale_max = 3.0
	smoke_process.scale_curve = curve_texture([Vector2(0, 0.4), Vector2(1, 1.0)])
	smoke_process.alpha_curve = curve_texture([Vector2(0, 0), Vector2(0.2, 1), Vector2(1, 0)])
	smoke_process.color = Color(0.22, 0.2, 0.19, 0.75)
	_res["smoke"] = burst(smoke_process, quad(particle_material(smoke_texture, false)), 18, 2.0, 0.8)

	# Dirt and stones thrown up and out
	var debris_process := ParticleProcessMaterial.new()
	debris_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	debris_process.emission_sphere_radius = 0.4
	debris_process.direction = Vector3(0, 1, 0)
	debris_process.spread = 55.0
	debris_process.initial_velocity_min = 5.0
	debris_process.initial_velocity_max = 11.0
	debris_process.gravity = Vector3(0, -20, 0)
	debris_process.angular_velocity_min = -720.0
	debris_process.angular_velocity_max = 720.0
	debris_process.angle_min = -180.0
	debris_process.angle_max = 180.0
	debris_process.scale_min = 0.6
	debris_process.scale_max = 1.6
	debris_process.color_initial_ramp = gradient_texture([0.0, 1.0], [Color(0.18, 0.14, 0.11), Color(0.45, 0.33, 0.24)])
	var debris_material := StandardMaterial3D.new()
	debris_material.vertex_color_use_as_albedo = true
	debris_material.vertex_color_is_srgb = true
	debris_material.roughness = 1.0
	var chunk := BoxMesh.new()
	chunk.size = Vector3(0.14, 0.11, 0.15)
	chunk.material = debris_material
	_res["debris"] = burst(debris_process, chunk, 26, 1.3)

	return _res

static func radial(offsets: Array, colors: Array) -> GradientTexture2D:
	var texture := GradientTexture2D.new()
	texture.gradient = Gradient.new()
	texture.gradient.offsets = PackedFloat32Array(offsets)
	texture.gradient.colors = PackedColorArray(colors)
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 128
	texture.height = 128
	return texture

static func gradient_texture(offsets: Array, colors: Array) -> GradientTexture1D:
	var texture := GradientTexture1D.new()
	texture.gradient = Gradient.new()
	texture.gradient.offsets = PackedFloat32Array(offsets)
	texture.gradient.colors = PackedColorArray(colors)
	return texture

static func curve_texture(points: Array) -> CurveTexture:
	var curve := Curve.new()
	for p in points:
		curve.add_point(p)
	var texture := CurveTexture.new()
	texture.curve = curve
	return texture

static func particle_material(texture: Texture2D, additive: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = texture
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.disable_receive_shadows = true
	return material

static func quad(material: StandardMaterial3D) -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.material = material
	return mesh

# What a one-shot particle burst needs; the GPUParticles3D node itself is made per explosion
static func burst(process: ParticleProcessMaterial, mesh: Mesh, amount: int, lifetime: float, explosiveness: float = 1.0) -> Dictionary:
	return {"process": process, "mesh": mesh, "amount": amount, "lifetime": lifetime, "explosiveness": explosiveness}
