-- @noindex
-- Launchkey Mini MK4 37, factory Pad Custom 3 on channel 1: bottom-row pad 5 (CC 40) inserts a SliceLab track.
-- Only presses from this model's performance port count; nothing happens until a new press arrives.
local r = reaper
local directory = debug.getinfo(1, 'S').source:sub(2):match('^(.*[/\\])') or ''
local core = dofile(directory .. 'lib/pad_actions.lua')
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
  if not template then
    r.ShowConsoleMsg('Launchkey: SliceLab Pad 1 track template not found\n')
    return
  end
  -- Native import generates new IDs. One undo block; existing tracks are not touched.
  local project = r.EnumProjects(-1, '')
  r.Undo_BeginBlock2(project)
  local ok, err = pcall(r.Main_openProject, template)
  r.Undo_EndBlock2(project, 'Launchkey: insert SliceLab Pad 1', -1)
  if not ok then error(err) end
end

local instance = core.new(r, insert_slicelab)
r.SetExtState('LaunchkeyMK4Pads', 'state', 'running', false)
if section and command and command > 0 then
  r.SetToggleCommandState(section, command, 1)
  r.RefreshToolbar2(section, command)
end
r.atexit(function()
  r.DeleteExtState('LaunchkeyMK4Pads', 'state', false)
  if section and command and command > 0 then
    r.SetToggleCommandState(section, command, 0)
    r.RefreshToolbar2(section, command)
  end
end)
local function loop()
  local ok, err = xpcall(function() instance:step() end, debug.traceback)
  if not ok then r.ShowConsoleMsg('Launchkey pad actions stopped: ' .. tostring(err) .. '\n'); return end
  r.defer(loop)
end
loop()
