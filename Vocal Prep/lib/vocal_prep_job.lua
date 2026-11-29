-- @noindex
-- Pure logic for "Vocal Prep - Clean selected takes": building the command, the beat-placement hint, and the
-- job state machine. Talks to REAPER only through the `api` table it is given, so tests can run it offline.
local M = {}

-- POSIX shell single-quoting.
function M.quote(s)
  return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

-- "song/Media/Vocal 1 take 3.wav" -> "song/Media/Vocal 1 take 3 [prep].wav"
function M.output_path(src)
  local stem, ext = src:match('^(.*)(%.[^./\\]+)$')
  if not stem then stem, ext = src, '.wav' end
  return stem .. ' [prep]' .. ext
end

-- Seconds by which the take's source started after the beat's source, as vocal-prep's aligner expects it
-- (rec_booth convention: SOFFS - POSITION of the vocal minus the same for the beat). Only a hint: the aligner
-- searches the whole take.
function M.prior_seconds(vocal_pos, vocal_soffs, beat_pos, beat_soffs)
  return (vocal_soffs - vocal_pos) - (beat_soffs - beat_pos)
end

-- The shell command for one take. `cmd` is the user's vocal-prep command (e.g. "vocal-prep" or
-- "uv run --project /path/to/vocal-prep vocal-prep"); it is used as typed, everything else is quoted.
function M.command(cmd, src, out, beat, prior_s, log, done)
  local parts = {cmd, 'clean', M.quote(src), '--out', M.quote(out)}
  if beat then
    parts[#parts + 1] = '--beat ' .. M.quote(beat)
    parts[#parts + 1] = string.format('--latency-ms %.3f', (prior_s or 0) * 1000)
  end
  local run = table.concat(parts, ' ')
  return string.format('/bin/sh -c %s', M.quote(string.format('(%s) > %s 2>&1; echo $? > %s', run,
    M.quote(log), M.quote(done))))
end

-- Find the beat: the first item on a track named "Beat" (case-insensitive), as in rec_booth exports.
function M.find_beat(api)
  for t = 0, api.CountTracks(0) - 1 do
    local track = api.GetTrack(0, t)
    local _, name = api.GetTrackName(track)
    if name:lower() == 'beat' and api.CountTrackMediaItems(track) > 0 then
      local item = api.GetTrackMediaItem(track, 0)
      local take = api.GetActiveTake(item)
      if take then
        return {file = api.GetMediaSourceFileName(api.GetMediaItemTake_Source(take)),
                pos = api.GetMediaItemInfo_Value(item, 'D_POSITION'),
                soffs = api.GetMediaItemTakeInfo_Value(take, 'D_STARTOFFS'), track = track}
      end
    end
  end
  return nil
end

-- Jobs for the selected items (audio takes only; the beat's own item is skipped).
function M.collect(api, beat)
  local jobs = {}
  for i = 0, api.CountSelectedMediaItems(0) - 1 do
    local item = api.GetSelectedMediaItem(0, i)
    local take = api.GetActiveTake(item)
    if take and not api.TakeIsMIDI(take) then
      local src = api.GetMediaSourceFileName(api.GetMediaItemTake_Source(take))
      local on_beat_track = beat and api.GetMediaItem_Track(item) == beat.track
      if src ~= '' and src:lower():match('%.wav$') and not on_beat_track then
        local prior = beat and M.prior_seconds(api.GetMediaItemInfo_Value(item, 'D_POSITION'),
          api.GetMediaItemTakeInfo_Value(take, 'D_STARTOFFS'), beat.pos, beat.soffs) or 0
        jobs[#jobs + 1] = {item = item, take = take, src = src, out = M.output_path(src), prior = prior}
      end
    end
  end
  return jobs
end

-- Add the cleaned file as a new take of the same item, aligned like the original take, and make it active.
-- The original take stays in the item untouched.
function M.add_take(api, job)
  local new = api.AddTakeToMediaItem(job.item)
  api.SetMediaItemTake_Source(new, api.PCM_Source_CreateFromFile(job.out))
  for _, k in ipairs({'D_STARTOFFS', 'D_PLAYRATE', 'D_PITCH', 'I_CHANMODE', 'D_VOL'}) do
    api.SetMediaItemTakeInfo_Value(new, k, api.GetMediaItemTakeInfo_Value(job.take, k))
  end
  local _, name = api.GetSetMediaItemTakeInfo_String(job.take, 'P_NAME', '', false)
  api.GetSetMediaItemTakeInfo_String(new, 'P_NAME', name .. ' [prep]', true)
  api.SetActiveTake(new)
  return new
end

-- One poll: `read(path)` returns a file's contents or nil. Returns 'running' or a summary table when all are done.
function M.poll(jobs, read)
  local finished, ok, failed = 0, 0, {}
  for _, j in ipairs(jobs) do
    if j.status == nil then
      local code = read(j.done)
      if code then j.status = tonumber(code:match('%d+')) or -1 end
    end
    if j.status ~= nil then
      finished = finished + 1
      if j.status == 0 then ok = ok + 1 else failed[#failed + 1] = j end
    end
  end
  if finished < #jobs then return 'running' end
  return {ok = ok, failed = failed}
end

return M
