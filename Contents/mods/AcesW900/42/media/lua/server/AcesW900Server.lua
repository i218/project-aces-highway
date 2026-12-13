require "AcesW900"
local M = AcesW900

if isServer() then
    function M.publishCargoView(trailer, result, reserveCan, status, packed)
        sendServerCommand(M.channel, "result", {
            trailer = trailer:getId(), action = "view", result = result,
            reserveCan = reserveCan, cargoStatus = status, packed = packed,
        })
    end
end

Events.OnClientCommand.Add(function(module, action, player, args)
    if module ~= M.channel or not player then return end
    local result, reserveCan, cargoStatus, packed = M.handle(player, action, args)
    sendServerCommand(player, M.channel, "result", {
        trailer = type(args) == "table" and tonumber(args.trailer) or nil,
        slot = type(args) == "table" and args.slot or nil,
        action = action, result = result, reserveCan = reserveCan, cargoStatus = cargoStatus, packed = packed,
    })
end)
