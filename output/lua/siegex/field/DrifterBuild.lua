-- Drifters build a hive from the edge of its pit. The game has a Drifter start only within 3 m of the hive's middle.
-- On sg_cave the hives hang over square pits without pathing floor, 3.1 m from the middle to the edge: the Drifter
-- hovered there at 3.3 m and never began, and the hive took six minutes by itself.
local F = SiegeXFieldBots
if not Server or not Drifter or not Drifter.ProcessGrowOrder or kSiegeConfig.botHiveBuild == false then return end

local kGame = 3             -- metres from the middle at which the game's own code builds
local kAside = 4.7          -- the corner of such a pit
local kUp = 3.5

local grow = Drifter.ProcessGrowOrder
function Drifter:ProcessGrowOrder(moveSpeed, deltaTime)
    local order = self:GetCurrentOrder()
    local hive = order and Shared.GetEntity(order:GetParam())
    if hive and hive:isa("Hive") and hive:GetIsAlive() and not hive:GetIsBuilt() and hive.RefreshDrifterConstruct and F.enabled() then
        local to = hive:GetOrigin() - self:GetOrigin()
        if to:GetLength() > kGame and to:GetLengthXZ() <= kAside and math.abs(to.y) <= kUp then
            self:SmoothTurn(deltaTime, GetNormalizedVector(to), 0)
            hive:RefreshDrifterConstruct()
            self.constructing = true
            return
        end
    end
    return grow(self, moveSpeed, deltaTime)
end
