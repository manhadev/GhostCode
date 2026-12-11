-- ASCII banner shown when the Luau entry point starts.

local M = {}

M.BANNER = [[
  ____ _               _    ____          _
 / ___| |__   ___  ___| |_ / ___|___   __| | ___
| |  _| '_ \ / _ \/ __| __| | _ \ \ / / |/ _ \
| |_| | | | |  __/ (__| |_| |   / V  V /|  __/
 \____|_| |_|\___/|___/\__/_|_|_\_/\_/|_|\___|
]]

M.GHOST = [[
       .-""-.
      /  _  \
     |  (_)  |
      \     /
       `---'
]]

function M.print()
	print(M.BANNER)
	print(M.GHOST)
end

return M