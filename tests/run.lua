-- Offline tests for the Launchkey MK4 libraries, with a mock REAPER API. No REAPER, no hardware.
-- Run from the repo root: lua5.4 tests/run.lua
package.path = './Launchkey MK4/lib/?.lua;' .. package.path
local codec = require('display_codec')
local scanner = require('macro_scan')
local controller = require('display_controller')
local pads = require('pad_actions')
local pads10 = require('pad_channel10')

local passed, failed = 0, 0
local function test(name, fn)
  local ok, err = pcall(fn)
  if ok then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name .. ': ' .. tostring(err)) end
end
local function eq(a, b, what)
  if a ~= b then error((what or 'value') .. ': expected ' .. tostring(b) .. ', got ' .. tostring(a), 2) end
end

-- Mock MIDI input ring: events[1] is the newest. Each event = {seq, msg, device}.
local LAUNCHKEY, DAW_IN, OTHER = 3, 4, 5
local names = {[LAUNCHKEY] = 'Launchkey Mini MK4 37 MIDI 1', [DAW_IN] = 'Launchkey Mini MK4 37 DAW In',
  [OTHER] = 'Some Other Keyboard'}
local function midi_api(api)
  api.events = {}
  api.seq = 100
  function api.push(msg, device) api.seq = api.seq + 1; table.insert(api.events, 1, {api.seq, msg, device}) end
  function api.MIDI_GetRecentInputEvent(i)
    local e = api.events[i + 1]
    if not e then return 0 end
    return e[1], e[2], 0, e[3]
  end
  function api.GetMIDIInputNameNoAlias(index) return names[index] ~= nil, names[index] or '' end
  return api
end
local function cc(status, num, value) return string.char(status, num, value) end

-- ---------------------------------------------------------------------------------------------- display_codec
test('labels are shortened, upper-cased, pad prefix dropped', function()
  eq(codec.label('Pad 1 semitones'), 'PIT'); eq(codec.label('Pad 3 time ratio'), 'TIME')
  eq(codec.label('Cutoff'), 'CUT'); eq(codec.label('Drive amount'), 'DRIV'); eq(codec.label(''), '-')
end)
test('non-ASCII text becomes ?', function() eq(codec.label('Zażółć'), 'ZA??') end)
test('stationary display is a valid one-track MIDI file of SysEx messages', function()
  local smf = codec.stationary('C1 SliceLab', {'Pad 1 gain', 'Pad 1 pan'})
  eq(smf:sub(1, 4), 'MThd'); eq(smf:sub(15, 18), 'MTrk')
  local length = string.unpack('>I4', smf, 19)
  eq(#smf, 22 + length, 'track length field')
  eq(smf:sub(-4), string.char(0, 0xFF, 0x2F, 0), 'end of track')
  local sysex = 0
  for _ in smf:gmatch('\240') do sysex = sysex + 1 end
  eq(sysex, 11, 'config + title + 8 slots + commit')
  assert(smf:find('C1 SLICELAB', 1, true), 'title upper-cased'); assert(smf:find('GAIN', 1, true))
end)
test('temporary display truncates to 20 characters', function()
  local smf = codec.temporary('CUSTOM 1 / 3', 'A very long parameter name here', '12.5 dB')
  assert(smf:find('A VERY LONG PARAMETE', 1, true)); assert(not smf:find('PARAMETER', 1, true))
end)

-- ---------------------------------------------------------------------------------------------- macro_scan
local function fx_api(learns, selected)
  -- learns[param] = {midi1, midi2, mode, flags, name}
  local api = {}
  function api.CountSelectedTracks() return selected or 1 end
  function api.GetSelectedTrack() return 'track' end
  function api.GetTrackName() return true, 'Beat' end
  function api.TrackFX_GetCount() return 1 end
  function api.TrackFX_GetFXName() return true, 'VST3i: SliceLab (SliceLab)' end
  function api.TrackFX_GetNumParams() return 16 end
  function api.TrackFX_GetFXGUID() return '{FX}' end
  function api.TrackFX_GetParamName(_, _, p) return true, learns[p] and learns[p][5] or ('P' .. p) end
  function api.TrackFX_GetNamedConfigParm(_, _, key)
    local p, field = key:match('^param%.(%d+)%.learn%.(%w+)$')
    local l = learns[tonumber(p)]
    if not l then return false, '' end
    local i = ({midi1 = 1, midi2 = 2, mode = 3, flags = 4})[field]
    return true, tostring(l[i])
  end
  return api
end

test('scan maps CC 21-28 learns to slots and ignores other CCs/channels', function()
  local m = scanner.scan(fx_api({[0] = {176, 21, 0, 0, 'Pad 1 gain'}, [1] = {176, 28, 0, 0, 'Pad 1 release'},
    [2] = {177, 22, 0, 0, 'ch2'}, [3] = {176, 40, 0, 0, 'cc40'}}))
  eq(m.slots[1].label, 'Pad 1 gain'); eq(m.slots[8].label, 'Pad 1 release'); eq(m.slots[2].label, '-')
  eq(m.reason, nil)
end)
test('scan flags relative mode, focus-only learns and duplicates', function()
  local m = scanner.scan(fx_api({[0] = {176, 21, 1, 0, 'a'}, [1] = {176, 22, 0, 4, 'b'},
    [2] = {176, 23, 0, 0, 'c'}, [3] = {176, 23, 0, 0, 'd'}}))
  eq(m.slots[1].label, 'MODE?'); eq(m.slots[2].label, 'FOCUS?'); eq(m.slots[3].label, 'MULTI')
end)
test('scan needs exactly one selected track', function()
  eq(scanner.scan(fx_api({}, 2)).reason, 'Select exactly one track')
  eq(scanner.scan(fx_api({})).reason, 'No factory Custom 1 learns on selected track')
end)

-- ---------------------------------------------------------------------------------------------- pad_actions
test('pad CC40 from the Launchkey inserts once per press; other devices and old events do not', function()
  local api = midi_api({})
  api.push(cc(0xB0, 40, 127), LAUNCHKEY) -- before start: must be ignored
  local inserted = 0
  local p = pads.new(api, function() inserted = inserted + 1 end)
  p:step(); eq(inserted, 0, 'old event')
  api.push(cc(0xB0, 40, 127), LAUNCHKEY); api.push(cc(0xB0, 40, 0), LAUNCHKEY)
  api.push(cc(0xB0, 40, 127), DAW_IN); api.push(cc(0xB0, 40, 127), OTHER); api.push(cc(0xB0, 41, 127), LAUNCHKEY)
  p:step(); eq(inserted, 1, 'one real press')
  p:step(); eq(inserted, 1, 'not repeated')
end)

-- ---------------------------------------------------------------------------------------------- pad_channel10
test('channel 10 pads dispatch in press order, toggles fire on 0 and 127', function()
  local api = midi_api({})
  local calls = {}
  local h = setmetatable({}, {__index = function(_, k) return function() calls[#calls + 1] = k end end})
  local p = pads10.new(api, h)
  api.push(cc(0xB9, 39, 127), LAUNCHKEY); api.push(cc(0xB9, 49, 0), LAUNCHKEY); api.push(cc(0xB9, 50, 127), LAUNCHKEY)
  api.push(cc(0xB9, 36, 0), LAUNCHKEY)   -- momentary release: ignored
  api.push(cc(0xB0, 39, 127), LAUNCHKEY) -- channel 1: ignored
  api.push(cc(0xB9, 40, 127), OTHER)     -- other device: ignored
  p:step()
  eq(table.concat(calls, ','), 'stop,metronome,undo')
end)
test('stop_or_home stops while playing and goes home when stopped', function()
  local cmds = {}
  local api = {Main_OnCommand = function(c) cmds[#cmds + 1] = c end}
  api.GetPlayState = function() return 1 end; pads10.stop_or_home(api)
  api.GetPlayState = function() return 0 end; pads10.stop_or_home(api)
  eq(cmds[1], 1016); eq(cmds[2], 40042)
end)
local function marker_api(state, at, markers)
  local api = {moved = nil}
  function api.GetPlayState() return state end
  function api.EnumProjects() return 'proj' end
  function api.GetPlayPositionEx() return at end
  function api.GetCursorPositionEx() return at end
  function api.CountProjectMarkers() return #markers end
  function api.EnumProjectMarkers3(_, i) local m = markers[i + 1]; return 1, m[2], m[1] end
  function api.SetEditCurPos2(_, pos) api.moved = pos end
  return api
end
test('marker navigation skips regions and goes to 0 when there is no previous marker', function()
  local ms = {{2, false}, {5, true}, {8, false}}
  local a = marker_api(0, 6, ms); pads10.navigate_marker(a, -1); eq(a.moved, 2, 'prev skips region at 5')
  a = marker_api(0, 6, ms); pads10.navigate_marker(a, 1); eq(a.moved, 8, 'next')
  a = marker_api(0, 1, ms); pads10.navigate_marker(a, -1); eq(a.moved, 0, 'no previous -> start')
  a = marker_api(0, 9, ms); eq(pads10.navigate_marker(a, 1), false, 'no next -> stay')
  a = marker_api(5, 6, ms); eq(pads10.navigate_marker(a, -1), false, 'never seek while recording'); eq(a.moved, nil)
end)

-- ---------------------------------------------------------------------------------------------- display_controller
test('display is sent on change, re-sent after 8 s idle, and knob turns show name + value', function()
  local api = midi_api(fx_api({[0] = {176, 21, 0, 0, 'Pad 1 gain'}}))
  api.EnumProjects = function() return 'proj' end
  api.GetTrackGUID = function() return '{T}' end
  api.TrackFX_GetFormattedParamValue = function() return true, '-3.0 dB' end
  local sent = {}
  local c = controller.new(api, scanner, codec, function(d) sent[#sent + 1] = d end)
  c:step(0); eq(#sent, 1, 'first screen')
  c:step(1.5); eq(#sent, 1, 'unchanged screen not re-sent early')
  c:step(9); eq(#sent, 2, 'idle refresh after 8 s')
  api.push(cc(0xB0, 21, 64), LAUNCHKEY)
  c:step(9.05); eq(#sent, 2, 'debounced')
  c:step(9.3); eq(#sent, 3, 'temporary display')
  assert(sent[3]:find('PAD 1 GAIN', 1, true) and sent[3]:find('-3.0 DB', 1, true), 'name and value shown')
end)


-- ---------------------------------------------------------------------------------------------- vocal_prep_job
package.path = './Vocal Prep/lib/?.lua;' .. package.path
local vp = require('vocal_prep_job')

local function project_api()
  -- two tracks: "Beat" (one item) and "Vocal 1" (two items, one MIDI); takes carry a source file name
  local api = {calls = {}}
  local beat_track, vocal_track = {name = 'Beat'}, {name = 'Vocal 1'}
  local function take(file, soffs, midi) return {file = file, D_STARTOFFS = soffs, midi = midi, D_PLAYRATE = 1,
    D_PITCH = 0, I_CHANMODE = 0, D_VOL = 1, P_NAME = 'Take 1'} end
  beat_track.items = {{track = beat_track, D_POSITION = 0, takes = {take('/p/Media/beat.wav', 0)}}}
  vocal_track.items = {{track = vocal_track, D_POSITION = 2.0, takes = {take("/p/Media/it's take.wav", 0.15)}},
                       {track = vocal_track, D_POSITION = 9.0, takes = {take('/p/Media/x.mid', 0, true)}}}
  for _, tr in ipairs({beat_track, vocal_track}) do
    for _, it in ipairs(tr.items) do it.active = it.takes[1] end
  end
  local tracks = {beat_track, vocal_track}
  api.selected = {vocal_track.items[1], vocal_track.items[2], beat_track.items[1]}
  api.CountTracks = function() return #tracks end
  api.GetTrack = function(_, i) return tracks[i + 1] end
  api.GetTrackName = function(t) return true, t.name end
  api.CountTrackMediaItems = function(t) return #t.items end
  api.GetTrackMediaItem = function(t, i) return t.items[i + 1] end
  api.GetActiveTake = function(it) return it.active end
  api.GetMediaItemTake_Source = function(tk) return tk end
  api.GetMediaSourceFileName = function(src) return src.file end
  api.GetMediaItemInfo_Value = function(it, k) return it[k] end
  api.GetMediaItemTakeInfo_Value = function(tk, k) return tk[k] end
  api.SetMediaItemTakeInfo_Value = function(tk, k, v) tk[k] = v end
  api.CountSelectedMediaItems = function() return #api.selected end
  api.GetSelectedMediaItem = function(_, i) return api.selected[i + 1] end
  api.TakeIsMIDI = function(tk) return tk.midi == true end
  api.GetMediaItem_Track = function(it) return it.track end
  api.AddTakeToMediaItem = function(it) local t = {} ; it.takes[#it.takes + 1] = t; return t end
  api.PCM_Source_CreateFromFile = function(f) return {file = f} end
  api.SetMediaItemTake_Source = function(tk, src) tk.file = src.file end
  api.GetSetMediaItemTakeInfo_String = function(tk, k, v, set) if set then tk[k] = v end; return true, tk[k] end
  api.SetActiveTake = function(tk) api.activated = tk end
  return api, vocal_track
end

test('quote survives apostrophes and spaces', function()
  eq(vp.quote("it's a take.wav"), "'it'\\''s a take.wav'")
end)
test('output path keeps folder and extension', function()
  eq(vp.output_path('/p/Media/Vocal 1 take 3.wav'), '/p/Media/Vocal 1 take 3 [prep].wav')
end)
test('placement prior matches rec_booth convention', function()
  eq(vp.prior_seconds(2.0, 0.15, 0.0, 0.0), -1.85)
  eq(vp.prior_seconds(0.0, 0.15, 0.0, 0.0), 0.15)
end)
test('beat found, MIDI and beat items skipped, one job', function()
  local api = project_api()
  local beat = vp.find_beat(api)
  eq(beat.file, '/p/Media/beat.wav')
  local jobs = vp.collect(api, beat)
  eq(#jobs, 1, 'jobs'); eq(jobs[1].src, "/p/Media/it's take.wav"); eq(jobs[1].out, "/p/Media/it's take [prep].wav")
  assert(math.abs(jobs[1].prior - (-1.85)) < 1e-9, 'prior')
end)
test('command quotes every path and passes the beat hint', function()
  local c = vp.command('vocal-prep', "/p/it's.wav", '/p/o.wav', '/p/beat.wav', -1.85, '/t/1.log', '/t/1.done')
  assert(c:sub(1, 12) == "/bin/sh -c '", c)
  assert(c:find('--latency-ms -1850.000', 1, true), c)
  assert(c:find('clean', 1, true) and c:find('--out', 1, true) and c:find('--beat', 1, true), c)
  local plain = vp.command('vocal-prep', '/p/a.wav', '/p/o.wav', nil, 0, '/t/l', '/t/d')
  assert(not plain:find('--beat', 1, true), 'no beat argument without a beat')
end)
test('new take copies alignment, keeps the original, becomes active', function()
  local api, vocal_track = project_api()
  local item = vocal_track.items[1]
  local j = {item = item, take = item.takes[1], out = '/p/Media/v [prep].wav'}
  local new = vp.add_take(api, j)
  eq(#item.takes, 2, 'takes'); eq(item.takes[1].file, "/p/Media/it's take.wav", 'original untouched')
  eq(new.file, '/p/Media/v [prep].wav'); eq(new.D_STARTOFFS, 0.15, 'same offset'); eq(new.P_NAME, 'Take 1 [prep]')
  eq(api.activated, new, 'active')
end)
test('poll waits for every job, then reports failures', function()
  local files = {}
  local jobs = {{done = 'a'}, {done = 'b'}}
  local read = function(p) return files[p] end
  eq(vp.poll(jobs, read), 'running')
  files.a = '0\n'
  eq(vp.poll(jobs, read), 'running')
  files.b = '2\n'
  local res = vp.poll(jobs, read)
  eq(res.ok, 1); eq(#res.failed, 1); eq(res.failed[1].done, 'b')
end)

print(string.format('%d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
