-- siegex for build 347: infestation stays out of ns2siege_funcmaid volumes while their door is shut.
--
-- Infestation is a disc around a hive, a cyst or another alien structure, laid on whatever
-- surface lies within a metre of the disc's plane. Walls and shut doors mean nothing to it: on
-- sg_trimsiege the three hives' discs (20 m) lie over the ramps of the siege room that runs
-- between them, and a cyst by the front door spreads onto the marines' floor beyond it.
--
-- While a cleanup volume is active (type 0: until the front doors open, type 1: until the siege
-- doors open) and its blockInfestation is not false:
--   - nothing inside it is on infestation (server and client),
--   - no infestation is drawn inside it (client); when the door opens, the infestation that was
--     cut is drawn again in full.
-- kSiegeConfig.maidBlocksInfestation = false turns it off.

Script.Load("lua/sg_Config.lua")

if not Infestation then
    return
end

-- The volumes that block right now, looked up once a second.
local volumes = { }
local volumesAt = -1000
local revision
local volumesKey = ""

local function GetVolumes()

    local now = Shared.GetTime()
    if revision==SiegeXMaidRevision and now - volumesAt < 1 and now >= volumesAt then
        return volumes
    end
    volumesAt,revision = now,SiegeXMaidRevision

    local list = { }
    local key = ""

    if kSiegeConfig.maidBlocksInfestation ~= false then
        for _, maid in ientitylist(Shared.GetEntitiesWithClassname("FuncMaid")) do
            if maid.worldToObjCoords and maid.GetBlocksInfestation and maid:GetBlocksInfestation() then
                list[#list + 1] = maid
                key = key .. maid:GetId() .. ","
            end
        end
    end

    volumes = list
    volumesKey = key=="" and "" or tostring(revision)..":"..key
    return volumes

end

-- Let the commander skip chain calculations when no protected volumes are active.
function SiegeHasInfestationBlocks()
    return #GetVolumes() > 0
end

-- Is this point inside a volume that keeps infestation out at the moment?
function SiegeGetInfestationBlocked(point)

    local list = GetVolumes()
    for index = 1, #list do
        local maid = list[index]
        if maid.worldToObjCoords and maid:GetIsPointInside(point) then
            return true
        end
    end

    return false

end

-- Not on infestation inside a volume.
local stockPatchOnInfestation = Infestation.GetIsPointOnInfestation

function Infestation:GetIsPointOnInfestation(point)
    return stockPatchOnInfestation(self, point) and not SiegeGetInfestationBlocked(point)
end

local stockOnInfestation = GetIsPointOnInfestation

if stockOnInfestation then

    function GetIsPointOnInfestation(point)
        return stockOnInfestation(point) and not SiegeGetInfestationBlocked(point)
    end

end

-- Infestation that grows over something tells it "you are on infestation" without asking.
if Server and InfestationTrackerMixin and InfestationTrackerMixin.UpdateInfestedState then

    local stockUpdateInfestedState = InfestationTrackerMixin.UpdateInfestedState

    function InfestationTrackerMixin:UpdateInfestedState(onInfestation)

        if onInfestation and SiegeGetInfestationBlocked(self:GetOrigin()) then
            onInfestation = false
        end

        return stockUpdateInfestedState(self, onInfestation)

    end

end

if Client then

    -- The infestation patches that had blobs taken out.
    local cut = { }
    setmetatable(cut, { __mode = "k" })

    local stockGenerateBlobs = Infestation.GenerateBlobs

    function Infestation:GenerateBlobs()

        stockGenerateBlobs(self)

        if #GetVolumes() == 0 then
            return
        end

        local kept = { }
        local blobs = self.blobCoords
        for index = 1, #blobs do
            if not SiegeGetInfestationBlocked(blobs[index].origin) then
                kept[#kept + 1] = blobs[index]
            end
        end

        if #kept ~= #blobs then
            self.blobCoords = kept
            cut[self] = true
        end

    end

    -- A door opened (or a round began): everything that was cut, and everything that may have to
    -- be cut now, is laid out again.
    local lastKey = ""
    local known = { }
    setmetatable(known, { __mode = "k" })

    local stockInitialize = Infestation.Initialize

    function Infestation:Initialize()
        stockInitialize(self)
        known[self] = true
    end

    -- Keep weak keys so the queue cannot retain discarded infestation patches.
    local function queue() return setmetatable({}, {__mode="k"}) end
    local near,visible,other=queue(),queue(),queue()
    local function touches(patch)
        -- Conservative sphere around each bottom-anchored trigger. Exact blob
        -- clipping remains in GenerateBlobs; never omit a previously cut patch.
        local origin=patch.coords.origin
        for _,maid in ipairs(volumes) do
            if not origin or not maid.scale or not patch.maxRadius then return true end
            local half=maid.scale*.2395
            local range=half:GetLength()+patch.maxRadius+2
            if (origin-maid:GetOrigin()-Vector(0,half.y,0)):GetLengthSquared()<=range*range then return true end
        end
        return false
    end
    local lastCheck=-1000
    Event.Hook("UpdateClient",function()
        local now=Shared.GetTime()
        if now<lastCheck or now-lastCheck>=.25 or revision~=SiegeXMaidRevision then
            lastCheck=now
            GetVolumes()
            if volumesKey~=lastKey then
                lastKey=volumesKey
                local camera=GetRenderCameraCoords and GetRenderCameraCoords()
                near,visible,other=queue(),queue(),queue()
                for patch in pairs(known) do
                    if not patch.destroyed and patch.coords and (cut[patch] or
                        (lastKey~="" and patch.blobCoords and #patch.blobCoords>0 and touches(patch))) then
                        local list=other
                        if patch.visible then
                            list=visible
                            if camera and patch.coords.origin and
                                (patch.coords.origin-camera.origin):GetLengthSquared()<900 then list=near end
                        end
                        list[patch]=true
                    end
                end
            end
        end
        -- Stock drains one full regeneration per frame.
        local pending=next(near) and near or next(visible) and visible or other
        local patch=next(pending)
        if patch then
            pending[patch]=nil
            if not patch.destroyed and patch.coords then
                cut[patch]=nil
                patch.blobCoords={}
                patch.qualityLoaded=nil
                patch:SetCoords(patch.coords)
            end
        end
    end)
end
