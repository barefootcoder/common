# Avalir subwoofer: turning bass down independently of volume

**2026-08-20 → 2026-08-30. RESOLVED** (hardware bass control found and used).

## The complaint

Household members could feel the bass through the structure even when the music
itself was inaudible to them. The ask was to cut bass **independently of
volume**, and the open question was which layer owned that knob: Clementine,
ALSA, the volume applet, or something else.

Answer: none of those. It is on the speakers' own wireless control dial, which
had dead batteries and looked like inert junk.

## The hardware

Avalir's speakers are a **Logitech Z407** 2.1 Bluetooth set (the "logi" wordmark
on the sub is Logitech's post-2015 brand mark, not a different company):

- Model `SR0191`, P/N `880-000888`, S/N `2320GG00QUH8`
- FCC ID `JNZSR0191`
- Label is on the back panel of the subwoofer, above the jacks
- Rear jacks: USB, AUX (3.5mm), R, L
- Currently driven **analog**, from Avalir's headphone jack into AUX

## Avalir's audio path (verified 2026-08-20)

- Sound server is **PulseAudio 15.99.1**. `pipewire` is also running but is NOT
  the server: do not go looking for a PipeWire/WirePlumber config to change.
- Sink: `alsa_output.pci-0000_04_00.6.analog-stereo`, active port
  **`analog-output-headphones`**, channel map `front-left,front-right`.
- Codec is an `ALC269VC` on `snd_hda_intel`.

## Dead ends, so nobody re-walks them

- **ALSA has no tone control here.** `amixer controls` on both cards returns
  zero hits for bass/treble/tone/LFE. The codec exposes only Master, Headphone,
  PCM, the mic/capture controls, Auto-Mute and Loopback Mixing. There is no
  bass knob to find at the ALSA layer.
- **The volume applet is just sink volume**, one layer above the same thing. No
  tonal control.
- **There is no subwoofer channel to attenuate.** The stream is plain 2-channel
  stereo; the sub derives its own bass from that signal with an internal
  crossover. So per-channel LFE trimming is not an option even in principle:
  any software fix has to be an EQ/low-shelf cut on the stereo stream.

## The fix: the Z407 wireless control dial

The Z407's bass control lives on its wireless puck, not on the subwoofer
cabinet and not on any cable. There is **no wired control pod** on this model
(an earlier set in the house had a silver wired puck, which is what caused the
confusion).

- **Bass adjust: long-press the dial 2 seconds to enter bass mode, then rotate.**
  It reverts to volume mode after 15 seconds idle.
- Rotate (normal) = volume; single press = play/pause/mute; double = next
  track; triple = previous.

### Dial gotchas that cost time here

- **It takes 2x AAA batteries and is NOT rechargeable.** There is no charging
  port, so searching for one is wasted effort. The battery cover is on the back
  and opens by **pressing and sliding down** (not obvious; it does not pry).
- Dead batteries present as: no LED at all (the thin strip that looks like it
  should light up stays dark), and no effect on sound from any amount of
  twiddling. That is exactly what a flat dial looks like, so do not conclude
  the puck belongs to some other device.
- LED states once alive: **solid purple = connected via 3.5mm** (Avalir's case),
  solid blue = Bluetooth, solid white = USB, blinking blue = connecting/pairing,
  blinking red = low battery.
- If fresh batteries do not auto-reconnect, re-pair by long-pressing the
  **wired-input button and the Bluetooth button together for 8 seconds**. Two
  blue blinks then solid, plus a confirmation tone.

## Software fallbacks, if the hardware dial ever bottoms out

1. **Clementine's built-in equalizer** (Tools → Equalizer). Present and, as of
   this investigation, `enabled=false` in `~/.config/Clementine/Clementine.conf`
   under `[Equalizer]`. Clementine 1.4.0-rc1 uses GStreamer `equalizer-nbands`,
   so the sliders are the real GStreamer band centers: **29, 59, 119, 237, 474,
   947, 1889, 3770, 7523, 15011 Hz**, each **-24 to +12 dB**. Cut 29 and 59 Hz
   for the felt-not-heard range. Affects Clementine's output only.
2. **System-wide** (would also catch browser audio and the NoMachine stream that
   carries Haven's sound to these speakers): the `pulseaudio-equalizer` package
   is available at 15.99.1, matching the running server. Not installed, and not
   recommended casually: it is a fussy, semi-abandoned package that inserts a
   sink you must then select as default, and Avalir already has NoMachine's
   `nx_voice_out` / `nx_remapped_out` null-and-remap sinks in the graph.

## Physical isolation (the other half of the problem)

"Can't hear it but can feel it" is the signature of **structure-borne**
transmission: cabinet → floor → joists → rest of house. A level cut helps, but
decoupling attacks that path directly. Note the split, because it bounds what
any fix can do:

- **Structure-borne** is what isolation fixes.
- **Airborne** (the sub pressurizing the room, which drives the walls) is not
  fixable by isolation at all. At 30 – 60 Hz the wavelength is 18 – 37 feet and it
  passes through walls readily. Only reducing output or moving the sub helps.

**Why commercial anti-vibration pads are the wrong buy here.** Isolation is a
mass-spring low-pass filter, and it only works if the spring actually
compresses: resonant frequency ≈ 3.13/√(static deflection in inches), with real
isolation above roughly 1.4x that. A quarter inch of squish gives ~6 Hz, which
isolates everything above ~9 Hz. But the Z407 sub weighs only about 6 – 8 lbs,
while washing-machine pads are engineered for a 150 – 200 lb appliance: under 7
lbs a dense rubber pad barely deflects, so it buys nearly nothing. **The fix for
a light sub is to add mass**, not to buy a stiffer pad.

Cheap builds, best first:

1. **Concrete paver (12x12, ~$2 – 4, ~18 lbs) on soft open-cell foam** (old couch
   cushion, memory-foam bath mat, upholstery foam offcut). Sub on the paver.
   The added mass makes the foam actually deflect. Soft open-cell, not dense
   closed-cell.
2. **Bicycle inner tube**, barely inflated, under a rigid platform. An air
   spring gets a very low resonant frequency.
3. **Four squash balls** between two boards.
4. **Gel shoe insoles** as the cheap stand-in for Sorbothane.

Also free and often bigger than any of the above: **placement**. A sub in a
corner picks up +6 to +12 dB of boundary reinforcement versus one out in the
open, and any contact with a wall or desk leg is a direct structural path.

## Current state

Bass turned down a notch on the dial, and the sub is sitting on a **cardboard
box** as an interim riser. That box is doubling as a free diagnostic: cardboard
is a crushable, lossy spring, so if raising the sub audibly helps, the path is
structure-borne and the paver-and-foam build is worth doing. If it makes no
difference, the remaining problem is airborne and only level cuts or relocation
will touch it. The box is not a long-term answer (unstable, and it will
compress permanently)—follow-up captured in `TODO.md`.
