-- A search around a point that is not a number makes the engine write an error, and one broken
-- bot or entity does that several times a tick until it dies. Such a search finds nothing, so
-- answer that at once and write down who asked, a few times per map, so it can be tracked down.
if not Server or SiegeXRangeGuard or not Shared.GetEntitiesWithTagInRange then return end
SiegeXRangeGuard=true

local native=Shared.GetEntitiesWithTagInRange
local told,seen=0,{}
function Shared.GetEntitiesWithTagInRange(tag,origin,range,filter,results)
    -- Only NaN differs from itself.
    if origin and (origin.x~=origin.x or origin.y~=origin.y or origin.z~=origin.z) then
        if told<5 then
            local ok,trace=pcall(debug.traceback,"",2)
            trace=ok and tostring(trace) or "no trace"
            if not seen[trace] then
                seen[trace]=true
                told=told+1
                Shared.Message("[siegex] Search for "..tostring(tag).." around an invalid point skipped. Asked by:"..trace)
            end
        end
        return results or {}
    end
    return native(tag,origin,range,filter,results)
end
