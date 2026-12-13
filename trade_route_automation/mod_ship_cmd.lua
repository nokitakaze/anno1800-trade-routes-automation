local Anno = require("trade_route_automation/anno_interface");
local async = require("trade_route_automation/utils_async");

local ShipCmd = {};
local UNLOAD_STALL_SECONDS = 15;

--- An unload leg may override a stale movement flag, but only in its destination area.
---@param unloadAreaID? AreaID
---@return boolean usedStallWorkaround
function ShipCmd.MoveShipToAsync(oid, x, y, unloadAreaID)
    Anno.Ship_MoveTo(oid, x, y)
    async.sleep(1)

    while true do
        local stationarySince, stalled
        async.await(function()
            if not Anno.Ship_IsMoving(oid) then
                return true
            end
            if unloadAreaID == nil or not Anno.Ship_IsStationaryAtArea(oid, unloadAreaID) then
                stationarySince = nil
                return false
            end

            local now = os.time()
            if stationarySince == nil or now < stationarySince then
                stationarySince = now
            end
            stalled = now - stationarySince >= UNLOAD_STALL_SECONDS
            return stalled
        end)

        if unloadAreaID == nil or not stalled or not Anno.Ship_IsMoving(oid) then
            return false
        end
        -- A wait condition is evaluated one scheduler tick before the coroutine resumes.
        -- Recheck before cancelling an order that may have started moving in the meantime.
        if Anno.Ship_IsStationaryAtArea(oid, unloadAreaID) then
            Anno.Ship_Stop(oid)
            return true
        end
    end
end

function ShipCmd.WaitUntilShipStops(oid)
    async.await(function()
        return not Anno.Ship_IsMoving(oid)
    end)
end

function ShipCmd.WaitUntilShipMoves(oid, timeout)
    local ticks = 0
    async.await(function()
        ticks = ticks + 1
        if timeout and ticks >= timeout then
            return true -- Timeout reached
        end
        return Anno.Ship_IsMoving(oid)
    end)
    return ticks < (timeout or math.huge) -- Returns false if timed out
end

return ShipCmd
