class_name FireBall
extends Node3D

# A fireball from the FIREBALL power-up. It flies out ahead of the car that fired it, skimming over
# the road and following it up and down hills, and bends gently towards a car in front of it. A car
# it hits is burnt (see Vehicle.burn) and goes back to its last safe spot. It burns out after LIFE
# seconds, or when it runs into a wall.
#
# Add it to the scene, then call launch().

const SPEED: float = 30.0          # on top of the speed of the car that fired it
const LIFE: float = 2.6
const HIT_RADIUS: float = 1.5
const RIDE_HEIGHT: float = 0.8     # above the road
const HOME_RANGE: float = 30.0
const HOME_ARC_DEG: float = 35.0
const TURN_RATE: float = 2.2       # radians per second it can bend towards a target
const GROUND_MASK: int = 1

var shooter: Vehicle
var direction: Vector3
var speed: float
var age: float = 0.0
var done: bool = false

var core: MeshInstance3D
var halo: MeshInstance3D
var light: OmniLight3D
var trail: GPUParticles3D
var smoke: GPUParticles3D

static var _res: Dictionary = {}

func launch(by: Vehicle, from: Vector3, heading: Vector3, base_speed: float) -> void:
	shooter = by
	global_position = from
	direction = Vector3(heading.x, 0.0, heading.z).normalized()
	speed = SPEED + maxf(base_speed, 0.0)
	build()

func _physics_process(delta: float) -> void:
	if done:
		return
	age += delta
	if age >= LIFE:
		burst_out(false)
		return

	# Home in a little on the best car ahead
	var target: Vehicle = pick_target()
	if target != null:
		var want: Vector3 = target.sphere.global_position - global_position
		want.y = 0.0
		want = want.normalized()
		var angle: float = direction.signed_angle_to(want, Vector3.UP)
		direction = direction.rotated(Vector3.UP, clampf(angle, -TURN_RATE * delta, TURN_RATE * delta))

	var from: Vector3 = global_position
	var to: Vector3 = from + direction * speed * delta
	var space := get_world_3d().direct_space_state

	# Ride over the road at a steady height; over a gap it drops
	var down := PhysicsRayQueryParameters3D.create(to + Vector3(0, 4, 0), to + Vector3(0, -8, 0), GROUND_MASK)
	var ground: Dictionary = space.intersect_ray(down)
	if not ground.is_empty():
		to.y = lerpf(to.y, ground["position"].y + RIDE_HEIGHT, minf(delta * 14.0, 1.0))
	else:
		to.y -= 9.0 * delta

	# A wall stops it (a slope it can climb does not)
	var ahead := PhysicsRayQueryParameters3D.create(from, to, GROUND_MASK)
	var wall: Dictionary = space.intersect_ray(ahead)
	if not wall.is_empty() and wall["normal"].y < 0.45:
		global_position = wall["position"]
		burst_out(false)
		return
	global_position = to

	for node in get_tree().get_nodes_in_group("vehicles"):
		var car := node as Vehicle
		if car == null or car == shooter or not car.can_be_hit():
			continue
		var offset: Vector3 = car.sphere.global_position - global_position
		if Vector2(offset.x, offset.z).length() < HIT_RADIUS and absf(offset.y) < 2.0:
			car.burn(shooter)
			burst_out(true)
			return

	# Flicker
	var flicker: float = 1.0 + sin(age * 47.0) * 0.08 + sin(age * 31.0) * 0.06
	core.scale = Vector3.ONE * flicker
	halo.scale = Vector3.ONE * (2.0 - flicker)
	light.light_energy = 3.0 * flicker

# The closest car in a cone ahead of the fireball
func pick_target() -> Vehicle:
	var min_dot: float = cos(deg_to_rad(HOME_ARC_DEG))
	var best: Vehicle = null
	var best_d: float = HOME_RANGE
	for node in get_tree().get_nodes_in_group("vehicles"):
		var car := node as Vehicle
		if car == null or car == shooter or not car.can_be_hit():
			continue
		var rel: Vector3 = car.sphere.global_position - global_position
		rel.y = 0.0
		var d: float = rel.length()
		if d < best_d and d > 0.01 and rel.normalized().dot(direction) > min_dot:
			best = car
			best_d = d
	return best

# Stop and burst: a big burst when it hits a car, a small puff when it just burns out
func burst_out(hit: bool) -> void:
	done = true
	core.visible = false
	halo.visible = false
	trail.emitting = false
	smoke.emitting = false
	var res := SkyBomb.resources()
	for key in (["fire", "smoke"] if hit else ["fire"]):
		var spec: Dictionary = res[key]
		var particles := GPUParticles3D.new()
		particles.amount = spec["amount"] if hit else 10
		particles.lifetime = spec["lifetime"] * (1.0 if hit else 0.6)
		particles.one_shot = true
		particles.explosiveness = spec["explosiveness"]
		particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		particles.process_material = spec["process"]
		particles.draw_pass_1 = spec["mesh"]
		particles.visibility_aabb = AABB(Vector3(-10, -4, -10), Vector3(20, 14, 20))
		particles.scale = Vector3.ONE * (0.8 if hit else 0.45)
		add_child(particles)
		particles.emitting = true
	if hit:
		var boom := AudioStreamPlayer3D.new()
		boom.stream = Synth.boom()
		boom.volume_db = -4.0
		boom.unit_size = 10.0
		boom.pitch_scale = randf_range(1.3, 1.5)
		add_child(boom)
		boom.play()
	var tween := create_tween()
	tween.tween_property(light, "light_energy", 6.0 if hit else 1.0, 0.05)
	tween.tween_property(light, "light_energy", 0.0, 0.4)
	tween.tween_interval(1.6)
	tween.tween_callback(queue_free)

func build() -> void:
	var res := resources()
	core = MeshInstance3D.new()
	core.mesh = res["core"]
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)
	halo = MeshInstance3D.new()
	halo.mesh = res["halo"]
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)

	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.15)
	light.light_energy = 3.0
	light.omni_range = 6.0
	add_child(light)

	trail = make_trail(res["trail_process"], res["fire_quad"], 36, 0.18)
	smoke = make_trail(res["smoke_process"], res["smoke_quad"], 16, 0.5)

func make_trail(process: ParticleProcessMaterial, mesh: Mesh, amount: int, lifetime: float) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = lifetime
	particles.fixed_fps = 60
	particles.local_coords = false
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.process_material = process
	particles.draw_pass_1 = mesh
	particles.visibility_aabb = AABB(Vector3(-40, -6, -40), Vector3(80, 12, 80))
	add_child(particles)
	particles.emitting = true
	return particles

# Meshes and particle materials, made once and shared by every fireball
static func resources() -> Dictionary:
	if not _res.is_empty():
		return _res
	var core_material := StandardMaterial3D.new()
	core_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_material.albedo_color = Color(1.0, 0.92, 0.6)
	var core := SphereMesh.new()
	core.radius = 0.32
	core.height = 0.64
	core.material = core_material
	_res["core"] = core

	var halo_material := StandardMaterial3D.new()
	halo_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_material.albedo_color = Color(1.0, 0.4, 0.08, 0.35)
	var halo := SphereMesh.new()
	halo.radius = 0.6
	halo.height = 1.2
	halo.material = halo_material
	_res["halo"] = halo

	var smoke_texture: Texture2D = preload("res://sprites/smoke.png")
	_res["fire_quad"] = SkyBomb.quad(SkyBomb.particle_material(smoke_texture, true))
	_res["smoke_quad"] = SkyBomb.quad(SkyBomb.particle_material(smoke_texture, false))

	var fire := ParticleProcessMaterial.new()
	fire.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 0.25
	fire.direction = Vector3(0, 1, 0)
	fire.spread = 180.0
	fire.initial_velocity_min = 0.3
	fire.initial_velocity_max = 1.2
	fire.gravity = Vector3(0, 2.0, 0)
	fire.angle_min = -180.0
	fire.angle_max = 180.0
	fire.scale_min = 0.35
	fire.scale_max = 0.6
	fire.scale_curve = SkyBomb.curve_texture([Vector2(0, 1.0), Vector2(1, 0.2)])
	fire.color_ramp = SkyBomb.gradient_texture([0.0, 0.3, 0.7, 1.0],
		[Color(1, 0.8, 0.45, 0.6), Color(1, 0.45, 0.1, 0.45), Color(0.8, 0.15, 0.02, 0.25), Color(0.2, 0.03, 0.0, 0)])
	_res["trail_process"] = fire

	var smoke := ParticleProcessMaterial.new()
	smoke.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.3
	smoke.direction = Vector3(0, 1, 0)
	smoke.spread = 40.0
	smoke.initial_velocity_min = 0.5
	smoke.initial_velocity_max = 1.5
	smoke.gravity = Vector3(0, 1.0, 0)
	smoke.damping_min = 1.0
	smoke.damping_max = 2.0
	smoke.angle_min = -180.0
	smoke.angle_max = 180.0
	smoke.scale_min = 0.45
	smoke.scale_max = 0.8
	smoke.scale_curve = SkyBomb.curve_texture([Vector2(0, 0.4), Vector2(1, 1.0)])
	smoke.alpha_curve = SkyBomb.curve_texture([Vector2(0, 0), Vector2(0.25, 1), Vector2(1, 0)])
	smoke.color = Color(0.2, 0.18, 0.17, 0.35)
	_res["smoke_process"] = smoke
	return _res
