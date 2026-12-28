# OFFICES corridor: rearrangement (awaiting the Developer's approval)

The look: `offices_before_after.png` (whole room), `offices_after.png`, per window `offices_w00..w02.png` (2x).
Status: dressed picture made (`tools/hub3d/dress.py` up to `look`); **not finished**: the room still builds from the
undressed picture until the Developer approves (then `dress.py finish` and a rebuild).

## GPT's decorating plan (gpt-room, 2026-10-17), and what was built

The story: pilots waiting outside the C.O.'s office to be called in.

| GPT's placement | built | note |
|---|---|---|
| C.O. waiting scene: move the red bench to the east wall, turned N-S; jacket, two helmets, duffel, mug | the bench **stays** (its two seats are gameplay: moving it would move the seats); the kit is dumped beside it instead (`waiting_kit`: duffel, two helmets, gloves) and a mug and cap on its end (`bench_mug`); the east-wall waiting spot is a folding chair with a flight jacket, newspaper and coffee (`waiting_chair`) | no seat moves |
| warm reading light by the bench | `floor_lamp`: a scrounged standing lamp with a taped shade, warm glow, by the east wall | |
| water-and-rations stop in the SW | the water cooler moved to the SW corner by the LOUNGE door; `ration_crate`: enamel cups, thermos, wrappers, a crate of spare bottles | |
| operations board on the west wall | not built: the board is a free-standing painted prop (turning it would show its flatness); it stays | |
| personal-effects footlocker: mail, gloves, a half-written letter, manual, radio + cable | `footlocker_mail` in the east waiting spot | |
| plant beside the waiting area | kept where it is (not interactive) | |
| (added) | `runner`: a worn oxblood runner down the middle in front of the doors, breaking up the empty floor (flat: no collision) | |

Walkways: the LOUNGE door to all three north doors stays open (the middle of the room, y 400-700, is clear but for the
flat runner). Nothing interactive on the south wall.
