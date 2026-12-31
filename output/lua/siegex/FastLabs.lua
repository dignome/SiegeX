-- With TEH: the marine bot commander's way to the Jetpack and the Exosuit Prototype Lab. An Armory at once and the
-- Advanced Armory as soon as it stands; then two Prototype Labs and an upgrade for each, so that both are ready at
-- botMarineLabsReady seconds into the round. Not sooner: marines in Exos build nothing, and with the labs ready at
-- 1:21 all bots wore one before the front Phase Gate stood (finished 3:02 instead of 1:43).
-- TEH's own plan has them, but far down its list, and it counts how often it thought of a step instead of how often it
-- ordered it: while the commander places its first Extractors the Armory is "tried" eight times and rests for a minute
-- (sg_supersiege9001: Armory at 0:26, Advanced Armory at 2:00, Jetpack lab at 3:04, Exosuit lab at 4:05).
-- With botMarineFastLabs off TEH keeps its own order, and only the Jetpack lab has a latest time: botMarineJetpacksBefore
-- seconds before the front doors open. What is still missing for it then is ordered here, step by step.
-- Everything is bought through the commander's own brain, so prices, supply and SiegeX's purchase rules hold.
local config=kSiegeConfig
if not Server then return end

local kStep=0.5
local kNear=30              -- a lab this near the Command Station is the base's
local kNearArmory=18
local kBuildDist=15         -- TEH's own distance for buildings of the base
local kArmoryHold=120       -- seconds of the round the first Armory is kept free for its upgrade
local kLongest=240          -- this long after the labs are due TEH's plan goes on alone, but never before 8:00
local kLabsBefore=60        -- the labs are ordered so long before they are due: 20 to 45 s to build them
local kUpgradeTime=10       -- what an upgrade takes (TEH's kSiegeResearchTime)

local M={}
SiegeXFastLabs=M
local function T(name) return rawget(kTechId,name) end
local kUpgrades={ { "JetpackProtoUpgrade", "JetpackPrototypeLab" }, { "ExosuitProtoUpgrade", "ExosuitPrototypeLab" } }

-- So many of each are bought in a round at most, should they be lost or stand where they are not counted.
local kMost=4
local round,finished,ordered
-- Without the early setting more time is left, since this time is the last one: 90 s for the lab, 20 s for the Advanced
-- Armory and 30 s for an Armory, in seconds before the Jetpack lab is due.
local kLate={ labs=90, advanced=110, armory=140 }
local function upgradeTime() return tonumber(rawget(_G,"kSiegeResearchTime")) or kUpgradeTime end
-- When each step is due, in seconds of the round. early: SiegeX's own order, and TEH's plan waits for it.
function M.times(rules)
    local early=config.botMarineFastLabs~=false
    local before=tonumber(config.botMarineJetpacksBefore)
    local latest=before and math.max(0,(tonumber((rules:GetSiegeDoorTimes())) or math.huge)-before) or math.huge
    if early then
        local ready=math.min(tonumber(config.botMarineLabsReady) or 150,latest)
        return { early=true, ready=ready, armory=0, advanced=0, labs=ready-kLabsBefore, upgrade=ready-upgradeTime(), wanted=2 }
    end
    return { ready=latest, armory=latest-kLate.armory, advanced=latest-kLate.advanced, labs=latest-kLate.labs, upgrade=latest-kLate.labs, wanted=1 }
end
local function running(rules)
    if config.botMarineFastLabs==false and not config.botMarineJetpacksBefore or not rawget(_G,"MarineComPlan") or not T("JetpackProtoUpgrade") or not T("ExosuitProtoUpgrade") then return false end
    local start=rules:GetGameStartTime()
    if round~=start then round,finished,ordered=start,false,{} end
    if finished or Shared.GetTime()-start>math.max(480,M.times(rules).ready+kLongest) then return false end
    local _,siege,sudden=SiegeXBotPhase(rules)
    return not siege and not sudden
end
local function homeOf(rules)
    local point=rules:GetTeam1().startTechPoint
    return point and point:GetOrigin()
end
local function own(class,home,range)
    local list={}
    for _,ent in ipairs(GetEntitiesForTeamWithinRange(class,kTeam1Index,home,range)) do
        if ent:GetIsAlive() and not (SiegeXPractice and SiegeXPractice.inside(ent)) then list[#list+1]=ent end
    end
    return list
end
local function working(host)
    local id=host.GetResearchingId and host:GetResearchingId()
    return id and id~=kTechId.None and id or nil
end
-- Which of the two there are or are on their way, and the plain labs left for the others.
local function labs(home)
    local have,plain,busy={},{},0
    for _,lab in ipairs(own("PrototypeLab",home,kNear)) do
        local id,doing=lab:GetTechId(),working(lab)
        for _,step in ipairs(kUpgrades) do
            if id==T(step[2]) then have[step[1]]="done" elseif doing==T(step[1]) then have[step[1]]=have[step[1]] or "coming" end
        end
        if id==kTechId.PrototypeLab then
            if doing then busy=busy+1 else plain[#plain+1]=lab end
        end
    end
    return have,plain,busy
end
local function advanced(com,home)
    if com:GetTechTree():GetHasTech(kTechId.AdvancedArmory) then return "done" end
    for _,armory in ipairs(own("Armory",home,kNearArmory)) do
        if working(armory)==kTechId.AdvancedArmoryUpgrade then return "coming" end
    end
end

-- What TEH's plan has to leave alone meanwhile: labs before their time, other research at the Armory before its upgrade, a second lab of the
-- same kind, and the Cannon lab, which would take the plain lab the Exosuit lab is to come from.
function M.holds(com,id)
    local rules=GetGamerules()
    if not rules or not rules:GetGameStarted() or not running(rules) then return false end
    local home=homeOf(rules)
    if not home then return false end
    local times,played=M.times(rules),Shared.GetTime()-round
    if id==kTechId.ShotgunTech or id==kTechId.MinesTech or id==kTechId.GrenadeTech or id==T("CombatBuilderTech") then
        return played>=times.advanced and played<times.advanced+kArmoryHold and not advanced(com,home)
    end
    if not times.early and played<times.armory then return false end
    -- The labs and their upgrades in their time, for TEH's plan too.
    if id==kTechId.PrototypeLab then return times.early and played<times.labs end
    -- One is enough: TEH ordered it a second time in the moment the first was done.
    if id==kTechId.AdvancedArmoryUpgrade then return advanced(com,home)~=nil end
    if id==T("CannonProtoUpgrade") then
        local have=labs(home)
        return not (have[kUpgrades[1][1]] and (have[kUpgrades[2][1]] or not times.early))
    end
    for i,step in ipairs(kUpgrades) do
        if id==T(step[1]) then
            local have=labs(home)
            if not times.early then return i==1 and have[step[1]]~=nil or i==2 and not have[kUpgrades[1][1]] end
            return played<times.upgrade or have[step[1]]~=nil
        end
    end
    return false
end
-- Marines and MACs build these labs before the front's sentries.
function M.active()
    local rules=GetGamerules()
    return rules~=nil and rules:GetGameStarted() and running(rules) and Shared.GetTime()-round>=M.times(rules).labs
end

local function note(text)
    if SiegeXBotDebug then SiegeXBotDebug.note(1,"fast labs: "..text) end
end
local function build(com,brain,home,id)
    local stations=own("CommandStation",home,6)
    local around=stations[1] and stations[1]:GetOrigin() or home
    if not com:GetTechTree():GetTechNode(id) or (ordered[id] or 0)>=kMost then return end
    local pos=GetRandomBuildPosition(id,around,kBuildDist)
    if pos and brain:ExecuteTechId(com,id,pos,com) then
        ordered[id]=(ordered[id] or 0)+1
        note("ordered "..EnumToString(kTechId,id))
    end
end
local function research(com,brain,host,name)
    if working(host) or not GetIsUnitActive(host) then return end
    if brain:ExecuteTechId(com,T(name),Vector(0,0,0),host) then note("ordered "..name) return true end
end

function M.update()
    if not SiegeXMarineCommander then return end
    local com,brain,rules=SiegeXMarineCommander()
    if not com or not brain or not brain.ExecuteTechId or not running(rules) then return end
    local home=homeOf(rules)
    if not home then return end
    local times,played=M.times(rules),Shared.GetTime()-round
    if played<times.armory then return end
    local state=advanced(com,home)
    if not state then
        local list=own("Armory",home,kNearArmory)
        if #list==0 then return build(com,brain,home,kTechId.Armory) end
        if played<times.advanced then return end
        for _,armory in ipairs(list) do
            if armory:GetIsBuilt() and research(com,brain,armory,"AdvancedArmoryUpgrade") then return end
        end
        return
    end
    if state~="done" or played<times.labs then return end
    local have,plain,busy=labs(home)
    local missing={}
    for i=1,times.wanted do if not have[kUpgrades[i][1]] then missing[#missing+1]=kUpgrades[i][1] end end
    if #missing==0 then
        for i=1,times.wanted do if have[kUpgrades[i][1]]~="done" then return end end
        finished=true
        note(times.early and "both labs are ready" or "the Jetpack lab is ready")
        return
    end
    local n=0
    for _,lab in ipairs(plain) do
        if played>=times.upgrade and lab:GetIsBuilt() and missing[n+1] and research(com,brain,lab,missing[n+1]) then n=n+1 end
    end
    if #plain<#missing then build(com,brain,home,kTechId.PrototypeLab) end
end

local nextAt=0
Event.Hook("UpdateServer",function()
    local now=Shared.GetTime()
    if now<nextAt and nextAt-now<=kStep then return end
    nextAt=now+kStep
    M.update()
end)
