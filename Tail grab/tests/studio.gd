extends RefCounted
## A small off-screen photo studio for the tests: put things in it, take pictures from any side.

var tree: SceneTree
var view: SubViewport
var camera: Camera3D


func _init(scene_tree: SceneTree, size := Vector2i(700, 700)) -> void:
	tree = scene_tree
	view = SubViewport.new()
	view.size = size
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	view.own_world_3d = true
	tree.root.add_child(view)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.616, 0.69, 0.741)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.82, 0.9, 1)
	env.ambient_light_energy = 0.55
	var world := WorldEnvironment.new()
	world.environment = env
	view.add_child(world)
	for lamp: Array in [[Vector3(-0.8, -0.6, 0), 0.8], [Vector3(-0.4, 2.2, 0), 0.35]]:
		var sun := DirectionalLight3D.new()
		sun.rotation = lamp[0]
		sun.light_energy = lamp[1]
		view.add_child(sun)
	camera = Camera3D.new()
	camera.fov = 30
	view.add_child(camera)
	camera.current = true


func shoot(from: Vector3, at: Vector3) -> Image:
	camera.look_at_from_position(from, at)
	for i in 2:
		await tree.process_frame
	await RenderingServer.frame_post_draw
	var picture := view.get_texture().get_image()
	picture.convert(Image.FORMAT_RGB8)
	return picture


static func sheet(pictures: Array, columns: int) -> Image:
	var size: Vector2i = pictures[0].get_size()
	var rows := ceili(pictures.size() / float(columns))
	var all := Image.create(size.x * columns, size.y * rows, false, Image.FORMAT_RGB8)
	for i in pictures.size():
		all.blit_rect(pictures[i], Rect2i(Vector2i.ZERO, size), Vector2i((i % columns) * size.x, (i / columns) * size.y))
	return all


static func bar(radius: float, length: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.add_to_group("tail_grabbable")
	var shape := CollisionShape3D.new()
	var tube := CylinderShape3D.new()
	tube.radius = radius
	tube.height = length
	shape.shape = tube
	body.add_child(shape)
	var look := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 32
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.62, 0.42, 0.24)
	paint.roughness = 0.8
	mesh.material = paint
	look.mesh = mesh
	body.add_child(look)
	return body
