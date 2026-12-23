"""Preserve gameplay timestamps and the game's master mix in a 30 fps H.264 preview."""
import json
import subprocess
import sys
from pathlib import Path

run = Path(sys.argv[1]).resolve()
out = Path(sys.argv[2]).resolve()
out.parent.mkdir(exist_ok=True,parents=True)
report = json.loads((run / 'result.json').read_text())
times = json.loads((run / 'timing.json').read_text())
assert report['ok'] and report['recorded'] == len(times)
assert times[0] == 0 and len(times) > 10
playlist = ['ffconcat version 1.0']
for i, t in enumerate(times):
    name = f'reel/{i:05d}.jpg'
    assert (run / name).is_file(), name
    playlist.extend(['file ' + name, 'option framerate 1000'])
    if i+1 != len(times):
        playlist.append('duration %.6f' % ((times[i+1]-t) / 1_000_000))
(run / 'study.ffconcat').write_text('\n'.join(playlist) + '\n')
subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'concat', '-safe', '0',
                '-i', 'study.ffconcat', '-i', 'crossing.wav', '-vf', 'fps=30,format=yuv420p',
                '-c:v', 'libx264', '-crf', '16', '-preset', 'medium', '-c:a', 'aac', '-b:a', '192k',
                '-movflags', '+faststart', '-metadata', 'title=Incursion 2 · The Crossing', str(out)],
               cwd=run, check=True)
subprocess.run(['ffmpeg','-v','error','-xerror','-i',str(out),'-f','null','-'],check=True)
print(out)
