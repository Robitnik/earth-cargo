local ext=dofile('mod/lua/ge/extensions/earthCargo.lua')
local m=ext.test
local s=m.fresh()
local a,b=s.sites[1],s.sites[2]
a.speed,b.speed=0,0
assert(not m.book(s,1,1,1,1))
assert(not m.book(s,1,2,1,3))
assert(m.book(s,1,2,1,1))
assert(not m.book(s,1,2,2,2))
assert(not m.stop(s,b))
a.speed=2
assert(not m.stop(s,a))
a.speed=0
assert(m.stop(s,a))
local price=s.job.price
m.drive(s,100)
assert(s.vehicles[1].fuel==61)
assert(m.service(s,b,false) and s.cash==1485)
assert(not m.service(s,b,false))
assert(m.stop(s,b) and s.cash==1485+price and s.rep==1)
assert(not m.stop(s,b))
assert(m.book(s,2,5,3,3))
m.drive(s,800)
assert(s.vehicles[3].broken and not m.stop(s,b))
assert(m.service(s,b,true) and m.stop(s,b))
m.drive(s,799)
assert(s.vehicles[3].fuel==0)
assert(m.service(s,{lat=0,lon=0,speed=0},false))
assert(s.job.cost==180+825+60)
local click='Accept + GPS'
local state
function jsonReadFile() end
function jsonWriteFile(_,data) state=data end
ui_imgui={Begin=function() return true end,End=function() end,TextUnformatted=function() end,
 Button=function(name) return name==click end}
beamngEarth_api={version=function() return 1 end,ready=function() return true end,
 pose=function() return a end,gpsSet=function() end}
ext.onUpdate(1)
click='Load'
ext.onUpdate(1)
assert(state.job.loaded)
beamngEarth_api.pose=function() return b end
click='Unload'
ext.onUpdate(1)
assert(state.job.jump and state.rep==0)
