-- OG Warzone: shows the tactical compass only while the local player is spawned.
-- The compass ships as compiled bytecode (tactical_compass.luac), so instead of
-- editing it this script pauses it (nothing gets drawn) and resumes it on spawn.
--
-- The spawn state comes from the server: the gamemode sends WZ-UI command 9 on
-- spawn / death / spectate and warzone.asi publishes it as the process
-- environment variable WZ_PLAYER_SPAWNED ("1" spawned, "0" otherwise; unset
-- before SA-MP starts). Anything other than "1" hides the compass.
script_name('WZ Compass Gate')
script_author('OG Warzone')

local ffi = require 'ffi'

ffi.cdef[[
unsigned long GetEnvironmentVariableA(const char* name, char* buffer, unsigned long size);
]]

local TARGET_NAME = 'Advanced Tactical Compass'
local env_buf = ffi.new('char[8]')

local function is_spawned()
  local n = ffi.C.GetEnvironmentVariableA('WZ_PLAYER_SPAWNED', env_buf, 8)
  return n == 1 and env_buf[0] == 49 -- '1'
end

local function set_visible(target, visible)
  local ok, err = pcall(function()
    if visible then target:resume() else target:pause() end
  end)
  if not ok then print('compass gate: ' .. tostring(err)) end
  return ok
end

function main()
  local shown = nil
  while true do
    local target = script.find(TARGET_NAME)
    if target then
      local want = is_spawned()
      if want ~= shown and set_visible(target, want) then
        shown = want
        print('compass gate: ' .. (want and 'shown' or 'hidden'))
      end
    else
      shown = nil
    end
    wait(100)
  end
end
