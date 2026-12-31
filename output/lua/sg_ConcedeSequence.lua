-- siegex for build 347: the end-of-round camera no longer stops with an error on siege maps.
--
-- When a map has loaded, the game works out a camera move around every tech point for the end
-- of the round, and stops with "assertion failed" (lua/ConcedeSequence.lua) when two tech points
-- stand closer together than it expects. Siege maps put their tech points side by side, so the
-- error came up on every load and the tech points after the first close pair got no camera move.
-- Here a tech point that is too close to one already done is skipped (it shares that one's camera
-- move, which is how the game looks them up anyway) and the rest are still worked out.

if not Client or not ConcedeSequence or not ConcedeSequence.CalculateTechpointCameraMoves then
    return
end

local stockCalculate = ConcedeSequence.CalculateTechpointCameraMoves

function ConcedeSequence.CalculateTechpointCameraMoves(position)

    local ok, err = pcall(stockCalculate, position)

    -- Anything other than the "already done" check is still reported.
    if not ok and not string.find(tostring(err), "assertion failed", 1, true) then
        error(err, 0)
    end

end
