class_name Vehicle extends Node3D

# Nodes

@onready var sphere: RigidBody3D = $Sphere
@onready var raycast: RayCast3D = $Ground

# Vehicle elements

@onready var vehicle_model = $Container
@onready var vehicle_body = get_node_or_null("Container/Model/body")

# (Optional) wheels

@onready var wheel_fl = get_node_or_null("Container/Model/wheel-front-left")
@onready var wheel_fr = get_node_or_null("Container/Model/wheel-front-right")
@onready var wheel_bl = get_node_or_null("Container/Model/wheel-back-left")
@onready var wheel_br = get_node_or_null("Container/Model/wheel-back-right")

# Effects

@onready var trail_left = get_node_or_null("Container/TrailLeft")
@onready var trail_right = get_node_or_null("Container/TrailRight")

# Sounds

@onready var screech_sound: AudioStreamPlayer3D = $Container/ScreechSound
@onready var engine_sound: AudioStreamPlayer3D = $Container/EngineSound
@onready var impact_sound: AudioStreamPlayer3D = $Container/ImpactSound

var input: Vector3
var normal: Vector3

var acceleration: float
var angular_speed: float
var linear_speed: float

var colliding: bool

var linear_velocity: Vector3
var prev_position: Vector3

var calculated_lean: float

# AI

@export_group("AI")
@export var ai_controlled: bool = false
@export_range(0.1, 1.0) var ai_max_throttle: float = 0.9
@export var ai_steer_gain: float = 2.0
@export_range(0.0, 1.0) var ai_corner_caution: float = 0.45
@export var ai_aim_error: float = 1.0
@export var waypoints: PackedVector3Array = PackedVector3Array()
var ai_waypoint: int = 0
var ai_lateral_offset: Vector3 = Vector3.ZERO
var ai_offset_ready: bool = false

# Livery

@export_group("Livery")
@export var paint_color: Color = Color(1.0, 0.45, 0.1, 1.0)
@export var car_number: String = "1"

# Spin-out state (radians per second, seconds left)

var spin_speed: float = 0.0
var spin_time: float = 0.0

# Grappling hook (player only): a claw flies out, grabs the car ahead and flings it backwards

const HOOK_RANGE: float = 30.0
const HOOK_COOLDOWN: float = 4.0
const HOOK_MISS_COOLDOWN: float = 1.5
const HOOK_MISS_RANGE: float = 14.0
const CLAW_SPEED: float = 55.0
const CLAW_RETURN_SPEED: float = 45.0
const CLAW_CLOSE_TIME: float = 0.12
const YANK_TIME: float = 0.35
const FLING_BACK: float = 9.0     # how fast the flung car ends up going backwards, relative to us
const FLING_SIDE: float = 3.5     # and out of our lane
const FLING_UP: float = 3.5       # a hop, so the fling reads on screen
const GHOST_TIME: float = 1.2     # the flung car passes through us for this long instead of colliding

enum Hook { IDLE, FLYING, CLOSING, YANKING, RETURNING }

var hook_state: Hook = Hook.IDLE
var hook_target: Vehicle = null
var hook_timer: float = 0.0
var hook_cooldown: float = 0.0
var hook_side: float = 1.0
var hook_miss_point: Vector3
var hook_was_pressed: bool = false
const HOOK_CHARGES: int = 3
var hook_charges: int = HOOK_CHARGES   # a grab uses one; a miss is free

# Held true by the race until the start lights go out
var controls_locked: bool = false
var claw_position: Vector3        # where the claw tips are
var claw_open: float = 1.0        # 1 = prongs spread, 0 = clamped shut
var claw: Node3D
var claw_hinges: Array[Node3D] = []
var rope_mesh: MeshInstance3D
var ghost_with: Vehicle = null
var ghost_time: float = 0.0

# Public Functions

func get_vehicle_position() -> Vector3: return vehicle_model.global_position

func _ready() -> void:
	add_to_group("vehicles")
	apply_livery()
	make_hook_visuals()

# Paint the body and set the race number on both doors

func apply_livery() -> void:
	if vehicle_body != null:
		var source := vehicle_body.get_active_material(0) as StandardMaterial3D
		if source != null:
			var paint_material := source.duplicate() as StandardMaterial3D
			paint_material.albedo_color = paint_color
			# Glossy lacquered paint
			paint_material.roughness = 0.3
			paint_material.metallic_specular = 0.6
			paint_material.clearcoat_enabled = true
			paint_material.clearcoat = 1.0
			paint_material.clearcoat_roughness = 0.08
			vehicle_body.set_surface_override_material(0, paint_material)
	for side in ["NumberLeft", "NumberRight"]:
		var label := get_node_or_null("Container/RallyKit/" + side) as Label3D
		if label != null:
			label.text = car_number

# Functions

func _physics_process(delta):

	check_car_contacts()

	handle_input(delta)

	update_hook(delta)

	# Spin-out: the nose is turned by the hit and the car gets no throttle until it settles
	if spin_time > 0.0:
		spin_time -= delta
		input.z = 0.0
		vehicle_model.rotate_y(spin_speed * delta)
		spin_speed = lerpf(spin_speed, 0.0, delta * 2.0)

	var direction = sign(linear_speed)
	if direction == 0: direction = sign(input.z) if abs(input.z) > 0.1 else 1

	var steering_grip = clamp(abs(linear_speed), 0.2, 1.0)

	var target_angular = -input.x * steering_grip * 4 * direction
	angular_speed = lerp(angular_speed, target_angular, delta * 4)

	vehicle_model.rotate_y(angular_speed * delta)

	# Ground alignment

	if raycast.is_colliding():
		if !colliding:
			if vehicle_body != null: vehicle_body.position = Vector3(0, 0.1, 0) # Bounce
			input.z = 0

		normal = raycast.get_collision_normal()

		# Orient model to colliding normal

		if normal.dot(vehicle_model.global_basis.y) > 0.5:
			var xform = align_with_y(vehicle_model.global_transform, normal)
			vehicle_model.global_transform = vehicle_model.global_transform.interpolate_with(xform, 0.2).orthonormalized()

	colliding = raycast.is_colliding()

	var target_speed = input.z

	if (target_speed < 0 and linear_speed > 0.01):
		linear_speed = lerp(linear_speed, 0.0, delta * 8)
	else:
		if (target_speed < 0):
			linear_speed = lerp(linear_speed, target_speed / 2, delta * 2)
		else:
			linear_speed = lerp(linear_speed, target_speed, delta * 6)

	acceleration = lerpf(acceleration, linear_speed + (abs(sphere.angular_velocity.length() * linear_speed) / 100), delta * 1)

	# Match vehicle model to physics sphere

	vehicle_model.position = sphere.position - Vector3(0, 0.65, 0)
	raycast.position = sphere.position

	# Calculate vehicle model linear velocity

	linear_velocity = (vehicle_model.position - prev_position) / delta
	prev_position = vehicle_model.position

	# Visual and audio effects

	effect_engine(delta)
	effect_body(delta)
	effect_wheels(delta)
	effect_trails()

# Handle input when vehicle is colliding with ground

func handle_input(delta):

	if controls_locked:
		input = Vector3.ZERO
	elif raycast.is_colliding():
		if ai_controlled:
			ai_steer()
		else:
			input.x = Input.get_axis("left", "right")
			input.z = Input.get_axis("back", "forward")

	sphere.angular_velocity += vehicle_model.get_global_transform().basis.x * (linear_speed * 100) * delta

# Steer towards the next waypoint (world positions, looped in order)

func ai_steer():
	if waypoints.is_empty():
		input.x = 0.0
		input.z = 0.0
		return

	if not ai_offset_ready:
		ai_pick_offset()

	var to_target: Vector3 = ai_target_point() - vehicle_model.global_position
	to_target.y = 0.0
	if to_target.length() < 5.0:
		ai_waypoint = (ai_waypoint + 1) % waypoints.size()
		ai_pick_offset()
		to_target = ai_target_point() - vehicle_model.global_position
		to_target.y = 0.0

	# Heading is basis.x crossed with up (the sphere rolls along it), right is forward crossed with up.
	# Positive input.x steers right, so a target on the right gives a positive error.
	var forward: Vector3 = vehicle_model.global_basis.x.cross(Vector3.UP).normalized()
	var right: Vector3 = forward.cross(Vector3.UP)
	var error := atan2(to_target.dot(right), to_target.dot(forward))

	input.x = clampf(error * ai_steer_gain, -1.0, 1.0)
	# Ease off the throttle when the turn is sharp
	input.z = ai_max_throttle * clampf(1.0 - absf(error) * ai_corner_caution, 0.35, 1.0)

# The AI aims a little to the side of the waypoint, chosen at random each time it reaches one

func ai_target_point() -> Vector3:
	return waypoints[ai_waypoint] + ai_lateral_offset

func ai_pick_offset() -> void:
	ai_offset_ready = true
	var next_waypoint := waypoints[(ai_waypoint + 1) % waypoints.size()]
	var segment := (next_waypoint - waypoints[ai_waypoint]).normalized()
	var lateral := segment.cross(Vector3.UP)
	ai_lateral_offset = lateral * randf_range(-ai_aim_error, ai_aim_error)

func effect_body(delta):

	calculated_lean = lerp_angle(calculated_lean, -input.x / 5 * linear_speed, delta * 5)

	# Slightly tilt (and move) body based on acceleration and steering

	if vehicle_body != null:

		vehicle_body.rotation.x = lerp_angle(vehicle_body.rotation.x, -(linear_speed - acceleration) / 6, delta * 10)
		vehicle_body.rotation.z = calculated_lean

		vehicle_body.position = vehicle_body.position.lerp(Vector3(0, 0.2, 0), delta * 5)

func effect_wheels(delta):

	# Rotate wheels based on acceleration

	for wheel in [wheel_fl, wheel_fr, wheel_bl, wheel_br]:
		if wheel != null:
			wheel.rotation.x += acceleration

	# Rotate front wheels based on steering direction

	if wheel_fl != null: wheel_fl.rotation.y = lerp_angle(wheel_fl.rotation.y, -input.x / 1.5, delta * 10)
	if wheel_fr != null: wheel_fr.rotation.y = lerp_angle(wheel_fr.rotation.y, -input.x / 1.5, delta * 10)

# Car-to-car contact
#
# The driving body is a sphere (so the car rolls on the road), but the sphere is much smaller than
# the car model. Cars therefore check each other's real footprint here, a rectangle the size of the
# model, so cars stop where their bodies meet. Each pair is handled once, by the car with the lower id.

# Half width and half length of the footprint, following the model's scale
func footprint_half_sizes() -> Vector2:
	var s: float = vehicle_model.get_node("Model").scale.x
	return Vector2(0.86 * s, 1.44 * s)

# Forward and right directions on the road
func car_axes() -> Array:
	var forward: Vector3 = vehicle_model.global_basis.x.cross(Vector3.UP)
	forward.y = 0.0
	forward = forward.normalized()
	var right: Vector3 = forward.cross(Vector3.UP).normalized()
	return [forward, right]

# Separating-axis test between two rectangles on the road.
# Returns {normal, depth} when they overlap, with normal pointing from this car to the other.
func footprint_overlap(other: Vehicle) -> Dictionary:
	var half: Vector2 = footprint_half_sizes()
	var a_axes: Array = car_axes()
	var b_axes: Array = other.car_axes()
	var a_centre: Vector3 = sphere.global_position
	var b_centre: Vector3 = other.sphere.global_position
	a_centre.y = 0.0
	b_centre.y = 0.0
	var offset: Vector3 = b_centre - a_centre

	var best_depth: float = INF
	var best_normal: Vector3 = Vector3.ZERO
	for axis in [a_axes[0], a_axes[1], b_axes[0], b_axes[1]]:
		var ra: float = half.y * absf(axis.dot(a_axes[0])) + half.x * absf(axis.dot(a_axes[1]))
		var rb: float = half.y * absf(axis.dot(b_axes[0])) + half.x * absf(axis.dot(b_axes[1]))
		var d: float = offset.dot(axis)
		var overlap: float = ra + rb - absf(d)
		if overlap <= 0.0:
			return {}
		if overlap < best_depth:
			best_depth = overlap
			best_normal = axis * (1.0 if d >= 0.0 else -1.0)
	return {"normal": best_normal, "depth": best_depth}

var touching: Dictionary = {}   # ids of the cars this car (as the lower id) was touching last frame

func check_car_contacts() -> void:
	var now: Dictionary = {}
	for node in get_tree().get_nodes_in_group("vehicles"):
		var other := node as Vehicle
		if other == null or other == self or other.get_instance_id() < get_instance_id():
			continue
		var hit: Dictionary = footprint_overlap(other)
		if hit.is_empty():
			continue
		var id: int = other.get_instance_id()
		now[id] = true
		# A car flung by the hook passes through the car that flung it
		if (ghost_time > 0.0 and ghost_with == other) or (other.ghost_time > 0.0 and other.ghost_with == self):
			continue
		# The push-apart runs every frame, but the impulse and spin only on the first frame of a contact
		resolve_car_contact(other, hit["normal"], hit["depth"], not touching.has(id))
	touching = now

func resolve_car_contact(other: Vehicle, n: Vector3, depth: float, first_frame: bool) -> void:
	# How hard each car is driving into the other
	var my_in: float = maxf(sphere.linear_velocity.dot(n), 0.0)
	var their_in: float = maxf(-other.sphere.linear_velocity.dot(n), 0.0)
	var total: float = my_in + their_in

	# The rammer is treated as much heavier: it keeps its line and most of its speed, and the car it
	# hits takes the impact. When neither is clearly the rammer, it is shared evenly.
	var my_share: float = 0.5   # share of the impact this car takes
	if my_in > their_in * 1.3 + 0.2:
		my_share = 0.15
	elif their_in > my_in * 1.3 + 0.2:
		my_share = 0.85

	# Separate the footprints, moving the car that was hit further
	sphere.global_position -= n * depth * my_share
	other.sphere.global_position += n * depth * (1.0 - my_share)

	# Cancel the closing speed every frame, so a car pushing into another shoves it along instead of
	# stopping dead. The first frame adds a little bounce.
	var closing: float = (sphere.linear_velocity - other.sphere.linear_velocity).dot(n)
	if closing > 0.0:
		var dv: float = closing * (1.25 if first_frame else 1.0)
		sphere.apply_central_impulse(-n * dv * my_share * sphere.mass)
		other.sphere.apply_central_impulse(n * dv * (1.0 - my_share) * other.sphere.mass)

	if not first_frame or total < 0.8:
		return

	# Only the car that was hit spins, and only from a real knock. The rammer never loses control.
	# An even head-on needs a big hit to spin both, and spins them less.
	var my_hit: float = total * my_share
	var their_hit: float = total * (1.0 - my_share)
	if my_share > 0.5 and my_hit > 1.0:
		spin_from_hit(self, other, my_hit)
	elif my_share < 0.5 and their_hit > 1.0:
		spin_from_hit(other, self, their_hit)
	elif my_share == 0.5 and total > 4.0:
		spin_from_hit(self, other, my_hit * 0.5)
		spin_from_hit(other, self, their_hit * 0.5)
	_play_impact(total)
	other._play_impact(total)

# The victim spins away from the side that was hit. A hit on the front or back barely twists it.
# Bigger hits spin it faster and keep it off the throttle longer.
func spin_from_hit(victim: Vehicle, attacker: Vehicle, received: float) -> void:
	var right: Vector3 = victim.car_axes()[1]
	var half: Vector2 = victim.footprint_half_sizes()
	var lateral: float = (attacker.sphere.global_position - victim.sphere.global_position).dot(right)
	var side: float = clampf(lateral / half.x, -1.0, 1.0)
	var direction: float = 1.0 if side >= 0.0 else -1.0
	var amount: float = clampf(received * 1.5, 0.0, 4.5)
	# Other car on our right pushes the nose left, which is positive yaw
	victim.spin_out(direction * (0.3 + absf(side)) * amount, clampf(0.3 + received * 0.15, 0.3, 1.0))

func spin_out(speed: float, duration: float) -> void:
	spin_speed = speed
	spin_time = duration

func _play_impact(strength: float) -> void:
	if impact_sound.playing:
		return
	impact_sound.volume_db = clampf(remap(strength, 0.0, 6.0, -20.0, 0.0), -20.0, 0.0)
	impact_sound.play()

# Grappling hook
#
# Press E on a straight with a car ahead of you in range. A claw flies out, clamps onto their rear
# wing and flings them backwards and out of your lane, spinning. Pressing E with no car in range
# fires the claw straight ahead and reels it back in (short cooldown).

func make_hook_visuals() -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.05
	cylinder.bottom_radius = 0.05
	cylinder.height = 1.0
	cylinder.radial_segments = 6
	var rope_material := StandardMaterial3D.new()
	rope_material.albedo_color = Color(0.15, 0.15, 0.16, 1.0)
	rope_material.roughness = 0.6
	cylinder.material = rope_material
	rope_mesh = MeshInstance3D.new()
	rope_mesh.mesh = cylinder
	rope_mesh.top_level = true
	rope_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rope_mesh.visible = false
	add_child(rope_mesh)

	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.22, 0.23, 0.25, 1.0)
	metal.metallic = 0.7
	metal.roughness = 0.35
	var accent := StandardMaterial3D.new()
	accent.albedo_color = Color(1.0, 0.75, 0.1, 1.0)
	accent.roughness = 0.4
	accent.emission_enabled = true
	accent.emission = Color(1.0, 0.6, 0.05, 1.0)
	accent.emission_energy_multiplier = 0.4

	# The claw points along its -Z: a hub, a yellow cap at the back, three hinged prongs in front
	claw = Node3D.new()
	claw.top_level = true
	claw.visible = false
	add_child(claw)
	var body := Node3D.new()
	body.scale = Vector3.ONE * 1.5
	claw.add_child(body)

	var hub_mesh := CylinderMesh.new()
	hub_mesh.top_radius = 0.08
	hub_mesh.bottom_radius = 0.1
	hub_mesh.height = 0.16
	hub_mesh.material = metal
	var hub := MeshInstance3D.new()
	hub.mesh = hub_mesh
	hub.rotation.x = PI / 2.0
	body.add_child(hub)

	var cap_mesh := SphereMesh.new()
	cap_mesh.radius = 0.075
	cap_mesh.height = 0.15
	cap_mesh.material = accent
	var cap := MeshInstance3D.new()
	cap.mesh = cap_mesh
	cap.position = Vector3(0, 0, 0.08)
	body.add_child(cap)

	var prong_mesh := BoxMesh.new()
	prong_mesh.size = Vector3(0.05, 0.045, 0.26)
	prong_mesh.material = accent
	var tip_mesh := BoxMesh.new()
	tip_mesh.size = Vector3(0.05, 0.11, 0.05)
	tip_mesh.material = metal
	for i in 3:
		var pivot := Node3D.new()
		pivot.rotation.z = TAU * i / 3.0
		body.add_child(pivot)
		var hinge := Node3D.new()
		hinge.position = Vector3(0, 0.07, -0.06)
		pivot.add_child(hinge)
		var prong := MeshInstance3D.new()
		prong.mesh = prong_mesh
		prong.position = Vector3(0, 0, -0.13)
		hinge.add_child(prong)
		var tip := MeshInstance3D.new()
		tip.mesh = tip_mesh
		tip.position = Vector3(0, -0.04, -0.255)   # hooks inward at the end of the prong
		hinge.add_child(tip)
		claw_hinges.append(hinge)

# Where the rope leaves our car (front of the bonnet) and where the claw grabs a car (its rear wing)
func hook_origin() -> Vector3:
	return vehicle_model.to_global(Vector3(0, 0.48, 0.95))

func hook_grab_point() -> Vector3:
	return hook_target.vehicle_model.to_global(Vector3(0, 0.8, -0.62))

func update_hook(delta: float) -> void:
	hook_cooldown = maxf(hook_cooldown - delta, 0.0)
	ghost_time = maxf(ghost_time - delta, 0.0)

	if not ai_controlled:
		var pressed: bool = Input.is_action_pressed("hook")
		if pressed and not hook_was_pressed and can_fire_hook():
			fire_hook(find_hook_target())
		hook_was_pressed = pressed

	if hook_state == Hook.IDLE:
		return
	if hook_target != null and not is_instance_valid(hook_target):
		hook_target = null
		hook_state = Hook.RETURNING

	match hook_state:
		Hook.FLYING:
			var dest: Vector3 = hook_grab_point() if hook_target != null else hook_miss_point
			claw_position = claw_position.move_toward(dest, CLAW_SPEED * delta)
			claw_open = move_toward(claw_open, 1.0, delta * 6.0)
			if claw_position.distance_to(dest) < 0.05:
				if hook_target != null:
					hook_state = Hook.CLOSING
					hook_timer = CLAW_CLOSE_TIME
				else:
					hook_state = Hook.RETURNING
			elif claw_position.distance_to(hook_origin()) > HOOK_RANGE * 1.5:
				hook_target = null
				hook_state = Hook.RETURNING
		Hook.CLOSING:
			claw_position = hook_grab_point()
			claw_open = move_toward(claw_open, 0.0, delta / CLAW_CLOSE_TIME)
			hook_timer -= delta
			if hook_timer <= 0.0:
				fling_target()
				hook_state = Hook.YANKING
				hook_timer = YANK_TIME
		Hook.YANKING:
			claw_position = hook_grab_point()
			hook_timer -= delta
			if hook_timer <= 0.0:
				hook_target = null
				hook_state = Hook.RETURNING
		Hook.RETURNING:
			claw_open = move_toward(claw_open, 0.4, delta * 4.0)
			claw_position = claw_position.move_toward(hook_origin(), CLAW_RETURN_SPEED * delta)
			if claw_position.distance_to(hook_origin()) < 0.1:
				hook_state = Hook.IDLE
				claw.visible = false
				rope_mesh.visible = false
				return

	draw_hook()

func can_fire_hook() -> bool:
	return hook_state == Hook.IDLE and hook_cooldown <= 0.0 and spin_time <= 0.0 and hook_charges > 0 and not controls_locked

func fire_hook(target: Vehicle) -> void:
	hook_target = target
	claw_position = hook_origin()
	claw_open = 0.3
	claw.visible = true
	hook_state = Hook.FLYING
	if target != null:
		hook_cooldown = HOOK_COOLDOWN
		hook_charges -= 1
		var rel: Vector3 = target.sphere.global_position - sphere.global_position
		hook_side = 1.0 if car_axes()[1].dot(rel) >= 0.0 else -1.0
	else:
		hook_cooldown = HOOK_MISS_COOLDOWN
		hook_miss_point = hook_origin() + car_axes()[0] * HOOK_MISS_RANGE

# Throw the grabbed car backwards past us, out to the side it was on, with a hop and a spin
func fling_target() -> void:
	var forward: Vector3 = car_axes()[0]
	var right: Vector3 = car_axes()[1]
	var body: RigidBody3D = hook_target.sphere
	var wanted: Vector3 = sphere.linear_velocity - forward * FLING_BACK + right * hook_side * FLING_SIDE
	wanted.y = FLING_UP
	body.apply_central_impulse((wanted - body.linear_velocity) * body.mass)
	hook_target.linear_speed = 0.0
	hook_target.spin_out(hook_side * 7.0, 0.9)
	hook_target._play_impact(5.0)
	ghost_with = hook_target
	ghost_time = GHOST_TIME

func draw_hook() -> void:
	var origin: Vector3 = hook_origin()
	var dir: Vector3 = claw_position - origin
	dir.y = 0.0
	if dir.length() < 0.05:
		dir = car_axes()[0]
	dir = dir.normalized()
	# claw_position is where the tips are; the claw body sits behind them
	claw.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), claw_position - dir * 0.45)
	for hinge in claw_hinges:
		hinge.rotation.x = lerpf(-0.3, 0.8, claw_open)
	draw_rope(origin, claw_position - dir * 0.55)

# The best car to grab: anywhere in a wide arc ahead of us and within range. The claw homes in on
# it, so no real aiming is needed. Closer and more central cars are preferred.
const HOOK_ARC_DEG: float = 50.0

func find_hook_target() -> Vehicle:
	var forward: Vector3 = car_axes()[0]
	var min_dot: float = cos(deg_to_rad(HOOK_ARC_DEG))
	var best: Vehicle = null
	var best_score: float = INF
	for node in get_tree().get_nodes_in_group("vehicles"):
		var other := node as Vehicle
		if other == null or other == self:
			continue
		var rel: Vector3 = other.sphere.global_position - sphere.global_position
		rel.y = 0.0
		var dist: float = rel.length()
		if dist < 1.0 or dist > HOOK_RANGE:
			continue
		var facing: float = rel.normalized().dot(forward)
		if facing < min_dot:
			continue
		var score: float = dist * (2.0 - facing)
		if score < best_score:
			best = other
			best_score = score
	return best

# Stretch the rope mesh between two world points
func draw_rope(start_point: Vector3, end_point: Vector3) -> void:
	var span: Vector3 = end_point - start_point
	var span_length: float = span.length()
	if span_length < 0.01:
		rope_mesh.visible = false
		return
	var dir: Vector3 = span / span_length
	var helper: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.FORWARD
	var x_axis: Vector3 = helper.cross(dir).normalized()
	var z_axis: Vector3 = x_axis.cross(dir).normalized()
	rope_mesh.global_transform = Transform3D(Basis(x_axis, dir * span_length, z_axis), (start_point + end_point) * 0.5)
	rope_mesh.visible = true

# Engine sounds

func effect_engine(delta):

	var speed_factor = clamp(abs(linear_speed), 0.0, 1.0)
	var throttle_factor = clamp(abs(input.z), 0.0, 1.0)

	var target_volume = remap(speed_factor + (throttle_factor * 0.5), 0.0, 1.5, -15.0, -5.0)
	engine_sound.volume_db = lerp(engine_sound.volume_db, target_volume, delta * 5.0)

	var target_pitch = remap(speed_factor, 0.0, 1.0, 0.5, 3)
	if throttle_factor > 0.1: target_pitch += 0.2

	engine_sound.pitch_scale = lerp(engine_sound.pitch_scale, target_pitch, delta * 2.0)

# Show trails (and play skid sound)

func effect_trails():

	var drift_intensity = abs(linear_speed - acceleration) + (abs(calculated_lean) * 2.0)
	var should_emit = drift_intensity > 0.25

	if trail_left != null: trail_left.emitting = should_emit
	if trail_right != null: trail_right.emitting = should_emit

	var target_volume = -80.0
	if should_emit: target_volume = remap(clamp(drift_intensity, 0.25, 2.0), 0.25, 2.0, -10.0, 0.0)

	screech_sound.pitch_scale = lerp(screech_sound.pitch_scale, clamp(abs(linear_speed), 1.0, 3.0), 0.1)
	screech_sound.volume_db = lerp(screech_sound.volume_db, target_volume, 10.0 * get_physics_process_delta_time())

# Align vehicle with normal

func align_with_y(xform, new_y):

	xform.basis.y = new_y
	xform.basis.x = -xform.basis.z.cross(new_y)
	xform.basis = xform.basis.orthonormalized()
	return xform

# Play the impact sound when the car hits the track edge or barrier

func _on_sphere_body_entered(_body: Node) -> void:

	if vehicle_body == null: return

	if not impact_sound.playing:
		var impact_velocity := absf(linear_velocity.dot(vehicle_body.global_basis.z))
		impact_sound.volume_db = clampf(remap(impact_velocity, 0.0, 6.0, -20.0, 0.0), -20.0, 0.0)
		impact_sound.play()
