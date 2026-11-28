-- Launchkey Mini 37 factory Pad Custom 3: lower-row pad 5, CC 40.
-- No action is taken until a new press arrives from this particular device.
local M = {}

function M.new(api, insert_slicelab)
  local self = {}
  self.last_sequence = select(1, api.MIDI_GetRecentInputEvent(0)) or 0

  function self:step()
    local newest, presses = nil, 0
    for i = 0, 255 do
      local seq, msg, _, device = api.MIDI_GetRecentInputEvent(i)
      if not seq or seq == 0 then break end
      if i == 0 then newest = seq end
      if seq == self.last_sequence then break end
      if type(msg) == 'string' and #msg >= 3 then
        local status, cc, value = msg:byte(1, 3)
        if status == 0xb0 and cc == 40 and value == 127 then
          local ok, name = api.GetMIDIInputNameNoAlias(device & 0xffff, '')
          if ok and name:find('Launchkey Mini MK4 37', 1, true)
            and not name:find('DAW In', 1, true) then
            presses = presses + 1
          end
        end
      end
    end
    if newest then self.last_sequence = newest end
    for _ = 1, presses do insert_slicelab() end
  end
  return self
end

return M
