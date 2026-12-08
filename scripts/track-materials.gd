class_name TrackMaterials
extends RefCounted

# Procedural PBR material library + world-space camera occlusion see-through system.
# Every road, terrain, bridge, building, barrier and glowing trim material shares a
# lightweight uniform update from View so anything blocking the camera's sightline to
# the player's car smoothly goes see-through (ordered 4x4 Bayer dither fade).

static var _road_shader: Shader
static var _terrain_shader: Shader
static var _structure_shader: Shader
static var _glow_shader: Shader
static var _pad_shader: Shader

# Active ShaderMaterials in the current scene (stored as WeakRefs to avoid leaks)
static var _active_materials: Array[WeakRef] = []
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

static func _register(mat: ShaderMaterial) -> ShaderMaterial:
	mat.set_shader_parameter("occlusion_enabled", _occ_enabled)
	mat.set_shader_parameter("cam_pos", _occ_cam)
	mat.set_shader_parameter("car_pos", _occ_car)
	_active_materials.append(weakref(mat))
	# Periodically prune freed materials
	if _active_materials.size() > 48:
		var kept: Array[WeakRef] = []
		for wr in _active_materials:
			if wr.get_ref() != null:
				kept.append(wr)
		_active_materials = kept
	return mat

static func update_occlusion(cam_pos: Vector3, car_pos: Vector3, enabled: bool = true) -> void:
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
	_occ_enabled = enabled
	var write_idx: int = 0
	for i in _active_materials.size():
		var ref = _active_materials[i].get_ref()
		if ref is ShaderMaterial:
			(ref as ShaderMaterial).set_shader_parameter("occlusion_enabled", enabled)
			_active_materials[write_idx] = _active_materials[i]
			write_idx += 1
	_active_materials.resize(write_idx)

# Shared GLSL helper snippet: sRGB->linear, crisp value noise/FBM, and 4x4 Bayer occlusion dither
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
	// Bridge decks above the player car smoothly fade see-through when driving underneath
	if (should_occlude_discard(v_world_pos, FRAGCOORD.xy, occlusion_enabled, cam_pos, car_pos, 4.6, 1.35)) {
		discard;
	}

	vec2 wp = v_world_pos.xz;
	float u_lat = abs(v_road_uv.x);   // 0 = lane centre, 1 = road edge, >1 = verge
	float v_along = v_road_uv.y;      // metres along circuit
	float surf = v_meta.x;            // 0 tarmac, 0.25 gravel, 0.5 sand, 0.75 snow, 1.0 mud
	float is_bridge = v_meta.y;       // 1.0 on elevated bridge deck

	float micro = vnoise(wp * 5.2);
	float grit = vnoise(wp * 13.5);
	float macro = fbm3(wp * 0.28);
	if (theme_mode == 2) {
		float footprint = length(fwidth(wp));
		micro = mix(micro, 0.5, smoothstep(0.03, 0.16, footprint));
		grit = mix(grit, 0.5, smoothstep(0.014, 0.065, footprint));
	}

	vec3 col = v_vcol;
	float rough = 0.86;
	float metal = 0.0;
	vec3 emis = vec3(0.0);
	float bump_h = 0.0;

	bool in_road = u_lat < 1.02;

	if (surf < 0.14) {
		// TARMAC / ASPHALT / SPACE DECK / EXPRESSWAY
		// Subtle lift on very dark asphalt so aggregate grain & tire wear always read crisply
		col = max(col, vec3(0.032)) + vec3(0.016);
		float aggregate = (grit - 0.5) * 0.22 + (micro - 0.5) * 0.12 + (macro - 0.5) * 0.14;
		col *= (1.0 + aggregate);
		bump_h = grit * 0.65 + micro * 0.45;
		rough = 0.84 - macro * 0.12;

		// Subtle darkened rubber tire wear tracks along the racing lanes
		if (in_road) {
			float rut = exp(-pow((u_lat - 0.42) / 0.14, 2.0));
			col *= (1.0 - rut * 0.13);
			rough = mix(rough, 0.56, rut * 0.55);
		}

		// Bridge deck expansion joints every 6 metres
		if (is_bridge > 0.5 && in_road) {
			float seam = smoothstep(0.07, 0.0, abs(fract(v_along / 6.0) - 0.5) * 6.0);
			col *= (1.0 - seam * 0.26);
			bump_h -= seam * 0.7;
		}

		// Crisp outer edge line + dashed center lane line
		if (in_road) {
			float edge_line = smoothstep(0.032, 0.012, abs(u_lat - 0.88));
			float dash_pat = step(0.46, fract(v_along / 8.0));
			float center_dash = smoothstep(0.036, 0.016, u_lat) * dash_pat;
			float line_wear = 0.78 + 0.22 * micro;

			if (theme_mode == 1) {
				// SPACE: metallic hull deck with glowing cyan/gold guide rails
				float panel = smoothstep(0.05, 0.0, abs(fract(v_along / 4.5) - 0.5) * 4.5)
					+ smoothstep(0.04, 0.0, abs(fract(u_lat * 3.0) - 0.5));
				col *= (1.0 - clamp(panel, 0.0, 1.0) * 0.22);
				metal = 0.28;
				rough = 0.40 + grit * 0.15;
				col = mix(col, line_color, edge_line * 0.9);
				col = mix(col, accent_color, center_dash * 0.85);
				emis += line_color * edge_line * 0.45 + accent_color * center_dash * 0.35;
			} else if (theme_mode == 4) {
				// NEON TOKYO: rain-slick midnight expressway with glowing lane markers
				float wet = smoothstep(0.35, 0.72, macro);
				rough = mix(0.48, 0.20, wet);
				col = mix(col, line_color, edge_line * 0.85 * line_wear);
				col = mix(col, accent_color, center_dash * 0.90 * line_wear);
				emis += accent_color * center_dash * 0.22 + line_color * edge_line * 0.12;
			} else if (theme_mode == 2) {
				// TESCO CAR PARK: crisp UK tarmac with painted lines & subtle damp patches
				float damp = smoothstep(0.55, 0.85, macro);
				rough = mix(0.90, 0.58, damp);
				col = mix(col, line_color, edge_line * 0.88 * line_wear);
				col = mix(col, accent_color, center_dash * 0.78 * line_wear);
			} else if (theme_mode == 6) {
				// CANDY: wafer ridges & colorful sprinkles
				float wafer = abs(sin((v_along + u_lat * 4.0) * 2.2)) * abs(sin((v_along - u_lat * 4.0) * 2.2));
				col *= (0.92 + wafer * 0.14);
				bump_h = wafer * 0.7;
				rough = 0.46;
				col = mix(col, line_color, edge_line * 0.75);
				col = mix(col, accent_color, center_dash * 0.65);
			} else if (theme_mode == 9) {
				// F1 GRAND PRIX: smooth FIA Grade 1 racing asphalt, rubbered groove & crisp solid white track limits
				float race_groove = exp(-pow((u_lat - 0.34) / 0.22, 2.0));
				col *= (1.0 - race_groove * 0.14);
				rough = mix(0.76, 0.44, race_groove * 0.65);
				float gp_edge = smoothstep(0.038, 0.012, abs(u_lat - 0.90));
				col = mix(col, vec3(0.95, 0.96, 0.98), gp_edge * 0.95 * line_wear);
			} else {
				// Classic / Volcano / Glacier / Egypt / Jungle tarmac
				col = mix(col, line_color, edge_line * 0.72 * line_wear);
				col = mix(col, line_color, center_dash * 0.55 * line_wear);
			}
		}
	} else if (surf < 0.38) {
		// GRAVEL: coarse stones, ruts, dusty matte finish
		float stones = vnoise(wp * 9.5) * 0.6 + grit * 0.4;
		float rut = exp(-pow((u_lat - 0.42) / 0.18, 2.0));
		col *= (0.86 + stones * 0.28) * (1.0 - rut * 0.12);
		bump_h = stones * 1.1;
		rough = 0.94;
	} else if (surf < 0.62) {
		// SAND: wind-blown ripples & warm grain sparkle
		float ripple = sin(wp.x * 1.8 + wp.y * 1.2 + macro * 5.0) * 0.5 + 0.5;
		col *= (0.90 + ripple * 0.14 + (grit - 0.5) * 0.08);
		bump_h = ripple * 0.85 + grit * 0.25;
		rough = 0.88 - pow(grit, 6.0) * 0.45;
	} else if (surf < 0.87) {
		// SNOW & ICE: crystalline glaze, packed tracks & sparkling glints
		float sparkle = pow(vnoise(wp * 18.0), 7.0);
		float glaze = smoothstep(0.32, 0.72, macro);
		float rut = exp(-pow((u_lat - 0.40) / 0.18, 2.0));
		col *= (0.93 + micro * 0.11);
		col += vec3(0.28, 0.34, 0.42) * sparkle;
		bump_h = micro * 0.45;
		rough = mix(0.54, 0.18, clamp(glaze * 0.7 + rut * 0.4, 0.0, 1.0));
	} else {
		// MUD: wet glossy ruts & squelchy texture
		float squelch = fbm3(wp * 1.6);
		float puddle = smoothstep(0.48, 0.72, squelch);
		col *= (0.82 + squelch * 0.28);
		col = mix(col, col * 0.68, puddle);
		bump_h = (1.0 - puddle) * (micro * 0.7 + grit * 0.3);
		rough = mix(0.84, 0.18, puddle);
	}

	float bump_strength = theme_mode == 2 ? mix(0.17, 0.06, smoothstep(0.96, 1.15, u_lat)) : 0.36;
	vec3 surf_grad = perturb_world_normal(v_world_pos, v_world_norm, bump_h, bump_strength);
	NORMAL = normalize((VIEW_MATRIX * vec4(surf_grad, 0.0)).xyz);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(rough, 0.24, 1.0);
	SPECULAR = 0.26;
	METALLIC = metal;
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
	float macro = fbm3(wp * 0.11);
	float mid = fbm3(wp * 0.55);
	float fine = vnoise(wp * 3.8);
	float micro = vnoise(wp * 11.0);

	vec3 col = v_vcol;
	float rough = 0.90;
	vec3 emis = vec3(0.0);
	float bump_h = mid * 0.5 + fine * 0.35 + micro * 0.15;

	if (theme_mode == 2) {
		float grain_visibility = 1.0 - smoothstep(0.018, 0.085, length(fwidth(wp)));
		float aggregate = (micro - 0.5) * grain_visibility;
		float damp = smoothstep(0.55, 0.81, mid * 0.7 + macro * 0.3);
		float paved = max(lot_mask(wp, tesco_main_lot), lot_mask(wp, tesco_overflow_lot));
		paved = max(paved, lot_mask(wp, tesco_delivery_yard));
		col = mix(col, srgb_to_linear(vec3(0.31, 0.325, 0.34)), paved);
		col *= 0.82 + macro * 0.21 + aggregate * 0.24 + (fine - 0.5) * 0.09 - damp * 0.19;
		rough = mix(0.91, 0.66, damp);
		bump_h = aggregate * 0.22 + fine * 0.13;
	} else if (theme_mode == 3) {
		// VOLCANO: fractured dark basalt crust with glowing molten lava cracks
		float cracks = abs(fbm3(wp * 0.24) - 0.5);
		float lava = smoothstep(0.048, 0.008, cracks);
		col *= (0.76 + mid * 0.34 + (micro - 0.5) * 0.12);
		float pulse = 0.82 + 0.18 * sin(TIME * 2.2 + macro * 8.0);
		vec3 magma = mix(vec3(1.0, 0.24, 0.03), vec3(1.0, 0.78, 0.16), smoothstep(0.025, 0.0, cracks));
		col = mix(col, magma, lava);
		emis = magma * lava * 1.45 * pulse;
		rough = mix(0.92, 0.25, lava);
		bump_h = (1.0 - lava) * (mid * 0.9 + fine * 0.4);
	} else if (theme_mode == 4) {
		// NEON TOKYO: rain-slick midnight concrete plazas & glowing subtle city grid
		vec2 tile = abs(fract(wp * 0.25) - 0.5);
		float seam = smoothstep(0.47, 0.495, max(tile.x, tile.y));
		col *= (0.85 + macro * 0.22 - seam * 0.22);
		float wet = smoothstep(0.32, 0.68, mid);
		rough = mix(0.55, 0.18, wet);
		emis = accent_color * seam * 0.08 * (0.5 + 0.5 * wet);
		bump_h = (1.0 - seam) * fine * 0.35;
	} else if (theme_mode == 5) {
		// EGYPT: sweeping Saharan wind-rippled sand dunes
		float ripple = sin(wp.x * 1.35 + wp.y * 0.95 + macro * 7.5) * 0.5 + 0.5;
		col *= (0.88 + ripple * 0.17 + (fine - 0.5) * 0.08);
		bump_h = ripple * 1.15 + fine * 0.2;
		rough = 0.90 - pow(micro, 6.0) * 0.4;
	} else if (theme_mode == 6) {
		// CANDY: swirled pastel frosting meadow & colorful sugar sprinkles
		float swirl = sin(wp.x * 0.22 + macro * 6.0) * cos(wp.y * 0.22 - mid * 5.0);
		col *= (0.92 + swirl * 0.10);
		float sp_seed = hash21(floor(wp * 2.2));
		float sp_dot = step(0.92, sp_seed) * smoothstep(0.32, 0.18, length(fract(wp * 2.2) - 0.5));
		vec3 sp_col = mix(vec3(1.0, 0.35, 0.65), vec3(0.25, 0.88, 1.0), fract(sp_seed * 17.3));
		col = mix(col, sp_col, sp_dot * 0.85);
		rough = 0.52;
		bump_h = swirl * 0.35 + sp_dot * 0.5;
	} else if (theme_mode == 7) {
		// GLACIER: wind-sculpted alpine snowdrifts & glittering snow crystals
		float drift = sin(wp.x * 0.45 - wp.y * 0.30 + macro * 6.0) * 0.5 + 0.5;
		float glint = pow(vnoise(wp * 16.0), 8.0);
		col *= (0.91 + drift * 0.12);
		col += vec3(0.32, 0.40, 0.52) * glint;
		rough = mix(0.62, 0.22, drift * 0.5 + glint);
		bump_h = drift * 0.75 + fine * 0.2;
	} else if (theme_mode == 8) {
		// JUNGLE: lush mossy earth, dappled rainforest canopy & leaf litter
		float canopy = smoothstep(0.35, 0.72, macro);
		float moss = fbm3(wp * 1.2);
		col *= (0.76 + canopy * 0.32) * (0.90 + moss * 0.22);
		bump_h = moss * 0.85 + fine * 0.4;
		rough = 0.88 - smoothstep(0.65, 0.85, mid) * 0.35;
	} else if (theme_mode == 9) {
		// F1 GRAND PRIX: manicured circuit lawn with subtle mowed turf bands
		float mow = smoothstep(-0.15, 0.15, sin((wp.x + wp.y * 0.35) * 0.45));
		float tuft = vnoise(wp * 6.0) * 0.6 + micro * 0.4;
		col *= (0.86 + mow * 0.11 + (macro - 0.5) * 0.12 + (tuft - 0.5) * 0.10);
		bump_h = mid * 0.35 + tuft * 0.55;
		rough = 0.88;
	} else {
		// CLASSIC / WILDLANDS / TIMBERLINE / CUSTOM / GAUNTLET: textured grass, clover & terrain grain
		float tuft = vnoise(wp * 4.8) * 0.6 + micro * 0.4;
		col *= (0.84 + macro * 0.22 + (tuft - 0.5) * 0.16);
		bump_h = mid * 0.5 + tuft * 0.65;
		rough = 0.90;
	}

	vec3 surf_grad = perturb_world_normal(v_world_pos, v_world_norm, bump_h, theme_mode == 2 ? 0.07 : 0.34);
	NORMAL = normalize((VIEW_MATRIX * vec4(surf_grad, 0.0)).xyz);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(rough, 0.26, 1.0);
	SPECULAR = 0.24;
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
	// Any bridge girder/parapet/pier, Tesco store, skyscraper, temple, gantry, tree or arch
	// sitting between camera and car smoothly goes see-through
	if (should_occlude_discard(v_world_pos, FRAGCOORD.xy, occlusion_enabled, cam_pos, car_pos, 4.4, 0.55)) {
		discard;
	}

	vec3 an = abs(v_world_norm);
	// Triplanar-style UV pick based on dominant face normal
	vec2 tuv = (an.y > an.x && an.y > an.z) ? v_world_pos.xz
		: ((an.x > an.z) ? v_world_pos.zy : v_world_pos.xy);
	bool is_wall = an.y < 0.55;

	float macro = fbm3(tuv * 0.35);
	float fine = vnoise(tuv * 4.2);
	float micro = vnoise(tuv * 12.0);

	vec3 col = v_vcol;
	float rough = 0.78;
	float metal = 0.04;
	vec3 emis = vec3(0.0);
	float bump_h = fine * 0.4 + micro * 0.25;

	if (theme_mode == 1) {
		// SPACE: riveted metallic station plating
		vec2 p = abs(fract(tuv * 0.45) - 0.5);
		float seam = smoothstep(0.46, 0.495, max(p.x, p.y));
		col *= (0.90 + macro * 0.14 - seam * 0.24);
		metal = 0.34;
		rough = 0.38 + fine * 0.14;
		bump_h = (1.0 - seam) * 0.5 + fine * 0.2;
	} else if (theme_mode == 2) {
		float detail = 1.0 - smoothstep(0.025, 0.15, length(fwidth(tuv)));
		if (surface_finish == 1) {
			// Standing seams on the roof and horizontal joints on the facade.
			vec2 panel = (is_wall ? tuv / vec2(3.2, 0.76) : tuv / vec2(1.1, 5.0));
			vec2 antialias = max(fwidth(panel), vec2(0.001));
			vec2 edge = abs(fract(panel + 0.5) - 0.5);
			vec2 seams = 1.0 - smoothstep(vec2(0.005), vec2(0.017) + antialias, edge);
			float joint = max(seams.x, seams.y) * detail;
			col *= 0.94 + macro * 0.13 - joint * 0.23;
			bump_h = fine * 0.08 - joint * 0.15;
			rough = 0.60;
			metal = 0.10;
		} else if (surface_finish == 2) {
			vec3 eye = normalize(CAMERA_POSITION_WORLD - v_world_pos);
			float sky = smoothstep(-0.65, 0.65, reflect(-eye, v_world_norm).y);
			float reflection = pow(1.0 - max(dot(eye, v_world_norm), 0.0), 3.0);
			vec3 tint = mix(vec3(0.033, 0.055, 0.078), vec3(0.24, 0.34, 0.44), sky);
			col = mix(col, tint, 0.38 + reflection * 0.32);
			emis = tint * (0.15 + sky * 0.14);
			bump_h = 0.0;
			rough = 0.21;
			metal = 0.12;
		} else if (surface_finish == 3 && !is_wall) {
			vec2 slab = tuv / vec2(0.62, 0.92);
			slab.x += mod(floor(slab.y), 2.0) * 0.5;
			vec2 edge = abs(fract(slab + 0.5) - 0.5);
			float joint = (1.0 - smoothstep(0.012, 0.042 + length(fwidth(slab)), min(edge.x, edge.y))) * detail;
			col *= 0.92 + hash21(floor(slab)) * 0.13 - joint * 0.27;
			bump_h = fine * 0.12 - joint * 0.14;
			rough = 0.86;
		} else {
			col *= 0.94 + macro * 0.11 + (fine - 0.5) * 0.10;
			bump_h = fine * 0.10;
		}
	} else if (theme_mode == 3) {
		// VOLCANO: craggy striated obsidian rock
		float strata = fbm3(vec2(tuv.x * 0.3, tuv.y * 1.3));
		col *= (0.82 + strata * 0.30 + (micro - 0.5) * 0.12);
		bump_h = strata * 0.9 + fine * 0.35;
		rough = 0.88;
	} else if (theme_mode == 4) {
		// NEON TOKYO: sleek steel + illuminated skyscraper window grid on tall dark facades
		vec2 p = abs(fract(tuv * 0.5) - 0.5);
		float seam = smoothstep(0.46, 0.495, max(p.x, p.y));
		col *= (0.88 + macro * 0.16 - seam * 0.18);
		metal = 0.24;
		rough = 0.42;
		float dark_wall = step(v_vcol.r + v_vcol.g + v_vcol.b, 0.36);
		if (is_wall && dark_wall > 0.5 && v_world_pos.y > 2.2) {
			vec2 wcell = floor(tuv * vec2(0.55, 0.42));
			vec2 wf = fract(tuv * vec2(0.55, 0.42));
			float win_box = step(0.18, wf.x) * step(wf.x, 0.82) * step(0.24, wf.y) * step(wf.y, 0.78);
			float lit = step(0.44, hash21(wcell + vec2(3.1, 7.7)));
			vec3 wcol = mix(vec3(1.0, 0.88, 0.58), accent_color, step(0.75, hash21(wcell + vec2(9.2, 1.4))));
			emis += wcol * win_box * lit * 0.78;
		}
	} else if (theme_mode == 5) {
		// EGYPT: carved sandstone masonry blocks
		float row_id = floor(tuv.y * 0.85);
		vec2 b_uv = vec2(tuv.x * 0.42 + mod(row_id, 2.0) * 0.5, tuv.y * 0.85);
		vec2 bf = abs(fract(b_uv) - 0.5);
		float mortar = smoothstep(0.44, 0.49, max(bf.x, bf.y));
		float block_tint = (hash21(floor(b_uv)) - 0.5) * 0.12;
		col *= (0.94 + block_tint + (fine - 0.5) * 0.08 - mortar * 0.22);
		bump_h = (1.0 - mortar) * 0.65 + fine * 0.35;
		rough = 0.88;
	} else if (theme_mode == 6) {
		// CANDY: glossy sugar glaze & subtle wafer embossing
		float gloss_pat = sin((tuv.x + tuv.y) * 2.5) * 0.5 + 0.5;
		col *= (0.94 + gloss_pat * 0.09);
		rough = 0.34;
		bump_h = gloss_pat * 0.35;
	} else if (theme_mode == 7) {
		// GLACIER: alpine timber planks & frosted stonework
		float plank = smoothstep(0.45, 0.495, abs(fract(tuv.y * 2.2) - 0.5));
		float grain = vnoise(vec2(tuv.x * 1.4, tuv.y * 8.5));
		col *= (0.90 + grain * 0.14 - plank * 0.18);
		bump_h = (1.0 - plank) * 0.45 + grain * 0.35;
		rough = 0.68;
	} else if (theme_mode == 8) {
		// JUNGLE: mossy weathered Mayan carved stones
		float row_id = floor(tuv.y * 0.9);
		vec2 b_uv = vec2(tuv.x * 0.48 + mod(row_id, 2.0) * 0.5, tuv.y * 0.9);
		vec2 bf = abs(fract(b_uv) - 0.5);
		float mortar = smoothstep(0.43, 0.49, max(bf.x, bf.y));
		float moss = smoothstep(0.58, 0.82, macro);
		col *= (0.88 + (fine - 0.5) * 0.14 - mortar * 0.25);
		col = mix(col, vec3(0.14, 0.34, 0.14), moss * 0.25 * (1.0 - step(0.45, v_vcol.g)));
		bump_h = (1.0 - mortar) * 0.75 + fine * 0.4;
		rough = 0.88;
	} else if (theme_mode == 9) {
		// F1 GRAND PRIX: sleek motorsport concrete, painted Tecpro barriers & paddock glass/steel
		vec2 panel = abs(fract(tuv * 0.42) - 0.5);
		float seam = smoothstep(0.47, 0.495, max(panel.x, panel.y));
		col *= (0.93 + (macro - 0.5) * 0.10 + (fine - 0.5) * 0.08 - seam * 0.14);
		bump_h = (1.0 - seam) * 0.35 + micro * 0.2;
		rough = 0.64;
		metal = 0.08;
	} else {
		// Classic / Wildlands / Timberline / Custom / Gauntlet: architectural concrete/wood grain
		float grain = vnoise(vec2(tuv.x * 1.8, tuv.y * 5.2));
		col *= (0.88 + macro * 0.14 + (grain - 0.5) * 0.12);
		bump_h = grain * 0.5 + fine * 0.35;
		rough = 0.82;
	}

	// Soft vertical height ambient-occlusion hint near ground contact
	float ao = smoothstep(-0.3, 1.4, v_world_pos.y);
	col *= mix(0.84, 1.0, ao);

	vec3 surf_grad = perturb_world_normal(v_world_pos, v_world_norm, bump_h, theme_mode == 2 ? 0.05 : 0.30);
	NORMAL = normalize((VIEW_MATRIX * vec4(surf_grad, 0.0)).xyz);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(rough, 0.16, 1.0);
	METALLIC = metal;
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
	ALBEDO = v_vcol;
}
"""
	_glow_shader = s
	return s

static func road_material(theme_id: String = "", accent: Color = Color(1.0, 0.78, 0.15)) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _get_road_shader()
	var mode: int = theme_mode_for(theme_id)
	mat.set_shader_parameter("theme_mode", mode)
	var line_col := Color(0.95, 0.96, 0.98)
	if theme_id == "space":
		line_col = Color(0.32, 0.90, 1.0)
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
	return _register(mat)

static func terrain_material(theme_id: String = "", accent: Color = Color(1.0, 0.78, 0.15)) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _get_terrain_shader()
	mat.set_shader_parameter("theme_mode", theme_mode_for(theme_id))
	mat.set_shader_parameter("accent_color", accent)
	return mat

static func structure_material(theme_id: String = "", accent: Color = Color(1.0, 0.78, 0.15),
		finish: Finish = Finish.DEFAULT) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _get_structure_shader()
	mat.set_shader_parameter("theme_mode", theme_mode_for(theme_id))
	mat.set_shader_parameter("surface_finish", finish)
	mat.set_shader_parameter("accent_color", accent)
	return _register(mat)

static func glow_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _get_glow_shader()
	return _register(mat)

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
	ALBEDO = texel.rgb;
}
"""
	_pad_shader = s
	return s

static func pad_material(tex: Texture2D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _get_pad_shader()
	mat.set_shader_parameter("pad_tex", tex)
	return _register(mat)
