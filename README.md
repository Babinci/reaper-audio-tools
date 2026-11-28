# reaper-audio-tools

REAPER scripts for making music on Linux, installable and auto-updating through [ReaPack](https://reapack.com).
The first package is for the **Novation Launchkey Mini MK4 37**.

## Install

1. Install ReaPack, then in REAPER go to **Extensions → ReaPack → Import repositories…** and paste:
   ```
   https://github.com/Babinci/reaper-audio-tools/raw/main/index.xml
   ```
2. Go to **Extensions → ReaPack → Browse packages**, then install **Launchkey Mini MK4 37: controller scripts**.

## Launchkey Mini MK4 37

Four actions appear in the Action List:

| Action | What it does |
|---|---|
| `Launchkey MK4 - Show Custom 1 macro names` | Shows on the keyboard's display which FX parameters the 8 knobs are MIDI-learned to on the selected track. Turning a knob shows the parameter name and its value. Read-only: it never changes your project, your MIDI learns or the device's presets. |
| `Launchkey MK4 - Pad actions` | Factory **Pad Custom 3**, bottom-row pad 5 (CC 40, channel 1): inserts a SliceLab track from the bundled template. |
| `Launchkey MK4 - Pad actions channel 10` | The same factory pad mode when the pads send on channel 10. See the table below. |
| `Launchkey MK4 - Start listeners` | Starts the three listeners above once; any already running are left alone. |

**Knobs:** use the factory **Encoder Custom 1, page 1** (CC 21–28, channel 1). MIDI-learn any FX parameter to a knob as
usual (absolute mode). The display then names it.
- `MODE?` means the learn is not in absolute mode.
- `FOCUS?` means it only works when the FX window has focus.
- `MULTI` means two parameters share one knob.

**Pads on channel 10** (factory Pad Custom 3):

| CC | Action |
|---|---|
| 36 / 37 | previous / next **marker** (regions are skipped; never seeks while recording) |
| 39 | stop; press again while stopped to go to the project start |
| 40 | insert a SliceLab track |
| 44 / 45 | previous / next track (not while recording) |
| 49 | metronome on/off |
| 50 | undo |

`Launchkey MK4 - Action pads.ReaperKeyMap` maps the same stop, metronome and undo actions for channel 1. Import it with
**Actions → Key Map… → Import** if you want those.

**Start with REAPER:** add this line to `Scripts/__startup.lua` in your REAPER resource folder:
```lua
dofile(reaper.GetResourcePath() .. '/Scripts/reaper-audio-tools/Launchkey MK4/Launchkey MK4 - Start listeners.lua')
```

**Track templates:** these are bundled next to the scripts. Copy them into `TrackTemplates/` to use them from the
Insert menu.
- `Launchkey - ReaSynth` is a sound check.
- `Launchkey - SliceLab` and `Launchkey - SliceLab Pad 1` use [SliceLab](https://github.com/Babinci/slicelab), a free
  Linux VST3 sampler. Pad 1 comes with knobs 1–8 learned to its gain, pan, pitch, time, cutoff, resonance, attack and
  release.

### Requirements and limits

- The display needs `aplaymidi` (package `alsa-utils`), so the display part is **Linux only**. The pads and knobs work
  wherever REAPER runs.
- If your display port name isn't `Launchkey Mini MK4 37:1` (check with `aplaymidi -l`), set `LAUNCHKEY_DISPLAY_PORT`.
- Only the 37-key model's port name is matched. The 25-key model probably works if you change the name in `lib/`
  (untested).
- Knob mappings are per selected track and use soft takeover: a knob takes control once it crosses the current
  value.
- Tested on one keyboard with REAPER 7.84 on Linux.
  - Checked on the hardware: knob 1 (display included), the stop pad and the metronome pad.
  - Checked in a test REAPER only: knobs 2–8 and the marker, track, SliceLab and undo pads. The pads were seen
    sending the right CCs on the keyboard.
- Known issue: while you turn a knob, the keyboard's own "MIDI Channel 1" pop-up can flicker over the parameter
  value.

## Development

```bash
lua5.4 tests/run.lua           # 12 offline tests with a mock REAPER API (no REAPER, no keyboard)
python3 tools/check_headers.py # ReaPack metadata sanity check
```
CI runs both, plus `luac -p` and `reapack-index --check`. On every push to `main` it regenerates `index.xml`.

## Licence

MIT. Not affiliated with Novation or Cockos.
