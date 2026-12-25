from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import sys
sys.path.insert(0, '.deps')
from lupa.luajit21 import LuaRuntime
lua = LuaRuntime()
lua.execute(Path('test.lua').read_text())
LuaRuntime().execute(Path('physics_test.lua').read_text())
with ZipFile('earth-cargo.zip','w',ZIP_DEFLATED) as z:
    for f in Path('mod').rglob('*.lua'):
        z.write(f,f.relative_to('mod'))
print('Tests passed, ZIP built')

with ZipFile('earth-cargo-setup.zip','w',ZIP_DEFLATED) as setup:
    for f in [Path('install.py'),Path('earth-cargo.zip'),Path('README.md'),*Path('integration').glob('*')]:
        setup.write(f)
