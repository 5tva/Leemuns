class_name TailSwing
extends RefCounted
## The swing itself: a weight on the end of a springy tail. There are no scene nodes in here, so the
## tests can run it on its own.
##
## Made to be easy on the stomach in a headset. The view is never turned, only carried along. The
## catch is soft instead of a hard stop, he never loops over the bar, and very fast arrivals are
## slowed down over a moment instead of all at once.

## How firmly the tail holds him at length. Higher is stiffer.
const STIFF := 17.0
## The hardest the tail may pull, in m/s². This is what keeps a catch soft.
const HARDEST := 80.0
## How fast the tail pulls him in after catching a bar at full stretch, or lets him down again, in m/s,
## and how quickly it gets to that speed and stops again, in m/s². Gently, so he never feels a jerk.
const PULL_IN := 1.5
const PULL_EASE := 10.0
## When he gets closer to the bar in a high swing, the tail takes up the slack, all but this much. So he
## never drops and gets jerked. It gets no shorter than the second number.
const SLACK := 0.06
const SHORTEST := 0.6
## The hardest it slows him down when he comes closer to the bar, in m/s².
const EASE := 12.0
## The swing slows down from here (degrees from hanging straight down)...
const HIGH := 45.0
## ...and always ends before this.
const HIGHEST := 80.0

## Where he hangs at rest, below the bar.
var hang := 0.9
## The tail can't hold him further away than this, unless he caught the bar from further out.
const LONGEST := 1.27
var longest := LONGEST
var gravity := 9.8
## Faster than this, the tail slows him down.
var top_speed := 5.5
## How much speed is lost to the air each second.
var drag := 0.13
## How much sideways speed along the bar is lost each second.
var drag_along := 1.4
## Small swings lose this much more when nobody pushes, so he comes to rest instead of rocking on.
var calm := 1.8
## The way the bar runs.
var bar_way := Vector3.RIGHT

var speed := Vector3.ZERO
## How hard the tail is pulling right now, in m/s².
var pull := 0.0

var _rope := 0.9
var _rope_speed := 0.0
var _tight := false  # has the tail had to pull since he caught this bar?


## Start holding, at this place measured from the bar.
func catch_at(place: Vector3, arriving: Vector3) -> void:
	speed = arriving
	pull = 0.0
	longest = maxf(LONGEST, place.length())
	_rope = clampf(place.length(), hang, longest)
	_rope_speed = 0.0
	_tight = false


## Move on by one step. `place` is where he is, measured from the bar; `push` is an extra push in m/s².
func step(place: Vector3, push: Vector3, delta: float) -> Vector3:
	var steps := maxi(1, ceili(delta / 0.004))
	var h := delta / steps
	var firm := STIFF * STIFF
	for i in steps:
		var far := maxf(place.length(), 0.01)
		var out := place / far
		var change := Vector3.DOWN * gravity + push
		_rope_speed = move_toward(_rope_speed, clampf((hang - _rope) * 8.0, -PULL_IN, PULL_IN), PULL_EASE * h)
		_rope += _rope_speed * h
		if _tight and _rope > maxf(far + SLACK, SHORTEST):
			_rope = maxf(far + SLACK, SHORTEST)
			_rope_speed = minf(_rope_speed, 0.0)
		var free := _rope - gravity / firm

		# The tail only pulls, it never pushes him away. It just slows him down on his way in.
		pull = 0.0
		if far > free:
			pull = clampf((far - free) * firm + (speed.dot(out) - _rope_speed) * 2.0 * STIFF, 0.0, HARDEST)
			change -= out * pull
			_tight = _tight or pull > gravity
		if _tight and pull <= 0.0:
			change += out * clampf(-speed.dot(out) * 10.0, 0.0, EASE)

		# Swinging up high: slow down just enough to stop before the highest point.
		var round_speed := speed - out * speed.dot(out)
		var fast := round_speed.length()
		if fast > 0.05 and out.y > -cos(deg_to_rad(HIGH)):
			var way := round_speed / fast
			if way.y > 0.0:
				var height := acos(clampf(-out.y, -1.0, 1.0))
				var room := maxf(deg_to_rad(HIGHEST) - height, 0.02)
				var needed := fast * fast / (2.0 * far * room) - gravity * sin(minf(height, PI * 0.5))
				change -= way * clampf(needed, 0.0, 45.0) * smoothstep(6.0, 11.0, needed)

		speed += change * h
		var at_bottom := speed_below(place)
		var idle := calm * (1.0 - smoothstep(0.5, 2.0, at_bottom)) * (1.0 - minf(push.length(), 1.0))
		speed *= 1.0 - (drag + idle) * h
		speed -= bar_way * speed.dot(bar_way) * minf(drag_along * h, 1.0)
		var quick := speed.length()
		if quick > top_speed:
			speed *= 1.0 - (quick - top_speed) / quick * minf(7.0 * h, 1.0)
		place += speed * h

		# The tail is only so long.
		far = place.length()
		if far > longest:
			out = place / far
			place = out * longest
			speed -= out * maxf(speed.dot(out), 0.0)
	return place


## How fast he will be when he comes past right below the bar. This says how big the swing is.
func speed_below(place: Vector3) -> float:
	return sqrt(speed.length_squared() + 2.0 * gravity * maxf(place.length() + place.y, 0.0))


## How far he is swung up, in degrees from hanging straight down.
static func height_of(place: Vector3) -> float:
	return rad_to_deg(acos(clampf(-place.normalized().y, -1.0, 1.0)))
