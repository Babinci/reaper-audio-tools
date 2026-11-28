-- Novation Launchkey MK4 Mini volatile display SysEx in a standard MIDI file.
-- The display is shared by all encoders: it is not eight individual screens.
local M = {}
local header = string.char(0, 32, 41, 2, 19)
local function config(target, value) return header .. string.char(4, target, value, 247) end
local function text(target, field, value) return header .. string.char(6, target, field) .. value .. string.char(247) end

local function clean(value)
  return (tostring(value or ''):gsub('[^ -~]', '?'):gsub('%s+', ' '):upper())
end

local short = {
  GAIN='GAIN', PAN='PAN', SEMITONES='PIT', PITCH='PIT', ['TIME RATIO']='TIME',
  CUTOFF='CUT', RESONANCE='RES', ATTACK='ATK', RELEASE='REL', VOLUME='VOL'
}

function M.label(value)
  local label = clean(value):gsub('^PAD %d+ ', '')
  if label == '' then return '-' end
  return short[label] or label:sub(1, 4)
end

local function vlq(value)
  assert(value >= 0 and value < 2^28 and value % 1 == 0)
  local bytes = {value & 0x7f}
  value = value >> 7
  while value > 0 do
    table.insert(bytes, 1, (value & 0x7f) | 0x80)
    value = value >> 7
  end
  local out = {}
  for i, byte in ipairs(bytes) do out[i] = string.char(byte) end
  return table.concat(out)
end

local function midi(messages)
  local events = {}
  for i, message in ipairs(messages) do
    -- 10 ticks at the default tempo and 480 PPQN is about 10 ms.
    events[#events + 1] = vlq(i == 1 and 0 or 10) .. string.char(0xF0) .. vlq(#message) .. message
  end
  events[#events + 1] = string.char(0, 0xFF, 0x2F, 0)
  local track = table.concat(events)
  return 'MThd' .. string.pack('>I4I2I2I2', 6, 0, 1, 480) .. 'MTrk' .. string.pack('>I4', #track) .. track
end

function M.stationary(title, slots)
  local target = 0x20
  local messages = {config(target, 3), text(target, 0, clean(title):sub(1, 16))}
  for i = 1, 8 do messages[#messages + 1] = text(target, i, M.label(slots[i] or '-')) end
  messages[#messages + 1] = config(target, 0x7f)
  return midi(messages)
end

function M.temporary(title, name, value)
  local target = 0x21
  return midi({ config(target, 2), text(target, 0, clean(title):sub(1, 20)),
    text(target, 1, clean(name):sub(1, 20)), text(target, 2, clean(value):sub(1, 20)), config(target, 0x7f) })
end

function M.cancel_stationary() return midi({config(0x20, 0)}) end
return M
