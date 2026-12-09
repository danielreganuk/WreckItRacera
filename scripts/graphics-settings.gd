class_name GraphicsSettings
extends RefCounted

# Graphics & performance preset system. Applied live to the menu's 3D backdrop and every race scene,
# and persisted to user://graphics.cfg so preferences carry across sessions.

enum Quality { LOW, MEDIUM, HIGH, ULTRA }

const QUALITY_NAMES: Array[String] = ["LOW", "MEDIUM", "HIGH", "ULTRA"]
const QUALITY_HINTS: Array[String] = [
	"Max FPS · No SSAO, crisp shadows, FXAA",
	"Balanced · 2x MSAA, 2-split shadows, soft bloom",
	"Recommended · 4x MSAA, 4-split shadows, SSAO & fog",
	"Maximum · 4x MSAA, full SSAO + SSIL global bounce",
]

const CONFIG_PATH := "user://graphics.cfg"

static var _loaded: bool = false
static var quality: Quality = Quality.HIGH
static var show_fps: bool = false
static var speed_lines: bool = true
static var camera_shake: bool = true

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		quality = clampi(int(cfg.get_value("graphics", "quality", Quality.HIGH)), Quality.LOW, Quality.ULTRA) as Quality
		show_fps = bool(cfg.get_value("graphics", "show_fps", false))
		speed_lines = bool(cfg.get_value("graphics", "speed_lines", true))
		camera_shake = bool(cfg.get_value("graphics", "camera_shake", true))

static func save() -> void:
	_loaded = true
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "quality", int(quality))
	cfg.set_value("graphics", "show_fps", show_fps)
	cfg.set_value("graphics", "speed_lines", speed_lines)
	cfg.set_value("graphics", "camera_shake", camera_shake)
	cfg.save(CONFIG_PATH)

static func set_quality(q: Quality) -> void:
	quality = clampi(int(q), Quality.LOW, Quality.ULTRA) as Quality
	save()

static func set_show_fps(on: bool) -> void:
	show_fps = on
	save()

static func set_speed_lines(on: bool) -> void:
	speed_lines = on
	save()

static func set_camera_shake(on: bool) -> void:
	camera_shake = on
	save()

static func particle_scale() -> float:
	ensure_loaded()
	match quality:
		Quality.LOW: return 0.45
		Quality.MEDIUM: return 0.72
		Quality.HIGH: return 1.0
		_: return 1.15

static func is_dark_theme(theme_id: String) -> bool:
	return theme_id == "space" or theme_id == "neon_tokyo" or theme_id == "volcano"

static func apply_to_viewport(vp: Viewport) -> void:
	if vp == null:
		return
	ensure_loaded()
	match quality:
		Quality.LOW:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		Quality.MEDIUM:
			vp.msaa_3d = Viewport.MSAA_2X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		Quality.HIGH, Quality.ULTRA:
			vp.msaa_3d = Viewport.MSAA_4X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED

static func apply_to_scene(root: Node, env_cfg: Dictionary = {}, theme_id: String = "") -> void:
	if root == null:
		return
	ensure_loaded()
	if root.is_inside_tree():
		apply_to_viewport(root.get_viewport())

	# 1. WorldEnvironment: Procedural Sky + Sky IBL Reflections + AgX Tonemapping + Fog + SSAO/Bloom
	var we := root.get_node_or_null("Environment") as WorldEnvironment
	if we != null and we.environment != null:
		var env := we.environment.duplicate() as Environment
		_configure_environment(env, env_cfg, theme_id)
		we.environment = env

	# 2. Directional Sun: PSSM cascade splits tuned for angled chase camera
	var sun := root.get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		_configure_sun(sun, env_cfg, theme_id)

	# 3. Camera far plane: keep distant landmarks & atmospheric fog smooth without popping
	var cam := root.get_node_or_null("View/Camera") as Camera3D
	if cam != null:
		cam.far = maxf(cam.far, 210.0)

static func _configure_environment(env: Environment, env_cfg: Dictionary, theme_id: String) -> void:
	var bg_col: Color = env_cfg.get("bg", Color(0.46, 0.70, 0.95))
	var sky_top: Color = env_cfg.get("sky_top", bg_col.darkened(0.28))
	var sky_horizon: Color = env_cfg.get("sky_horizon", bg_col.lightened(0.18))
	var ground_horizon: Color = env_cfg.get("ground_horizon", bg_col.darkened(0.15))
	var ground_bottom: Color = env_cfg.get("ground_bottom", bg_col.darkened(0.55))
	var ambient_col: Color = env_cfg.get("ambient", Color(0.64, 0.74, 0.88))
	var ambient_energy: float = float(env_cfg.get("ambient_energy", 0.92))
	var glow_str: float = float(env_cfg.get("glow", 0.95))
	var fog_col: Color = env_cfg.get("fog_color", sky_horizon.lerp(bg_col, 0.35))
	var fog_begin: float = float(env_cfg.get("fog_begin", 68.0))
	var fog_end: float = float(env_cfg.get("fog_end", 215.0))
	var fog_density: float = float(env_cfg.get("fog_density", 0.55))

	# Rich ProceduralSky gives cars, wet roads, water and glass authentic sky IBL reflections
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = sky_top
	sky_mat.sky_horizon_color = sky_horizon
	sky_mat.sky_curve = float(env_cfg.get("sky_curve", 0.14))
	sky_mat.sky_energy_multiplier = float(env_cfg.get("sky_energy", 1.05))
	sky_mat.ground_bottom_color = ground_bottom
	sky_mat.ground_horizon_color = ground_horizon
	sky_mat.ground_curve = 0.08
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.12

	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128 if quality <= Quality.MEDIUM else Sky.RADIANCE_SIZE_256

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.background_color = bg_col

	# Blend sky lighting with biome ambient color for readable shadows & crisp contrast
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = ambient_col
	env.ambient_light_sky_contribution = 0.42 if is_dark_theme(theme_id) else 0.65
	env.ambient_light_energy = ambient_energy
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# AgX filmic tonemapping preserves saturated racing liveries and glowing neon highlights
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = float(env_cfg.get("exposure", 1.04))
	env.tonemap_white = 4.0

	# Subtle broadcast motorsport colour grading
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = float(env_cfg.get("contrast", 1.06))
	env.adjustment_saturation = float(env_cfg.get("saturation", 1.08))

	# Calibrated bloom/glow: only HDR emissives & specular peaks bloom cleanly
	env.glow_enabled = quality >= Quality.MEDIUM
	env.glow_normalized = false
	env.glow_intensity = 0.65 if is_dark_theme(theme_id) else 0.45
	env.glow_strength = clampf(glow_str * 0.85, 0.55, 1.35)
	env.glow_bloom = 0.10 if is_dark_theme(theme_id) else 0.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 0.95 if is_dark_theme(theme_id) else 1.08
	env.glow_hdr_scale = 2.0
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.35)
	env.set_glow_level(2, 0.55)
	env.set_glow_level(3, 0.35)
	env.set_glow_level(4, 0.15)
	env.set_glow_level(5, 0.0)

	# Atmospheric depth fog for aerial perspective (never obscures the player car)
	var want_fog: bool = quality >= Quality.MEDIUM and fog_density > 0.01 and theme_id != "space"
	env.fog_enabled = want_fog
	if want_fog:
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = fog_col
		env.fog_light_energy = 1.0
		env.fog_sun_scatter = 0.18
		env.fog_density = fog_density
		env.fog_depth_begin = fog_begin
		env.fog_depth_end = fog_end
		env.fog_depth_curve = 1.35
		env.fog_sky_affect = 0.35

	# Performance-smart SSAO & SSIL per quality tier
	match quality:
		Quality.LOW:
			env.ssao_enabled = false
			env.ssil_enabled = false
		Quality.MEDIUM:
			env.ssao_enabled = true
			env.ssao_radius = 1.2
			env.ssao_intensity = 1.5
			env.ssao_power = 1.8
			env.ssil_enabled = false
		Quality.HIGH:
			env.ssao_enabled = true
			env.ssao_radius = 1.4
			env.ssao_intensity = 1.85
			env.ssao_power = 1.85
			env.ssil_enabled = false
		Quality.ULTRA:
			env.ssao_enabled = true
			env.ssao_radius = 1.6
			env.ssao_intensity = 2.1
			env.ssao_power = 1.9
			env.ssil_enabled = true
			env.ssil_radius = 2.5
			env.ssil_intensity = 0.75

static func _configure_sun(sun: DirectionalLight3D, env_cfg: Dictionary, theme_id: String) -> void:
	if env_cfg.has("sun_color"):
		sun.light_color = env_cfg["sun_color"]
	else:
		sun.light_color = Color(1.0, 0.96, 0.89)
	if env_cfg.has("sun_energy"):
		sun.light_energy = float(env_cfg["sun_energy"])
	else:
		sun.light_energy = 1.32

	sun.shadow_enabled = true
	sun.shadow_bias = 0.045
	sun.shadow_normal_bias = 1.15
	sun.shadow_opacity = 0.72 if is_dark_theme(theme_id) else 0.78
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_pancake_size = 4.0

	match quality:
		Quality.LOW:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun.directional_shadow_max_distance = 52.0
		Quality.MEDIUM:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_split_1 = 0.24
			sun.directional_shadow_max_distance = 75.0
		Quality.HIGH:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_split_1 = 0.14
			sun.directional_shadow_split_2 = 0.34
			sun.directional_shadow_split_3 = 0.62
			sun.directional_shadow_max_distance = 98.0
		Quality.ULTRA:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_split_1 = 0.12
			sun.directional_shadow_split_2 = 0.30
			sun.directional_shadow_split_3 = 0.58
			sun.directional_shadow_max_distance = 128.0
