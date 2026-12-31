-- Only for SiegeX-owned callbacks and resources. Never patch the engine or TEH classes.
if SiegeXLifetime then return end
local L={}
SiegeXLifetime=L
-- Counts the rounds of this map (server, NS2Gamerules:ResetGame). A part that switched itself off after an
-- error keeps the number and is back in the next round.
L.round=0

function L.try(label,fn,...)
    local ok,result=pcall(fn,...)
    if not ok then Shared.Message("[SiegeX] "..label..": "..tostring(result)) end
    return ok,result
end

function L.live(ref)
    if not ref then return end
    local ent=Shared.GetEntity(ref.id)
    if ent and rawequal(ent,ref.entity) then return ent end
end

if Client then
    -- A non-nil wrapper may outlive its playing event. Never keep writing
    -- to it after a failed check, even if the engine only logged the error.
    function L.playing(sound)
        if not sound then return false end
        local ok,playing=pcall(sound.GetIsPlaying,sound)
        return ok and playing
    end

    function L.volume(sound,value)
        if not L.playing(sound) then return false end
        local ok,result=pcall(sound.SetVolume,sound,value)
        return ok and result~=false
    end

    function L.sound(sound)
        if not sound then return end
        if L.playing(sound) then pcall(sound.Stop,sound) end
        L.try("destroy sound",Client.DestroySoundEffect,sound)
    end
end

if not Server then return end

-- Replace can invalidate the old player even if a subsequent mod hook fails.
-- Recover only a completed handoff to the expected class on the same client.
function L.replace(player,name,team,keep,pos,extra)
    local client=Server.GetOwner(player)
    if not client or not rawequal(client:GetControllingPlayer(),player) then return end
    local ok,result=L.try("replace "..name,player.Replace,player,name,team,keep,pos,extra)
    local nextPlayer=client:GetControllingPlayer()
    if not nextPlayer or rawequal(nextPlayer,player) or (ok and result and not rawequal(nextPlayer,result))
        or not rawequal(Shared.GetEntity(nextPlayer:GetId()),nextPlayer)
        or nextPlayer:GetTeamNumber()~=team or nextPlayer:GetMapName()~=name then return end
    return nextPlayer
end

function L.deferUse(self,player)
    if self.sxRecipient or not self:GetIsValidRecipient(player) then return end
    self.sxRecipient={id=player:GetId(),entity=player,owner=Server.GetOwner(player),team=player:GetTeamNumber()}
    self:AddTimedCallback(self.OnUseDeferred,0)
end

function L.recipient(self)
    local ref=self.sxRecipient
    self.sxRecipient=nil
    local player=L.live(ref)
    if player and ref.owner and Server.GetOwner(player)==ref.owner and player:GetTeamNumber()==ref.team
        and rawequal(ref.owner:GetControllingPlayer(),player) and self:GetIsValidRecipient(player) then
        return player
    end
end
