const ec=ref(null)
events.on('EarthCargoState',data=>{ec.value=data})
onMounted(()=>api.engineLua("if earthCargo and earthCargo.connect then earthCargo.connect() end"))
const ecButtons=computed(()=> (ec.value?.rows || []).filter(r=>['yes','no','extra','normal','gps'].includes(r.id)))
const ecHint=computed(()=>{
  const info=(ec.value?.rows || []).find(r=>!r.id && /^(Передати|Перевантаж|Потрібен|Поверніться|Вантаж завеликий)/.test(r.text))
  return info?.text || (ec.value?.meters>30?'До зони зупинки':'Зупиніться для обслуговування')
})
function ecAct(id) {
  if (['yes','no','extra','normal','gps'].includes(id)) api.engineLua("if earthCargo then earthCargo.ui('"+id+"') end")
}
function ecOpen() { api.engineLua("if earthBusRoutes_main then earthBusRoutes_main.uiOpen() end") }
