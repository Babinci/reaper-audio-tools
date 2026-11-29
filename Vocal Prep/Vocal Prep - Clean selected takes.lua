-- @description Vocal Prep: clean selected takes (beat bleed, room, noise) as a new take
-- @author Babinci
-- @version 0.1.0
-- @license MIT
-- @about
--   # Vocal Prep: clean selected takes
--
--   Runs [vocal-prep](https://github.com/Babinci/vocal-prep) on the active take of every selected item and adds
--   the cleaned audio as a **new take of the same item**, selected. The original take and its file are never
--   changed: press T (or right-click > Take) to switch back.
--
--   If the project has a track named **Beat** (as rec_booth exports do), its first item is passed as the beat
--   that was playing while you recorded, so vocal-prep can remove the beat that leaked into the microphone.
--   Processing runs in the background; REAPER stays usable, and the takes appear when vocal-prep finishes.
--
--   Needs vocal-prep installed on this computer (see its README). The first run asks for the command to start it
--   (e.g. `vocal-prep`, or `uv run --project /path/to/vocal-prep vocal-prep`) and remembers it. Linux and macOS.
-- @provides
--   [nomain] lib/vocal_prep_job.lua

local info = debug.getinfo(1, 'S').source:match('^@(.*[/\\])') or ''
package.path = info .. 'lib/?.lua;' .. package.path
local job = require('vocal_prep_job')
local r = reaper

local SECTION = 'VocalPrep'
local cmd = r.GetExtState(SECTION, 'command')
if cmd == '' then
  local ok, v = r.GetUserInputs('Vocal Prep', 1, 'Command to run vocal-prep:,extrawidth=260', 'vocal-prep')
  if not ok or v == '' then return end
  cmd = v
  r.SetExtState(SECTION, 'command', cmd, true)
end

local beat = job.find_beat(r)
local jobs = job.collect(r, beat)
if #jobs == 0 then
  r.MB('Select one or more items with WAV takes first.', 'Vocal Prep', 0)
  return
end

local tmp = (os.getenv('TMPDIR') or '/tmp') .. '/reaper-vocal-prep-' .. tostring(math.floor(r.time_precise() * 1000))
os.execute('mkdir -p ' .. job.quote(tmp))
for i, j in ipairs(jobs) do
  j.log, j.done = tmp .. '/' .. i .. '.log', tmp .. '/' .. i .. '.done'
  r.ExecProcess(job.command(cmd, j.src, j.out, beat and beat.file, j.prior, j.log, j.done), -1)
end

local function read(path)
  local f = io.open(path, 'r')
  if not f then return nil end
  local s = f:read('a'); f:close(); return s
end

local started = r.time_precise()
local function wait()
  local res = job.poll(jobs, read)
  if res == 'running' then
    if r.time_precise() - started < 3600 then r.defer(wait) end
    return
  end
  r.Undo_BeginBlock()
  for _, j in ipairs(jobs) do
    if j.status == 0 then job.add_take(r, j) end
  end
  r.Undo_EndBlock('Vocal Prep: add cleaned takes', -1)
  r.UpdateArrange()
  if #res.failed > 0 then
    local lines = {}
    for _, j in ipairs(res.failed) do lines[#lines + 1] = j.src .. '\n  log: ' .. j.log end
    r.MB(#res.failed .. ' take(s) failed:\n\n' .. table.concat(lines, '\n'), 'Vocal Prep', 0)
  end
end
r.defer(wait)
