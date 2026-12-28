# Style brief: restrained heroic strings and horns

Reference: https://youtu.be/7wthrqu2qPY, about 0:50-3:00. The uploader swapped the soundtrack. The track is uncredited in the video, but it is "The fight will be your own" as uploaded from the Transformers 3 score (https://www.youtube.com/watch?v=yQrBCJpTewc). The audio matches at up to +0.94 correlation, with video time = track time + 10 s, so 0:50-2:50 of the video is 0:40-2:40 of the track. Keep any reference audio out of the repo and don't copy its melody.

The first version of this brief used 3:44-4:54 by mistake. A later listen to that audio heard strings only until about 4:06, then a rock track from about 4:14.

## How the music was found

Dialogue and gunfire hide the cue, so Gemini reported no music in the normal mix, even from the audio file. Taking left minus right cancels most of the centred dialogue and effects. Sustained notes then show on the spectrogram and Gemini hears strings.

## What we know

From the Developer's ears:
- Cellos and violins with brass. Sombre, restrained, melancholic, also heroic.
- The sections take turns and rarely overlap: a cello section, THEN a rising horn section.
- The first Lyria tests were not bad, but need more melancholy in places, more length and less overlay.

Measured on the left-minus-right signal (10 s windows, so approximate):
- Best fit is Bb major / G minor. The music sits on G minor colours.
- The notes follow a roughly 40 s cycle: G-Bb-Eb, then F-Bb-C, then Bb-G-F, then D-A-F#. That last one is a D major chord, the dominant of G minor, and it sets up the next phrase.
- About 10 s per chord, so the harmony moves very slowly.

From two Gemini listens to that signal (treat as a guide):
- Long legato strings with slow swells, no ostinato or pizzicato.
- No piano, harp, timpani or choir heard.
- It heard no clear brass, but anything centred is cancelled by the method. The Developer hears brass, so that wins.

## From the clean track (measured)

- The chord cycle above runs through the whole piece, at about 5 s per chord.
- Quiet until about 0:48, then a jump of about 9 dB. It builds slowly to a peak at about 2:00-2:45, drops about 13 dB at about 2:48, and stays quiet to the end at about 4:40.
- A steady fast pulse of about 148 BPM runs through most of it, so "no ostinato" in the prompt below is wrong for this reference.
- Two Gemini listens agree on: a low sub drone, a slow additive build, violins then horns, low brass and big low percussion near the peak, and a thin ending. They disagree on the fast figure (celesta or piano) and on trumpets, and both got the chords and section timings wrong.

## Chord cycle (traced in 2.5 s steps, approximate)

About 40 s, repeating from about 1:02 to 3:00 of the reference:
- First 20 s: Gm, Eb, Bb, F. The top line falls slowly. This is the sad half.
- Second 20 s: Gm, Eb, Bb, D. The top line jumps back up and holds high. This is the heroic half.
- D major then pulls back up into Gm and the cycle restarts.
- Each half: about 2.5 s on Gm, 7.5 s on Eb, 2.5 s on Bb, 7.5 s on the last chord.

Takes use this outline with a new melody, not the reference's notes.

Check takes by measuring their key as well as by listening. When given the intended chords, Gemini confirmed them on takes that measured as A major and G major. Of the three takes, only restrained_heroic_cycle2.mp3 measured as G minor, and even that one follows the cycle only loosely.

## Generation prompt

Key: G minor. Tempo: 72 BPM, 4/4. Chords, repeating unchanged for the whole piece, 6 beats each: Gm, Eb, Bb, F, Gm, Eb, Bb, D. Instrumental modern orchestral film score, 3 minutes, one long crescendo that collapses. Original melody in long held notes, sinking then rising. A quiet, steady keyboard figure in fast even notes, and a low sub drone, run throughout.
[0:00] Extremely quiet: keyboard figure, drone, faint low strings only.
[0:30] Cellos enter with the melody, sorrowful, still quiet.
[0:50] High violins join, yearning.
[1:05] Soft French horns rise, noble.
[1:20] Full strings, horns, trombones, tuba, big low bass drum on chord changes, cymbal swells, getting very loud.
[1:40] Loudest point, huge and tragic, horns and violins in octaves.
[1:55] Sudden drop to very quiet: brass and drums gone, only cellos and the keyboard figure.
[2:30] Only the keyboard figure, fading to silence by 3:00.
No choir, no vocals, no guitar, no snare, no trumpets. Very large warm hall.
