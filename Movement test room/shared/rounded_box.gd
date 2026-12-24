class_name RoundedBox
## Small rounded boxes made while the game runs, such as buttons. Same size, same mesh.

static var _made := {}


static func make(size: Vector3, radius: float) -> ArrayMesh:
	var key := Vector4(size.x, size.y, size.z, radius)
	if not _made.has(key):
		var shapes := SmoothShapes.new()
		shapes.solid = false
		shapes.box(Vector3.ZERO, size, radius)
		_made[key] = shapes.mesh(func(_title: StringName) -> Material: return null)
	return _made[key]
