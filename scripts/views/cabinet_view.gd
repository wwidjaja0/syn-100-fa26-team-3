extends "res://scripts/views/close_view.gd"
## The supply cabinet close-up. Clicking the cabinet swings its doors open (room/cabinet.gd) as the
## camera moves in front of it; leaving shuts them again. Its shelves hold the supplies
## (room/supplies.gd, drawn by overlay.gd).
##
## The view frames the cabinet from its object group's bounds, so it follows the cabinet if the
## room is rebuilt with it somewhere else.

const WIDTH := 2.3                      # m across the screen: the cabinet and its open doors
const TILT := deg_to_rad(4.0)
const DIST := 2.0                       # m in front of the cabinet (only matters for clipping)
const LIFT := Vector3(0, 0.12, 0)       # the shelves sit above the inventory bar

var camera: Camera3D
var bounds := AABB()                    # the cabinet's, in world space

var _main: Node


func setup(main: Node, cam: Camera3D) -> void:
	_main = main
	camera = cam
	var group: Node3D = main.picker.groups.get("cabinet")
	var first := true
	if group:
		for mi: MeshInstance3D in group.find_children("*", "MeshInstance3D", true, false):
			var b := mi.global_transform * mi.get_aabb()
			bounds = b if first else bounds.merge(b)
			first = false
	_focus = Vector3(bounds.get_center().x, bounds.get_center().y, bounds.end.z) + LIFT
	var basis := Basis.from_euler(Vector3(-TILT, 0, 0))
	_pose = Transform3D(basis, _focus + basis.z * DIST)
	_size = WIDTH


func enter(now: float) -> void:
	super.enter(now)
	if not _main.cabinet.is_open:
		_main.cabinet.toggle()


func exit(now: float) -> void:
	super.exit(now)
	if _main.cabinet.is_open:
		_main.cabinet.toggle()


func click(cursor: Vector2, held: ItemData) -> void:
	if settled():
		_main.supplies.click(cursor, held)


## where a world point is on screen in this view (valid once settled)
func screen_point(world: Vector3) -> Vector2:
	return camera.unproject_position(world)
