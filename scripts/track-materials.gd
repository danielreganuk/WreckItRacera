class_name TrackMaterials
extends RefCounted

# Procedural PBR material library + world-space camera occlusion see-through system.
# Materials are cached and shared per (type, theme, accent, finish) to minimize draw-state switches
# and per-frame uniform updates. Anything blocking the camera's sightline to the player car smoothly
# dissolves using ordered 4x4 Bayer dithering.

static var _road_shader: Shader
static var _terrain_shader: Shader
static var _structure_shader: Shader
static var _glow_shader: Shader
static var _pad_shader: Shader
static var _water_shader: Shader
static var _lava_shader: Shader
static var _planet_shader: Shader
static var _planet_ring_shader: Shader

# Active ShaderMaterials in the current scene (WeakRefs to avoid leaks across scene changes)
static var _active_materials: Array[WeakRef] = []
static var _cache: Dictionary = {}   # String key -> WeakRef(ShaderMaterial)
static var _occ_enabled: bool = false
static var _occ_cam: Vector3 = Vector3.ZERO
static var _occ_car: Vector3 = Vector3.ZERO

enum Finish { DEFAULT, CLADDING, GLASS, PAVING }

const THEME_MODES := {
	"": 0,
	"space": 1,
	"tesco": 2,
	"volcano": 3,
	"neon_tokyo": 4,
	"egypt": 5,
	"candy": 6,
	"glacier": 7,
	"jungle": 8,
	"monza": 9,
	"brazil": 9,
}

static func theme_mode_for(theme_id: String) -> int:
	return THEME_MODES.get(theme_id, 0)

static func _color_key(c: Color) -> String:
	return "%02x%02x%02x%02x" % [int(c.r * 255.0), int(c.g * 255.0), int(c.b * 255.0), int(c.a * 255.0)]

static func _get_cached(key: String) -> ShaderMaterial:
	var wr = _cache.get(key)
	if wr is WeakRef:
		var mat = (wr as WeakRef).get_ref()
		if mat is ShaderMaterial:
			return mat as ShaderMaterial
	return null

static func _put_cached(key: String, mat: ShaderMaterial) -> ShaderMaterial:
	_cache[key] = weakref(mat)
	return mat

static func _register(mat: ShaderMaterial) -> ShaderMaterial:
	mat.set_shader_parameter("occlusion_enabled", _occ_enabled)
	mat.set_shader_parameter("cam_pos", _occ_cam)
	mat.set_shader_parameter("car_pos", _occ_car)
	_active_materials.append(weakref(mat))
	if _active_materials.size() > 48:
		var kept: Array[WeakRef] = []
		for wr in _active_materials:
			if wr.get_ref() != null:
				kept.append(wr)
		_active_materials = kept
	return mat

static func update_occlusion(cam_pos: Vector3, car_pos: Vector3, enabled: bool = true) -> void:
	if enabled == _occ_enabled and cam_pos.distance_squared_to(_occ_cam) < 0.0001 and car_pos.distance_squared_to(_occ_car) < 0.0001:
		return
	_occ_enabled = enabled
	_occ_cam = cam_pos
	_occ_car = car_pos
	var write_idx: int = 0
	for i in _active_materials.size():
		var ref = _active_materials[i].get_ref()
		if ref is ShaderMaterial:
			var sm := ref as ShaderMaterial
			sm.set_shader_parameter("occlusion_enabled", enabled)
			sm.set_shader_parameter("cam_pos", cam_pos)
			sm.set_shader_parameter("car_pos", car_pos)
			_active_materials[write_idx] = _active_materials[i]
			write_idx += 1
	_active_materials.resize(write_idx)

static func set_occlusion_enabled(enabled: bool) -> void:
	if enabled == _occ_enabled:
		return
	_occ_enabled = enabled
	var write_idx: int = 0
	for i in _active_materials.size():
		var ref = _active_materials[i].get_ref()
		if ref is ShaderMaterial:
			(ref as ShaderMaterial).set_shader_parameter("occlusion_enabled", enabled)
			_active_materials[write_idx] = _active_materials[i]
			write_idx += 1
	_active_materials.resize(write_idx)

# Shared GLSL helpers: sRGB->linear, hash/value noise/FBM, distance AA, Bayer 4x4 occlusion dither, bump perturbation
const _COMMON_GLSL := """
vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow(max((c + 0.055) / 1.055, vec3(0.0)), vec3(2.4)), step(vec3(0.04045), c));
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm3(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 3; k++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 31.7);
		a *= 0.5;
	}
	return v;
}

float bayer4(vec2 frag_xy) {
	ivec2 ip = ivec2(mod(floor(frag_xy), 4.0));
	int idx = ip.y * 4 + ip.x;
	if (idx == 0) return 0.0 / 16.0;
	if (idx == 1) return 8.0 / 16.0;
	if (idx == 2) return 2.0 / 16.0;
	if (idx == 3) return 10.0 / 16.0;
	if (idx == 4) return 12.0 / 16.0;
	if (idx == 5) return 4.0 / 16.0;
	if (idx == 6) return 14.0 / 16.0;
	if (idx == 7) return 6.0 / 16.0;
	if (idx == 8) return 3.0 / 16.0;
	if (idx == 9) return 11.0 / 16.0;
	if (idx == 10) return 1.0 / 16.0;
	if (idx == 11) return 9.0 / 16.0;
	if (idx == 12) return 15.0 / 16.0;
	if (idx == 13) return 7.0 / 16.0;
	if (idx == 14) return 13.0 / 16.0;
	return 5.0 / 16.0;
}

bool should_occlude_discard(vec3 world_pos, vec2 frag_xy, bool enabled, vec3 c_pos, vec3 v_pos, float rad_far, float min_y_above) {
	if (!enabled) return false;
	vec3 target = v_pos + vec3(0.0, 0.72, 0.0);
	vec3 seg = target - c_pos;
	float seg_len = length(seg);
	if (seg_len < 1.5) return false;
	vec3 dir = seg / seg_len;
	vec3 rel = world_pos - c_pos;
	float proj = dot(rel, dir);
	if (proj <= 0.5 || proj >= seg_len - 1.05) return false;
	if (world_pos.y <= v_pos.y + min_y_above) return false;
	float perp = length(rel - dir * proj);
	float t = clamp(proj / seg_len, 0.0, 1.0);
	float rad = mix(1.5, rad_far, t);
	float mask = 1.0 - smoothstep(rad * 0.48, rad, perp);
	mask *= smoothstep(seg_len - 1.05, seg_len - 2.35, proj);
	mask *= smoothstep(v_pos.y + min_y_above, v_pos.y + min_y_above + 0.55, world_pos.y);
	if (mask <= 0.01) return false;
	float alpha = 1.0 - mask * 0.84;
	return bayer4(frag_xy) > alpha;
}

vec3 perturb_world_normal(vec3 world_pos, vec3 world_norm, float bump_h, float strength) {
	vec3 dpdx = dFdx(world_pos);
	vec3 dpdy = dFdy(world_pos);
	float dhdx = dFdx(bump_h);
	float dhdy = dFdy(bump_h);
	vec3 r1 = cross(dpdy, world_norm);
	vec3 r2 = cross(world_norm, dpdx);
	float det = dot(dpdx, r1);
	if (abs(det) <= 1e-6) return world_norm;
	vec3 grad = (r1 * dhdx + r2 * dhdy) / det;
	float gl = length(grad);
	if (gl > 0.65) grad *= 0.65 / gl;
	return normalize(world_norm - grad * strength);
}
"""

static func _get_road_shader() -> Shader:
	if _road_shader != null:
		return _road_shader
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform int theme_mode = 0;
uniform vec3 line_color : source_color = vec3(0.95, 0.96, 0.98);
uniform vec3 accent_color : source_color = vec3(1.0, 0.78, 0.15);
uniform bool occlusion_enabled = false;
uniform vec3 cam_pos = vec3(0.0);
uniform vec3 car_pos = vec3(0.0);

varying vec3 v_world_pos;
varying vec3 v_world_norm;
varying vec2 v_road_uv;
varying vec2 v_meta;
varying vec3 v_vcol;
""" + _COMMON_GLSL + """

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_road_uv = UV;
	v_meta = UV2;
	v_vcol = srgb_to_linear(COLOR.rgb);
}

void fragment() {
	if (should_occlude_discard(v_world_pos, FRAGCOORD.xy, occlusion_enabled, cam_pos, car_pos, 4.6, 1.35)) {
		discard;
	}

	vec2 wp = v_world_pos.xz;
	float u_lat = abs(v_road_uv.x);   // 0 = lane centre, 1 = road edge, >1 = verge
	float v_along = v_road_uv.y;      // metres along circuit
	float surf = v_meta.x;            // 0 tarmac, 0.25 gravel, 0.5 sand, 0.75 snow, 1.0 mud
	float is_bridge = v_meta.y;       // 1.0 on elevated bridge deck

	// Analytical distance anti-aliasing eliminates far shimmer while keeping close grain razor sharp
	float footprint = length(fwidth(wp));
	float micro_vis = 1.0 - smoothstep(0.03, 0.18, footprint);
	float grit_vis = 1.0 - smoothstep(0.015, 0.085, footprint);

	float macro = fbm3(wp * 0.26);
	float micro = mix(0.5, vnoise(wp * 5.6), micro_vis);
	float grit = mix(0.5, vnoise(wp * 15.5), grit_vis);

	vec3 col = v_vcol;
	float rough = 0.84;
	float spec = 0.34;
	float metal = 0.0;
	float coat = 0.0;
	vec3 emis = vec3(0.0);
	float bump_h = 0.0;

	bool in_road = u_lat < 1.02;

	if (surf < 0.14) {
		// TARMAC / ASPHALT / SPACE DECK / EXPRESSWAY
		col = max(col, vec3(0.028)) + vec3(0.014);
		float aggregate = (grit - 0.5) * 0.26 + (micro - 0.5) * 0.14 + (macro - 0.5) * 0.15;
		// Subtle sunlit mineral flecks in asphalt aggregate
		float mineral = pow(max(grit, 0.0), 7.0) * grit_vis;
		col *= (1.0 + aggregate);
		col += vec3(0.045, 0.048, 0.055) * mineral;
		bump_h = grit * 0.72 + micro * 0.45 + macro * 0.12;
		rough = 0.80 - macro * 0.14 - mineral * 0.20;
		spec = 0.36;

		// Subtle darkened rubber tire wear tracks along the racing lanes
		if (in_road) {
			float rut = exp(-pow((u_lat - 0.42) / 0.15, 2.0));
			col *= (1.0 - rut * 0.15);
			rough = mix(rough, 0.46, rut * 0.60);
		}

		// Bridge deck expansion joints & steel plate seam every 6 metres
		if (is_bridge > 0.5 && in_road) {
			float seam_d = abs(fract(v_along / 6.0) - 0.5) * 6.0;
			float seam = smoothstep(0.09, 0.01, seam_d);
			col = mix(col, col * 0.62 + vec3(0.04), seam);
			metal = max(metal, seam * 0.45);
			rough = mix(rough, 0.35, seam);
			bump_h -= seam * 0.85;
		}

		// Anti-aliased painted lane & shoulder lines
		if (in_road) {
			float u_aa = max(fwidth(u_lat), 0.004);
			float edge_line = smoothstep(0.028 + u_aa, 0.010, abs(u_lat - 0.88));
			float dash_phase = fract(v_along / 8.0);
			float dash_pat = smoothstep(0.44, 0.47, dash_phase) * (1.0 - smoothstep(0.95, 0.98, dash_phase));
			float center_dash = smoothstep(0.032 + u_aa, 0.012, u_lat) * dash_pat;
			float line_wear = 0.80 + 0.20 * micro;

			if (theme_mode == 1) {
				// SPACE: brushed metallic orbital hull deck with glowing HDR energy guide rails
				float p1 = smoothstep(0.06, 0.01, abs(fract(v_along / 4.5) - 0.5) * 4.5);
				float p2 = smoothstep(0.045, 0.008, abs(fract(u_lat * 3.0) - 0.5));
				float panel = clamp(p1 + p2, 0.0, 1.0);
				col *= (1.0 - panel * 0.24);
				metal = 0.42;
				rough = 0.34 + grit * 0.14;
				spec = 0.55;
				col = mix(col, line_color, edge_line * 0.92);
				col = mix(col, accent_color, center_dash * 0.88);
				emis += line_color * edge_line * 1.45 + accent_color * center_dash * 1.15;
				bump_h -= panel * 0.55;
			} else if (theme_mode == 4) {
				// NEON TOKYO: rain-slick midnight expressway with animated raindrop ripples & SSR puddles
				float puddle = smoothstep(0.44, 0.68, macro * 0.75 + micro * 0.25);
				// Expanding concentric raindrop ripples across wet asphalt puddles
				vec2 rcell = floor(wp * 0.75);
				vec2 rf = fract(wp * 0.75) - 0.5;
				float rseed = hash21(rcell);
				float rphase = fract(TIME * (0.85 + rseed * 0.55) + rseed * 6.28);
				float rdist = length(rf - (vec2(hash21(rcell + 3.1), hash21(rcell + 7.4)) - 0.5) * 0.45);
				float ring = sin((rdist - rphase * 0.42) * 38.0) * exp(-abs(rdist - rphase * 0.42) * 18.0) * (1.0 - rphase);
				float ripple = ring * puddle * micro_vis;
				rough = mix(0.42, 0.07, puddle);
				spec = mix(0.46, 0.92, puddle);
				coat = puddle * 0.95;
				col *= mix(1.0, 0.74, puddle);
				bump_h = bump_h * (1.0 - puddle * 0.80) + ripple * 0.45;
				col = mix(col, line_color, edge_line * 0.88 * line_wear);
				col = mix(col, accent_color, center_dash * 0.92 * line_wear);
				emis += accent_color * center_dash * 1.25 + line_color * edge_line * 0.72;
			} else if (theme_mode == 2) {
				// TESCO CAR PARK: UK tarmac with rainwater damp patches & crisp painted lines
				float damp = smoothstep(0.54, 0.80, macro);
				rough = mix(0.86, 0.34, damp);
				spec = mix(0.32, 0.62, damp);
				col *= mix(1.0, 0.84, damp);
				col = mix(col, line_color, edge_line * 0.90 * line_wear);
				col = mix(col, accent_color, center_dash * 0.82 * line_wear);
			} else if (theme_mode == 3) {
				// VOLCANO: scorched dark basalt tarmac with ember-glowing shoulder seams
				float heat_crack = smoothstep(0.06, 0.0, abs(u_lat - 0.89)) * smoothstep(0.42, 0.78, macro);
				col = mix(col, line_color, edge_line * 0.78 * line_wear);
				col = mix(col, line_color, center_dash * 0.58 * line_wear);
				emis += vec3(1.0, 0.36, 0.05) * heat_crack * (1.05 + 0.25 * sin(TIME * 3.0 + v_along * 0.4));
			} else if (theme_mode == 6) {
				// CANDY: glossy embossed wafer ridges & bright icing markings
				float wafer = abs(sin((v_along + u_lat * 4.0) * 2.2)) * abs(sin((v_along - u_lat * 4.0) * 2.2));
				col *= (0.93 + wafer * 0.14);
				bump_h = wafer * 0.75;
				rough = 0.36;
				coat = 0.45;
				col = mix(col, line_color, edge_line * 0.82);
				col = mix(col, accent_color, center_dash * 0.75);
			} else if (theme_mode == 9) {
				// F1 GRAND PRIX: Grade-1 FIA racing asphalt, dark rubbered apex groove & crisp white limits
				float race_groove = exp(-pow((u_lat - 0.34) / 0.22, 2.0));
				float marbles = smoothstep(0.68, 0.90, u_lat) * smoothstep(0.58, 0.86, grit) * grit_vis;
				col *= (1.0 - race_groove * 0.16 - marbles * 0.22);
				rough = mix(0.72, 0.38, race_groove * 0.70);
				float gp_edge = smoothstep(0.036 + u_aa, 0.010, abs(u_lat - 0.90));
				col = mix(col, vec3(0.96, 0.97, 0.99), gp_edge * 0.96 * line_wear);
				rough = mix(rough, 0.58, gp_edge * 0.7);
			} else {
				// Classic / Glacier / Egypt / Jungle tarmac
				col = mix(col, line_color, edge_line * 0.76 * line_wear);
				col = mix(col, line_color, center_dash * 0.58 * line_wear);
			}
		}
	} else if (surf < 0.38) {
		// GRAVEL: coarse stones, ruts, mineral grain
		float stones = mix(0.5, vnoise(wp * 9.5), micro_vis) * 0.62 + grit * 0.38;
		float rut = exp(-pow((u_lat - 0.42) / 0.18, 2.0));
		col *= (0.85 + stones * 0.30) * (1.0 - rut * 0.14);
		bump_h = stones * 1.15;
		rough = 0.92 - rut * 0.08;
	} else if (surf < 0.62) {
		// SAND: sculpted wind ripples & warm sunlit quartz sparkle
		float ripple = sin(wp.x * 1.85 + wp.y * 1.25 + macro * 5.2) * 0.5 + 0.5;
		float sparkle = pow(max(grit, 0.0), 7.0) * grit_vis;
		col *= (0.89 + ripple * 0.16 + (grit - 0.5) * 0.08);
		col += vec3(0.28, 0.24, 0.16) * sparkle;
		bump_h = ripple * 0.92 + grit * 0.25;
		rough = 0.86 - sparkle * 0.55;
	} else if (surf < 0.87) {
		// SNOW & ICE: crystalline glaze, Fresnel ice sheen & sparkling frost glints
		float sparkle = pow(vnoise(wp * 18.0), 7.5) * grit_vis;
		float glaze = smoothstep(0.30, 0.72, macro);
		float rut = exp(-pow((u_lat - 0.40) / 0.18, 2.0));
		col *= (0.93 + micro * 0.11);
		col += vec3(0.34, 0.42, 0.52) * sparkle;
		bump_h = micro * 0.48;
		float ice_mask = clamp(glaze * 0.72 + rut * 0.42, 0.0, 1.0);
		rough = mix(0.52, 0.14, ice_mask);
		spec = mix(0.40, 0.75, ice_mask);
		coat = ice_mask * 0.55;
	} else {
		// MUD: wet glossy reflective water ruts & thick clods
		float squelch = fbm3(wp * 1.65);
		float puddle = smoothstep(0.46, 0.70, squelch);
		col *= (0.82 + squelch * 0.28);
		col = mix(col, col * 0.64, puddle);
		bump_h = (1.0 - puddle) * (micro * 0.75 + grit * 0.35);
		rough = mix(0.84, 0.12, puddle);
		spec = mix(0.28, 0.82, puddle);
		coat = puddle * 0.75;
	}

	// Natural shoulder dirt/grit transition where road meets verge
	float verge_blend = smoothstep(0.95, 1.05, u_lat) * (1.0 - smoothstep(1.06, 1.24, u_lat));
	if (verge_blend > 0.01 && theme_mode != 1) {
		float edge_grit = (micro - 0.5) * 0.16;
		col *= (0.90 + edge_grit * verge_blend);
		rough = mix(rough, 0.90, verge_blend * 0.6);
	}

	float spec_aa = clamp(sqrt(footprint) * 0.34, 0.0, 0.28);
	float bump_strength = (theme_mode == 2 ? mix(0.18, 0.06, smoothstep(0.96, 1.15, u_lat)) : 0.42) * (0.35 + 0.65 * micro_vis);
	vec3 surf_grad = perturb_world_normal(v_world_pos, v_world_norm, bump_h, bump_strength);
	NORMAL = normalize((VIEW_MATRIX * vec4(surf_grad, 0.0)).xyz);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(max(rough, spec_aa), 0.06, 1.0);
	SPECULAR = spec;
	METALLIC = metal;
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = 0.09 + spec_aa * 0.25;
	EMISSION = emis;
}
"""
	_road_shader = s
	return s

static func _get_terrain_shader() -> Shader:
	if _terrain_shader != null:
		return _terrain_shader
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform int theme_mode = 0;
uniform vec3 accent_color : source_color = vec3(1.0, 0.78, 0.15);
uniform vec4 tesco_main_lot = vec4(0.0);
uniform vec4 tesco_overflow_lot = vec4(0.0);
uniform vec4 tesco_delivery_yard = vec4(0.0);

varying vec3 v_world_pos;
varying vec3 v_world_norm;
varying vec3 v_vcol;
""" + _COMMON_GLSL + """

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_vcol = srgb_to_linear(COLOR.rgb);
}

float lot_mask(vec2 p, vec4 bounds) {
	vec2 dist = min(p - bounds.xy, bounds.zw - p);
	return smoothstep(-0.36, 0.08, min(dist.x, dist.y));
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	float footprint = length(fwidth(wp));
	float fine_vis = 1.0 - smoothstep(0.035, 0.22, footprint);
	float micro_vis = 1.0 - smoothstep(0.018, 0.095, footprint);

	float macro = fbm3(wp * 0.10);
	float mid = fbm3(wp * 0.52);
	float fine = mix(0.5, vnoise(wp * 3.8), fine_vis);
	float micro = mix(0.5, vnoise(wp * 11.5), micro_vis);

	vec3 col = v_vcol;
	float rough = 0.88;
	float spec = 0.26;
	vec3 emis = vec3(0.0);
	float bump_h = mid * 0.5 + fine * 0.35 + micro * 0.15;

	if (theme_mode == 2) {
		float aggregate = (micro - 0.5) * micro_vis;
		float damp = smoothstep(0.54, 0.80, mid * 0.7 + macro * 0.3);
		float paved = max(lot_mask(wp, tesco_main_lot), lot_mask(wp, tesco_overflow_lot));
		paved = max(paved, lot_mask(wp, tesco_delivery_yard));
		col = mix(col, srgb_to_linear(vec3(0.30, 0.315, 0.335)), paved);
		col *= 0.83 + macro * 0.20 + aggregate * 0.24 + (fine - 0.5) * 0.09 - damp * 0.18;
		rough = mix(0.88, 0.42, damp);
		spec = mix(0.28, 0.58, damp);
		bump_h = aggregate * 0.22 + fine * 0.14;
	} else if (theme_mode == 3) {
		// VOLCANO: fractured dark obsidian crust with pulsing white-hot molten magma fissures
		float cracks = abs(fbm3(wp * 0.23 + vec2(TIME * 0.012, -TIME * 0.008)) - 0.5);
		float lava = smoothstep(0.052, 0.008, cracks);
		float hot_core = smoothstep(0.022, 0.0, cracks);
		col *= (0.72 + mid * 0.36 + (micro - 0.5) * 0.14);
		float pulse = 0.84 + 0.16 * sin(TIME * 2.4 + macro * 9.0);
		vec3 magma = mix(vec3(1.0, 0.22, 0.02), vec3(1.0, 0.86, 0.24), hot_core);
		col = mix(col, magma, lava);
		emis = magma * lava * (1.85 + hot_core * 1.15) * pulse;
		rough = mix(0.90, 0.22, lava);
		bump_h = (1.0 - lava) * (mid * 0.95 + fine * 0.42);
	} else if (theme_mode == 4) {
		// NEON TOKYO: rain-slick midnight concrete plazas with reflective puddles & glowing city grid
		vec2 tile = abs(fract(wp * 0.25) - 0.5);
		float seam = smoothstep(0.47, 0.496, max(tile.x, tile.y)) * fine_vis;
		float wet = smoothstep(0.38, 0.72, mid * 0.65 + macro * 0.35);
		col *= (0.84 + macro * 0.20 - seam * 0.24);
		col *= mix(1.0, 0.78, wet);
		rough = mix(0.52, 0.11, wet);
		spec = mix(0.35, 0.82, wet);
		float pulse = 0.75 + 0.25 * sin(TIME * 1.6 + wp.x * 0.15 + wp.y * 0.15);
		emis = accent_color * seam * (0.35 + 0.45 * wet) * pulse;
		bump_h = (1.0 - seam) * (1.0 - wet * 0.7) * fine * 0.36;
	} else if (theme_mode == 5) {
		// EGYPT: sweeping Saharan wind-rippled sand dunes with sunlit quartz sparkle
		float ripple = sin(wp.x * 1.35 + wp.y * 0.95 + macro * 7.5) * 0.5 + 0.5;
		float sparkle = pow(max(micro, 0.0), 7.0) * micro_vis;
		col *= (0.87 + ripple * 0.18 + (fine - 0.5) * 0.08);
		col += vec3(0.28, 0.24, 0.15) * sparkle;
		bump_h = ripple * 1.15 + fine * 0.22;
		rough = 0.88 - sparkle * 0.5;
	} else if (theme_mode == 6) {
		// CANDY: swirled pastel frosting meadow & colorful glossy sprinkles
		float swirl = sin(wp.x * 0.22 + macro * 6.0) * cos(wp.y * 0.22 - mid * 5.0);
		col *= (0.92 + swirl * 0.10);
		float sp_seed = hash21(floor(wp * 2.2));
		float sp_dot = step(0.92, sp_seed) * smoothstep(0.32, 0.16, length(fract(wp * 2.2) - 0.5)) * fine_vis;
		vec3 sp_col = mix(vec3(1.0, 0.34, 0.66), vec3(0.22, 0.88, 1.0), fract(sp_seed * 17.3));
		col = mix(col, sp_col, sp_dot * 0.88);
		rough = 0.44;
		spec = 0.45;
		bump_h = swirl * 0.35 + sp_dot * 0.55;
	} else if (theme_mode == 7) {
		// GLACIER: sculpted alpine snowdrifts with cool glacial shadow tint & diamond glints
		float drift = sin(wp.x * 0.45 - wp.y * 0.30 + macro * 6.0) * 0.5 + 0.5;
		float glint = pow(vnoise(wp * 16.0), 8.0) * micro_vis;
		col = mix(col * vec3(0.84, 0.91, 1.0), col * 1.04, drift);
		col += vec3(0.38, 0.46, 0.58) * glint;
		rough = mix(0.58, 0.16, drift * 0.45 + glint);
		spec = 0.48;
		bump_h = drift * 0.78 + fine * 0.22;
	} else if (theme_mode == 8) {
		// JUNGLE: lush mossy earth, sunlit rainforest canopy dappling & wet leaf sheen
		float canopy = smoothstep(0.34, 0.74, macro);
		float moss = fbm3(wp * 1.25);
		float damp = smoothstep(0.62, 0.84, mid);
		col *= (0.74 + canopy * 0.34) * (0.90 + moss * 0.22);
		bump_h = moss * 0.88 + fine * 0.42;
		rough = mix(0.86, 0.32, damp);
		spec = mix(0.26, 0.54, damp);
	} else if (theme_mode == 9) {
		// F1 GRAND PRIX: manicured circuit lawn with stadium cross-mowed turf bands
		float mow_a = smoothstep(-0.18, 0.18, sin((wp.x + wp.y * 0.35) * 0.42));
		float mow_b = smoothstep(-0.18, 0.18, sin((wp.x * 0.35 - wp.y) * 0.42));
		float mow = mow_a * 0.72 + mow_b * 0.28;
		float tuft = mix(0.5, vnoise(wp * 6.0), fine_vis) * 0.6 + micro * 0.4;
		col *= (0.85 + mow * 0.14 + (macro - 0.5) * 0.12 + (tuft - 0.5) * 0.10);
		bump_h = mid * 0.34 + tuft * 0.58;
		rough = 0.86;
	} else {
		// CLASSIC / WILDLANDS / TIMBERLINE / CUSTOM / GAUNTLET: textured grass, clover & rich terrain grain
		float tuft = mix(0.5, vnoise(wp * 4.8), fine_vis) * 0.6 + micro * 0.4;
		col *= (0.84 + macro * 0.22 + (tuft - 0.5) * 0.16);
		bump_h = mid * 0.5 + tuft * 0.65;
		rough = 0.88;
	}

	float b_str = (theme_mode == 2 ? 0.08 : 0.36) * (0.35 + 0.65 * fine_vis);
	vec3 surf_grad = perturb_world_normal(v_world_pos, v_world_norm, bump_h, b_str);
	NORMAL = normalize((VIEW_MATRIX * vec4(surf_grad, 0.0)).xyz);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(rough, 0.10, 1.0);
	SPECULAR = spec;
	EMISSION = emis;
}
"""
	_terrain_shader = s
	return s

static func _get_structure_shader() -> Shader:
	if _structure_shader != null:
		return _structure_shader
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform int theme_mode = 0;
uniform int surface_finish = 0;
uniform vec3 accent_color : source_color = vec3(1.0, 0.78, 0.15);
uniform bool occlusion_enabled = false;
uniform vec3 cam_pos = vec3(0.0);
uniform vec3 car_pos = vec3(0.0);

varying vec3 v_world_pos;
varying vec3 v_world_norm;
varying vec3 v_vcol;
""" + _COMMON_GLSL + """

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_vcol = srgb_to_linear(COLOR.rgb);
}

void fragment() {
	if (should_occlude_discard(v_world_pos, FRAGCOORD.xy, occlusion_enabled, cam_pos, car_pos, 4.4, 0.55)) {
		discard;
	}

	vec3 an = abs(v_world_norm);
	vec2 tuv = (an.y > an.x && an.y > an.z) ? v_world_pos.xz
		: ((an.x > an.z) ? v_world_pos.zy : v_world_pos.xy);
	bool is_wall = an.y < 0.55;
	float up_face = smoothstep(0.55, 0.92, v_world_norm.y);

	float detail = 1.0 - smoothstep(0.028, 0.18, length(fwidth(tuv)));
	float macro = fbm3(tuv * 0.35);
	float fine = mix(0.5, vnoise(tuv * 4.2), detail);
	float micro = mix(0.5, vnoise(tuv * 12.0), detail);

	vec3 col = v_vcol;
	float rough = 0.76;
	float metal = 0.05;
	float coat = 0.0;
	vec3 emis = vec3(0.0);
	float bump_h = fine * 0.4 + micro * 0.25;

	if (theme_mode == 1) {
		// SPACE: brushed titanium riveted station plating
		vec2 p = abs(fract(tuv * 0.45) - 0.5);
		float seam = smoothstep(0.46, 0.495, max(p.x, p.y)) * detail;
		col *= (0.90 + macro * 0.15 - seam * 0.26);
		metal = 0.44;
		rough = 0.32 + fine * 0.14;
		bump_h = (1.0 - seam) * 0.52 + fine * 0.22;
	} else if (theme_mode == 2) {
		if (surface_finish == 1) {
			vec2 panel = (is_wall ? tuv / vec2(3.2, 0.76) : tuv / vec2(1.1, 5.0));
			vec2 antialias = max(fwidth(panel), vec2(0.001));
			vec2 edge = abs(fract(panel + 0.5) - 0.5);
			vec2 seams = 1.0 - smoothstep(vec2(0.005), vec2(0.017) + antialias, edge);
			float joint = max(seams.x, seams.y) * detail;
			col *= 0.94 + macro * 0.13 - joint * 0.23;
			bump_h = fine * 0.08 - joint * 0.15;
			rough = 0.56;
			metal = 0.14;
		} else if (surface_finish == 2) {
			vec3 eye = normalize(CAMERA_POSITION_WORLD - v_world_pos);
			float sky = smoothstep(-0.65, 0.65, reflect(-eye, v_world_norm).y);
			float reflection = pow(1.0 - max(dot(eye, v_world_norm), 0.0), 3.0);
			vec3 tint = mix(vec3(0.03, 0.055, 0.085), vec3(0.28, 0.40, 0.52), sky);
			col = mix(col, tint, 0.42 + reflection * 0.36);
			emis = tint * (0.14 + sky * 0.16);
			bump_h = 0.0;
			rough = 0.14;
			metal = 0.20;
			coat = 0.90;
		} else if (surface_finish == 3 && !is_wall) {
			vec2 slab = tuv / vec2(0.62, 0.92);
			slab.x += mod(floor(slab.y), 2.0) * 0.5;
			vec2 edge = abs(fract(slab + 0.5) - 0.5);
			float joint = (1.0 - smoothstep(0.012, 0.042 + length(fwidth(slab)), min(edge.x, edge.y))) * detail;
			col *= 0.92 + hash21(floor(slab)) * 0.13 - joint * 0.27;
			bump_h = fine * 0.12 - joint * 0.14;
			rough = 0.84;
		} else {
			col *= 0.94 + macro * 0.11 + (fine - 0.5) * 0.10;
			bump_h = fine * 0.10;
		}
	} else if (theme_mode == 3) {
		// VOLCANO: craggy striated obsidian rock with subtle heat rim near base
		float strata = fbm3(vec2(tuv.x * 0.3, tuv.y * 1.3));
		col *= (0.80 + strata * 0.32 + (micro - 0.5) * 0.12);
		float ember_base = (1.0 - smoothstep(0.0, 1.3, v_world_pos.y)) * smoothstep(0.55, 0.82, strata);
		emis += vec3(1.0, 0.28, 0.04) * ember_base * 0.45;
		bump_h = strata * 0.92 + fine * 0.35;
		rough = 0.86;
	} else if (theme_mode == 4) {
		// NEON TOKYO: sleek metallic towers + vibrant HDR illuminated skyscraper window grid
		vec2 p = abs(fract(tuv * 0.5) - 0.5);
		float seam = smoothstep(0.46, 0.495, max(p.x, p.y)) * detail;
		col *= (0.88 + macro * 0.16 - seam * 0.18);
		metal = 0.30;
		rough = 0.36;
		float dark_wall = step(v_vcol.r + v_vcol.g + v_vcol.b, 0.38);
		if (is_wall && dark_wall > 0.5 && v_world_pos.y > 2.0) {
			vec2 wcell = floor(tuv * vec2(0.55, 0.42));
			vec2 wf = fract(tuv * vec2(0.55, 0.42));
			float win_box = step(0.16, wf.x) * step(wf.x, 0.84) * step(0.22, wf.y) * step(wf.y, 0.80);
			float lit = step(0.42, hash21(wcell + vec2(3.1, 7.7)));
			float pick = hash21(wcell + vec2(9.2, 1.4));
			vec3 wcol = pick < 0.55 ? vec3(1.0, 0.88, 0.58)
				: (pick < 0.80 ? accent_color : vec3(0.20, 0.92, 1.0));
			emis += wcol * win_box * lit * 1.35;
		}
	} else if (theme_mode == 5) {
		// EGYPT: carved sandstone masonry blocks with warm wind-blown sand dusting on ledges
		float row_id = floor(tuv.y * 0.85);
		vec2 b_uv = vec2(tuv.x * 0.42 + mod(row_id, 2.0) * 0.5, tuv.y * 0.85);
		vec2 bf = abs(fract(b_uv) - 0.5);
		float mortar = smoothstep(0.44, 0.49, max(bf.x, bf.y)) * detail;
		float block_tint = (hash21(floor(b_uv)) - 0.5) * 0.14;
		col *= (0.94 + block_tint + (fine - 0.5) * 0.08 - mortar * 0.24);
		col = mix(col, srgb_to_linear(vec3(0.95, 0.83, 0.60)), up_face * 0.18);
		bump_h = (1.0 - mortar) * 0.68 + fine * 0.35;
		rough = 0.86;
	} else if (theme_mode == 6) {
		// CANDY: glossy sugar glaze & clearcoat shine
		float gloss_pat = sin((tuv.x + tuv.y) * 2.5) * 0.5 + 0.5;
		col *= (0.94 + gloss_pat * 0.09);
		rough = 0.28;
		coat = 0.65;
		bump_h = gloss_pat * 0.35;
	} else if (theme_mode == 7) {
		// GLACIER: alpine timber planks, frosted stone & subtle snow dusting on tops
		float plank = smoothstep(0.45, 0.495, abs(fract(tuv.y * 2.2) - 0.5)) * detail;
		float grain = mix(0.5, vnoise(vec2(tuv.x * 1.4, tuv.y * 8.5)), detail);
		col *= (0.90 + grain * 0.14 - plank * 0.18);
		col = mix(col, vec3(0.92, 0.96, 1.0), up_face * 0.28 * smoothstep(0.3, 0.8, macro));
		bump_h = (1.0 - plank) * 0.48 + grain * 0.35;
		rough = 0.64;
	} else if (theme_mode == 8) {
		// JUNGLE: mossy weathered Mayan carved stones with lush moss on upper faces
		float row_id = floor(tuv.y * 0.9);
		vec2 b_uv = vec2(tuv.x * 0.48 + mod(row_id, 2.0) * 0.5, tuv.y * 0.9);
		vec2 bf = abs(fract(b_uv) - 0.5);
		float mortar = smoothstep(0.43, 0.49, max(bf.x, bf.y)) * detail;
		float moss = smoothstep(0.48, 0.80, macro + up_face * 0.32);
		col *= (0.88 + (fine - 0.5) * 0.14 - mortar * 0.26);
		col = mix(col, vec3(0.11, 0.32, 0.11), moss * 0.32 * (1.0 - step(0.45, v_vcol.g)));
		bump_h = (1.0 - mortar) * 0.78 + fine * 0.42;
		rough = 0.86;
	} else if (theme_mode == 9) {
		// F1 GRAND PRIX: crisp motorsport concrete, glossy Tecpro barriers & paddock steel
		vec2 panel = abs(fract(tuv * 0.42) - 0.5);
		float seam = smoothstep(0.47, 0.495, max(panel.x, panel.y)) * detail;
		col *= (0.94 + (macro - 0.5) * 0.10 + (fine - 0.5) * 0.08 - seam * 0.15);
		bump_h = (1.0 - seam) * 0.36 + micro * 0.20;
		rough = 0.56;
		metal = 0.12;
	} else {
		// Classic / Wildlands / Timberline / Custom / Gauntlet
		float grain = mix(0.5, vnoise(vec2(tuv.x * 1.8, tuv.y * 5.2)), detail);
		col *= (0.88 + macro * 0.14 + (grain - 0.5) * 0.12);
		bump_h = grain * 0.52 + fine * 0.35;
		rough = 0.78;
	}

	// Ground contact ambient occlusion gradient + subtle beveled edge catchlight
	float ao = smoothstep(-0.25, 1.65, v_world_pos.y);
	col *= mix(0.76, 1.0, ao);
	float edge_curv = clamp(length(fwidth(v_world_norm)) * 1.8, 0.0, 1.0) * detail;
	col += col * edge_curv * 0.18 + vec3(0.025) * edge_curv * up_face;

	float spec_aa = clamp(sqrt(length(fwidth(tuv))) * 0.30, 0.0, 0.24);
	float b_str = (theme_mode == 2 ? 0.06 : 0.34) * (0.35 + 0.65 * detail);
	vec3 surf_grad = perturb_world_normal(v_world_pos, v_world_norm, bump_h, b_str);
	NORMAL = normalize((VIEW_MATRIX * vec4(surf_grad, 0.0)).xyz);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(max(rough - edge_curv * 0.10, spec_aa), 0.10, 1.0);
	METALLIC = metal;
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = 0.08;
	EMISSION = emis;
}
"""
	_structure_shader = s
	return s

static func _get_glow_shader() -> Shader:
	if _glow_shader != null:
		return _glow_shader
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode unshaded;

uniform float glow_intensity = 1.85;
uniform bool occlusion_enabled = false;
uniform vec3 cam_pos = vec3(0.0);
uniform vec3 car_pos = vec3(0.0);

varying vec3 v_world_pos;
varying vec3 v_vcol;
""" + _COMMON_GLSL + """

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_vcol = srgb_to_linear(COLOR.rgb);
}

void fragment() {
	if (should_occlude_discard(v_world_pos, FRAGCOORD.xy, occlusion_enabled, cam_pos, car_pos, 4.4, -0.5)) {
		discard;
	}
	float shimmer = 0.94 + 0.06 * sin(TIME * 3.5 + v_world_pos.x * 0.3 + v_world_pos.z * 0.3);
	ALBEDO = v_vcol * glow_intensity * shimmer;
}
"""
	_glow_shader = s
	return s

static func _get_pad_shader() -> Shader:
	if _pad_shader != null:
		return _pad_shader
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode unshaded;

uniform sampler2D pad_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec2 uv_offset = vec2(0.0);
uniform bool occlusion_enabled = false;
uniform vec3 cam_pos = vec3(0.0);
uniform vec3 car_pos = vec3(0.0);

varying vec3 v_world_pos;
""" + _COMMON_GLSL + """

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (should_occlude_discard(v_world_pos, FRAGCOORD.xy, occlusion_enabled, cam_pos, car_pos, 4.6, 1.25)) {
		discard;
	}
	vec4 texel = texture(pad_tex, UV + uv_offset);
	if (texel.a < 0.08) discard;
	float pulse = 1.35 + 0.35 * sin(TIME * 7.5 - UV.y * 8.0);
	ALBEDO = texel.rgb * pulse;
}
"""
	_pad_shader = s
	return s

static func _get_water_shader() -> Shader:
	if _water_shader != null:
		return _water_shader
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode blend_mix, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform vec4 water_color : source_color = vec4(0.18, 0.54, 0.80, 0.78);
uniform bool occlusion_enabled = false;
uniform vec3 cam_pos = vec3(0.0);
uniform vec3 car_pos = vec3(0.0);

varying vec3 v_world_pos;
varying vec3 v_world_norm;
""" + _COMMON_GLSL + """

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (should_occlude_discard(v_world_pos, FRAGCOORD.xy, occlusion_enabled, cam_pos, car_pos, 4.6, 1.25)) {
		discard;
	}

	vec2 wp = v_world_pos.xz;
	// Dual counter-scrolling ripple layers for natural water motion
	float w1 = fbm3(wp * 0.95 + vec2(TIME * 0.45, TIME * 0.28));
	float w2 = fbm3(wp * 1.65 + vec2(-TIME * 0.36, TIME * 0.52));
	float wave = w1 * 0.58 + w2 * 0.42;

	vec3 surf_grad = perturb_world_normal(v_world_pos, v_world_norm, wave, 0.55);
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float fresnel = pow(1.0 - max(dot(view_dir, surf_grad), 0.0), 3.2);

	// Subtle sunlit foam streaks on ripple crests + shimmering water depth tint
	float crest = smoothstep(0.64, 0.84, wave);
	vec3 deep = water_color.rgb * 0.65;
	vec3 shallow = water_color.rgb * 1.18 + vec3(0.04, 0.09, 0.12);
	vec3 col = mix(deep, shallow, wave * 0.75 + fresnel * 0.45);
	col = mix(col, vec3(0.92, 0.97, 1.0), crest * 0.42);

	NORMAL = normalize((VIEW_MATRIX * vec4(surf_grad, 0.0)).xyz);
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = mix(0.06, 0.20, crest);
	SPECULAR = 0.85;
	METALLIC = 0.08;
	CLEARCOAT = 0.75;
	CLEARCOAT_ROUGHNESS = 0.05;
	ALPHA = clamp(water_color.a + fresnel * 0.20 + crest * 0.12, 0.55, 0.96);
}
"""
	_water_shader = s
	return s

static func road_material(theme_id: String = "", accent: Color = Color(1.0, 0.78, 0.15)) -> ShaderMaterial:
	var key := "road|" + theme_id + "|" + _color_key(accent)
	var cached := _get_cached(key)
	if cached != null:
		return cached
	var mat := ShaderMaterial.new()
	mat.shader = _get_road_shader()
	mat.set_shader_parameter("theme_mode", theme_mode_for(theme_id))
	var line_col := Color(0.95, 0.96, 0.98)
	if theme_id == "space":
		line_col = Color(0.32, 0.92, 1.0)
	elif theme_id == "tesco":
		line_col = Color(0.96, 0.97, 0.99)
	elif theme_id == "volcano":
		line_col = Color(1.0, 0.56, 0.20)
	elif theme_id == "neon_tokyo":
		line_col = Color(0.94, 0.96, 1.0)
	elif theme_id == "candy":
		line_col = Color(1.0, 0.97, 0.98)
	mat.set_shader_parameter("line_color", line_col)
	mat.set_shader_parameter("accent_color", accent)
	return _put_cached(key, _register(mat))

static func terrain_material(theme_id: String = "", accent: Color = Color(1.0, 0.78, 0.15)) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _get_terrain_shader()
	mat.set_shader_parameter("theme_mode", theme_mode_for(theme_id))
	mat.set_shader_parameter("accent_color", accent)
	return mat

static func structure_material(theme_id: String = "", accent: Color = Color(1.0, 0.78, 0.15),
		finish: Finish = Finish.DEFAULT) -> ShaderMaterial:
	var key := "struct|" + theme_id + "|" + _color_key(accent) + "|" + str(int(finish))
	var cached := _get_cached(key)
	if cached != null:
		return cached
	var mat := ShaderMaterial.new()
	mat.shader = _get_structure_shader()
	mat.set_shader_parameter("theme_mode", theme_mode_for(theme_id))
	mat.set_shader_parameter("surface_finish", finish)
	mat.set_shader_parameter("accent_color", accent)
	return _put_cached(key, _register(mat))

static func glow_material(intensity: float = 1.85) -> ShaderMaterial:
	var key := "glow|%.2f" % intensity
	var cached := _get_cached(key)
	if cached != null:
		return cached
	var mat := ShaderMaterial.new()
	mat.shader = _get_glow_shader()
	mat.set_shader_parameter("glow_intensity", intensity)
	return _put_cached(key, _register(mat))

static func pad_material(tex: Texture2D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _get_pad_shader()
	mat.set_shader_parameter("pad_tex", tex)
	return _register(mat)

static func water_material(color: Color = Color(0.24, 0.56, 0.82, 0.78)) -> ShaderMaterial:
	var key := "water|" + _color_key(color)
	var cached := _get_cached(key)
	if cached != null:
		return cached
	var mat := ShaderMaterial.new()
	mat.shader = _get_water_shader()
	mat.set_shader_parameter("water_color", color)
	return _put_cached(key, _register(mat))

static func _get_lava_shader() -> Shader:
	if _lava_shader != null:
		return _lava_shader
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform bool occlusion_enabled = false;
uniform vec3 cam_pos = vec3(0.0);
uniform vec3 car_pos = vec3(0.0);

varying vec3 v_world_pos;
varying vec3 v_world_norm;
""" + _COMMON_GLSL + """

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (should_occlude_discard(v_world_pos, FRAGCOORD.xy, occlusion_enabled, cam_pos, car_pos, 4.4, -0.5)) {
		discard;
	}
	vec2 wp = v_world_pos.xz;
	vec2 flow = vec2(TIME * 0.14, -TIME * 0.09);
	float n1 = fbm3(wp * 0.24 + flow);
	float n2 = fbm3(wp * 0.52 - flow * 1.3 + vec2(n1 * 2.2));
	float heat = smoothstep(0.30, 0.78, n2);
	float core = smoothstep(0.62, 0.90, n2);
	float pulse = 0.88 + 0.12 * sin(TIME * 2.8 + n1 * 8.0);

	vec3 crust = vec3(0.09, 0.05, 0.05);
	vec3 molten = mix(vec3(0.95, 0.18, 0.02), vec3(1.0, 0.62, 0.08), heat);
	vec3 white_hot = vec3(1.0, 0.96, 0.62);
	vec3 col = mix(crust, molten, heat);
	col = mix(col, white_hot, core * 0.75);

	vec3 surf_grad = perturb_world_normal(v_world_pos, v_world_norm, (1.0 - heat) * 0.9 + n1 * 0.3, 0.45);
	NORMAL = normalize((VIEW_MATRIX * vec4(surf_grad, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = mix(0.88, 0.20, heat);
	EMISSION = (molten * heat * 2.1 + white_hot * core * 2.6) * pulse;
}
"""
	_lava_shader = s
	return s

static func lava_material() -> ShaderMaterial:
	var key := "lava|default"
	var cached := _get_cached(key)
	if cached != null:
		return cached
	var mat := ShaderMaterial.new()
	mat.shader = _get_lava_shader()
	return _put_cached(key, _register(mat))

static func planet_material() -> ShaderMaterial:
	var key := "space|planet"
	var cached := _get_cached(key)
	if cached != null:
		return cached
	if _planet_shader == null:
		var s := Shader.new()
		s.code = """shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 v_local_pos;
varying vec3 v_world_norm;
varying vec3 v_world_pos;
""" + _COMMON_GLSL + """

void vertex() {
	v_local_pos = normalize(VERTEX);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 p = normalize(v_local_pos);
	float lat = p.y * 6.5 + fbm3(vec2(atan(p.z, p.x) * 1.4 + TIME * 0.015, p.y * 3.8)) * 1.65;
	float bands = sin(lat * 3.2) * 0.5 + 0.5;
	float storm = smoothstep(0.62, 0.85, fbm3(vec2(atan(p.z, p.x) * 2.4, p.y * 5.2)));
	vec3 col = mix(vec3(0.26, 0.16, 0.58), vec3(0.62, 0.36, 0.88), bands);
	col = mix(col, vec3(0.24, 0.82, 0.98), storm * 0.55);

	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float rim = pow(1.0 - max(dot(view_dir, v_world_norm), 0.0), 2.8);
	ALBEDO = col;
	ROUGHNESS = 0.72;
	EMISSION = col * 0.42 + vec3(0.25, 0.88, 1.0) * rim * 1.45;
}
"""
		_planet_shader = s
	var mat := ShaderMaterial.new()
	mat.shader = _planet_shader
	return _put_cached(key, mat)

static func planet_ring_material() -> ShaderMaterial:
	var key := "space|planet_ring"
	var cached := _get_cached(key)
	if cached != null:
		return cached
	if _planet_ring_shader == null:
		var s := Shader.new()
		s.code = """shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded;

varying float v_rad;

void vertex() {
	v_rad = length(VERTEX.xz);
}

void fragment() {
	float t = clamp((v_rad - 29.0) / 11.0, 0.0, 1.0);
	float bands = 0.55 + 0.45 * sin(t * 42.0) * cos(t * 17.0);
	float gap = smoothstep(0.04, 0.09, abs(t - 0.56));
	vec3 col = mix(vec3(0.18, 0.88, 1.0), vec3(0.84, 0.46, 1.0), t);
	float edge_fade = smoothstep(0.0, 0.14, t) * smoothstep(1.0, 0.86, t);
	ALBEDO = col * (1.15 + bands * 0.55);
	ALPHA = clamp(bands * gap * edge_fade * 0.78, 0.0, 0.85);
}
"""
		_planet_ring_shader = s
	var mat := ShaderMaterial.new()
	mat.shader = _planet_ring_shader
	return _put_cached(key, mat)
