-- Small corrections to published maps whose level file cannot be changed here. The server keeps the map's
-- entities in a list and creates them once the whole map is read, so a value changed now is the one used,
-- and the clients get it with the entity. A correction only applies while the entity still is as published:
-- a map its author fixes later is left alone.
if not Server and not Client then return end

local kNear=0.05
local fixes=
{
    sg_bumrush=
    {
        -- "Siege" ends 2.6 m short of the room's west wall (x -18.4), where the power node hangs
        -- (-17.88, -6.91, 0.3). So the node was in no location and powered nothing in the room.
        -- West edge to x -18.6, the other sides as they were.
        { class="location", name="Siege", origin={-11.0245,-8.548,0.7239}, scale={19.985,67.9272,71.8922},
          west=-18.6, note="Siege location widened to its power node" },
    },
}
SiegeXMapFixes=fixes

local kHalf=0.2395      -- half extent for one unit of scale (TriggerMixin:SetBox)
-- The client keeps the location boxes for the lights of a room (GetLightsForLocation). Its own hook has
-- usually stored the old box by now: the one whose middle is the old origin gives way to the new one.
local function clientBox(values,old)
    local list=Client.locationList and Client.locationList[values.name]
    for i,box in ipairs(list or {}) do
        local p=box:TransformPoint(old)
        if math.abs(p.x)<.001 and math.abs(p.y)<.001 and math.abs(p.z)<.001 then
            local coords=values.angles:GetCoords(values.origin)
            coords.xAxis=coords.xAxis*values.scale.x*kHalf
            coords.yAxis=coords.yAxis*values.scale.y*kHalf
            coords.zAxis=coords.zAxis*values.scale.z*kHalf
            list[i]=coords:GetInverse()
        end
    end
end
local function near(v,t)
    return v~=nil and math.abs(v.x-t[1])<kNear and math.abs(v.y-t[2])<kNear and math.abs(v.z-t[3])<kNear
end
Event.Hook("MapLoadEntity",function(class,group,values)
    local list=fixes[Shared.GetMapName()]
    if not list then return end
    for _,fix in ipairs(list) do
        if class==fix.class and values.name==fix.name and near(values.origin,fix.origin) and near(values.scale,fix.scale) then
            local origin,scale=values.origin,values.scale
            local east=origin.x+scale.x*kHalf
            values.origin=Vector((east+fix.west)/2,origin.y,origin.z)
            values.scale=Vector((east-fix.west)/2/kHalf,scale.y,scale.z)
            if Client then clientBox(values,origin)
            else Shared.Message("[siegex] Map fix: "..fix.note) end
        end
    end
end)
