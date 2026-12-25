import { engineLua as ecLua } from "./store.js"
const ec = ref(null), ecShow = ref(false), ecHover = ref(null)
events.on("EarthCargoState", data => {
  if (!ec.value && data.active) ecShow.value=true
  if (!Array.isArray(data.pins)) data.pins=[]
  ec.value=data
})
onMounted(()=>ecLua("if earthCargo and earthCargo.connect then earthCargo.connect() end"))
function ecAct(id,index=0) {
  if (!/^[a-z]+$/.test(id) || !Number.isInteger(index)) return
  ecLua("if earthCargo then earthCargo.ui('"+id+"',"+index+") end")
}
function ecPick(id) { ecAct('pick',Number(id.split(':')[0])) }
const ecBrands = computed(()=>{
  const brands=new Map()
  for (const p of (ec.value?.pins || [])) {
    const id=Number(p.id.split(':')[0])
    if (!brands.has(id)) brands.set(id,{id,name:p.name,count:0})
    brands.get(id).count++
  }
  return Array.from(brands.values())
})
