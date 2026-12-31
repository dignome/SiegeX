-- Use the resting model for interaction throughout the full control cycle.
-- BaseModelMixin replicates the server's model, graph and animation state.
local function validGraph(path)
    if not path or path=="" then return false end
    if path:lower():match("%.animation_graph$") and GetFileExists(path) then
        local index=Shared.GetAnimationGraphIndex(path)
        if index and index~=0 and Shared.GetAnimationGraph(index) then return true end
    end
    Shared.Message("[siegex] Cannot load control animation graph "..tostring(path))
    return false
end

function SXInitControl(self)
    self.scale=Vector(1,1,1)
    self.sxHalf,self.sxCenter=Vector(0,0,0),Vector(0,0,0)
end

function SXConfigureControl(self,defaultModel,defaultActive)
    local path=self.model
    local model=SXLoadMapModel(path)
    local missing=not model and path and path~=""
    if not model then
        path=defaultModel
        model=SXLoadMapModel(path)
    end
    self.sxModelName=path
    SXConfigureBounds(self,model,defaultActive and path==defaultModel)
    if not missing and validGraph(self.actionGraph) then
        self.sxInput=self.actionInput and self.actionInput~="" and self.actionInput or "activate"
        self:SetModel(path,self.actionGraph)
        self:SetUpdates(true,kRealTimeUpdateRate)
    else
        if not missing and SXLoadMapModel(self.activeModel) then
            self.sxActiveModel=self.activeModel
        elseif path==defaultModel then
            self.sxActiveModel=defaultActive
        end
        self:SetModel(path)
    end
end

function SXControlAnimationInput(self,mixin)
    if self.sxInput then
        mixin:SetAnimationInput(self.sxInput,(self.sxActiveUntil or 0)>Shared.GetTime())
    end
end

function SXActivateControl(self,hold)
    if self.sxInput then
        local pulse=tonumber(self.actionPulse) or .2
        local duration=pulse>0 and pulse or (hold>0 and hold or .2)
        local now=Shared.GetTime()
        -- A second valid press can arrive before a short pulse ends.
        if (self.sxActiveUntil or 0)>now then self:ResetAnimationGraphState() end
        self.sxActiveUntil=now+duration
    elseif self.sxActiveModel and hold>0 then
        self:SetModel(self.sxActiveModel)
    end
end

function SXRestoreControl(self,reset)
    if self.sxInput then
        if reset or (tonumber(self.actionPulse) or .2)<=0 then
            self.sxActiveUntil=nil
            self:SetAnimationInput(self.sxInput,false)
            if reset then self:ResetAnimationGraphState() end
        end
    elseif self.sxActiveModel then
        self:SetModel(self.sxModelName)
    end
end

function SXControlNoPhysics()
    return false
end
