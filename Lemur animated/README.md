# Leemuns lemur

- `lemur.tscn` is the lemur. Drop it in a scene. Set **Fur Color** and **Marking Color** in the Inspector.
- `viewer.tscn` shows him moving. Press Play, drag to spin, scroll to zoom.
- `lemur.gd`: `reach("Left", transform)` puts a hand somewhere and the arm follows. `turn("Head", angles)` turns a joint.
- `lemur_life.gd`: blinking, glances, ear twitches, breathing, tail sway, and the ears, tongue and tail reacting to movement. `amount` sets how strong it is; turn `move_tail` off while a tail ability is using the tail.
- `moves.gd` is only the demo routine for the viewer.

`source/` holds the scripts that made him. To rebuild `lemur.glb` with his joints: `python source/rig.py source/lemur_v3.glb lemur.glb` (needs numpy, scipy and scikit-image).
