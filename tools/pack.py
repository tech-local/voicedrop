import json
from PIL import Image
from pathlib import Path
root=Path(__file__).resolve().parent.parent
here=root/"build"/"studio"
out=root/"docs"/"assets"
for i in range(6):
 p=here/f'hi{i}.png'
 if not p.exists(): raise FileNotFoundError(p)
 with Image.open(p) as source:
  im=source.convert('RGBA');im.save(out/f'pad{i}.webp',quality=92 if i==0 else 86,method=6)
info=json.loads((here/'hi.json').read_text())
(out/'pad.js').write_text('export const projection = '+json.dumps(info)+';\n')
