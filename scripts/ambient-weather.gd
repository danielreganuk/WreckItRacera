class_name AmbientWeather
extends Node3D

# GPU-driven biome atmosphere & weather particle field that smoothly follows the active camera.
# Brings every circuit to life with rain streaks (Neon Tokyo), rising volcanic embers (Volcano),
# alpine snowfall (Glacier), cosmic stardust (Space), golden fireflies (Jungle), desert dust
# (Egypt), pastel sugar sparkles (Candy), British drizzle (Tesco), or sunlit stadium air motes.

var theme_id: String = ""
var particles: GPUParticles3D = null

static func attach_to(parent: Node, biome: String = "") -> AmbientWeather:
	if parent == null:
		return null
	var existing := parent.get_node_or_null("AmbientWeather") as AmbientWeather
	if existing != null:
		existing.queue_free()
	var w := AmbientWeather.new()
	w.name = "AmbientWeather"
	w.theme_id = biome
	parent.add_child.call_deferred(w)
	return w

func _ready() -> void:
	_build_particles()

func _process(_delta: float) -> void:
	if particles == null:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam != null:
		# Anchor the weather volume around the camera's forward look target so particles surround the track
		var anchor: Vector3 = cam.global_position - cam.global_transform.basis.z * 14.0
		anchor.y = maxf(anchor.y, 4.0)
		global_position = anchor

func _build_particles() -> void:
	var scale_f: float = GraphicsSettings.particle_scale()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(24.0, 9.0, 24.0)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.disable_receive_shadows = true

	var mesh: Mesh
	var base_count: int = 120
	var life: float = 2.6

	match theme_id:
		"neon_tokyo":
			# Diagonal glinting cyberpunk rain streaks catching cyan/magenta city light
			base_count = 360
			life = 0.72
			pm.direction = Vector3(-0.18, -1.0, 0.08).normalized()
			pm.spread = 4.0
			pm.initial_velocity_min = 24.0
			pm.initial_velocity_max = 32.0
			pm.gravity = Vector3(0, -14.0, 0)
			pm.color = Color(0.72, 0.92, 1.0, 0.42)
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			var box := BoxMesh.new()
			box.size = Vector3(0.025, 0.85, 0.025)
			mesh = box
		"tesco":
			# Fine misty UK car park drizzle
			base_count = 240
			life = 0.85
			pm.direction = Vector3(-0.12, -1.0, 0.05).normalized()
			pm.spread = 6.0
			pm.initial_velocity_min = 18.0
			pm.initial_velocity_max = 24.0
			pm.gravity = Vector3(0, -10.0, 0)
			pm.color = Color(0.82, 0.88, 0.96, 0.28)
			var box := BoxMesh.new()
			box.size = Vector3(0.02, 0.55, 0.02)
			mesh = box
		"volcano":
			# Rising glowing volcanic embers & hot ash sparks
			base_count = 220
			life = 3.2
			pm.direction = Vector3(0.15, 1.0, -0.10).normalized()
			pm.spread = 32.0
			pm.initial_velocity_min = 1.8
			pm.initial_velocity_max = 4.5
			pm.gravity = Vector3(0.6, 0.8, -0.3)
			pm.turbulence_enabled = true
			pm.turbulence_noise_strength = 1.4
			pm.turbulence_noise_scale = 2.5
			pm.color = Color(1.0, 0.52, 0.10, 0.92)
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			var q := QuadMesh.new()
			q.size = Vector2(0.16, 0.16)
			mesh = q
		"glacier":
			# Soft drifting alpine snowfall
			base_count = 300
			life = 3.8
			pm.direction = Vector3(0.22, -1.0, 0.12).normalized()
			pm.spread = 22.0
			pm.initial_velocity_min = 2.8
			pm.initial_velocity_max = 5.2
			pm.gravity = Vector3(0.4, -0.8, 0.2)
			pm.turbulence_enabled = true
			pm.turbulence_noise_strength = 0.9
			pm.turbulence_noise_scale = 3.0
			pm.color = Color(0.95, 0.98, 1.0, 0.78)
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			var q := QuadMesh.new()
			q.size = Vector2(0.15, 0.15)
			mesh = q
		"space":
			# Drifting cosmic stardust & cyan energy motes
			base_count = 180
			life = 4.2
			pm.direction = Vector3(0.0, 0.2, -1.0).normalized()
			pm.spread = 180.0
			pm.initial_velocity_min = 0.8
			pm.initial_velocity_max = 2.6
			pm.gravity = Vector3.ZERO
			pm.color = Color(0.42, 0.92, 1.0, 0.72)
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			var q := QuadMesh.new()
			q.size = Vector2(0.14, 0.14)
			mesh = q
		"egypt":
			# Sunlit desert dust motes blowing across the dunes
			base_count = 160
			life = 3.4
			pm.direction = Vector3(1.0, 0.08, 0.35).normalized()
			pm.spread = 24.0
			pm.initial_velocity_min = 3.5
			pm.initial_velocity_max = 6.5
			pm.gravity = Vector3(0, -0.25, 0)
			pm.color = Color(1.0, 0.88, 0.62, 0.42)
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			var q := QuadMesh.new()
			q.size = Vector2(0.16, 0.16)
			mesh = q
		"jungle":
			# Golden sunlit rainforest fireflies & canopy pollen
			base_count = 170
			life = 4.0
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 180.0
			pm.initial_velocity_min = 0.4
			pm.initial_velocity_max = 1.6
			pm.gravity = Vector3.ZERO
			pm.turbulence_enabled = true
			pm.turbulence_noise_strength = 1.1
			pm.turbulence_noise_scale = 2.2
			pm.color = Color(0.95, 1.0, 0.48, 0.82)
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			var q := QuadMesh.new()
			q.size = Vector2(0.16, 0.16)
			mesh = q
		"candy":
			# Floating pastel sugar sparkles
			base_count = 150
			life = 3.6
			pm.direction = Vector3(0, -0.5, 0)
			pm.spread = 180.0
			pm.initial_velocity_min = 0.6
			pm.initial_velocity_max = 1.8
			pm.gravity = Vector3(0, -0.2, 0)
			pm.color = Color(1.0, 0.82, 0.94, 0.65)
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			var q := QuadMesh.new()
			q.size = Vector2(0.15, 0.15)
			mesh = q
		_:
			# Monza / Brazil / Classic: subtle sunlit atmospheric air motes
			base_count = 90
			life = 4.0
			pm.direction = Vector3(0.4, 0.1, 0.2).normalized()
			pm.spread = 160.0
			pm.initial_velocity_min = 0.5
			pm.initial_velocity_max = 1.4
			pm.gravity = Vector3.ZERO
			pm.color = Color(1.0, 0.97, 0.88, 0.30)
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			var q := QuadMesh.new()
			q.size = Vector2(0.12, 0.12)
			mesh = q

	# Soft fade-in / fade-out alpha curve so particles never pop abruptly
	var alpha_curve := Curve.new()
	alpha_curve.add_point(Vector2(0.0, 0.0))
	alpha_curve.add_point(Vector2(0.18, 1.0))
	alpha_curve.add_point(Vector2(0.82, 1.0))
	alpha_curve.add_point(Vector2(1.0, 0.0))
	var alpha_tex := CurveTexture.new()
	alpha_tex.curve = alpha_curve
	pm.alpha_curve = alpha_tex

	particles = GPUParticles3D.new()
	particles.amount = maxi(int(round(float(base_count) * scale_f)), 24)
	particles.lifetime = life
	particles.preprocess = minf(life * 0.7, 2.0)
	particles.visibility_aabb = AABB(Vector3(-32, -16, -32), Vector3(64, 32, 64))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.process_material = pm
	particles.material_override = mat
	particles.draw_pass_1 = mesh
	add_child(particles)
