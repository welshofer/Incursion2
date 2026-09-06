"""Shared procedural particle/fog textures and identical audio for both engines."""
from pathlib import Path
import math, shutil, struct, zlib, hashlib, json
root=Path(__file__).resolve().parents[2]
out=root/'Benchmarks/Godot/fixture'; out.mkdir(parents=True,exist_ok=True)
def png(path,w,h,pixels):
 def chunk(kind,data): return struct.pack('!I',len(data))+kind+data+struct.pack('!I',zlib.crc32(kind+data))
 raw=b''.join(b'\0'+bytes(pixels[y*w*4:(y+1)*w*4]) for y in range(h))
 path.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('!2I5B',w,h,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(raw))+chunk(b'IEND',b''))
for name,color in [('spark',(255,171,45)),('smoke',(83,79,72))]:
 pixels=[]
 for y in range(64):
  for x in range(64):
   radius=math.hypot((x-31.5)/31.5,(y-31.5)/31.5)
   pixels.extend((*color,round(max(0,1-radius)**1.7*255)))
 png(out/(name+'.png'),64,64,pixels)
for frame in range(32):
 pixels=[]; a=frame/32*math.tau
 for y in range(256):
  for x in range(256):
   distance=math.hypot(x/4-32-math.sin(a)*2,y/4-32-math.cos(a)*2)
   alpha=min(1,max(0,(distance-14)/4))*.5
   alpha=max(alpha,min(1,max(0,(distance-23)/3)))
   pixels.extend((5,8,12,round(alpha*255)))
 png(out/f'fog_{frame}.png',256,256,pixels)
assets=root/'Resources/Sprites/TankArena'
for source,name in [(assets/'Revival/ground.png','ground.png'),(assets/'SFX/cannon_impact_01.wav','shot.wav'),(assets/'SFX/explosion_01.wav','explosion.wav')]: shutil.copyfile(source,out/name)
manifest={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(out.iterdir()) if p.suffix in ('.png','.wav')}
(out/'assets.sha256.json').write_text(json.dumps(manifest,indent=2)+'\n')
print(f'Prepared {len(manifest)} identical textures and audio clips.')
