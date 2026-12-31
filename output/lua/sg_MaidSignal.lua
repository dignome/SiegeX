-- siegex for build 347: makes a class tell every ns2siege_funcmaid volume when one of its
-- entities is placed, so the volume can remove it if its door is still shut.

Script.Load("lua/sg_Config.lua")
Script.Load("lua/Mixins/SignalEmitterMixin.lua")

function SiegeAddMaidSignal(class)

    local stockOnInitialized = class.OnInitialized
    function class:OnInitialized()

        InitMixin(self, SignalEmitterMixin)
        stockOnInitialized(self)

        if Server and kSiegeConfig.maidCleanup then
            local id=self:GetId()
            for _,volume in ientitylist(Shared.GetEntitiesWithClassname("FuncMaid")) do
                if not rawequal(Shared.GetEntity(id),self) then break end
                if volume.CheckPlacement and volume.worldToObjCoords then volume:CheckPlacement(self) end
            end
        end

    end

end
