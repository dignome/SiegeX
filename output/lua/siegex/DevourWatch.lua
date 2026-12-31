-- Client. Takes out two things that can only do harm while an Onos has a marine swallowed:
-- * TEH switches the sound geometry of the whole map on or off again with every picture while he is inside.
-- * A hit effect at a broken position (not a number) would be drawn, with its light, decal and tracer.
if not Client then return end

local kAgain = 1            -- the same sound switch is passed on again after this many seconds, should the game have changed it

local function broken(v) return not v or v.x ~= v.x or v.y ~= v.y or v.z ~= v.z end

local setGeometry = Client.SetSoundGeometryEnabled
if setGeometry then
    local last, at
    function Client.SetSoundGeometryEnabled(on, ...)
        local now = Shared.GetSystemTimeReal()
        if last == on and at and now >= at and now - at < kAgain then return end
        last, at = on, now
        return setGeometry(on, ...)
    end
end

-- Once everything is loaded: both functions are the game's own and come later than this file.
Event.Hook("LoadComplete", function()
    local effect, tracer = rawget(_G, "HandleHitEffect"), rawget(_G, "CreateTracer")
    if effect then
        function HandleHitEffect(position, ...)
            if broken(position) then return end
            return effect(position, ...)
        end
    end
    if tracer then
        function CreateTracer(from, to, ...)
            if broken(from) or broken(to) then return end
            return tracer(from, to, ...)
        end
    end
end)
