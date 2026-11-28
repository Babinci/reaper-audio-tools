-- @description Launchkey Mini MK4 37: controller scripts (display, pads, transport)
-- @author Babinci
-- @version 1.0.0
-- @license MIT
-- @about
--   # Launchkey Mini MK4 37 for REAPER (Linux)
--
--   - **Show Custom 1 macro names**: the Launchkey display shows which FX parameters the eight knobs
--     (factory Encoder Custom 1, CC 21-28) are MIDI-learned to on the selected track. Turning a knob shows the
--     parameter name and value. Read-only: it never changes the project, MIDI learns or device presets.
--   - **Pad actions**: factory Pad Custom 3, bottom-row pad 5 inserts a SliceLab track from the bundled template.
--   - **Pad actions channel 10**: the same pad layout when the pads send on channel 10: stop / go to start,
--     previous/next marker, previous/next track, metronome, undo.
--   - **Start listeners**: starts the three listeners once (add it to `__startup.lua` to run at launch).
--
--   Display output uses `aplaymidi` (ALSA), so the display part is Linux-only. Set `LAUNCHKEY_DISPLAY_PORT` if your
--   port name differs from `Launchkey Mini MK4 37:1` (see `aplaymidi -l`).
-- @provides
--   [main] Launchkey MK4 - Pad actions.lua
--   [main] Launchkey MK4 - Pad actions channel 10.lua
--   [main] Launchkey MK4 - Start listeners.lua
--   [nomain] lib/display_codec.lua
--   [nomain] lib/display_controller.lua
--   [nomain] lib/macro_scan.lua
--   [nomain] lib/pad_actions.lua
--   [nomain] lib/pad_channel10.lua
--   [nomain] templates/Launchkey - ReaSynth.RTrackTemplate
--   [nomain] templates/Launchkey - SliceLab.RTrackTemplate
--   [nomain] templates/Launchkey - SliceLab Pad 1.RTrackTemplate
--   [nomain] Launchkey MK4 - Action pads.ReaperKeyMap
-- @link Repository https://github.com/Babinci/reaper-audio-tools

local r = reaper
local directory = debug.getinfo(1, 'S').source:sub(2):match('^(.*[/\\])') or ''
local scanner = dofile(directory .. 'lib/macro_scan.lua')
local codec = dofile(directory .. 'lib/display_codec.lua')
local core = dofile(directory .. 'lib/display_controller.lua')
local device = os.getenv('LAUNCHKEY_DISPLAY_PORT') or 'Launchkey Mini MK4 37:1'
local _, _, section, command = r.get_action_context()
local function shell_quote(value) return "'" .. value:gsub("'", "'\\''") .. "'" end

local function send(data)
  local path = os.tmpname()
  local f, err = io.open(path, 'wb')
  if not f then error('Cannot create temporary MIDI file: ' .. tostring(err)) end
  f:write(data)
  f:close()
  local p = shell_quote(path)
  -- SysEx carries display text only. The ALSA sequencer output is shared with REAPER's control surface.
  os.execute('(aplaymidi -d 0 -p ' .. shell_quote(device) .. ' ' .. p .. ' >/dev/null 2>&1; rm -f ' .. p
    .. ') >/dev/null 2>&1 &')
  r.SetExtState('LaunchkeyMK4Display', 'last_send', tostring(r.time_precise()), false)
end

local instance = core.new(r, scanner, codec, send)
r.SetExtState('LaunchkeyMK4Display', 'state', 'running', false)
if section and command and command > 0 then
  r.SetToggleCommandState(section, command, 1)
  r.RefreshToolbar2(section, command)
end
r.atexit(function()
  pcall(function() instance:stop() end)
  r.DeleteExtState('LaunchkeyMK4Display', 'state', false)
  if section and command and command > 0 then
    r.SetToggleCommandState(section, command, 0)
    r.RefreshToolbar2(section, command)
  end
end)
local function loop()
  local ok, err = xpcall(function() instance:step(r.time_precise()) end, debug.traceback)
  if not ok then r.ShowConsoleMsg('Launchkey display stopped: ' .. tostring(err) .. '\n'); return end
  r.defer(loop)
end
loop()
