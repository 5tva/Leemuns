# Leemuns movement test room: where it stands (2026-12-23)

To play: double-click "Play the room.command", or open `project.godot` in Godot 4.8 and press Play. The room is `room/test_room.tscn`.

## Works
- Hand movement (`player/`), measured against Gorilla Tag's published code. Every number is an
  `@export` on the player (`player/lemur_body.gd`).
- The owner's wall rule (replaces unlimited climbing): a still hand sticks to a wall, moving it knocks you
  off. The best of 240 ways to climb gets 1.3 m up a flat wall. Wall running goes about 7 m.
  On the keyboard: run at the blue wall at an angle, press Space about 1 m before it and keep steering
  along it. That mostly goes 11 to 13 m, but sometimes only 4 m: after the first push the next hand
  can miss the wall. Worth smoothing out once the owner is happy with the numbers.
  Trunks (squeeze) and two close walls (bounce) stay climbable: the owner said "yep keep that".
- Room with 12 stations, made by `tools/build_room.gd`. Change the room there, not in the scene:
  `Godot --headless --path . -s tools/build_room.gd -- quick`
- Tail ability (`tail_grab/`, copied from "Tail grab") on the player as the node `TailGrab`.
- Settings while playing: Tab opens a panel with sliders, ready-made sets, a favorite and an
  on/off switch for each ability. A new ability with `enabled` (and `DIALS`) shows up by itself.

## The settings board in the headset (v0.3.0)
`tuning/tuning_board.gd` is the wooden board and the pointing, `tuning/board_pages.gd` what is on it. Y on the
left hand brings it or puts it away; point with either hand and pull the trigger. Same settings as the Mac
panel, through `tuning/tuning.gd`, plus Undo. It takes no part in the physics. The numbers are saved on the
headset. The owner reads them to us from the page "My numbers" (red = changed); the owner said no code or other system.

## The owner's own numbers: `my_movement.cfg`
The owner tunes the movement in the panel, and we then make those numbers the game's defaults.
- Every change is saved right away in `my_movement.cfg` in this folder, and used again next time.
  `[now]` is what the owner plays with, `[favorite]` is what the owner saved with "Save favorite",
  `[abilities]` says which abilities are on. Names with a dot belong to an ability (`TailGrab.reach`).
- To make them the defaults: copy the values from `[now]` (or `[favorite]`, ask the owner) to the
  `@export` lines in `player/lemur_body.gd` and `tail_grab/tail_grab.gd`.
- Way back: the button "Leemuns" (all original numbers), "Reset" next to one number, or delete the file.
- Tests never read or change that file.

## Checks (silent, no window, one at a time)
- `Godot --headless --audio-driver Dummy --fixed-fps 90 --path . -s tests/check_room.gd`: a test player
  goes round the obstacles and is thrown at the outer walls. All pass on 2026-12-24. It does not try
  the stumps behind the steps, the gaps under 2 m (he leaps too far for those) and the steep walls.
- `... -s tests/check_tail.gd` (the tail bars) and `... res://tests/check_settings.tscn` (the panel).
- The lemur's fidgeting is random, so the last tail bar and the thinnest trunk are missed now and then.
  To compare two versions, put a fixed seed in `lemur_life.gd` in a copy: then runs are identical.
- `tests/measure_movement.gd` and `tests/measure_walls.gd` give the numbers for headset hands.

## Quest build
`quest/build_quest.sh 0.4.0` makes `quest/build/Leemuns-0.4.0.apk` in about five minutes, in a
temporary copy of this project. The number has to go up every time. The headset plugin (Godot OpenXR
Vendors 5.2.1) is kept in `quest/addons`, so it doesn't slow the Mac version down.
Released on github.com/5tva/Leemuns: v0.2.0 and v0.3.0 (2026-12-24). Attach only the apk: the repository is public.

## Left to do
1. When the owner says the numbers are right: make them the defaults (see above).
2. Polish the movement once those numbers are in.
3. Hear from the owner how the Quest version feels, and whether the settings board reads and points well there.
   It was only tried with pretend hands: aiming, the trigger and text size are not yet seen in a headset.

## Rules from the owner
- Tests run silent and in the background: no windows, nothing opened on the screen unasked.
- One Godot at a time (8 GB of memory). Smooth shapes, no floating text, nobody can escape.
