extends SceneTree
## Builds room/test_room.tscn: every obstacle, sign and mark, with soft shading baked in.
##
##     godot --headless --path . -s tools/build_room.gd            (add "-- quick" for rough shading)
##
## Change sizes here and run it again. Things moved by hand in the editor are lost when it runs.

const LIVE_NUMBER := preload("res://room/live_number.gd")

## Half the room, from the middle to the walls.
const HALF := Vector2(21, 15)
const WALL_TOP := 5.2
const CEILING := 14.0
## How far soft shadows reach, in metres.
const REACH := 1.3

const CREAM := Color("efe2c6")
const SAND := Color("d8c29a")
const CLAY := Color("c4694a")
const BRICK := Color("b5583f")
const AMBER := Color("e2a23a")
const TEAL := Color("3f8f89")
const DEEP_TEAL := Color("2c6f72")
const SKY := Color("5d9cc6")
const MOSS := Color("8ba24a")
const PLUM := Color("8b5b7c")
const ROCK := Color("d9a878")
const ROCK_LIGHT := Color("ecca9c")
const ROCK_DARK := Color("b9764f")
const WOOD := Color("9a6c47")
const WOOD_DARK := Color("6d4a33")
const WOOD_LIGHT := Color("d6b083")
const INK := Color("33241a")
## The lemur's own tail.
const RING_DARK := Color("2f2b33")
const RING_LIGHT := Color("f1ebdf")

var _room: Node3D
var _stations: Node3D
## Everything that was built: [body, mesh instance, shapes].
var _pieces: Array[Array] = []
var _directions: Array[Vector3] = []
var _seen := {}
var _materials := {}


func _initialize() -> void:
	var quick := "quick" in OS.get_cmdline_user_args()
	var started := Time.get_ticks_msec()
	_room = Node3D.new()
	_room.name = "TestRoom"
	root.add_child(_room)
	_stations = _group(_room, "Stations")

	_add_light()
	_build_shell()
	_build_run()
	_build_steps()
	_build_gap()
	_build_high_wall()
	_build_wall_run()
	_build_canyon()
	_build_trunks()
	_build_beams()
	_build_slopes()
	_build_tail_bars()
	_build_crawl()
	_build_steep_walls()
	_build_start()

	await physics_frame
	await physics_frame
	for i in (9 if quick else 20):
		# Evenly spread over the half ball above a surface, more of them straight up.
		var far := sqrt((i + 0.5) / (9.0 if quick else 20.0))
		var turn := i * 2.399963
		_directions.append(Vector3(cos(turn) * far, sqrt(1.0 - far * far), sin(turn) * far))
	_shade_floor(0.16 if quick else 0.05)
	_finish_pieces()
	_add_players()
	_save()
	print("built in %.1f s" % ((Time.get_ticks_msec() - started) / 1000.0))
	_room.free()
	quit()


# --- The courtyard ------------------------------------------------------------------------

func _add_light() -> void:
	var sky := PanoramaSkyMaterial.new()
	sky.panorama = load("res://room/sky.png")
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.sky_material = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.835, 0.839, 0.886)
	environment.ambient_light_energy = 0.7
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.953, 0.847, 0.651)
	environment.fog_density = 0.003
	environment.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.name = "Sky"
	world.environment = environment
	_room.add_child(world)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.transform.basis = Basis(Vector3(0.57357645, 0, -0.81915206), Vector3(-0.43408445, 0.8480481, -0.3039492), Vector3(0.69468033, 0.52991927, 0.48642042))
	sun.light_color = Color(1, 0.93, 0.8)
	# With shadows this renderer adds the sunlight on top of the finished picture, where a little
	# counts for a lot. TestRoom.SUN_WITHOUT_SHADOWS is the same light for the headset.
	sun.light_energy = 0.165
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 34.0
	_room.add_child(sun)


func _build_shell() -> void:
	var shell := _group(_room, "Courtyard")
	var ground := StaticBody3D.new()
	ground.name = "Floor"
	shell.add_child(ground)
	_add_box_shape(ground, Vector3(0, -1, 0), Vector3(HALF.x * 2 + 8, 2, HALF.y * 2 + 8))
	var shapes := SmoothShapes.new()
	shapes.material = &"floor"
	shapes.color = SAND
	# A grid rather than one big square, so the haze and the light change evenly.
	for x in range(-7, 7):
		for z in range(-5, 5):
			_flat(shapes, Rect2(x * 3, z * 3, 3, 3), 0.0)
	_add_look(ground, shapes)

	# Each side is four long pieces: a foot, the wall, a band of glazed tile that nobody can hold
	# on to, and a rounded top. Posts stand in between to break up the length.
	for side in 4:
		var long := (HALF.x if side % 2 == 0 else HALF.y) * 2
		var away := HALF.y if side % 2 == 0 else HALF.x
		var name_of: String = ["North", "East", "South", "West"][side]
		var turned := -side * PI / 2
		_piece(shell, name_of + " wall", Vector3.ZERO, turned, func(s: SmoothShapes) -> void:
			s.material = &"stone"
			s.color = ROCK_DARK
			# Along the south wall people run, so there the foot doesn't stick out like a step.
			var out := 0.004 if side == 2 else 0.18
			s.box(Vector3(0, 0.1, -away - 0.58 + out), Vector3(long + 1.4, 1.0, 1.16), 0.1)
			s.color = CREAM
			s.strokes = 0.8
			s.box(Vector3(0, 2.2, -away - 0.5), Vector3(long + 1.4, 3.6, 1.0), 0.04)
			s.color = ROCK_LIGHT
			var posts := roundi(long / 6.0)
			for i in range(1, posts):
				# The south wall stays flat, to run along.
				if side == 2 and i > 1 and i < posts - 1:
					continue
				s.box(Vector3(long * (float(i) / posts - 0.5), 2.2, -away - 0.35), Vector3(0.9, 3.4, 1.0), 0.09))
		_piece(shell, name_of + " tiles", Vector3.ZERO, turned, func(s: SmoothShapes) -> void:
			s.material = &"glazed"
			s.color = TEAL
			var tiles := roundi(long / 1.5)
			for i in tiles:
				s.color = TEAL if i % 2 == 0 else DEEP_TEAL
				s.box(Vector3(long * ((i + 0.5) / tiles - 0.5), 4.35, -away - 0.34), Vector3(long / tiles - 0.02, 0.92, 1.0), 0.06)
			s.material = &"stone"
			s.color = CREAM
			s.box(Vector3(0, 5.0, -away - 0.3), Vector3(long + 1.2, 0.4, 1.3), 0.14), 1.0)

	# Nobody gets out over the top either.
	var edge := StaticBody3D.new()
	edge.name = "Invisible edge"
	edge.set_meta(LemurHand.SLIP_META, 1.0)
	shell.add_child(edge)
	var high := CEILING - WALL_TOP + 1.0
	for side: float in [-1, 1]:
		_add_box_shape(edge, Vector3(0, WALL_TOP - 0.5 + high / 2, side * (HALF.y + 0.35)), Vector3(HALF.x * 2 + 4, high, 1.4))
		_add_box_shape(edge, Vector3(side * (HALF.x + 0.35), WALL_TOP - 0.5 + high / 2, 0), Vector3(1.4, high, HALF.y * 2 + 4))
	_add_box_shape(edge, Vector3(0, CEILING + 0.5, 0), Vector3(HALF.x * 2 + 4, 1, HALF.y * 2 + 4))


func _build_start() -> void:
	var start := _station("Start", "", Vector3(0, 0, 5.8), 0.0)
	_piece(start, "Middle ring", Vector3(0, 0, 0.4), 0.0, func(s: SmoothShapes) -> void:
		s.material = &"floor"
		for ring: Array in [[2.7, CREAM], [2.55, CLAY], [1.75, CREAM], [1.6, SAND]]:
			s.color = ring[1]
			var outline := PackedVector3Array()
			for i in 64:
				outline.append(Vector3(cos(TAU * i / 64), 0.004 + (2.7 - ring[0]) * 0.002, sin(TAU * i / 64)) * Vector3(ring[0], 1, ring[0]))
			s.patch(outline))


# --- 1 Run -----------------------------------------------------------------------------------

func _build_run() -> void:
	var run := _station("Run", "1", Vector3(-16.6, 0, 12.4), -PI / 2)
	_piece(run, "Track", Vector3.ZERO, 0.0, func(s: SmoothShapes) -> void:
		s.material = &"floor"
		s.color = CREAM
		_flat(s, Rect2(-18.1, 11.2, 36.2, 2.4), 0.003)
		s.color = BRICK
		_flat(s, Rect2(-18, 11.3, 36, 2.2), 0.005)
		s.color = CREAM
		for metre in 31:
			var x := metre - 15.0
			if metre % 5 == 0:
				_flat(s, Rect2(x - 0.04, 11.3, 0.08, 2.2), 0.007)
			else:
				_flat(s, Rect2(x - 0.02, 11.3, 0.04, 0.35), 0.007)
				_flat(s, Rect2(x - 0.02, 13.15, 0.04, 0.35), 0.007))
	for metre in range(0, 31, 5):
		_words(run, str(metre), Vector3(metre - 15.0 + 0.32, 0.012, 12.4), Basis(Vector3.UP, -PI / 2) * Basis(Vector3.RIGHT, -PI / 2), 0.42, CREAM)
	_piece(run, "Stop pad", Vector3(18.9, 0, 12.4), 0.0, func(s: SmoothShapes) -> void:
		s.color = AMBER
		s.box(Vector3(0, 0.75, 0), Vector3(0.7, 1.5, 2.2), 0.2))
	_sign(run, Vector3(-13.6, 0, 10.75), PI + 0.45, "1  Run", "Run as fast as you can.\nThe numbers are metres.", "speed")
	_wall_board(run, Vector3(20.93, 2.75, 12.4), -PI / 2, "speed")


# --- 2 Steps ---------------------------------------------------------------------------------

func _build_steps() -> void:
	var steps := _station("Steps", "2", Vector3(-19.4, 0, 9.9), 0.0)
	var top := 0.0
	var z := 8.6
	var rises: Array[float] = [0.2, 0.3, 0.4, 0.6, 0.8]
	for i in rises.size():
		var deep := 2.4 if i == 4 else 1.4
		top += rises[i]
		_piece(steps, "Step %.1f m" % rises[i], Vector3(-19.4, 0, z - deep / 2), 0.0, func(s: SmoothShapes) -> void:
			s.color = AMBER.lerp(CLAY, i * 0.2)
			s.box(Vector3(0, top / 2 - 0.2, 0), Vector3(2.7, top + 0.4, deep), 0.07))
		_words(steps, "%.1f m" % rises[i], Vector3(-19.4, top - minf(rises[i] * 0.5, 0.3), z + 0.004), Basis.IDENTITY, minf(rises[i] * 0.6, 0.2), INK)
		z -= deep
	var stumps := [[-19.5, -1.3, 1.9], [-18.9, -3.1, 1.5], [-19.7, -4.8, 1.1], [-18.7, -6.4, 0.8], [-19.5, -8.0, 0.5], [-18.4, -9.4, 0.3]]
	for i in stumps.size():
		_piece(steps, "Stump %d" % (i + 1), Vector3(stumps[i][0], 0, stumps[i][1]), 0.0, func(s: SmoothShapes) -> void:
			_stump(s, 0.44, stumps[i][2]))
	_sign(steps, Vector3(-17.5, 0, 9.2), 0.5, "2  Steps", "Each step is higher than\nthe last. Hop down the back.")


# --- 3 Gap -----------------------------------------------------------------------------------

func _build_gap() -> void:
	var gap := _station("Gap", "3", Vector3(-15.55, 0.7, 4.53), -PI / 2)
	var high := 0.7
	var near := 6.5
	var far := -2.5
	_piece(gap, "West side", Vector3(-15.4, 0, 2.0), 0.0, func(s: SmoothShapes) -> void:
		s.color = TEAL
		s.box(Vector3(0, high / 2 - 0.2, 0), Vector3(1.6, high + 0.4, near - far), 0.08))
	_piece(gap, "East side", Vector3.ZERO, 0.0, func(s: SmoothShapes) -> void:
		s.color = TEAL
		s.block(_corners([Vector2(-10.6, far), Vector2(-9.0, far), Vector2(-13.8, near), Vector2(-12.2, near)], -0.4, high), 0.08, 2))
	_piece(gap, "Marks", Vector3.ZERO, 0.0, func(s: SmoothShapes) -> void:
		s.solid = false
		s.material = &"canvas"
		s.color = CREAM
		for half in range(2, 9):
			var z := near - (half * 0.5 - 0.8) / 3.2 * (near - far)
			var x := -14.6 + half * 0.5
			if half == 8:
				z += 0.06
			_flat(s, Rect2(-15.2, z - 0.025, 0.55, 0.05), high + 0.003)
			_flat(s, Rect2(x + 0.05, z - 0.025, 0.55, 0.05), high + 0.003))
	for half in range(2, 9):
		var z := near - (half * 0.5 - 0.8) / 3.2 * (near - far)
		var x := -14.6 + half * 0.5
		if half == 8:
			z += 0.3
		var flat := Basis(Vector3.RIGHT, -PI / 2)
		_words(gap, "%.1f" % (half * 0.5), Vector3(-14.95, high + 0.006, z - 0.16), Basis(Vector3.UP, -PI / 2) * flat, 0.2, CREAM)
		_words(gap, "%.1f" % (half * 0.5), Vector3(x + 0.35, high + 0.006, z - 0.16), Basis(Vector3.UP, PI / 2) * flat, 0.2, CREAM)
	_sign(gap, Vector3(-14.2, 0, 7.6), 0.0, "3  Gap", "Leap across. The numbers\nare how wide it is.", "leap")


# --- 4 High wall --------------------------------------------------------------------------------

func _build_high_wall() -> void:
	var high := _station("High wall", "4", Vector3(-11.8, 0, -4.6), 0.0)
	var west := -16.0
	var east := -7.0
	var low := 0.8
	var top := 3.5
	_piece(high, "Rising wall", Vector3.ZERO, 0.0, func(s: SmoothShapes) -> void:
		s.color = CLAY
		s.block(PackedVector3Array([
			Vector3(west, -0.3, -10.4), Vector3(east, -0.3, -10.4), Vector3(west, low, -10.4), Vector3(east, top, -10.4),
			Vector3(west, -0.3, -8.8), Vector3(east, -0.3, -8.8), Vector3(west, low, -8.8), Vector3(east, top, -8.8)]), 0.08, 0))
	_piece(high, "Marks", Vector3.ZERO, 0.0, func(s: SmoothShapes) -> void:
		s.solid = false
		s.color = CREAM
		for half in range(2, 8):
			var y := half * 0.5
			var from := west + (y - low) / (top - low) * (east - west) + 0.12
			if half < 7:
				s.patch(PackedVector3Array([Vector3(from, y - 0.02, -8.797), Vector3(east - 0.12, y - 0.02, -8.797), Vector3(east - 0.12, y + 0.02, -8.797), Vector3(from, y + 0.02, -8.797)]), Vector3.BACK))
	for half in range(2, 7):
		_words(high, "%.1f" % (half * 0.5), Vector3(east - 0.35, half * 0.5 + 0.14, -8.79), Basis.IDENTITY, 0.2, CREAM)
	_sign(high, Vector3(-14.4, 0, -6.6), 0.35, "4  High wall", "Jump, touch it and you stick.\nPush down to get over the top.", "jump")


# --- 5 Wall run -----------------------------------------------------------------------------------

func _build_wall_run() -> void:
	var run := _station("Wall run", "5", Vector3(-14.6, 0, 12.7), -PI / 2 - 0.2)
	var from := -10.0
	var long := 20
	_piece(run, "Marks", Vector3.ZERO, 0.0, func(s: SmoothShapes) -> void:
		s.solid = false
		for metre in long:
			var x := from + metre
			s.color = SKY if metre % 2 == 0 else SKY.darkened(0.14)
			s.patch(PackedVector3Array([Vector3(x + 1, 0.95, 14.996), Vector3(x, 0.95, 14.996), Vector3(x, 2.75, 14.996), Vector3(x + 1, 2.75, 14.996)]), Vector3.FORWARD)
		s.color = CREAM
		for edge: float in [0.93, 2.73]:
			for metre in long:
				var x := from + metre
				s.patch(PackedVector3Array([Vector3(x + 1, edge, 14.993), Vector3(x, edge, 14.993), Vector3(x, edge + 0.05, 14.993), Vector3(x + 1, edge + 0.05, 14.993)]), Vector3.FORWARD)
		s.material = &"floor"
		for metre in long:
			s.color = PLUM if metre % 2 == 0 else PLUM.darkened(0.12)
			_flat(s, Rect2(from + metre, 13.75, 1.0, 1.05), 0.005))
	for metre in range(0, long + 1, 2):
		_words(run, str(metre), Vector3(from + metre, 1.84, 14.985), Basis(Vector3.UP, PI), 0.34, CREAM)
		_words(run, str(metre), Vector3(from + metre + 0.24, 0.012, 14.27), Basis(Vector3.UP, -PI / 2) * Basis(Vector3.RIGHT, -PI / 2), 0.32, CREAM)
	_sign(run, Vector3(-10.9, 0, 10.75), PI + 0.45, "5  Wall run", "Run, leap at the blue wall and\nkeep pushing yourself along it.", "wall_run")


# --- 6 Canyon ------------------------------------------------------------------------------------

func _build_canyon() -> void:
	var canyon := _station("Canyon", "6", Vector3(5.2, 0, -3.4), 0.0)
	var near := -5.6
	var far := -13.6
	var layers := func(point: Vector3, normal: Vector3) -> Color:
		# Bands of rock, a little uneven.
		var h := point.y + 0.10 * sin(point.z * 1.1) + 0.06 * sin(point.z * 2.7 + point.x)
		var band := 0.5 + 0.5 * sin(h * 4.1 + 0.8 * sin(h * 1.7))
		return ROCK_DARK.lerp(ROCK_LIGHT, 0.2 + 0.7 * band).lerp(ROCK_LIGHT, 0.6 * maxf(0.0, normal.y))
	for side: float in [-1, 1]:
		_piece(canyon, "West cliff" if side < 0 else "East cliff", Vector3.ZERO, 0.0, func(s: SmoothShapes) -> void:
			s.material = &"stone"
			s.shading = layers
			s.block(_corners([Vector2(5.2 + side * 3.1, far), Vector2(5.2 + side * 0.7, far), Vector2(5.2 + side * 3.1, near), Vector2(5.2 + side * 1.4, near)], -0.3, 5.2), 0.16, 2))
	_piece(canyon, "Marks", Vector3.ZERO, 0.0, func(s: SmoothShapes) -> void:
		s.material = &"floor"
		s.color = CREAM
		for tenth: float in [2.8, 2.4, 2.0, 1.6]:
			var z := near + (2.8 - tenth) / 1.4 * (far - near)
			_flat(s, Rect2(5.2 - tenth / 2 + 0.1, z - 0.025, tenth - 0.2, 0.05), 0.004))
	for tenth: float in [2.8, 2.4, 2.0, 1.6]:
		var z := near + (2.8 - tenth) / 1.4 * (far - near)
		_words(canyon, "%.1f" % tenth, Vector3(5.2, 0.008, z - 0.22), Basis(Vector3.RIGHT, -PI / 2), 0.24, CREAM)
	_sign(canyon, Vector3(3.0, 0, -4.6), 0.35, "6  Canyon", "Bounce from wall to wall, all\nthe way up. It gets narrower.", "climb")


# --- 7 Trunks -----------------------------------------------------------------------------------

func _build_trunks() -> void:
	var trunks := _station("Trunks", "7", Vector3(11.7, 0, -4.3), 0.0)
	for trunk: Array in [[0.3, 10.3, -7.0, 4.6], [0.5, 12.9, -7.4, 5.0], [0.8, 10.6, -11.0, 5.4], [1.2, 13.3, -11.8, 5.4]]:
		_piece(trunks, "Trunk %.1f m" % trunk[0], Vector3(trunk[1], 0, trunk[2]), 0.0, func(s: SmoothShapes) -> void:
			_stump(s, trunk[0] / 2, trunk[3], true))
	_piece(trunks, "High beam", Vector3.ZERO, 0.0, func(s: SmoothShapes) -> void:
		s.material = &"wood"
		s.color = WOOD_LIGHT
		var from := Vector3(10.95, 5.28, -11.1)
		var to := Vector3(12.8, 5.28, -11.66)
		var turned := Basis.looking_at(to - from)
		s.box((from + to) / 2, Vector3(0.26, 0.2, from.distance_to(to)), 0.05, turned, 2))
	_sign(trunks, Vector3(9.4, 0, -5.4), 0.4, "7  Trunks", "Squeeze and climb. How thick\ncan you go? 0.3, 0.5, 0.8, 1.2 m.", "climb")


# --- 8 Beams -------------------------------------------------------------------------------------

func _build_beams() -> void:
	var beams := _station("Beams", "8", Vector3(9.15, 0.6, -2.9), -PI / 2)
	for pad: Array in [["Near pad", 9.1], ["Far pad", 14.6]]:
		_piece(beams, pad[0], Vector3(pad[1], 0, -1.4), 0.0, func(s: SmoothShapes) -> void:
			s.color = TEAL
			s.box(Vector3(0, 0.1, 0), Vector3(1.0, 1.0, 4.1), 0.08))
	var widths: Array[float] = [0.5, 0.3, 0.2, 0.12]
	for i in widths.size():
		_piece(beams, "Beam %.2f m" % widths[i], Vector3(11.85, 0, -2.9 + i), 0.0, func(s: SmoothShapes) -> void:
			s.material = &"wood"
			s.color = WOOD_LIGHT
			s.box(Vector3(0, 0.52, 0), Vector3(4.7, 0.16, widths[i]), minf(0.05, widths[i] * 0.3)))
		_words(beams, "%d cm" % roundi(widths[i] * 100), Vector3(9.35, 0.606, -2.9 + i), Basis(Vector3.UP, -PI / 2) * Basis(Vector3.RIGHT, -PI / 2), 0.17, CREAM)
	_sign(beams, Vector3(8.0, 0, -3.9), -0.9, "8  Beams", "Cross without falling.\nThey get thinner.")


# --- 9 Slopes ------------------------------------------------------------------------------------

func _build_slopes() -> void:
	var slopes := _station("Slopes", "9", Vector3(10.4, 0, 2.0), PI)
	var top := 1.9
	var edge := 8.2
	_piece(slopes, "Deck", Vector3(11.1, 0, 9.0), 0.0, func(s: SmoothShapes) -> void:
		s.color = MOSS.darkened(0.12)
		s.box(Vector3(0, top / 2 - 0.2, 0), Vector3(7.4, top + 0.4, 1.7), 0.08))
	for ramp: Array in [[15, 8.25], [30, 10.15], [45, 12.05], [60, 13.95]]:
		var steep: float = tan(deg_to_rad(ramp[0]))
		var long := top / steep
		_piece(slopes, "Ramp %d degrees" % ramp[0], Vector3(ramp[1], 0, edge + 0.1), 0.0, func(s: SmoothShapes) -> void:
			s.color = MOSS.lerp(AMBER, (ramp[0] - 15) / 45.0 * 0.6)
			# Its foot goes a little into the floor, so it starts without a step.
			var down := 0.25
			s.block(PackedVector3Array([
				Vector3(-0.85, -down - 0.3, -long - down / steep), Vector3(0.85, -down - 0.3, -long - down / steep), Vector3(-0.85, -down, -long - down / steep), Vector3(0.85, -down, -long - down / steep),
				Vector3(-0.85, -down - 0.3, 0.1), Vector3(0.85, -down - 0.3, 0.1), Vector3(-0.85, top + 0.1 * steep, 0.1), Vector3(0.85, top + 0.1 * steep, 0.1)]), 0.05, 2))
		var out := Vector3(0, cos(deg_to_rad(ramp[0])), -sin(deg_to_rad(ramp[0])))
		var up := Vector3(0, sin(deg_to_rad(ramp[0])), cos(deg_to_rad(ramp[0])))
		_words(slopes, "%d°" % ramp[0], Vector3(ramp[1], 0, edge + 0.1 - long) + up * 0.62 + out * 0.008, Basis(-Vector3.RIGHT, up, out), 0.4, CREAM)
	_piece(slopes, "Slide", Vector3(7.5, 0, 9.0), 0.0, func(s: SmoothShapes) -> void:
		s.material = &"glazed"
		s.color = SKY
		var long := top / tan(deg_to_rad(28))
		s.block(PackedVector3Array([
			Vector3(-long - 0.4, -0.5, -0.6), Vector3(0.1, -0.5, -0.6), Vector3(-long - 0.4, -0.2, -0.6), Vector3(0.1, top + 0.05, -0.6),
			Vector3(-long - 0.4, -0.5, 0.6), Vector3(0.1, -0.5, 0.6), Vector3(-long - 0.4, -0.2, 0.6), Vector3(0.1, top + 0.05, 0.6)]), 0.05, 0), 0.97)
	_sign(slopes, Vector3(13.3, 0, 3.6), PI - 0.5, "9  Slopes", "Run up each one, then take\nthe shiny slide. It's slippery.")


# --- 0 Tail bars ---------------------------------------------------------------------------------

func _build_tail_bars() -> void:
	var bars := _station("Tail bars", "0", Vector3(19.0, 0, 10.3), 0.0)
	var x := 19.0
	_bar(bars, "Practice bar", Vector3(x, 1.35, 8.3))
	_words(bars, "1.35 m high", Vector3(x, 0.012, 8.3), Basis(Vector3.RIGHT, -PI / 2), 0.2, CREAM)
	for pad: Array in [["Start pad", 5.4], ["Landing pad", -12.8]]:
		_piece(bars, pad[0], Vector3(x, 0, pad[1]), 0.0, func(s: SmoothShapes) -> void:
			s.color = PLUM
			s.box(Vector3(0, 0.25, 0), Vector3(2.0, 1.3, 1.6), 0.09))
	# How far each bar is from the one before.
	var z := 3.2
	var gaps: Array[float] = [0.0, 2.2, 2.2, 2.2, 3.0, 3.5]
	for i in gaps.size():
		_words_on_floor_between(bars, z, gaps[i], x)
		z -= gaps[i]
		_bar(bars, "Bar %d" % (i + 1), Vector3(x, 2.3, z))
	# A branch that slopes, held up at both ends.
	var low := Vector3(16.4, 1.35, 6.9)
	var top := low + Vector3(0, sin(deg_to_rad(30)), -cos(deg_to_rad(30))) * 3.6
	_bar_between(bars, "Sloping branch", low, top, 0.10)
	_sign(bars, Vector3(17.2, 0, 10.0), 0.2, "0  Tail bars", "Hold E (or B on your right hand)\nto grab. Let go to fly on.")


func _words_on_floor_between(bars: Node3D, z: float, gap: float, x: float) -> void:
	if gap > 0.0:
		_words(bars, "%.1f m%s" % [gap, "  hard" if gap > 3.2 else ""], Vector3(x, 0.012, z - gap / 2), Basis(Vector3.RIGHT, -PI / 2), 0.24, CREAM)


## A bar across, with a post at each end.
func _bar(bars: Node3D, title: String, at: Vector3) -> void:
	_bar_between(bars, title, at + Vector3(-0.8, 0, 0), at + Vector3(0.8, 0, 0), 0.05)


func _bar_between(bars: Node3D, title: String, a: Vector3, b: Vector3, thick: float) -> void:
	var up := (b - a).normalized()
	var side := up.cross(Vector3.BACK if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	var long := a.distance_to(b)
	var bar := _piece(bars, title, Vector3.ZERO, 0.0, func(s: SmoothShapes) -> void:
		s.material = &"canvas"
		s.strokes = 0.7
		var rings := []
		var width := 0.1 if thick < 0.08 else 0.16
		for i in ceili(long / width):
			rings.append([i * width, RING_DARK if i % 2 == 0 else RING_LIGHT])
		s.pole(Vector3(0, -long / 2, 0), Vector3(0, long / 2, 0), thick, thick, rings, 0.0, 0.2))
	bar.transform = Transform3D(Basis(side, up, side.cross(up)), (a + b) / 2)
	bar.add_to_group("tail_grabbable", true)
	_piece(bars, title + " posts", Vector3.ZERO, 0.0, func(s: SmoothShapes) -> void:
		s.material = &"wood"
		s.color = WOOD
		for end: Vector3 in [a - up * 0.02, b + up * 0.02]:
			s.box(Vector3(end.x, end.y / 2, end.z), Vector3(0.16, end.y + 0.3, 0.16), 0.045)
			s.box(Vector3(end.x, 0.04, end.z), Vector3(0.42, 0.2, 0.42), 0.06))


# --- Crawl and weave ----------------------------------------------------------------------------

func _build_crawl() -> void:
	var crawl := _station("Crawl", "-", Vector3(-10.2, 0, 9.0), -PI / 2)
	var x := -8.6
	for high: float in [1.1, 0.9, 0.75]:
		_piece(crawl, "Tunnel %.2f m" % high, Vector3(x + 0.8, 0, 9.0), 0.0, func(s: SmoothShapes) -> void:
			s.color = PLUM.lerp(CLAY, (1.1 - high) * 1.6)
			for side: float in [-1, 1]:
				s.box(Vector3(0, high / 2 - 0.1, side * 0.72), Vector3(1.6, high + 0.24, 0.32), 0.07, Basis.IDENTITY, 0)
			s.box(Vector3(0, high + 0.14, 0), Vector3(1.66, 0.28, 1.8), 0.1, Basis.IDENTITY, 0))
		_words(crawl, "%d cm" % roundi(high * 100), Vector3(x - 0.035, high + 0.14, 9.0), Basis(Vector3.UP, -PI / 2), 0.17, CREAM)
		x += 2.3
	for i in 7:
		_piece(crawl, "Weaving post %d" % (i + 1), Vector3(-7.4, 0, 5.8 - i * 1.5), 0.0, func(s: SmoothShapes) -> void:
			s.material = &"wood"
			s.pole(Vector3(0, -0.3, 0), Vector3(0, 1.5, 0), 0.13, 0.11, [[0.0, WOOD], [1.45, CREAM], [1.6, AMBER]], 0.0, 0.5))
	_sign(crawl, Vector3(-9.4, 0, 7.6), -1.2, "-  Crawl", "Keep low through the tunnels,\nthen weave between the posts.")


# --- Steep walls ---------------------------------------------------------------------------------

func _build_steep_walls() -> void:
	var steep := _station("Steep walls", "=", Vector3(-3.0, 0, -7.0), 0.0)
	var top := 5.0
	var back := -14.3
	var front := -11.0
	for panel: Array in [[70, -6.4, MOSS], [80, -4.15, SKY], [90, -1.9, PLUM]]:
		var x: float = panel[1]
		var lean := tan(deg_to_rad(90 - panel[0]))
		var foot := front + top * lean
		_piece(steep, "Wall %d degrees" % panel[0], Vector3.ZERO, 0.0, func(s: SmoothShapes) -> void:
			s.color = panel[2]
			s.block(PackedVector3Array([
				Vector3(x, -0.3, back), Vector3(x + 2.2, -0.3, back), Vector3(x, top, back), Vector3(x + 2.2, top, back),
				Vector3(x, -0.3, foot + 0.3 * lean), Vector3(x + 2.2, -0.3, foot + 0.3 * lean), Vector3(x, top, front), Vector3(x + 2.2, top, front)]), 0.09, 1))
		var up := (Vector3(0, top, front) - Vector3(0, 0, foot)).normalized()
		var out := Vector3.RIGHT.cross(up).normalized()
		_piece(steep, "Wall %d degrees marks" % panel[0], Vector3.ZERO, 0.0, func(s: SmoothShapes) -> void:
			s.solid = false
			s.color = CREAM
			for metre in range(1, 5):
				var at := Vector3(x + 1.1, 0, foot) + up * (metre / up.y) + out * 0.004
				var half := Vector3(0.95, 0, 0)
				s.patch(PackedVector3Array([at - half - up * 0.02, at + half - up * 0.02, at + half + up * 0.02, at - half + up * 0.02]), out))
		for metre in range(1, 5):
			_words(steep, "%d m" % metre, Vector3(x + 1.85, 0, foot) + up * (metre / up.y + 0.14) + out * 0.008, Basis(Vector3.RIGHT, up, out), 0.15, CREAM)
		_words(steep, "%d°" % panel[0], Vector3(x + 1.1, 0, foot) + up * 0.55 + out * 0.008, Basis(Vector3.RIGHT, up, out), 0.4, CREAM)
	_sign(steep, Vector3(-5.6, 0, -7.6), 0.35, "=  Steep walls", "Too steep to climb: they knock\nyou off. Try the settings for that.", "climb")


# --- Shared pieces -------------------------------------------------------------------------------

## A tree stump or trunk with a pale sawn top.
func _stump(s: SmoothShapes, thick: float, high: float, tall := false) -> void:
	s.material = &"bark"
	s.color = WOOD_DARK.lerp(WOOD, 0.55)
	var wobble := 0.0 if thick < 0.2 else 0.018
	s.pole(Vector3(0, -0.3, 0), Vector3(0, high, 0), thick, thick, [], wobble, minf(0.25, 0.06 / thick))
	s.solid = false
	if tall and thick > 0.2:
		# Its foot spreads out a little.
		for i in 5:
			var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 5 + 0.4)
			s.pole(out * thick * 0.72 + Vector3(0, 0.42, 0), out * thick * 1.42 + Vector3(0, -0.12, 0), thick * 0.30, thick * 0.20, [], 0.0, 0.9)
	s.material = &"wood"
	var ring := 1.0 - minf(0.25, 0.06 / thick)
	for i in 3:
		s.color = [WOOD_LIGHT, WOOD_LIGHT.darkened(0.12), WOOD_LIGHT.lightened(0.08)][i]
		var outline := PackedVector3Array()
		for k in 28:
			outline.append(Vector3(cos(TAU * k / 28), 0, sin(TAU * k / 28)) * thick * ring * [1.0, 0.68, 0.34][i] + Vector3(0, high + 0.002 + i * 0.001, 0))
		s.patch(outline)


## A wooden sign on two legs, low enough to read with a lemur's eyes.
func _sign(station: Node3D, at: Vector3, yaw: float, title: String, note: String, live := "") -> void:
	var wide := 1.34
	var high := 0.62 if live.is_empty() else 0.76
	var middle := 0.82
	var sign_body := _piece(station, "Sign", at, yaw, func(s: SmoothShapes) -> void:
		s.material = &"wood"
		s.color = WOOD
		s.box(Vector3(0, middle, 0), Vector3(wide, high, 0.08), 0.035, Basis.IDENTITY, 0)
		s.color = WOOD_LIGHT
		s.solid = false
		s.box(Vector3(0, middle, 0.034), Vector3(wide - 0.1, high - 0.1, 0.03), 0.014, Basis.IDENTITY, 0)
		s.solid = true
		s.color = WOOD_DARK
		for side: float in [-1, 1]:
			s.box(Vector3(side * wide * 0.36, middle / 2 - 0.1, -0.055), Vector3(0.09, middle + high * 0.5, 0.07), 0.025))
	var top := middle + high / 2
	var room := wide - 0.2
	_words(sign_body, title, Vector3(0, top - 0.165, 0.052), Basis.IDENTITY, _fitting(title, 0.14, room), INK)
	_words(sign_body, note, Vector3(0, top - 0.375, 0.052), Basis.IDENTITY, _fitting(note, 0.066, room), INK)
	if live:
		_live_number(sign_body, live, Vector3(0, top - 0.6, 0.052), 0.066, room)


## A big board on the outer wall with one live number, to read while running past.
func _wall_board(station: Node3D, at: Vector3, yaw: float, live: String) -> void:
	var board := _piece(station, "Big board", at, yaw, func(s: SmoothShapes) -> void:
		s.solid = false
		s.material = &"wood"
		s.color = WOOD
		s.box(Vector3.ZERO, Vector3(4.6, 0.9, 0.12), 0.05, Basis.IDENTITY, 0)
		s.color = WOOD_LIGHT
		s.box(Vector3(0, 0, 0.05), Vector3(4.46, 0.76, 0.04), 0.018, Basis.IDENTITY, 0))
	_live_number(board, live, Vector3(0, 0, 0.074), 0.34, 4.1)


func _live_number(on: Node3D, live: String, at: Vector3, tall: float, room: float) -> void:
	var longest: String = LIVE_NUMBER.LINES[live] % [88.8, 88.8]
	var number := _words(on, "", at, Basis.IDENTITY, _fitting(longest, tall, room), BRICK.darkened(0.25))
	number.set_script(LIVE_NUMBER)
	number.set("what", live)
	number.name = "Live number"


## How tall letters can be so that the words are no wider than `room`: `tall` at most.
func _fitting(text: String, tall: float, room: float) -> float:
	var font: Font = load("res://fonts/skranji-bold.woff")
	return tall * minf(1.0, room / (font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 64).x * tall / 46.0))


## Words painted on something. `tall` is about the height of a capital letter, in metres.
func _words(on: Node3D, text: String, at: Vector3, turned: Basis, tall: float, color: Color) -> Label3D:
	var label := Label3D.new()
	label.name = "Words"
	label.text = text
	label.font_size = 64
	label.pixel_size = tall / 46.0
	label.outline_size = 0
	label.modulate = color
	label.shaded = true
	label.double_sided = false
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	label.alpha_cut = Label3D.ALPHA_CUT_DISABLED
	label.line_spacing = 6.0
	label.transform = Transform3D(turned, at)
	on.add_child(label, true)
	return label


## A place to start from, with its number key. Everything about that obstacle goes under it.
func _station(title: String, key: String, at: Vector3, yaw: float) -> Node3D:
	var marker := Marker3D.new()
	marker.name = title
	marker.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	marker.set_meta("key", key)
	marker.gizmo_extents = 0.5
	_stations.add_child(marker)
	return _group(_room, title)


func _group(under: Node, title: String) -> Node3D:
	var group := Node3D.new()
	group.name = title
	under.add_child(group)
	return group


## Eight corners of an upright block from four spots on the floor: far left, far right, near
## left, near right, where far is towards -z.
func _corners(spots: Array[Vector2], from: float, to: float) -> PackedVector3Array:
	var at := PackedVector3Array()
	for i in 8:
		var spot := spots[(i & 1) + (i >> 2 & 1) * 2]
		at.append(Vector3(spot.x, to if i & 2 else from, spot.y))
	return at


func _flat(s: SmoothShapes, area: Rect2, height: float) -> void:
	s.patch(PackedVector3Array([
		Vector3(area.position.x, height, area.position.y), Vector3(area.end.x, height, area.position.y),
		Vector3(area.end.x, height, area.end.y), Vector3(area.position.x, height, area.end.y)]))


func _piece(under: Node3D, title: String, at: Vector3, yaw: float, build: Callable, slip := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = title
	body.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	if slip > 0.0:
		body.set_meta(LemurHand.SLIP_META, slip)
	var shapes := SmoothShapes.new()
	build.call(shapes)
	for solid: Array in shapes.solids:
		var shape := CollisionShape3D.new()
		shape.name = "Shape"
		shape.shape = solid[0]
		shape.transform = solid[1]
		body.add_child(shape, true)
	under.add_child(body, true)
	_add_look(body, shapes)
	return body


func _add_look(body: Node3D, shapes: SmoothShapes) -> void:
	var look := MeshInstance3D.new()
	look.name = "Look"
	body.add_child(look)
	_pieces.append([body, look, shapes])


func _add_box_shape(body: Node3D, at: Vector3, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	shape.position = at
	body.add_child(shape, true)


# --- Soft shading ---------------------------------------------------------------------------------

## How open the space above a surface is, from 0 (deep in a corner) to 1.
func _openness(at: Vector3, out: Vector3) -> float:
	var side := out.cross(Vector3.RIGHT if absf(out.x) < 0.7 else Vector3.BACK).normalized()
	var frame := Basis(side, out, side.cross(out))
	var space := root.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = LemurBody.WORLD
	ray.from = at + out * 0.025
	var open := 0.0
	for way in _directions:
		ray.to = ray.from + frame * way * REACH
		var hit := space.intersect_ray(ray)
		open += smoothstep(0.0, 1.0, ray.from.distance_to(hit.position) / REACH) if hit else 1.0
	return open / _directions.size()


func _finish_pieces() -> void:
	DirAccess.make_dir_recursive_absolute("res://room/meshes")
	for file in DirAccess.get_files_at("res://room/meshes"):
		DirAccess.remove_absolute("res://room/meshes/" + file)
	var triangles := 0
	for piece in _pieces:
		var body: Node3D = piece[0]
		var shapes: SmoothShapes = piece[2]
		var there := body.global_transform
		for title: StringName in shapes.layers:
			var layer: SmoothShapes.Layer = shapes.layers[title]
			triangles += layer.corners.size() / 3
			# The floor has its own picture for this.
			if title == &"floor":
				continue
			for i in layer.points.size():
				var at := there * layer.points[i]
				var out := there.basis * layer.normals[i]
				if at.y < -0.02:
					continue
				var key := [at.snappedf(0.002), out.snappedf(0.02)]
				if not _seen.has(key):
					_seen[key] = _openness(at, out)
				var shade := 0.42 + 0.58 * float(_seen[key])
				var paint := layer.colors[i]
				layer.colors[i] = Color(paint.r * shade, paint.g * shade, paint.b * shade, paint.a)
		var mesh := shapes.mesh(_material)
		var file := "res://room/meshes/%s.res" % ("%s %s" % [body.get_parent().name, body.name]).to_snake_case().replace(" ", "_").replace(".", "")
		assert(not FileAccess.file_exists(file), "two pieces are called " + file)
		ResourceSaver.save(mesh, file, ResourceSaver.FLAG_COMPRESS)
		piece[1].mesh = load(file)
	print("%d pieces, %d triangles" % [_pieces.size(), triangles])


func _material(title: StringName) -> Material:
	if not _materials.has(title):
		_materials[title] = load("res://room/floor.tres" if title == &"floor" else "res://shared/%s.tres" % title)
	return _materials[title]


## Paints the soft shadows of all obstacles on the floor, as one picture from above.
func _shade_floor(cell: float) -> void:
	var wide := roundi(HALF.x * 2 / cell)
	var high := roundi(HALF.y * 2 / cell)
	var picture := Image.create_empty(wide, high, false, Image.FORMAT_L8)
	var space := root.get_world_3d().direct_space_state
	# Most of the floor has nothing near it. Look at bigger squares first to skip those.
	var block := ceili(0.8 / cell)
	var near := PhysicsShapeQueryParameters3D.new()
	near.shape = BoxShape3D.new()
	near.shape.size = Vector3(block * cell + REACH * 2, REACH, block * cell + REACH * 2)
	near.collision_mask = LemurBody.WORLD
	for z in range(0, high, block):
		for x in range(0, wide, block):
			var middle := Vector3((x + block * 0.5) * cell - HALF.x, REACH / 2 + 0.05, (z + block * 0.5) * cell - HALF.y)
			near.transform = Transform3D(Basis.IDENTITY, middle)
			var empty := space.intersect_shape(near, 1).is_empty()
			for v in range(z, mini(z + block, high)):
				for u in range(x, mini(x + block, wide)):
					var open := 1.0 if empty else _openness(Vector3((u + 0.5) * cell - HALF.x, 0.0, (v + 0.5) * cell - HALF.y), Vector3.UP)
					picture.set_pixel(u, v, Color(0.42 + 0.58 * open, 0, 0))
	picture.save_png("res://room/floor_shade.png")


# --- The player and saving --------------------------------------------------------------------------

func _add_players() -> void:
	# Out of the running game, so nothing in them starts moving while the room is being built.
	root.remove_child(_room)
	var player: LemurBody = load("res://player/player.tscn").instantiate()
	_room.add_child(player)
	var stats := MoveStats.new()
	stats.name = "Stats"
	stats.body = player
	_room.add_child(stats)
	var tuning := Tuning.new()
	tuning.name = "Tuning"
	tuning.body = player
	_room.add_child(tuning)
	var panel := TuningPanel.new()
	panel.name = "TuningPanel"
	panel.tuning = tuning
	panel.player = player
	panel.stats = stats
	_room.add_child(panel)
	var board := TuningBoard.new()
	board.name = "TuningBoard"
	board.tuning = tuning
	board.body = player
	_room.add_child(board)
	_room.set_script(load("res://room/test_room.gd"))


func _save() -> void:
	_own(_room)
	var packed := PackedScene.new()
	var problem := packed.pack(_room)
	if problem == OK:
		problem = ResourceSaver.save(packed, "res://room/test_room.tscn")
	print("saved: ", error_string(problem))


func _own(node: Node) -> void:
	for child in node.get_children():
		child.owner = _room
		if child.scene_file_path.is_empty():
			_own(child)
