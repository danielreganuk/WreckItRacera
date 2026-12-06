class_name FuelCan
extends Node3D

# A red jerry can floating over the racing line, on tracks with fuel on but no pit lane. Drive through
# it to top the tank up by REFILL; it comes back RESPAWN_TIME later. The race spreads a few round the
# lap with scatter().

const REFILL: float = 0.3
const RADIUS: float = 2.2
const RESPAWN_TIME: float = 6.0
const PER_LAP: int = 3

signal collected(car: Vehicle)

var gone_for: float = 0.0
var spin: float = randf() * TAU
var model: Node3D
var sound: AudioStreamPlayer3D

# Cans spread evenly round the racing line, starting a third of the way round from the start
static func scatter(parent: Node3D, line: PackedVector3Array) -> Array[FuelCan]:
	var cans: Array[FuelCan] = []
	if line.size() < PER_LAP:
		return cans
	for k in PER_LAP:
		var i: int = (line.size() / (PER_LAP * 2) + k * line.size() / PER_LAP) % line.size()
		var can := FuelCan.new()
		parent.add_child(can)
		can.global_position = line[i] * Vector3(1, 0, 1)
		cans.append(can)
	return cans

func _ready() -> void:
	model = Node3D.new()
	add_child(model)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.85, 0.1, 0.08)
	red.roughness = 0.35
	red.metallic_specular = 0.7
	red.emission_enabled = true
	red.emission = Color(0.5, 0.04, 0.02)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.75, 0.76, 0.8)
	metal.metallic = 0.8
	metal.roughness = 0.3
	add_part(Vector3(0.7, 0.9, 0.32), Vector3(0, 0, 0), red)           # the can
	add_part(Vector3(0.5, 0.1, 0.12), Vector3(0.05, 0.52, 0), red)     # handle
	add_part(Vector3(0.12, 0.22, 0.12), Vector3(-0.27, 0.52, 0), metal) # spout
	add_part(Vector3(0.6, 0.06, 0.34), Vector3(0, 0.12, 0), metal)     # a band round it
	# A soft glow on the road under it
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.35, 0.2)
	glow.light_energy = 1.2
	glow.omni_range = 3.0
	glow.position = Vector3(0, 0.2, 0)
	model.add_child(glow)
	sound = AudioStreamPlayer3D.new()
	sound.stream = Synth.ding()
	sound.pitch_scale = 0.75
	sound.unit_size = 8.0
	add_child(sound)

func add_part(size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	model.add_child(part)

func _physics_process(delta: float) -> void:
	spin += delta * 2.0
	model.position = Vector3(0, 1.0 + sin(spin * 1.5) * 0.15, 0)
	model.rotation.y = spin
	if gone_for > 0.0:
		gone_for -= delta
		model.visible = gone_for <= 0.0
		if model.visible:
			model.scale = Vector3.ONE * 0.2
			create_tween().tween_property(model, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		return
	for node in get_tree().get_nodes_in_group("vehicles"):
		var car := node as Vehicle
		if car == null or not car.fuel_enabled or car.fuel >= 0.999:
			continue
		var offset: Vector3 = car.sphere.global_position - global_position
		if Vector2(offset.x, offset.z).length() < RADIUS and absf(offset.y) < 3.0:
			car.add_fuel(REFILL)
			gone_for = RESPAWN_TIME
			model.visible = false
			sound.play()
			collected.emit(car)
			return
