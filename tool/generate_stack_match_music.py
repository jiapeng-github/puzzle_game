"""Render the original instrumental cue '萌宠小花园' (NumPy required).

Usage: python3 tool/generate_stack_match_music.py /tmp/stack_match_music.wav
Encode on macOS:
  afconvert -f m4af -d aac -b 128000 -q 127 /tmp/stack_match_music.wav \
    assets/audio/music/stack_match_music.m4a

32 bars, 104 BPM, C major. All notes and timbres are synthesized here; no
external recordings or sampled melodies. Circular tails preserve the loop.
"""

import argparse
import math
import wave
from pathlib import Path

import numpy as np


RATE = 44100
BEAT = 60 / 104
FRAMES = round(32 * 4 * BEAT * RATE)
mix = np.zeros((FRAMES, 2), dtype=np.float64)
rng = np.random.default_rng(20261027)


def add(signal, beat, gain, pan=0):
    start = round(beat * BEAT * RATE)
    stereo = signal[:, None] * gain * np.array([
        math.sqrt((1 - pan) / 2), math.sqrt((1 + pan) / 2)
    ])
    indices = (start + np.arange(len(signal))) % FRAMES
    mix[indices] += stereo


def note(midi, beat, duration, gain, voice="marimba", pan=0):
    seconds = duration * BEAT
    t = np.arange(round((seconds + 0.3) * RATE)) / RATE
    f = 440 * 2 ** ((midi - 69) / 12)
    phase = 2 * np.pi * f * t
    attack = 1 - np.exp(-t / 0.006)
    release = np.exp(-np.maximum(t - seconds, 0) / 0.075)
    if voice == "marimba":
        signal = (np.sin(phase) * np.exp(-t / 0.35)
                  + 0.28 * np.sin(4 * phase) * np.exp(-t / 0.065)
                  + 0.05 * np.sin(9.97 * phase) * np.exp(-t / 0.028))
    elif voice == "pluck":
        signal = sum(np.sin(phase * h) / h ** 1.7 * np.exp(-t * (2 + h))
                     for h in range(1, 7))
    elif voice == "pad":
        attack = 1 - np.exp(-t / 0.15)
        signal = (np.sin(phase) + 0.12 * np.sin(2 * phase)) * np.exp(-t / 2.0)
    else:
        signal = (np.sin(phase) + 0.18 * np.sin(2 * phase)) * np.exp(-t / 0.24)
    add(signal * attack * release, beat, gain, pan)


# Cmaj7, G6, Am7, Em7, Fmaj7, C/E, Dm7, G6.
chords = [
    (36, [60, 64, 67, 71]), (43, [59, 62, 67, 69]),
    (45, [60, 64, 67, 69]), (40, [59, 62, 64, 67]),
    (41, [60, 64, 65, 69]), (40, [60, 64, 67, 72]),
    (38, [60, 62, 65, 69]), (43, [59, 62, 67, 69]),
]
# Original question/answer phrases. Tuples are beat offset, MIDI note, length.
phrases = [
    [(0, 76, .5), (.75, 79, .5), (1.5, 81, .5), (2.5, 79, 1)],
    [(.25, 74, .5), (1, 71, .5), (2, 74, .5), (2.75, 79, .75)],
    [(0, 76, .5), (.75, 72, .5), (1.5, 76, .5), (2.5, 81, 1)],
    [(.5, 79, .5), (1.25, 76, .75), (2.5, 74, 1)],
    [(0, 77, .5), (.75, 81, .5), (1.5, 79, .5), (2.5, 76, 1)],
    [(.25, 76, .5), (1, 79, .5), (2, 72, 1)],
    [(0, 74, .5), (.75, 77, .5), (1.5, 81, .5), (2.5, 77, .75)],
    [(.25, 74, .5), (1, 71, .5), (2, 74, .5), (3, 71, .5)],
]

for bar in range(32):
    root, chord = chords[bar % 8]
    base = bar * 4
    section = bar // 8
    # Gentle broken chords instead of dense, sustained harmony.
    for offset, index in [(0.5, 0), (1.5, 2), (2.5, 1), (3.5, 3)]:
        note(chord[index], base + offset, .7, .105, "pluck", -.35)
    note(root, base, 1.1, .19, "bass", -.05)
    note(root + 7, base + 2, .85, .125, "bass", -.05)
    if section in (1, 3):
        for pitch in chord[:3]:
            note(pitch - 12, base + .08, 3.6, .021, "pad", .25)
    for offset, pitch, duration in phrases[bar % 8]:
        # Middle section answers in a lower register; a few rests add air.
        if section == 2 and offset == .75:
            continue
        pitch += -12 if section == 2 else 0
        note(pitch, base + offset, duration, .205 if section != 2 else .18,
             pan=.18)
    if section == 1 and bar % 2 == 0:
        note(chord[2] + 12, base + 3.5, .35, .06, pan=.4)
    # Very soft shakers and a muted wooden rim, leaving room for game effects.
    for step in range(8):
        t = np.arange(round(.065 * RATE)) / RATE
        noise = rng.normal(0, 1, len(t))
        high = np.concatenate(([0], np.diff(noise)))
        envelope = (1 - np.exp(-t / .002)) * np.exp(-t / .013)
        add(high * envelope, base + step * .5, .007 if step % 2 else .004, .5)
    for offset in [1, 3]:
        t = np.arange(round(.09 * RATE)) / RATE
        rim = (np.sin(2 * np.pi * 510 * t) + .3 * np.sin(2 * np.pi * 830 * t))
        rim *= (1 - np.exp(-t / .002)) * np.exp(-t / .015)
        add(rim, base + offset, .025, -.4)

# Short stereo room, with wrapped rather than truncated reverb tails.
dry = mix.copy()
for seconds, gain in [(.083, .12), (.137, .075), (.211, .035)]:
    mix += np.roll(dry[:, ::-1], round(seconds * RATE), axis=0) * gain
rms = float(np.sqrt(np.mean(mix ** 2)))
mix *= min(.105 / rms, .68 / float(np.max(np.abs(mix))))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    pcm = np.rint(mix * 32767).astype("<i2")
    with wave.open(str(args.output), "wb") as output:
        output.setnchannels(2)
        output.setsampwidth(2)
        output.setframerate(RATE)
        output.writeframes(pcm.tobytes())
    print(f"{FRAMES / RATE:.3f}s, stereo {RATE}Hz, peak {np.max(np.abs(mix)):.4f}, "
          f"RMS {20 * np.log10(np.sqrt(np.mean(mix ** 2))):.1f} dBFS")


if __name__ == "__main__":
    main()
