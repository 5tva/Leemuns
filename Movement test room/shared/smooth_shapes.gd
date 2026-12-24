class_name SmoothShapes
extends RefCounted
## Builds smooth, rounded things: boxes, ramps, leaning walls, logs and rings, with the solid
## shapes that go with them. Set the paint, add shapes, then take the mesh.
##
## Strokes in the materials run along each shape's longest side unless told otherwise.

## How many metres one tile of brush strokes covers.
const TILE := 1.5

## One surface of the mesh being made.
class Layer:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var corners := PackedInt32Array()


## Material name to Layer.
var layers := {}
## The solid shapes, each as [Shape3D, Transform3D].
var solids: Array[Array] = []

## The paint for whatever is added next. `shading` may change it by place: (point, normal) -> Color.
var material := &"canvas"
var color := Color.WHITE
var strokes := 1.0
var shading := Callable()
## How much lighter rounded edges are, as if worn or caught by the light.
var worn := 0.10
## Turned off for things that are only there to be looked at.
var solid := true

var _seed := 0.0


# --- Boxes and everything with six sides ---------------------------------------------------

## A rounded box. `along` is the side the strokes follow: 0, 1 or 2 for x, y or z, -1 for the longest.
func box(middle: Vector3, size: Vector3, radius: float, turned := Basis.IDENTITY, along := -1) -> void:
	var at := PackedVector3Array()
	for i in 8:
		at.append(middle + turned * (size * Vector3((i & 1) - 0.5, (i >> 1 & 1) - 0.5, (i >> 2 & 1) - 0.5)))
	block(at, radius, along)


## Any block with six flat sides. Corner i is at the far side of x if i has bit 1, of y with
## bit 2 and of z with bit 4.
func block(at: PackedVector3Array, radius: float, along := -1) -> void:
	_seed += 0.37
	var steps := 2 if radius < 0.065 else 3
	var middle := Vector3.ZERO
	for corner in at:
		middle += corner / 8.0
	var sides: Array[Plane] = []
	var lengths := [0.0, 0.0, 0.0]
	for axis in 3:
		var u := 1 << (axis + 1) % 3
		var v := 1 << (axis + 2) % 3
		for side in 2:
			var a := at[side << axis]
			var b := at[side << axis | u]
			var c := at[side << axis | v]
			var d := at[side << axis | u | v]
			var out := (d - a).cross(c - b).normalized()
			var center := (a + b + c + d) / 4.0
			sides.append(Plane(out if out.dot(center - middle) > 0.0 else -out, center))
		for k in [0, u, v, u | v]:
			lengths[axis] = maxf(lengths[axis], at[k].distance_to(at[k | 1 << axis]))
	# Shrink the block by the radius, then every side, edge and corner is pushed back out.
	var core := PackedVector3Array()
	for i in 8:
		var planes: Array[Plane] = []
		for axis in 3:
			var plane := sides[axis * 2 + (i >> axis & 1)]
			planes.append(Plane(plane.normal, plane.d - radius))
		core.append(planes[0].intersect_3(planes[1], planes[2]))
	if along < 0:
		along = 0 if lengths[0] >= maxf(lengths[1], lengths[2]) else (1 if lengths[1] >= lengths[2] else 2)
	var grain := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	for axis in 3:
		grain[axis] = (core[1 << axis] - core[0]).normalized()

	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		var us := _spaced(lengths[u])
		var vs := _spaced(lengths[v])
		for side in 2:
			var first := side << axis
			var out := sides[axis * 2 + side].normal
			var flow: Vector3 = grain[along] if along != axis else grain[u]
			var grid := PackedVector3Array()
			for s in us:
				for t in vs:
					grid.append(core[first].lerp(core[first | 1 << u], s).lerp(core[first | 1 << v].lerp(core[first | 1 << u | 1 << v], s), t) + out * radius)
			var normals := PackedVector3Array()
			normals.resize(grid.size())
			normals.fill(out)
			_add_grid(grid, normals, vs.size(), out, flow, 0.0)
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		var ts := _spaced(lengths[axis])
		for k in 4:
			var nu := sides[u * 2 + (k & 1)].normal
			var nv := sides[v * 2 + (k >> 1)].normal
			var first := (k & 1) << u | (k >> 1) << v
			var grid := PackedVector3Array()
			var normals := PackedVector3Array()
			for t in ts:
				for j in steps + 1:
					var out := nu.slerp(nv, float(j) / steps)
					grid.append(core[first].lerp(core[first | 1 << axis], t) + out * radius)
					normals.append(out)
			_add_grid(grid, normals, steps + 1, nu, grain[along] if along != u else grain[axis], worn)
	for i in 8:
		var n: Array[Vector3] = []
		for axis in 3:
			n.append(sides[axis * 2 + (i >> axis & 1)].normal)
		_add_corner(core[i], n, radius, steps, grain[along])

	if solid:
		var hull := PackedVector3Array()
		for i in 8:
			var n: Array[Vector3] = []
			for axis in 3:
				n.append(sides[axis * 2 + (i >> axis & 1)].normal)
			for out: Vector3 in [n[0], n[1], n[2], n[0] + n[1], n[1] + n[2], n[2] + n[0], n[0] + n[1] + n[2]]:
				hull.append(core[i] + out.normalized() * radius)
		var shape := ConvexPolygonShape3D.new()
		shape.points = hull
		solids.append([shape, Transform3D.IDENTITY])


## Close together near both ends, where the soft shadows are, and wide apart in the middle.
static func _spaced(length: float) -> PackedFloat32Array:
	var near := PackedFloat32Array([0.0])
	for d: float in [0.07, 0.18, 0.36, 0.68]:
		if d < length * 0.4:
			near.append(d)
	var last := near[-1]
	var steps := maxi(1, ceili((length - last * 2.0) / 0.85))
	var spaced := PackedFloat32Array()
	for d in near:
		spaced.append(d / length)
	for i in range(1, steps):
		spaced.append((last + (length - last * 2.0) * i / steps) / length)
	for i in near.size():
		spaced.append(1.0 - near[-1 - i] / length)
	return spaced


func _add_grid(grid: PackedVector3Array, normals: PackedVector3Array, across: int, facing: Vector3, flow: Vector3, edge: float) -> void:
	var layer := _layer()
	var start := layer.points.size()
	for i in grid.size():
		var lift := 0.0
		if edge > 0.0:
			lift = edge * sin(PI * (i % across) / (across - 1.0))
		_add_point(layer, grid[i], normals[i], facing, flow, lift)
	for i in range(0, grid.size() - across, across):
		for j in across - 1:
			_add_quad(layer, start + i + j, start + i + j + 1, start + i + j + across, start + i + j + across + 1)


func _add_corner(at: Vector3, n: Array[Vector3], radius: float, steps: int, flow: Vector3) -> void:
	var layer := _layer()
	var rows: Array[PackedInt32Array] = []
	for i in steps + 1:
		var row := PackedInt32Array()
		var from := n[0].slerp(n[1], float(i) / steps)
		var to := n[0].slerp(n[2], float(i) / steps)
		for j in i + 1:
			var out := from.slerp(to, float(j) / i) if i > 0 else from
			row.append(layer.points.size())
			_add_point(layer, at + out * radius, out, n[0], flow, worn * 0.8)
		rows.append(row)
	for i in steps:
		for j in i + 1:
			_add_triangle(layer, rows[i][j], rows[i + 1][j], rows[i + 1][j + 1])
			if j < i:
				_add_triangle(layer, rows[i][j], rows[i][j + 1], rows[i + 1][j + 1])


# --- Round things ----------------------------------------------------------------------------

## A round log, post or bar from `a` to `b`, with softly rounded ends. `rings` paints it by the
## metre: a list of [from, colour], or nothing for plain paint.
func pole(a: Vector3, b: Vector3, radius_a: float, radius_b := -1.0, rings := [], wobble := 0.0, soft := 0.35) -> void:
	_seed += 0.37
	if radius_b < 0.0:
		radius_b = radius_a
	var length := a.distance_to(b)
	var up := (b - a) / length
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	var ahead := side.cross(up)
	var sides := clampi(roundi(TAU * maxf(radius_a, radius_b) / 0.07), 12, 28)
	# Height, radius and how far the outside leans outwards there.
	var profile: Array[Vector3] = []
	var cap_a := radius_a * soft
	var cap_b := radius_b * soft
	for i in 4:
		var turn := PI / 2 * i / 3.0
		profile.append(Vector3(cap_a * (1.0 - cos(turn)), radius_a - cap_a * (1.0 - sin(turn)), turn))
	var heights := _spaced(length - cap_a - cap_b)
	var marks := PackedFloat32Array()
	for ring: Array in rings:
		if ring[0] > cap_a + 0.002 and ring[0] < length - cap_b - 0.002:
			marks.append(ring[0] - 0.0004)
			marks.append(ring[0] + 0.0004)
	for t in heights:
		var h := cap_a + (length - cap_a - cap_b) * t
		if t > 0.001 and t < 0.999:
			marks.append(h)
	marks.sort()
	for h in marks:
		profile.append(Vector3(h, lerpf(radius_a, radius_b, h / length), PI / 2))
	for i in 4:
		var turn := PI / 2 * i / 3.0
		profile.append(Vector3(length - cap_b * (1.0 - sin(turn)), radius_b - cap_b * (1.0 - cos(turn)), PI / 2 + turn))
	var layer := _layer()
	var start := layer.points.size()
	var tiles := maxf(1.0, roundf(TAU * radius_a / TILE * 1.6))
	for ring in profile:
		var paint := color
		for mark: Array in rings:
			if ring.x >= mark[0]:
				paint = mark[1]
		for i in sides + 1:
			var angle := TAU * (i % sides) / sides
			var out := side * cos(angle) + ahead * sin(angle)
			var reach := ring.y
			if wobble > 0.0:
				reach *= 1.0 + wobble * (sin(angle * 5.0 + sin(ring.x * 1.3 + _seed) * 1.5) + 0.6 * sin(angle * 2.0 + ring.x * 0.9 + _seed * 3.0))
			var point := a + up * ring.x + out * reach
			var normal := (out * sin(ring.z) - up * cos(ring.z)).normalized()
			var ends := sin(ring.z)
			layer.points.append(point)
			layer.normals.append(normal)
			layer.uvs.append(Vector2(tiles * i / sides + _seed, ring.x / TILE + _seed))
			var shade: Color = shading.call(point, normal) if shading.is_valid() else paint
			shade = shade.lightened(worn * 0.7 * (1.0 - ends)) if ends < 0.999 else shade
			layer.colors.append(Color(shade.r, shade.g, shade.b, strokes * 0.5))
	for i in profile.size() - 1:
		for j in sides:
			var k := start + i * (sides + 1) + j
			_add_quad(layer, k, k + 1, k + sides + 1, k + sides + 2)
	for top: bool in [false, true]:
		var ring := profile[-1] if top else profile[0]
		var out := up if top else -up
		var middle := layer.points.size()
		_add_point(layer, a + up * ring.x, out, out, side, 0.0)
		var first := layer.points.size()
		for i in sides:
			var angle := TAU * i / sides
			_add_point(layer, a + up * ring.x + (side * cos(angle) + ahead * sin(angle)) * ring.y, out, out, side, worn * 0.7)
		for i in sides:
			_add_triangle(layer, middle, first + i, first + (i + 1) % sides)
	if solid:
		var placed := Transform3D(Basis(side, up, -ahead), (a + b) / 2.0)
		if is_equal_approx(radius_a, radius_b):
			var shape := CylinderShape3D.new()
			shape.radius = radius_a
			shape.height = length
			solids.append([shape, placed])
		else:
			var hull := PackedVector3Array()
			for i in 16:
				var out := side * cos(TAU * i / 16.0) + ahead * sin(TAU * i / 16.0)
				hull.append(a + out * radius_a)
				hull.append(b + out * radius_b)
			var shape := ConvexPolygonShape3D.new()
			shape.points = hull
			solids.append([shape, Transform3D.IDENTITY])


# --- Flat things -----------------------------------------------------------------------------

## A flat shape lying on something, such as a painted line. Points go round its outline, which
## must bulge outwards everywhere. Never solid.
func patch(outline: PackedVector3Array, up := Vector3.UP) -> void:
	var layer := _layer()
	var start := layer.points.size()
	var flow := (outline[1] - outline[0]).normalized()
	for point in outline:
		_add_point(layer, point, up, up, flow, 0.0)
	for i in range(1, outline.size() - 1):
		_add_triangle(layer, start, start + i, start + i + 1)


## A plank facing +Z with round corners and softly rounded edges, its front at z = 0. The strokes
## run along x. Never solid.
func plank(size: Vector2, thick: float, corner: float, edge: float) -> void:
	_seed += 0.37
	var layer := _layer()
	var middles := size / 2.0 - Vector2.ONE * corner
	# Around its edge from the middle of the front to the middle of the back: how far in from
	# the side, how deep, and which way that faces.
	var rows: Array[Array] = []
	for i in 5:
		var turn := PI / 2.0 * i / 4.0
		rows.append([edge * (1.0 - sin(turn)), -edge * (1.0 - cos(turn)), turn])
	for i in 5:
		var turn := PI / 2.0 * (1.0 + i / 4.0)
		rows.append([edge * (1.0 - sin(turn)), -thick + edge * (1.0 + cos(turn)), turn])
	var start := layer.points.size()
	var around := 0
	for row in rows:
		around = 0
		for quarter in 4:
			for step in 9:
				var angle := PI / 2.0 * (quarter + step / 8.0)
				var out := Vector3(cos(angle), sin(angle), 0.0)
				var middle := Vector3(middles.x * (1 if quarter in [0, 3] else -1), middles.y * (1 if quarter < 2 else -1), row[1])
				var normal: Vector3 = out * sin(row[2]) + Vector3.BACK * cos(row[2])
				_add_point(layer, middle + out * (corner - row[0]), normal, Vector3.BACK, Vector3.RIGHT, worn * sin(row[2]) * maxf(0.0, cos(row[2])) * 2.0)
				around += 1
	for i in rows.size() - 1:
		for k in around:
			var next := (k + 1) % around
			_add_quad(layer, start + i * around + k, start + i * around + next, start + (i + 1) * around + k, start + (i + 1) * around + next)
	for side: int in [0, rows.size() - 1]:
		for k in range(1, around - 1):
			_add_triangle(layer, start + side * around, start + side * around + k, start + side * around + k + 1)


# --- Putting it together -----------------------------------------------------------------------

func _layer() -> Layer:
	if not layers.has(material):
		layers[material] = Layer.new()
	return layers[material]


func _add_point(layer: Layer, point: Vector3, normal: Vector3, facing: Vector3, flow: Vector3, lift: float) -> void:
	layer.points.append(point)
	layer.normals.append(normal)
	var along := flow.slide(facing).normalized()
	var across := along.cross(facing)
	layer.uvs.append(Vector2(across.dot(point) / TILE + _seed, along.dot(point) / TILE + _seed * 1.7))
	var paint: Color = shading.call(point, normal) if shading.is_valid() else color
	paint = paint.lightened(lift)
	layer.colors.append(Color(paint.r, paint.g, paint.b, strokes * 0.5))


func _add_quad(layer: Layer, a: int, b: int, c: int, d: int) -> void:
	_add_triangle(layer, a, b, d)
	_add_triangle(layer, a, d, c)


## Turns each triangle the way its points face, so nothing is ever inside out.
func _add_triangle(layer: Layer, a: int, b: int, c: int) -> void:
	var out := (layer.points[b] - layer.points[a]).cross(layer.points[c] - layer.points[a])
	if out.length_squared() < 1e-14:
		return
	if out.dot(layer.normals[a] + layer.normals[b] + layer.normals[c]) > 0.0:
		layer.corners.append_array([a, c, b])
	else:
		layer.corners.append_array([a, b, c])


## The finished mesh, with one surface for each material. `find` turns a material's name into it.
func mesh(find: Callable) -> ArrayMesh:
	var made := ArrayMesh.new()
	for title: StringName in layers:
		var layer: Layer = layers[title]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = layer.points
		arrays[Mesh.ARRAY_NORMAL] = layer.normals
		arrays[Mesh.ARRAY_TEX_UV] = layer.uvs
		arrays[Mesh.ARRAY_COLOR] = layer.colors
		arrays[Mesh.ARRAY_INDEX] = layer.corners
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		made.surface_set_material(made.get_surface_count() - 1, find.call(title))
	return made
