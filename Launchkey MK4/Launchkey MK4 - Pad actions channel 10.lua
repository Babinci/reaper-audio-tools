-- @noindex
-- Launchkey Mini MK4 37, factory Pad Custom 3 with pads on MIDI channel 10. Device-filtered, channel 10 only,
-- so it never doubles the channel-1 mappings.
local r = reaper
r.set_action_options(3) -- re-running this action restarts only this listener
local directory = debug.getinfo(1, 'S').source:sub(2):match('^(.*[/\\])') or ''
local core = dofile(directory .. 'lib/pad_channel10.lua')
local _, _, section, command = r.get_action_context()

local function find_template()
  local name = 'Launchkey - SliceLab Pad 1.RTrackTemplate'
  for _, path in ipairs({directory .. 'templates/' .. name, r.GetResourcePath() .. '/TrackTemplates/' .. name}) do
    local f = io.open(path, 'rb')
    if f then f:close(); return path end
  end
end

local function insert_slicelab()
  local template = find_template()
  if not template then r.ShowConsoleMsg('Launchkey: SliceLab Pad 1 track template not found\n'); return end
  local project = r.EnumProjects(-1, '')
  r.Undo_BeginBlock2(project)
  local ok, err = pcall(r.Main_openProject, template)
  r.Undo_EndBlock2(project, 'Launchkey: insert SliceLab Pad 1', -1)
  if not ok then error(err) end
end

local instance = core.new(r, {
  stop = function() core.stop_or_home(r) end,
  slice = insert_slicelab,
  metronome = function() r.Main_OnCommand(40364, 0) end,
  undo = function() r.Main_OnCommand(40029, 0) end,
  marker_prev = function() core.navigate_marker(r, -1) end,
  marker_next = function() core.navigate_marker(r, 1) end,
  track_prev = function() core.navigate_track(r, -1) end,
  track_next = function() core.navigate_track(r, 1) end,
})
r.SetExtState('LaunchkeyMK4Pads10', 'state', 'running', false)
if section and command and command > 0 then r.SetToggleCommandState(section, command, 1); r.RefreshToolbar2(section, command) end
r.atexit(function()
  r.DeleteExtState('LaunchkeyMK4Pads10', 'state', false)
  if section and command and command > 0 then r.SetToggleCommandState(section, command, 0); r.RefreshToolbar2(section, command) end
end)
local function loop()
  local ok, err = xpcall(function() instance:step() end, debug.traceback)
  if not ok then r.ShowConsoleMsg('Launchkey channel 10 actions stopped: ' .. tostring(err) .. '\n'); return end
  r.defer(loop)
end
loop()
