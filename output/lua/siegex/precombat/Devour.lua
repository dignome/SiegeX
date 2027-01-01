-- Devour in the pre-combat arena, TEH's and SiegeX++'s, always with the axe (siegex/DevourAxe.lua asks P.swallowing).
-- Both make a new player of the swallowed marine, and another one when he comes out. Here he keeps his place through
-- that: his session goes along (current() in Server.lua), his axe hurts the Onos like any hit in the arena, being
-- digested is a death for show as every other, and when he gets out he has what he had.
-- Swallowing, digesting, his blows and spitting him out stay the mod's own. Loaded by precombat/Server.lua.
function SiegeXArenaDevour(H)
    local P=SiegeXPractice
    local current,session=H.current,H.session

    local function inside(p)
        return p and (p:isa("DevouredPlayer") or p:isa("SiegeDevouredPlayer")) or false
    end
    P.swallowed=inside

    -- The weapon of this Onos that holds somebody, or that very marine.
    local function holds(onos,marine)
        for _,name in ipairs({"Devour","SiegeDevour"}) do
            local cls=rawget(_G,name)
            local w=cls and onos and onos:isa("Onos") and onos:GetWeapon(cls.kMapName)
            if w and w.eatingPlayerId and w.eatingPlayerId==marine:GetId() then return w end
        end
    end
    local function empty(w)
        if not w then return end
        if w.OnDevourEnd then w:OnDevourEnd() return end
        w.eatingPlayerId,w.devouringScalar,w.lastDevourTime=0,0,nil
        w.timeDevourEnd=Shared.GetTime()+(Devour.kEatCoolDown or 1)
    end

    -- What he carries, to have it again afterwards.
    local function gear(p)
        local g={class=p:isa("JetpackMarine") and JetpackMarine.kMapName or Marine.kMapName,weapons={},pack=p.siegeJumpPack,
            proto=p.GetPrototypeUpgradeList and p:GetPrototypeUpgradeList() or {}}
        local active=p:GetActiveWeapon()
        ForEachChildOfType(p,"Weapon",function(w) g.weapons[#g.weapons+1]={name=w:GetMapName(),active=w==active} end)
        return g
    end
    local function dress(s,p)
        local g=s.gear
        s.gear,s.swallowed,s.holder,s.at,s.digested=nil,nil,nil,nil,nil
        if not g then return end
        p:DestroyWeapons()
        local held
        for _,item in ipairs(g.weapons) do
            p:GiveItem(item.name,false)
            if item.active then held=item.name end
        end
        if held then p:SetActiveWeapon(held) end
        if g.pack and SiegeJumpPackGive then SiegeJumpPackGive(p) end
        H.prototype(p,g.proto)
        p:SetMaxArmor(p:GetArmorAmount(3))
        H.reload(p)
    end

    -- Swallows him the mod's own way ("how"). Outside the arena nothing is different. Nothing happens to one who waits,
    -- is protected or is in his own end.
    function P.swallow(marine,onos,how)
        if not P.room or not (P.inside(marine) or P.inside(onos)) then return how() end
        local a,b=session(onos),session(marine)
        if not a or not b or a.team==b.team or a.waitEnds or b.waitEnds or b.swallowed or H.protected(b) or P.safe(marine)
            or marine:isa("Exo") then return end
        H.dropShield(b)
        b.gear=gear(marine)
        if b.gear.pack and SiegeJumpPackTake then SiegeJumpPackTake(marine) end
        marine:DestroyWeapons()          -- or they would lie about in the arena
        b.swallowed,b.holder,b.at=true,a,Vector(onos:GetOrigin())
        P.swallowing=true
        local ok,result=pcall(how)
        P.swallowing=false
        if not ok then Shared.Message("[SiegeX] Devour in pre-combat: "..tostring(result)) end
        local p=current(b)
        if not inside(p) then            -- it did not work out
            if p then dress(b,p) else b.gear,b.swallowed=nil,nil end
            return
        end
        return ok and result or nil
    end

    -- His health has run out in there. The mod is in the middle of its work, so the rest waits for the tick.
    function P.digest(target,attacker)
        local s=session(target)
        if not s or not s.swallowed or not inside(target) then return false end
        s.digested=s.digested or true
        return true
    end

    -- He leaves the arena, or the server: the Onos has nobody inside any more.
    function P.letGo(s)
        local p=s.swallowed and current(s)
        if p and inside(p) then empty(holds(s.holder and current(s.holder),p)) end
        s.gear,s.swallowed,s.holder,s.at,s.digested=nil,nil,nil,nil,nil
    end

    -- Every tick of the arena for one who is, or was until now, inside.
    return function(s,p,now)
        s.active=now                                    -- not AFK: he has nothing to press but his axe
        if not inside(p) then dress(s,p) return end     -- the mod has let him out
        local onos=s.holder and current(s.holder)
        local w=holds(onos,p)
        if s.digested then
            local holder,class=s.holder,s.gear and s.gear.class or Marine.kMapName
            local icon=w and w.GetDeathIconIndex and w:GetDeathIconIndex()
            empty(w)
            H.won(s,holder,onos,p,icon)
            local marine=H.avatar(s,class,H.spawn(s.team))
            if not marine then error("no new body for a digested marine") end
            dress(s,marine)
            H.refill(marine)
            H.wait(s,marine)
        elseif not w or s.holder.waitEnds then
            -- The Onos is gone, died (and is at its own end by now) or has lost him: out, where it last was.
            local hp,armor,at=p:GetHealth(),p:GetArmor(),s.at
            empty(w)
            local marine=H.avatar(s,s.gear and s.gear.class or Marine.kMapName,at and H.clearFloor(at) or at or H.spawn(s.team))
            if not marine then error("no new body for a marine let out") end
            dress(s,marine)
            marine:SetHealth(math.max(1,hp))
            marine:SetArmor(armor)
            if marine.DevourEscape then marine:DevourEscape() end
        else
            s.at=Vector(onos:GetOrigin())
        end
    end
end

-- TEH's Devour. SiegeX++ does the same with its own (siegexpp/Arena.lua).
local stock=rawget(_G,"Devour") and Devour.DevourPlayer
if stock then
    function Devour:DevourPlayer(marine,...)
        local rest={...}
        local onos,own=self:GetParent(),self.eatingPlayerId
        SiegeXPractice.swallow(marine,onos,function() return stock(self,marine,unpack(rest)) end)
        -- Refused in the arena: it has nobody inside after all.
        if self.eatingPlayerId==own and rawequal(Shared.GetEntity(own),marine) then self.eatingPlayerId=0 end
    end
end
