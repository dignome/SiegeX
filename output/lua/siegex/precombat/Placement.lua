-- Server only. Read the mounted map once. See docs/level-format.md (LVL 10).
-- Order of preference: the coordinates set for the map in kSiegeConfig.preCombatSpots,
-- ground beside the overview, an empty corner inside it, the sky above the level.
local P=SiegeXPractice
local abs,min,max=math.abs,math.min,math.max
local hx,hy,hz=34,8,24 -- shells reach 31.6 x 21.6, from 3.1 below the floor to 11.9 above it
local mapScale=.239246666431427
local tx,tz=32.4,22.4 -- tight fit, for measured spots and empty corners
local groups,loaded

local function uint(data,i)
    local a,b,c,d=string.byte(data,i,i+3)
    assert(d,"truncated record")
    return a+256*(b+256*(c+256*d))
end
local function number(data,i)
    local v=uint(data,i)
    local sign=v>=2147483648 and -1 or 1
    local exponent=math.floor(v/8388608)%256
    assert(exponent<255,"invalid coordinate")
    if exponent==0 then return 0 end
    return sign*(1+(v%8388608)/8388608)*2^(exponent-127)
end
local function chunk(data,i,limit)
    assert(i+8<=limit,"short chunk header")
    local stop=i+8+uint(data,i+4)
    assert(stop<=limit,"short chunk")
    return uint(data,i),i+8,stop
end

local function readEntity(data,i,stop,objects,maps)
    if uint(data,i)~=0 then i=i+8+4*uint(data,i+8) end
    i=i+8 -- layer flag and group
    local len=uint(data,i)
    local class=data:sub(i+4,i+3+len)
    i=i+4+len
    local count=uint(data,i)
    i=i+4
    local pos,scale
    for _=1,count do
        local id,p,nextPos=chunk(data,i,stop)
        assert(id==2,"invalid property")
        local n=uint(data,p)
        local key=data:sub(p+4,p+3+n)
        if key=="origin" or key=="scale" then
            local k=p+4+n
            local kind=uint(data,k)
            if key=="origin" or class=="minimap_extents" then
                assert(kind==(key=="origin" and 9 or 2) and uint(data,k+4)==3 and
                    uint(data,k+8)==0 and k+24==nextPos,"invalid position or extent type")
            end
            if (kind==2 and uint(data,k+4)==3) or key=="origin" then
                assert(k+24<=nextPos,"short vector")
                local v=Vector(number(data,k+12),number(data,k+16),number(data,k+20))
                if key=="origin" then pos=v else scale=v end
            end
        end
        i=nextPos
    end
    if class=="minimap_extents" then
        assert(pos and scale and scale.x>0 and scale.z>0,"bad minimap_extents")
        -- TEH uses the longer axis to fit the square overview.
        local radius=max(scale.x,scale.z)*mapScale
        maps[#maps+1]={pos=pos,x=radius,z=radius}
    elseif pos then
        -- Enclose rotated, bottom-anchored trigger boxes. Reserve additional
        -- space around props, spawn points, cameras and scripted entities.
        local r,y=6,6
        if scale then
            local x,z=abs(scale.x),abs(scale.z)
            r=max(r,.24*math.sqrt(x*x+z*z))
            y=max(y,.48*abs(scale.y))
        end
        objects[#objects+1]={pos=pos,r=r,y=y}
    end
end

local function readMap(data,mapName)
    assert(data:sub(1,4)=="LVL"..string.char(10),"expected a binary v10 .level")
    local parts,sizes,objects,maps={},{},{},{}
    local i=5
    while i<=#data do
        local id,p,stop=chunk(data,i,#data+1)
        if id==2 then
            while p<stop do
                local kind,start,finish=chunk(data,p,stop)
                assert(not parts[kind],"duplicate mesh section")
                parts[kind],sizes[kind]=start,finish-start
                p=finish
            end
        elseif id==1 then readEntity(data,p,stop,objects,maps) end
        i=stop
    end
    assert(#maps>0,"missing minimap_extents")
    local verts,edges,faces=parts[1],parts[2],parts[3]
    assert(verts and edges and faces,"missing mesh")
    local nv,ne=uint(data,verts),uint(data,edges)
    assert(nv>0 and sizes[1]==4+13*nv and sizes[2]==4+9*ne,"invalid mesh sizes")
    local xs,ys,zs={},{},{}
    local x0,y0,z0=math.huge,math.huge,math.huge
    local x1,y1,z1=-x0,-y0,-z0
    for j=0,nv-1 do
        local k=verts+4+13*j
        xs[j],ys[j],zs[j]=number(data,k),number(data,k+4),number(data,k+8)
    end
    -- Ignore isolated vertices and loose edges when deriving bounds.
    -- Keep each face's entire box, including non-colliding and hidden faces.
    local boxes={}
    local at,limit=faces+4,faces+sizes[3]
    for _=1,uint(data,faces) do
        assert(at+32<=limit,"short face")
        local holes=uint(data,at+28)
        at=at+32
        local a,b,c=math.huge,math.huge,math.huge
        local d,e,f=-a,-b,-c
        for loop=0,holes do
            local count=uint(data,at)
            at=at+4
            assert(at+8*count<=limit,"short face loop")
            for j=1,count do
                local edge=uint(data,at+4)
                assert(edge<ne,"edge outside table")
                local offset=edges+4+edge*9
                local v,w=uint(data,offset),uint(data,offset+4)
                assert(v<nv and w<nv,"vertex outside table")
                a,b,c=min(a,xs[v],xs[w]),min(b,ys[v],ys[w]),min(c,zs[v],zs[w])
                d,e,f=max(d,xs[v],xs[w]),max(e,ys[v],ys[w]),max(f,zs[v],zs[w])
                at=at+8
            end
        end
        if a<=d then
            x0,y0,z0=min(x0,a),min(y0,b),min(z0,c)
            x1,y1,z1=max(x1,d),max(y1,e),max(z1,f)
            local n=#boxes
            boxes[n+1],boxes[n+2],boxes[n+3]=a,b,c
            boxes[n+4],boxes[n+5],boxes[n+6]=d,e,f
        end
    end
    assert(at==limit and #boxes>0,"invalid face table")
    Shared.Message(string.format("[SiegeX] Mesh X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f",x0,x1,y0,y1,z0,z1))
    local function search(hx,hz)
        local function available(x,y,z)
            for _,m in ipairs(maps) do
                if abs(x-m.pos.x)<=m.x+hx and abs(z-m.pos.z)<=m.z+hz then return false end
            end
            for _,o in ipairs(objects) do
                if abs(x-o.pos.x)<=hx+o.r and abs(z-o.pos.z)<=hz+o.r and abs(y-o.pos.y)<=hy+o.y then return false end
            end
            local l,r,lo,hi,t,b=x-hx,x+hx,y-hy,y+hy,z-hz,z+hz
            for j=1,#boxes,6 do
                if r>=boxes[j] and l<=boxes[j+3] and b>=boxes[j+2] and t<=boxes[j+5]
                    and hi>=boxes[j+1] and lo<=boxes[j+4] then return false end
            end
            return true
        end
        -- Sample the four strips outside the first overview, checking every
        -- other overview too. Prefer the middle of each gap over its edges.
        local result={}
        local function axis(lo,hi,step,cap)
            if lo>hi then return {} end
            local count=min(cap,math.ceil((hi-lo)/step))
            local values={(lo+hi)*.5}
            for k=0,count-1 do
                local t=(k%2==0 and 1 or -1)*(math.floor(k/2)+1)/math.ceil(count/2)
                values[#values+1]=values[1]+t*(hi-lo)*.5
            end
            return values
        end
        local function strip(left,right,top,bottom)
            if #result>=32 then return end
            local xx=axis(left+hx,right-hx,12,12)
            local zz=axis(top+hz,bottom-hz,10,16)
            local yy=axis(y0+hy,y1-hy,6,6)
            for _,y in ipairs(yy) do
                for _,x in ipairs(xx) do
                    for _,z in ipairs(zz) do
                        if available(x,y,z) then
                            result[#result+1]=Vector(x,y,z)
                            if #result>=32 then return end
                        end
                    end
                end
            end
        end
        local m=maps[1]
        strip(max(x0,m.pos.x+m.x+.1),x1,z0,z1)
        strip(x0,min(x1,m.pos.x-m.x-.1),z0,z1)
        strip(x0,x1,max(z0,m.pos.z+m.z+.1),z1)
        strip(x0,x1,z0,min(z1,m.pos.z-m.z-.1))
        return result
    end
    local list={}
    local function add(hx,hz,turned,sites,note)
        if #sites>0 then list[#list+1]={hx=hx,hz=hz,turned=turned,sites=sites,note=note} end
        return #sites>0
    end
    local function overlaps(x,y,z,hx,hz)
        for j=1,#boxes,6 do
            if x+hx>=boxes[j] and x-hx<=boxes[j+3] and z+hz>=boxes[j+2] and z-hz<=boxes[j+5]
                and y+hy>=boxes[j+1] and y-hy<=boxes[j+4] then return true end
        end
        return false
    end
    -- Coordinates measured for this map: { x, floor y, z, quarter turn }.
    local spot=kSiegeConfig and kSiegeConfig.preCombatSpots and kSiegeConfig.preCombatSpots[mapName]
    if spot then
        local a,b=spot[4] and tz or tx,spot[4] and tx or tz
        local y=spot[2]+4.5
        if overlaps(spot[1],y,spot[3],a,b) then
            Shared.Message("[SiegeX] The arena spot set for "..mapName.." touches the level. Searching instead.")
        else add(a,b,spot[4]==true,{Vector(spot[1],y,spot[3])},"the spot set for this map") end
    end
    if add(hx,hz,false,search(hx,hz)) or add(hz,hx,true,search(hz,hx)) then return list end

    -- The overview is a square, so it often frames corners the level never uses.
    -- Mark every 2 m column that holds geometry or an entity at any height and
    -- look for a room-sized hole. Skybox-sized faces are left to overlaps().
    local cell=2
    local nx,nz=math.ceil((x1-x0)/cell),math.ceil((z1-z0)/cell)
    local used={}
    local function mark(a,b,c,d)
        for i=max(0,math.floor((a-x0)/cell)),min(nx-1,math.floor((b-x0)/cell)) do
            for k=max(0,math.floor((c-z0)/cell)),min(nz-1,math.floor((d-z0)/cell)) do used[i*nz+k]=1 end
        end
    end
    for j=1,#boxes,6 do
        if (boxes[j+3]-boxes[j])*(boxes[j+5]-boxes[j+2])<1500 then mark(boxes[j],boxes[j+3],boxes[j+2],boxes[j+5]) end
    end
    local heights={}
    for _,o in ipairs(objects) do
        mark(o.pos.x-o.r,o.pos.x+o.r,o.pos.z-o.r,o.pos.z+o.r)
        heights[#heights+1]=o.pos.y
    end
    -- Summed areas make each candidate a four-value lookup.
    local sum={}
    local function at(i,k) return i>0 and k>0 and sum[i*(nz+1)+k] or 0 end
    for i=1,nx do
        for k=1,nz do
            sum[i*(nz+1)+k]=(used[(i-1)*nz+k-1] or 0)+at(i-1,k)+at(i,k-1)-at(i-1,k-1)
        end
    end
    -- Keep as far from the played height as the mesh allows, so sounds, scans
    -- and relevancy do not carry between the arena and the round.
    table.sort(heights)
    local play=heights[math.ceil(#heights*.5)] or (y0+y1)*.5
    local levels={y1-hy-.5,y0+hy+.5}
    if play-levels[2]>levels[1]-play then levels[1],levels[2]=levels[2],levels[1] end
    local function corner(hx,hz)
        for extra=5,0,-1 do
            local w,d=math.ceil(2*hx/cell)+2*extra,math.ceil(2*hz/cell)+2*extra
            local result={}
            for i=0,nx-w do
                for k=0,nz-d do
                    if at(i+w,k+d)-at(i,k+d)-at(i+w,k)+at(i,k)==0 then
                        local x,z=x0+(i+w*.5)*cell,z0+(k+d*.5)*cell
                        for _,y in ipairs(levels) do
                            if y-hy>=y0 and y+hy<=y1 and x+hx<=x1 and z+hz<=z1 and not overlaps(x,y,z,hx,hz) then
                                result[#result+1]=Vector(x,y,z)
                                break
                            end
                        end
                        if #result>=32 then return result end
                    end
                end
            end
            if #result>0 then return result end
        end
        return {}
    end
    if add(tx,tz,false,corner(tx,tz),"an empty corner of the overview")
        or add(tz,tx,true,corner(tz,tx),"an empty corner of the overview") then return list end

    -- Last resort for maps whose overview covers all their ground: a tall gap
    -- far above the level. The headroom keeps it over every commander camera.
    local headroom=15
    local function overhead(hx,hz)
        local result={}
        for i=0,12 do
            for k=0,12 do
                local x=x0+hx+(x1-x0-2*hx)*i/12
                local z=z0+hz+(z1-z0-2*hz)*k/12
                local spans={}
                for j=1,#boxes,6 do
                    if x+hx>=boxes[j] and x-hx<=boxes[j+3] and z+hz>=boxes[j+2] and z-hz<=boxes[j+5] then
                        spans[#spans+1]={boxes[j+1],boxes[j+4]}
                    end
                end
                for _,o in ipairs(objects) do
                    if abs(x-o.pos.x)<=hx+o.r and abs(z-o.pos.z)<=hz+o.r then
                        spans[#spans+1]={o.pos.y-o.y,o.pos.y+o.y}
                    end
                end
                table.sort(spans,function(a,b) return a[1]<b[1] end)
                spans[#spans+1]={y1,y1}
                local top=y0
                for _,span in ipairs(spans) do
                    local spare=span[1]-top-headroom-2*hy-1
                    if spare>=0 then result[#result+1]={spare=spare,pos=Vector(x,top+headroom+hy+spare*.5,z)} end
                    top=max(top,span[2])
                end
            end
        end
        table.sort(result,function(a,b) return a.spare>b.spare end)
        local best={}
        for j=1,min(32,#result) do best[j]=result[j].pos end
        return best
    end
    if x1-x0>=2*hx and z1-z0>=2*hz and add(hx,hz,false,overhead(hx,hz),"above the level") then return list end
    if x1-x0>=2*hz and z1-z0>=2*hx then add(hz,hx,true,overhead(hz,hx),"above the level") end
    return list
end

local function load(early)
    if loaded then return end
    loaded=true
    local ok,result=pcall(function()
        local name=Shared.GetMapName()
        assert(name:match("^[%w_%-%. ]+$") and not name:find("..",1,true),"unsupported map name")
        local path="maps/"..name..".level"
        local opened,file=pcall(io.open,path,"rb")
        if not opened or not file then file=io.open(path,"r") end
        assert(file,"cannot read "..path)
        local success,data=pcall(file.read,file,"*all")
        file:close()
        assert(success and type(data)=="string","level read failed")
        return readMap(data,name)
    end)
    if ok then groups=result
    elseif early then loaded=false      -- asked again when the round starts
    else Shared.Message("[SiegeX] Practice disabled: "..tostring(result)) end
end
-- Called once the map has loaded. LoadComplete comes to clients only.
function P.scan() load(true) end

-- The current physics scene only covers the current pose of a slider.
local function doorSweeps(hx,hz)
    local boxes={}
    for _,door in ientitylist(Shared.GetEntitiesWithClassname("FuncDoor")) do
        local path=door.waypoint
        if path and path.open and path.close then
            local center,half=door:GetObstacleBox()
            if not center then center,half=door:GetDoorCentre(),door:GetScaledModelExtents() end
            local delta=path.open.position-path.close.position
            local r=half:GetLength()
            boxes[#boxes+1]={center=center+delta*.5,x=hx+r+abs(delta.x)*.5,
                y=hy+r+abs(delta.y)*.5,z=hz+r+abs(delta.z)*.5}
        end
    end
    return boxes
end

local function nearDoor(center,doors)
    for _,box in ipairs(doors) do
        local d=center-box.center
        if abs(d.x)<=box.x and abs(d.y)<=box.y and abs(d.z)<=box.z then return true end
    end
    return false
end

-- GetClosestPoint echoes its input when no polygon is nearby. Probe again
-- slightly above an exact match so a real floor at the centre still blocks it.
local function nearNav(center,hx,hz)
    for _,dy in ipairs({0,.37}) do
        local q=center+Vector(0,dy,0)
        local nav=Pathing.GetClosestPoint(q)
        if nav and (nav-q):GetLength()>.0001 and abs(nav.x-center.x)<=hx
            and abs(nav.z-center.z)<=hz and abs(nav.y-center.y)<=hy then return true end
    end
    return false
end

function P.findRoom()
    load()
    for _,group in ipairs(groups or {}) do
        local hx,hz=group.hx,group.hz
        local doors=doorSweeps(hx,hz)
        local half=Vector(hx,hy,hz)
        for _,center in ipairs(group.sites) do
            if not nearDoor(center,doors)
                and not Shared.CollideBox(half,center,CollisionRep.Move,PhysicsMask.All,nil)
                and not Shared.CollideBox(half,center,CollisionRep.Default,PhysicsMask.All,nil)
                and not nearNav(center,hx,hz) then
                local floor=center-Vector(0,4.5,0)
                Shared.Message(string.format("[SiegeX] Practice floor (%.2f, %.2f, %.2f), yaw %d, %s",floor.x,floor.y,floor.z,
                    group.turned and 90 or 0,group.note or "beside the overview"))
                return floor,group.turned
            end
        end
    end
end
