"""Integrate with the installed Earth Bus Routes locally, preserving its original ZIP."""
from pathlib import Path
from zipfile import ZipFile
from hashlib import sha256
import os, shutil, sys

root=Path(__file__).resolve().parent
mods=Path(os.environ["LOCALAPPDATA"])/'BeamNG/BeamNG.drive/current/mods'
bus=mods/'earth-bus-routes.zip'
cargo=mods/'earth-cargo.zip'
stash=mods.parent/'earthCargoBackups'
names={'ui/modules/apps/EarthBusHud/app.vue':'hud','ui/ui-vue/mods/earthBusRoutes/BusMenu.vue':'menu'}
def insert(source,anchor,replacement):
    if source.count(anchor)!=1:
        raise ValueError('Unsupported bus UI: '+anchor)
    return source.replace(anchor,replacement)
def patch(source,which):
    def part(ext):
        return (root/'integration'/(which+'.'+ext)).read_text(encoding='utf-8-sig')
    source=insert(source,'const events = useEvents()','const events = useEvents()\n'+part('js'))
    source=source.replace('</style>',part('scss')+'\n</style>',1)
    if which=='hud':
        source=insert(source,'<div v-if="!d || d.idle" class="idle">',part('html')+'<div v-else-if="!d || d.idle" class="idle">')
        return insert(source,'<span class="idle-text">{{ tr("hud.idle.text") }}</span>','<button v-if="ec" style="cursor:pointer;background:#275661;color:white;border:none;padding:6px" @click.stop="ecOpen">Рейси</button><span class="idle-text">{{ tr("hud.idle.text") }}</span>')
    source=insert(source,'<nav class="crumbs"','''<button v-if="ec" class="btn slim" :disabled="busyTrip || ec.active" @click="ecShow=!ecShow">{{ ecShow ? 'Автобуси' : 'Вантажі' }}</button>
        <nav v-show="!ecShow" class="crumbs"''')
    source=insert(source,'<div class="tools">','<button v-if="ecShow" class="btn ghost" @click="close">До гри</button><div v-show="!ecShow" class="tools">')
    source=insert(source,'<ProgressBar />','<ProgressBar v-if="!ecShow" />')
    source=insert(source,'<h1>{{ t("title") }}</h1>',"""<h1>{{ ecShow ? 'Вантажні рейси' : t("title") }}</h1>""")
    return insert(source,'<main class="body">',part('html')+'<main v-else class="body">')

def backup(path):
    name=stash/(path.stem+'-'+sha256(path.read_bytes()).hexdigest()[:16]+'.zip')
    if not name.exists(): shutil.copy2(path,name)
    return name
def install():
    stash.mkdir(exist_ok=True)
    source=bus
    with ZipFile(bus) as z:
        if 'ec-original.txt' in z.namelist():
            source=stash/Path(z.read('ec-original.txt').decode()).name
    if not source.is_file(): raise FileNotFoundError(source)
    original=backup(source)
    out=stash/'combined.tmp'
    with ZipFile(source) as src, ZipFile(out,'w') as dst:
        if not set(names).issubset(src.namelist()): raise ValueError('Missing bus menu or HUD')
        for info in src.infolist():
            data=src.read(info)
            if info.filename in names:
                data=patch(data.decode('utf8'),names[info.filename]).encode('utf8')
            dst.writestr(info,data)
        dst.writestr('ec-original.txt',original.name)
    with ZipFile(out) as z:
        assert z.testzip() is None
    if '--install' in sys.argv:
        if cargo.exists(): backup(cargo)
        shutil.copyfile(root/'earth-cargo.zip',stash/'cargo.tmp')
        (stash/'cargo.tmp').replace(cargo)
        out.replace(bus)
        print('Installed. Original:',original)
    else:
        print('Preview:',out)
if __name__=='__main__': install()
