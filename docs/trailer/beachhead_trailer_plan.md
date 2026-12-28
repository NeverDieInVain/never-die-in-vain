# BEACHHEAD trailer: plan (draft for the Developer)

**Music:** music-inbox/Fighting for Those we Love.mp3, from 0:00 to 2:50. The track stays loud until 2:48 and then drops hard (not a fade), so the trailer fades it out over 2:46-2:52 and ends on black.
**Format:** in-game action from a third-person camera. When a pilot speaks, a GPT cockpit close-up of their face fades in over the top-right of the screen while the action keeps running underneath, then fades out again.
**Where:** zone hive_naval (the BEACHHEAD mission): the carrier, the beach, the drift mouth.
**Built on:** the existing cutscene system (data/cutscenes/trailer_beachhead.json), so you can scrub it in the viewer and leave notes with N.

## Cast (assumed, please check)

- **Ace** (Froge "Ace" Ribbit) flies the squad's fourth seat, ZERO-4. The voice is "Ace (Designed)".
- **The best girls:** Kagari (ZERO-1), Tsukikage (ZERO-2) and Hayabusa (ZERO-3), plus Captain Kurenai on comms.
- **The girls from the intro:** the cadets Shirasagi, Kogarashi, Ibuki and Shigure, flying their own TSFs in the assault (Lt. Yashiro too, if wanted).
- **TSA pilots:** men in standard flight suits, flying the A-6 Wadatsumi and the A-10, holding the beach.

## The track's shape (measured loudness)

| Time | Music | Trailer |
|---|---|---|
| 0:00-0:48 | quiet intro | the calm before |
| 0:48-1:28 | first rise | the landing |
| 1:30-2:08 | bigger, pulsing | holding the line, and the cost of it |
| **2:09-2:48** | **the heroic swell** | **Ace goes berserk** |
| 2:48-2:52 | drop | the final image, then the title |

## Beat sheet

1. **0:00-0:20 Dawn on the carrier.** Slow pans along the TSFs on deck, sea mist, the hive mountain on the horizon. A single title card: *1998. The hive coast.*
2. **0:20-0:48 Faces.** Each girl in her cockpit, quiet and nervous. These are the first emotional lines to Ace, e.g. Kagari: "Whatever happens down there, Ace, you stay on my wing." Tsukikage, softly: "I'm glad it's you flying with us." The cadets too: Shigure, barely a whisper: "I-I'll be fine. I've got my notes." Ibuki: "Eat something when we're back, all right? Promise me." Ace answers coolly and smugly.
3. **0:48-1:10 The assault goes in.** The music lifts and the TSFs boost off the deck in NOE, low over the waves, with the fleet's shells going over them. Laser fire lights the clouds. Ahead, the Fort-class already stand inland along the beach front (the mission's own FORTS_FRONT). The A-6s waddle up out of the surf onto the sand.
4. **1:10-1:30 Hitting the beach.** The girls land among the BETA: Hayabusa with a rifle at full auto, Kagari cutting down a Grappler, Kogarashi pushing her jump units flat out, Shirasagi firing calmly and precisely. Lines spoken over the gunfire: "They just keep coming!", Hayabusa: "Ace! Left, LEFT!"
5. **1:30-2:08 Hopeless odds.** The TSA pilots hold the beachhead: an A-10's rotaries roaring at the tide, an A-6 pilot ("Wadatsumi Two, holding. We're not moving.") going under the wave. Emotional lines to Ace build up: Kurenai: "Zero wing, there's no backup coming." Then Kurenai, quieter, the stern voice cracking for once: "I've buried too many of you. Every one of them sat in my simulator, and I sent every one of them out here. Not you, Ace. Not today. Come back to me, all of you." Kagari, wounded: "Ace... they need someone to stop it." A Fort-class inland wakes and strides down onto the beachhead, through the fleet's shells. A beat of near-silence on Ace's face.
6. **2:09-2:48 BERSERK.** On the swell: Ace charges inland, rifle and sword, the camera never still. Orbiting chase shots, quick boosts, cut after cut, Grapplers and Destroyers falling around him. He takes the Fort-class's legs with the sword and empties his rifle into the body. Speedlines and impact frames on the biggest hits, and the girls' faces cheering him on.
7. **2:48-2:52 The end.** The Fort falls in slow motion and Ace lands in front of it. Fade to black, then the game title and the fan-game disclaimer.

## What has to be built

1. **Cockpit face insets:** a new `face` event, a picture with a soft faded edge in the top-right, a slow push-in, and a mouth flap from a talk frame.
2. **GPT cockpit portraits** for Kagari, Tsukikage, Hayabusa, Kurenai, Shirasagi, Kogarashi, Ibuki, Shigure, Ace and two TSA pilots, each with a calm and a combat version. No headsets.
3. **Fort-class as a cutscene actor:** it walks, its legs are cut, it dies.
4. **A-6 and A-10 as cutscene actors**, with the A-10's rotaries firing.
5. **The music track and voice lines as cutscene audio.** The script follows the voice script process: a full script, a GPT human-speech pass, and one take per voice.
6. **A video export:** frames rendered at 30 fps and muxed with the music into an .mp4 (deliverables/trailer/). The same file also plays in the viewer as a standalone cutscene.
