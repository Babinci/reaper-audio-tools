-- A read-only controller: mapping discovery and MIDI feedback only.
-- No project state, MIDI learns, hardware custom modes, or firmware are modified.
local M = {}

function M.new(api, scanner, codec, send)
  local self = { api=api, scanner=scanner, codec=codec, send=send, next_scan=0,
    last_send=-10, last_screen=nil, mapping=nil, track_guid=nil, pending=nil }
  self.last_sequence = select(1, api.MIDI_GetRecentInputEvent(0)) or 0

  local function midi_is_launchkey(index)
    local ok, name = api.GetMIDIInputNameNoAlias(index & 0xffff, '')
    return ok and name:find('Launchkey Mini MK4 37', 1, true) and not name:find('DAW In', 1, true)
  end

  function self:step(now)
    local project = api.EnumProjects(-1, '')
    if now >= self.next_scan then
      local map = scanner.scan(api, project)
      local track = api.CountSelectedTracks(project) == 1 and api.GetSelectedTrack(project, 0) or nil
      self.track_guid = track and api.GetTrackGUID(track) or nil
      self.mapping = map
      local slots = {}
      for i=1,8 do slots[i]=map.slots[i].label end
      local fx_names, fx_count, only_name = {}, 0, nil
      for i=1,8 do
        for _, binding in ipairs(map.slots[i].candidates) do
          if not fx_names[binding.fx_guid] then
            fx_names[binding.fx_guid] = true
            fx_count, only_name = fx_count + 1, binding.fx_name
          end
        end
      end
      local title
      if map.reason then title = 'C1 NO MAP'
      elseif fx_count == 1 then
        local readable = (only_name or ''):gsub('^[^:]+:%s*', ''):gsub('%s*%b()$', '')
        title = 'C1 ' .. readable
      else title = 'C1 MULTI FX' end
      local screen = codec.stationary(title, slots)
      -- Re-send an unchanged stationary display after an idle period.  ALSA
      -- client numbers can change on reconnect, so the runtime resolves the
      -- destination by name each time; a missed write must not stay missed
      -- forever.  Active knob feedback postpones this idle refresh.
      if screen ~= self.last_screen or now - self.last_send >= 8.0 then
        send(screen)
        self.last_send = now
        self.last_screen = screen
        self.pending = nil
      end
      self.next_scan = now + 1.0
    end

    local newest, accepted
    for i=0,255 do
      local seq, msg, _, device = api.MIDI_GetRecentInputEvent(i)
      if not seq or seq == 0 then break end
      if i == 0 then newest = seq end
      if seq == self.last_sequence then break end
      if not accepted and type(msg) == 'string' and #msg >= 3 then
        local status, cc = msg:byte(1, 2)
        if status == 176 and cc >= 21 and cc <= 28 and midi_is_launchkey(device) then
          local slot = self.mapping and self.mapping.slots[cc - 20]
          if slot and #slot.candidates == 1 and slot.label ~= 'MODE?' and slot.label ~= 'FOCUS?' then
            local same = self.pending and self.pending.slot == cc - 20 and self.pending.project == project
              and self.pending.track_guid == self.track_guid
            self.pending = {slot = cc - 20, due = same and self.pending.due or now + 0.08, project = project,
              track_guid = self.track_guid, binding = slot.candidates[1]}
            accepted = true
          end
        end
      end
    end
    if newest then self.last_sequence = newest end
    if self.pending and now >= self.pending.due and now - self.last_send >= 0.18 then
      local p = self.pending
      self.pending = nil
      local current = api.EnumProjects(-1, '')
      if current == p.project and api.CountSelectedTracks(current) == 1 then
        local track = api.GetSelectedTrack(current, 0)
        local b = p.binding
        if track and api.GetTrackGUID(track) == p.track_guid and api.TrackFX_GetFXGUID(track, b.fx) == b.fx_guid then
          local ok_name, name = api.TrackFX_GetParamName(track, b.fx, b.parameter, '')
          local ok_value, value = api.TrackFX_GetFormattedParamValue(track, b.fx, b.parameter)
          if ok_name and ok_value and name == b.name then
            send(codec.temporary('CUSTOM 1 / ' .. p.slot, name, value))
            self.last_send = now
          end
        end
      end
    end
  end

  function self:stop() send(codec.cancel_stationary()) end
  return self
end

return M
