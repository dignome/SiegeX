-- TEH's TeamInfo tells the players the supply in use and the limit, as numbers up to kStartSupply + 10 bases. A limit set
-- in SiegeX.json may be higher (TeamSupply.lua), and only the server knows the file. So while TeamInfo.lua loads, on the
-- server and on every player's computer alike, that range is made to go up to 3000. SupplyRangeEnd.lua puts the value
-- back after it (a file of its own, as the game runs a file only once).
local kMost=3000
if tonumber(rawget(_G,"kStartSupply")) and tonumber(rawget(_G,"kSupplyEachTechPoint")) then
    SiegeXSupplyStart=kStartSupply
    kStartSupply=math.max(kStartSupply,kMost-10*kSupplyEachTechPoint)
end
