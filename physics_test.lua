-- Emulate BeamNG vehicle + GE VMs and asynchronous telemetry on a parked van.
local masses={[0]=100,[1]=100,[2]=25,[3]=15}
local tank={capacity=70,remainingVolume=43,energyType='diesel',fuelNodes={[2]=25}}
function tank:setRemainingVolume(x) self.remainingVolume=x end
energyStorage={getStorages=function() return {tank} end}
v={data={nodes={}}}
for i=0,3 do v.data.nodes[i]={pos={y=1},cid=i,wheelID=i==3 and 1 or nil} end
obj={getID=function() return 123 end,getNodeMass=function(_,i) return masses[i] end,
setNodeMass=function(_,i,x) masses[i]=x end,queueGameEngineLua=function(_,src) assert(loadstring(src))() end}
earthCargoLoad=dofile('mod/lua/vehicle/extensions/earthCargoLoad.lua')
local car={getID=obj.getID,queueLuaCommand=obj.queueGameEngineLua}
be={getObjectByID=function() return car end}
function getPlayerVehicle() return car end
earthCargo=dofile('mod/lua/ge/extensions/earthCargo.lua')
local ext=earthCargo
local s=ext.test.fresh()
function jsonReadFile() return s end
function jsonWriteFile() end
local p=s.sites[1]
p.speed=0
beamngEarth_api={version=function() return 1 end,ready=function() return true end,pose=function() return p end,
place=function() return {} end,gpsSet=function() return true end,gpsClear=function() end}
earthBusRoutes_main={}
local data
guihooks={trigger=function(_,d) data=d end}
ext.connect()
local function tick(n)
  for i=1,n do ext.onUpdate(0.25,0.25) end
end
tick(2)
assert(data.fuel==43)
ext.ui('accept')
tick(5)
assert(masses[0]>100 and masses[0]<250)
p.speed=2
tick(1)
assert(masses[0]==100)
p.speed=0
tick(20)
assert(s.job.loaded and masses[0]==250 and masses[1]==250 and masses[2]==25 and masses[3]==15)
tank.remainingVolume=42.5
tick(1)
assert(s.job.used==0.5)
ext.ui('fuel')
tick(2)
assert(tank.remainingVolume==70 and s.job.cost==46)
ext.ui('cancel')
tick(1)
ext.ui('confirm')
tick(1)
assert(not s.job and masses[0]==100)
local j={v=1,remaining=900,route={{kg=450},{kg=450}}}
ext.test.overload(j)
assert(j.surplus==90)
-- Verify the overweight branch, a mid-route delivery, a backhaul pickup,
-- and the final hand-off through the same timed state machine.
j.route[1].lat,j.route[1].lon,j.route[1].name,j.route[1].city=p.lat+0.01,p.lon,'Market','1'
j.route[2].lat,j.route[2].lon,j.route[2].name,j.route[2].city=p.lat+0.02,p.lon,'Market','2'
j.start,j.index,j.price,j.km,j.cost,j.goods=1,1,100,0,0,'Food'
s.job=j
ext.ui('extra')
tick(1)
assert(j.remaining==990 and j.route[2].kg==540 and j.price==125)
tick(23)
assert(j.loaded and masses[0]==595 and data.over)
local function go(to)
  local start=p.lat
  for n=1,12 do
    p={lat=start+(to.lat-start)*n/12,lon=to.lon,speed=3}
    tick(1)
  end
  p.speed=0
  tick(22)
end
go(j.route[1])
assert(j.offer and j.remaining==540 and masses[0]==370)
ext.ui('yes')
tick(2)
assert(j.remaining==564 and masses[0]==382)
local cash=s.cash
local pay=j.transfer.pay
go(j.route[2])
assert(not s.job and s.cash==cash+125+pay and masses[0]==100)
tick(3)
assert(s.cash==cash+125+pay)
-- The ring, stem and both arrow edges must use the depth buffer.
local lines=0
debugDrawer={drawLineInstance=function(_,a,b,width,color,depth)
  assert(depth==true and color.g<0.6 and color.a<0.8)
  lines=lines+1
end}
function vec3(x,y,z) return {x=x,y=y,z=z} end
function ColorF(r,g,b,a) return {r=r,g=g,b=b,a=a} end
beamngEarth_api.toGame=function() return 1,2,3 end
s.sites[1].lat=p.lat
s.sites[1].lon=p.lon
assert(ext.test.book(s,1,2,1,1))
tick(1)
assert(lines==27)
