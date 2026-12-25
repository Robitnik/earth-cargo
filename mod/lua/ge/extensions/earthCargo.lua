local M = {}
local path = '/settings/earthCargo_v1.json'
local fleet = {
  {name='Бус', capacity=900, tank=70, burn=9, rate=1.2},
  {name='Фургон', capacity=5000, tank=150, burn=18, rate=2.2},
  {name='Фура', capacity=22000, tank=500, burn=33, rate=3.6}
}
local loads = {
  {name='Квіти', kg=300, bonus=1.25},
  {name='Меблі', kg=2800, bonus=1},
  {name='Сталь', kg=18000, bonus=1}
}
local function distance(a,b)
  local x = math.rad(a.lat-b.lat)/2
  local y = math.rad(a.lon-b.lon)/2
  local h = math.sin(x)^2 + math.cos(math.rad(a.lat))*math.cos(math.rad(b.lat))*math.sin(y)^2
  return 12742*math.asin(math.sqrt(math.min(1,h)))
end
local function fresh()
  return {cash=1500, rep=0, vehicles={{fuel=70},{fuel=150},{fuel=500}},
    sites={
      {city='Lviv',name='Station',lat=49.839,lon=23.995},
      {city='Lviv',name='East',lat=49.838,lon=24.076},
      {city='Lviv',name='South',lat=49.793,lon=24.016},
      {city='Stryi',name='Centre',lat=49.257,lon=23.854},
      {city='Przemysl PL',name='Centre',lat=49.783,lon=22.77}
    }}
end
local function site(s)
  local j=s.job
  if j.route and j.loaded then return j.route[j.index] end
  return s.sites[j.loaded and j.dest or j.start]
end
local function book(s,a,b,v,c)
  if s.job or a==b or loads[c].kg>fleet[v].capacity then return false end
  local km=distance(s.sites[a],s.sites[b])
  if km<0.5 then return false end
  local price=math.floor((35+km*fleet[v].rate)*loads[c].bonus)
  s.job={start=a,dest=b,v=v,c=c,price=price,km=0,cost=0,loaded=false}
  return true
end
local function drive(s,km)
  local j=s.job
  local t=s.vehicles[j.v]
  if t.broken or t.fuel<=0 then return end
  t.wear=(t.wear or 0)+km/8
  j.km=j.km+km
  if t.wear>=100 then t.broken=true end
end
local function near(p,q)
  return p and not p.camera and math.abs(p.speed)<0.5 and distance(p,q)<0.03
end
local function service(s,p,repair)
  local j=s.job
  if not j or p.camera or math.abs(p.speed)>=0.5 then return false end
  local t=s.vehicles[j.v]
  local depot=false
  for _,q in ipairs(s.sites) do if near(p,q) then depot=true end end
  local cost
  if repair then
    if (t.wear or 0)==0 then return false end
    cost=math.ceil(t.wear*1.8)
    t.wear,t.broken=0,false
  else
    cost=math.ceil((fleet[j.v].tank-t.fuel)*1.65)
    if cost==0 then return false end
    t.fuel=fleet[j.v].tank
  end
  cost=cost+(depot and 0 or 60)
  s.cash,j.cost=s.cash-cost,j.cost+cost
  return true
end
local function stop(s,p)
  local j=s.job
  if not j or j.jump or j.offer or not near(p,site(s)) then return false end
  local t=s.vehicles[j.v]
  if t.broken or t.fuel<=0 then return false end
  if not j.loaded then j.loaded=true return true end
  if j.route then
    j.remaining=j.remaining-j.route[j.index].kg
    if j.transfer then
      j.remaining=j.remaining-j.transfer.kg
      j.price=j.price+j.transfer.pay
      j.transfer=nil
    end
    if j.index<#j.route then
      j.index=j.index+1
      local goods={'Coca-Cola','Кава','Макарони','Сік'}
      j.offer={name=goods[(j.index+s.rep-2)%#goods+1],kg=24,
        pay=12+math.ceil(distance(j.route[j.index-1],site(s))*2)}
      return true
    end
  end
  s.cash,s.rep=s.cash+j.price,s.rep+1
  s.last=j.price-j.cost
  s.job=nil
  return true
end

local s,prev,elapsed=nil,nil,0
local a,b,v,c=1,2,1,1
local function decide(j,accept)
  if not j.offer then return false end
  if accept then
    j.transfer=j.offer
    j.remaining=j.remaining+j.offer.kg
  end
  j.offer=nil
  return true
end

-- Build a fixed itinerary once, independently of subsequent map updates.
local function plan(origin,chain,count,vehicle,goods,mixed)
  local pool,route={},{}
  for _,q in ipairs(chain) do
    if distance(origin,q)>0.3 then table.insert(pool,q) end
  end
  local km,from=0,origin
  local kg=math.floor(fleet[vehicle].capacity/count/10)*10
  for i=1,count do
    local best,d=nil,math.huge
    for k,q in ipairs(pool) do
      local x=distance(from,q)
      if mixed and i==1 then
        if not best or x>d then best,d=k,x end
      elseif x<d then best,d=k,x end
    end
    if not best then return nil end
    local q=table.remove(pool,best)
    route[i]={name=q.name,city='#'..i,lat=q.lat,lon=q.lon,kg=kg}
    km,from=km+d,q
  end
  return {route=route,index=1,v=vehicle,loaded=false,km=0,cost=0,goods=goods,
    remaining=kg*count,estimate=km,price=math.floor(25+count*18+km*fleet[vehicle].rate)}
end

local compact,retail,cancel,mixed=false,false,false,false
local chains,selected,count,radius,product={},1,3,3,1
local products={'Напої','Бакалія','Побутова хімія'}
local status,notice,serial='', '',0
local function reset()
  serial=serial+1
  chains,selected,status={},1,''
end
local function scan(api,origin)
  reset()
  if not api.has('places') or (radius>3 and not api.has('cachedPlaces')) then
    status='Оновіть Earth або виберіть 3 км'
    return
  end
  local token,groups,pages=serial,{},0
  status='Пошук на карті...'
  local function page(cursor)
    pages=pages+1
    local id,why=api.places(origin.lat,origin.lon,{radius=radius*1000,cachedOnly=radius>3,
      categories={'group:shop'},limit=200,cursor=cursor},function(r)
      if serial~=token then return end
      if r.error then status='Помилка карти: '..tostring(r.error) return end
      if r.pending then status='Earth завантажує карту...' return end
      for _,q in ipairs(r.places or {}) do
        if q.name and q.name~='' and q.lat and q.lon and
          q.open~='permanently_closed' and q.open~='temporarily_closed' and distance(origin,q)>0.3 then
          local key=q.name:lower():gsub('[%s%p]','')
          local g=groups[key] or {}
          local distinct=true
          for _,old in ipairs(g) do
            if distance(q,old)<0.45 then distinct=false break end
          end
          if distinct and key~='' then table.insert(g,q) groups[key]=g end
        end
      end
      if r.next and pages<30 then page(r.next) return end
      for _,g in pairs(groups) do if #g>=2 then table.insert(chains,g) end end
      table.sort(chains,function(x,y)
        if #x==#y then return x[1].name<y[1].name end
        return #x>#y
      end)
      status='Мереж: '..#chains..((r.next or not r.complete) and ' • часткова карта' or '')
      if #chains==0 then status='Немає пар. Змініть радіус або склад' end
    end)
    if not id and token==serial then status=tostring(why or 'Запит недоступний') end
  end
  page()
end
local function save() jsonWriteFile(path,s,true) end
local function label(q) return q.city..' / '..q.name end
local function navigate(api)
  local q=s.job.offer and s.job.route[s.job.index-1] or site(s)
  notice=api.gpsSet(q.lat,q.lon,label(q)) and '' or 'GPS недоступний. Повторіть запит'
end
local vehicleId,tele,operation,requestFill,epoch=nil,nil,nil,false,0
local pulse,uiClock,action,rows,previewRoute=0,0,nil,nil,nil
local function payload(j)
  if not j or not j.loaded then return 0 end
  return j.remaining or (loads[j.c].kg+(j.extra or 0))
end
local function release()
  local old=vehicleId and be and be:getObjectByID(vehicleId)
  if old then old:queueLuaCommand('if earthCargoLoad then earthCargoLoad.clear() end') end
  vehicleId,tele,operation,requestFill=nil,nil,nil,false
  epoch=epoch+1
end
M.onExtensionUnloaded=release
M.onClientEndMission=release
function M.receive(id,token,liters,cap,base,actual,added)
  if vehicleId~=id or epoch~=token or not s then return end
  local j=s.job
  if j then
    if tele then j.used=(j.used or 0)+math.max(0,tele.liters-liters) end
    s.vehicles[j.v].fuel=liters
    if added>0 then
      local bill=math.ceil(added*1.65)+(j.fee or 0)
      s.cash,j.cost=s.cash-bill,j.cost+bill
      notice='Заправлено '..string.format('%.1f л  •  %d EUR',added,bill)
      j.fee=nil
      save()
    end
  end
  tele={liters=liters,cap=cap,base=base,actual=actual,age=0}
end
local function overload(j)
  local extra=math.floor(fleet[j.v].capacity*1.1)-(j.remaining or loads[j.c].kg)
  if extra<=0 or extra>fleet[j.v].capacity*0.35 then return end
  j.surplus=extra
end
local function chooseExtra(j,yes)
  if not j.surplus then return end
  if yes then
    j.extra=j.surplus
    if j.route then
      j.remaining=j.remaining+j.extra
      j.route[#j.route].kg=j.route[#j.route].kg+j.extra
    end
    j.price=j.price+math.ceil(j.price*0.25)
  end
  j.surplus=nil
  save()
end
local function target(j)
  if j.offer then return j.route[j.index-1] end
  return site(s)
end
local function marker(api,p,q)
  if not debugDrawer or not debugDrawer.drawLineInstance or not api.toGame or distance(p,q)>0.75 then return end
  local x,y,z=api.toGame(q.lat,q.lon,p.alt)
  if not x then return end
  z=(api.groundHeight and api.groundHeight(x,y)) or z
  if not z then return end
  local color=ColorF(0.16,0.47,0.40,0.64)
  local function line(a,b)
    -- BeamNG's instanced line renderer takes useDepth as its fifth argument.
    debugDrawer:drawLineInstance(a,b,1.5,color,true)
  end
  for n=0,23 do
    local a,b=n*math.pi/12,(n+1)*math.pi/12
    line(vec3(x+30*math.cos(a),y+30*math.sin(a),z+0.4),
      vec3(x+30*math.cos(b),y+30*math.sin(b),z+0.4))
  end
  line(vec3(x,y,z),vec3(x,y,z+10))
  for _,dx in ipairs({-2,2}) do
    line(vec3(x+dx,y,z+7),vec3(x,y,z+4))
  end
end
local function physics(api,p,dt,sim)
  local veh=getPlayerVehicle(0)
  if not veh then release() return end
  if veh:getID()~=vehicleId then
    release()
    vehicleId=veh:getID()
    pulse=1
    prev=nil
  end
  pulse=pulse+dt
  if tele then tele.age=tele.age+dt end
  local j=s.job
  local kg=payload(j)
  if j then
    local q=target(j)
    marker(api,p,q)
    local valid=tele and tele.age<2 and tele.cap>0 and tele.base>0 and tele.liters>0
      and not j.jump and not j.offer and not j.surplus and not s.vehicles[j.v].broken
      and near(p,q) and math.abs(p.speed)<0.15
    if not valid then operation=nil
    else
      if not operation then
        local goal=not j.loaded and (j.remaining or loads[j.c].kg+(j.extra or 0)) or 0
        if j.loaded and j.route then goal=kg-j.route[j.index].kg-(j.transfer and j.transfer.kg or 0) end
        if goal<=tele.base*5 and kg<=tele.base*5 then
          operation={from=kg,to=goal,progress=0,seconds=3+math.min(9,math.abs(goal-kg)/500)}
        else notice='Вантаж завеликий для цього шасі' end
      end
      if operation then
        local o=operation
        o.progress=math.min(1,o.progress+sim/o.seconds)
        kg=o.from+(o.to-o.from)*o.progress
        if o.progress==1 and math.abs(tele.actual-o.to)<0.01 and stop(s,p) then
          operation=nil
          save()
          if not s.job then api.gpsClear() notice=''
          elseif not j.offer then navigate(api) end
        end
      end
    end
  else operation=nil end
  if pulse>=0.2 or requestFill then
    veh:queueLuaCommand(string.format("if not earthCargoLoad then extensions.load('earthCargoLoad') end if earthCargoLoad then earthCargoLoad.sync(%.4f,%s,%d) end",kg,tostring(requestFill),epoch))
    pulse,requestFill=0,false
  end
end
function M.connect() M.integrated=true uiClock=1 end
function M.ui(id,index)
  if id=='pick' and chains[index] and not s.job then selected=index
  elseif type(id)=='string' then action=id end
  uiClock=1
end

local function panel(api,p,im)
  local function line(fmt,...)
    local text=string.format(fmt,...)
    if rows then table.insert(rows,{text=text}) else im.TextUnformatted(text) end
  end
  local primary={accept=true,stop=true,yes=true,scan=true,gps=true}
  local function btn(name,id)
    local accent=primary[id] or (id=='ab' and not retail) or (id=='retail' and retail)
    if rows then
      if id~='size' then table.insert(rows,{text=name,id=id,accent=accent}) end
      return action==id
    end
    if accent then im.PushStyleColor2(im.Col_Button,im.ImVec4(0.04,0.42,0.38,1)) end
    local pressed=im.Button(name:gsub('#','№')..'###ec_'..id,im.ImVec2(0,26))
    if accent then im.PopStyleColor(1) end
    return pressed
  end
  local j=s.job
  line('EUR %d   |   Репутація %d',s.cash,s.rep)
  if btn(compact and 'Розгорнути' or 'Згорнути','size') then compact=not compact end
  if compact then
    if j then
      if j.offer then line('Передача очікує рішення')
      else line('%s • %.2f км',label(site(s)),distance(p,site(s))) end
    end
    return
  end
  if notice~='' then line('%s',notice) end
  if not rows then im.Separator() end
  if not j then
    if s.last then line('Попередній рейс: %+d EUR',s.last) end
    if btn('A → B','ab') then retail=false end
    if not rows then im.SameLine() end
    if btn('Мережа магазинів','retail') then retail=true end
    line('%s',retail and 'РОЗВЕЗЕННЯ' or 'ПРЯМИЙ РЕЙС')
    local location=api.place() or {}
    line('%s • %s',location.country or '',location.place or 'Моя позиція')
    if btn('Новий склад тут','record') then
      table.insert(s.sites,{country=location.country,city=location.place or 'Мій склад',name='Depot '..(#s.sites+1),lat=p.lat,lon=p.lon})
      a=#s.sites
      reset()
      save()
    end
    if not rows then im.SameLine() end
    if btn('До складу','spawn') then
      local q=s.sites[a]
      local ok,why=api.teleport(q.lat,q.lon,label(q))
      notice=ok and 'Переміщення до складу...' or tostring(why or 'Переміщення недоступне')
      prev=nil
    end
    if retail then
      local function country(q)
        return q.country or (q.city=='Przemysl PL' and 'PL' or (q.city=='Lviv' or q.city=='Stryi') and 'UA' or '?')
      end
      local function cycle(kind)
        local current=s.sites[a]
        for step=1,#s.sites do
          local k=(a+step-1)%#s.sites+1
          local q=s.sites[k]
          if (kind=='country' and country(q)~=country(current)) or
            (kind=='city' and country(q)==country(current) and q.city~=current.city) then
            a=k reset() notice='' return
          end
        end
        notice='Додайте склад через карту Earth'
      end
      if btn('Країна: '..country(s.sites[a]),'country') then cycle('country') end
      if not rows then im.SameLine() end
      if btn('Місто: '..s.sites[a].city,'city') then cycle('city') end
    end
    if btn('Склад: '..label(s.sites[a]),'origin') then a=a%#s.sites+1 reset() notice='' end
    if btn('Авто: '..fleet[v].name..' / '..fleet[v].capacity..' кг','vehicle') then v=v%#fleet+1 end
    local offer
    if retail then
      if btn('Радіус: '..radius..(radius==3 and ' км' or ' км (кеш)'),'radius') then
        radius=radius==3 and 12 or radius==12 and 25 or 3
        reset()
      end
      if not rows then im.SameLine() end
      if btn('Знайти магазини','scan') then scan(api,s.sites[a]) end
      line('%s',status~='' and status or 'Пошук навколо обраного складу')
      if #chains==0 then return end
      if btn('Мережа: '..chains[selected][1].name..' ('..selected..'/'..#chains..')','chain') then
        selected=selected%#chains+1
      end
      local g=chains[selected]
      local limit=math.min(6,#g)
      count=math.min(count,limit)
      if btn('Адрес: '..count,'count') then count=count==limit and 2 or count+1 end
      if not rows then im.SameLine() end
      if btn(products[product],'product') then product=product%#products+1 end
      if btn(mixed and 'Спочатку найдальший' or 'Спочатку найближчий','order') then mixed=not mixed end
      offer=plan(s.sites[a],g,count,v,products[product],mixed)
      if not offer then return end
      offer.start=a
      local last=s.sites[a]
      for i,q in ipairs(offer.route) do
        line('%d.  %.1f км  •  %d кг  •  %.4f, %.4f',i,distance(last,q),q.kg,q.lat,q.lon)
        last=q
      end
    else
      if btn('Вантаж: '..loads[c].name..' '..loads[c].kg..' кг','cargo') then c=c%#loads+1 end
      if btn('Куди: '..label(s.sites[b]),'dest') then b=b%#s.sites+1 end
      local preview={sites=s.sites}
      if not book(preview,a,b,v,c) then line('Перевірте масу та відстань (від 500 м)') return end
      offer=preview.job
      offer.estimate=distance(s.sites[a],s.sites[b])
    end
    line('По прямій %.1f км   |   %d EUR',offer.estimate,offer.price)
    previewRoute=offer
    if getPlayerVehicle and (not tele or tele.age>=2 or tele.cap<=0 or tele.base<=0) then
      line('Потрібна машина з бензиновим або дизельним баком')
      return
    end
    if tele and (offer.remaining or loads[offer.c].kg)>tele.base*5 then
      line('Завелика маса для шасі')
      return
    end
    if btn('Прийняти рейс + GPS','accept') then
      if getPlayerVehicle and math.random(1,5)==1 then overload(offer) end
      s.job=offer
      if tele then s.vehicles[v].fuel=tele.liters end
      cancel=false
      prev=nil
      save()
      navigate(api)
    end
    return
  end
  local t=s.vehicles[j.v]
  line('%s • %s • %d EUR',fleet[j.v].name,j.goods or loads[j.c].name,j.price)
  if j.route then
    if not rows then im.ProgressBar((j.index-1)/#j.route,im.ImVec2(300,20),string.format('Доставлено %d / %d',j.index-1,#j.route)) end
    line('%d кг %s',j.remaining,j.loaded and 'на борту' or 'до видачі')
  end
  local target=j.offer and j.route[j.index-1] or site(s)
  line('%s • %.2f км',label(target),distance(p,target))
  line('Пальне %.1f л   |   Знос %.1f%%',t.fuel,t.wear or 0)
  line('Пробіг %.1f км  •  %.2f л  •  %d EUR',j.km,j.used or 0,j.cost)
  if j.km>0.1 then line('Середня %.1f л/100 км',(j.used or 0)*100/j.km) end
  if tele then line('Фактично завантажено %.0f кг',tele.actual) end
  if j.surplus then
    line('Перевантаж 110%% • +%d кг за +25%%',j.surplus)
    if btn('Взяти надлишок','extra') then chooseExtra(j,true) end
    if btn('Лише норма','normal') then chooseExtra(j,false) end
  end
  if btn('GPS','gps') then navigate(api) end
  if not rows then im.SameLine() end
  if btn('Заправити','fuel') then
    if tele and tele.cap>tele.liters and math.abs(p.speed)<0.15 then
      j.fee=60
      for _,q in ipairs(s.sites) do if near(p,q) then j.fee=0 end end
      requestFill=true
    else notice='Зупиніться або бак повний' end
  end
  if not rows then im.SameLine() end
  if btn('Ремонт','repair') then
    if service(s,p,true) then save() notice='' else notice='Зупиніться або зносу немає' end
  end
  line('Виїзний сервіс +60 EUR')
  if not rows then im.Separator() end
  if j.jump then line('Стрибок позиції. Скасуйте рейс')
  elseif j.offer then
    line('Дефіцит у магазині №%d • %.1f км',j.index,distance(p,site(s)))
    line('Передати %s, %d кг? +%d EUR',j.offer.name,j.offer.kg,j.offer.pay)
    if not near(p,j.route[j.index-1]) then
      line('Поверніться до попередньої точки')
    elseif btn('Взяти передачу','yes') then decide(j,true) save() navigate(api) return end
    if btn('Без передачі','no') then decide(j,false) save() navigate(api) return end
  elseif t.broken or t.fuel<=0 then line('Потрібен сервіс')
  elseif getPlayerVehicle then
    if operation then
      line('%s  %d%%',j.loaded and 'Розвантаження' or 'Завантаження',operation.progress*100)
    elseif not j.surplus then line('Зупиніться в радіусі 30 м') end
  elseif not near(p,site(s)) then line('Зупиніться в радіусі 30 м')
  else
    if btn(j.loaded and 'Розвантажити' or 'Завантажити','stop') and stop(s,p) then
      save()
      if not s.job then api.gpsClear() notice=''
      elseif not j.offer then navigate(api) end
      return
    end
  end
  if j.transfer then line('Додатково: %s +%d EUR',j.transfer.name,j.transfer.pay) end
  if cancel then
    if btn('Підтвердити скасування','confirm') then s.job=nil operation=nil release() save() api.gpsClear() notice='' end
    if not rows then im.SameLine() end
    if btn('Назад','back') then cancel=false end
  elseif btn('Скасувати рейс','cancel') then cancel=true end
end
local function publish(api,p)
  rows,previewRoute={},nil
  compact=false
  panel(api,p,nil)
  local j=s.job
  local data={rows=rows,active=j~=nil,retail=retail,points={},pins={},path={},selected=selected,
    cargo=tele and tele.actual or 0,fuel=tele and tele.liters or 0,player={lat=p.lat,lon=p.lon}}
  local route=j or previewRoute
  local depot=s.sites[route and route.start or a]
  local function add(q,name)
    table.insert(data.points,{lat=q.lat,lon=q.lon,name=name})
    table.insert(data.path,{q.lat,q.lon})
  end
  add(depot,'Склад')
  if route then
    if route.route then
      for i,q in ipairs(route.route) do add(q,i..' • '..q.name) end
    else add(s.sites[route.dest],s.sites[route.dest].name) end
  end
  if not j and retail then
    data.focus={lat=depot.lat,lon=depot.lon,radius=radius*1050}
    for k,g in ipairs(chains) do
      for i,q in ipairs(g) do
        table.insert(data.pins,{id=k..':'..i,name=q.name,lat=q.lat,lon=q.lon,station=k==selected})
      end
    end
  end
  if j then
    local q=target(j)
    data.name=label(q)
    data.meters=distance(p,q)*1000
    data.step=j.loaded and (j.route and j.index or 1) or 0
    data.total=j.route and #j.route or 1
    data.progress=operation and operation.progress
    data.unload=j.loaded
    data.over=payload(j)>fleet[j.v].capacity
    data.problem=j.jump and 'Стрибок позиції' or (not tele or tele.age>=2 or tele.cap==0) and 'Перевірте авто' or nil
  end
  if #data.pins==0 then data.pins=nil end
  guihooks.trigger('EarthCargoState',data)
  rows,action=nil,nil
end
function M.onUpdate(dt,dtSim)
  local api=rawget(_G,'beamngEarth_api')
  if not api or api.version()~=1 then prev=nil return end
  if not api.ready() then
    prev=nil
    if api.inWorld() and not api.connected() then
      local im=ui_imgui
      if im.Begin('Earth Cargo',nil,im.WindowFlags_AlwaysAutoResize) then
        im.TextUnformatted('Немає зв’язку з BeamNG.Earth')
        im.TextUnformatted('Перевірте підключення до сервера Earth')
      end
      im.End()
    end
    return
  end
  local p=api.pose()
  if not p or p.camera then prev=nil return end
  if not s then s=jsonReadFile(path) or fresh() end
  if getPlayerVehicle then physics(api,p,dt,dtSim or dt) end
  if s.job and prev then
    local km=distance(prev,p)
    if km<0.15 then drive(s,km) else s.job.jump=true end
    elapsed=elapsed+dt
    if elapsed>10 then save() elapsed=0 end
  end
  prev=p
  if earthBusRoutes_main and guihooks and M.integrated then
    uiClock=uiClock+dt
    if uiClock>=0.25 then publish(api,p) uiClock=action and 1 or 0 end
    return
  end
  local im=ui_imgui
  if im.Begin('Earth Cargo',nil,im.WindowFlags_AlwaysAutoResize) then panel(api,p,im) end
  im.End()
end
M.test={overload=overload,payload=payload,fresh=fresh,book=book,drive=drive,service=service,stop=stop}
return M
