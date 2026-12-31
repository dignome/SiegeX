-- Player includes ControllerMixin before its network schema is linked.
-- The air deadline belongs only to the owner. Crossing counters let a
-- snapshot include both sides of a short dip without replaying every frame.
local vars=ControllerMixin.networkVars
vars.sxAirEnd="private time"
vars.sxSubmerged="boolean"
vars.sxPlungeSeq="integer (0 to 255)"
vars.sxSurfaceSeq="integer (0 to 255)"
vars.sxSplashAt="vector"
-- Keep the source volume across fast dips and moving waterlines.
vars.sxPlungePool="entityid"
vars.sxSurfacePool="entityid"

local init=ControllerMixin.__initmixin
function ControllerMixin:__initmixin()
    init(self)
    self.sxAirEnd=0
    self.sxSubmerged=false
    self.sxPlungeSeq=0
    self.sxSurfaceSeq=0
    self.sxPlungePool,self.sxSurfacePool=Entity.invalidId,Entity.invalidId
    self.sxSplashAt=Vector(0,0,0)
end
