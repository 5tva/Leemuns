class_name TailFur
extends RefCounted
## Draws the lemur's tail while an ability is using it.
##
## His model carries the tail on 9 long joints. That is plenty for swaying, but far too few to curl
## round a bar: every joint would show as a corner. So this cuts the same fur out of his own model and
## hangs it on 31 short ones. The pieces keep their length, so the tail bends but never stretches.
## While the tail is idle nothing here is drawn, and he looks exactly as he always did.
##
## Everything is in the skeleton's own space, so it works at any size he is drawn in.

const PIECES := 30

## Shared by every lemur made from the same model, so it is only worked out once.
class Cut:
	var mesh: ArrayMesh
	var tucked: Skin
	var length := 0.0
	var step := 0.0
	var rest: Array[Transform3D] = []
	var unrest: Array[Transform3D] = []
	var thick := PackedFloat32Array()
	var others: Array[int] = []
	var carriers: Array[PackedInt32Array] = []
	var shares: Array[PackedFloat32Array] = []

static var _cuts := {}

var skeleton: Skeleton3D
var cut: Cut
var shown := false

var _body: MeshInstance3D
var _own_skin: Skin
var _tucked_ref: SkinReference
var _fur: MeshInstance3D
var _joints: RID
var _bones := PackedInt32Array()
var _root_bone := -1
var _root_rest := Transform3D.IDENTITY


func _init(lemur_skeleton: Skeleton3D) -> void:
	skeleton = lemur_skeleton
	for mesh: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		if mesh.skin and _find_bind(mesh.skin, "Tail1") >= 0:
			_body = mesh
			break
	assert(_body, "TailFur needs the Leemuns lemur: no mesh with a Tail1 joint found.")
	_own_skin = _body.skin
	# A room may give every player a copy of the same model, so go by what is in it.
	var key := "%d %d %s" % [_body.mesh.surface_get_array_len(0), _body.mesh.surface_get_array_index_len(0), _body.mesh.get_aabb()]
	if not _cuts.has(key):
		_cuts[key] = _cut_out(_body.mesh, _own_skin)
	cut = _cuts[key]
	for i in _own_skin.get_bind_count():
		_bones.append(skeleton.find_bone(_bind_name(_own_skin, i)))
	_root_bone = skeleton.find_bone("Hips")
	_root_rest = skeleton.get_bone_global_rest(_root_bone).affine_inverse() * cut.rest[0]
	_tucked_ref = skeleton.register_skin(cut.tucked)

	_joints = RenderingServer.skeleton_create()
	RenderingServer.skeleton_allocate_data(_joints, cut.others.size() + PIECES + 1)
	_fur = MeshInstance3D.new()
	_fur.name = "WorkingTail"
	_fur.skeleton = NodePath()
	_fur.mesh = cut.mesh
	_fur.custom_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 5, 4))
	_fur.visible = false
	skeleton.add_child(_fur)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _joints.is_valid():
		RenderingServer.free_rid(_joints)


## Swap his own tail for the working one, or back.
func show(on: bool) -> void:
	if on == shown or not is_instance_valid(_fur):
		return
	shown = on
	_body.skin = cut.tucked if on else _own_skin
	_fur.visible = on
	if on:
		_fur.material_override = _body.material_override
		_fur.layers = _body.layers
		_fur.cast_shadow = _body.cast_shadow
		RenderingServer.instance_attach_skeleton(_fur.get_instance(), _joints)


## Take the working tail off him for good.
func remove() -> void:
	show(false)
	if is_instance_valid(_fur):
		_fur.queue_free()


## Where the tail leaves his body right now. Y points along the tail.
func root() -> Transform3D:
	return skeleton.get_bone_global_pose(_root_bone) * _root_rest


## Where each piece of his own tail is right now, so the working tail can take over without a jump.
func own_shape() -> PackedVector3Array:
	var moved: Array[Transform3D] = []
	moved.resize(_bones.size())
	var known := PackedByteArray()
	known.resize(_bones.size())
	var points := PackedVector3Array()
	points.resize(PIECES + 1)
	for k in PIECES + 1:
		var spot := cut.rest[k].origin
		var sum := Vector3.ZERO
		var from := cut.carriers[k]
		var share := cut.shares[k]
		for j in from.size():
			var i := from[j]
			if known[i] == 0:
				known[i] = 1
				moved[i] = skeleton.get_bone_global_pose(_bones[i]) * _own_skin.get_bind_pose(i)
			sum += (moved[i] * spot) * share[j]
		points[k] = sum
	return points


## Lay the working tail along these points (one for each piece, in the skeleton's space).
func lay(points: PackedVector3Array) -> void:
	var extra := cut.others.size()
	for j in extra:
		var i := cut.others[j]
		RenderingServer.skeleton_bone_set_transform(_joints, j, skeleton.get_bone_global_pose(_bones[i]) * _own_skin.get_bind_pose(i))
	var frame := root().basis.orthonormalized()
	var turn := frame.get_rotation_quaternion()
	var along := frame.y
	for k in PIECES + 1:
		# The direction here is the average of the pieces on both sides, so corners never show.
		var ahead := points[mini(k + 1, PIECES)] - points[maxi(k - 1, 0)]
		if ahead.length_squared() > 1e-10:
			ahead = ahead.normalized()
			if along.dot(ahead) > -0.999:
				turn = Quaternion(along, ahead) * turn
			along = ahead
		RenderingServer.skeleton_bone_set_transform(_joints, extra + k, Transform3D(Basis(turn), points[k]) * cut.unrest[k])


static func _bind_name(skin: Skin, i: int) -> String:
	return String(skin.get_bind_name(i))


static func _find_bind(skin: Skin, joint: String) -> int:
	for i in skin.get_bind_count():
		if _bind_name(skin, i) == joint:
			return i
	return -1


# ---------------------------------------------------------------- cutting the tail out of the model

static func _cut_out(mesh: Mesh, skin: Skin) -> Cut:
	var made := Cut.new()
	var arrays := mesh.surface_get_arrays(0)
	var spots: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var slots := bones.size() / spots.size()

	# Which joints are the tail's, and where they sit in the model.
	var number := PackedInt32Array()  # 1 to 9 for a tail joint, 0 for any other
	number.resize(skin.get_bind_count())
	var joints := {}
	for i in skin.get_bind_count():
		var joint := _bind_name(skin, i)
		if joint.begins_with("Tail"):
			number[i] = joint.substr(4).to_int()
			joints[number[i]] = skin.get_bind_pose(i).affine_inverse()
	var last := joints.size()

	# How much of each corner belongs to the tail, and how far the fur reaches past the last joint.
	var tail_share := PackedFloat32Array()
	tail_share.resize(spots.size())
	var into_last: Transform3D = joints[last].affine_inverse()
	var tip := 0.0
	for v in spots.size():
		var share := 0.0
		var in_last := 0.0
		for j in slots:
			var n := number[bones[v * slots + j]]
			if n > 0:
				share += weights[v * slots + j]
				if n == last:
					in_last += weights[v * slots + j]
		tail_share[v] = share
		if in_last > 0.95:
			tip = maxf(tip, (into_last * spots[v]).y)

	# A smooth line through the middle of the tail, then short pieces of equal length along it.
	var middle := Curve3D.new()
	middle.bake_interval = 0.004
	var stops: Array[Vector3] = []
	for n in range(1, last + 1):
		stops.append(joints[n].origin)
	stops.append(joints[last].origin + joints[last].basis.y.normalized() * tip)
	var joint_at := PackedFloat32Array()
	for k in stops.size():
		var before := stops[maxi(k - 1, 0)]
		var after := stops[mini(k + 1, stops.size() - 1)]
		var way := (after - before).normalized()
		middle.add_point(stops[k], -way * stops[k].distance_to(before) / 3.0, way * stops[k].distance_to(after) / 3.0)
	for k in stops.size():
		joint_at.append(middle.get_closest_offset(stops[k]))
	made.length = middle.get_baked_length()
	made.step = made.length / PIECES
	var points := PackedVector3Array()
	for k in PIECES + 1:
		points.append(middle.sample_baked(k * made.step, true))
	var first: Basis = joints[1].basis.orthonormalized()
	var turn := first.get_rotation_quaternion()
	var along := first.y
	for k in PIECES + 1:
		var ahead := (points[mini(k + 1, PIECES)] - points[maxi(k - 1, 0)]).normalized()
		turn = Quaternion(along, ahead) * turn
		along = ahead
		made.rest.append(Transform3D(Basis(turn), points[k]))
		made.unrest.append(made.rest[k].affine_inverse())

	# Every triangle that has any tail in it goes to the working tail.
	var new_spots := PackedVector3Array()
	var new_normals := PackedVector3Array()
	var new_colors := PackedColorArray()
	var new_uvs := PackedVector2Array()
	var new_bones := PackedInt32Array()
	var new_weights := PackedFloat32Array()
	var new_order := PackedInt32Array()
	var moved_to := {}
	var totals: Array[Dictionary] = []
	var radii: Array[PackedFloat32Array] = []
	for k in PIECES + 1:
		totals.append({})
		radii.append(PackedFloat32Array())
	var corners := order.size() if order.size() > 0 else spots.size()
	var kept: Array[int] = []
	var placed := {}  # corners at the same spot sit equally far along
	for t in range(0, corners, 3):
		var any := false
		for c in 3:
			var v := order[t + c] if order.size() > 0 else t + c
			any = any or tail_share[v] > 0.0
		if any:
			for c in 3:
				kept.append(order[t + c] if order.size() > 0 else t + c)
	for v in kept:
		for j in slots:
			var b := bones[v * slots + j]
			if weights[v * slots + j] > 0.0 and number[b] == 0 and not made.others.has(b):
				made.others.append(b)
	for v in kept:
		if moved_to.has(v):
			new_order.append(moved_to[v])
			continue
		moved_to[v] = new_spots.size()
		new_order.append(new_spots.size())
		new_spots.append(spots[v])
		new_normals.append(normals[v])
		new_colors.append(colors[v])
		new_uvs.append(uvs[v])

		# How far along the tail this corner sits. Its own joints say roughly where to look.
		var hint := 0.0
		var not_tail: Array = []
		for j in slots:
			var w := weights[v * slots + j]
			if w <= 0.0:
				continue
			var b := bones[v * slots + j]
			if number[b] > 0:
				hint += w * 0.5 * (joint_at[number[b] - 1] + joint_at[number[b]])
			else:
				not_tail.append([w, made.others.find(b)])
		var at := 0.0
		var gap := INF
		if tail_share[v] > 0.0:
			var known: Variant = placed.get(spots[v])
			if known:
				at = known.x
				gap = known.y
			else:
				# Look roughly first, then closely.
				hint /= tail_share[v]
				for pass_over: Array in [[0.22, 0.03], [0.03, 0.005]]:
					var middle_of := hint if pass_over[0] > 0.1 else at
					var x := maxf(middle_of - pass_over[0], 0.0)
					while x <= minf(middle_of + pass_over[0], made.length):
						var d := spots[v].distance_squared_to(middle.sample_baked(x))
						if d < gap:
							gap = d
							at = x
						x += pass_over[1]
				placed[spots[v]] = Vector2(at, gap)

		# Up to two joints of the body, and the nearest short pieces for the rest.
		not_tail.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		if not_tail.size() > 2:
			not_tail.resize(2)
		var body := 0.0
		for n: Array in not_tail:
			body += n[0]
		var rest := tail_share[v]
		var all := body + rest
		var into: Array = []
		for n: Array in not_tail:
			into.append([n[1], n[0] / all])
		if rest > 0.0:
			var u := at / made.step
			var extra := made.others.size()
			if not_tail.size() <= 1:
				var k := clampi(roundi(u), 0, PIECES)
				var o := clampf(u - k, -0.5, 0.5)
				for near: Array in [[k - 1, 0.5 * (0.5 - o) * (0.5 - o)], [k, 0.75 - o * o], [k + 1, 0.5 * (0.5 + o) * (0.5 + o)]]:
					into.append([extra + clampi(near[0], 0, PIECES), near[1] * rest / all])
			else:
				var k := clampi(floori(u), 0, PIECES - 1)
				var o := clampf(u - k, 0.0, 1.0)
				into.append([extra + k, (1.0 - o) * rest / all])
				into.append([extra + k + 1, o * rest / all])
			var nearest := clampi(roundi(u), 0, PIECES)
			radii[nearest].append(sqrt(gap))
			for j in slots:
				var b := bones[v * slots + j]
				if weights[v * slots + j] > 0.0 and number[b] > 0:
					for near: Array in [[floori(u), 1.0 - (u - floorf(u))], [floori(u) + 1, u - floorf(u)]]:
						var k := clampi(near[0], 0, PIECES)
						totals[k][b] = totals[k].get(b, 0.0) + near[1] * weights[v * slots + j]
		while into.size() < 4:
			into.append([0, 0.0])
		for n: Array in into:
			new_bones.append(n[0])
			new_weights.append(n[1])

	# How his own joints carry each piece, and how thick the fur is there.
	for k in PIECES + 1:
		var from := PackedInt32Array()
		var share := PackedFloat32Array()
		var sum := 0.0
		for b: int in totals[k]:
			sum += totals[k][b]
		for b: int in totals[k]:
			from.append(b)
			share.append(totals[k][b] / sum)
		made.carriers.append(from)
		made.shares.append(share)
		var r := radii[k]
		r.sort()
		made.thick.append(r[r.size() / 5] if r.size() > 0 else 0.04)

	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = new_spots
	out[Mesh.ARRAY_NORMAL] = new_normals
	out[Mesh.ARRAY_COLOR] = new_colors
	out[Mesh.ARRAY_TEX_UV] = new_uvs
	out[Mesh.ARRAY_BONES] = new_bones
	out[Mesh.ARRAY_WEIGHTS] = new_weights
	out[Mesh.ARRAY_INDEX] = new_order
	made.mesh = ArrayMesh.new()
	made.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)

	# The same skin, but with all of the tail pulled into one point inside his body.
	made.tucked = skin.duplicate()
	var hips := _find_bind(skin, "Hips")
	var inside: Vector3 = skin.get_bind_pose(hips) * joints[1].origin
	for i in skin.get_bind_count():
		if number[i] > 0:
			made.tucked.set_bind_name(i, "Hips")
			made.tucked.set_bind_pose(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), inside))
	return made
