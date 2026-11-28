-- Read, but never change, factory Custom 1 MIDI-learn bindings on the selected track.
-- This intentionally covers ordinary track FX only, not take/input/container FX.
local M = {}

function M.scan(api, project)
  local result = { title = 'SELECT 1 TRACK', slots = {}, reason = nil }
  for i = 1, 8 do result.slots[i] = { label = '-', candidates = {} } end
  if api.CountSelectedTracks(project) ~= 1 then
    result.reason = 'Select exactly one track'
    return result
  end
  local track = api.GetSelectedTrack(project, 0)
  local _, track_name = api.GetTrackName(track)
  result.title = track_name or ''
  local count = api.TrackFX_GetCount(track)
  for fx = 0, count - 1 do
    local _, fx_name = api.TrackFX_GetFXName(track, fx, '')
    for parameter = 0, api.TrackFX_GetNumParams(track, fx) - 1 do
      local prefix = 'param.' .. parameter .. '.learn.'
      local ok, status = api.TrackFX_GetNamedConfigParm(track, fx, prefix .. 'midi1')
      -- Factory Custom 1 page 1 is channel 1 CC 21–28, status 0xB0.
      if ok and tonumber(status) == 176 then
        local ok_cc, cc = api.TrackFX_GetNamedConfigParm(track, fx, prefix .. 'midi2')
        cc = ok_cc and tonumber(cc) or nil
        if cc and cc >= 21 and cc <= 28 then
          local _, mode = api.TrackFX_GetNamedConfigParm(track, fx, prefix .. 'mode')
          local _, flags = api.TrackFX_GetNamedConfigParm(track, fx, prefix .. 'flags')
          local _, name = api.TrackFX_GetParamName(track, fx, parameter, '')
          local slot = result.slots[cc - 20]
          slot.candidates[#slot.candidates + 1] = {
            parameter = parameter, name = name or '', fx = fx,
            fx_name = fx_name or '', fx_guid = api.TrackFX_GetFXGUID(track, fx),
            mode = tonumber(mode), flags = tonumber(flags)
          }
        end
      end
    end
  end
  local total = 0
  for _, slot in ipairs(result.slots) do
    total = total + #slot.candidates
    if #slot.candidates == 1 then
      local binding = slot.candidates[1]
      if binding.mode ~= 0 then slot.label = 'MODE?'
      elseif binding.flags and (binding.flags & 20) ~= 0 then slot.label = 'FOCUS?'
      else slot.label = binding.name end
    elseif #slot.candidates > 1 then slot.label = 'MULTI' end
  end
  if total == 0 then result.reason = 'No factory Custom 1 learns on selected track' end
  return result
end

return M
