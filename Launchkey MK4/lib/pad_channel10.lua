-- Factory Pad Custom 3 on a Launchkey whose pads send on MIDI channel 10.
-- Other devices, channels, notes, and control numbers are ignored.
local M = {}

-- The first press stops playback at the previous edit cursor. When already
-- stopped, a further press returns to the beginning of the project.
function M.stop_or_home(api)
  if api.GetPlayState() == 0 then
    api.Main_OnCommand(40042, 0) -- Transport: Go to start of project
  else
    api.Main_OnCommand(1016, 0) -- Transport: Stop (also handles recording)
  end
end

-- Markers only: REAPER's native previous-marker action also visits region
-- boundaries. A missing previous marker goes to project start; a missing
-- next marker leaves the cursor in place.
function M.navigate_marker(api, direction)
  local state = api.GetPlayState()
  if (state & 4) ~= 0 then return false end -- don't seek during a take
  local project = api.EnumProjects(-1, '')
  local playing = (state & 1) ~= 0
  local at = playing and api.GetPlayPositionEx(project) or api.GetCursorPositionEx(project)
  local total = api.CountProjectMarkers(project)
  local candidate
  for index=0,total-1 do
    local ok, is_region, position = api.EnumProjectMarkers3(project, index)
    if ok > 0 and not is_region then
      if direction < 0 and position < at - 0.000001 and (not candidate or position > candidate) then
        candidate = position
      elseif direction > 0 and position > at + 0.000001 and (not candidate or position < candidate) then
        candidate = position
      end
    end
  end
  if not candidate and direction < 0 then candidate = 0 end
  if candidate then api.SetEditCurPos2(project, candidate, true, playing); return true end
  return false
end

function M.navigate_track(api, direction)
  if (api.GetPlayState() & 4) ~= 0 then return false end
  api.Main_OnCommand(direction < 0 and 40286 or 40285, 0)
  return true
end

local momentary = {[36]='marker_prev', [37]='marker_next', [39]='stop', [40]='slice'}
local toggles = {[44]='track_prev', [45]='track_next', [49]='metronome', [50]='undo'}

function M.new(api, handlers)
  local self = {last_sequence = select(1, api.MIDI_GetRecentInputEvent(0)) or 0}
  function self:step()
    local newest, pending = nil, {}
    for i=0,255 do
      local seq,msg,_,device=api.MIDI_GetRecentInputEvent(i)
      if not seq or seq==0 then break end
      if i==0 then newest=seq end
      if seq==self.last_sequence then break end
      if type(msg)=='string' and #msg>=3 then
        local status,cc,value=msg:byte(1,3)
        if status==0xb9 and (momentary[cc] or toggles[cc]) then
          local ok,name=api.GetMIDIInputNameNoAlias(device & 0xffff,'')
          if ok and name:find('Launchkey Mini MK4 37',1,true) and not name:find('DAW In',1,true) then
            if momentary[cc] and value==127 then
              pending[#pending+1]=momentary[cc]
            elseif toggles[cc] and (value==0 or value==127) then
              -- Factory top-row pads are toggles: each press sends 127 or 0.
              pending[#pending+1]=toggles[cc]
            end
          end
        end
      end
    end
    if newest then self.last_sequence=newest end
    for i=#pending,1,-1 do handlers[pending[i]]() end
  end
  return self
end

return M
