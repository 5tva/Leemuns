extends Node3D
## A plain place to try the tail: a low bar, a row to swing along, a wider gap and a sloping branch.
## Everything is built here in code, so there is nothing to set up.

const WOOD := Color(0.60, 0.41, 0.25)
const POST := Color(0.36, 0.30, 0.27)

@onready var player: CharacterBody3D = $Player
@onready var tail: TailGrab = $Player/TailGrab
@onready var help: Label = $Help


func _ready() -> void:
	_floor()
	_bar(Vector3(0, 1.5, -2.5), 2.4)
	for i in 5:
		_bar(Vector3(0, 2.4, -6.0 - 2.2 * i), 2.4)
	_bar(Vector3(0, 2.4, -17.8), 2.4)
	_bar(Vector3(0, 2.4, -20.8), 2.4)
	_bar(Vector3(4.5, 2.1, -5.0), 3.4, 0.10, 25.0)
	_bar(Vector3(-4.5, 1.9, -5.0), 2.4, 0.04, 0.0, 90.0)
	_say()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo and event.physical_keycode == KEY_T:
		tail.enabled = not tail.enabled
		_say()


func _say() -> void:
	help.text = "W A S D run, Space jump, mouse look, V his own eyes, R start again\nHold E near a bar to hang. W and S build up the swing. Let go of E to fly.\nT turns the tail on or off. It is %s." % ("on" if tail.enabled else "off")


func _bar(at: Vector3, length: float, radius := 0.05, slope := 0.0, turned := 0.0) -> void:
	var bar := StaticBody3D.new()
	bar.add_to_group("tail_grabbable")
	var shape := CollisionShape3D.new()
	var tube := CylinderShape3D.new()
	tube.radius = radius
	tube.height = length
	shape.shape = tube
	bar.add_child(shape)
	bar.add_child(_rod(radius, length, WOOD))
	bar.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(turned)) * Basis(Vector3.BACK, PI / 2.0 + deg_to_rad(slope)), at)
	add_child(bar)
	for end: float in [-1.0, 1.0]:
		var top := bar.transform * Vector3(0.0, end * (length * 0.5 - 0.02), 0.0)
		var post := StaticBody3D.new()
		var solid := CollisionShape3D.new()
		var pole := CylinderShape3D.new()
		pole.radius = 0.06
		pole.height = top.y + 0.06
		solid.shape = pole
		post.add_child(solid)
		post.add_child(_rod(0.06, pole.height, POST))
		post.position = Vector3(top.x, pole.height * 0.5, top.z)
		add_child(post)


func _rod(radius: float, length: float, color: Color) -> MeshInstance3D:
	var look := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = length + radius * 0.6
	mesh.radial_segments = 28
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = 0.9
	mesh.material = paint
	look.mesh = mesh
	return look


func _floor() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(60, 1, 60)
	shape.shape = slab
	shape.position = Vector3(0, -0.5, -8)
	ground.add_child(shape)
	var look := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.42, 0.55, 0.45)
	paint.roughness = 1.0
	paint.uv1_scale = Vector3(30, 30, 30)
	paint.albedo_texture = _tiles()
	plane.material = paint
	look.mesh = plane
	look.position = Vector3(0, 0, -8)
	ground.add_child(look)
	add_child(ground)


func _tiles() -> ImageTexture:
	var picture := Image.create(64, 64, true, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			picture.set_pixel(x, y, Color.WHITE if (x < 32) == (y < 32) else Color(0.93, 0.93, 0.93))
	picture.generate_mipmaps()
	return ImageTexture.create_from_image(picture)
