extends CircuitBuilder

# The CUSTOM track: a circuit laid out in the TRACK BUILDER. Before building, it takes its layout from
# the chosen design (RaceSettings.custom_design(), turned into exports by TrackDesign.to_layout()), and
# once built it lays a floor under the whole map, sized to fit.

const FLOOR_MARGIN: float = 80.0

func _enter_tree() -> void:
	var layout: Dictionary = TrackDesign.to_layout(RaceSettings.custom_design())
	for key in layout:
		set(key, layout[key])
	super()

func _ready() -> void:
	super()
	var area: Rect2 = bounds.grow(FLOOR_MARGIN)
	var shape := BoxShape3D.new()
	shape.size = Vector3(area.size.x, 2.0, area.size.y)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	floor_body.position = Vector3(area.get_center().x, -1.0, area.get_center().y)
	floor_body.add_child(collider)
	add_child(floor_body)
