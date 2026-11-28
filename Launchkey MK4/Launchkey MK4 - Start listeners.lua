-- @noindex
-- Start the three Launchkey listeners once; ones already running are left alone.
-- To start them with REAPER, add this line to Scripts/__startup.lua:
--   dofile(reaper.GetResourcePath() .. '/Scripts/reaper-audio-tools/Launchkey MK4/Launchkey MK4 - Start listeners.lua')
local r = reaper
local directory = debug.getinfo(1, 'S').source:sub(2):match('^(.*[/\\])') or ''
local listeners = {
  'Launchkey MK4 - Show Custom 1 macro names.lua',
  'Launchkey MK4 - Pad actions.lua',
  'Launchkey MK4 - Pad actions channel 10.lua',
}
for _, file in ipairs(listeners) do
  -- Registering an already-registered script returns its existing command id.
  local id = r.AddRemoveReaScript(true, 0, directory .. file, true)
  if id and id > 0 then
    if r.GetToggleCommandStateEx(0, id) ~= 1 then r.Main_OnCommand(id, 0) end
  else
    r.ShowConsoleMsg('Launchkey: could not register ' .. file .. '\n')
  end
end
