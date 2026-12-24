# The tail grab is ready to join the room

Hold a button near a bar: his tail reaches out and wraps round it, he hangs with both hands free,
swings, and flies on with the speed of the swing when you let go.

| | Mac or PC | Quest |
|---|---|---|
| Grab, and let go | hold E, let go of E | hold B on the right hand, let go of B |
| Build up a swing | hold W (or A, S, D) | swing your arms along with it |

Holding the button early is fine: the tail takes the first bar that comes close enough.

## Joining it

1. Copy the folder `tail_grab` into the room's project, so it becomes `res://tail_grab/`.
2. Put one node right under the player in `player/player.tscn`, and keep the name `TailGrab`:

   ```
   [ext_resource type="Script" path="res://tail_grab/tail_grab.gd" id="tail_grab"]

   [node name="TailGrab" type="Node" parent="."]
   script = ExtResource("tail_grab")
   ```

3. Let Godot import once (`Godot --headless --path . --import`), so it knows the new class names.
4. Copy `for_the_room/check_tail.gd` into `tests/` and run it:

   ```
   Godot --headless --audio-driver Dummy --path . --fixed-fps 90 --script res://tests/check_tail.gd
   ```

Nothing else has to change. The board finds `enabled`, `display_name` and `DIALS` by itself, so the
on/off switch and six dials appear on their own. It is on to begin with. Turning it off while he
hangs lets go of the bar.

## What it uses from the player

`velocity`, `movement_enabled`, `gravity`, `launch()`, `ticked`, `placed` and `lemur`, just as they are
now in `LemurBody`. While the tail holds a bar it switches `movement_enabled` off, moves the body itself
and takes over the tail from `LemurLife` (`move_tail`). It gives everything back when he lets go, is put
somewhere else, the bar disappears, or the node is removed.

## Bars

- `StaticBody3D` in the group `tail_grabbable`, with a cylinder or capsule shape, long side along local Y.
- Radius 0.03 to 0.08 m looks best, 0.12 m is the most. Slopes up to 45 degrees. No upright poles.
- A bar can be grabbed from 1.2 m away, measured from the start of his tail. That is 0.49 m below his eyes.
- He hangs 0.9 m below it, with his eyes 0.4 m below it. Keep 1.5 m free below, in front and behind.

How far apart, measured with the room's own player and the usual settings, letting go every 5 degrees
from 5 to 60. Degrees are how far up the swing he lets go:

| Gap | On the very first swing | After one full swing |
|---|---|---|
| 2.2 m | 20 to 50 degrees | 20 to 45 degrees |
| 3.0 m | not yet | 20 to 45 degrees |
| 3.5 m | not yet | 20 to 45 degrees |

## Worth changing in the room

- **Practice bar: 1.45 m or a bit lower, instead of 1.5 m.** Standing on the ground, the player on a Mac
  just can't reach 1.5 m and has to hop first. At 1.45, 1.40 and 1.35 m, holding E is enough.
- **Say the button on the sign**, for example: "Hold E, or B on your right hand. Let go to fly on."
- In a headset, `PcControls._physics_process` still runs once before the node is gone, while `arms` is
  empty. That gives one script error at the start.

## What was checked

All of this ran on the version that is in this folder now:

- `tests/check.gd` here: 59 checks, all pass. Catching at full speed, walls, thick and steep bars, moving
  bars, bars that vanish, turning round while hanging, long high swings without jerks, the switch, a
  pretend headset.
- In a copy of the room from 23 December: he runs and jumps from the start pad to the first bar, gets along
  all six bars in about 5 seconds and lands on the landing pad. With the room's own headset controls and
  pretend controllers, B grabs and lets go, and swinging the arms builds up the swing, at 72, 90 and 120
  frames a second.

## Not checked yet, or not perfect

- **A real headset.**
- **The on/off switch on the room's board.** My copy of the room had no `Tuning` node yet, so
  `check_tail.gd` said FAIL on that one line. It should say ok once the board is in.
- Along the row, the pretend player lets go at 25 degrees. In two other tries, at 28 and 32 degrees, he
  missed one of the last two bars.
- Turning the head very fast (from about 165 degrees a second) at the top of a swing, the tail can cross
  his view for about a tenth of a second.
- The cost, less than 0.1 ms a frame on the Mac and 50 ms once at the start, was measured before the last
  changes.

`try_room.tscn` is a small room to try the tail on its own.
