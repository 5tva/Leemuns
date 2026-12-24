# Leemuns lemur, polished

- `lemur.tscn` is the lemur. Drop it in a scene. Set **Fur Color** and **Marking Color** in the Inspector.
- `viewer.tscn` shows him moving: look around, wave, reach high, wide and across, hop, shake. Press Play, drag to spin, scroll to zoom.
- `lemur.gd`: `reach("Left", transform)` puts a hand somewhere and the shoulder, elbow and wrist follow. `turn("Head", angles)` turns a joint. If you turn arm joints by hand with `turn`, call `settle("Left")` afterwards.
- `lemur_life.gd`: the small movements. `amount` sets how strong they are (0 is off). Turn `move_tail` off while a tail ability is using the tail, and `move_head` off if his head must point exactly where the player looks.
- `moves.gd` is only the demo routine for the viewer.
- `source/` holds the scripts that made him from the approved model: `python3 polish.py lemur_approved.glb ../lemur.glb`. `LONGER` near the top sets the arm length (1.15 is 15% longer).

Joint names are the same as before, plus helper joints (`LeftShoulder`, `LeftElbowBlend` and so on). His arms are 15% longer, so he stands 8 cm taller.
