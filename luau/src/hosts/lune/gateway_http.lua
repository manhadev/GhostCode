--!nocheck
--[[
    Lune backend for the GhostCode gateway client (Termux/Android).

    Lune's net.request returns:
        ok, statusCode, statusMessage, headers, body

    The gateway client expects a backend to return:
        status, body
]]

local net = require("@lune/net")

return function(request)
	local ok, response = pcall(net.request, {
		url = request.Url,
		method = request.Method or "GET",
		headers = request.Headers or {},
		body = request.Body,
	})

	if not ok then
		return { status = 0, body = tostring(response) }
	end

	return {
		status = tonumber(response.statusCode) or 0,
		body = response.body or "",
	}
end