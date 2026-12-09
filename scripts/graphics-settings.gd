class_name GraphicsSettings
extends RefCounted

# Production graphics, upscaling & atmospheric rendering preset system.
# Applied live to the menu's 3D backdrop, track previews, and every race scene,
# and persisted to user://graphics.cfg so preferences carry across sessions.

enum Quality { LOW, MEDIUM, HIGH, ULTRA }

const QUALITY_NAMES: Array[String] = ["LOW", "MEDIUM", "HIGH", "ULTRA"]
const QUALITY_HINTS: Array[String] = [
	"Max FPS · FXAA, crisp shadows, procedural skies",
	"Balanced · 2x MSAA, 2-split shadows, bloom & fog",
	"Recommended · 4x MSAA, 4-split shadows, SSAO & SSR",
	"Showcase · 4x MSAA, SSR, SSAO + SSIL global bounce",
]

const RENDER_SCALES: Array[float] = [0.85, 1.0, 1.25, 1.5]
const RENDER_SCALE_NAMES: Array[String] = ["85% FSR", "100%", "125% SS", "150% 4K"]

const CONFIG_PATH := "user://graphics.cfg"

static var _loaded: bool = false
static var quality: Quality = Quality.HIGH
static var render_scale: float = 1.0
static var show_fps: bool = false
static var speed_lines: bool = true
static var camera_shake: bool = true

static var _sky_shader: Shader = null
static var _studio_sky_shader: Shader = null

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		quality = clampi(int(cfg.get_value("graphics", "quality", Quality.HIGH)), Quality.LOW, Quality.ULTRA) as Quality
		render_scale = clampf(float(cfg.get_value("graphics", "render_scale", 1.0)), 0.75, 1.5)
		show_fps = bool(cfg.get_value("graphics", "show_fps", false))
		speed_lines = bool(cfg.get_value("graphics", "speed_lines", true))
		camera_shake = bool(cfg.get_value("graphics", "camera_shake", true))

static func save() -> void:
	_loaded = true
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "quality", int(quality))
	cfg.set_value("graphics", "render_scale", render_scale)
	cfg.set_value("graphics", "show_fps", show_fps)
	cfg.set_value("graphics", "speed_lines", speed_lines)
	cfg.set_value("graphics", "camera_shake", camera_shake)
	cfg.save(CONFIG_PATH)

static func set_quality(q: Quality) -> void:
	quality = clampi(int(q), Quality.LOW, Quality.ULTRA) as Quality
	save()

static func set_render_scale(scale: float) -> void:
	render_scale = clampf(scale, 0.75, 1.5)
	save()

static func render_scale_index() -> int:
	ensure_loaded()
	var best_idx: int = 1
	var best_diff: float = 999.0
	for i in RENDER_SCALES.size():
		var d: float = absf(RENDER_SCALES[i] - render_scale)
		if d < best_diff:
			best_diff = d
			best_idx = i
	return best_idx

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
		_: return 1.2

static func is_dark_theme(theme_id: String) -> bool:
	return theme_id == "space" or theme_id == "neon_tokyo" or theme_id == "volcano"

static func _sky_mode_for(theme_id: String) -> int:
	match theme_id:
		"space": return 1
		"neon_tokyo": return 2
		"volcano": return 3
		_: return 0

static func apply_to_viewport(vp: Viewport) -> void:
	if vp == null:
		return
	ensure_loaded()
	vp.scaling_3d_scale = render_scale
	if render_scale < 0.99:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		vp.fsr_sharpness = 0.25
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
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

	# 1. WorldEnvironment: Atmospheric Volumetric Sky + Sky IBL + AgX + SSR + Fog + SSAO/SSIL
	var we := root.get_node_or_null("Environment") as WorldEnvironment
	if we != null and we.environment != null:
		var env := we.environment.duplicate() as Environment
		_configure_environment(env, env_cfg, theme_id)
		we.environment = env

	# 2. Directional Sun: High-res PSSM cascade splits tuned for angled chase camera
	var sun := root.get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		_configure_sun(sun, env_cfg, theme_id)

	# 3. Camera far plane: keep distant skylines, mountains & atmospheric fog crisp
	var cam := root.get_node_or_null("View/Camera") as Camera3D
	if cam != null:
		cam.far = maxf(cam.far, 240.0)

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

	# Custom Procedural Atmospheric Sky Shader: volumetric drifting clouds, solar halo,
	# space nebulae & cyberpunk horizon glow — feeds live Sky IBL reflections on cars, wet roads & lakes!
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = _get_sky_shader()
	sky_mat.set_shader_parameter("sky_top", sky_top)
	sky_mat.set_shader_parameter("sky_horizon", sky_horizon)
	sky_mat.set_shader_parameter("ground_horizon", ground_horizon)
	sky_mat.set_shader_parameter("ground_bottom", ground_bottom)
	sky_mat.set_shader_parameter("sky_mode", _sky_mode_for(theme_id))
	sky_mat.set_shader_parameter("cloud_coverage", _cloud_coverage_for(theme_id))
	sky_mat.set_shader_parameter("sky_energy", float(env_cfg.get("sky_energy", 1.08)))

	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_REALTIME if quality >= Quality.HIGH else Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128 if quality <= Quality.MEDIUM else Sky.RADIANCE_SIZE_256

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.background_color = bg_col

	# Blend atmospheric sky lighting with biome ambient tint for deep contrast & readable shadows
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = ambient_col
	env.ambient_light_sky_contribution = 0.44 if is_dark_theme(theme_id) else 0.68
	env.ambient_light_energy = ambient_energy
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# AgX filmic tonemapping preserves rich automotive paint & luminous HDR highlights
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = float(env_cfg.get("exposure", 1.05))
	env.tonemap_white = 4.2

	# Broadcast motorsport color grading
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.01
	env.adjustment_contrast = float(env_cfg.get("contrast", 1.07))
	env.adjustment_saturation = float(env_cfg.get("saturation", 1.10))

	# Calibrated cinematic bloom/glow
	env.glow_enabled = quality >= Quality.MEDIUM
	env.glow_normalized = false
	env.glow_intensity = 0.72 if is_dark_theme(theme_id) else 0.48
	env.glow_strength = clampf(glow_str * 0.88, 0.58, 1.42)
	env.glow_bloom = 0.12 if is_dark_theme(theme_id) else 0.06
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 0.92 if is_dark_theme(theme_id) else 1.06
	env.glow_hdr_scale = 2.0
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.38)
	env.set_glow_level(2, 0.58)
	env.set_glow_level(3, 0.36)
	env.set_glow_level(4, 0.16)
	env.set_glow_level(5, 0.0)

	# Real-time Screen-Space Reflections on wet Tokyo roads, Glacier ice, lakes & clearcoat paint
	env.ssr_enabled = quality >= Quality.HIGH
	if env.ssr_enabled:
		env.ssr_max_steps = 44 if quality == Quality.HIGH else 64
		env.ssr_fade_in = 0.15
		env.ssr_fade_out = 1.8
		env.ssr_depth_tolerance = 0.28

	# Atmospheric depth fog with sun-scatter aerial perspective
	var want_fog: bool = quality >= Quality.MEDIUM and fog_density > 0.01 and theme_id != "space"
	env.fog_enabled = want_fog
	if want_fog:
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = fog_col
		env.fog_light_energy = 1.02
		env.fog_sun_scatter = 0.24
		env.fog_density = fog_density
		env.fog_depth_begin = fog_begin
		env.fog_depth_end = fog_end
		env.fog_depth_curve = 1.32
		env.fog_sky_affect = 0.32

	# Performance-smart SSAO & SSIL per quality tier
	match quality:
		Quality.LOW:
			env.ssao_enabled = false
			env.ssil_enabled = false
		Quality.MEDIUM:
			env.ssao_enabled = true
			env.ssao_radius = 1.2
			env.ssao_intensity = 1.55
			env.ssao_power = 1.8
			env.ssil_enabled = false
		Quality.HIGH:
			env.ssao_enabled = true
			env.ssao_radius = 1.45
			env.ssao_intensity = 1.9
			env.ssao_power = 1.85
			env.ssil_enabled = false
		Quality.ULTRA:
			env.ssao_enabled = true
			env.ssao_radius = 1.65
			env.ssao_intensity = 2.15
			env.ssao_power = 1.9
			env.ssil_enabled = true
			env.ssil_radius = 2.6
			env.ssil_intensity = 0.85

static func _cloud_coverage_for(theme_id: String) -> float:
	match theme_id:
		"egypt": return 0.18
		"tesco": return 0.62
		"glacier": return 0.42
		"jungle": return 0.50
		"candy": return 0.36
		"monza", "brazil": return 0.38
		_: return 0.40

static func _configure_sun(sun: DirectionalLight3D, env_cfg: Dictionary, theme_id: String) -> void:
	if env_cfg.has("sun_color"):
		sun.light_color = env_cfg["sun_color"]
	else:
		sun.light_color = Color(1.0, 0.96, 0.89)
	if env_cfg.has("sun_energy"):
		sun.light_energy = float(env_cfg["sun_energy"])
	else:
		sun.light_energy = 1.36

	sun.shadow_enabled = true
	sun.shadow_bias = 0.038
	sun.shadow_normal_bias = 1.05
	sun.shadow_opacity = 0.74 if is_dark_theme(theme_id) else 0.80
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_pancake_size = 4.0

	match quality:
		Quality.LOW:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun.directional_shadow_max_distance = 56.0
		Quality.MEDIUM:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_split_1 = 0.24
			sun.directional_shadow_max_distance = 82.0
		Quality.HIGH:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_split_1 = 0.13
			sun.directional_shadow_split_2 = 0.33
			sun.directional_shadow_split_3 = 0.60
			sun.directional_shadow_max_distance = 108.0
		Quality.ULTRA:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_split_1 = 0.11
			sun.directional_shadow_split_2 = 0.28
			sun.directional_shadow_split_3 = 0.56
			sun.directional_shadow_max_distance = 138.0

# Custom Atmospheric Volumetric Sky Shader (daylight clouds, deep-space nebulae, neon city clouds, volcanic ash)
static func _get_sky_shader() -> Shader:
	if _sky_shader != null:
		return _sky_shader
	var s := Shader.new()
	s.code = """shader_type sky;

uniform vec3 sky_top : source_color = vec3(0.20, 0.50, 0.88);
uniform vec3 sky_horizon : source_color = vec3(0.76, 0.88, 0.99);
uniform vec3 ground_horizon : source_color = vec3(0.36, 0.44, 0.38);
uniform vec3 ground_bottom : source_color = vec3(0.10, 0.14, 0.12);
uniform int sky_mode = 0; // 0=daylight clouds, 1=space nebula, 2=neon tokyo night, 3=volcano caldera
uniform float cloud_coverage = 0.40;
uniform float sky_energy = 1.08;

float shash(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float snoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(shash(i), shash(i + vec2(1.0, 0.0)), u.x),
		mix(shash(i + vec2(0.0, 1.0)), shash(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	for (int k = 0; k < 4; k++) {
		v += a * snoise(p);
		p = p * 2.06 + vec2(19.3, 41.7);
		a *= 0.48;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float y = dir.y;
	vec3 sun_dir = LIGHT0_ENABLED ? normalize(LIGHT0_DIRECTION) : normalize(vec3(0.45, 0.62, -0.58));
	float sun_dot = max(dot(dir, sun_dir), 0.0);

	vec3 col;
	if (y >= 0.0) {
		float h_curve = pow(clamp(y, 0.0, 1.0), 0.42);
		col = mix(sky_horizon, sky_top, h_curve);

		if (sky_mode == 1) {
			// DEEP SPACE: swirling cyan/magenta Milky Way nebula + crisp twinkling stars
			vec2 suv = dir.xz / (y + 0.35);
			float band = exp(-pow((dir.x * 0.65 + dir.z * 0.45 - dir.y * 0.35) * 2.4, 2.0));
			float neb1 = fbm(suv * 1.4 + vec2(TIME * 0.004, 0.0));
			float neb2 = fbm(suv * 2.8 - vec2(0.0, TIME * 0.003));
			vec3 neb_col = mix(vec3(0.14, 0.56, 0.96), vec3(0.86, 0.18, 0.78), neb2);
			col += neb_col * band * smoothstep(0.32, 0.82, neb1) * 0.55;
			// Multi-scale crisp starfield
			vec2 cell = floor(dir.xz / (y + 0.42) * 85.0);
			vec2 cf = fract(dir.xz / (y + 0.42) * 85.0) - 0.5;
			float sr = shash(cell);
			if (sr > 0.955) {
				float twinkle = 0.72 + 0.28 * sin(TIME * 3.2 + sr * 90.0);
				float star = smoothstep(0.24, 0.02, length(cf)) * twinkle * smoothstep(0.02, 0.18, y);
				vec3 scol = mix(vec3(0.75, 0.88, 1.0), vec3(1.0, 0.88, 0.72), fract(sr * 37.0));
				col += scol * star * 1.85;
			}
		} else if (sky_mode == 2) {
			// NEON TOKYO: drifting midnight rain clouds underlit by cyan & hot-pink city light pollution
			vec2 cuv = dir.xz / (y + 0.20) * 1.45 + vec2(TIME * 0.018, TIME * 0.010);
			float cl = smoothstep(0.42, 0.78, fbm(cuv)) * smoothstep(0.02, 0.24, y);
			float city_glow = pow(1.0 - clamp(y, 0.0, 1.0), 3.2);
			vec3 neon_bounce = mix(vec3(0.10, 0.78, 1.0), vec3(1.0, 0.16, 0.64), 0.5 + 0.5 * sin(dir.x * 2.8 + dir.z * 1.9));
			col += neon_bounce * city_glow * 0.46;
			col = mix(col, mix(col * 0.55, neon_bounce * 0.68, 0.45 + 0.35 * city_glow), cl * 0.72);
		} else if (sky_mode == 3) {
			// VOLCANO: billowing dark volcanic ash clouds underlit from below by fiery magma glow
			vec2 cuv = dir.xz / (y + 0.22) * 1.35 + vec2(TIME * 0.022, -TIME * 0.014);
			float cl = smoothstep(0.36, 0.76, fbm(cuv)) * smoothstep(0.01, 0.22, y);
			float caldera_glow = pow(1.0 - clamp(y, 0.0, 1.0), 2.8);
			vec3 magma_light = vec3(1.0, 0.34, 0.06);
			col += magma_light * caldera_glow * 0.52;
			vec3 ash_col = mix(vec3(0.14, 0.08, 0.09), magma_light * 0.95, caldera_glow * 0.65);
			col = mix(col, ash_col, cl * 0.78);
		} else {
			// DAYLIGHT BIOMES: Rayleigh/Mie solar scattering + volumetric sunlit drifting clouds
			vec3 sun_col = LIGHT0_ENABLED ? LIGHT0_COLOR : vec3(1.0, 0.96, 0.88);
			float mie = pow(sun_dot, 10.0) * 0.36 + pow(sun_dot, 90.0) * 0.65;
			float sun_disc = smoothstep(0.9985, 0.9996, sun_dot) * 3.8;
			col += sun_col * (mie + sun_disc);

			// Horizon warm atmospheric haze band
			float haze = pow(1.0 - clamp(y, 0.0, 1.0), 4.5);
			col = mix(col, sky_horizon * 1.08, haze * 0.35);

			// Multi-layered drifting cumulus clouds with sunlit silver rims
			if (y > 0.015) {
				vec2 cuv = dir.xz / (y + 0.19) * 1.15 + vec2(TIME * 0.011, TIME * 0.005);
				float n_base = fbm(cuv);
				float n_detail = snoise(cuv * 3.4 - vec2(TIME * 0.015, 0.0));
				float thresh = mix(0.66, 0.38, clamp(cloud_coverage, 0.0, 1.0));
				float cloud = smoothstep(thresh, thresh + 0.26, n_base * 0.82 + n_detail * 0.18);
				cloud *= smoothstep(0.02, 0.20, y) * smoothstep(0.98, 0.68, y);
				float lit = clamp(0.55 + sun_dot * 0.45 + (n_detail - 0.5) * 0.35, 0.0, 1.0);
				vec3 shadow_tint = mix(sky_top * 0.72, sky_horizon * 0.86, 0.5);
				vec3 bright_tint = mix(vec3(1.0, 0.99, 0.97), sun_col * 1.15, 0.35);
				vec3 c_col = mix(shadow_tint, bright_tint, lit) + sun_col * pow(sun_dot, 8.0) * 0.35;
				col = mix(col, c_col, cloud * 0.82);
			}
		}
	} else {
		float g_curve = pow(clamp(-y, 0.0, 1.0), 0.35);
		col = mix(ground_horizon, ground_bottom, g_curve);
	}

	COLOR = col * sky_energy;
}
"""
	_sky_shader = s
	return s

# Automotive Photography Studio Sky Shader (softbox reflection strips for CarSelect showroom)
static func create_studio_sky(accent: Color = Color(1.0, 0.78, 0.15)) -> Sky:
	if _studio_sky_shader == null:
		var s := Shader.new()
		s.code = """shader_type sky;

uniform vec3 accent_color : source_color = vec3(1.0, 0.78, 0.15);

void sky() {
	vec3 d = normalize(EYEDIR);
	float y = d.y;
	vec3 col = mix(vec3(0.05, 0.07, 0.12), vec3(0.14, 0.19, 0.30), smoothstep(-0.2, 0.85, y));

	// Overhead photography softbox reflection strips (paint crisp specular lines across car roof & hood)
	float top_strip_a = smoothstep(0.28, 0.08, abs(d.x)) * smoothstep(0.50, 0.76, y) * smoothstep(0.98, 0.84, abs(d.z));
	float side_strip_l = smoothstep(0.14, 0.02, abs(y - 0.24)) * smoothstep(0.55, 0.88, -d.x);
	float side_strip_r = smoothstep(0.14, 0.02, abs(y - 0.20)) * smoothstep(0.55, 0.88, d.x);
	float horizon_rim = exp(-pow((y - 0.03) * 9.0, 2.0));

	col += vec3(1.0, 0.98, 0.95) * top_strip_a * 2.2;
	col += vec3(0.82, 0.92, 1.0) * side_strip_l * 1.45;
	col += mix(vec3(1.0, 0.93, 0.84), accent_color, 0.32) * side_strip_r * 1.35;
	col += mix(vec3(0.35, 0.48, 0.70), accent_color, 0.25) * horizon_rim * 0.55;

	COLOR = col;
}
"""
		_studio_sky_shader = s
	var mat := ShaderMaterial.new()
	mat.shader = _studio_sky_shader
	mat.set_shader_parameter("accent_color", accent)
	var sky := Sky.new()
	sky.sky_material = mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	return sky
